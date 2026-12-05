"""Status effects (combat audit part 2): Burn's ATK penalty, escalating
Poison, Petrified's failure chance and stone skin, Frostbound, Wounded,
reapplication immunity and status resistance."""
from __future__ import annotations

import loaders
from tests.test_resonance_arts import _battle


def _apply(battle, actor, target, status, duration=2, value=0):
    events: list = []
    battle._apply_status(actor, target, {"status": status, "duration": duration, "value": value}, events)
    return events


def test_burn_lowers_attack_and_frost_lowers_speed():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    atk, spd = foe.stat("atk"), foe.stat("spd")
    _apply(battle, kai, foe, "scorched", value=5)
    _apply(battle, kai, foe, "frostbound")
    assert foe.stat("atk") == int(atk * 0.85) and foe.stat("spd") == int(spd * 0.85)


def test_poison_escalates_and_refresh_keeps_the_step():
    data, battle, kai, foe = _battle("assassin", "glass_crest")
    _apply(battle, kai, foe, "poison", duration=4)
    status = next(s for s in foe.statuses if s["name"] == "poison")
    ticks = [battle.dot_amount(foe, status) for _ in range(3)]
    assert ticks == [int(foe.max_hp * share) for share in (0.02, 0.04, 0.06)]
    _apply(battle, kai, foe, "poison", duration=4)
    assert status["step"] == 3


def test_poison_is_capped_on_bosses():
    data, battle, kai, foe = _battle("assassin", "glass_crest")
    foe.tags.append("boss")
    status = {"name": "poison", "turns": 4, "value": 0, "step": 3}
    assert battle.dot_amount(foe, status) == int(foe.max_hp * 0.04)


def test_petrified_halves_damage_and_then_cannot_return_at_once():
    data, battle, kai, foe = _battle("sorcerer", "eclipse_crest")
    plain = foe.damage_taken_multiplier()
    _apply(battle, kai, foe, "petrified", duration=1)
    assert foe.damage_taken_multiplier() == plain * 0.5
    while foe.has_status("petrified"):
        foe.on_round_end()
    _apply(battle, kai, foe, "petrified", duration=1)
    assert not foe.has_status("petrified")


def test_petrified_can_make_a_move_fail():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    kai.apply_status("petrified", 3)
    battle.dice.roll = lambda: 0.0
    move = next(m for m in kai.moves if m["slot"] == "basic")
    events = battle._execute_move(kai, {"actor": kai, "kind": "move", "move": move, "target": foe})
    assert any(e["type"] == "blocked" and e["reason"] == "Petrified" for e in events)


def test_wounded_halves_healing():
    data, battle, kai, foe = _battle("guardian", "azure_crest")
    kai.hp = 10
    kai.apply_status("wounded", 2)
    kai.heal(20)
    assert kai.hp == 20


def test_status_resist_can_shrug_off_a_status():
    data, battle, kai, foe = _battle("sorcerer", "eclipse_crest")
    foe.status_resist = 0.5
    battle.dice.roll = lambda: 0.1
    events = _apply(battle, kai, foe, "hexed")
    assert not foe.has_status("hexed") and events[0]["type"] == "resisted"


def test_panacea_cures_stone():
    items = loaders.load_items()
    assert "petrified" in items["panacea"]["battle_effect"]["statuses"]
