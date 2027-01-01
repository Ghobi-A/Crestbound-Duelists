"""The places agree with one another: how they end, how big things are, and
the small painted map each one has for the HUD and the pause menu."""
from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import pytest
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
PLACES = json.loads((GAME / "world/locations.json").read_text(encoding="utf-8"))["locations"]
ASSETS = json.loads((GAME / "assets/environment/environment.json").read_text(encoding="utf-8"))["assets"]
CITY = [key for key, place in PLACES.items() if place.get("painted", {}).get("path_material") == "paving"]
spec = importlib.util.spec_from_file_location("build_maps", ROOT / "tools/build_maps.py")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


def test_maps_rebuild_identically(rebuilds_identically):
    rebuilds_identically(sorted(builder.OUT.glob("*.png")), builder.main)


@pytest.mark.parametrize("key", PLACES)
def test_every_place_has_a_map_of_its_own_shape(key):
    rows = PLACES[key]["rows"]
    with Image.open(builder.OUT / f"{key}.png") as picture:
        assert picture.size == (len(rows[0]) * builder.TILE, len(rows) * builder.TILE)


def test_no_forest_stands_in_the_city():
    assert len(CITY) == 4
    for key in CITY:
        assert not {item["asset"] for item in PLACES[key]["props"]} & {"tree", "route_oak"}, key
        assert "#" not in "".join(PLACES[key]["rows"]), f"{key} ends in woods, not in its own paving"


def test_civic_halls_share_one_floor():
    for key in ("civara_hall", "civara_registry", "accord_hall"):
        assert PLACES[key]["painted_interior"]["style"] == "civic", key


def _height(asset: str) -> float:
    """How tall an object's paint stands, in world pixels."""
    data = ASSETS[asset]
    x, y, w, h = data["region"]
    with Image.open(GAME / data["sheet"].removeprefix("res://")) as sheet:
        box = sheet.convert("RGBA").crop((x, y, x + w, y + h)).getchannel("A").point(lambda v: 255 if v > 100 else 0).getbbox()
    return (box[3] - box[1]) * data["width"] / w


def test_things_are_to_scale_with_people():
    person = json.loads((GAME / "assets/rework/characters.json").read_text(encoding="utf-8"))["overworld_display_height"]
    for post in ("lamp", "crest_lamp", "standard", "route_sign"):
        assert _height(post) > person, f"{post} is shorter than a person"
    for low in ("barrels", "crates", "chest", "route_chest"):
        assert person * 0.4 < _height(low) < person, low
    assert _height("training_dummy") < person * 1.4
    assert abs(_height("route_chest") - _height("chest")) < 4, "a chest is the same size indoors and out"
