"""Sandbox experiments. Production YAML and live battle resolution are read-only."""
import copy
from itertools import product
import json
from pathlib import Path

import yaml
from combat_strategies import sb, strategy

ROOT = Path(__file__).resolve().parents[1]


def evaluate(enc, kai, data, inventory, policy, seed, n):
    wins = 0
    for i in range(seed, seed + n):
        battle = sb.pc.Battle(enc, sb.player_party(enc, kai), data, sb.pc.Dice(i), inventory)
        wins += sb.pc.run_battle(battle, strategy(policy, i), 40)["outcome"] == "victory"
    return dict(wins=wins, trials=n, ci95=sb.wilson_interval(wins, n))


def main():
    data = sb.pc.GameData.load()
    variants = yaml.safe_load((ROOT / "tools/playtest/awakened_variants.yaml").read_text())
    prototype = copy.deepcopy(data)
    for mid, changes in variants.items():
        prototype.moves[mid].setdefault("awakened", {}).update(changes)
    registry = sb.loaders.load_encounters()
    boss = registry["the_rejected"]
    bag = sb.BOSS_SUPPLIES["the_rejected"]
    rows = []
    for cls in sb.CLASSES:
        build = sb.kai_builds("the_rejected")[cls]
        candidates = ["competent", "specialist", "art_first", "conserve", "phase_two", "hold_full"]
        tuning = {p: evaluate(boss, build, data, bag, p, 34000, 40)["wins"] for p in candidates}
        selected = max(tuning, key=tuning.get)
        rows.append(dict(test="policy_selection", kit=cls, tuning=tuning, selected=selected,
                         validation=evaluate(boss, build, data, bag, selected, 81000, 100)))
        for eid in ("court_sealed_choir", "the_rejected"):
            for label, rules in [("current", data), ("prototype", prototype)]:
                rows.append(dict(test="moveset", encounter=eid, kit=cls, rules=label,
                                 **evaluate(registry[eid], build, rules, sb.BOSS_SUPPLIES[eid], "competent", 81000, 50)))
        for bonus, tonic, policy in product((False, True), (False, True), ("hold_full", "art_first", "immediate")):
            rules = copy.deepcopy(data)
            if not bonus:
                rules.config["resonant_power_bonus"] = 0
            inventory = dict(bag, resonance_tonic=1) if tonic else bag
            rows.append(dict(test="economy", kit=cls, bonus=bonus, tonic=tonic, policy=policy,
                             **evaluate(boss, build, rules, inventory, policy, 81000, 50)))
        # Quick Battle grants the alternatives. Story class selection equips
        # defaults. These counterfactuals are labelled separately from story.
        for crest, record in data.crests.items():
            if cls not in record.get("compatible_classes", []):
                continue
            for alt in [None, *data.classes[cls]["unlockable_moves"]]:
                kit = dict(build, crest_id=crest, move_ids=list(build["move_ids"]))
                if alt:
                    kit["move_ids"].append(alt)
                rows.append(dict(test="debug_compatible_build", kit=cls, crest=crest, flex=alt,
                                 **evaluate(boss, kit, data, sb.loaders.load_quick_battle_inventory(), "competent", 81000, 30)))
    (ROOT / "results/playtest/design-trials.json").write_text(json.dumps(rows, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
