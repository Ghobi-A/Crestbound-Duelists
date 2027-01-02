"""Characters re-rendered on Kai's proportions: reproducible, framed like Kai."""
import importlib.util
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "tools/overworld_sources"
spec = importlib.util.spec_from_file_location("rerender", ROOT / "tools/rerender_overworld_sheets.py")
rerender = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rerender)

AUTHORED = json.loads((ROOT / "game/assets/overworld/authored.json").read_text())["entries"]
CHARACTERS = json.loads((ROOT / "game/assets/rework/characters.json").read_text())["characters"]
NAMES = sorted(p.name for p in SOURCES.iterdir() if p.is_dir())
# People who walk beside the player, or are the player: four frames per facing.
WALKERS = {"kai_unbonded", "almyra", "hale", "liora"}
CIVARA = {"rin", "garrick", "lucien", "severin", "rusk", "tamsin", "clerk", "assessor", "marek", "dagny", "sorrel",
          "evander", "seller", "merchant", "registrar", "provisioner", "city_guard", "child"}
# Drawn from one of the figures above in other hair and clothes.
VISITORS = set(rerender.DRESSED)


def _outputs():
    paths = [ROOT / "game/assets/overworld" / f"{name}.png" for name in [*NAMES, *VISITORS] if name not in rerender.TRAINERS]
    paths += [ROOT / "game" / CHARACTERS[key]["overworld"]["atlas"].removeprefix("res://") for key in rerender.TRAINERS.values()]
    return paths + [rerender.CHARACTERS]


def test_townsfolk_and_trainers_are_rerendered():
    assert set(NAMES) == {"joey", "lena", "senna", "silas", "gell", "danfor", "orrin", "ferris", "stranger",
                          "rowan", "squire", "challenger"} | WALKERS | CIVARA


def test_festival_visitors_are_redressed_not_repeated():
    # A visitor keeps the drawing and changes hair and clothes enough that
    # the two never read as the same person.
    for name, (base, _steps) in rerender.DRESSED.items():
        assert base in NAMES, name
        in_new_clothes, as_drawn = rerender._frames(name), rerender._frames(base)
        for facing in rerender.FACINGS:
            dressed, plain = in_new_clothes[facing][0], as_drawn[facing][0]
            body = plain[:, :, 3] >= 128
            if name in rerender.DETAILS:
                # Given another head as well, so the outline is their own.
                body &= dressed[:, :, 3] >= 128
            else:
                assert (dressed[:, :, 3] == plain[:, :, 3]).all(), (name, facing)
            changed = np.abs(dressed[:, :, :3].astype(int) - plain[:, :, :3].astype(int)).max(axis=2)[body] > 24
            assert changed.mean() > 0.22, (name, facing, round(float(changed.mean()), 2))


def test_people_who_walk_have_four_different_strides():
    for name in WALKERS:
        rows = rerender._rows(SOURCES / name)
        for facing, frames in rows.items():
            still = rerender._small(frames[0])
            assert abs(rerender._small(frames[1]) - still).mean() > 1, (name, facing)
            assert abs(rerender._small(frames[1]) - rerender._small(frames[3])).mean() > 0.2, (name, facing)


def test_sheets_rebuild_identically_from_sources(rebuilds_identically):
    kai = [ROOT / f"game/assets/overworld/kai_{name}.png" for name in ("assassin", "warrior")]
    rebuilds_identically([*_outputs(), *kai], rerender.main)


def test_rerendered_bodies_fill_the_frame_like_kai():
    # Kai's authored sheet sets the framing: body height / frame height.
    kai = AUTHORED["kai_warrior"]
    kai_fill = kai["body_height"] / kai["frames"]["down"][0]["rect"][3]
    for name in NAMES:
        if name in rerender.TRAINERS:
            record = CHARACTERS[rerender.TRAINERS[name]]["overworld"]
            fill = record["body_height"] / record["frame_size"][1]
        else:
            entry = AUTHORED[name]
            fill = entry["body_height"] / entry["frames"]["down"][0]["rect"][3]
        assert abs(fill - kai_fill) < 0.1, (name, round(fill, 2), round(kai_fill, 2))


def test_rerendered_npcs_keep_no_superseded_walk_sources():
    walks = {path.stem.rsplit("-", 1)[0] for path in (ROOT / "tools/walk_sources").glob("*.png")}
    assert not walks & set(NAMES)


def test_every_facing_matches_the_front_view_height():
    # PixelLab rotations arrive at slightly different scales; the composer
    # scales each facing uniformly so the body does not grow when turning.
    for name in NAMES:
        folder = SOURCES / name
        if name in WALKERS:
            rows = rerender._rows(folder)
            heights = [rerender.body_extent(frames[0]) for frames in rows.values()]
            assert max(heights) - min(heights) <= 3, (name, heights)
            continue
        rot = {f: rerender._load(folder / f"rot_{f}.png") for f in ("south", "north", "east", "west")}
        matched, _ = rerender.match_facings(rot)
        target = rerender.body_extent(matched["south"])
        for facing in ("north", "east", "west"):
            assert abs(rerender.body_extent(matched[facing]) - target) <= max(2, target * 0.015), (name, facing)
