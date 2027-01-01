"""The story graph: every reference in the story data resolves.

The story is data: conversations (game/data/dialogue/chapter_one.json and
chapter_two.json) carry StoryDirector effects and choices, and the world
(game/world/locations.json) carries the triggers and residents that start
them. A typo here would strand the player mid-chapter without any error, so
every link is checked: conversations, battles, travel targets, cinematics,
triggers, quest flags and story stages.
"""
from __future__ import annotations

import json
from pathlib import Path

import loaders

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
CHAPTER = json.loads((GAME / "data/dialogue/chapter_one.json").read_text(encoding="utf-8"))
CHAPTER.update(json.loads((GAME / "data/dialogue/chapter_two.json").read_text(encoding="utf-8")))
# Side quests' own conversations (merged after the chapter by world_location).
CHAPTER.update(json.loads((GAME / "data/dialogue/side_quests.json").read_text(encoding="utf-8")))
DIALOGUE = {**json.loads((GAME / "data/dialogue/greymere.json").read_text(encoding="utf-8")), **CHAPTER}
LOCATIONS = json.loads((GAME / "world/locations.json").read_text())["locations"]
ENCOUNTERS = loaders.load_encounters()
STAGES = ["morning", "village", "abnormal", "cordon", "incident", "aftermath", "civara", "complete",
          "festival", "registration", "candidates", "practicals", "duel", "lodge_night", "crossing"]
NOT_YET = {"duelist_licensed"}
EFFECT_KEYS = {"flags", "clear_flags", "stage", "profile", "class", "join", "leave", "rewards", "pay", "recover",
               "checkpoint", "music", "sfx", "battle", "travel", "cinematic", "scene", "minigame"}


def _effects():
    """(conversation, effects) for every entry and choice in the chapter."""
    for key, entries in CHAPTER.items():
        for entry in entries:
            if "effects" in entry:
                yield key, entry["effects"]
            for choice in entry.get("choices", []):
                if "effects" in choice:
                    yield key, choice["effects"]


def _set_flags() -> set[str]:
    """Every flag the chapter can set: effects, encounter wins and rewards,
    trainer wins, stages, clues and searches, quest steps' sources."""
    flags = set()
    for _, effects in _effects():
        flags |= set(effects.get("flags", []))
        if "stage" in effects:
            flags.add("stage_" + effects["stage"])
        if "class" in effects:
            flags |= {"class_stabilised", "class_" + effects["class"]}
    for encounter_id, encounter in ENCOUNTERS.items():
        flags.add(encounter_id + "_won")
        flags |= set((encounter.get("rewards") or {}).get("flags", []))
        flags |= set((encounter.get("return") or {}).get("flags", []))
        flags |= set((encounter.get("defeat_return") or {}).get("flags", []))
        flags |= set(loaders.assessment_flags(encounter_id, encounter))
    for location in LOCATIONS.values():
        for resident in location.get("npcs", []):
            if "encounter" in resident:
                flags.add(resident["id"] + "_defeated")
        for item in location.get("interactions", []):
            if item.get("flag"):
                flags.add(item["flag"])
        for trigger in location.get("triggers", []):
            flags.add("seen_" + trigger["id"])
        # Seen running (RoadCompany): each sighting has a flag of its own.
        for runaway in location.get("runaways", []):
            flags |= {spot["flag"] for spot in runaway["spots"]}
        flags |= {"heard_" + bark["id"] for bark in location.get("barks", [])}
    # Mini-games (win flags, per-round flags) and Eidros carvings (lore flags).
    for game in loaders.load_minigames().values():
        flags |= set(game["win_flags"]) | {r["flag"] for r in game.get("rounds", [])}
    for entry in loaders.load_lore().values():
        flags |= {entry["flag"], entry.get("starts", entry["flag"])}
    # GameState.start_story; the battle controller, when Kai's Crest answers by itself.
    return flags | {"south_road_closed", "crest_answered"}


def test_effects_use_only_known_keys_and_valid_values():
    for key, effects in _effects():
        assert set(effects) <= EFFECT_KEYS, (key, set(effects) - EFFECT_KEYS)
        if "stage" in effects:
            assert effects["stage"] in STAGES, key
        if "battle" in effects:
            assert effects["battle"] in ENCOUNTERS, (key, effects["battle"])
        if "minigame" in effects:
            assert effects["minigame"] in loaders.load_minigames(), (key, effects["minigame"])
        if "travel" in effects:
            target = effects["travel"]
            assert target["location"] in LOCATIONS, (key, target)
            assert target["spawn"] in LOCATIONS[target["location"]]["spawn_points"], (key, target)
        if "cinematic" in effects:
            assert (GAME / f"data/cinematics/{effects['cinematic']}.json").is_file(), key
        if "scene" in effects:
            assert (GAME / effects["scene"].removeprefix("res://")).is_file(), key
        if "class" in effects:
            assert effects["class"] in loaders.load_classes(), key
        if "sfx" in effects:
            category, cue = effects["sfx"].split("/")
            assert (GAME / f"assets/audio/sfx/{category}/{cue}.ogg").is_file(), (key, effects["sfx"])
        if "profile" in effects:
            assert effects["profile"] in loaders.load_cast(), key
        for cast_id in effects.get("join", []):
            assert cast_id in loaders.load_cast(), key


def test_every_choice_and_conversation_link_resolves():
    for key, entries in CHAPTER.items():
        assert entries, key
        for entry in entries:
            assert entry.get("lines"), key
            for choice in entry.get("choices", []):
                assert choice.get("label"), key
                if "next" in choice:
                    assert choice["next"] in DIALOGUE, (key, choice["next"])


def test_every_trigger_and_resident_has_its_conversation():
    for location in LOCATIONS.values():
        for trigger in location.get("triggers", []):
            assert trigger["dialogue"] in DIALOGUE, (location["id"], trigger["id"])
            area = trigger.get("area")
            if area:
                assert len(area) == 4 and area[2] > 0 and area[3] > 0, trigger["id"]
        for resident in location.get("npcs", []):
            if resident.get("dialogue") and "encounter" not in resident and "text" not in resident:
                assert resident["dialogue"] in DIALOGUE, (location["id"], resident["name"], resident["dialogue"])
            if "encounter" in resident:
                assert resident["encounter"] in ENCOUNTERS, resident
        for item in location.get("interactions", []):
            if "dialogue" in item:
                assert item["dialogue"] in DIALOGUE, (location["id"], item["tile"])


def test_every_condition_names_a_flag_the_chapter_can_set():
    known = _set_flags()
    def check(where, conditions):
        for condition in [conditions] if isinstance(conditions, str) else conditions:
            if condition.startswith("stage"):
                stage = condition.split("=")[-1].split("<")[-1]
                assert stage in STAGES, (where, condition)
            elif condition.startswith("crowns>="):
                assert condition.removeprefix("crowns>=").isdigit(), (where, condition)
            else:
                assert condition.lstrip("!") in known, (where, condition)
    for key, entries in CHAPTER.items():
        for entry in entries:
            check(key, entry.get("show_if", []))
            for choice in entry.get("choices", []):
                check(key, choice.get("show_if", []))
    for location in LOCATIONS.values():
        for group in ("npcs", "props", "interactions", "triggers", "doors", "exits", "followers", "runaways", "barks"):
            for item in location.get(group, []):
                check((location["id"], group), item.get("show_if", []))
                for spot in item.get("spots", []):
                    check((location["id"], group), spot.get("show_if", []))


def test_every_quest_flag_can_be_set():
    known = _set_flags()
    for quest in loaders.load_quests().values():
        if quest.get("start_flag"):
            assert quest["start_flag"] in known, quest["id"]
        for step in quest["steps"]:
            assert step["flag"] in known or step["flag"] in NOT_YET, (quest["id"], step["id"])
    # The licence is the long goal; the Trial that grants it is not built yet.
    assert not NOT_YET & known, "built now: take it out of NOT_YET"


def test_the_chapter_reaches_every_stage_in_order():
    advanced = [effects["stage"] for _, effects in _effects() if "stage" in effects]
    assert set(advanced) == set(STAGES) - {"morning"}
    # Each stage is entered by exactly one beat.
    assert len(advanced) == len(set(advanced))


def test_everyone_kai_helps_before_the_incident_is_on_the_rope():
    # docs/SIDE_STORY_RULES.md: a side story pays off inside the main one.
    # Each of these errands puts a hand on the rope and something in the basket.
    on_the_rope = {flag for entry in CHAPTER["the_rope"] for flag in entry.get("show_if", [])}
    in_the_basket = {flag for entry in CHAPTER["rope_basket"] for flag in entry.get("show_if", [])}
    for flag in ("herbs_delivered", "crates_delivered", "ferris_ledger_returned", "joey_wager_won", "hobb_stays"):
        assert flag in on_the_rope and flag in in_the_basket, flag
    # And nobody has to have helped anyone: the scene stands without them.
    bare = [entry for entry in CHAPTER["the_rope"] if not entry.get("show_if")]
    assert [entry["speaker"] for entry in bare][:2] == ["Danfor", "Danfor"] and "travel" in bare[-1]["effects"]


def test_story_battles_send_kai_back_into_the_story():
    # The climax returns to Greymere's aftermath; every other story battle
    # returns to where it was fought (a world battle) and its win flag
    # unlocks the next beat.
    choir = ENCOUNTERS["court_sealed_choir"]
    assert choir["return"]["location"] == "greymere"
    assert choir["return"]["spawn"] in LOCATIONS["greymere"]["spawn_points"]
    for encounter_id in ("greymere_spar_danfor", "court_gallery_husk", "court_protect_joey", "court_anchor"):
        assert ENCOUNTERS[encounter_id].get("retry") is True, encounter_id


def test_assessments_cover_every_class_with_another_build():
    classes = loaders.load_classes()
    for class_id, record in classes.items():
        encounter = ENCOUNTERS[f"civara_assessment_{class_id}"]
        assessor = encounter["enemy_party"][0]
        assert assessor["class_id"] == class_id
        # Same class, different habits: an Entity (while they are on) and a
        # kit that is not the default even without the Entity's move.
        assert assessor["entity_id"]
        moves = loaders.load_moves()
        kept = [m for m in assessor["move_ids"] if moves[m]["class_id"] != "entity"]
        assert kept != record["move_ids"]
        assert "civara_assessment_won" in encounter["rewards"]["flags"]


def test_every_battle_has_a_battlefield():
    # BattleStage: a painted battle_background, a named battle_backdrop, or
    # assets/battle/backgrounds/<location>.png. A missing one is a grey stage.
    # Encounters for places later chapters will build (Veyrhold, Caer Lumen)
    # cannot be reached yet; every reachable one must have a battlefield.
    for encounter_id, encounter in ENCOUNTERS.items():
        if encounter["location"] not in LOCATIONS and encounter["location"] != "hollow_court":
            continue
        location = LOCATIONS.get(encounter["location"], {})
        # Two fights on Route 01 name their own picture.
        picture = encounter.get("battle_backdrop")
        if picture:
            assert (GAME / f"assets/battle/backgrounds/{picture['image']}.png").is_file(), encounter_id
            continue
        backdrop = location.get("battle_backdrop", "")
        painted = (GAME / f"assets/environment/painted/fields_{encounter['location']}_battle.png").is_file()
        own = (GAME / f"assets/battle/backgrounds/{encounter['location']}.png").is_file() or encounter["location"] == "hollow_court"
        if not (location.get("battle_background") and painted) and not own:
            assert backdrop and (GAME / backdrop.removeprefix("res://")).is_file(), (encounter_id, encounter["location"])
