"""Brace in the party game: real protection with a payoff.

A braced Duelist takes brace_damage_multiplier of every hit that round (a
telegraph released into Brace is multiplied again); a hit that lands on a
fresh guard readies a Riposte (more damage on the next attack, plus
Resonance); a repeat Brace guards less and earns no Riposte; guard-breaking
moves ignore it. Values come from data/combat_config.yaml.
"""
from __future__ import annotations

import loaders
import party_combat as pc


def _battle():
    data = pc.GameData.load()
    cast = loaders.load_cast()
    danfor = {k: v for k, v in cast["danfor"].items() if k != "id"}
    kai = {"name": "Kai", "class_id": "warrior", "crest_id": "crimson_crest", "position": "front"}
    battle = pc.Battle({"enemy_party": [danfor], "objective": "defeat_all"}, [kai], data, pc.Dice(7), {})
    return data, battle, battle.player_units[0], battle.enemy_units[0]


def test_brace_halves_a_hit_and_quarters_a_telegraph():
    data, battle, kai, foe = _battle()
    move = foe.moves[0]
    open_hit = battle.damage_base(foe, kai, move)
    kai.brace()
    guarded = battle.damage_base(foe, kai, move)
    released = battle.damage_base(foe, kai, move, release=True)
    assert abs(guarded - open_hit * data.cfg("brace_damage_multiplier")) < 1e-6
    assert abs(released - guarded * data.cfg("telegraph_brace_multiplier")) < 1e-6


def test_guarded_hit_readies_a_riposte_that_the_next_attack_spends():
    data, battle, kai, foe = _battle()
    kai.brace()
    events: list = []
    battle._land_hit(foe, kai, foe.moves[0], "", False, events)
    assert any(e["type"] == "riposte" for e in events)
    assert kai.riposte_rounds == data.cfg("riposte_rounds")
    assert kai.resonance == data.cfg("riposte_resonance")
    strike = kai.moves[0]
    boosted = battle.damage_multipliers(kai, foe, strike, "")
    kai.riposte_rounds = 0
    plain = battle.damage_multipliers(kai, foe, strike, "")
    assert abs(boosted - plain - data.cfg("riposte_damage_bonus")) < 1e-6
    kai.riposte_rounds = 2
    battle._spend_riposte(kai, strike)
    assert kai.riposte_rounds == 0


def test_one_riposte_per_guard_and_it_lapses():
    data, battle, kai, foe = _battle()
    kai.brace()
    events: list = []
    battle._land_hit(foe, kai, foe.moves[0], "", False, events)
    battle._land_hit(foe, kai, foe.moves[0], "", False, events)
    assert sum(e["type"] == "riposte" for e in events) == 1
    for _ in range(int(data.cfg("riposte_rounds"))):
        kai.on_round_end()
    assert kai.riposte_rounds == 0


def test_repeat_brace_guards_less_and_earns_no_riposte():
    data, battle, kai, foe = _battle()
    kai.brace()
    kai.on_round_end()
    kai.brace()
    assert kai.brace_repeat and not kai.riposte_eligible
    guarded = battle.damage_base(foe, kai, foe.moves[0])
    kai.braced_rounds = 0
    open_hit = battle.damage_base(foe, kai, foe.moves[0])
    assert abs(guarded - open_hit * data.cfg("brace_repeat_damage_multiplier")) < 1e-6
    kai.braced_rounds = 1
    events: list = []
    battle._land_hit(foe, kai, foe.moves[0], "", False, events)
    assert not any(e["type"] == "riposte" for e in events)


def test_guard_break_ignores_brace_and_earns_no_riposte():
    data, battle, kai, foe = _battle()
    breaker = dict(foe.moves[0], tags=["guard_break"])
    open_hit = battle.damage_base(foe, kai, breaker)
    kai.brace()
    assert abs(battle.damage_base(foe, kai, breaker) - open_hit) < 1e-6
    events: list = []
    battle._land_hit(foe, kai, breaker, "", False, events)
    assert not any(e["type"] == "riposte" for e in events)
