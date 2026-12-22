"""Authored battle animation sheets: reproducible, complete and stable."""
import importlib.util
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("build_battle_sheets", ROOT / "tools/build_battle_sheets.py")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)

CHARACTERS = json.loads((ROOT / "game/assets/rework/characters.json").read_text())["characters"]
ANIMATED = sorted(p.name for p in builder.SOURCES.iterdir() if p.is_dir())


def _sheet(name):
    sidecar = json.loads((builder.OUT / f"{name}.json").read_text())
    image = np.asarray(Image.open(builder.OUT / f"{name}.png").convert("RGBA"))
    return sidecar, image


def _frame(sidecar, image, index):
    w, h, columns = sidecar["frame_width"], sidecar["frame_height"], sidecar["columns"]
    row, column = divmod(index, columns)
    return image[row * h:(row + 1) * h, column * w:(column + 1) * w]


def test_every_battle_record_is_animated_and_referenced():
    # The party, the Hollow Court enemies and the route trainers.
    assert set(ANIMATED) == set(CHARACTERS)
    for name in ANIMATED:
        assert CHARACTERS[name]["battle_sheet"] == f"res://assets/battle/cast/{name}.png"


def test_sheets_rebuild_identically(rebuilds_identically):
    paths = [builder.OUT / f"{n}.{ext}" for n in ANIMATED for ext in ("png", "json")]
    rebuilds_identically(paths, lambda: [builder.build(name) for name in ANIMATED])


def test_every_state_fits_its_sheet_and_frames_are_not_empty():
    for name in ANIMATED:
        sidecar, image = _sheet(name)
        expected = set(builder.STATES)
        if name in builder.MOVE_TAKES:
            expected.add(builder.MOVE_TAKES[name][0])
        # Optional poses (Brace, Awaken) are built exactly when their sources exist.
        expected |= {state for state in builder.OPTIONAL_STATES
                     if list((builder.SOURCES / name).glob(f"{state}_*.png"))}
        art = builder.ART_TAKES.get(name)
        if art and list((builder.SOURCES / name).glob(f"{art}_*.png")):
            expected.add(art)
        assert set(sidecar["states"]) == expected
        capacity = (image.shape[0] // sidecar["frame_height"]) * sidecar["columns"]
        for state, info in sidecar["states"].items():
            # Story-only figures (and Joey, who never attacks) hold their idle
            # pose for the states they have no frames for.
            held = state in builder.STATES and not list((builder.SOURCES / name).glob(f"{state}_*.png"))
            assert not held or name in builder.NEW_RECORDS, (name, state)
            assert info["count"] >= (1 if held else 4), (name, state)
            assert info["start"] + info["count"] <= min(capacity, sidecar["frame_count"]), (name, state)
            for index in range(info["start"], info["start"] + info["count"]):
                assert (_frame(sidecar, image, index)[:, :, 3] >= 128).sum() > 500, (name, state, index)
        # WebGL-safe texture size.
        assert image.shape[0] <= 4096 and image.shape[1] <= 4096, name


def test_idle_loop_does_not_bob_or_slide():
    # Breathing only: the body stays within ~1 display px and the feet stay put.
    for name in ANIMATED:
        sidecar, image = _sheet(name)
        scale = 39 / sidecar["body_height"]
        idle = sidecar["states"]["idle"]
        frames = [_frame(sidecar, image, i) for i in range(idle["start"], idle["start"] + idle["count"])]
        heights = [builder.body_height(f) * scale for f in frames]
        feet = [builder.feet(f)[1] * scale for f in frames]
        assert max(heights) - min(heights) <= 1.5, (name, heights)
        assert max(feet) - min(feet) <= 1.0, (name, feet)


def test_idle_loop_carries_no_stray_flash():
    # A generated spell burst or white-out in one idle pose repeats every
    # second or two (IDLE_TAKES). Lights may flicker; a flash may not.
    for name in ANIMATED:
        sidecar, image = _sheet(name)
        idle = sidecar["states"]["idle"]
        shares = []
        for i in range(idle["start"], idle["start"] + idle["count"]):
            frame = _frame(sidecar, image, i)
            opaque = frame[:, :, 3] >= 128
            shares.append(float((frame[:, :, :3].min(axis=2) > 215)[opaque].mean()))
        assert max(shares) - min(shares) <= 0.015, (name, shares)


def test_runtime_prefers_animated_sheets_and_keeps_tweens_secondary():
    source = (ROOT / "game/scripts/battle/duelist_sprite.gd").read_text()
    assert "if _setup_animated_sprite(record):" in source
    assert 'has_frames(_attack_state)' in source and 'not has_frames("defeat")' in source


def test_attacks_name_a_contact_frame_and_reactions_return_to_their_pose():
    for name in ANIMATED:
        sidecar, image = _sheet(name)
        for state in sidecar["states"].values():
            if "contact" in state:
                assert 0 <= state["contact"] < state["count"], name
        # Ping-pong states end (or wrap) on their first frame, so they never pop.
        hit = sidecar["states"]["hit"]
        first = _frame(sidecar, image, hit["start"])
        last = _frame(sidecar, image, hit["start"] + hit["count"] - 1)
        assert np.array_equal(first, last), name


def test_presentation_lands_damage_on_the_contact_frame():
    source = (ROOT / "game/scripts/presentation/battle_presentation.gd").read_text()
    assert "attacker.contact_time(move_id)" in source
    assert "create_timer(effect_delay - contact)" in source
    assert "create_timer(contact - effect_delay)" in source
