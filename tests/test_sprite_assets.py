"""Sprite sheets must match the manifest the game reads them through.

`duelist_sprite.gd` and `overworld_sprite.gd` slice every character sheet
using the frame geometry in `game/assets/battle/sheet_manifest.json`. If a
sheet and the manifest disagree the game does not fail loudly — it renders
a sliver of the wrong frame — so the agreement is checked here instead.

These tests also pin the asset paths that `sprite_key` resolves to. Those
strings are written into save files, so renaming a directory silently
breaks existing saves.
"""

from __future__ import annotations

import json
import struct
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[1]
ASSETS = REPO_ROOT / "game" / "assets"
MANIFEST_PATH = ASSETS / "battle" / "sheet_manifest.json"
HOLLOW_COURT_SIDECAR = ASSETS / "battle" / "backgrounds" / "hollow_court.json"
WORLD_PATH = REPO_ROOT / "game" / "world" / "locations.json"

# sprite_key values GameState writes into save data (game_state.gd).
PLAYER_CLASSES = ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
CHARACTER_KEYS = [f"aren/{class_id}" for class_id in PLAYER_CLASSES] + ["elara", "mira"]
ENEMY_KEYS = ["riven_raider", "hexbound_adept", "unbound_mercenary"]


def _townsfolk_keys() -> list[str]:
    """NPC keys from the generated world catalog, including interiors."""
    locations = json.loads(WORLD_PATH.read_text())["locations"]
    keys = {npc["sprite_key"] for location in locations.values()
            for npc in location.get("npcs", []) if npc["sprite_key"].startswith("townsfolk/")}
    assert keys
    return sorted(keys)


TOWNSFOLK_KEYS = _townsfolk_keys()


STAGES = ["morning", "village", "abnormal", "cordon", "incident", "aftermath", "civara", "complete",
          "festival", "registration", "candidates", "practicals", "duel", "lodge_night", "crossing"]


def _window(npc: dict) -> tuple[set, set, int, int]:
    """(flags required, flags forbidden, first stage, last stage) of a show_if."""
    required, forbidden, low, high = set(), set(), -1, len(STAGES)
    conditions = npc.get("show_if", [])
    for condition in [conditions] if isinstance(conditions, str) else conditions:
        if condition.startswith("stage>="):
            low = max(low, STAGES.index(condition[7:]))
        elif condition.startswith("stage<"):
            high = min(high, STAGES.index(condition[6:]) - 1)
        elif condition.startswith("!"):
            forbidden.add(condition[1:])
        else:
            required.add(condition)
    return required, forbidden, low, high


def _never_together(a: dict, b: dict) -> bool:
    ra, fa, la, ha = _window(a)
    rb, fb, lb, hb = _window(b)
    return bool(ra & fb or rb & fa) or ha < lb or hb < la


def test_game_state_stage_order_matches():
    source = (WORLD_PATH.parents[1] / "scripts/core/game_state.gd").read_text()
    assert "const STORY_STAGES := " + json.dumps(STAGES) in source


def test_townsfolk_spawn_tiles_are_unique_and_inside_each_location() -> None:
    """A duplicate or invalid spawn hides one resident in the authored world.
    Story variants of a place may share a tile when they can never both be
    present (their show_if conditions exclude each other)."""
    locations = json.loads(WORLD_PATH.read_text())["locations"]
    for location in locations.values():
        rows = location["rows"]
        npcs = location.get("npcs", [])
        tiles = [tuple(npc["tile"]) for npc in npcs]
        for i, a in enumerate(npcs):
            for b in npcs[i + 1:]:
                if a["tile"] == b["tile"]:
                    assert _never_together(a, b), (location["id"], a["name"], b["name"], a["tile"])
        for x, y in tiles:
            assert 0 <= y < len(rows) and 0 <= x < len(rows[y]), (location["id"], x, y)
            assert rows[y][x] != "#", (location["id"], x, y)


def png_size(path: Path) -> tuple[int, int]:
    """Read a PNG's dimensions from its IHDR chunk, no image library needed."""
    with path.open("rb") as handle:
        header = handle.read(24)
    assert header[:8] == b"\x89PNG\r\n\x1a\n", f"{path} is not a PNG"
    return struct.unpack(">II", header[16:24])


@pytest.fixture(scope="module")
def manifest() -> dict:
    return json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))


@pytest.mark.parametrize("key", CHARACTER_KEYS + TOWNSFOLK_KEYS)
def test_overworld_sheet_matches_manifest(key: str, manifest: dict) -> None:
    """Mirrors test_battle_sheet_matches_manifest: an authored overworld
    sheet (docs/AUTHORED_ART_PIPELINE.md) is sized against its own sidecar
    when one exists, and against the global manifest otherwise."""
    png_path = ASSETS / "characters" / key / "overworld.png"
    width, height = png_size(png_path)
    sidecar_path = png_path.with_suffix(".json")
    if sidecar_path.is_file():
        sidecar = json.loads(sidecar_path.read_text(encoding="utf-8"))
        assert height == sidecar["frame_height"]
        assert width == sidecar["frame_width"] * sidecar.get("walk_frames", 1)
        x, y = sidecar["anchor"]
        assert 0 <= x <= sidecar["frame_width"]
        assert 0 <= y <= sidecar["frame_height"]
        for name, start in sidecar.get("directions", {}).items():
            assert start + sidecar.get("walk_frames", 1) <= (
                width // sidecar["frame_width"]
            ), f"{key}: overworld direction '{name}' runs past the end of the sheet"
    else:
        overworld = manifest["overworld"]
        assert height == overworld["frame_height"]
        assert width == overworld["frame_width"] * overworld["frames"]


@pytest.mark.parametrize("key", CHARACTER_KEYS + ENEMY_KEYS)
def test_battle_sheet_matches_manifest(key: str, manifest: dict) -> None:
    """A battle sheet is sized against its own sidecar (docs/AUTHORED_ART_PIPELINE.md)
    when one exists, and against the global manifest otherwise. Either way the
    PNG and its declared layout must actually agree, or DuelistSprite renders
    a sliver of the wrong frame instead of failing loudly."""
    folder = "characters" if key in CHARACTER_KEYS else "enemies"
    png_path = ASSETS / folder / key / "battle.png"
    width, height = png_size(png_path)
    sidecar_path = png_path.with_suffix(".json")
    if sidecar_path.is_file():
        sidecar = json.loads(sidecar_path.read_text(encoding="utf-8"))
        assert height == sidecar["frame_height"]
        assert width == sidecar["frame_width"] * sidecar["frame_count"]
        x, y = sidecar["anchor"]
        assert 0 <= x <= sidecar["frame_width"]
        assert 0 <= y <= sidecar["frame_height"]
        for name, state in sidecar["states"].items():
            assert state["start"] + state["count"] <= sidecar["frame_count"], (
                f"{key}: battle state '{name}' references frames past the end of the sheet"
            )
    else:
        assert height == manifest["frame_height"]
        assert width == manifest["frame_width"] * manifest["frame_count"]


def test_overworld_directions_fit_within_the_sheet(manifest: dict) -> None:
    overworld = manifest["overworld"]
    walk_frames = overworld["walk_frames"]
    for name, start in overworld["directions"].items():
        assert start + walk_frames <= overworld["frames"], (
            f"direction '{name}' runs past the end of the sheet"
        )


def test_overworld_anchor_sits_inside_the_frame(manifest: dict) -> None:
    """The anchor is subtracted as a sprite offset; outside the frame it
    would place characters off their own tile."""
    overworld = manifest["overworld"]
    x, y = overworld["anchor"]
    assert 0 <= x <= overworld["frame_width"]
    assert 0 <= y <= overworld["frame_height"]


def test_battle_states_stay_within_the_frame_count(manifest: dict) -> None:
    for name, state in manifest["states"].items():
        assert state["start"] + state["count"] <= manifest["frame_count"], (
            f"battle state '{name}' references frames past the end of the sheet"
        )


def test_battle_background_sidecar_has_safe_normalized_crop() -> None:
    sidecar = json.loads(HOLLOW_COURT_SIDECAR.read_text(encoding="utf-8"))
    assert sidecar["fit"] in {"cover", "contain", "native"}
    assert len(sidecar["focal_point"]) == 2
    assert all(0.0 <= value <= 1.0 for value in sidecar["focal_point"])
    assert len(sidecar["safe_area"]) == 4


@pytest.mark.parametrize("key", CHARACTER_KEYS)
def test_save_referenced_sprite_paths_exist(key: str) -> None:
    """`sprite_key` is persisted in saves; these paths must keep resolving."""
    assert (ASSETS / "characters" / key / "overworld.png").is_file()
    assert (ASSETS / "characters" / key / "battle.png").is_file()
