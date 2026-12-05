"""Range and rows (combat audit part 2): back-row and ranged-stance cuts to
close blows (capped), and contact retaliation that only close blows trigger."""
from __future__ import annotations

import loaders
import party_combat as pc
from tests.test_resonance_arts import _battle


def _ranged(data):
    return next(m for m in data.moves.values() if int(m.get("range", 1)) > int(data.cfg("melee_range")) and m.get("power", 0) > 0)


def test_back_row_and_ranged_stance_cut_close_blows_within_the_cap():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    slash = data.moves["power_slash"]
    plain = battle.damage_base(kai, foe, slash)
    foe.position = "back"
    assert abs(battle.damage_base(kai, foe, slash) / plain - data.cfg("back_row_melee_taken")) < 1e-9
    foe.ranged_stance = True
    expected = max(1 - data.cfg("range_mitigation_cap"), data.cfg("back_row_melee_taken") * data.cfg("ranged_stance_melee_taken"))
    assert abs(battle.damage_base(kai, foe, slash) / plain - expected) < 1e-9
    ranged = _ranged(data)
    far = battle.damage_base(kai, foe, ranged)
    foe.position, foe.ranged_stance = "front", False
    assert abs(battle.damage_base(kai, foe, ranged) - far) < 1e-9   # ranged moves ignore rows and stance


def test_a_ranged_move_sets_the_stance_until_round_end():
    data, battle, kai, foe = _battle("mage", "ember_crest")
    ranged = next(m for m in kai.moves if int(m.get("range", 1)) > 1 and m.get("slot") != "art")
    battle._execute_move(kai, {"actor": kai, "kind": "move", "move": ranged, "target": foe})
    assert kai.ranged_stance
    battle.end_round()
    assert not kai.ranged_stance


def test_thorns_answer_close_blows_only():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    foe.passive_effects.append({"passive": "Riven Spines", "effect": {"type": "contact_retaliation", "share": 0.2}})
    foe.hp = foe.max_hp = 9999
    battle.dice.roll = lambda: 0.0   # always hit
    events: list = []
    battle._land_hit(kai, foe, data.moves["power_slash"], "", False, events)
    thorns = [e for e in events if e["type"] == "counter" and e.get("source") == "thorns"]
    dealt = next(e["amount"] for e in events if e["type"] == "damage")
    assert thorns and thorns[0]["amount"] == max(1, int(dealt * 0.2))
    events = []
    battle._land_hit(kai, foe, _ranged(data), "", False, events)
    assert not any(e.get("source") == "thorns" for e in events)


def test_thorned_foes_and_phase_passives_in_data():
    cast = loaders.load_cast()
    assert "riven_spines" in cast["riven_husk"]["passives"]
    forsaken = cast["the_rejected"]["phases"][-1]
    assert forsaken["name"] == "Forsaken" and forsaken["passives"] == ["forsaken_thorns"]
    data = pc.GameData.load()
    unit = pc.create_unit({k: v for k, v in cast["the_rejected"].items() if k != "id"}, "enemy", 0, data)
    assert not any(e["effect"]["type"] == "contact_retaliation" for e in unit.passive_effects)
    pc._enter_phase(unit, len(unit.phases) - 1, data, [])
    assert any(e["effect"]["type"] == "contact_retaliation" for e in unit.passive_effects)


def test_thorns_never_fell_the_striker():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    foe.passive_effects.append({"passive": "Riven Spines", "effect": {"type": "contact_retaliation", "share": 1.0}})
    foe.hp = foe.max_hp = 9999
    kai.hp = 2
    events: list = []
    battle._land_hit(kai, foe, data.moves["power_slash"], "", False, events)
    assert kai.hp == 1
    kai.hp = 1
    events = []
    battle._land_hit(kai, foe, data.moves["power_slash"], "", False, events)
    assert kai.hp == 1 and not any(e.get("source") == "thorns" for e in events)
