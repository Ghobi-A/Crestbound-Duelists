"""Elements and hybrid damage (combat audit part 2)."""
from __future__ import annotations

import loaders
from tests.test_resonance_arts import _battle


def test_element_weakness_and_resistance_stack_with_properties_within_bounds():
    data, battle, kai, foe = _battle("mage", "ember_crest")
    fireball = dict(data.moves["fireball"], property="")
    foe.affinity = {"weak": [], "resist": [], "weak_elements": ["fire"], "resist_elements": []}
    assert battle.affinity_factor(foe, fireball) == 1.2
    assert battle.affinity_of(foe, fireball) == "weak"
    foe.affinity = {"weak": [], "resist": [], "weak_elements": [], "resist_elements": ["fire"]}
    assert battle.affinity_factor(foe, fireball) == 0.85
    both = dict(fireball, property="arcane")
    foe.affinity = {"weak": ["arcane"], "resist": [], "weak_elements": ["fire"], "resist_elements": []}
    assert battle.affinity_factor(foe, both) == 1.5   # 1.3 x 1.2 capped at affinity_cap


def test_hybrid_blends_the_stronger_and_weaker_offence():
    data, battle, kai, foe = _battle("neutral", "verdant_crest")
    move = data.moves["thornlash"]
    phys = battle.offence_ratio(kai, foe, "physical")
    arc = battle.offence_ratio(kai, foe, "magical")
    expected = 0.7 * max(phys, arc) + 0.3 * min(phys, arc)
    plain = dict(move, move_type="physical")
    assert abs(battle.damage_base(kai, foe, move) / battle.damage_base(kai, foe, plain) - expected / phys) < 1e-9


def test_every_element_in_data_is_known():
    for move in loaders.load_moves().values():
        assert move.get("element", "fire") in loaders.ELEMENTS
