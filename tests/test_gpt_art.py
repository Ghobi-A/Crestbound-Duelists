"""The GPT Image art pass: every gear piece and supply has an icon, and the
mini-game and prop sheets the game draws are present at their packed sizes."""
import json
from pathlib import Path

from PIL import Image

import loaders

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"


def _res(path: str) -> Path:
    return GAME / path.removeprefix("res://")


def test_every_equipment_and_item_has_an_icon_cell():
    manifest = json.loads((GAME / "assets/ui/item_icons.json").read_text())
    atlas_path = manifest["atlas"]
    atlas = Image.open(_res(atlas_path) if atlas_path.startswith("res://") else GAME / "assets/ui" / atlas_path)
    size, columns = manifest["icon_size"], manifest["columns"]
    assert atlas.width == size * columns
    wanted = set(loaders.load_equipment()) | set(loaders.load_items())
    missing = wanted - set(manifest["icons"])
    assert not missing, f"no icon for {sorted(missing)}"
    for icon_id, (col, row) in manifest["icons"].items():
        assert 0 <= col < columns and (row + 1) * size <= atlas.height, icon_id
        cell = atlas.crop((col * size, row * size, (col + 1) * size, (row + 1) * size))
        assert cell.getchannel("A").getbbox() is not None, f"{icon_id} cell is empty"


def test_minigame_sheets_are_packed_at_their_drawn_sizes():
    sizes = {"goat": (256, 256), "pen_fence": (256, 64), "yard_tile": (64, 64),
             "spring_basin": (864, 160), "ripple_marker": (48, 96), "gold_band": (96, 48)}
    for name, size in sizes.items():
        assert Image.open(GAME / f"assets/minigames/{name}.png").size == size, name


def test_eidros_stone_prop_is_registered_and_used_by_every_shard():
    assets = json.loads((GAME / "assets/environment/environment.json").read_text())["assets"]
    # The same stone twice: mossy above ground, bare in the Hollow Court.
    stones = ("eidros_stone", "court_marker")
    for name in stones:
        image = Image.open(_res(assets[name]["sheet"]))
        x, y, w, h = assets[name]["region"]
        assert x + w <= image.width and y + h <= image.height
    locations = json.loads((GAME / "world/locations.json").read_text())
    locations = locations.get("locations", locations)
    shards = {lore_id for lore_id, entry in loaders.load_lore().items() if entry.get("starts") == "eidros_shard_found"}
    lore_stones = set()
    for location_id, location in locations.items():
        props = {tuple(p["tile"]): p for p in location.get("props", [])}
        for item in location.get("interactions", []):
            if item.get("kind") == "lore":
                # Civara's entries are in books and on notices, not on the stones.
                prop = props.get(tuple(item["tile"]))
                on_stone = bool(prop) and prop["asset"] in stones
                assert on_stone == (item["lore"] in shards), f"{location_id} {item['tile']}"
                if on_stone:
                    lore_stones.add(item["lore"])
    assert shards and lore_stones == shards
