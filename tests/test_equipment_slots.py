"""Equipment slots (combat audit): main hand, off hand, armour and the
charm, summed in both engines; weapons can give the basic attack an element."""
from __future__ import annotations

import loaders
import party_combat as pc

MATRIX = {
    "longsword": {"warrior"}, "daggers": {"assassin"}, "bow": {"neutral", "assassin"},
    "shield": {"warrior", "neutral", "guardian"}, "staff": {"guardian", "sorcerer", "neutral", "mage"},
    "wand": {"mage", "sorcerer"}, "grimoire": {"mage", "sorcerer"}, "mace": {"warrior", "guardian"},
}


def test_gear_follows_the_class_matrix():
    gear = [g for g in loaders.load_equipment().values() if g["slot"] != "accessory"]
    kinds = {g["kind"] for g in gear}
    assert set(MATRIX) <= kinds
    for piece in gear:
        if piece["kind"] in MATRIX:
            assert set(piece["classes"]) == MATRIX[piece["kind"]], piece["id"]
    for slot in ("main_hand", "off_hand", "armour"):
        assert sum(g["slot"] == slot for g in gear) >= 2


def test_every_worn_slot_adds_up():
    data = pc.GameData.load()
    base = {"name": "Kai", "class_id": "warrior", "crest_id": "crimson_crest", "position": "front"}
    plain = pc.create_unit(base, "player", 0, data)
    geared = pc.create_unit(dict(base, equipment=["iron_longsword", "round_shield", "ridge_mail", "road_charm"]), "player", 0, data)
    assert geared.stat("atk") == plain.stat("atk") + 5
    assert geared.stat("def") == plain.stat("def") + 5 + 6
    assert geared.stat("spd") == plain.stat("spd") - 3


def test_weapon_element_reaches_the_basic_attack_only():
    data = pc.GameData.load()
    kai = pc.create_unit({"name": "Kai", "class_id": "warrior", "position": "front", "equipment": ["emberbrand"]}, "player", 0, data)
    basic = next(m for m in kai.moves if m["slot"] == "basic")
    other = next(m for m in kai.moves if m["slot"] == "gambit")
    assert kai.effective_move(basic)["element"] == "fire"
    assert kai.effective_move(other).get("element", "") == other.get("element", "")


def test_one_piece_per_slot():
    try:
        loaders.validate_build("test", {"equipment": ["iron_longsword", "emberbrand"]})
    except loaders.DataValidationError:
        return
    raise AssertionError("two main-hand pieces were accepted")
