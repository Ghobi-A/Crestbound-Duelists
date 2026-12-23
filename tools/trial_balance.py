"""How each class fares in Chapter Two's marked bouts, and what the examiner writes.

Plays the Trial's encounters (data/encounters.yaml, ids beginning trial_ and
lower_civara_) with the party engine under several kinds of player, and prints
the win rate, rounds, health left, every mark's good/fair/poor split and how
often the examiner is impressed. Fixed seeds, no items.

    python tools/trial_balance.py                      # everything
    python tools/trial_balance.py trial_practical_road --sims 200
    python tools/trial_balance.py trial_duel_rin --level 7

The measures mirror game/scripts/battle/battle_marks.gd, which is what the
player is judged by; loaders.py lists them.
"""
from __future__ import annotations

import argparse
import collections
import random
import sys
from multiprocessing import Pool
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT), str(ROOT / "tools")]

import loaders  # noqa: E402
import party_combat as pc  # noqa: E402
import slice_balance as sb  # noqa: E402

PREFIXES = ("trial_", "lower_civara_")


# ── Kinds of player ──────────────────────────────────────────────────

def _helpless(unit) -> bool:
    return not unit.command_moves() or "protected" in unit.tags


def steady(_seed):
    """Reads the field: guards called blows, hits what hurts most."""
    return lambda unit, battle: pc._action(unit, "brace") if _helpless(unit) else pc.tactical_policy(unit, battle)


def novice(seed):
    """Guards a called blow three times in five and picks at random one turn in three."""
    rng = random.Random(seed)

    def policy(unit, battle):
        if _helpless(unit) or (pc.threatened_by_telegraph(unit, battle) and rng.random() < 0.6):
            return pc._action(unit, "brace")
        if rng.random() < 0.35:
            move = rng.choice([m for m in unit.command_moves() if unit.is_move_available(m)])
            return pc._action(unit, "move", move, unit if move.get("target_rule") == "self" else rng.choice(battle.living("enemy")))
        return pc.greedy_policy(unit, battle)
    return policy


def unguarded(_seed):
    """Always attacks, whatever is coming."""
    return lambda unit, battle: pc._action(unit, "brace") if _helpless(unit) else pc.greedy_policy(unit, battle)


def turtle(_seed):
    """Never lowers the guard."""
    return lambda unit, _battle: pc._action(unit, "brace")


def _aimed(at_decoys: bool):
    def policy(unit, battle):
        if _helpless(unit):
            return pc._action(unit, "brace")
        foes = [e for e in battle.living("enemy") if ("decoy" in e.tags) == at_decoys] or battle.living("enemy")
        options = [(pc._expected(unit, m, t, battle), m, t) for m in unit.command_moves()
                   if unit.is_move_available(m) and m.get("target_rule") != "self" for t in foes]
        best = max(options, key=lambda option: option[0], default=None)
        action = pc._action(unit, "move", best[1], best[2]) if best else pc._action(unit, "brace")
        if unit.awakening_ready():
            action["awaken"] = True
        return action
    return lambda _seed: policy


PLAYERS = {"steady": steady, "novice": novice, "unguarded": unguarded, "turtle": turtle}
DECOY_PLAYERS = {"protects": _aimed(False), "chases decoy": _aimed(True)}


# ── One fight, watched the way BattleMarks watches it ────────────────

def fight(encounter: dict, party: list, data, seed: int, player) -> tuple:
    battle = pc.Battle(encounter, party, data, pc.Dice(9000 + seed), {})
    seen: collections.Counter = collections.Counter()
    policy = player(seed)
    while not battle.outcome() and battle.round_number <= 40:
        actions = [policy(unit, battle) for unit in battle.living("player")] + battle.plan_enemy_actions()
        for action in battle.order_actions(actions):
            if battle.outcome():
                break
            if not action["actor"].is_alive():
                continue
            called = action.get("release") and action["actor"].team == "enemy"
            danger = any("decoy" not in foe.tags for foe in battle.living("enemy"))
            for event in battle.execute(action):
                if event["type"] == "damage" and event["target"].team == "enemy":
                    if danger:
                        seen["dealt"] += event["amount"]
                        seen["decoy"] += event["amount"] if "decoy" in event["target"].tags else 0
                elif event["type"] == "damage" and called:
                    seen["calls"] += 1
                elif event["type"] == "crest" and called and event["event"] == "telegraph_braced" and event["unit"].team == "player":
                    seen["braced"] += 1
        battle.end_round()
    return battle, seen


def measure(what: str, battle, seen) -> float:
    won = battle.outcome() == "victory"
    if what == "won":
        return float(won)
    if what == "rounds":
        return float("inf") if won else battle.rounds_completed() - 1
    if what == "calls_braced":
        return 1.0 if not seen["calls"] else seen["braced"] / seen["calls"]
    if what == "damage_dealt":
        return 1 - sum(max(0, u.hp) for u in battle.enemy_units) / sum(u.max_hp for u in battle.enemy_units)
    if what == "kai_hp":
        return battle.player_units[0].hp_ratio()
    if what == "ally_hp":
        return min([1.0] + [u.hp_ratio() for u in battle.player_units[1:]])
    if what == "phase":
        return max(u.phase_index + 1 for u in battle.enemy_units)
    if what == "focus":
        return 1.0 if not seen["dealt"] else 1 - seen["decoy"] / seen["dealt"]
    raise ValueError(what)


def report(job: tuple) -> str:
    encounter_id, class_id, level, sims = job
    data = pc.GameData.load()
    encounter = loaders.load_encounters()[encounter_id]
    record = loaders.load_classes()[class_id]
    level = level or int(encounter["level"])
    kai = {"name": "Kai", "class_id": class_id, "crest_id": sb.DEFAULT_CREST[class_id], "level": level,
           "position": "back" if "backline" in record["tags"] else "front", "move_ids": record["move_ids"]}
    party = sb.player_party(encounter, kai)
    sheet = encounter.get("assessment", {})
    decoys = any("decoy" in loaders.load_cast().get(str(foe.get("build")), {}).get("tags", []) for foe in encounter["enemy_party"])
    lines = [f"{encounter_id}  {class_id}  level {level}"]
    for name, player in {**PLAYERS, **(DECOY_PLAYERS if decoys else {})}.items():
        wins, praised, rounds, health = 0, 0, [], []
        grades: collections.Counter = collections.Counter()
        for seed in range(sims):
            battle, seen = fight(encounter, party, data, seed, player)
            wins += battle.outcome() == "victory"
            rounds.append(battle.rounds_completed())
            health.append(battle.player_units[0].hp_ratio())
            good = 0
            for mark in sheet.get("marks", []):
                value = measure(mark["measure"], battle, seen) + 0.0001
                grade = "good" if value >= mark["good"] else "fair" if value >= mark["fair"] else "poor"
                grades[mark["id"], grade] += 1
                good += grade == "good"
            praised += "commendation" in sheet and good >= sheet["commendation"]["good_marks"]
        marks = "  ".join(f"{mark['id']} " + "/".join(str(round(100 * grades[mark["id"], g] / sims)) for g in loaders.ASSESSMENT_GRADES)
                          for mark in sheet.get("marks", []))
        lines.append(f"   {name:13} wins {wins / sims:4.0%}  rounds {sorted(rounds)[sims // 2]:2}  health {sorted(health)[sims // 2]:.2f}"
                     + (f"  | {marks} | praised {praised / sims:.0%}" if marks else ""))
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("encounters", nargs="*", help="encounter ids or the beginnings of them")
    parser.add_argument("--sims", type=int, default=100)
    parser.add_argument("--level", type=int, default=0, help="Kai's level (default: the encounter's)")
    args = parser.parse_args()
    wanted = tuple(args.encounters) or PREFIXES
    jobs = []
    for encounter_id in loaders.load_encounters():
        if encounter_id.startswith(wanted) and encounter_id.startswith(PREFIXES):
            own = [c for c in sb.CLASSES if encounter_id.endswith("_" + c)]
            jobs += [(encounter_id, class_id, args.level, args.sims) for class_id in own or sb.CLASSES]
    with Pool() as pool:
        for text in pool.imap(report, jobs):
            print(text, flush=True)


if __name__ == "__main__":
    main()
