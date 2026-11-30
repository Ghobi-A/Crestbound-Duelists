"""The Rejected: the hidden superboss and the mechanics it introduced.

Covers the survive_lethal passive (Defy Rejection, Unnatural Persistence),
the Severed and Rejected statuses, the fight-only `player_passives`, and the
data that keeps the encounter a secret (no quest, no journal entry).
"""
from __future__ import annotations

import loaders
import party_combat as pc


def _data():
    return pc.GameData.load()


def _kai(**extra):
    build = {"name": "Kai", "class_id": "warrior", "crest_id": "crimson_crest", "position": "front"}
    build.update(extra)
    return build


def test_survive_lethal_leaves_one_hp_once_and_surges():
    data = _data()
    unit = pc.create_unit(_kai(passives=["defy_rejection"]), "player", 0, data)
    assert unit.survive_left == 1
    unit.take_damage(unit.max_hp * 5)
    assert unit.hp == 1 and unit.survived_pending
    battle = pc.Battle({"enemy_party": [], "objective": "defeat_all"}, [], data, pc.Dice(1))
    events: list = []
    battle._resolve_survival(unit, events)
    assert [e["type"] for e in events][:2] == ["survive_lethal", "resonance"]
    assert unit.resonance == 30
    assert {m["stat"] for m in unit.stat_mods} == {"atk", "mag"}
    unit.take_damage(10)
    assert unit.hp == 0, "only once per battle"


def test_unnatural_persistence_is_on_the_boss_only():
    data = _data()
    cast = loaders.load_cast()
    boss = pc.create_unit({k: v for k, v in cast["the_rejected"].items() if k != "id"}, "enemy", 0, data)
    assert boss.survive_left == 1
    plain = pc.create_unit(_kai(), "player", 0, data)
    assert plain.survive_left == 0


def test_severed_blocks_resonance_and_rejected_blocks_awaken():
    data = _data()
    unit = pc.create_unit(_kai(), "player", 0, data)
    unit.apply_status("severed", 2)
    assert unit.add_resonance_amount(40) == 0
    unit.remove_statuses(["severed"])
    assert unit.add_resonance_amount(100) > 0
    unit.apply_status("rejected", 1)
    assert not unit.awakening_ready()


def test_player_passives_are_granted_for_the_fight_only():
    data = _data()
    encounter = loaders.load_encounters()["the_rejected"]
    battle = pc.Battle(encounter, [_kai()], data, pc.Dice(3), {})
    assert battle.player_units[0].survive_left == 1
    assert "passives" not in _kai()


def test_the_encounter_stays_secret():
    encounter = loaders.load_encounters()["the_rejected"]
    assert encounter["hidden"] and encounter["hide_hp"] and encounter["silent_result"]
    assert encounter["defeat_return"]["spawn"] == "rejected_grave"
    assert encounter["rewards"]["passives"] == ["defy_rejection"]
    assert not encounter["rewards"].get("crowns")
    for quest in loaders.load_quests().values():
        assert "rejected" not in str(quest)


def test_random_play_never_wins_and_tactical_play_can():
    import sys
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
    import slice_balance
    rows = slice_balance.simulate("the_rejected", sims=20, seed=42, inventory=slice_balance.BOSS_SUPPLIES["the_rejected"])
    assert all(row["win_rate"] == 0 for key, row in rows.items() if key.endswith("/random"))
    assert any(row["win_rate"] > 0 for key, row in rows.items() if key.endswith("/tactical"))
