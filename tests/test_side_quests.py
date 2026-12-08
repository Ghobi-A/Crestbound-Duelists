"""Side quests (combat audit pass): lore entries, mini-games, and the world
objects and conversations that reach them (data/lore.yaml,
data/minigames.yaml, data/quests.yaml, game/world/locations.json)."""
from __future__ import annotations

import json
from pathlib import Path

import pytest

import loaders
from loaders import DataValidationError

ROOT = Path(__file__).resolve().parents[1]
LOCATIONS = json.loads((ROOT / "game/world/locations.json").read_text())["locations"]
SIDE = json.loads((ROOT / "game/data/dialogue/side_quests.json").read_text(encoding="utf-8"))
CHAPTER = json.loads((ROOT / "game/data/dialogue/chapter_one.json").read_text(encoding="utf-8"))


def test_lore_entries_have_their_own_flags_and_keep_their_order():
    lore = loaders.load_lore()
    assert len(lore) == 5
    assert [entry["order"] for entry in lore.values()] == list(range(5))
    assert len({entry["flag"] for entry in lore.values()}) == 5


def test_every_carving_in_the_world_names_a_lore_entry_and_all_are_placed():
    lore = loaders.load_lore()
    placed = [item["lore"] for loc in LOCATIONS.values() for item in loc["interactions"] if item.get("kind") == "lore"]
    assert set(placed) == set(lore)


def test_the_shard_quest_steps_are_the_lore_flags():
    shards = loaders.load_quests()["side_eidros_shards"]
    assert [step["flag"] for step in shards["steps"]] == [entry["flag"] for entry in loaders.load_lore().values()]


def test_minigames_are_reached_from_dialogue_and_feed_quests():
    games = loaders.load_minigames()
    started = {choice["effects"]["minigame"] for entries in SIDE.values() for entry in entries
               for choice in entry.get("choices", []) if "minigame" in choice.get("effects", {})}
    assert started == set(games)
    step_flags = {step["flag"] for quest in loaders.load_quests().values() for step in quest["steps"]}
    assert "goats_penned" in step_flags
    assert {r["flag"] for r in games["fountain_ripple"]["rounds"]} <= step_flags


def test_timing_rounds_get_faster_and_narrower():
    rounds = loaders.load_minigames()["fountain_ripple"]["rounds"]
    assert all(a["speed"] < b["speed"] and a["band"] > b["band"] for a, b in zip(rounds, rounds[1:]))


def test_joey_spar_is_a_one_on_one_after_the_court():
    spar = loaders.load_encounters()["joey_spar"]
    assert spar["player_slots"] == spar["enemy_slots"] == 1 and spar["rewards"]["xp"] > 0
    entry = next(e for e in CHAPTER["joey_aftermath"] for c in e.get("choices", [])
                 if c.get("effects", {}).get("battle") == "joey_spar")
    assert "joey_blade_returned" in entry["show_if"]


def test_bad_minigames_fail_clearly(monkeypatch):
    records = {"broken": {"id": "broken", "name": "Broken", "kind": "herd", "win_flags": ["x"],
                          "arena": {"width": 5, "height": 5}, "pen": {"x": 4, "y": 0, "width": 3, "height": 3},
                          "goats": 2, "time_limit": 10, "walk_speed": 1, "flee_radius": 1, "flee_speed": 1,
                          "wander_speed": 1}}
    monkeypatch.setattr(loaders, "_load_records", lambda *a, **k: records)
    with pytest.raises(DataValidationError, match="pen must sit inside"):
        loaders.load_minigames()
    records["broken"].update(kind="timing", rounds=[{"speed": 1, "band": 0.2, "prize": {}}])
    with pytest.raises(DataValidationError, match="flag is required"):
        loaders.load_minigames()


def test_joeys_wager_stays_open_after_the_road_turns_strange():
    # The wager used to close at "abnormal", which a normal run reaches right
    # after Danfor's spar; it must stay open while Joey is in the square and
    # carry on after the Court.
    def wager_entries(key):
        return [e for e in CHAPTER[key]
                if "joey_wager_offered" in e.get("show_if", []) or
                any(c.get("effects", {}).get("battle") == "joey_wager" for c in e.get("choices", []))]

    before = wager_entries("joey_talk")
    assert before and all("stage<abnormal" not in e["show_if"] for e in before)
    assert all("stage<incident" in e["show_if"] for e in before)
    after = wager_entries("joey_aftermath")
    assert any(c.get("effects", {}).get("battle") == "joey_wager"
               for e in after for c in e.get("choices", []))
