"""Character level and class mastery (data/progression.yaml): growth on
player builds, encounter-level scaling on foes, XP and mastery data."""
from __future__ import annotations

import loaders
import party_combat as pc


def test_player_growth_adds_the_class_rates_per_level():
    data = pc.GameData.load()
    growth = data.progression["growth"]["warrior"]
    one = pc.create_unit({"name": "Kai", "class_id": "warrior", "position": "front"}, "player", 0, data)
    six = pc.create_unit({"name": "Kai", "class_id": "warrior", "position": "front", "level": 6}, "player", 0, data)
    for stat, amount in growth.items():
        assert six.base_stats[stat] == one.base_stats[stat] + 5 * amount
    unbonded = loaders.load_cast()["kai_unbonded"]
    kai = pc.create_unit(dict(unbonded, level=3), "player", 0, data)
    assert kai.max_hp == unbonded["stats"]["hp"] + 2 * data.progression["growth"]["unbonded"]["hp"]


def test_encounter_level_scales_foes_but_not_their_speed():
    data = pc.GameData.load()
    wisp = {k: v for k, v in loaders.load_cast()["riven_wisp"].items() if k != "id"}
    kai = {"name": "Kai", "class_id": "warrior", "position": "front"}
    plain = pc.Battle({"enemy_party": [wisp]}, [kai], data, pc.Dice(1), {}).enemy_units[0]
    scaled = pc.Battle({"enemy_party": [wisp], "level": 5}, [kai], data, pc.Dice(1), {}).enemy_units[0]
    factor = 1 + data.progression["enemy_growth"] * 4
    assert scaled.base_stats["spd"] == plain.base_stats["spd"]
    assert scaled.base_stats["hp"] == int(plain.base_stats["hp"] * factor)


def test_xp_curve_and_slice_rewards_fit_the_level_cap():
    progression = loaders.load_progression()
    encounters = loaders.load_encounters()
    assert len(progression["xp_to_level"]) == progression["max_level"] - 1
    slice_xp = sum(e.get("rewards", {}).get("xp", 0) for e in encounters.values()
                   if e.get("rewards", {}).get("once", True))
    assert slice_xp < progression["xp_to_level"][-1]   # the slice never reaches the cap
    for record in encounters.values():
        assert 1 <= record.get("level", 1) <= progression["max_level"]


def test_every_class_has_five_mastery_moves_outside_its_kit():
    progression = loaders.load_progression()
    classes = loaders.load_classes()
    moves = loaders.load_moves()
    for class_id, record in classes.items():
        learned = progression["mastery"]["moves"][class_id]
        assert len(learned) == len(progression["mastery"]["rank_xp"]) == 5
        assert not set(learned) & set(record["move_ids"])
        assert all(moves[m]["class_id"] == class_id for m in learned)
