"""Geometry/coverage contracts; visual animation approval is a separate gate."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = json.loads((ROOT / "game/assets/overworld/authored.json").read_text())

def test_all_greymere_and_kai_classes_have_authored_sheets():
    locations = json.loads((ROOT / "game/world/locations.json").read_text())
    def walk(value):
        if isinstance(value, dict):
            if "sprite_key" in value:
                key = value["sprite_key"]
                beast = ROOT / "game/assets/characters" / key / "overworld.json"
                sheet = json.loads(beast.read_text()).get("sheet", "") if beast.is_file() else ""
                if sheet:   # an animal, walking on a sheet of its own
                    assert (ROOT / "game" / sheet.removeprefix("res://")).is_file()
                elif key not in MANIFEST["aliases"]:
                    record = json.loads((ROOT / "game/assets/rework/characters.json").read_text())["characters"][key]
                    assert record["overworld"] and record["colour_key"] == "alpha"
            for item in value.values():
                walk(item)
        elif isinstance(value, list):
            for item in value:
                walk(item)
    walk(locations)
    for name in ("neutral", "warrior", "guardian", "mage", "sorcerer", "assassin"):
        assert "aren/" + name in MANIFEST["aliases"]

def test_nobody_shares_a_face_with_somebody_else():
    # One sheet is one person. Guards on watch are in uniform; that is the point of one.
    owners = {}
    for location in json.loads((ROOT / "game/world/locations.json").read_text(encoding="utf-8"))["locations"].values():
        for npc in [*location.get("npcs", []), *location.get("followers", [])]:
            if npc["sprite_key"] in MANIFEST["aliases"]:   # not a beast: one wisp is much like another
                owners.setdefault(MANIFEST["aliases"][npc["sprite_key"]], set()).add(npc["name"])
    shared = {key: names for key, names in owners.items() if len(names) > 1}
    assert shared == {}


def test_frames_have_explicit_facings_bounds_and_feet():
    # 19 residents and classes, 18 people drawn for Civara and Chapter Two, 26 dressed from other figures, and Wick.
    assert len(MANIFEST["entries"]) == 64
    for entry in MANIFEST["entries"].values():
        assert (ROOT / "game" / entry["atlas"].removeprefix("res://")).is_file()
        assert entry["native_body_height"] > 0
        assert set(entry["frames"]) == {"down", "up", "east", "west"}
        for poses in entry["frames"].values():
            assert len(poses) == 4
            for pose in poses:
                x, y, width, height = pose["rect"]
                assert x >= 0 and y >= 0 and width > 0 and height > 0
                assert 0 <= pose["foot"][0] <= width
                assert 0 <= pose["foot"][1] <= height
