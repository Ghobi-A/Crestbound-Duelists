"""The Status figures, small portraits and Wick's map sheet (tools/build_status_art.py)."""

import json
from pathlib import Path

import numpy as np
from PIL import Image

from tools import build_status_art as art

ROOT = Path(__file__).resolve().parents[1]
DIALOGUE = [json.loads(path.read_text(encoding="utf-8")) for path in sorted((ROOT / "game/data/dialogue").glob("*.json"))]
RECORDS = json.loads((ROOT / "game/assets/rework/characters.json").read_text(encoding="utf-8"))["characters"]
SPARE = {"visitor_duelist"}   # drawn, but nobody in the game wears it yet


def test_portraits_follow_their_sources_and_cover_every_duelist():
    built = {p.stem: p for p in (art.ART / "portraits").glob("*.png")}
    assert set(built) >= set(RECORDS)
    townsfolk = {who for name in DIALOGUE for entries in name.values() for who in (e.get("portrait", "") for e in entries)}
    registry = json.loads((art.OVERWORLD / "authored.json").read_text())
    assert set(built) <= set(RECORDS) | townsfolk | SPARE | set(registry["entries"]) | set(registry["aliases"])
    for name, path in built.items():
        picture = Image.open(path)
        assert picture.size == (art.SIZE, art.SIZE) and picture.mode == "RGBA"
        assert np.array_equal(np.asarray(picture), np.asarray(art.portrait(art.SOURCE / f"portraits/{name}.png"))), name


def test_whoever_speaks_by_name_has_a_face():
    unseen = {"Lena's letter", "Avelan Notice", "???"}   # paper, and the one nobody can name
    for conversations in DIALOGUE:
        for key, entries in conversations.items():
            for entry in entries:
                if entry.get("speaker", "") and entry["speaker"] not in unseen:
                    assert entry.get("portrait"), (key, entry["speaker"])


def test_conversation_paintings_share_one_height():
    for path in (art.ART / "characters").glob("*.png"):
        assert Image.open(path).height == 700, path.stem


def test_no_portrait_keeps_a_rim_of_its_key_colour():
    for key, names in art.KEYED.items():
        for name in names:
            a = np.asarray(Image.open(art.ART / f"portraits/{name}.png")).astype(int)
            solid = a[..., 3] > 127
            edge = solid & (art.ndimage.distance_transform_edt(solid) <= 2)
            r, g, b = a[..., 0][edge], a[..., 1][edge], a[..., 2][edge]
            surplus = np.minimum(r, b) - g if key == "magenta" else g - np.maximum(r, b)
            assert (surplus > 40).mean() < 0.02, name


def test_status_figures_stand_on_one_line():
    for path in (art.ART / "figures").glob("*.png"):
        assert path.stem in RECORDS
        left, top, right, bottom = Image.open(path).getchannel("A").getbbox()
        assert Image.open(path).size == (640, 576) and bottom - top >= 480 and bottom == 544, path.stem


def test_wick_walks_the_map_as_himself():
    registry = json.loads((art.OVERWORLD / "authored.json").read_text())
    assert registry["aliases"]["wick"] == "wick" and set(registry["entries"]["wick"]["frames"]) == {"down", "up", "east", "west"}
    places = json.loads((ROOT / "game/world/locations.json").read_text(encoding="utf-8"))["locations"].values()
    seen = [who for place in places for kind in ("npcs", "followers") for who in place.get(kind, []) if who["name"] == "Wick"]
    assert len(seen) >= 5 and {who["sprite_key"] for who in seen} == {"wick"}
