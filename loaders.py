"""
Crestbound Duelists — Data Loading Layer
==========================================
Loads and validates the YAML source data in data/ and turns it into
engine objects. This module is the single bridge between human-editable
game data and the Python combat engine.

Public API:
    load_classes() / load_moves() / load_combat_config()
    load_crests() / load_entities() / load_terrain()
    load_battle_objectives() / load_characters() / load_locations()
    load_items() / load_starting_inventory() / load_quick_battle_inventory() / load_equipment() / load_passives() / load_cast() / load_quests()
    create_unit_from_data(class_id, name=None)

All loaders cache parsed data. Functions returning raw records hand out
deep copies so callers can't mutate the cache.
"""

from __future__ import annotations

import copy
import re
from functools import lru_cache
from pathlib import Path
from typing import Any, Callable, Optional

import yaml

from models import ClassName, Move, MoveSlot, MoveType, Unit

DATA_DIR = Path(__file__).resolve().parent / "data"

STAT_KEYS = ("hp", "atk", "def", "mag", "res", "spd")
MOD_STAT_KEYS = ("atk", "def", "mag", "res", "spd")

_MOVE_TYPES = {
    "physical": MoveType.PHYSICAL,
    "magical": MoveType.MAGICAL,
    "adaptive": MoveType.ADAPTIVE,
    # Party game only: 0.7 x the stronger of ATK-vs-DEF and MAG-vs-RES plus
    # 0.3 x the weaker. The classic duel lab reads it as adaptive.
    "hybrid": MoveType.ADAPTIVE,
}
_MOVE_SLOTS = {
    "basic": MoveSlot.BASIC,
    "signature": MoveSlot.SIGNATURE,
    "gambit": MoveSlot.GAMBIT,
    "art": MoveSlot.ART,
}
_CLASS_BY_ID = {c.value.lower(): c for c in ClassName}
# Move owners that are not one of the six classes (Combat System 3.0).
NON_CLASS_MOVE_OWNERS = ("kai", "entity", "enemy")
PROPERTIES = ("impact", "edge", "arcane")
ELEMENTS = ("fire", "ice", "thunder", "water", "earth", "wind", "light", "dark")
TARGET_RULES = ("enemy", "all_enemies", "self")


class DataValidationError(Exception):
    """Raised when a data file is missing, unparseable, or invalid."""


# ── Low-level YAML reading ───────────────────────────────────────────

def _read_yaml(filename: str) -> Any:
    path = DATA_DIR / filename
    if not path.exists():
        raise DataValidationError(
            f"Data file not found: {path}. "
            f"Expected YAML source data in the data/ directory."
        )
    try:
        with path.open(encoding="utf-8") as f:
            return yaml.safe_load(f)
    except yaml.YAMLError as exc:
        raise DataValidationError(f"Could not parse {path}: {exc}") from exc


@lru_cache(maxsize=None)
def _load_records(filename: str, top_key: str, required: tuple[str, ...]) -> dict[str, dict]:
    """Load a YAML file shaped as `{top_key: [{id: ..., ...}, ...]}`.

    Returns an ordered dict keyed by record id. Cached — do not mutate.
    """
    raw = _read_yaml(filename)
    if not isinstance(raw, dict) or top_key not in raw:
        raise DataValidationError(
            f"{filename}: expected a top-level '{top_key}:' list."
        )
    entries = raw[top_key]
    if not isinstance(entries, list):
        raise DataValidationError(f"{filename}: '{top_key}' must be a list.")

    records: dict[str, dict] = {}
    for index, record in enumerate(entries):
        where = f"{filename} entry #{index + 1}"
        if not isinstance(record, dict):
            raise DataValidationError(f"{where}: each entry must be a mapping.")
        record_id = record.get("id")
        if not isinstance(record_id, str) or not record_id:
            raise DataValidationError(f"{where}: missing string 'id' field.")
        if record_id in records:
            raise DataValidationError(f"{filename}: duplicate id '{record_id}'.")
        missing = [key for key in required if key not in record]
        if missing:
            raise DataValidationError(
                f"{filename} record '{record_id}': missing required "
                f"field(s): {', '.join(missing)}."
            )
        records[record_id] = record
    return records


def _validate_stat_mods(where: str, mods: Any) -> None:
    if not isinstance(mods, list):
        raise DataValidationError(f"{where}: stat mods must be a list.")
    for mod in mods:
        if (
            not isinstance(mod, dict)
            or mod.get("stat") not in MOD_STAT_KEYS
            or not isinstance(mod.get("amount"), int)
        ):
            raise DataValidationError(
                f"{where}: each stat mod needs 'stat' (one of "
                f"{MOD_STAT_KEYS}) and an integer 'amount'; got {mod!r}."
            )


# ── Combat config ────────────────────────────────────────────────────

_CONFIG_KEYS = (
    "speed_band",
    "guaranteed_speed_ratio",
    "variance_low",
    "variance_high",
    "brace_multiplier",
    "max_turns",
    "stat_decay_duration",
)


# Party-battle settings (Combat System 3.0), read by party_combat.py and
# the Godot runtime. The classic 1v1 duel model ignores them.
_PARTY_NUMBER_KEYS = (
    "melee_range",
    "back_row_melee_multiplier",
    "back_row_melee_taken",
    "ranged_stance_melee_taken",
    "range_mitigation_cap",
    "priority_bonus",
    "low_hp_threshold",
    "weakness_multiplier",
    "resist_multiplier",
    "element_weak_multiplier",
    "element_resist_multiplier",
    "affinity_floor",
    "affinity_cap",
    "hybrid_major",
    "stagger_hit",
    "stagger_weak",
    "stagger_break",
    "stagger_boss_rate",
    "stagger_decay",
    "stagger_broken_rounds",
    "stagger_broken_damage",
    "timed_strike_good",
    "timed_strike_perfect",
    "timed_guard_good",
    "timed_guard_perfect",
    "timed_perfect_stagger",
    "telegraph_brace_multiplier",
    "brace_damage_multiplier",
    "brace_repeat_damage_multiplier",
    "riposte_damage_bonus",
    "riposte_resonance",
    "riposte_rounds",
    "evasive_accuracy",
    "deflect_damage_taken",
    "deflect_reflect",
    "awaken_power_bonus",
    "resonant_power_bonus",
)
_PARTY_MAPPING_KEYS = ("generic_resonance", "statuses", "ai_profiles")


@lru_cache(maxsize=1)
def _combat_config() -> dict[str, float]:
    raw = _read_yaml("combat_config.yaml")
    if not isinstance(raw, dict):
        raise DataValidationError("combat_config.yaml: expected a mapping of settings.")
    missing = [key for key in _CONFIG_KEYS if key not in raw]
    if missing:
        raise DataValidationError(
            f"combat_config.yaml: missing key(s): {', '.join(missing)}."
        )
    for key in _CONFIG_KEYS:
        if not isinstance(raw[key], (int, float)) or isinstance(raw[key], bool):
            raise DataValidationError(
                f"combat_config.yaml: '{key}' must be a number, got {raw[key]!r}."
            )
    if not 0 < raw["variance_low"] <= raw["variance_high"]:
        raise DataValidationError(
            "combat_config.yaml: require 0 < variance_low <= variance_high."
        )
    if raw["max_turns"] < 1 or raw["stat_decay_duration"] < 1:
        raise DataValidationError(
            "combat_config.yaml: max_turns and stat_decay_duration must be >= 1."
        )
    config = {key: raw[key] for key in _CONFIG_KEYS}
    for key in _PARTY_NUMBER_KEYS:
        if not isinstance(raw.get(key), (int, float)) or isinstance(raw.get(key), bool):
            raise DataValidationError(
                f"combat_config.yaml: party-battle key '{key}' must be a number, got {raw.get(key)!r}."
            )
        config[key] = raw[key]
    for key in _PARTY_MAPPING_KEYS:
        if not isinstance(raw.get(key), dict) or not raw[key]:
            raise DataValidationError(f"combat_config.yaml: '{key}' must be a non-empty mapping.")
        config[key] = raw[key]
    if not isinstance(raw.get("bonded_entities_enabled"), bool):
        raise DataValidationError("combat_config.yaml: bonded_entities_enabled must be true or false.")
    config["bonded_entities_enabled"] = raw["bonded_entities_enabled"]
    if "legacy" not in raw["ai_profiles"]:
        raise DataValidationError("combat_config.yaml: ai_profiles must define 'legacy'.")
    for name, profile in raw["ai_profiles"].items():
        if not isinstance(profile, dict) or any(
            not isinstance(v, (int, float)) or isinstance(v, bool) for v in profile.values()
        ):
            raise DataValidationError(f"combat_config.yaml: ai profile '{name}' must map weights to numbers.")
    for name, status in raw["statuses"].items():
        for key in ("damage_taken", "heal_scale", "evasion_scale", "fail_chance", "boss_cap"):
            if key in status and not 0 <= float(status[key]) <= 1:
                raise DataValidationError(f"combat_config.yaml: status '{name}' {key} must be in [0, 1].")
        if not all(0 < float(v) <= 2 for v in (status.get("stat_scale") or {}).values()):
            raise DataValidationError(f"combat_config.yaml: status '{name}' stat_scale values must be in (0, 2].")
        if not all(0 < float(v) < 1 for v in status.get("escalate", [])):
            raise DataValidationError(f"combat_config.yaml: status '{name}' escalate shares must be in (0, 1).")
        if not isinstance(status, dict) or status.get("kind") not in ("control", "dot", "mark"):
            raise DataValidationError(
                f"combat_config.yaml: status '{name}' needs kind control, dot or mark."
            )
    return config


def load_combat_config() -> dict[str, Any]:
    """Return the validated global combat constants."""
    return copy.deepcopy(_combat_config())


# ── Moves ────────────────────────────────────────────────────────────

_MOVE_REQUIRED = ("name", "class_id", "move_type", "slot", "power", "accuracy")


@lru_cache(maxsize=1)
def _moves() -> dict[str, dict]:
    records = _load_records("moves.yaml", "moves", _MOVE_REQUIRED)
    for move_id, record in records.items():
        where = f"moves.yaml move '{move_id}'"
        if record["move_type"] not in _MOVE_TYPES:
            raise DataValidationError(
                f"{where}: move_type must be one of {sorted(_MOVE_TYPES)}."
            )
        if record["slot"] not in _MOVE_SLOTS:
            raise DataValidationError(
                f"{where}: slot must be one of {sorted(_MOVE_SLOTS)}."
            )
        cost = record.get("resonance_cost", 0)
        if not isinstance(cost, int) or not 0 <= cost <= 100:
            raise DataValidationError(f"{where}: resonance_cost must be an integer in [0, 100].")
        steal = record.get("lifesteal", 0)
        if not isinstance(steal, (int, float)) or not 0 <= steal <= 1:
            raise DataValidationError(f"{where}: lifesteal must be a fraction in [0, 1].")
        if not isinstance(record.get("lifesteal_requires_opening", False), bool):
            raise DataValidationError(f"{where}: lifesteal_requires_opening must be a boolean.")
        awakened = record.get("awakened", {})
        if not isinstance(awakened, dict) or not set(awakened) <= {"power", "status_effects", "target_rule", "lifesteal"}:
            raise DataValidationError(f"{where}: awakened may override power, status_effects, target_rule or lifesteal.")
        for key in ("execute_bonus", "per_debuff_bonus", "distinct_move_bonus", "heal_party"):
            value = record.get(key, 0)
            if not isinstance(value, (int, float)) or not 0 <= value <= 2:
                raise DataValidationError(f"{where}: {key} must be a number in [0, 2].")
        low = record.get("low_hp_bonus")
        if low is not None and not (isinstance(low, dict) and 0 < float(low.get("threshold", 0)) < 1
                                    and float(low.get("amount", 0)) > 0):
            raise DataValidationError(f"{where}: low_hp_bonus needs threshold in (0, 1) and a positive amount.")
        drain = record.get("resonance_drain", 0)
        if not isinstance(drain, int) or not 0 <= drain <= 100:
            raise DataValidationError(f"{where}: resonance_drain must be an integer in [0, 100].")
        for key in ("ignore_resist", "staggers"):
            if not isinstance(record.get(key, False), bool):
                raise DataValidationError(f"{where}: {key} must be true or false.")
        if not isinstance(record.get("hit_count", 1), int) or not 1 <= record.get("hit_count", 1) <= 5:
            raise DataValidationError(f"{where}: hit_count must be an integer from 1 to 5.")
        if record.get("element") is not None and record["element"] not in ELEMENTS:
            raise DataValidationError(f"{where}: element must be one of {ELEMENTS}.")
        if record["slot"] == "art" and cost <= 0:
            raise DataValidationError(f"{where}: an art-slot move needs a resonance_cost.")
        if not isinstance(record["power"], int) or record["power"] < 0:
            raise DataValidationError(f"{where}: power must be a non-negative integer.")
        if not isinstance(record["accuracy"], (int, float)) or not 0 < record["accuracy"] <= 1:
            raise DataValidationError(f"{where}: accuracy must be in (0, 1].")

        _validate_stat_mods(where, record.get("target_stat_mods", []))
        _validate_stat_mods(where, record.get("self_stat_mods", []))

        statuses = _combat_config()["statuses"]
        for effect in record.get("status_effects", []) + record.get("aftermath_self_statuses", []):
            if (
                not isinstance(effect, dict)
                or not isinstance(effect.get("status"), str)
                or not isinstance(effect.get("duration"), int)
            ):
                raise DataValidationError(
                    f"{where}: status effects need string 'status' and "
                    f"integer 'duration'; got {effect!r}."
                )
            if effect["status"] not in statuses:
                raise DataValidationError(
                    f"{where}: unknown status '{effect['status']}' (define it in combat_config.yaml statuses)."
                )
        owner = record["class_id"]
        if owner not in _CLASS_BY_ID and owner not in NON_CLASS_MOVE_OWNERS:
            raise DataValidationError(
                f"{where}: class_id must be a class or one of {NON_CLASS_MOVE_OWNERS}."
            )
        if record.get("property") not in PROPERTIES:
            raise DataValidationError(f"{where}: property must be one of {PROPERTIES}.")
        if record.get("target_rule", "enemy") not in TARGET_RULES:
            raise DataValidationError(f"{where}: target_rule must be one of {TARGET_RULES}.")
        speed = record.get("speed", 0)
        if not isinstance(speed, int) or not -30 <= speed <= 30:
            raise DataValidationError(f"{where}: speed must be an integer in [-30, 30].")
        for flag in ("telegraph", "dispel_buffs", "is_buff_move"):
            if not isinstance(record.get(flag, False), bool):
                raise DataValidationError(f"{where}: {flag} must be true or false.")
        bonus = record.get("resonance_bonus", 0)
        if not isinstance(bonus, int) or not 0 <= bonus <= 100:
            raise DataValidationError(f"{where}: resonance_bonus must be an integer in [0, 100].")
        call = record.get("call")
        if call is not None and not (isinstance(call, str) and call.strip() and record.get("telegraph", False)):
            raise DataValidationError(f"{where}: call is the line spoken as a telegraph winds up; it needs telegraph: true and some text.")
        sfx = record.get("sfx")
        if sfx is not None and (not isinstance(sfx, str) or not re.fullmatch(r"[a-z0-9_]+", sfx)):
            raise DataValidationError(f"{where}: sfx must be a battle sound cue name (lowercase, e.g. beast_roar).")

        # The engine derives cooldowns from the slot (Basic = 0, others = 1).
        # Keep the data honest: an explicit cooldown must match.
        expected_cd = 0 if record["slot"] == "basic" else 1
        if record.get("cooldown_turns", expected_cd) != expected_cd:
            raise DataValidationError(
                f"{where}: cooldown_turns must be {expected_cd} for slot "
                f"'{record['slot']}' (engine derives cooldown from slot)."
            )
    return records


def load_moves() -> dict[str, dict]:
    """Return all move records keyed by id (deep copy, safe to mutate)."""
    return copy.deepcopy(_moves())


def build_move(move_id: str) -> Move:
    """Construct a fresh engine Move object from its data record."""
    records = _moves()
    if move_id not in records:
        raise DataValidationError(
            f"Unknown move id '{move_id}'. Known moves: {', '.join(records)}."
        )
    record = records[move_id]
    statuses = record.get("status_effects") or []
    first_status = statuses[0] if statuses else None
    return Move(
        name=record["name"],
        move_type=_MOVE_TYPES[record["move_type"]],
        slot=_MOVE_SLOTS[record["slot"]],
        power=record["power"],
        accuracy=float(record["accuracy"]),
        target_stat_mods=[(m["stat"], m["amount"]) for m in record.get("target_stat_mods", [])],
        self_stat_mods=[(m["stat"], m["amount"]) for m in record.get("self_stat_mods", [])],
        is_buff_move=bool(record.get("is_buff_move", False)),
        tags=list(record.get("tags", [])),
        applies_status=first_status["status"] if first_status else None,
        status_duration=first_status["duration"] if first_status else 0,
    )


# ── Classes ──────────────────────────────────────────────────────────

_CLASS_REQUIRED = ("name", "description", "role", "base_stats", "move_ids")


@lru_cache(maxsize=1)
def _classes() -> dict[str, dict]:
    records = _load_records("classes.yaml", "classes", _CLASS_REQUIRED)
    moves = _moves()
    for class_id, record in records.items():
        where = f"classes.yaml class '{class_id}'"
        if class_id not in _CLASS_BY_ID:
            raise DataValidationError(
                f"{where}: id must match an engine class: {sorted(_CLASS_BY_ID)}."
            )
        stats = record["base_stats"]
        if not isinstance(stats, dict):
            raise DataValidationError(f"{where}: base_stats must be a mapping.")
        for key in STAT_KEYS:
            if not isinstance(stats.get(key), int) or stats[key] < 1:
                raise DataValidationError(
                    f"{where}: base_stats.{key} must be a positive integer."
                )
        move_ids = record["move_ids"]
        if not isinstance(move_ids, list) or len(move_ids) != 3:
            raise DataValidationError(f"{where}: move_ids must list exactly 3 moves.")
        unknown = [m for m in move_ids if m not in moves]
        if unknown:
            raise DataValidationError(
                f"{where}: unknown move id(s): {', '.join(unknown)}."
            )
        slots = sorted(moves[m]["slot"] for m in move_ids)
        if slots != ["basic", "gambit", "signature"]:
            raise DataValidationError(
                f"{where}: moves must cover exactly one basic, one signature "
                f"and one gambit slot; got {slots}."
            )
        unlockable = record.get("unlockable_moves", [])
        if not isinstance(unlockable, list):
            raise DataValidationError(f"{where}: unlockable_moves must be a list.")
        for move_id in unlockable:
            if move_id not in moves or moves[move_id]["class_id"] != class_id:
                raise DataValidationError(
                    f"{where}: unlockable move '{move_id}' must exist and belong to the class."
                )
            if move_id in move_ids:
                raise DataValidationError(f"{where}: '{move_id}' is already in the default kit.")
        for move_id in move_ids:
            if moves[move_id]["class_id"] != class_id:
                raise DataValidationError(f"{where}: default move '{move_id}' belongs to another class.")
        awakened_ids = record.get("awakened_move_ids", [])
        if not isinstance(awakened_ids, list) or len(awakened_ids) != 3:
            raise DataValidationError(f"{where}: awakened_move_ids must list exactly 3 moves.")
        for move_id in awakened_ids:
            if move_id not in moves or moves[move_id]["class_id"] != class_id or "awakened" not in moves[move_id].get("tags", []):
                raise DataValidationError(
                    f"{where}: awakened move '{move_id}' must exist, belong to the class and be tagged awakened."
                )
        art = record.get("art_move")
        if art is not None and (art not in moves or moves[art]["slot"] != "art" or moves[art]["class_id"] != class_id):
            raise DataValidationError(f"{where}: art_move '{art}' must be an art-slot move of the class.")
    if set(records) != set(_CLASS_BY_ID):
        missing = set(_CLASS_BY_ID) - set(records)
        raise DataValidationError(
            f"classes.yaml: missing definition(s) for: {', '.join(sorted(missing))}."
        )
    return records


def load_classes() -> dict[str, dict]:
    """Return all class records keyed by id (deep copy, safe to mutate)."""
    return copy.deepcopy(_classes())


# ── Unit factory ─────────────────────────────────────────────────────

def create_unit_from_data(class_id: str, name: Optional[str] = None) -> Unit:
    """Create a fresh Unit for `class_id` ('warrior', 'mage', ...)."""
    records = _classes()
    key = class_id.lower()
    if key not in records:
        raise DataValidationError(
            f"Unknown class id '{class_id}'. Known classes: {', '.join(records)}."
        )
    record = records[key]
    stats = record["base_stats"]
    return Unit(
        name=name or record["name"],
        class_name=_CLASS_BY_ID[key],
        base_hp=stats["hp"],
        base_atk=stats["atk"],
        base_def=stats["def"],
        base_mag=stats["mag"],
        base_res=stats["res"],
        base_spd=stats["spd"],
        hp=stats["hp"],
        moves=[build_move(move_id) for move_id in record["move_ids"]],
    )


# ── Legacy compatibility helpers (used by models.__getattr__) ────────

def legacy_class_stats() -> dict[ClassName, dict]:
    """models.CLASS_STATS shape: dict[ClassName] -> {hp, atk, def, ...}."""
    return {
        _CLASS_BY_ID[class_id]: dict(record["base_stats"])
        for class_id, record in _classes().items()
    }


def legacy_move_factories() -> dict[ClassName, Callable[[], list[Move]]]:
    """models.MOVE_FACTORIES shape: dict[ClassName] -> () -> list[Move]."""

    def factory_for(move_ids: list[str]) -> Callable[[], list[Move]]:
        return lambda: [build_move(move_id) for move_id in move_ids]

    return {
        _CLASS_BY_ID[class_id]: factory_for(record["move_ids"])
        for class_id, record in _classes().items()
    }


# ── RPG datasets (Crests, Entities, terrain, objectives, narrative) ──

_CREST_REQUIRED = (
    "name", "affinity", "rarity", "description", "compatible_classes",
    "passive_modifier", "awakening_condition", "awakening_effect", "visual_theme",
)
_ENTITY_REQUIRED = (
    "name", "category", "affinity", "rarity", "description",
    "compatible_classes", "passive_effect", "granted_move",
    "awakening_form", "awakening_effect", "visual_theme",
)
_TERRAIN_REQUIRED = ("name", "description", "move_cost", "passable")
_OBJECTIVE_REQUIRED = ("name", "description", "objective_type")
_CHARACTER_REQUIRED = ("name", "role", "description")
_LOCATION_REQUIRED = ("name", "region", "description")


def _validate_compatible_classes(filename: str, records: dict[str, dict]) -> None:
    for record_id, record in records.items():
        compatible = record.get("compatible_classes", [])
        if not isinstance(compatible, list) or not compatible:
            raise DataValidationError(
                f"{filename} record '{record_id}': compatible_classes must be "
                f"a non-empty list of class ids."
            )
        unknown = [c for c in compatible if c not in _CLASS_BY_ID]
        if unknown:
            raise DataValidationError(
                f"{filename} record '{record_id}': unknown class id(s): "
                f"{', '.join(unknown)}."
            )


# Canonical battle events a crest may gain Resonance from.
RESONANCE_EVENTS = (
    "hit_landed", "gambit_used", "gambit_hit", "magical_hit",
    "damage_taken", "braced", "ally_protected", "status_applied",
    "hit_debuffed_target", "hit_hexed_target", "low_hp_action", "varied_move",
    "weakness_hit", "telegraph_braced",
)


@lru_cache(maxsize=1)
def _crests() -> dict[str, dict]:
    records = _load_records("crests.yaml", "crests", _CREST_REQUIRED)
    _validate_compatible_classes("crests.yaml", records)
    for crest_id, record in records.items():
        where = f"crests.yaml crest '{crest_id}'"
        gains = record.get("resonance_gain", {})
        if not isinstance(gains, dict) or not gains:
            raise DataValidationError(
                f"{where}: resonance_gain must map at least one battle event "
                f"to a gain amount."
            )
        for event, amount in gains.items():
            if event not in RESONANCE_EVENTS:
                raise DataValidationError(
                    f"{where}: unknown resonance event '{event}'. "
                    f"Known events: {', '.join(RESONANCE_EVENTS)}."
                )
            if not isinstance(amount, int) or not 0 < amount <= 100:
                raise DataValidationError(
                    f"{where}: resonance gain for '{event}' must be an "
                    f"integer in (0, 100]."
                )
        profile = record.get("affinity_profile")
        if not isinstance(profile, dict) or any(
            not isinstance(profile.get(key), list) or any(p not in PROPERTIES for p in profile.get(key))
            for key in ("weak", "resist")
        ):
            raise DataValidationError(
                f"{where}: affinity_profile needs 'weak' and 'resist' lists of {PROPERTIES}."
            )
        min_resonance = record.get("awakening_condition", {}).get("min_resonance", 0)
        if not isinstance(min_resonance, int) or not 0 <= min_resonance <= 100:
            raise DataValidationError(
                f"{where}: awakening_condition.min_resonance must be an "
                f"integer in [0, 100]."
            )
    return records


def load_crests() -> dict[str, dict]:
    """Return all Crest records keyed by id (deep copy, safe to mutate)."""
    return copy.deepcopy(_crests())


@lru_cache(maxsize=1)
def _entities() -> dict[str, dict]:
    records = _load_records("entities.yaml", "entities", _ENTITY_REQUIRED)
    _validate_compatible_classes("entities.yaml", records)
    return records


def load_entities() -> dict[str, dict]:
    """Return all Bonded Entity records keyed by id (deep copy)."""
    return copy.deepcopy(_entities())


@lru_cache(maxsize=1)
def _terrain() -> dict[str, dict]:
    records = _load_records("terrain.yaml", "terrain", _TERRAIN_REQUIRED)
    for terrain_id, record in records.items():
        if not isinstance(record["move_cost"], int) or record["move_cost"] < 1:
            raise DataValidationError(
                f"terrain.yaml '{terrain_id}': move_cost must be an integer >= 1."
            )
        if not isinstance(record["passable"], bool):
            raise DataValidationError(
                f"terrain.yaml '{terrain_id}': passable must be a boolean."
            )
    return records


def load_terrain() -> dict[str, dict]:
    """Return all terrain records keyed by id (deep copy)."""
    return copy.deepcopy(_terrain())


@lru_cache(maxsize=1)
def _battle_objectives() -> dict[str, dict]:
    return _load_records("battle_objectives.yaml", "battle_objectives", _OBJECTIVE_REQUIRED)


def load_battle_objectives() -> dict[str, dict]:
    """Return all battle objective records keyed by id (deep copy)."""
    return copy.deepcopy(_battle_objectives())


@lru_cache(maxsize=1)
def _characters() -> dict[str, dict]:
    return _load_records("characters.yaml", "characters", _CHARACTER_REQUIRED)


def load_characters() -> dict[str, dict]:
    """Return all narrative character records keyed by id (deep copy)."""
    return copy.deepcopy(_characters())


@lru_cache(maxsize=1)
def _locations() -> dict[str, dict]:
    return _load_records("locations.yaml", "locations", _LOCATION_REQUIRED)


def load_locations() -> dict[str, dict]:
    """Return all narrative location records keyed by id (deep copy)."""
    return copy.deepcopy(_locations())


_ENCOUNTER_REQUIRED = (
    "name", "location", "player_slots", "enemy_slots",
    "pre_battle_positioning", "objective", "enemy_party",
)
_POSITIONS = ("front", "back")


@lru_cache(maxsize=1)
def _encounters() -> dict[str, dict]:
    records = copy.deepcopy(_load_records("encounters.yaml", "encounters", _ENCOUNTER_REQUIRED))
    cast = _cast()
    for encounter_id, record in records.items():
        # `build: <cast id>` pulls a named build in; fields beside it override.
        resolved = []
        for build in record.get("enemy_party", []):
            if isinstance(build, dict) and "build" in build:
                if build["build"] not in cast:
                    raise DataValidationError(
                        f"encounters.yaml encounter '{encounter_id}': unknown cast build '{build['build']}'."
                    )
                merged = copy.deepcopy(cast[build["build"]])
                merged.pop("id", None)
                merged.update({k: v for k, v in build.items() if k != "build"})
                merged["build"] = build["build"]
                build = merged
            resolved.append(build)
        record["enemy_party"] = resolved
    classes = _classes()
    crests = _crests()
    entities = _entities()
    objectives = _battle_objectives()
    for encounter_id, record in records.items():
        where = f"encounters.yaml encounter '{encounter_id}'"
        for key in ("player_slots", "enemy_slots"):
            if not isinstance(record[key], int) or not 1 <= record[key] <= 3:
                raise DataValidationError(f"{where}: {key} must be an integer 1-3.")
        if record["objective"] not in objectives:
            raise DataValidationError(
                f"{where}: unknown objective '{record['objective']}'. "
                f"Known: {', '.join(objectives)}."
            )
        party = record["enemy_party"]
        if not isinstance(party, list) or len(party) != record["enemy_slots"]:
            raise DataValidationError(
                f"{where}: enemy_party must list exactly enemy_slots "
                f"({record['enemy_slots']}) builds."
            )
        for build in party:
            if build.get("class_id") not in classes:
                raise DataValidationError(
                    f"{where}: enemy build has unknown class "
                    f"'{build.get('class_id')}'."
                )
            crest_id = build.get("crest_id", "")
            if crest_id and crest_id not in crests:
                raise DataValidationError(
                    f"{where}: enemy build has unknown crest '{crest_id}'."
                )
            entity_id = build.get("entity_id", "")
            if entity_id and entity_id not in entities:
                raise DataValidationError(
                    f"{where}: enemy build has unknown entity '{entity_id}'."
                )
            if build.get("position", "front") not in _POSITIONS:
                raise DataValidationError(
                    f"{where}: enemy build position must be one of {_POSITIONS}."
                )
            validate_build(f"{where} enemy '{build.get('name', '?')}'", build)
        player_party = record.get("player_party")
        if player_party is not None:
            if not isinstance(player_party, list) or len(player_party) != record["player_slots"]:
                raise DataValidationError(
                    f"{where}: player_party must list exactly player_slots ({record['player_slots']}) members."
                )
            for member in player_party:
                if isinstance(member, dict):
                    validate_build(f"{where} player member", member)
                elif not isinstance(member, str) or not member:
                    raise DataValidationError(f"{where}: player_party entries are cast ids or builds.")
        params = record.get("objective_params", {})
        if not isinstance(params, dict):
            raise DataValidationError(f"{where}: objective_params must be a mapping.")
        validate_reward(where, record.get("rewards", {}))
        after = record.get("return", {})
        if not isinstance(after, dict) or not isinstance(after.get("flags", []), list):
            raise DataValidationError(f"{where}: return needs location/spawn strings and a flags list.")
        for key in ("retry", "hidden", "hide_hp", "silent_result"):
            if not isinstance(record.get(key, True), bool):
                raise DataValidationError(f"{where}: {key} must be true or false.")
        elsewhere = record.get("defeat_return")
        if elsewhere is not None and (
            not isinstance(elsewhere, dict)
            or not isinstance(elsewhere.get("location"), str)
            or not isinstance(elsewhere.get("spawn"), str)
            or not isinstance(elsewhere.get("flags", []), list)
        ):
            raise DataValidationError(f"{where}: defeat_return needs location/spawn strings and a flags list.")
        # A fight in one corner of a place can be staged before its own picture.
        backdrop = record.get("battle_backdrop")
        if backdrop is not None and (
            not isinstance(backdrop, dict)
            or not isinstance(backdrop.get("image"), str)
            or backdrop.get("light", "day") not in {"day", "dusk", "night"}
        ):
            raise DataValidationError(f"{where}: battle_backdrop needs an image name and a light of day, dusk or night.")
        level = record.get("level", 1)
        if not isinstance(level, int) or isinstance(level, bool) or not 1 <= level <= load_progression()["max_level"]:
            raise DataValidationError(f"{where}: level must be an integer from 1 to progression max_level.")
        start = record.get("start_resonance", 0)
        if not isinstance(start, int) or not 0 <= start <= 100:
            raise DataValidationError(f"{where}: start_resonance must be an integer in [0, 100].")
        # The foes' stats against each class Kai can be, on top of stat_scale.
        measures = record.get("class_scale", {})
        if not isinstance(measures, dict) or any(c not in classes or not isinstance(m, dict) for c, m in measures.items()):
            raise DataValidationError(f"{where}: class_scale must map class ids to stat factors.")
        for stat_name, factor in (pair for m in measures.values() for pair in m.items()):
            if stat_name not in STAT_KEYS or isinstance(factor, bool) or not isinstance(factor, (int, float)) or factor <= 0:
                raise DataValidationError(f"{where}: class_scale factors must be positive numbers for {STAT_KEYS}.")
        granted = record.get("player_passives", [])
        if not isinstance(granted, list) or any(p not in _passives() for p in granted):
            raise DataValidationError(f"{where}: player_passives must list known passive ids.")
        for key in ("dialogue_file", "epilogue_dialogue"):
            if not isinstance(record.get(key, ""), str):
                raise DataValidationError(f"{where}: {key} must be a string.")
        validate_assessment(where, record)
    return records


# What an examiner can measure (evaluated by game/scripts/battle/battle_marks.gd
# once the fight is over; none of it changes a rule):
#   won           1 if the objective was met, else 0
#   rounds        rounds stood before the party fell (a win stood them all)
#   calls_braced  share of the called attacks that landed on the party and met a Brace
#   damage_dealt  share of the enemy side's health taken off
#   kai_hp        share of health the first member has left
#   ally_hp       share of health the worst-off other member has left (1 when alone)
#   phase         the furthest phase any enemy reached (1 is the first)
#   focus         share of the party's damage that went to enemies not tagged `decoy`,
#                 counted only while one of those is still standing
ASSESSMENT_MEASURES = ("won", "rounds", "calls_braced", "damage_dealt", "kai_hp", "ally_hp", "phase", "focus")
ASSESSMENT_GRADES = ("good", "fair", "poor")


def validate_assessment(where: str, record: dict) -> None:
    """`concludes` (win or lose, the story goes on) and the examiner's mark sheet."""
    if not isinstance(record.get("concludes", False), bool):
        raise DataValidationError(f"{where}: concludes must be true or false.")
    if record.get("concludes") and not (record.get("return", {}).get("location") and record.get("defeat_return")):
        raise DataValidationError(f"{where}: a bout that concludes either way needs both return and defeat_return.")
    sheet = record.get("assessment")
    if sheet is None:
        return
    if not isinstance(sheet, dict) or any(not isinstance(sheet.get(k), str) or not sheet[k] for k in ("title", "examiner")):
        raise DataValidationError(f"{where}: assessment needs a title and an examiner.")
    if "id" in sheet and (not isinstance(sheet["id"], str) or not sheet["id"]):
        raise DataValidationError(f"{where}: an assessment id (shared by versions of one bout) must be text.")
    marks = sheet.get("marks")
    if not isinstance(marks, list) or not 1 <= len(marks) <= 4:
        raise DataValidationError(f"{where}: assessment needs one to four marks.")
    if len({mark.get("id") for mark in marks}) != len(marks):
        raise DataValidationError(f"{where}: assessment mark ids must be unique.")
    for mark in marks:
        here = f"{where} mark '{mark.get('id')}'"
        if any(not isinstance(mark.get(k), str) or not mark[k] for k in ("id", "label")):
            raise DataValidationError(f"{here}: needs an id and a label.")
        if mark.get("measure") not in ASSESSMENT_MEASURES:
            raise DataValidationError(f"{here}: measure must be one of {', '.join(ASSESSMENT_MEASURES)}.")
        good, fair = mark.get("good"), mark.get("fair")
        if any(isinstance(v, bool) or not isinstance(v, (int, float)) for v in (good, fair)) or not 0 < fair <= good:
            raise DataValidationError(f"{here}: good and fair must be numbers with 0 < fair <= good.")
        lines = mark.get("lines")
        if not isinstance(lines, dict) or any(not isinstance(lines.get(g), str) or not lines[g] for g in ASSESSMENT_GRADES):
            raise DataValidationError(f"{here}: needs a line for each of {', '.join(ASSESSMENT_GRADES)}.")
    praise = sheet.get("commendation")
    if praise is not None and (
        not isinstance(praise, dict)
        or not isinstance(praise.get("good_marks"), int) or not 1 <= praise["good_marks"] <= len(marks)
        or any(not isinstance(praise.get(k), str) or not praise[k] for k in ("flag", "line"))
    ):
        raise DataValidationError(f"{where}: commendation needs good_marks, a flag and a line.")


def assessment_flags(encounter_id: str, record: dict) -> set[str]:
    """Every story flag an encounter's mark sheet can set (GameState.record_marks)."""
    sheet = record.get("assessment") or {}
    prefix = sheet.get("id", encounter_id)
    flags = {f"{prefix}_{mark['id']}_{grade}" for mark in sheet.get("marks", []) for grade in ASSESSMENT_GRADES}
    if sheet.get("commendation"):
        flags.add(sheet["commendation"]["flag"])
    return flags


def validate_reward(where: str, reward: Any) -> None:
    """Rewards: {crowns, xp, items: {id: count}, equipment: [ids], unlocks: [move ids], flags, once, recover}."""
    if not isinstance(reward, dict):
        raise DataValidationError(f"{where}: rewards must be a mapping.")
    if not isinstance(reward.get("crowns", 0), int) or reward.get("crowns", 0) < 0:
        raise DataValidationError(f"{where}: reward crowns must be a non-negative integer.")
    if not isinstance(reward.get("xp", 0), int) or reward.get("xp", 0) < 0:
        raise DataValidationError(f"{where}: reward xp must be a non-negative integer.")
    for item_id, count in (reward.get("items") or {}).items():
        if item_id not in _items() or not isinstance(count, int) or count < 1:
            raise DataValidationError(f"{where}: reward item '{item_id}' must exist with a positive count.")
    for charm_id in reward.get("equipment", []):
        if charm_id not in _equipment():
            raise DataValidationError(f"{where}: reward charm '{charm_id}' is unknown.")
    for move_id in reward.get("unlocks", []):
        if move_id not in _moves():
            raise DataValidationError(f"{where}: reward unlock '{move_id}' is unknown.")
    for passive_id in reward.get("passives", []):
        if passive_id not in _passives():
            raise DataValidationError(f"{where}: reward passive '{passive_id}' is unknown.")
    if not isinstance(reward.get("recover", False), bool):
        raise DataValidationError(f"{where}: reward recover must be a boolean (a full party recovery on victory).")
    if not isinstance(reward.get("flags", []), list) or not isinstance(reward.get("once", True), bool):
        raise DataValidationError(f"{where}: reward flags must be a list and once a boolean.")


_PHASE_TRIGGERS = ("hp_below", "round")


def validate_build(where: str, build: dict) -> None:
    """Validate the Combat System 3.0 fields of a unit build."""
    moves = _moves()
    config = _combat_config()
    move_ids = build.get("move_ids")
    if move_ids is not None:
        if not isinstance(move_ids, list) or not move_ids:
            raise DataValidationError(f"{where}: move_ids must be a non-empty list.")
        unknown = [m for m in move_ids if m not in moves]
        if unknown:
            raise DataValidationError(f"{where}: unknown move id(s): {', '.join(unknown)}.")
    stats = build.get("stats")
    if stats is not None and (
        not isinstance(stats, dict) or any(not isinstance(stats.get(k), int) or stats[k] < 1 for k in STAT_KEYS)
    ):
        raise DataValidationError(f"{where}: stats must give a positive integer for each of {STAT_KEYS}.")
    for stat_name, scale in (build.get("stat_scale") or {}).items():
        if stat_name not in STAT_KEYS or not isinstance(scale, (int, float)) or scale <= 0:
            raise DataValidationError(f"{where}: stat_scale entries must be positive numbers for {STAT_KEYS}.")
    # How hard everything it does lands. ATK and MAG flatten out in the damage
    # formula, so this is the knob for a foe that hits harder.
    hardness = build.get("damage_scale", 1.0)
    if isinstance(hardness, bool) or not isinstance(hardness, (int, float)) or hardness <= 0:
        raise DataValidationError(f"{where}: damage_scale must be a positive number.")
    level = build.get("level", 1)
    if not isinstance(level, int) or isinstance(level, bool) or level < 1:
        raise DataValidationError(f"{where}: level must be a positive integer.")
    validate_affinity(where, build.get("affinity"))
    for phase in build.get("phases", []) or []:
        validate_affinity(where + " phase", phase.get("affinity"))
    profile = build.get("ai_profile")
    if profile is not None and profile not in config["ai_profiles"]:
        raise DataValidationError(f"{where}: unknown ai_profile '{profile}'.")
    if not isinstance(build.get("tags", []), list):
        raise DataValidationError(f"{where}: tags must be a list.")
    equipment = build.get("equipment", "")
    worn = equipment if isinstance(equipment, list) else [equipment] if equipment else []
    if any(piece not in _equipment() for piece in worn):
        raise DataValidationError(f"{where}: unknown equipment in {worn}.")
    slots = [_equipment()[piece]["slot"] for piece in worn]
    if len(slots) != len(set(slots)):
        raise DataValidationError(f"{where}: one piece of equipment per slot.")
    gauge = build.get("resonance_gain")
    if gauge is not None:
        if build.get("crest_id"):
            raise DataValidationError(f"{where}: resonance_gain is for Crestless builds; a Crest sets its own gains.")
        if not isinstance(gauge, dict) or not gauge or any(
            e not in RESONANCE_EVENTS or not isinstance(v, int) or v <= 0 for e, v in gauge.items()
        ):
            raise DataValidationError(f"{where}: resonance_gain maps Resonance events {RESONANCE_EVENTS} to positive integers.")
    passives = build.get("passives", [])
    if not isinstance(passives, list) or any(p not in _passives() for p in passives):
        raise DataValidationError(f"{where}: passives must be a list of known passive ids.")
    phases = build.get("phases", [])
    if not isinstance(phases, list):
        raise DataValidationError(f"{where}: phases must be a list.")
    for index, phase in enumerate(phases):
        here = f"{where} phase {index + 1}"
        if not isinstance(phase, dict):
            raise DataValidationError(f"{here}: must be a mapping.")
        if index > 0 and phase.get("trigger", {}).get("type") not in _PHASE_TRIGGERS:
            raise DataValidationError(f"{here}: trigger type must be one of {_PHASE_TRIGGERS}.")
        for move_id in phase.get("move_ids", []) + [phase.get("entry_move")] * bool(phase.get("entry_move")):
            if move_id not in moves:
                raise DataValidationError(f"{here}: unknown move '{move_id}'.")
        for step in phase.get("rotation", []):
            wanted = [step["move"]] if "move" in step else step.get("pick", [])
            if not wanted or any(m not in moves for m in wanted):
                raise DataValidationError(f"{here}: rotation steps need a known 'move' or 'pick' list.")
        if phase.get("ai_profile") and phase["ai_profile"] not in config["ai_profiles"]:
            raise DataValidationError(f"{here}: unknown ai_profile '{phase['ai_profile']}'.")
        if phase.get("summon"):
            validate_build(f"{here} summon", phase["summon"])
        phase_passives = phase.get("passives", [])
        if not isinstance(phase_passives, list) or any(p not in _passives() for p in phase_passives):
            raise DataValidationError(f"{here}: passives must be a list of known passive ids.")


def load_encounters() -> dict[str, dict]:
    """Return all encounter records keyed by id (deep copy)."""
    return copy.deepcopy(_encounters())


# ── Items and equipment ──────────────────────────────────────────────

_ITEM_EFFECTS = ("heal", "cure", "resonance", "revive")
_EQUIPMENT_EFFECTS = (
    "affinity", "stat_bonus", "initiative_bonus", "property_bonus",
    "resonance_on_event", "resonance_vs_status", "brace_pierce", "basic_element",
)
EQUIPMENT_SLOTS = ("main_hand", "off_hand", "armour", "accessory")


@lru_cache(maxsize=1)
def _items() -> dict[str, dict]:
    records = _load_records("items.yaml", "items", ("name", "description", "price", "category"))
    for item_id, record in records.items():
        where = f"items.yaml item '{item_id}'"
        if not isinstance(record["price"], int) or record["price"] < 0:
            raise DataValidationError(f"{where}: price must be a non-negative integer.")
        effects = [record.get(k) for k in ("field_effect", "battle_effect") if record.get(k) is not None]
        if not effects:
            raise DataValidationError(f"{where}: needs a field_effect or battle_effect.")
        for effect in effects:
            if not isinstance(effect, dict) or effect.get("type") not in _ITEM_EFFECTS:
                raise DataValidationError(f"{where}: effect type must be one of {_ITEM_EFFECTS}.")
    return records


def load_items() -> dict[str, dict]:
    """Return all consumable item records keyed by id (deep copy)."""
    return copy.deepcopy(_items())


def load_starting_inventory() -> dict[str, int]:
    """Items Kai carries at the start of a new story: {item id: count}."""
    return _inventory_section("starting_inventory")


def load_quick_battle_inventory() -> dict[str, int]:
    """Items every Quick Battle starts with: {item id: count}."""
    return _inventory_section("quick_battle_inventory")


def _inventory_section(key: str) -> dict[str, int]:
    raw = _read_yaml("items.yaml")
    inventory = raw.get(key, {}) if isinstance(raw, dict) else {}
    if not isinstance(inventory, dict):
        raise DataValidationError(f"items.yaml: {key} must map item ids to counts.")
    items = _items()
    for item_id, count in inventory.items():
        if item_id not in items or not isinstance(count, int) or count < 1:
            raise DataValidationError(f"items.yaml: {key} '{item_id}' must be a known item with a positive count.")
    return dict(inventory)


@lru_cache(maxsize=1)
def _equipment() -> dict[str, dict]:
    records = _load_records("equipment.yaml", "equipment", ("name", "description", "price", "effects"))
    for charm_id, record in records.items():
        where = f"equipment.yaml charm '{charm_id}'"
        if not isinstance(record["effects"], list) or not record["effects"]:
            raise DataValidationError(f"{where}: effects must be a non-empty list.")
        for effect in record["effects"]:
            if not isinstance(effect, dict) or effect.get("type") not in _EQUIPMENT_EFFECTS:
                raise DataValidationError(f"{where}: effect type must be one of {_EQUIPMENT_EFFECTS}.")
            if effect["type"] == "affinity":
                for key in ("add_weak", "add_resist", "remove_weak", "remove_resist"):
                    if any(p not in PROPERTIES for p in effect.get(key, [])):
                        raise DataValidationError(f"{where}: affinity changes must name {PROPERTIES}.")
            if effect["type"] == "basic_element" and effect.get("element") not in ELEMENTS:
                raise DataValidationError(f"{where}: basic_element needs an element from {ELEMENTS}.")
            if effect["type"] == "stat_bonus" and (effect.get("stat") not in STAT_KEYS or effect.get("stat") == "hp"
                                                   or not isinstance(effect.get("amount"), int)):
                raise DataValidationError(f"{where}: stat_bonus needs a non-HP stat and an integer amount.")
        record.setdefault("slot", "accessory")
        if record["slot"] not in EQUIPMENT_SLOTS:
            raise DataValidationError(f"{where}: slot must be one of {EQUIPMENT_SLOTS}.")
        classes = record.setdefault("classes", [])
        if not isinstance(classes, list) or any(c not in _classes() for c in classes):
            raise DataValidationError(f"{where}: classes must list known class ids.")
        if sum(e["type"] == "basic_element" for e in record["effects"]) > 1:
            raise DataValidationError(f"{where}: at most one basic_element.")
    return records


def load_equipment() -> dict[str, dict]:
    """Return all equipment (charm) records keyed by id (deep copy)."""
    return copy.deepcopy(_equipment())


_PASSIVE_EFFECTS = ("survive_lethal", "contact_retaliation", "cover_on_brace", "crest_surge")


@lru_cache(maxsize=1)
def _passives() -> dict[str, dict]:
    records = _load_records("passives.yaml", "passives", ("name", "description", "effects"))
    for passive_id, record in records.items():
        where = f"passives.yaml '{passive_id}'"
        if not isinstance(record["effects"], list) or not record["effects"]:
            raise DataValidationError(f"{where}: effects must be a non-empty list.")
        for effect in record["effects"]:
            if not isinstance(effect, dict) or effect.get("type") not in _PASSIVE_EFFECTS:
                raise DataValidationError(f"{where}: effect type must be one of {_PASSIVE_EFFECTS}.")
            if effect["type"] == "contact_retaliation":
                share = effect.get("share")
                if not isinstance(share, (int, float)) or not 0 < share <= 1:
                    raise DataValidationError(f"{where}: contact_retaliation needs a 'share' in (0, 1].")
                continue
            if effect["type"] == "cover_on_brace":
                continue
            if effect["type"] == "crest_surge":
                below = effect.get("below")
                if not isinstance(below, (int, float)) or not 0 < below < 1:
                    raise DataValidationError(f"{where}: crest_surge needs 'below', a share of HP in (0, 1).")
                if not isinstance(effect.get("rounds"), int) or effect["rounds"] < 1:
                    raise DataValidationError(f"{where}: crest_surge needs a positive integer 'rounds'.")
                mend = effect.get("mend")
                if not isinstance(mend, (int, float)) or not 0 < mend <= 1:
                    raise DataValidationError(f"{where}: crest_surge needs 'mend', a share of HP in (0, 1].")
                if not isinstance(effect.get("unsettles", False), bool):
                    raise DataValidationError(f"{where}: crest_surge 'unsettles' is true or false.")
                if any(not isinstance(effect.get(key), str) or not effect[key] for key in ("form", "line", "end_line")):
                    raise DataValidationError(f"{where}: crest_surge needs a 'form' (a cast id), a 'line' and an 'end_line'.")
                continue
            if not isinstance(effect.get("charges"), int) or effect["charges"] < 1:
                raise DataValidationError(f"{where}: survive_lethal needs a positive integer 'charges'.")
            for mod in effect.get("stat_mods", []):
                if mod.get("stat") not in STAT_KEYS or not isinstance(mod.get("amount"), int):
                    raise DataValidationError(f"{where}: stat_mods need a stat from {STAT_KEYS} and an integer amount.")
    return records


_GROWTH_STATS = ("hp", "atk", "mag", "def", "res", "spd")


def load_progression() -> dict:
    """Character level and class mastery (progression.yaml), validated."""
    raw = _read_yaml("progression.yaml")
    where = "progression.yaml"
    if not isinstance(raw, dict):
        raise DataValidationError(f"{where}: expected a mapping.")
    max_level = raw.get("max_level")
    curve = raw.get("xp_to_level")
    if not isinstance(max_level, int) or max_level < 2:
        raise DataValidationError(f"{where}: max_level must be an integer >= 2.")
    if (not isinstance(curve, list) or len(curve) != max_level - 1
            or any(not isinstance(x, int) or x < 1 for x in curve) or curve != sorted(set(curve))):
        raise DataValidationError(f"{where}: xp_to_level needs {max_level - 1} rising positive integers.")
    growth_rate = raw.get("enemy_growth")
    if not isinstance(growth_rate, (int, float)) or not 0 <= growth_rate < 1:
        raise DataValidationError(f"{where}: enemy_growth must be a number in [0, 1).")
    classes = _classes()
    growth = raw.get("growth")
    if not isinstance(growth, dict) or set(growth) != set(classes) | {"unbonded"}:
        raise DataValidationError(f"{where}: growth must list every class plus 'unbonded'.")
    for class_id, stats in growth.items():
        if not isinstance(stats, dict) or set(stats) != set(_GROWTH_STATS) or any(
                not isinstance(v, int) or v < 0 for v in stats.values()):
            raise DataValidationError(f"{where}: growth '{class_id}' needs non-negative integers for {_GROWTH_STATS}.")
    mastery = raw.get("mastery")
    if not isinstance(mastery, dict):
        raise DataValidationError(f"{where}: mastery must be a mapping.")
    ranks = mastery.get("rank_xp")
    if (not isinstance(ranks, list) or not ranks or ranks[0] != 0
            or any(not isinstance(x, int) for x in ranks) or ranks != sorted(set(ranks))):
        raise DataValidationError(f"{where}: mastery.rank_xp must rise from 0.")
    moves = _moves()
    mastery_moves = mastery.get("moves")
    if not isinstance(mastery_moves, dict) or set(mastery_moves) != set(classes):
        raise DataValidationError(f"{where}: mastery.moves must list every class.")
    for class_id, move_ids in mastery_moves.items():
        if not isinstance(move_ids, list) or len(move_ids) != len(ranks):
            raise DataValidationError(f"{where}: mastery.moves '{class_id}' needs one move per rank.")
        for move_id in move_ids:
            move = moves.get(move_id)
            if move is None or move.get("class_id") != class_id or "awakened" in move.get("tags", []):
                raise DataValidationError(f"{where}: mastery move '{move_id}' must be a {class_id} move (not Awakened).")
            if move_id in classes[class_id]["move_ids"]:
                raise DataValidationError(f"{where}: mastery move '{move_id}' is already in the {class_id} kit.")
    return copy.deepcopy(raw)


def load_lore() -> dict[str, dict]:
    """Journal lore entries (lore.yaml), keyed by id, in authored order."""
    records = _load_records("lore.yaml", "lore", ("title", "flag", "found", "text"))
    flags = [r["flag"] for r in records.values()]
    if len(flags) != len(set(flags)):
        raise DataValidationError("lore.yaml: each entry needs its own flag.")
    for index, record in enumerate(records.values()):
        record["order"] = index   # the export is keyed by id; keep the journal's order
    return copy.deepcopy(records)


_MINIGAME_KINDS = ("herd", "timing")


def load_minigames() -> dict[str, dict]:
    """Overworld mini-games (minigames.yaml), validated by kind."""
    records = _load_records("minigames.yaml", "minigames", ("name", "kind", "instructions", "win_flags"))
    for game_id, record in records.items():
        where = f"minigames.yaml '{game_id}'"
        if record["kind"] not in _MINIGAME_KINDS:
            raise DataValidationError(f"{where}: kind must be one of {_MINIGAME_KINDS}.")
        if not isinstance(record["win_flags"], list) or not record["win_flags"]:
            raise DataValidationError(f"{where}: win_flags must be a non-empty list.")
        after = record.get("after_dialogue")
        if after is not None and not (isinstance(after, str) and after):
            raise DataValidationError(f"{where}: after_dialogue must name a conversation.")
        if record["kind"] == "herd":
            arena, pen = record.get("arena", {}), record.get("pen", {})
            for key in ("goats", "time_limit"):
                if not isinstance(record.get(key), int) or record[key] < 1:
                    raise DataValidationError(f"{where}: {key} must be a positive integer.")
            for key in ("walk_speed", "flee_radius", "flee_speed", "wander_speed"):
                if not isinstance(record.get(key), (int, float)) or record[key] <= 0:
                    raise DataValidationError(f"{where}: {key} must be a positive number.")
            if not (0 <= pen.get("x", -1) and pen.get("x", 0) + pen.get("width", 0) <= arena.get("width", 0)
                    and 0 <= pen.get("y", -1) and pen.get("y", 0) + pen.get("height", 0) <= arena.get("height", 0)):
                raise DataValidationError(f"{where}: the pen must sit inside the arena.")
            for key in ("win_text", "lose_text"):
                if not isinstance(record.get(key), str) or not record[key].strip():
                    raise DataValidationError(f"{where}: {key} is required.")
        else:
            rounds = record.get("rounds")
            if not isinstance(rounds, list) or not rounds:
                raise DataValidationError(f"{where}: rounds must be a non-empty list.")
            for index, step in enumerate(rounds):
                if not 0 < float(step.get("band", 0)) < 1 or float(step.get("speed", 0)) <= 0:
                    raise DataValidationError(f"{where} round {index + 1}: band in (0, 1) and a positive speed.")
                if not isinstance(step.get("flag"), str) or not step["flag"]:
                    raise DataValidationError(f"{where} round {index + 1}: flag is required.")
                validate_reward(f"{where} round {index + 1} prize", step.get("prize", {}))
    return copy.deepcopy(records)


def load_passives() -> dict[str, dict]:
    """Return all passive ability records keyed by id (deep copy)."""
    return copy.deepcopy(_passives())


# ── Cast (named builds) ──────────────────────────────────────────────

@lru_cache(maxsize=1)
def _cast() -> dict[str, dict]:
    records = _load_records("cast.yaml", "cast", ("name",))
    classes = _classes()
    crests = _crests()
    entities = _entities()
    for cast_id, record in records.items():
        where = f"cast.yaml '{cast_id}'"
        class_id = record.get("class_id", "")
        if class_id and class_id not in classes:
            raise DataValidationError(f"{where}: unknown class '{class_id}'.")
        if not class_id and not record.get("stats"):
            raise DataValidationError(f"{where}: a build without a class needs explicit stats.")
        if record.get("crest_id") and record["crest_id"] not in crests:
            raise DataValidationError(f"{where}: unknown crest '{record['crest_id']}'.")
        if record.get("entity_id") and record["entity_id"] not in entities:
            raise DataValidationError(f"{where}: unknown entity '{record['entity_id']}'.")
        resist = record.get("status_resist", 0)
        if not isinstance(resist, (int, float)) or not 0 <= resist < 1:
            raise DataValidationError(f"{where}: status_resist must be a chance in [0, 1).")
        swaps = record.get("riposte_moves", {})
        if not isinstance(swaps, dict) or any(m not in _moves() for pair in swaps.items() for m in pair):
            raise DataValidationError(f"{where}: riposte_moves must map a known move to a known move.")
        staged = record.get("stage_passives", {})
        if not isinstance(staged, dict) or any(
            not isinstance(ids, list) or any(p not in _passives() for p in ids) for ids in staged.values()
        ):
            raise DataValidationError(f"{where}: stage_passives must map a story stage to a list of known passive ids.")
        validate_build(where, record)
    for passive_id, passive in _passives().items():
        for effect in passive["effects"]:
            if effect["type"] == "crest_surge" and not records.get(effect["form"], {}).get("crest_id"):
                raise DataValidationError(f"passives.yaml '{passive_id}': form must be a cast build that bears a Crest.")
    return records


def validate_affinity(where: str, affinity) -> None:
    """weak/resist list attack properties; weak_elements/resist_elements list elements."""
    if affinity is None:
        return
    if not isinstance(affinity, dict) or not set(affinity) <= {"weak", "resist", "weak_elements", "resist_elements"}:
        raise DataValidationError(f"{where}: affinity takes weak, resist, weak_elements and resist_elements.")
    if any(p not in PROPERTIES for key in ("weak", "resist") for p in affinity.get(key, [])):
        raise DataValidationError(f"{where}: affinity weak/resist must list {PROPERTIES}.")
    if any(e not in ELEMENTS for key in ("weak_elements", "resist_elements") for e in affinity.get(key, [])):
        raise DataValidationError(f"{where}: affinity elements must be among {ELEMENTS}.")


def load_cast() -> dict[str, dict]:
    """Return all named battle builds keyed by id (deep copy)."""
    return copy.deepcopy(_cast())


# ── Quests ───────────────────────────────────────────────────────────

@lru_cache(maxsize=1)
def _quests() -> dict[str, dict]:
    records = _load_records("quests.yaml", "quests", ("name", "kind", "summary", "steps"))
    seen_flags: dict[str, str] = {}
    for quest_id, record in records.items():
        where = f"quests.yaml quest '{quest_id}'"
        if record["kind"] not in ("main", "side"):
            raise DataValidationError(f"{where}: kind must be main or side.")
        if not isinstance(record.get("start_flag", ""), str):
            raise DataValidationError(f"{where}: start_flag must be a string.")
        steps = record["steps"]
        if not isinstance(steps, list) or not steps:
            raise DataValidationError(f"{where}: steps must be a non-empty list.")
        for step in steps:
            if not isinstance(step, dict) or not all(isinstance(step.get(k), str) and step.get(k) for k in ("id", "text", "flag")):
                raise DataValidationError(f"{where}: each step needs id, text and flag.")
            if set(step) != {"id", "text", "flag"}:
                # An unquoted comma in the text ends it, and the rest becomes a key.
                raise DataValidationError(f"{where} step '{step['id']}': unknown key {sorted(set(step) - {'id', 'text', 'flag'})}; "
                                          "put the text in quotes if it has a comma.")
            if step["flag"] in seen_flags:
                raise DataValidationError(f"{where}: step flag '{step['flag']}' is already used by {seen_flags[step['flag']]}.")
            seen_flags[step["flag"]] = quest_id
        if "guides" in record and record["guides"] not in {step["flag"] for step in steps}:
            raise DataValidationError(f"{where}: guides must be one of its step flags.")
        ends = record.get("lapses")
        if ends is not None and (not isinstance(ends, dict) or set(ends) != {"at", "unless"}
                                 or ends["unless"] not in {step["flag"] for step in steps}):
            raise DataValidationError(f"{where}: lapses needs `at` (a story stage) and `unless` (one of its step flags).")
        validate_reward(where, record.get("reward", {}))
    return records


def load_quests() -> dict[str, dict]:
    """Return all journal quests keyed by id (deep copy)."""
    return copy.deepcopy(_quests())


def clear_caches() -> None:
    """Drop all cached data (useful in tests that write temp data)."""
    for cached in (
        _load_records, _combat_config, _moves, _classes,
        _crests, _entities, _terrain, _battle_objectives,
        _characters, _locations, _encounters, _items, _equipment, _cast, _quests,
    ):
        cached.cache_clear()
