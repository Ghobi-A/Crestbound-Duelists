"""Awaken and the full gauge in the party game.

Awaken rides on an action instead of costing the turn: the Crest awakens,
then the chosen move resolves awakened. While Awakened every hit gains
awaken_power_bonus; a Crest bearer at a full gauge (100) is Resonant and gains
resonant_power_bonus until the gauge is spent. Values come from
data/combat_config.yaml.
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


def _mult(battle, kai, foe):
    return battle.damage_multipliers(kai, foe, kai.moves[0], "")


def test_full_gauge_is_resonant_and_hits_harder():
    data, battle, kai, foe = _battle()
    kai.resonance = 99
    base = _mult(battle, kai, foe)
    kai.resonance = 100
    assert kai.resonant()
    assert abs(_mult(battle, kai, foe) - base - data.cfg("resonant_power_bonus")) < 1e-6


def test_awaken_is_free_and_the_move_lands_awakened():
    data, battle, kai, foe = _battle()
    kai.resonance = 100
    kai.hp = kai.max_hp // 2   # Crimson's condition: below 70% HP
    assert kai.awakening_ready()
    base = _mult(battle, kai, foe) - data.cfg("resonant_power_bonus")
    events = battle.execute({"actor": kai, "kind": "move", "move": kai.moves[0], "target": foe, "awaken": True})
    types = [e["type"] for e in events]
    assert "awaken" in types and types.index("awaken") < max(i for i, t in enumerate(types) if t == "action_start")
    assert kai.awakening_active() and not kai.resonant()
    assert abs(_mult(battle, kai, foe) - base - data.cfg("awaken_power_bonus")) < 1e-6
    assert any(e["type"] == "damage" for e in events) or any(e["type"] == "miss" for e in events)


def test_awaken_flag_round_trips_through_replay_commands():
    _, battle, kai, foe = _battle()
    action = {"actor": kai, "kind": "move", "move": kai.moves[0], "target": foe, "awaken": True}
    assert pc.action_of(pc.command_of(action), kai, battle)["awaken"] is True
