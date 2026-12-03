"""A specified Chapter One itinerary, carrying actual battle outcomes and rewards forward."""
from collections import Counter
import json
from pathlib import Path

import slice_balance as sb

# Optional Squire, Greymaw and Wisp pair included. No purchases, chest pickups
# or grinding. Rest at the fountain after sparring and at the gallery recovery.
ROUTE = ("greymere_spar_danfor", "route01_squire", "greymaw_den", "court_stair_wisp",
         "court_stair_pair", "court_gallery_husk", "court_protect_joey", "court_anchor",
         "court_sealed_choir", "the_rejected")


def main():
    data = sb.pc.GameData.load()
    encounters = sb.loaders.load_encounters()
    builds = {eid: sb.kai_builds(eid) for eid in ROUTE}
    rows = {}
    for name in sb.CLASSES:
        steps = {eid: dict(arrivals=0, wins=0, inventory=Counter(), kai_hp=Counter()) for eid in ROUTE}
        for seed in range(200):
            bag = sb.loaders.load_starting_inventory().copy()
            health = {}
            for index, eid in enumerate(ROUTE):
                enc = encounters[eid]
                kai = builds[eid].get(name, builds[eid].get("unbonded"))
                party = sb.player_party(enc, kai)
                if eid in ("route01_squire", "court_protect_joey"):
                    health.clear()
                if eid == "court_sealed_choir":
                    health.pop("kai", None)  # _apply_class resets Kai's current HP
                for member, unit in zip(enc["player_party"], party):
                    if member in health:
                        unit["current_hp"] = health[member]
                battle = sb.pc.Battle(enc, party, data, sb.pc.Dice(5000000 + 100 * seed + index), bag)
                step = steps[eid]
                step["arrivals"] += 1
                step["inventory"][json.dumps({k:v for k,v in bag.items() if v}, sort_keys=True)] += 1
                step["kai_hp"][battle.player_units[0].hp] += 1
                if sb.pc.run_battle(battle, sb.pc.tactical_policy, 80)["outcome"] != "victory":
                    break
                step["wins"] += 1
                bag = battle.inventory.copy()
                reward = enc.get("rewards", {})
                for item, qty in reward.get("items", {}).items():
                    bag[item] = bag.get(item, 0) + qty
                for member, unit in zip(enc["player_party"], battle.player_units):
                    health[member] = max(1, unit.hp)
                if reward.get("recover"):
                    health.clear()
        rows[name] = steps
    path = Path(__file__).resolve().parents[1] / "results/playtest/story-inventory.json"
    path.write_text(json.dumps(rows, indent=2) + "\n")


if __name__ == "__main__":
    main()
