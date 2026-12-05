"""Stagger gauge (combat audit part 2): hits fill an enemy's gauge, a full
gauge Breaks it (next action lost, wind-up shattered, hits land harder)."""
from __future__ import annotations

from tests.test_resonance_arts import _battle


def test_hits_fill_the_gauge_and_a_full_gauge_breaks():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    move = data.moves["power_slash"]
    cfg = data.cfg
    events: list = []
    battle._build_stagger(foe, move, "", events)
    assert foe.stagger == int(cfg("stagger_hit"))
    battle._build_stagger(foe, move, "weak", events)
    assert foe.stagger == int(cfg("stagger_hit")) + int(cfg("stagger_weak"))
    foe.stagger = 99
    foe.pending = {"move": move, "target": kai, "due_round": 9, "delayed": False}
    battle._build_stagger(foe, move, "", events)
    assert foe.broken_rounds == 1 and foe.stagger == 0 and foe.pending is None
    assert events[-1]["type"] == "broken"


def test_broken_foe_loses_its_action_and_takes_more_damage():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    move = data.moves["power_slash"]
    plain = battle.damage_base(kai, foe, move)
    foe.broken_rounds = 1
    assert abs(battle.damage_base(kai, foe, move) / plain - data.cfg("stagger_broken_damage")) < 1e-9
    events = battle.execute({"actor": foe, "kind": "move", "move": foe.moves[0], "target": kai})
    assert events[0]["label"] == "Broken"
    battle.end_round()
    assert foe.broken_rounds == 0


def test_bosses_fill_slower_and_the_gauge_drains_without_hits():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    foe.tags.append("boss")
    battle._build_stagger(foe, data.moves["power_slash"], "", [])
    assert foe.stagger == int(data.cfg("stagger_hit") * data.cfg("stagger_boss_rate"))
    foe.stagger = 30
    foe.hit_this_round = False
    battle.end_round()
    assert foe.stagger == 30 - int(data.cfg("stagger_decay"))
