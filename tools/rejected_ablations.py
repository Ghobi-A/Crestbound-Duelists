"""One-factor sensitivity estimates for the optional boss. No YAML writes."""
import copy
import json
from pathlib import Path
from statistics import median

from rejected_playtest import play, sb


def main():
    results = []
    builds = sb.kai_builds("the_rejected")
    source = sb.pc.GameData.load()
    encounter = sb.loaders.load_encounters()["the_rejected"]
    for name, factors in {
        "assassin": ["speed", "atk", "lifesteal", "passive", "gambit_gain", "accuracy", "property", "heals", "heals_and_lifesteal"],
        "guardian": ["property", "phase_one_resistance", "heals"],
        "sorcerer": ["status", "property"],
        "neutral": ["physical_only", "magic_only", "property"],
    }.items():
        for factor in ["baseline", *factors]:
            data = copy.deepcopy(source)
            scenario = copy.deepcopy(encounter)
            inventory = sb.BOSS_SUPPLIES["the_rejected"].copy()
            build = copy.deepcopy(builds[name])
            moves = [data.moves[k] for k in build["move_ids"] + [data.classes[name]["art_move"]]]
            crest = data.crests[build["crest_id"]]
            if factor in ("speed", "atk"):
                stat = "spd" if factor == "speed" else factor
                data.classes[name]["base_stats"][stat] = median(data.classes[c]["base_stats"][stat] for c in sb.CLASSES)
            if factor in ("lifesteal", "heals_and_lifesteal"):
                moves[-1]["lifesteal"] = moves[-1]["awakened"]["lifesteal"] = 0
            if factor == "passive":
                crest["passive_modifier"] = {}
            if factor == "gambit_gain":
                crest["resonance_gain"]["gambit_hit"] = 0
            if factor == "accuracy":
                crest["awakening_effect"]["accuracy_override"] = 0
            if factor == "phase_one_resistance":
                scenario["enemy_party"][0]["phases"][0]["affinity"]["resist"].remove("impact")
            if factor in ("heals", "heals_and_lifesteal"):
                inventory = {"clearwater": inventory["clearwater"]}
            for move in moves:
                if factor == "property":
                    move["property"] = "none"
                if factor == "status":
                    move["status_effects"] = []
                    if "awakened" in move:
                        move["awakened"].pop("status_effects", None)
                if factor in ("physical_only", "magic_only") and move["power"] > 0:
                    move["move_type"] = "physical" if factor == "physical_only" else "magical"
            outcomes = [play(seed, build, inventory, "tactical", 40, data, scenario)["outcome"]
                        for seed in range(70000, 70100)]
            wins = outcomes.count("victory")
            results.append(dict(build=name, factor=factor, wins=wins, trials=len(outcomes),
                                ci95=sb.wilson_interval(wins, len(outcomes))))
    out = Path(__file__).resolve().parents[1] / "results/playtest/ablations.json"
    out.write_text(json.dumps(results, indent=2) + "\n")


if __name__ == "__main__":
    main()
