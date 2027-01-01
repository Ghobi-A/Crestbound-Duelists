"""Deterministic Python reference cases for the Godot battle runtime.

Two fixtures:

* game/data/combat_parity_cases.json — the classic damage bounds for every
  class pair, move and Brace state (the bare chassis), plus Hex and
  modifier-refresh checks, from the classic duel model in combat.py.
* game/data/combat_replays.json — whole seeded battles from the party
  engine (party_combat.py): each scenario records the encounter, the
  player builds, the player's command each round, every dice draw and
  the canonical event log. combat_parity_smoke.gd replays the commands
  and dice through the real Godot runtime and requires the same log,
  event for event. Together the scenarios cover every class and its
  alternative loadout, every Crest awakening, every Bonded Entity, the
  charms, the items, telegraphs, staggers, phases and summons, and each
  battle objective.

    python tools/generate_combat_parity.py
"""

import dataclasses
import itertools
import json
import sys
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from combat import calculate_damage, execute_move
from loaders import load_combat_config
from models import ClassName, create_unit


def build_cases():
    config = load_combat_config()
    cases = []
    for a in ClassName:
        for b in ClassName:
            for index in range(3):
                for braced in (False, True):
                    actor, target = create_unit(a), create_unit(b)
                    move = actor.moves[index]
                    breaks = {"guard_break", "resistance_break"} & set(getattr(move, "tags", ()) or ())
                    if braced and not breaks:
                        # The party game's Brace scales the hit itself
                        # (brace_damage_multiplier); the classic 1v1 lab keeps
                        # its DEF x brace_multiplier, so derive these rows from
                        # an unbraced hit at the scaled power.
                        move = dataclasses.replace(move, power=move.power * float(config["brace_damage_multiplier"]))
                    bounds = []
                    for variance in (config["variance_low"], config["variance_high"]):
                        with patch("combat.random.uniform", return_value=variance):
                            bounds.append(
                                calculate_damage(move, actor, target, False)[0]
                            )
                    cases.append(
                        {
                            "actor": a.value.lower(),
                            "target": b.value.lower(),
                            "move": index,
                            "braced": braced,
                            "bounds": bounds,
                        }
                    )
    neutral, target = create_unit(ClassName.NEUTRAL), create_unit(ClassName.SORCERER)
    neutral.apply_status("hexed", 2)
    signature = neutral.moves[1]
    with patch("combat.random.random", return_value=0.0):
        execute_move(neutral, target, signature, 1, False, False)
    hex_stats = [neutral.atk, neutral.mag, neutral.def_, neutral.res]
    guardian = create_unit(ClassName.GUARDIAN)
    guardian.apply_stat_mod("def", 8, 4)
    guardian.tick_modifiers()
    guardian.apply_stat_mod("def", 8, 4)
    refresh = {
        "value": guardian.def_,
        "count": len(guardian.stat_modifiers),
        "turns": guardian.stat_modifiers[0].turns_remaining,
    }
    return {"damage": cases, "hex_stats": hex_stats, "refresh": refresh}


# ── Replay scenarios (Combat System 3.0) ────────────────────────────

REPLAY_PATH = ROOT / "game/data/combat_replays.json"
MAX_ROUNDS = 40
DEFAULT_CRESTS = {
    "warrior": "crimson_crest", "guardian": "azure_crest", "mage": "ember_crest",
    "sorcerer": "eclipse_crest", "assassin": "glass_crest", "neutral": "verdant_crest",
}
CLASSES = ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
CHARMS = ["road_charm", "whetstone_token", "lamplighters_glass", "drowned_bell", "wardens_sigil", "greymaw_fang"]
PROFILES = ["aggressive", "defensive", "disruptive", "opportunistic", "legacy", "aggressive"]


def _duelist(name, class_id, crest=True, entity="", **extra):
    build = {"name": name, "class_id": class_id, "crest_id": DEFAULT_CRESTS[class_id] if crest else "",
             "entity_id": entity, "position": "back" if class_id in ("mage", "sorcerer") else "front"}
    build.update(extra)
    return build


def scenario_specs():
    import loaders
    cast = loaders.load_cast()
    classes = loaders.load_classes()

    def c(cast_id, **extra):
        build = {k: v for k, v in cast[cast_id].items() if k != "id"}
        build.update(extra)
        return build

    specs = []
    for i, class_id in enumerate(CLASSES):
        rival = CLASSES[(i + 3) % len(CLASSES)]
        specs.append({"id": f"duel_{class_id}", "seed": 1000 + i,
                      "players": [_duelist("Kai", class_id)],
                      "enemies": [_duelist("Rival", rival, ai_profile="legacy")]})
        alts = classes[class_id]["unlockable_moves"]
        loadout = alts + [classes[class_id]["move_ids"][1]]
        specs.append({"id": f"loadout_{class_id}", "seed": 1100 + i,
                      "players": [_duelist("Kai", class_id, move_ids=loadout, equipment=CHARMS[i])],
                      "enemies": [_duelist("Rival", CLASSES[(i + 1) % 6], ai_profile=PROFILES[i]),
                                  _duelist("Second", CLASSES[(i + 2) % 6], crest=False, ai_profile=PROFILES[(i + 1) % 6])]})
    # Every Crest's awakening, against a sturdy sparring dummy that gives
    # the bearer time to meet the Crest's condition.
    for i, class_id in enumerate(CLASSES):
        dummy = _duelist("Sparring Dummy", "guardian", crest=False, ai_profile="legacy",
                         stat_scale={"hp": 3.0, "atk": 0.45, "mag": 0.45})
        extra = {"move_ids": ["mind_pierce", "binding_glyph"]} if class_id == "mage" else {}
        specs.append({"id": f"awaken_{DEFAULT_CRESTS[class_id]}", "seed": 1050 + i, "start_resonance": 100,
                      "players": [_duelist("Kai", class_id, **extra)], "enemies": [dummy]})
    # Every class's Awakened kit (3 rounds), against a Crest-bearing pair so
    # drains, staggers, debuff scaling and party heals all show up.
    for i, class_id in enumerate(CLASSES):
        specs.append({"id": f"awakened_kit_{class_id}", "seed": 1080 + i, "start_resonance": 100,
                      "players": [_duelist("Kai", class_id, stat_scale={"hp": 2.0}), _duelist("Ally", "guardian", crest=False)],
                      "enemies": [_duelist("Rival", CLASSES[(i + 2) % 6], ai_profile="aggressive", stat_scale={"hp": 1.6}),
                                  _duelist("Second", CLASSES[(i + 4) % 6], ai_profile="disruptive")]})
    # Unbonded Kai braces into every telegraph, so Strike comes back as Counterblow.
    for seed in range(2):
        specs.append({"id": f"counterblow_{seed}", "seed": 1190 + seed, "players": [c("kai_unbonded", stat_scale={"hp": 2.0})],
                      "policy": "counter",
                      "enemies": [_duelist("Foe", ("warrior", "sorcerer")[seed], crest=False, ai_profile="aggressive"),
                                  _duelist("Second", "guardian", crest=False, ai_profile="defensive")]})
    entity_classes = {"storm_lion": "guardian", "glass_mantis": "assassin", "ash_seraph": "mage",
                      "iron_tortoise": "guardian", "mirror_fox": "neutral", "grave_stag": "sorcerer"}
    for i, (entity, class_id) in enumerate(entity_classes.items()):
        players = [_duelist("Bearer", class_id, entity=entity), _duelist("Ally", "warrior")]
        enemies = [_duelist("Foe", "assassin", ai_profile="aggressive"), _duelist("Caster", "sorcerer", ai_profile="disruptive")]
        if entity == "mirror_fox":
            players = [_duelist("Ally", "warrior", move_ids=["power_slash", "rallying_roar", "reckless_charge"]), _duelist("Ally Two", "neutral", move_ids=["hybrid_strike", "mirror_stance", "wild_card"])]
            enemies = [_duelist("Fox Bearer", "neutral", entity="mirror_fox", ai_profile="aggressive"), _duelist("Caster", "sorcerer", ai_profile="disruptive")]
        # Entities are switched off in the game; their rules stay in step here.
        specs.append({"id": f"entity_{entity}", "config": {"bonded_entities_enabled": True}, "seed": 1217 + i, "players": players, "enemies": enemies,
                      "policy": "setup" if entity == "mirror_fox" else "tactical",
                      "battlefield_effect": {"name": "Old Ruin", "type": "resonance_surge", "after_round": 2, "multiplier": 1.5, "tags": ["ruin"]}})
    for seed in range(3):
        extra = {"equipment": "greymaw_fang"} if seed == 2 else {}
        if seed == 1:
            extra = {"move_ids": ["kai_strike", "shoulder_check", "wild_swing", "steady_footing"]}
        specs.append({"id": f"greymaw_{seed}", "seed": 1300 + seed, "players": [c("kai_unbonded", **extra)],
                      "enemies": [c("greymaw")], "inventory": {"potion": 2, "hi_potion": 1, "clearwater": 1},
                      "policy": "setup" if seed == 1 else "tactical"})
    specs.append({"id": "fang_vs_brace", "seed": 1412,
                  "players": [c("kai_unbonded", equipment="greymaw_fang", move_ids=["kai_strike", "wild_swing"])],
                  # His own HP scale, so tuning the story's spar never ends this before he Braces.
                  "enemies": [c("danfor", stat_scale={"hp": 0.85})]})
    specs.append({"id": "dispel_buffs", "seed": 1311,
                  "players": [_duelist("Kai", "sorcerer", move_ids=["null_burst", "shadow_lash"])],
                  "enemies": [_duelist("Showboat", "warrior", crest=False, move_ids=["rallying_roar"], ai_profile="legacy")]})
    for seed in range(2):
        specs.append({"id": f"sealed_choir_{seed}", "seed": 1400 + seed,
                      "players": [c("kai_unsettled"), c("almyra"), c("hale")], "enemies": [c("sealed_choir")],
                      "inventory": {"potion": 2, "resonance_tonic": 1, "smelling_salts": 1}})
    specs.append({"id": "protect_joey", "seed": 1500, "players": [c("kai_unsettled"), c("joey")],
                  "enemies": [c("riven_wisp"), c("riven_wisp", name="Riven Wisp II"), c("riven_wisp", name="Riven Wisp III")],
                  "objective": "survive_assault", "objective_params": {"turns_required": 5}, "inventory": {"potion": 1}})
    specs.append({"id": "riven_anchor", "seed": 1501, "players": [c("kai_unsettled")],
                  "enemies": [c("riven_anchor"), c("riven_wisp")], "objective": "defeat_target"})
    specs.append({"id": "gallery_pair", "seed": 1502, "players": [c("kai_unsettled"), c("almyra")],
                  "enemies": [c("riven_husk"), c("riven_wisp")]})
    # Levels: a levelled Kai and companion against a foe scaled to the
    # encounter level, plus a classless (unbonded growth) run at Greymaw.
    specs.append({"id": "levels_party", "seed": 1530, "level": 5,
                  "players": [_duelist("Kai", "assassin", level=7), c("almyra", level=5)],
                  "enemies": [c("riven_husk"), c("riven_wisp")]})
    specs.append({"id": "levels_unbonded", "seed": 1531, "level": 3,
                  "players": [c("kai_unbonded", level=3)], "enemies": [c("greymaw")],
                  "inventory": {"potion": 2}})
    # Gear: every slot worn, and weapons that give the basic attack an element.
    specs.append({"id": "gear_slots", "seed": 1540, "level": 3,
                  "players": [_duelist("Kai", "warrior", equipment=["emberbrand", "tower_shield", "ridge_mail", "whetstone_token"]),
                              _duelist("Caster", "mage", equipment=["ember_wand", "umbral_grimoire", "ashweave_robe"])],
                  "enemies": [c("riven_husk"), c("riven_wisp")]})
    # Range: back-row casters in ranged stance against melee bruisers, and a
    # thorned husk that answers close blows.
    for seed in range(2):
        specs.append({"id": f"range_rows_{seed}", "seed": 1520 + seed,
                      "players": [_duelist("Kai", "warrior"), _duelist("Caster", "mage", position="back")],
                      "enemies": [_duelist("Bruiser", "warrior", ai_profile="aggressive"),
                                  _duelist("Archer", "sorcerer", ai_profile="disruptive", position="back"),
                                  c("riven_husk")]})
    # Statuses: frost and poison on the party, petrify and resistance on foes.
    for seed in range(2):
        specs.append({"id": f"statuses_{seed}", "seed": 1520 + seed, "start_resonance": 100,
                      "players": [_duelist("Kai", "sorcerer"), _duelist("Ally", "assassin")],
                      "enemies": [c("riven_husk"), c("riven_wisp"), dict(c("riven_wisp", name="Warded Wisp"), status_resist=0.5)],
                      "inventory": {"panacea": 1, "potion": 1}})
    specs.append({"id": "danfor_spar", "seed": 1503, "players": [c("kai_unbonded")], "enemies": [c("danfor")]})
    specs.append({"id": "roadside_ambush", "seed": 1504, "players": [c("kai_unbonded")],
                  "enemies": [c("roadside_tough"), c("roadside_tough", name="Roadside Tough II")], "inventory": {"potion": 1}})
    # The Rejected: Severance, Rejection, Unnatural Persistence and a
    # fight-only Defy Rejection on Kai.
    for seed, kai in enumerate([_duelist("Kai", "warrior"), _duelist("Kai", "mage"), c("kai_unsettled")]):
        specs.append({"id": f"the_rejected_{seed}", "seed": 1700 + seed, "players": [kai],
                      "enemies": [c("the_rejected")], "player_passives": ["defy_rejection"],
                      "inventory": {"potion": 3, "hi_potion": 1, "clearwater": 1}})
    # The Trial: foes that hunt the casualty and foes that leave him alone, a duel
    # that changes hands, and falling in the very round a survival fight ends.
    specs.append({"id": "trial_garrick", "seed": 1800, "level": 5, "players": [_duelist("Kai", "warrior", level=5)],
                  "enemies": [c("garrick")], "objective": "survive_assault", "objective_params": {"turns_required": 6}})
    specs.append({"id": "trial_road", "seed": 1801, "level": 6, "players": [_duelist("Kai", "guardian", level=6), c("marek", level=6)],
                  "enemies": [c("sealed_husk"), c("sealed_wisp"), c("sealed_wisp", name="Sealed Wisp II")],
                  "objective": "survive_assault", "objective_params": {"turns_required": 5}, "inventory": {"potion": 1}})
    for seed, class_id in enumerate(["mage", "guardian"]):
        specs.append({"id": f"trial_rin_{class_id}", "seed": 1810 + seed, "level": 6,
                      "players": [_duelist("Kai", class_id, level=6)], "enemies": [c("rin")]})
    specs.append({"id": "survive_last_round_fall", "seed": 1820, "level": 5, "players": [_duelist("Kai", "mage", level=5)],
                  "enemies": [c("garrick")], "objective": "survive_assault", "objective_params": {"turns_required": 6}, "policy": "greedy"})
    import loaders as _l
    # The foes' measure against the leader's class (encounter class_scale).
    choir = _l.load_encounters()["court_sealed_choir"]
    for seed, class_id in enumerate(["sorcerer", "assassin"]):
        specs.append({"id": f"class_scale_{class_id}", "seed": 1830 + seed, "level": 5, "class_scale": choir["class_scale"],
                      "players": [_duelist("Kai", class_id, level=5), c("almyra", level=5), c("hale", level=5)], "enemies": choir["enemy_party"]})
    # The road to the Choir: a Braced Warden covers Kai, a Braced Kai covers Joey
    # (who never covers anyone), foes caught from behind, and the road techniques.
    husk = _l.load_encounters()["court_gallery_husk"]
    joey = _l.load_encounters()["court_protect_joey"]
    for seed in range(2):
        specs.append({"id": f"cover_almyra_{seed}", "seed": 1840 + seed, "level": 4, "policy": "counter" if seed else "tactical",
                      "players": [c("kai_unbonded", level=4), c("almyra", level=4)], "enemies": husk["enemy_party"]})
    specs.append({"id": "cover_joey", "seed": 1842, "level": 4, "players": [c("kai_unbonded", level=4), c("joey", level=4)],
                  "enemies": joey["enemy_party"], "player_passives": joey["player_passives"],
                  "objective": "survive_assault", "objective_params": {"turns_required": 5}})
    for seed in range(2):
        specs.append({"id": f"surprise_{seed}", "seed": 1843 + seed, "level": 3, "opening": "surprise",
                      "players": [c("kai_unbonded", level=3, move_ids=["kai_strike", "trip", "follow_through", "second_wind"])],
                      "policy": "setup" if seed else "tactical",
                      "enemies": _l.load_encounters()["court_stair_wisp"]["enemy_party"]})
    specs.append({"id": "road_with_joey", "seed": 1845, "level": 2, "players": [c("kai_unbonded", level=2), c("joey_road", level=2)],
                  "enemies": _l.load_encounters()["route01_rustlers"]["enemy_party"]})
    buyers = _l.load_encounters()["route01_buyers"]
    specs.append({"id": "ridge_with_wick", "seed": 1846, "level": 2, "players": [c("kai_unbonded", level=2, passives=["other_end"]), c("wick_road", level=2)],
                  "enemies": buyers["enemy_party"], "battlefield_effect": buyers["battlefield_effect"]})
    # Kai close to falling: what lies under the Court lends him its Crest and
    # moves and takes them back; once bonded, his own Crest answers.
    stair = _l.load_encounters()["court_stair_wisp"]
    for seed in range(3):
        specs.append({"id": f"crest_surge_{seed}", "seed": 1850 + seed, "level": 3, "policy": "setup" if seed == 2 else "tactical",
                      "players": [c("kai_unbonded", level=3, passives=["it_answers"], current_hp=44 + 8 * seed, move_ids=["kai_strike", "trip", "wild_swing"])],
                      "enemies": stair["enemy_party"], "inventory": {"potion": 1}})
    specs.append({"id": "crest_surge_bonded", "seed": 1853, "level": 5, "start_resonance": 60,
                  "players": [c("kai_unsettled", level=4, current_hp=50), c("almyra", level=5)], "enemies": husk["enemy_party"]})
    for seed, class_id in enumerate(["warrior", "sorcerer"]):
        specs.append({"id": f"crest_undone_{seed}", "seed": 1860 + seed, "level": 6, "players": [dict(_duelist("Kai", class_id, level=6), current_hp=70)],
                      "enemies": [c("the_rejected")], "player_passives": ["defy_rejection", "pattern_undone"], "inventory": {"potion": 1}})
    specs.append({"id": "ridge_answers", "seed": 1870, "level": 2, "players": [c("kai_unbonded", level=2, current_hp=60)],
                  "enemies": [c("greymaw")], "player_passives": ["ridge_answers"], "inventory": {"potion": 1}})
    # Timed blows: pressed well, pressed a little off and not pressed at all, by both sides' turns.
    for seed, timing in enumerate([["perfect"], ["good", "", "perfect"]]):
        specs.append({"id": f"timed_blows_{seed}", "seed": 1880 + seed, "level": 4, "timing": timing, "policy": "counter" if seed else "tactical",
                      "players": [c("kai_unbonded", level=4), c("almyra", level=4)], "enemies": husk["enemy_party"]})
    court = _l.load_encounters()["hollow_court_battle"]
    for seed in range(2):
        specs.append({"id": f"hollow_court_3v3_{seed}", "seed": 1600 + seed,
                      "players": [_duelist("Kai", "warrior"), c("almyra"), _duelist("Liora Sen", "mage", entity="ash_seraph")],
                      "enemies": court["enemy_party"], "battlefield_effect": court["battlefield_effect"]})
    return specs


def counter_policy(unit, battle):
    """Brace, then answer with the first move: every other round a Riposte."""
    import party_combat as pc
    foes = battle.living("enemy")
    if unit.riposte_rounds == 0 and battle.round_number % 2 == 1:
        return {"actor": unit, "kind": "brace", "move": {}, "target": None}
    return {"actor": unit, "kind": "move", "move": unit.command_moves()[0], "target": foes[0]}


def record_scenario(spec):
    import party_combat as pc
    data = pc.GameData.load()
    data.config.update(spec.get("config", {}))
    encounter = {"name": spec["id"], "objective": spec.get("objective", "defeat_all"),
                 "objective_params": spec.get("objective_params", {}),
                 "battlefield_effect": spec.get("battlefield_effect", {}), "enemy_party": spec["enemies"]}
    if spec.get("start_resonance"):
        encounter["start_resonance"] = spec["start_resonance"]
    if spec.get("player_passives"):
        encounter["player_passives"] = spec["player_passives"]
    if spec.get("opening"):
        encounter["opening"] = spec["opening"]
    if spec.get("level"):
        encounter["level"] = spec["level"]
    if spec.get("class_scale"):
        encounter["class_scale"] = spec["class_scale"]
    dice = pc.Dice(spec["seed"])
    battle = pc.Battle(encounter, spec["players"], data, dice, spec.get("inventory", {}))
    commands, log = [], []
    # Timed blows: how well each executed action is met, in turn, over and over.
    timing = spec.get("timing", [])
    if timing:
        turns = itertools.cycle(timing)
        battle.press = lambda _action: next(turns)
    while not battle.outcome() and battle.round_number <= MAX_ROUNDS:
        policy = counter_policy if spec.get("policy") == "counter" else pc.POLICIES[spec.get("policy", "tactical")]
        actions = [policy(unit, battle) for unit in battle.living("player")]
        commands.append([pc.command_of(action) for action in actions])
        log.extend(pc.canonical(event) for event in pc.run_round(battle, actions))
    return {
        "id": spec["id"], "config": spec.get("config", {}), "encounter": encounter, "players": spec["players"],
        "inventory": spec.get("inventory", {}), "timing": timing, "commands": commands, "dice": dice.record,
        "log": log, "outcome": battle.outcome() or "timeout", "rounds": battle.rounds_completed(),
    }


def build_replays():
    return {"scenarios": [record_scenario(spec) for spec in scenario_specs()]}


if __name__ == "__main__":
    path = ROOT / "game/data/combat_parity_cases.json"
    path.write_text(json.dumps(build_cases(), indent=2) + "\n")
    print(f"Wrote {path}")
    REPLAY_PATH.write_text(json.dumps(build_replays(), indent=1, sort_keys=True) + "\n")
    print(f"Wrote {REPLAY_PATH}")
