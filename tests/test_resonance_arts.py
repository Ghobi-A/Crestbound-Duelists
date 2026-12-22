"""Resonance as an ATB-style gauge: class Arts bought with Resonance, an
earlier Awaken that spends the gauge and makes Arts free and stronger, and
the Arts' own mechanics (lifesteal, Evasive, Deflecting)."""
from __future__ import annotations

import json
from pathlib import Path

import loaders
import party_combat as pc

ROOT = Path(__file__).resolve().parents[1]


def _battle(class_id: str, crest: str):
    data = pc.GameData.load()
    danfor = {k: v for k, v in loaders.load_cast()["danfor"].items() if k != "id"}
    kai = {"name": "Kai", "class_id": class_id, "crest_id": crest, "position": "front"}
    battle = pc.Battle({"enemy_party": [danfor], "objective": "defeat_all"}, [kai], data, pc.Dice(11), {})
    return data, battle, battle.player_units[0], battle.enemy_units[0]


def _art(unit):
    return next(m for m in unit.moves if m.get("slot") == "art")


def test_every_class_has_one_art_and_crest_bearers_carry_it():
    classes = loaders.load_classes()
    moves = loaders.load_moves()
    for class_id, record in classes.items():
        art = record["art_move"]
        assert moves[art]["slot"] == "art" and moves[art]["resonance_cost"] > 0
    data, battle, kai, foe = _battle("mage", "ember_crest")
    assert _art(kai)["id"] == "fireball"
    assert not any(m.get("slot") == "art" for m in foe.moves) or foe.crest


def test_art_needs_and_spends_resonance():
    data, battle, kai, foe = _battle("mage", "ember_crest")
    art = _art(kai)
    assert not kai.is_move_available(art)
    kai.resonance = art["resonance_cost"]
    assert kai.is_move_available(art)
    events = battle.execute({"actor": kai, "kind": "move", "move": art, "target": foe})
    assert any(e["type"] == "resonance_spent" for e in events)


def test_awaken_spends_the_gauge_and_makes_arts_free_and_stronger():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    art = _art(kai)
    kai.resonance = 100
    kai.awaken()
    assert kai.resonance == 0 and kai.awakening_active()
    assert kai.is_move_available(art) and kai.resonance_cost_of(art) == 0
    assert kai.effective_move(art)["power"] == art["awakened"]["power"]
    kai.awakening_rounds_left = 0
    assert kai.add_resonance_amount(10) == 10, "the gauge refills once the awakening ends"


def test_awaken_needs_a_full_gauge_and_lasts_three_rounds():
    for crest in loaders.load_crests().values():
        assert int(crest["awakening_condition"].get("min_resonance", 0)) == 100
        assert int(crest["awakening_effect"].get("duration", 0)) == 3


def test_siphon_heals_evasive_dodges_and_deflect_returns_damage():
    data, battle, kai, foe = _battle("assassin", "glass_crest")
    kai.hp = 40
    events: list = []
    battle._land_hit(kai, foe, _art(kai), "", False, events)
    assert not any(e["type"] == "lifesteal" for e in events) and kai.hp == 40
    foe.apply_stat_mod("def", -5, 2)
    events.clear()
    battle._land_hit(kai, foe, _art(kai), "", False, events)
    assert any(e["type"] == "lifesteal" for e in events) and kai.hp > 40
    foe.apply_status("deflecting", 2)
    events = []
    before = kai.hp
    battle._land_hit(kai, foe, kai.moves[0], "", False, events)
    assert any(e["type"] == "counter" for e in events) and kai.hp < before
    base = battle.damage_base(kai, foe, kai.moves[0])
    foe.statuses = []
    assert base < battle.damage_base(kai, foe, kai.moves[0])


def test_crest_is_chosen_before_the_choir_and_civara_confirms_it():
    chapter = json.loads((ROOT / "game/data/dialogue/chapter_one.json").read_text())
    choir = chapter["chamber_choir"]
    # Each Crest choice leads to a confirm; only "Yes" applies the class (and
    # plays its awakening), "choose again" returns to the six.
    pick = next(e for e in choir if any(str(c.get("next", "")).startswith("class_confirm_") for c in e.get("choices", [])))
    fight = next(i for i, e in enumerate(choir) if any(c.get("effects", {}).get("battle") == "court_sealed_choir" for c in e.get("choices", [])))
    assert choir.index(pick) < fight
    chosen = set()
    for choice in pick["choices"]:
        yes, again = chapter[choice["next"]][0]["choices"]
        chosen.add(yes["effects"]["class"])
        assert yes["effects"]["cinematic"] == "crest_awakening_" + yes["effects"]["class"]
        assert again["next"] == "class_choice" and "effects" not in again
    assert chosen == set(loaders.load_classes())
    confirm = [c for e in chapter["civara_classification"] for c in e.get("choices", []) if c.get("show_if", [""])[0].startswith("class_")]
    assert len(confirm) == 6


def test_greymere_fights_use_greymeres_battle_theme():
    encounters = loaders.load_encounters()
    for encounter_id in ("route01_rowan", "route01_squire", "route01_challenger", "route01_roadside", "joey_wager", "joey_spar"):
        assert encounters[encounter_id]["music"] == "greymere_battle"
    assert encounters["greymere_spar_danfor"]["music"] == "danfor_spar"
