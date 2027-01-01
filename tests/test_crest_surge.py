"""Close to falling, Kai's Crest answers by itself (passives.yaml crest_surge)."""

import re
from pathlib import Path

import pytest

import loaders
import party_combat as pc

ROOT = Path(__file__).resolve().parents[1]
DATA = pc.GameData.load()


def _effect(passive_id):
    return DATA.passives[passive_id]["effects"][0]


def _battle(cast_id, passives=None, **extra):
    build = {k: v for k, v in DATA.cast[cast_id].items() if k != "id"}
    if passives is not None:
        build["passives"] = passives
    foe = {k: v for k, v in DATA.cast["riven_husk"].items() if k != "id"}
    battle = pc.Battle({"name": "t", "enemy_party": [foe]}, [dict(build, **extra)], DATA, pc.Dice(3))
    return battle, battle.player_units[0]


def _hurt_to(unit, share):
    unit.hp = int(unit.max_hp * share)


def test_the_court_lends_him_its_crest_and_takes_it_back():
    battle, kai = _battle("kai_unbonded", ["it_answers"])
    effect, own = _effect("it_answers"), [m["id"] for m in kai.moves]
    assert not kai.crest
    _hurt_to(kai, effect["below"] - 0.05)
    before, events = kai.hp, []
    battle._check_surges(events)
    form = DATA.cast[effect["form"]]
    assert [e["type"] for e in events] == ["surge", "awaken", "heal"]
    assert kai.awakening_active() and [m["id"] for m in kai.command_moves()] == form["move_ids"]
    assert kai.hp == before + int(kai.max_hp * effect["mend"])
    for turn in range(effect["rounds"]):
        battle.end_round()
        assert kai.awakening_active(), turn   # the rest of this round, then `rounds` full ones
    ended = battle.end_round()
    assert "surge_end" in [e["type"] for e in ended]
    assert not kai.crest and kai.resonance == 0 and [m["id"] for m in kai.moves] == own


def test_it_answers_once_and_only_when_he_is_close_to_falling():
    battle, kai = _battle("kai_unbonded", ["it_answers"])
    events = []
    _hurt_to(kai, 0.9)
    battle._check_surges(events)
    kai.hp = 0
    battle._check_surges(events)
    assert events == []
    _hurt_to(kai, 0.1)
    battle._check_surges(events)
    for _ in range(6):
        battle.end_round()
    _hurt_to(kai, 0.1)
    again = []
    battle._check_surges(again)
    assert again == []


def test_once_bonded_his_gauge_is_neither_needed_nor_spent():
    battle, kai = _battle("kai_unsettled")
    kai.resonance = 70
    _hurt_to(kai, 0.2)
    battle._check_surges([])
    assert kai.awakening_active() and kai.resonance == 70 and kai.surge_return is None
    # It was this battle's awakening.
    kai.resonance = 100
    assert not kai.awakening_ready()
    battle, kai = _battle("kai_unsettled")
    kai.resonance = 100
    kai.awaken()
    _hurt_to(kai, 0.2)
    events = []
    battle._check_surges(events)
    assert events == []


def test_the_rejected_undoes_even_a_settled_crest():
    def settled(passives):
        build = {"name": "Kai", "class_id": "mage", "crest_id": "ember_crest", "position": "front", "passives": passives}
        battle = pc.Battle({"name": "t", "enemy_party": []}, [build], DATA, pc.Dice(3))
        return battle, battle.player_units[0]

    battle, kai = settled(["pattern_undone"])
    own, form = [m["id"] for m in kai.moves], DATA.cast["kai_unsettled"]
    _hurt_to(kai, 0.2)
    battle._check_surges([])
    assert kai.crest["id"] == form["crest_id"] and [m["id"] for m in kai.command_moves()] == form["move_ids"]
    for _ in range(_effect("pattern_undone")["rounds"] + 1):
        battle.end_round()
    assert kai.crest["id"] == "ember_crest" and [m["id"] for m in kai.moves] == own
    # Without `unsettles` a Crest of his own simply awakens.
    battle, kai = settled(["ridge_answers"])
    _hurt_to(kai, 0.2)
    battle._check_surges([])
    assert kai.crest["id"] == "ember_crest" and kai.awakening_active()


def test_the_wolf_and_the_rejected_wake_it_too():
    encounters = loaders.load_encounters()
    bearers = {i for i, e in encounters.items() for p in e.get("player_passives", []) if DATA.passives[p]["effects"][0]["type"] == "crest_surge"}
    assert bearers == {"greymaw_den", "the_rejected"}


def test_rejection_silences_it():
    battle, kai = _battle("kai_unsettled")
    kai.apply_status("rejected", 2)
    _hurt_to(kai, 0.2)
    events = []
    battle._check_surges(events)
    assert events == []


def test_it_belongs_to_kai_from_the_hollow_court_until_civara():
    cast = loaders.load_cast()
    stages = re.search(r"const STORY_STAGES := \[(.*?)\]", (ROOT / "game/scripts/core/game_state.gd").read_text(encoding="utf-8")).group(1)
    for build in cast.values():
        assert set(build.get("stage_passives", {})) <= set(re.findall(r'"(\w+)"', stages))
    assert cast["kai_unbonded"]["stage_passives"] == {"incident": ["it_answers"]} and not cast["kai_unbonded"].get("passives")
    bearers = {cast_id for cast_id, build in cast.items() if "unsteady_crest" in build.get("passives", [])}
    assert bearers == {"kai_unsettled"}


def test_it_saves_a_fight_he_would_have_lost():
    encounter = loaders.load_encounters()["court_stair_pair"]
    build = {k: v for k, v in DATA.cast["kai_unbonded"].items() if k != "id"}
    wins = {}
    for passives in ([], ["it_answers"]):
        outcomes = [pc.run_battle(pc.Battle(encounter, [dict(build, level=3, current_hp=68, passives=passives)], DATA, pc.Dice(seed)), pc.tactical_policy)["outcome"]
                    for seed in range(60)]
        wins[bool(passives)] = outcomes.count("victory")
    assert wins[True] > wins[False] + 15


@pytest.mark.parametrize("broken", [{"below": 0}, {"rounds": 0}, {"mend": 2}, {"line": ""}])
def test_bad_surge_data_is_refused(monkeypatch, broken):
    records = {"p": {"name": "p", "description": "", "effects": [dict(_effect("it_answers"), **broken)]}}
    monkeypatch.setattr(loaders, "_load_records", lambda *args: records)
    with pytest.raises(loaders.DataValidationError, match="crest_surge"):
        loaders._passives.__wrapped__()
