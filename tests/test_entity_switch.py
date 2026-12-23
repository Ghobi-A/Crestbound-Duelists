"""Bonded Entities behind one switch (bonded_entities_enabled in
data/combat_config.yaml): off, no Duelist has one, its passive or its move,
and nobody is left short of a kit; on, everything they had comes back."""
from __future__ import annotations

import copy

import loaders
import party_combat as pc


def _data(on: bool):
    data = pc.GameData.load()
    data.config = {**copy.deepcopy(data.config), "bonded_entities_enabled": on}
    return data


BUILD = {"name": "Kai", "class_id": "warrior", "crest_id": "crimson_crest", "entity_id": "storm_lion", "position": "front"}


def test_off_removes_the_entity_its_passive_and_its_move():
    unit = pc.create_unit(BUILD, "player", 0, _data(False))
    assert not unit.entity and unit.entity_passive_type() == ""
    assert all(m["class_id"] != "entity" for m in unit.moves)


def test_on_brings_them_back():
    data = _data(True)
    unit = pc.create_unit(BUILD, "player", 0, data)
    assert unit.entity["id"] == "storm_lion"
    assert data.entities["storm_lion"]["granted_move"] in [m.get("id") or unit.move_id_of(m) for m in unit.moves]


def test_every_cast_member_keeps_a_whole_kit_while_they_are_off():
    data = _data(False)
    for name, build in loaders.load_cast().items():
        if not build.get("move_ids"):
            continue
        assert pc.create_unit(build, "enemy", 0, data).moves, name
    for name in ("almyra", "hale"):
        assert len(pc.create_unit(loaders.load_cast()[name], "player", 0, data).moves) >= 4, name


def test_no_story_opponent_is_left_without_a_move():
    data = _data(False)
    for encounter_id, encounter in loaders.load_encounters().items():
        for build in encounter["enemy_party"]:
            assert pc.create_unit(build, "enemy", 0, data).moves, encounter_id
