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


# ── Counterblow: what the guard earns Kai before he has a Crest ──────

def _unbonded():
    data = pc.GameData.load()
    cast = loaders.load_cast()
    builds = [{k: v for k, v in cast[name].items() if k != "id"} for name in ("kai_unbonded", "danfor")]
    battle = pc.Battle({"enemy_party": [builds[1]], "objective": "defeat_all"}, [builds[0]], data, pc.Dice(7), {})
    return data, battle, battle.player_units[0], battle.enemy_units[0]


def _offered(kai):
    return [kai.move_id_of(m) for m in kai.command_moves()]


def test_a_held_guard_turns_strike_into_counterblow():
    data, battle, kai, foe = _unbonded()
    assert "kai_strike" in _offered(kai) and "counterblow" not in _offered(kai)
    kai.brace()
    battle._land_hit(foe, kai, foe.moves[0], "", False, [])
    offered = _offered(kai)
    assert "counterblow" in offered and "kai_strike" not in offered
    # One move changes; the rest of the kit stays in its place.
    assert len(offered) == len(kai.moves)
    counter = kai.command_moves()[offered.index("counterblow")]
    assert counter["staggers"] and counter["power"] > data.moves["kai_strike"]["power"]
    battle._spend_riposte(kai, counter)
    assert "kai_strike" in _offered(kai)


def test_back_to_back_braces_earn_no_counterblow():
    _data, battle, kai, foe = _unbonded()
    kai.brace()
    kai.brace_streak = 1
    kai.brace()
    battle._land_hit(foe, kai, foe.moves[0], "", False, [])
    assert "counterblow" not in _offered(kai)


def test_counterblow_is_never_learned_or_equipped():
    kits = [m for record in loaders.load_classes().values()
            for m in [*record["move_ids"], *record.get("unlockable_moves", [])]]
    kits += [m for build in loaders.load_cast().values() for m in build.get("move_ids", [])]
    assert "counterblow" not in kits
    assert [b for b in loaders.load_cast().values() if b.get("riposte_moves")] == [loaders.load_cast()["kai_unbonded"]]
