"""Boss Resonance Arts: a Crestless boss fills its own gauge.

A build's `resonance_gain` (Crestless builds only) names the events that fill
the gauge; the boss spends it on its Art the moment it can pay, ahead of its
rotation. Crested units are unchanged.
"""
from __future__ import annotations

import pytest

import loaders
import party_combat as pc


def _boss(cast_id: str):
    data = pc.GameData.load()
    build = {k: v for k, v in loaders.load_cast()[cast_id].items() if k != "id"}
    return data, build


@pytest.mark.parametrize("cast_id,art", [
    ("greymaw", "greymaw_old_blood"),
    ("sealed_choir", "choir_final_verse"),
    ("the_rejected", "rejected_unmaking"),
])
def test_each_gauge_boss_carries_an_art_it_can_pay_for(cast_id, art):
    data, build = _boss(cast_id)
    assert build["resonance_gain"]
    assert any(art in phase.get("move_ids", []) for phase in build["phases"])
    assert 0 < data.moves[art]["resonance_cost"] <= 100


def test_a_crestless_gauge_fills_only_on_its_named_events():
    data, build = _boss("the_rejected")
    boss = pc.create_unit(build, "enemy", 0, data)
    battle = pc.Battle({"enemy_party": [], "objective": "defeat_all"}, [], data, pc.Dice(1))
    assert battle._gain_for(boss, "hit_landed") == build["resonance_gain"]["hit_landed"]
    assert battle._gain_for(boss, "varied_move") == 0, "no generic fallback for a gauge"
    plain = pc.create_unit({"name": "Grunt", "class_id": "warrior"}, "enemy", 0, data)
    assert battle._gain_for(plain, "hit_landed") == 0, "no Crest, no gauge: unchanged"


def test_a_full_gauge_preempts_the_rotation_and_is_spent():
    data, build = _boss("the_rejected")
    kai = {"name": "Kai", "class_id": "warrior", "crest_id": "crimson_crest", "position": "front"}
    battle = pc.Battle({"enemy_party": [build], "objective": "defeat_all"}, [kai], data, pc.Dice(5), {})
    boss = battle.enemy_units[0]
    boss.resonance = 100
    index = boss.rotation_index
    action = pc.choose_action(boss, battle)
    assert pc.Unit.move_id_of(action["move"]) == "rejected_unmaking"
    assert boss.rotation_index == index, "the rotation waits for the Art"
    events = battle._execute_move(boss, action)
    assert any(e["type"] == "resonance_spent" for e in events)
    assert boss.resonance == 0


def test_resonance_gain_is_rejected_on_a_crested_build():
    with pytest.raises(loaders.DataValidationError):
        loaders.validate_build("test", {"crest_id": "crimson_crest", "resonance_gain": {"hit_landed": 5}})
    with pytest.raises(loaders.DataValidationError):
        loaders.validate_build("test", {"resonance_gain": {"not_an_event": 5}})
