"""Fast tests for the Monte Carlo simulation harness in simulation.py."""

from __future__ import annotations

import csv
import random

from models import ClassName, create_unit
from simulation import (
    LOG_FIELDNAMES,
    compare_policies,
    compute_averages,
    export_battle_logs,
    generate_win_matrix,
    run_matchup,
)


def test_run_matchup_small():
    result = run_matchup(ClassName.WARRIOR, ClassName.MAGE, n_sims=20, policy_name="greedy")
    assert result["n_sims"] == 20
    assert result["wins_a"] + result["wins_b"] == 20
    assert result["win_rate_a"] + result["win_rate_b"] == 100.0
    assert result["avg_turns"] >= 1


def test_run_matchup_collects_logs_when_requested():
    result = run_matchup(
        ClassName.ASSASSIN, ClassName.GUARDIAN, n_sims=5,
        policy_name="random", log_actions=True,
    )
    assert len(result["logs"]) >= 5


def test_compute_averages_small_matrix():
    classes = list(ClassName)
    # Build a fake symmetric matrix: everything 50%.
    matrix = {(a, b): 50.0 for a in classes for b in classes}
    avgs = compute_averages(matrix)
    assert set(avgs) == set(classes)
    assert all(v == 50.0 for v in avgs.values())


def test_export_battle_logs_creates_valid_csv(tmp_path):
    out = tmp_path / "logs.csv"
    export_battle_logs(ClassName.SORCERER, ClassName.GUARDIAN, 3, "greedy", str(out))
    assert out.exists()
    with out.open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    assert len(rows) >= 3  # at least one action per battle
    assert set(rows[0]) == set(LOG_FIELDNAMES)
    sims = {row["sim"] for row in rows}
    assert sims == {"1", "2", "3"}
    for row in rows:
        assert row["winner"]
        assert int(row["total_turns"]) >= 1


def test_seeded_results_do_not_depend_on_worker_count():
    def run(workers):
        return (
            generate_win_matrix(20, "lookahead", verbose=False, seed=7, workers=workers),
            compare_policies("greedy", "random", 20, verbose=False, seed=7, workers=workers),
        )

    assert run(1) == run(2)


def test_serial_run_restores_global_random_state():
    random.seed(3)
    before = random.getstate()
    generate_win_matrix(2, verbose=False, seed=7, workers=1)
    assert random.getstate() == before


def test_clone_is_independent_of_the_original():
    unit = create_unit(ClassName.WARRIOR)
    unit.hp = 0  # a knocked-out unit must stay knocked out
    unit.apply_stat_mod("atk", 5)
    unit.apply_status("hexed", 2)
    unit.cooldowns["x"] = 1
    twin = unit.clone()
    assert twin == unit

    twin.stat_modifiers[0].amount = 9
    twin.status_effects[0].turns_remaining = 9
    twin.cooldowns["x"] = 9
    twin.apply_stat_mod("def", -3)
    assert (unit.stat_modifiers[0].amount, len(unit.stat_modifiers)) == (5, 1)
    assert unit.status_effects[0].turns_remaining == 2
    assert unit.cooldowns == {"x": 1}
