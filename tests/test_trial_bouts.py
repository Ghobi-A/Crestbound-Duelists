"""Chapter Two's marked bouts: the examiner's sheet and the fights it judges."""
import copy
import sys
from pathlib import Path

import pytest

import loaders
import party_combat as pc

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import slice_balance as sb  # noqa: E402
import trial_balance as tb  # noqa: E402

SIMS = 24


@pytest.fixture(scope="module")
def data():
    return pc.GameData.load()


def _kai(class_id: str, level: int) -> dict:
    record = loaders.load_classes()[class_id]
    return {"name": "Kai", "class_id": class_id, "crest_id": sb.DEFAULT_CREST[class_id], "level": level,
            "position": "back" if "backline" in record["tags"] else "front", "move_ids": record["move_ids"]}


def _marks(encounter_id: str, class_id: str, player, data) -> list[dict]:
    encounter = loaders.load_encounters()[encounter_id]
    party = sb.player_party(encounter, _kai(class_id, encounter["level"]))
    results = []
    for seed in range(SIMS):
        battle, seen = tb.fight(encounter, party, data, seed, player)
        grades = {}
        for mark in encounter["assessment"]["marks"]:
            value = tb.measure(mark["measure"], battle, seen) + 0.0001
            grades[mark["id"]] = "good" if value >= mark["good"] else "fair" if value >= mark["fair"] else "poor"
        results.append({"won": battle.outcome() == "victory", "rounds": battle.rounds_completed(), "grades": grades})
    return results


def _share(results: list[dict], mark: str, grade: str) -> float:
    return sum(r["grades"][mark] == grade for r in results) / len(results)


# ── Rules ────────────────────────────────────────────────────────────

def test_falling_in_the_last_round_is_not_surviving(data):
    encounter = {"name": "count", "objective": "survive_assault", "objective_params": {"turns_required": 2},
                 "enemy_party": [{"name": "Foe", "class_id": "warrior", "crest_id": "", "entity_id": ""}]}
    battle = pc.Battle(encounter, [_kai("mage", 1)], data, pc.Dice(1), {})
    battle.round_number = 3
    assert battle.outcome() == "victory"
    battle.player_units[0].hp = 0
    assert battle.outcome() == "defeat"


def test_a_survival_fight_still_ends_when_the_count_runs_out(data):
    results = _marks("trial_practical_garrick", "warrior", tb.steady, data)
    assert all(r["won"] and r["rounds"] == 6 for r in results)


# ── The sheet's data ─────────────────────────────────────────────────

def _record() -> dict:
    return copy.deepcopy(loaders.load_encounters()["trial_practical_garrick"])


@pytest.mark.parametrize("spoil, message", [
    (lambda r: r.pop("defeat_return"), "both return and defeat_return"),
    (lambda r: r["assessment"].pop("examiner"), "title and an examiner"),
    (lambda r: r["assessment"].update(id=""), "assessment id"),
    (lambda r: r["assessment"].update(marks=[]), "one to four marks"),
    (lambda r: r["assessment"]["marks"].append(dict(r["assessment"]["marks"][0])), "unique"),
    (lambda r: r["assessment"]["marks"][0].update(measure="charm"), "measure must be one of"),
    (lambda r: r["assessment"]["marks"][0].update(good=0.1, fair=0.5), "0 < fair <= good"),
    (lambda r: r["assessment"]["marks"][0]["lines"].pop("fair"), "a line for each"),
    (lambda r: r["assessment"]["commendation"].update(good_marks=9), "commendation needs"),
])
def test_a_broken_sheet_fails_clearly(spoil, message):
    record = _record()
    loaders.validate_assessment("here", record)
    spoil(record)
    with pytest.raises(loaders.DataValidationError, match=message):
        loaders.validate_assessment("here", record)


def test_every_concluding_bout_leads_on_from_the_same_place_either_way():
    bouts = {k: v for k, v in loaders.load_encounters().items() if v.get("concludes")}
    assert len(bouts) == 8
    for encounter_id, record in bouts.items():
        assert record["return"]["location"] == record["defeat_return"]["location"], encounter_id
        assert set(record["defeat_return"]["flags"]) <= set(record["return"]["flags"]), encounter_id
        assert any(flag.endswith("_done") for flag in record["defeat_return"]["flags"]), encounter_id
        assert record["assessment"]["marks"], encounter_id


def test_rin_is_one_bout_in_six_measures():
    bouts = {c: loaders.load_encounters()[f"trial_duel_rin_{c}"] for c in sb.CLASSES}
    sheets = [record["assessment"] for record in bouts.values()]
    assert all(sheet == sheets[0] for sheet in sheets)
    flags = [loaders.assessment_flags(record["id"], record) for record in bouts.values()]
    assert all(f == flags[0] for f in flags) and "trial_duel_rin_bout_good" in flags[0] and "rin_impressed" in flags[0]


# ── What the marks reward ────────────────────────────────────────────

@pytest.mark.parametrize("class_id", sb.CLASSES)
def test_practical_one_rewards_listening_and_answering(class_id, data):
    steady = _marks("trial_practical_garrick", class_id, tb.steady, data)
    assert _share(steady, "control", "good") == 1 and _share(steady, "method", "good") > 0.8
    assert _share(_marks("trial_practical_garrick", class_id, tb.unguarded, data), "control", "poor") == 1
    assert _share(_marks("trial_practical_garrick", class_id, tb.turtle, data), "method", "poor") == 1


@pytest.mark.parametrize("class_id", sb.CLASSES)
def test_the_road_rewards_looking_after_the_casualty(class_id, data):
    protects = _marks("trial_practical_road", class_id, tb.DECOY_PLAYERS["protects"], data)
    chases = _marks("trial_practical_road", class_id, tb.DECOY_PLAYERS["chases decoy"], data)
    assert _share(protects, "method", "good") > 0.9 and _share(chases, "method", "poor") == 1
    assert _share(protects, "people", "good") > 0.6 and _share(chases, "people", "good") == 0


@pytest.mark.parametrize("class_id", sb.CLASSES)
def test_rin_wins_the_bout_but_not_every_time(class_id, data):
    """Good play makes Rin change hands; only some of it takes the bout."""
    encounter_id = f"trial_duel_rin_{class_id}"
    steady = _marks(encounter_id, class_id, tb.steady, data)
    assert _share(steady, "method", "good") > 0.9
    assert sum(r["won"] for r in steady) / SIMS < 0.5
    assert 6 <= sorted(r["rounds"] for r in steady)[SIMS // 2] <= 11
    novice = _marks(encounter_id, class_id, tb.novice, data)
    assert sum(r["won"] for r in novice) / SIMS < 0.45
