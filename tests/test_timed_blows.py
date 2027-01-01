"""Timed blows and foes that hit harder (data/combat_config.yaml timed_*,
data/encounters.yaml damage_scale)."""
from __future__ import annotations

import copy

import pytest

import loaders
import party_combat as pc
from tests.test_resonance_arts import _battle


def _blow(timing: str, by_foe: bool = False):
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    attacker, target = (foe, kai) if by_foe else (kai, foe)
    battle.execute({"actor": attacker, "kind": "move", "move": data.moves["hilt_strike"], "target": target, "timing": timing})
    return data, target.max_hp - target.hp, target


def test_a_met_ring_makes_the_same_blow_land_harder_or_softer():
    plain, good, perfect = (_blow(t)[1] for t in ("", "good", "perfect"))
    assert 0 < plain < good < perfect
    plain, good, perfect = (_blow(t, by_foe=True)[1] for t in ("", "good", "perfect"))
    assert plain > good > perfect > 0


def test_a_perfect_strike_also_staggers():
    data, _, foe = _blow("perfect")
    assert foe.stagger == _blow("")[2].stagger + int(data.cfg("timed_perfect_stagger"))


def test_timing_never_outlives_its_blow():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    action = {"actor": kai, "kind": "move", "move": data.moves["hilt_strike"], "target": foe}
    battle.execute(dict(action, timing="perfect"))
    battle.execute(action)
    assert battle.timing_factor(kai) == 1.0


def test_damage_scale_multiplies_what_a_foe_deals():
    data, battle, kai, foe = _battle("warrior", "crimson_crest")
    move = data.moves["hilt_strike"]
    before = battle.damage_base(foe, kai, move)
    foe.damage_scale = 1.5
    assert battle.damage_base(foe, kai, move) == pytest.approx(before * 1.5)


@pytest.mark.parametrize("bad", [0, -1, "hard"])
def test_a_bad_damage_scale_is_refused(monkeypatch, bad):
    encounters = copy.deepcopy(list(loaders.load_encounters().values()))
    records = {record["id"]: record for record in encounters}
    records["court_stair_wisp"]["enemy_party"][0]["damage_scale"] = bad
    monkeypatch.setattr(loaders, "_load_records", lambda *args: records)
    with pytest.raises(loaders.DataValidationError, match="damage_scale"):
        loaders._encounters.__wrapped__()


def test_a_quest_step_with_an_unquoted_comma_is_refused(monkeypatch):
    records = {"q": {"name": "q", "kind": "side", "summary": "s", "steps": [
        {"id": "a", "text": "Do it again", "faster.": None, "flag": "f"}]}}
    monkeypatch.setattr(loaders, "_load_records", lambda *args: records)
    with pytest.raises(loaders.DataValidationError, match="quotes"):
        loaders._quests.__wrapped__()
