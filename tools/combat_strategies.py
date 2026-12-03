"""Evaluate named player decisions through the party engine, with per-round telemetry."""
from collections import Counter, defaultdict
import argparse
import math
import json
from statistics import median
from pathlib import Path

import slice_balance as sb

pc = sb.pc
POLICIES = ("random", "aggressive", "defensive", "competent", "specialist", "conserve")
ECONOMIES = ("art_first", "hold_full", "immediate", "phase_two", "never")


def specialist(unit, battle, base):
    if base["kind"] != "move":
        return base
    enemies = battle.living("enemy")
    foe = base.get("target") if base.get("target") in enemies else enemies[0]
    wanted = {
        "warrior": "armor_break" if foe.is_braced() or not foe.has_debuff() else "reckless_charge",
        "mage": "fireball" if len(enemies) > 1 else ("overload" if foe.has_debuff() else "mind_pierce"),
        "assassin": "siphon_edge" if unit.hp_ratio() < .75 else ("lethal_edge" if foe.has_debuff() else "cripple"),
        "guardian": "aegis_rebuke" if unit.hp_ratio() < .7 else "avalanche",
        "sorcerer": "voidfire" if foe.has_status("hexed") else "hex",
        "neutral": "wild_card" if unit.last_move_id == "hybrid_strike" else "hybrid_strike",
    }.get(unit.class_id)
    for move in unit.moves:
        if move["id"] == wanted and unit.is_move_available(move):
            target = unit if move.get("target_rule") == "self" else foe
            return dict(base, move=move, target=target)
    return base


def strategy(name, seed):
    random_policy = pc.random_policy_factory(seed)
    def choose(unit, battle):
        if name == "random":
            return random_policy(unit, battle)
        if name == "aggressive":
            return pc.greedy_policy(unit, battle)
        base = pc.tactical_policy(unit, battle)
        if name == "specialist":
            return specialist(unit, battle, base)
        if name == "defensive" and base["kind"] == "move" and unit.hp_ratio() < .5 and not unit.riposte_rounds:
            return dict(base, kind="brace", move={}, target=None)
        if name == "conserve" and base["kind"] == "item" and unit.hp_ratio() > .2:
            return pc.greedy_policy(unit, battle)
        if name in ("never", "hold_full", "art_first") or (name == "phase_two" and battle.enemy_units[0].phase_index < 1):
            base.pop("awaken", None)
        if name == "art_first" and base["kind"] == "move":
            for move in unit.moves:
                if move.get("slot") == "art" and unit.is_move_available(move):
                    target = unit if move.get("target_rule") == "self" else battle.living("enemy")[0]
                    return dict(base, move=move, target=target)
        if name == "hold_full" and base["move"].get("slot") == "art":
            # Ask the existing scorer to rank the legal non-Art actions.
            moves = unit.moves
            try:
                unit.moves = [m for m in moves if m.get("slot") != "art"]
                return pc._tactical_action(unit, battle)
            finally:
                unit.moves = moves
        return base
    return choose


class ObservedBattle(pc.Battle):
    """Observe guarded hits at the same damage roll, without consuming extra dice."""

    def _land_hit(self, actor, target, move, previous_move_id, release, events):
        start = len(self.dice.record)
        base = self.damage_base(actor, target, move, previous_move_id, release)
        mitigation = 1.0
        if target.is_braced():
            if not (self.move_breaks_brace(move) or self.pierces_brace(actor, target, move)):
                mitigation *= self.brace_damage_taken(target)
            if release:
                mitigation *= self.data.cfg("telegraph_brace_multiplier")
        if target.has_status("deflecting"):
            mitigation *= self.data.cfg("deflect_damage_taken")
        super()._land_hit(actor, target, move, previous_move_id, release, events)
        if mitigation < 1 and target.team == "player":
            lo, hi = self.data.cfg("variance_low"), self.data.cfg("variance_high")
            roll = lo + (hi - lo) * self.dice.record[start] / pc.DICE_SCALE
            prevented = max(1, math.floor(base / mitigation * roll)) - max(1, math.floor(base * roll))
            self.prevented += prevented


def measure(battle, choose):
    kai = battle.player_units[0]
    art_names = {m["name"] for m in kai.moves if m.get("slot") == "art"}
    totals, usage, items, phases = Counter(), Counter(), Counter(), Counter()
    timing = {}
    battle.prevented = 0
    final_hit = ""
    gain = kai.add_resonance_amount

    def count_gain(amount):
        eligible = (kai.crest or kai.resonance_gain) and not kai.awakening_active() and not kai.has_status("severed")
        actual = gain(amount)
        if eligible:
            totals["overflow"] += max(0, amount - actual)
        return actual

    kai.add_resonance_amount = count_gain
    while not battle.outcome() and battle.round_number <= 40:
        number = battle.round_number
        phases[str(battle.enemy_units[0].phase_index)] += 1
        totals["full_gauge_at_command"] += kai.resonance == 100
        actions = [choose(unit, battle) for unit in battle.living("player")]
        was_awake = kai.awakening_active()
        paid_art = False
        for event in pc.run_round(battle, actions):
            kind = event["type"]
            if event.get("target") is kai and event.get("ko"):
                final_hit = event.get("move_name", kind)
            if event.get("actor") is kai:
                if kind == "damage":
                    if was_awake:
                        totals["awakened_attack_damage"] += event["amount"]
                    totals["damage"] += event["amount"]
                    if event["move_name"] in art_names:
                        totals["art_damage"] += event["amount"]
                        if paid_art:
                            totals["paid_art_damage"] += event["amount"]
                if kind == "action_start":
                    paid_art = False
                    usage[event["label"]] += 1
                    if event["label"] in art_names:
                        timing.setdefault("first_art", number)
                if kind == "awaken":
                    was_awake = True
                    timing.setdefault("awaken", number)
                if kind == "item_used":
                    items[event["item_id"]] += 1
            if kind == "heal" and event.get("target") is kai:
                totals["item_healing_received"] += event["amount"]
            if kind == "resonance_spent" and event.get("unit") is kai:
                paid_art = True
                totals["points_spent_on_moves"] += event["amount"]
    totals["guard_and_deflect_damage_prevented_party"] = battle.prevented
    if battle.outcome() == "defeat":
        phases[f"defeat_phase_{battle.enemy_units[0].phase_index}"] += 1
        phases["defeat_last_kai_ko_" + (final_hit or "other_objective_or_effect")] += 1
    return battle.outcome() or "timeout", battle.rounds_completed(), totals, usage, items, phases, timing


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--original-rows", action="store_true", help="Use original front-row assumptions for the comparison matrix")
    parser.add_argument("--sims", type=int, default=50)
    parser.add_argument("--seed", type=int, default=93000)
    args = parser.parse_args()
    data = pc.GameData.load()
    rows = []
    for eid in sb.slice_encounters():
        enc = sb.loaders.load_encounters()[eid]
        for label, build in sb.kai_builds(eid).items():
            if args.original_rows and label in ("mage", "sorcerer"):
                build = dict(build, position="front")
            for policy in POLICIES + (ECONOMIES if eid == "the_rejected" else ()):
                out, totals, moves, items, phases = (Counter() for _ in range(5))
                timing, durations = defaultdict(list), []
                for seed in range(args.seed, args.seed + args.sims):
                    battle = ObservedBattle(enc, sb.player_party(enc, build), data, pc.Dice(seed), sb.BOSS_SUPPLIES.get(eid, {}).copy())
                    result, rounds, counts, usage, used, stages, times = measure(battle, strategy(policy, seed))
                    out[result] += 1
                    durations.append(rounds)
                    totals.update(counts)
                    moves.update(usage)
                    items.update(used)
                    phases.update(stages)
                    for key, value in times.items():
                        timing[key].append(value)
                rows.append(dict(encounter=eid, build=label, policy=policy, outcomes=out, median_rounds=median(durations),
                                 win_ci95=sb.wilson_interval(out["victory"], args.sims), totals=totals,
                                 move_counts=moves, items=items, phase_rounds=phases,
                                 timing={k: dict(fights=len(v), median_round=median(v)) for k,v in timing.items()}))
    path = Path(__file__).resolve().parents[1] / f"results/playtest/strategies-{args.seed}{'-original' if args.original_rows else ''}.json"
    path.write_text(json.dumps(dict(seed=args.seed, trials=args.sims, rows=rows), separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
