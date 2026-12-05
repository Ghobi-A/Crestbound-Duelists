"""Awakened kits (combat audit Part 4, Option B): a full gauge Awakens for
3 rounds and swaps the class kit for its three Awakened moves."""
from __future__ import annotations

import loaders
import party_combat as pc

from tests.test_resonance_arts import _battle


def _move(unit, move_id):
    return next(m for m in unit.command_moves() if m["id"] == move_id)


def test_every_class_has_three_awakened_moves_with_a_finisher():
    moves = loaders.load_moves()
    for record in loaders.load_classes().values():
        kit = record["awakened_move_ids"]
        assert sorted(moves[m]["slot"] for m in kit) == ["basic", "gambit", "signature"]
        assert all("awakened" in moves[m]["tags"] for m in kit)


def test_awakening_swaps_commands_for_three_rounds():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    normal = [m["id"] for m in kai.command_moves()]
    assert "crimson_cleave" not in normal
    kai.resonance = 100
    assert kai.awakening_ready()
    kai.awaken()
    assert kai.awakening_rounds_left == 3
    assert [m["id"] for m in kai.command_moves()] == ["crimson_cleave", "bloodrush", "headsmans_leap"]
    kai.awakening_rounds_left = 0
    assert [m["id"] for m in kai.command_moves()] == normal


def test_awaken_needs_the_full_gauge():
    data, battle, kai, foe = _battle("mage", "ember_crest")
    kai.resonance = 99
    assert not kai.awakening_ready()


def test_headsmans_leap_scales_with_missing_hp():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    leap = data.moves["headsmans_leap"]
    assert battle.kit_bonus(kai, foe, leap) == 0
    foe.hp = foe.max_hp // 4
    assert abs(battle.kit_bonus(kai, foe, leap) - 0.75) < 0.02


def test_final_glint_triples_below_thirty_percent():
    data, battle, kai, foe = _battle("assassin", "glass_crest")
    glint = data.moves["final_glint"]
    foe.hp = int(foe.max_hp * 0.29)
    assert battle.kit_bonus(kai, foe, glint) == 2.0


def test_event_horizon_counts_debuffs_and_worldroot_counts_moves():
    data, battle, kai, foe = _battle("sorcerer", "eclipse_crest")
    foe.apply_status("hexed", 2)
    foe.apply_stat_mod("def", -8, 2)
    assert abs(battle.kit_bonus(kai, foe, data.moves["event_horizon"]) - 0.6) < 1e-9
    kai.used_move_ids = ["a", "b", "c"]
    assert abs(battle.kit_bonus(kai, foe, data.moves["worldroot_verdict"]) - 0.45) < 1e-9


def test_void_chain_drains_and_seawall_crash_staggers():
    data, battle, kai, foe = _battle("sorcerer", "eclipse_crest")
    foe.crest = {"id": "x"}
    foe.resonance = 50
    events: list = []
    battle._land_hit(kai, foe, data.moves["void_chain"], "", False, events)
    assert foe.resonance == 20
    data, battle, kai, foe = _battle("guardian", "azure_crest")
    events = []
    battle._land_hit(kai, foe, data.moves["seawall_crash"], "", False, events)
    assert foe.staggered and any(e["type"] == "stagger" for e in events)


def test_regrowth_heals_the_party():
    data, battle, kai, foe = _battle("neutral", "verdant_crest")
    kai.resonance = 100
    kai.awaken()
    kai.hp = 10
    events = battle._execute_move(kai, {"actor": kai, "kind": "move", "move": _move(kai, "regrowth"), "target": kai})
    assert kai.hp == 10 + kai.max_hp // 4
    assert any(e["type"] == "heal" for e in events)


def test_flame_lance_ignores_resistance():
    data, battle, kai, foe = _battle("mage", "ember_crest")
    foe.affinity = {"weak": [], "resist": ["arcane"]}
    lance = data.moves["flame_lance"]
    plain = dict(lance, ignore_resist=False)
    assert battle.damage_multipliers(kai, foe, lance, "") > battle.damage_multipliers(kai, foe, plain, "")
