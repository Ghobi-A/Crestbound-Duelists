"""Simulate the vertical slice's encounters with the party engine.

Runs each chapter encounter from data/encounters.yaml under the player
policies in party_combat.py (tactical, greedy, setup, random) with fixed
seeds, and reports win rate, rounds and HP left. Kai's build follows the
chapter: Unbonded on Route 01, in Greymere and through the Hollow Court
until the bond, Unsettled against the Sealed Choir, and each of the six
stabilised classes in Civara.

    python tools/slice_balance.py                 # every slice encounter
    python tools/slice_balance.py greymaw_den     # one encounter
    python tools/slice_balance.py --sims 400 --seed 7

The same functions feed the snapshot's vertical_slice section
(tools/generate_snapshot.py).
"""
from __future__ import annotations

import argparse
import math
import statistics
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import loaders  # noqa: E402
import party_combat as pc  # noqa: E402

CLASSES = ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
DEFAULT_CREST = {
    "warrior": "crimson_crest", "guardian": "azure_crest", "mage": "ember_crest",
    "sorcerer": "eclipse_crest", "assassin": "glass_crest", "neutral": "verdant_crest",
}
SLICE_PREFIXES = ("route01_", "greymaw", "greymere_", "court_", "civara_", "joey_")
# The supplies a player can have by each boss without grinding: Route 01's
# chest and the Squire's prize by Greymaw; the stair's pack, the Wisp pair's
# and the gallery's rewards by the Choir. Bosses are reported with and
# without them.
BOSS_SUPPLIES = {
    "greymaw_den": {"potion": 2},
    "court_sealed_choir": {"potion": 3, "clearwater": 1},
    "the_rejected": {"potion": 3, "hi_potion": 1, "clearwater": 1},
}


def kai_builds(encounter_id: str) -> dict[str, dict]:
    """Kai at this point in the chapter: {label: build}."""
    cast = loaders.load_cast()
    if encounter_id == "court_sealed_choir":
        # The Crest is stabilised in the Radial Chamber, just before the Choir.
        classes = loaders.load_classes()
        return {
            c: {"name": "Kai", "class_id": c, "crest_id": DEFAULT_CREST[c], "position": "back" if "backline" in classes[c]["tags"] else "front",
                "move_ids": classes[c]["move_ids"]}
            for c in CLASSES
        }
    if encounter_id == "the_rejected":
        # Hidden superboss: found after the Court, before or after Civara.
        classes = loaders.load_classes()
        builds = {"unsettled": {k: v for k, v in cast["kai_unsettled"].items() if k != "id"}}
        builds.update({
            c: {"name": "Kai", "class_id": c, "crest_id": DEFAULT_CREST[c], "position": "back" if "backline" in classes[c]["tags"] else "front",
                "move_ids": classes[c]["move_ids"]}
            for c in CLASSES
        })
        return builds
    if encounter_id.startswith("civara_"):
        # Kai stabilised the assessor's class, with its default kit.
        classes = loaders.load_classes()
        chosen = [c for c in CLASSES if encounter_id.endswith(c)] or CLASSES
        return {
            c: {"name": "Kai", "class_id": c, "crest_id": DEFAULT_CREST[c], "position": "back" if "backline" in classes[c]["tags"] else "front",
                "move_ids": classes[c]["move_ids"]}
            for c in chosen
        }
    return {"unbonded": {k: v for k, v in cast["kai_unbonded"].items() if k != "id"}}


def player_party(encounter: dict, kai: dict) -> list[dict]:
    """The party on the curve: everyone at the encounter's tuned level."""
    cast = loaders.load_cast()
    level = int(encounter.get("level", 1) or 1)
    builds = []
    for member in encounter.get("player_party") or ["kai"]:
        if isinstance(member, dict):
            build = dict(member)
        elif member == "kai":
            build = dict(kai)
        else:
            build = {k: v for k, v in cast[member].items() if k != "id"}
        build.setdefault("level", level)
        builds.append(build)
    return builds


def policies(seed: int) -> dict:
    return {
        "tactical": pc.tactical_policy,
        "greedy": pc.greedy_policy,
        "setup": pc.setup_policy,
        "random": pc.random_policy_factory(seed),
    }


def wilson_interval(wins: int, trials: int) -> list[float]:
    """Two-sided 95% Wilson score interval for independent seeded fights."""
    z = 1.959963984540054
    rate = wins / trials
    denom = 1 + z ** 2 / trials
    centre = (rate + z ** 2 / (2 * trials)) / denom
    radius = z * math.sqrt(rate * (1 - rate) / trials + z ** 2 / (4 * trials ** 2)) / denom
    return [round(max(0, centre - radius), 4), round(min(1, centre + radius), 4)]


def simulate(encounter_id: str, sims: int = 200, seed: int = 42, inventory: dict | None = None, max_rounds: int = 40) -> dict:
    data = pc.GameData.load()
    encounter = loaders.load_encounters()[encounter_id]
    results: dict = {}
    for label, kai in kai_builds(encounter_id).items():
        for policy_name in ("tactical", "greedy", "setup", "random"):
            wins, rounds, hp_left, actions = 0, [], [], {}
            timeouts = 0
            for i in range(sims):
                policy = policies(seed + i)[policy_name]
                battle = pc.Battle(encounter, player_party(encounter, kai), data, pc.Dice(seed * 100_003 + i), inventory or {})
                result = pc.run_battle(battle, policy, max_rounds)
                won = result["outcome"] == "victory"
                wins += won
                timeouts += result["outcome"] == "timeout"
                rounds.append(result["rounds"])
                if won:
                    kai_unit = battle.player_units[0]
                    hp_left.append(kai_unit.hp / kai_unit.max_hp)
                for event in result["log"]:
                    if event["type"] == "action_start" and event.get("actor") is battle.player_units[0]:
                        actions[event["label"]] = actions.get(event["label"], 0) + 1
            total = sum(actions.values()) or 1
            results[f"{label}/{policy_name}"] = {
                "wins": wins, "trials": sims, "timeouts": timeouts,
                "win_rate_ci95": wilson_interval(wins, sims),
                "win_rate": round(wins / sims, 3),
                "rounds_median": statistics.median(rounds),
                "hp_left_median": round(statistics.median(hp_left), 2) if hp_left else 0.0,
                "top_action_share": round(max(actions.values()) / total, 2) if actions else 0.0,
                "top_action": max(actions, key=actions.get) if actions else "",
            }
    return results


def slice_encounters() -> list[str]:
    return [eid for eid in loaders.load_encounters() if eid == "the_rejected" or eid.startswith(SLICE_PREFIXES)]


def shape(encounter: dict) -> str:
    """'1v2', '3v1' ...: the sides as authored."""
    return f"{len(encounter.get('player_party') or [1] * int(encounter['player_slots']))}v{len(encounter['enemy_party'])}"


def report(sims: int, seed: int) -> dict:
    """The snapshot's vertical_slice section: every chapter encounter under
    every policy, bosses also with their supplies (BOSS_SUPPLIES)."""
    encounters = loaders.load_encounters()
    rows = []
    for encounter_id in slice_encounters():
        encounter = encounters[encounter_id]
        for supplies in ([{}] + ([BOSS_SUPPLIES[encounter_id]] if encounter_id in BOSS_SUPPLIES else [])):
            for key, row in simulate(encounter_id, sims, seed, supplies).items():
                kit, policy = key.split("/")
                rows.append({"encounter": encounter_id, "name": encounter.get("name", encounter_id),
                             "shape": shape(encounter), "objective": encounter.get("objective", "defeat_all"),
                             "kit": kit, "policy": policy, "supplies": supplies, **row})
    return {"sims_per_policy": sims, "seed": seed, "policies": list(policies(seed)),
            "boss_supplies": BOSS_SUPPLIES, "rows": rows}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("encounters", nargs="*")
    parser.add_argument("--sims", type=int, default=200)
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()
    for encounter_id in args.encounters or slice_encounters():
        for supplies in [{}] + ([BOSS_SUPPLIES[encounter_id]] if encounter_id in BOSS_SUPPLIES else []):
            print(f"== {encounter_id}" + (f"  (supplies {supplies})" if supplies else ""))
            for key, row in simulate(encounter_id, args.sims, args.seed, supplies).items():
                print(f"  {key:22s} win {row['win_rate']:.0%}  rounds {row['rounds_median']:>4}  "
                      f"hp {row['hp_left_median']:.2f}  top {row['top_action']} {row['top_action_share']:.0%}")


if __name__ == "__main__":
    main()
