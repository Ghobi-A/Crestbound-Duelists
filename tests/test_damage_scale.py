"""Foes that hit harder (data/encounters.yaml damage_scale)."""
from __future__ import annotations

import copy

import pytest

import loaders
import party_combat as pc
from tests.test_resonance_arts import _battle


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
