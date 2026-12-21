"""Flatten paired formation comparisons for spreadsheet review."""
import csv
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "results/playtest"


def main():
    rows = []
    for formation, suffix in [("original", "-original"), ("runtime", "")]:
        dataset = json.loads((ROOT / f"strategies-93000{suffix}.json").read_text())
        for r in dataset["rows"]:
            n = dataset["trials"]
            stats = r["totals"]
            usage = r["move_counts"]
            shares = [x / sum(usage.values()) for x in usage.values()]
            points = stats.get("points_spent_on_moves", 0)
            row = dict(formation=formation, encounter=r["encounter"], kit=r["build"], policy=r["policy"],
                       n=n, wins=r["outcomes"].get("victory", 0), timeouts=r["outcomes"].get("timeout", 0),
                       win_rate=r["outcomes"].get("victory", 0)/n, ci_low=r["win_ci95"][0], ci_high=r["win_ci95"][1],
                       median_rounds=r["median_rounds"], command_entropy_bits=round(-sum(p*math.log2(p) for p in shares),3),
                       paid_art_damage_per_point=round(stats.get("paid_art_damage", 0)/points, 3) if points else "")
            for key in ("damage", "guard_and_deflect_damage_prevented_party", "item_healing_received",
                        "points_spent_on_moves", "art_damage", "awakened_attack_damage", "full_gauge_at_command", "overflow"):
                row[key+"_per_fight"] = stats.get(key,0)/n
            for key in ("first_art","awaken"):
                row[key+"_fights"] = r["timing"].get(key,{}).get("fights",0)
                row[key+"_median_round"] = r["timing"].get(key,{}).get("median_round","")
            for key in ("items","move_counts","phase_rounds"):
                row[key] = json.dumps(r[key], sort_keys=True)
            rows.append(row)
    with (ROOT / "class-encounter-matrix.csv").open("w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


if __name__ == "__main__":
    main()
