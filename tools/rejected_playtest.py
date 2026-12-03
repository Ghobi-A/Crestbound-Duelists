"""Paired-seed sensitivity study. Run from the repository root."""
import json
import random
import statistics
from collections import Counter
from pathlib import Path

import slice_balance as sb
from generate_combat_parity import record_scenario

pc = sb.pc


def play(seed, build, inventory, mode, cap, data, encounter):
    battle = pc.Battle(encounter, sb.player_party(encounter, build), data, pc.Dice(seed), inventory.copy())
    decisions = random.Random(seed)
    random_move = pc.random_policy_factory(seed)

    def choose(unit, state):
        action = pc.tactical_policy(unit, state)
        if mode == "miss_half_braces" and action["kind"] == "brace" and decisions.random() < .5:
            replacement = pc.greedy_policy(unit, state)
            if action.get("awaken"):
                replacement["awaken"] = True
            action = replacement
        elif mode == "one_in_four_random" and decisions.random() < .25:
            action = random_move(unit, state)
        if mode == "never_awaken" or (mode == "delay_until_round_16" and state.round_number < 16):
            action.pop("awaken", None)
        return action

    outcome = pc.run_battle(battle, choose, cap)
    return outcome


def main():
    data = pc.GameData.load()
    encounter = sb.loaders.load_encounters()["the_rejected"]
    records = []
    replays = []
    for name, build in sb.kai_builds("the_rejected").items():
        for inventory_name, inventory in [("empty", {}), ("legacy_fixture", sb.BOSS_SUPPLIES["the_rejected"]),
                                          ("quick", sb.loaders.load_quick_battle_inventory())]:
            modes = ["tactical"]
            if name == "warrior":
                modes += ["miss_half_braces", "delay_until_round_16", "one_in_four_random", "never_awaken"]
            for mode in modes:
                for cap in ([40, 80] if mode == "tactical" else [40]):
                    counts = Counter()
                    durations = []
                    for seed in range(70000, 70100):
                        result = play(seed, build, inventory, mode, cap, data, encounter)
                        counts[result["outcome"]] += 1
                        durations.append(result["rounds"])
                        if seed == 70000 and inventory_name == "legacy_fixture" and mode == "tactical" and cap == 40:
                            replays.append(record_scenario(dict(id=f"rejected_{name}", seed=seed, players=[build],
                                                               enemies=encounter["enemy_party"], inventory=inventory,
                                                               player_passives=encounter["player_passives"],
                                                               objective=encounter["objective"],
                                                               battlefield_effect=encounter.get("battlefield_effect", {}))))
                    records.append(dict(build=name, inventory=inventory_name, policy=mode, cap=cap,
                                        outcomes=dict(counts), median_rounds=statistics.median(durations),
                                        win_ci95=sb.wilson_interval(counts["victory"], len(durations))))
    out = Path(__file__).resolve().parents[1] / "results/playtest"
    (out / "sensitivity.json").write_text(json.dumps(records, indent=2) + "\n")
    (out / "seed70000-replays.json").write_text(json.dumps({"scenarios": replays}, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
