"""
Crestbound Duelists — party battle engine (Combat System 3.0).

The Python reference implementation of the game's battle rules: variable
party sizes (1v1 through 3v3, asymmetric, protect battles), front/back
rows, Brace, Hex, Crest passives, Resonance with a deliberate Awaken
command, all six awakenings, Bonded Entity passives and granted moves,
attack properties and affinities, telegraphed attacks, phased bosses,
battle objectives, items and enemy behaviour profiles.

It mirrors the Godot battle runtime (game/scripts/battle/) rule for rule
and step for step. Every random draw goes through a `Dice` stream, in the
same order in both runtimes, so a recorded stream replays the exact same
battle in Godot (tools/generate_combat_parity.py writes those replays;
game/scripts/tools/combat_parity_smoke.gd checks them).

The classic 1v1 duel model in combat.py stays separate: it powers the
committed recruiter analytics and is not affected by this module.

All values come from data/*.yaml through loaders.py. Nothing here is a
balance constant.
"""

from __future__ import annotations

import copy
import math
import random
from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

import loaders

DICE_SCALE = 1 << 24          # dice draws are integers in [0, 2^24)
STAT_NAMES = ("hp", "atk", "def", "mag", "res", "spd")
MOD_STATS = ("atk", "def", "mag", "res", "spd")
PRIORITY_KINDS = ("brace", "item", "awaken")


# ── Data ─────────────────────────────────────────────────────────────

@dataclass
class GameData:
    """Exported game data, shaped exactly like game/data/*.json."""

    classes: dict
    moves: dict
    crests: dict
    entities: dict
    config: dict
    objectives: dict
    items: dict = field(default_factory=dict)
    equipment: dict = field(default_factory=dict)
    passives: dict = field(default_factory=dict)
    progression: dict = field(default_factory=dict)
    cast: dict = field(default_factory=dict)

    @classmethod
    def load(cls) -> GameData:
        return cls(
            classes=loaders.load_classes(),
            moves=loaders.load_moves(),
            crests=loaders.load_crests(),
            entities=loaders.load_entities(),
            config=loaders.load_combat_config(),
            objectives=loaders.load_battle_objectives(),
            items=loaders.load_items(),
            equipment=loaders.load_equipment(),
            passives=loaders.load_passives(),
            progression=loaders.load_progression(),
            cast=loaders.load_cast(),
        )

    def cfg(self, key: str) -> Any:
        return self.config[key]

    def status_kind(self, status: str) -> str:
        return str(self.config.get("statuses", {}).get(status, {}).get("kind", "control"))


# ── Dice ─────────────────────────────────────────────────────────────

class Dice:
    """The battle's only source of randomness.

    Draws are integers in [0, 2^24), turned into floats in [0, 1), so a
    recorded stream survives JSON exactly. Either seeded (live play and
    simulation) or replaying a recorded stream (parity tests).
    """

    def __init__(self, seed: int | None = None, stream: list[int] | None = None):
        self._rng = random.Random(seed)
        self._stream = list(stream) if stream is not None else None
        self._cursor = 0
        self.record: list[int] = []

    def draw(self) -> int:
        if self._stream is not None:
            if self._cursor >= len(self._stream):
                raise IndexError("dice stream exhausted")
            value = self._stream[self._cursor]
            self._cursor += 1
        else:
            value = self._rng.randrange(DICE_SCALE)
        self.record.append(value)
        return value

    def roll(self) -> float:
        return self.draw() / DICE_SCALE

    def pick(self, count: int) -> int:
        return min(count - 1, int(self.roll() * count))


# ── Units ────────────────────────────────────────────────────────────

@dataclass
class Unit:
    display_name: str
    team: str
    slot_index: int
    class_id: str
    position: str
    tags: list
    base_stats: dict
    moves: list
    crest: dict
    entity: dict
    equipment: dict
    affinity: dict
    ai_profile: str
    phases: list
    sprite_key: str = ""
    max_hp: int = 1
    hp: int = 1
    cooldowns: dict = field(default_factory=dict)
    stat_mods: list = field(default_factory=list)
    statuses: list = field(default_factory=list)
    braced_rounds: int = 0
    resonance: int = 0
    awakened: bool = False
    awakening_rounds_left: int = 0
    awakening_announced: bool = False
    bloom_index: int = 0
    hits_taken: int = 0
    statuses_applied: int = 0
    debuffs_applied: int = 0
    gambits_landed: int = 0
    used_move_ids: list = field(default_factory=list)
    last_move_id: str = ""
    hit_this_round: bool = False
    staggered: bool = False
    braced_this_round: bool = False
    brace_streak: int = 0
    riposte_eligible: bool = False   # this Brace can still earn a Riposte
    brace_repeat: bool = False       # braced last round too: a weaker guard
    riposte_rounds: int = 0          # >0: the next attack is a Riposte
    riposte_moves: dict = field(default_factory=dict)   # {move id: the move offered instead while a Riposte is ready}
    pending: dict | None = None       # telegraph: {move, target, due_round, delayed}
    phase_index: int = 0
    rotation: list = field(default_factory=list)
    rotation_index: int = 0
    forced_move: str = ""
    # A Crestless boss's own gauge: Resonance per event (hit_landed, damage_taken ...).
    resonance_gain: dict = field(default_factory=dict)
    surge_expose_ready: bool = False
    brace_pierce_left: int = 0
    passive_effects: list = field(default_factory=list)   # [{passive, effect}]
    survive_left: int = 0
    awakened_moves: list = field(default_factory=list)   # the class's Awakened kit
    status_specs: dict = field(default_factory=dict)     # combat_config statuses
    stagger: int = 0                                     # enemy stagger gauge, 0-100
    broken_rounds: int = 0                               # >0: Broken: actions lost, hits land harder
    broken_skipped: bool = False                         # lost an action to Break this round
    ranged_stance: bool = False                          # committed a ranged move this round
    status_resist: float = 0.0                           # chance to shrug off a status
    damage_scale: float = 1.0                            # how hard everything it does lands
    status_immunity: dict = field(default_factory=dict)  # status -> rounds it cannot land
    survived_pending: bool = False
    surge_return: dict | None = None                     # a borrowed Crest: {crest, moves} to go back to

    # ── reference ───────────────────────────────────────────────
    @property
    def ref(self) -> str:
        return ("p" if self.team == "player" else "e") + str(self.slot_index)

    # ── stats ───────────────────────────────────────────────────
    def base_stat(self, name: str) -> int:
        return int(self.base_stats.get(name, 1))

    def stat(self, name: str) -> int:
        total = self.base_stat(name)
        for mod in self.stat_mods:
            if mod["stat"] == name:
                total += mod["amount"]
        effect = self.awakening_effect()
        if self.awakening_effect_active("counter_stance") and name in ("def", "res"):
            total += int(effect.get("defense_bonus", 0))
        if self.awakening_effect_active("overgrowth"):
            cycle = effect.get("stat_bloom", {}).get("cycle", list(MOD_STATS))
            if cycle and cycle[self.bloom_index % len(cycle)] == name:
                total += int(effect.get("stat_bloom", {}).get("amount", 0))
        for bonus in _equipment_effects(self, "stat_bonus"):
            if bonus.get("stat") == name:
                total += int(bonus.get("amount", 0))
        for status in self.statuses:
            scale = self.status_spec(status["name"]).get("stat_scale", {}).get(name)
            if scale is not None:
                total = math.floor(total * float(scale))
        return max(1, total)

    def status_spec(self, name: str) -> dict:
        return self.status_specs.get(name, {}) or {}

    def status_factor_complement(self, key: str) -> float:
        """The chance none of the bearer's statuses' `key` chances fires."""
        keep = 1.0
        for status in self.statuses:
            keep *= 1.0 - float(self.status_spec(status["name"]).get(key, 0.0))
        return keep

    def status_factor(self, key: str) -> float:
        """The product of a multiplier field over the bearer's statuses."""
        factor = 1.0
        for status in self.statuses:
            if key in self.status_spec(status["name"]):
                factor *= float(self.status_spec(status["name"])[key])
        return factor

    def is_alive(self) -> bool:
        return self.hp > 0

    def is_braced(self) -> bool:
        return self.braced_rounds > 0

    def covers(self) -> bool:
        """Bracing also takes the blows aimed at an unguarded ally (passive cover_on_brace)."""
        return "protected" not in self.tags and any(
            e["effect"].get("type") == "cover_on_brace" for e in self.passive_effects)

    def hp_ratio(self) -> float:
        return float(self.hp) / self.max_hp

    def has_status(self, name: str) -> bool:
        return any(s["name"] == name for s in self.statuses)

    def has_debuff(self) -> bool:
        return any(m["amount"] < 0 for m in self.stat_mods)

    # ── moves ───────────────────────────────────────────────────
    @staticmethod
    def move_id_of(move: dict) -> str:
        return move.get("id", move.get("name", ""))

    def cooldown_of(self, move: dict) -> int:
        return int(self.cooldowns.get(self.move_id_of(move), 0))

    def is_move_blocked_by_hex(self, move: dict) -> bool:
        return bool(move.get("is_buff_move", False)) and self.has_status("hexed")

    def is_move_available(self, move: dict) -> bool:
        return (self.cooldown_of(move) <= 0 and not self.is_move_blocked_by_hex(move)
                and self.resonance >= self.resonance_cost_of(move))

    def resonant(self) -> bool:
        """A Crest bearer holding a full gauge: every hit lands harder."""
        return bool(self.crest) and self.resonance >= 100

    def awakening_active(self) -> bool:
        return self.awakened and self.awakening_rounds_left > 0

    def resonance_cost_of(self, move: dict) -> int:
        """A Resonance Art's price; free while Awakened."""
        return 0 if self.awakening_active() else int(move.get("resonance_cost", 0))

    def command_moves(self) -> list:
        """The commands offered now: while Awakened, the class's Awakened kit
        (a transformed moveset); otherwise the equipped moves. Under a
        borrowed Crest those are the borrowed form's."""
        if self.awakening_active() and self.awakened_moves and self.surge_return is None:
            return self.awakened_moves
        if self.riposte_rounds > 0 and self.riposte_moves:
            # The guard held: a build may answer with another move (Kai's Strike
            # becomes Counterblow before he has a Crest).
            return [self.riposte_moves.get(self.move_id_of(m), m) for m in self.moves]
        return self.moves

    def effective_move(self, move: dict) -> dict:
        """A move as it resolves now: an Art's `awakened` override applies while Awakened."""
        if self.awakening_active() and move.get("awakened"):
            move = {**move, **move["awakened"]}
        if move.get("slot", "") == "basic" and not move.get("element"):
            # A weapon's innate element carries into the basic attack.
            for effect in _equipment_effects(self, "basic_element"):
                return {**move, "element": effect["element"]}
        return move

    def note_move_used(self, move: dict) -> None:
        move_id = self.move_id_of(move)
        self.last_move_id = move_id
        if move_id not in self.used_move_ids:
            self.used_move_ids.append(move_id)
        cooldown = int(move.get("cooldown_turns", 0))
        if cooldown > 0:
            self.cooldowns[move_id] = cooldown + 1

    # ── effects ─────────────────────────────────────────────────
    def apply_stat_mod(self, name: str, amount: int, duration: int) -> None:
        if amount == 0:
            return
        for mod in self.stat_mods:
            same_direction = (mod["amount"] > 0) == (amount > 0)
            if mod["stat"] == name and same_direction:
                if abs(amount) > abs(mod["amount"]):
                    mod["amount"] = amount
                mod["turns"] = max(mod["turns"], duration)
                return
        self.stat_mods.append({"stat": name, "amount": amount, "turns": duration})

    def apply_status(self, name: str, duration: int, value: int = 0) -> None:
        if self.status_immunity.get(name, 0) > 0:
            return
        for status in self.statuses:
            if status["name"] == name:
                status["turns"] = max(status["turns"], duration)
                status["value"] = max(status.get("value", 0), value)
                return
        self.statuses.append({"name": name, "turns": duration, "value": value, "step": 0})

    def remove_statuses(self, names: list) -> list:
        removed = [s["name"] for s in self.statuses if s["name"] in names]
        self.statuses = [s for s in self.statuses if s["name"] not in names]
        return removed

    def take_damage(self, amount: int) -> None:
        self.hp = max(0, self.hp - amount)
        if self.hp == 0 and self.survive_left > 0:
            # survive_lethal: a knockout hit leaves 1 HP instead.
            self.hp = 1
            self.survive_left -= 1
            self.survived_pending = True
        self.hits_taken += 1
        self.hit_this_round = True

    def lose_hp(self, amount: int) -> None:
        """Damage over time and recoil: not a hit."""
        self.hp = max(0, self.hp - amount)

    def heal(self, amount: int) -> None:
        amount = math.floor(amount * self.status_factor("heal_scale"))
        self.hp = min(self.max_hp, self.hp + amount)

    def brace(self, extra_rounds: int = 0) -> None:
        # A fresh guard can earn a Riposte; a repeat Brace (last round too)
        # still protects but cannot.
        self.riposte_eligible = self.brace_streak == 0
        self.brace_repeat = self.brace_streak > 0
        self.braced_rounds = 1 + extra_rounds
        self.braced_this_round = True

    def on_round_end(self) -> None:
        for move_id in list(self.cooldowns):
            self.cooldowns[move_id] = max(0, int(self.cooldowns[move_id]) - 1)
        for mod in self.stat_mods:
            mod["turns"] -= 1
        self.stat_mods = [m for m in self.stat_mods if m["turns"] > 0]
        for name in list(self.status_immunity):
            self.status_immunity[name] -= 1
            if self.status_immunity[name] <= 0:
                del self.status_immunity[name]
        for status in self.statuses:
            status["turns"] -= 1
            rounds = int(self.status_spec(status["name"]).get("immunity_rounds", 0))
            if status["turns"] <= 0 and rounds > 0:
                self.status_immunity[status["name"]] = rounds
        self.statuses = [s for s in self.statuses if s["turns"] > 0]
        if self.braced_rounds > 0:
            self.braced_rounds -= 1
        if self.braced_rounds == 0:
            self.riposte_eligible = False
        if self.riposte_rounds > 0:
            self.riposte_rounds -= 1
        if self.awakening_rounds_left > 0:
            self.awakening_rounds_left -= 1
            if self.awakening_effect().get("type") == "overgrowth":
                self.bloom_index += 1
        self.brace_streak = self.brace_streak + 1 if self.braced_this_round else 0
        self.braced_this_round = False
        self.hit_this_round = False
        self.ranged_stance = False
        self.staggered = False

    # ── crest ───────────────────────────────────────────────────
    def passive(self) -> dict:
        return self.crest.get("passive_modifier", {}) or {}

    def awakening_effect(self) -> dict:
        return self.crest.get("awakening_effect", {}) or {}

    def damage_dealt_multiplier(self, target: Unit | None) -> float:
        multiplier = 1.0
        passive = self.passive()
        kind = passive.get("type", "")
        if kind == "low_hp_damage_bonus":
            if self.hp_ratio() < float(passive.get("threshold", 0.5)):
                multiplier += float(passive.get("amount", 0.0))
        elif kind == "bonus_vs_debuffed":
            if target is not None and target.has_debuff():
                multiplier += float(passive.get("amount", 0.0))
        elif kind == "glass_edge":
            multiplier += float(passive.get("damage_dealt_bonus", 0.0))
        return multiplier

    def damage_taken_multiplier(self) -> float:
        multiplier = 1.0
        if self.passive().get("type", "") == "glass_edge":
            multiplier += float(self.passive().get("damage_taken_penalty", 0.0))
        return multiplier * self.status_factor("damage_taken")

    def brace_multiplier_bonus(self) -> float:
        if self.passive().get("type", "") == "brace_bonus":
            return float(self.passive().get("brace_multiplier_bonus", 0.0))
        return 0.0

    def status_duration_bonus(self) -> int:
        if self.passive().get("type", "") == "status_duration_bonus":
            return int(self.passive().get("extra_turns", 0))
        return 0

    def entity_passive(self) -> dict:
        return self.entity.get("passive_effect", {}) or {}

    def entity_passive_type(self) -> str:
        return str(self.entity_passive().get("type", ""))

    def initiative_bonus(self) -> int:
        bonus = 0
        if self.awakening_effect_active("overgrowth"):
            bonus += int(self.awakening_effect().get("initiative_bonus", 0))
        for effect in _equipment_effects(self, "initiative_bonus"):
            bonus += int(effect.get("amount", 0))
        return bonus

    def awakening_condition_met(self) -> bool:
        condition = self.crest.get("awakening_condition", {}) or {}
        kind = condition.get("type", "")
        count = int(condition.get("count", 999))
        if kind == "hp_below":
            return self.hp_ratio() < float(condition.get("threshold", 0.0))
        if kind == "hits_taken":
            return self.hits_taken >= count
        if kind == "statuses_applied":
            return self.statuses_applied >= count
        if kind == "debuffs_applied":
            return self.debuffs_applied >= count
        if kind == "gambits_landed":
            return self.gambits_landed >= count
        if kind == "unique_moves_used":
            return len(self.used_move_ids) >= count
        return kind == "none"

    def awakening_ready(self) -> bool:
        if self.awakened or not self.crest or not self.is_alive() or self.has_status("rejected"):
            return False
        condition = self.crest.get("awakening_condition", {}) or {}
        if self.resonance < int(condition.get("min_resonance", 0)):
            return False
        return self.awakening_condition_met()

    def awaken(self) -> None:
        # Awakening spends the whole gauge; it refills for Arts once the
        # awakening ends (Awaken itself stays once per battle).
        self.resonance = 0
        self.awakened = True
        self.awakening_rounds_left = int(self.awakening_effect().get("duration", 0))
        self.bloom_index = 0
        if self.awakening_effect().get("type") == "resonance_surge":
            self.surge_expose_ready = True

    def surge(self, rounds: int) -> None:
        """The Crest awakens by itself: the gauge is neither needed nor spent."""
        held = self.resonance
        self.awaken()
        self.resonance = held
        self.awakening_rounds_left = rounds

    def awakening_effect_active(self, effect_type: str) -> bool:
        if not self.awakened or self.awakening_rounds_left <= 0:
            return False
        return self.awakening_effect().get("type", "") == effect_type

    def add_resonance_amount(self, amount: int) -> int:
        if not (self.crest or self.resonance_gain) or self.awakening_active() or amount <= 0 or self.has_status("severed"):
            return 0
        before = self.resonance
        self.resonance = max(0, min(100, self.resonance + amount))
        return self.resonance - before


def _equipment_effects(unit: Unit, effect_type: str) -> list:
    return [e for e in unit.equipment.get("effects", []) if e.get("type") == effect_type]


def equipment_ids(raw) -> list:
    """A build's `equipment`: one id (a charm) or a list (every worn slot)."""
    if isinstance(raw, (list, tuple)):
        return [str(i) for i in raw if i]
    return [str(raw)] if raw else []


def merged_equipment(raw, data: GameData) -> dict:
    """Every worn piece as one record: their effects, in slot order."""
    records = [data.equipment[i] for i in equipment_ids(raw) if i in data.equipment]
    if not records:
        return {}
    return {"id": ",".join(r["id"] for r in records), "effects": [e for r in records for e in r.get("effects", [])]}


def scaled(stat_scale: dict | None, measure: dict) -> dict:
    """A build's stat_scale with an encounter's class_scale multiplied in."""
    result = dict(stat_scale or {})
    for stat_name, factor in measure.items():
        result[stat_name] = result.get(stat_name, 1.0) * factor
    return result


def create_unit(build: dict, team: str, slot_index: int, data: GameData) -> Unit:
    """A battle unit from a build: {name, class_id, crest_id, entity_id,
    position, move_ids?, stats?, stat_scale?, damage_scale?, affinity?, ai_profile?,
    phases?, tags?, equipment?, current_hp?, sprite_key?}."""
    class_id = str(build.get("class_id", "") or "")
    class_record = data.classes.get(class_id, {})
    base = dict(build.get("stats") or class_record.get("base_stats", {}))
    for stat_name, scale in (build.get("stat_scale") or {}).items():
        base[stat_name] = max(1, math.floor(base[stat_name] * scale))
    apply_level(base, build, team, data)
    crest = data.crests.get(str(build.get("crest_id", "") or ""), {})
    bonded = bool(data.cfg("bonded_entities_enabled"))
    entity = data.entities.get(str(build.get("entity_id", "") or ""), {}) if bonded else {}
    equipment = merged_equipment(build.get("equipment"), data)
    move_ids = list(build.get("move_ids") or class_record.get("move_ids", []))
    if not build.get("move_ids") and entity.get("granted_move") in data.moves:
        move_ids.append(entity["granted_move"])
    if not bonded:
        move_ids = [m for m in move_ids if data.moves[m]["class_id"] != "entity"]
    # A Crest bearer always carries its class's Resonance Art.
    art = str(class_record.get("art_move", "") or "")
    if crest and art in data.moves and art not in move_ids:
        move_ids.append(art)
    affinity = copy.deepcopy(build.get("affinity") or crest.get("affinity_profile") or {"weak": [], "resist": []})
    for effect in [e for e in equipment.get("effects", []) if e.get("type") == "affinity"]:
        for key in ("weak", "resist"):
            for prop in effect.get("add_" + key, []):
                if prop not in affinity.setdefault(key, []):
                    affinity[key].append(prop)
            affinity[key] = [p for p in affinity.get(key, []) if p not in effect.get("remove_" + key, [])]
    unit = Unit(
        display_name=str(build.get("name", "Duelist")),
        team=team,
        slot_index=slot_index,
        class_id=class_id,
        position=str(build.get("position", "front")),
        tags=list(build.get("tags", [])),
        base_stats=base,
        moves=[copy.deepcopy(data.moves[m]) for m in move_ids],
        crest=crest,
        entity=entity,
        equipment=equipment,
        affinity=affinity,
        ai_profile=str(build.get("ai_profile", "legacy")),
        phases=copy.deepcopy(build.get("phases", [])),
        sprite_key=str(build.get("sprite_key", "")),
        resonance_gain=dict(build.get("resonance_gain") or {}) if not crest else {},
        status_specs=data.config.get("statuses", {}),
        status_resist=float(build.get("status_resist", 0.0) or 0.0),
        damage_scale=float(build.get("damage_scale", 1.0)),
        awakened_moves=[copy.deepcopy(data.moves[m]) for m in class_record.get("awakened_move_ids", [])
                        if m in data.moves] if crest else [],
        riposte_moves={m: copy.deepcopy(data.moves[swap]) for m, swap in (build.get("riposte_moves") or {}).items()},
    )
    for passive_id in build.get("passives", []) or []:
        passive = data.passives.get(str(passive_id), {})
        for effect in passive.get("effects", []):
            unit.passive_effects.append({"passive": passive.get("name", passive_id), "effect": effect})
            if effect.get("type") == "survive_lethal":
                unit.survive_left += int(effect.get("charges", 1))
    unit.max_hp = int(base.get("hp", 1))
    current = build.get("current_hp")
    unit.hp = max(1, min(unit.max_hp, int(current))) if (team == "player" and current is not None) else unit.max_hp
    for effect in _equipment_effects(unit, "brace_pierce"):
        unit.brace_pierce_left += int(effect.get("charges", 1))
    if unit.phases:
        _enter_phase(unit, 0, data, [])
    return unit


def apply_level(base: dict, build: dict, team: str, data: GameData) -> None:
    """Level growth (progression.yaml), after stat_scale. Players add their
    class's per-level growth; foes scale by enemy_growth (not SPD)."""
    levels = int(build.get("level", 1) or 1) - 1
    if levels <= 0 or not data.progression:
        return
    if team == "enemy":
        factor = 1.0 + float(data.progression["enemy_growth"]) * levels
        for stat_name in base:
            if stat_name != "spd":
                base[stat_name] = max(1, math.floor(base[stat_name] * factor))
        return
    growth = data.progression["growth"].get(str(build.get("class_id", "")) or "unbonded",
                                            data.progression["growth"]["unbonded"])
    for stat_name, amount in growth.items():
        base[stat_name] = int(base.get(stat_name, 0)) + int(amount) * levels


def _enter_phase(unit: Unit, index: int, data: GameData, events: list) -> None:
    phase = unit.phases[index]
    unit.phase_index = index
    if phase.get("move_ids"):
        unit.moves = [copy.deepcopy(data.moves[m]) for m in phase["move_ids"]]
    if phase.get("ai_profile"):
        unit.ai_profile = phase["ai_profile"]
    if phase.get("affinity") is not None:
        unit.affinity = copy.deepcopy(phase["affinity"])
    unit.rotation = copy.deepcopy(phase.get("rotation", []))
    unit.rotation_index = 0
    unit.forced_move = str(phase.get("entry_move", ""))
    for status in phase.get("entry_statuses", []):
        unit.apply_status(status["status"], int(status.get("duration", 1)) + 1)
    for passive_id in phase.get("passives", []):
        passive = data.passives.get(str(passive_id), {})
        for effect in passive.get("effects", []):
            unit.passive_effects.append({"passive": passive.get("name", passive_id), "effect": effect})
    if index > 0:
        events.append({"type": "phase", "unit": unit, "name": phase.get("name", ""), "banner": phase.get("banner", "")})


# ── Battle ───────────────────────────────────────────────────────────

class Battle:
    """One encounter. Mirrors EncounterRuntime + BattleResolver in Godot."""

    def __init__(
        self,
        encounter: dict,
        player_builds: list,
        data: GameData,
        dice: Dice,
        inventory: dict | None = None,
    ):
        self.encounter = encounter
        self.data = data
        self.dice = dice
        self.inventory = dict(inventory or {})
        self.round_number = 1
        # How well each blow is met (see timing_factor): action -> "", "good" or
        # "perfect". None: nobody presses anything.
        self.press: Callable[[dict], str] | None = None
        self._timing = ""
        # Encounter `player_passives`: granted to every player unit for this fight only.
        granted = list(encounter.get("player_passives", []) or [])
        player_builds = [
            dict(b, passives=list(b.get("passives", []) or []) + [p for p in granted if p not in (b.get("passives", []) or [])])
            if granted else b
            for b in player_builds
        ]
        self.player_units = [create_unit(b, "player", i, data) for i, b in enumerate(player_builds)]
        # Encounter start_resonance: the gauge a story beat hands the party.
        for unit in self.player_units:
            if unit.crest:
                unit.resonance = max(unit.resonance, int(encounter.get("start_resonance", 0) or 0))
        # Encounter level: foes scale to it unless their build sets its own.
        level = int(encounter.get("level", 1) or 1)
        # Encounter class_scale: the foes' measure against the first player unit's class.
        measure = (encounter.get("class_scale") or {}).get(str(player_builds[0].get("class_id", "") or "") if player_builds else "", {})
        self.enemy_units = [create_unit(dict(b, level=b.get("level", level), stat_scale=scaled(b.get("stat_scale"), measure)), "enemy", i, data)
                            for i, b in enumerate(encounter.get("enemy_party", []))]
        # Encounter opening: foes caught from behind start the first round Exposed.
        if encounter.get("opening") == "surprise":
            for unit in self.enemy_units:
                unit.apply_status("exposed", 1)
        objective = data.objectives.get(encounter.get("objective", "defeat_all"), {})
        self.objective_type = str(objective.get("objective_type", "eliminate"))
        self.objective_params = dict(objective.get("params", {}))
        self.objective_params.update(encounter.get("objective_params", {}) or {})

    # ── queries ─────────────────────────────────────────────────
    def all_units(self) -> list:
        return self.player_units + self.enemy_units

    def living(self, team: str) -> list:
        units = self.player_units if team == "player" else self.enemy_units
        return [u for u in units if u.is_alive()]

    @staticmethod
    def opposing(team: str) -> str:
        return "enemy" if team == "player" else "player"

    def battlefield_effect(self) -> dict:
        effect = self.encounter.get("battlefield_effect", {})
        return effect if isinstance(effect, dict) else {}

    def resonance_multiplier(self) -> float:
        effect = self.battlefield_effect()
        if effect.get("type", "") == "resonance_surge" and self.round_number > int(effect.get("after_round", 999)):
            return float(effect.get("multiplier", 1.0))
        return 1.0

    def stat_mod_duration(self, base_duration: int) -> int:
        effect = self.battlefield_effect()
        if effect.get("type", "") == "modifier_decay":
            return max(1, base_duration - int(effect.get("decay_penalty", 0)))
        return base_duration

    def has_battlefield_tag(self, tag: str) -> bool:
        return tag in self.battlefield_effect().get("tags", [])

    def rounds_completed(self) -> int:
        return self.round_number - 1

    def outcome(self) -> str:
        """'' while the battle continues, else 'victory' or 'defeat'."""
        tag = str(self.objective_params.get("unit_tag", "protected"))
        protected = [u for u in self.player_units if "protected" in u.tags or (self.objective_type == "protect" and tag in u.tags)]
        if any(not u.is_alive() for u in protected):
            return "defeat"
        fighters = [u for u in self.living("player") if "protected" not in u.tags]
        enemies = self.living("enemy")
        if not enemies:
            return "victory"
        if self.objective_type == "defeat_target":
            targets = [u for u in self.enemy_units if str(self.objective_params.get("unit_tag", "target")) in u.tags]
            if targets and all(not u.is_alive() for u in targets):
                return "victory"
        # Surviving means somebody is still standing when the count runs out.
        if self.objective_type == "survive" and fighters and self.rounds_completed() >= int(self.objective_params.get("turns_required", 1)):
            return "victory"
        if not fighters:
            return "defeat"
        return ""

    def objective_progress(self) -> str:
        if self.objective_type == "survive":
            needed = int(self.objective_params.get("turns_required", 1))
            return f"{min(self.rounds_completed(), needed)}/{needed}"
        return ""

    # ── damage ──────────────────────────────────────────────────
    def offence_ratio(self, attacker: Unit, defender: Unit, kind: str, ignore: bool = False) -> float:
        atk = float(attacker.stat("atk" if kind == "physical" else "mag"))
        return 2.0 * atk / max(1.0, atk + self.defence_value(defender, "def" if kind == "physical" else "res", ignore))

    def resolve_move_type(self, move: dict, attacker: Unit, defender: Unit) -> str:
        """physical or magical; adaptive and hybrid moves resolve to the stronger side."""
        move_type = move.get("move_type", "physical")
        if move_type not in ("adaptive", "hybrid"):
            return move_type
        phys = 2.0 * attacker.stat("atk") / max(1.0, attacker.stat("atk") + self.defence_value(defender, "def"))
        mag = 2.0 * attacker.stat("mag") / max(1.0, attacker.stat("mag") + self.defence_value(defender, "res"))
        return "physical" if phys >= mag else "magical"

    def defence_value(self, defender: Unit, stat_name: str, ignore_brace: bool = False) -> float:
        # Brace no longer raises a stat in the party game: it scales the hit
        # itself (brace_damage_taken, applied in damage_base).
        return float(defender.stat(stat_name))

    def brace_damage_taken(self, defender: Unit) -> float:
        """Fraction of a hit a braced unit takes (Azure's bonus guards deeper)."""
        key = "brace_repeat_damage_multiplier" if defender.brace_repeat else "brace_damage_multiplier"
        return max(0.1, float(self.data.cfg(key)) - defender.brace_multiplier_bonus())

    @staticmethod
    def move_breaks_brace(move: dict) -> bool:
        tags = move.get("tags", [])
        return "guard_break" in tags or "resistance_break" in tags

    def pierces_brace(self, attacker: Unit, defender: Unit, move: dict) -> bool:
        """Greymaw Fang-style charms: an Edge hit ignores Brace a limited
        number of times per battle."""
        return (
            attacker.brace_pierce_left > 0 and defender.is_braced()
            and move.get("property", "") == "edge"
        )

    def affinity_of(self, defender: Unit, move: dict) -> str:
        """'weak', 'resist' or '' for this move against this defender: its
        property or its element (either weakness counts as a weakness hit)."""
        prop = move.get("property", "")
        element = move.get("element", "")
        if not prop and not element:
            return ""
        if (defender.has_status("exposed") or prop in defender.affinity.get("weak", [])
                or element in defender.affinity.get("weak_elements", [])):
            return "weak"
        if prop in defender.affinity.get("resist", []) or element in defender.affinity.get("resist_elements", []):
            return "resist"
        return ""

    def affinity_factor(self, defender: Unit, move: dict) -> float:
        """Property and element multipliers combined, kept within the soft bounds."""
        prop = move.get("property", "")
        factor = 1.0
        if prop and (defender.has_status("exposed") or prop in defender.affinity.get("weak", [])):
            factor *= float(self.data.cfg("weakness_multiplier"))
        elif prop in defender.affinity.get("resist", []) and not move.get("ignore_resist", False):
            factor *= float(self.data.cfg("resist_multiplier"))
        element = move.get("element", "")
        if element and element in defender.affinity.get("weak_elements", []):
            factor *= float(self.data.cfg("element_weak_multiplier"))
        elif element and element in defender.affinity.get("resist_elements", []) and not move.get("ignore_resist", False):
            factor *= float(self.data.cfg("element_resist_multiplier"))
        return min(float(self.data.cfg("affinity_cap")), max(float(self.data.cfg("affinity_floor")), factor))

    @staticmethod
    def kit_bonus(attacker: Unit, defender: Unit, move: dict) -> float:
        """Awakened-kit damage riders (moves.yaml): missing-HP scaling, a
        low-HP execute, per-debuff and per-distinct-move scaling."""
        bonus = float(move.get("execute_bonus", 0.0)) * (1.0 - defender.hp_ratio())
        low = move.get("low_hp_bonus")
        if low and defender.hp_ratio() < float(low["threshold"]):
            bonus += float(low["amount"])
        per_debuff = float(move.get("per_debuff_bonus", 0.0))
        if per_debuff > 0:
            count = len(defender.statuses) + sum(1 for m in defender.stat_mods if m["amount"] < 0)
            bonus += per_debuff * count
        bonus += float(move.get("distinct_move_bonus", 0.0)) * len(attacker.used_move_ids)
        return bonus

    def damage_multipliers(self, attacker: Unit, defender: Unit, move: dict, previous_move_id: str) -> float:
        multiplier = attacker.damage_dealt_multiplier(defender) * defender.damage_taken_multiplier()
        if attacker.riposte_rounds > 0:
            multiplier += float(self.data.cfg("riposte_damage_bonus"))
        passive = attacker.passive()
        if passive.get("type", "") == "variety_bonus":
            move_id = Unit.move_id_of(move)
            if previous_move_id != "" and previous_move_id != move_id:
                multiplier += float(passive.get("amount", 0.0))
        effect = attacker.awakening_effect()
        if attacker.awakening_active():
            multiplier += float(self.data.cfg("awaken_power_bonus"))
        elif attacker.resonant():
            multiplier += float(self.data.cfg("resonant_power_bonus"))
        if move.get("slot", "") == "gambit" and attacker.awakening_effect_active("empowered_gambit"):
            multiplier += float(effect.get("power_bonus", 0.0))
        if attacker.awakening_effect_active("perfect_edge"):
            multiplier += float(effect.get("power_bonus", 0.0))
        if attacker.awakening_effect_active("resonance_surge"):
            multiplier += float(effect.get("power_bonus", 0.0))
        if self.is_melee(move):
            if attacker.position == "back":
                multiplier *= float(self.data.cfg("back_row_melee_multiplier"))
            multiplier *= self.melee_taken_factor(defender)
        if attacker.entity_passive_type() == "terrain_damage_bonus":
            for tag in attacker.entity_passive().get("terrain_tags", []):
                if self.has_battlefield_tag(tag):
                    multiplier += float(attacker.entity_passive().get("amount", 0.0))
                    break
        if attacker.entity_passive_type() == "flanking_bonus" and defender.hit_this_round:
            multiplier += float(attacker.entity_passive().get("amount", 0.0))
        for bonus in _equipment_effects(attacker, "property_bonus"):
            if move.get("property", "") == bonus.get("property"):
                multiplier += float(bonus.get("amount", 0.0))
        multiplier += self.kit_bonus(attacker, defender, move)
        multiplier *= self.affinity_factor(defender, move)
        if attacker.has_status("hexed"):
            for unit in self.living(defender.team):
                if unit.entity_passive_type() == "hex_amplifier":
                    multiplier *= 1.0 - float(unit.entity_passive().get("amount", 0.0))
                    break
        return multiplier

    def is_melee(self, move: dict) -> bool:
        return int(move.get("range", 1)) <= int(self.data.cfg("melee_range"))

    def melee_taken_factor(self, defender: Unit) -> float:
        """Defender-side cut to close blows: back row and ranged stance, capped."""
        factor = 1.0
        if defender.position == "back":
            factor *= float(self.data.cfg("back_row_melee_taken"))
        if defender.ranged_stance:
            factor *= float(self.data.cfg("ranged_stance_melee_taken"))
        return max(1.0 - float(self.data.cfg("range_mitigation_cap")), factor)

    def damage_base(self, attacker: Unit, defender: Unit, move: dict, previous_move_id: str = "", release: bool = False) -> float:
        resolved = self.resolve_move_type(move, attacker, defender)
        ignore = self.move_breaks_brace(move) or self.pierces_brace(attacker, defender, move)
        if move.get("move_type") == "hybrid":
            phys = self.offence_ratio(attacker, defender, "physical", ignore)
            arc = self.offence_ratio(attacker, defender, "magical", ignore)
            major = float(self.data.cfg("hybrid_major"))
            ratio = major * max(phys, arc) + (1.0 - major) * min(phys, arc)
        else:
            ratio = self.offence_ratio(attacker, defender, resolved, ignore)
        base = float(move.get("power", 0)) * ratio * self.damage_multipliers(attacker, defender, move, previous_move_id)
        base *= attacker.damage_scale
        if defender.is_braced() and not ignore:
            base *= self.brace_damage_taken(defender)
        if defender.has_status("deflecting"):
            base *= float(self.data.cfg("deflect_damage_taken"))
        if release and defender.is_braced():
            base *= float(self.data.cfg("telegraph_brace_multiplier"))
        if defender.broken_rounds > 0:
            base *= float(self.data.cfg("stagger_broken_damage"))
        return base

    def damage_range(self, attacker: Unit, defender: Unit, move: dict, previous_move_id: str = "") -> tuple:
        base = self.damage_base(attacker, defender, move, previous_move_id)
        low = max(1, math.floor(base * float(self.data.cfg("variance_low"))))
        high = max(1, math.floor(base * float(self.data.cfg("variance_high"))))
        return (low, high)

    def timing_factor(self, attacker: Unit) -> float:
        """A timed blow: the party's land harder, an enemy's land softer."""
        if self._timing not in ("good", "perfect"):
            return 1.0
        return float(self.data.cfg(f"timed_{'strike' if attacker.team == 'player' else 'guard'}_{self._timing}"))

    def roll_damage(self, base: float) -> int:
        low = float(self.data.cfg("variance_low"))
        high = float(self.data.cfg("variance_high"))
        return max(1, math.floor(base * (low + (high - low) * self.dice.roll())))

    def accuracy_of(self, attacker: Unit, move: dict) -> float:
        accuracy = float(move.get("accuracy", 1.0))
        if attacker.awakening_effect_active("perfect_edge"):
            accuracy = max(accuracy, float(attacker.awakening_effect().get("accuracy_override", 1.0)))
        return accuracy

    # ── initiative ──────────────────────────────────────────────
    def initiative_mod(self, action: dict) -> float:
        actor: Unit = action["actor"]
        bonus = float(actor.initiative_bonus())
        if action["kind"] == "move":
            bonus += float(action["move"].get("speed", 0))
        return bonus

    def order_actions(self, actions: list) -> list:
        band = float(self.data.cfg("speed_band"))
        priority = float(self.data.cfg("priority_bonus"))
        scored = []
        for index, action in enumerate(actions):
            actor: Unit = action["actor"]
            score = float(actor.stat("spd")) + self.initiative_mod(action) + self.dice.roll() * band
            if action["kind"] in PRIORITY_KINDS:
                score += priority
            scored.append((score, index, action))
        scored.sort(key=lambda entry: (-entry[0], entry[1]))
        return [entry[2] for entry in scored]

    def projected_order(self) -> list:
        living = [u for u in self.all_units() if u.is_alive()]
        indexed = list(enumerate(living))
        indexed.sort(key=lambda pair: (-float(pair[1].stat("spd") + pair[1].initiative_bonus()), pair[0]))
        return [u for _, u in indexed]

    # ── enemy decisions ─────────────────────────────────────────
    def plan_enemy_actions(self) -> list:
        return [choose_action(unit, self) for unit in self.living("enemy")]

    # ── execution ───────────────────────────────────────────────
    def execute(self, action: dict) -> list:
        actor: Unit = action["actor"]
        if not actor.is_alive():
            return []
        kind = action["kind"]
        if actor.broken_rounds > 0:
            actor.broken_skipped = True
            return [{"type": "action_start", "actor": actor, "label": "Broken"}, {"type": "hold", "actor": actor}]
        # How well the player met this blow: "", "good" or "perfect".
        self._timing = str(action.get("timing", ""))
        # Awaken rides on the action: the Crest awakens, then the action resolves.
        events = self._execute_awaken(actor) if action.get("awaken") and kind != "awaken" else []
        if kind == "brace":
            events += self._execute_brace(actor)
        elif kind == "item":
            events += self._execute_item(actor, action)
        elif kind == "awaken":
            events += self._execute_awaken(actor)
        elif kind == "hold":
            events += [{"type": "action_start", "actor": actor, "label": "…"}, {"type": "hold", "actor": actor}]
        elif kind == "windup":
            events += self._execute_windup(actor, action)
        else:
            events += self._execute_move(actor, action)
        self._check_surges(events)
        self._process_crest_events(events)
        self._check_phases(events)
        return events

    def _execute_brace(self, actor: Unit) -> list:
        extra = 0
        if actor.entity_passive_type() == "brace_extension":
            extra = int(actor.entity_passive().get("extra_turns", 1))
        actor.brace(extra)
        return [
            {"type": "action_start", "actor": actor, "label": "Brace"},
            {"type": "brace", "actor": actor},
            {"type": "crest", "unit": actor, "event": "braced"},
        ]

    def _execute_awaken(self, actor: Unit) -> list:
        if not actor.awakening_ready():
            return [{"type": "action_start", "actor": actor, "label": "Awaken"}, {"type": "fizzle", "actor": actor}]
        actor.awaken()
        return [
            {"type": "action_start", "actor": actor, "label": "Awaken"},
            {"type": "awaken", "actor": actor, "effect": actor.awakening_effect().get("type", "")},
        ]

    def _execute_item(self, actor: Unit, action: dict) -> list:
        item_id = action.get("item_id", "")
        item = self.data.items.get(item_id, {})
        target: Unit = action.get("target") or actor
        events = [{"type": "action_start", "actor": actor, "target": target, "label": item.get("name", "Item")}]
        if int(self.inventory.get(item_id, 0)) <= 0 or not item:
            events.append({"type": "fizzle", "actor": actor})
            return events
        effect = item.get("battle_effect", {})
        kind = effect.get("type", "")
        if kind == "revive":
            if target.is_alive():
                events.append({"type": "fizzle", "actor": actor})
                return events
            target.hp = max(1, math.floor(target.max_hp * float(effect.get("ratio", 0.3))))
            events.append({"type": "revive", "target": target, "amount": target.hp})
        elif not target.is_alive():
            events.append({"type": "fizzle", "actor": actor})
            return events
        elif kind == "heal":
            before = target.hp
            target.heal(int(effect.get("amount", 0)))
            events.append({"type": "heal", "target": target, "amount": target.hp - before})
        elif kind == "cure":
            removed = target.remove_statuses(list(effect.get("statuses", [])))
            events.append({"type": "cure", "target": target, "statuses": removed})
        elif kind == "resonance":
            gained = target.add_resonance_amount(int(effect.get("amount", 0)))
            events.append({"type": "resonance", "unit": target, "amount": gained, "source": "item"})
        self.inventory[item_id] = int(self.inventory[item_id]) - 1
        events.append({"type": "item_used", "actor": actor, "item_id": item_id})
        return events

    def _execute_windup(self, actor: Unit, action: dict) -> list:
        move = action["move"]
        target: Unit = action.get("target")
        actor.pending = {"move": move, "target": target, "due_round": self.round_number + 1, "delayed": False}
        return [
            {"type": "action_start", "actor": actor, "target": target, "label": move.get("name", "?")},
            {"type": "windup", "actor": actor, "target": target, "move_name": move.get("name", "?")},
        ]

    def _targets_for(self, actor: Unit, action: dict, events: list) -> list:
        move = action["move"]
        rule = move.get("target_rule", "enemy")
        if rule == "self":
            return [actor]
        if rule == "all_enemies":
            return self.living(self.opposing(actor.team))
        target: Unit | None = action.get("target")
        if target is None or not target.is_alive():
            pool = self.living(self.opposing(actor.team))
            if not pool:
                return []
            target = pool[self.dice.pick(len(pool))]
            events.append({"type": "retarget", "actor": actor, "target": target})
        return [target]

    def _execute_move(self, actor: Unit, action: dict) -> list:
        move = actor.effective_move(action["move"])
        action = dict(action, move=move)   # targeting sees an awakened Art's reach
        events: list = []
        previous_move_id = actor.last_move_id
        release = bool(action.get("release", False))
        if release:
            if actor.pending is not None and actor.pending["due_round"] > self.round_number:
                # Staggered while winding up: the attack falters this round.
                return [{"type": "action_start", "actor": actor, "label": move.get("name", "?")},
                        {"type": "falter", "actor": actor}]
            actor.pending = None

        if actor.is_move_blocked_by_hex(move):
            actor.note_move_used(move)
            events.append({"type": "blocked", "actor": actor, "move_name": move.get("name", "?"), "reason": "Hex"})
            return events

        fail = 1.0 - actor.status_factor_complement("fail_chance")
        if fail > 0 and self.dice.roll() < fail:
            actor.note_move_used(move)
            events.append({"type": "blocked", "actor": actor, "move_name": move.get("name", "?"), "reason": "Petrified"})
            return events

        targets = self._targets_for(actor, action, events)
        if not targets:
            return events

        actor.note_move_used(move)
        if not self.is_melee(move):
            actor.ranged_stance = True
        events.append({"type": "action_start", "actor": actor, "target": targets[0], "label": move.get("name", "?")})
        cost = actor.resonance_cost_of(move)
        if cost > 0:
            actor.resonance = max(0, actor.resonance - cost)
            events.append({"type": "resonance_spent", "unit": actor, "amount": cost})
        if actor.hp_ratio() < float(self.data.cfg("low_hp_threshold")):
            events.append({"type": "crest", "unit": actor, "event": "low_hp_action"})
        if previous_move_id != "" and previous_move_id != Unit.move_id_of(move):
            events.append({"type": "crest", "unit": actor, "event": "varied_move"})
        if move.get("slot", "") == "gambit":
            events.append({"type": "crest", "unit": actor, "event": "gambit_used"})
        if int(move.get("resonance_bonus", 0)) > 0:
            events.append({"type": "resonance", "unit": actor, "amount": actor.add_resonance_amount(int(move["resonance_bonus"])), "source": "move"})

        accuracy = self.accuracy_of(actor, move)
        if move.get("target_rule", "enemy") == "enemy" and targets[0].has_status("evasive"):
            penalty = (1.0 - float(self.data.cfg("evasive_accuracy"))) * targets[0].status_factor("evasion_scale")
            accuracy *= 1.0 - penalty
        if self.dice.roll() >= accuracy:
            events.append({"type": "miss", "actor": actor, "target": targets[0], "move_name": move.get("name", "?")})
            self._spend_riposte(actor, move)
            self._aftermath(actor, move, events)
            return events

        single = move.get("target_rule", "enemy") not in ("self", "all_enemies")
        decay = self.stat_mod_duration(int(self.data.cfg("stat_decay_duration"))) + 1
        for target in targets:
            if not target.is_alive():
                continue
            if single:
                target = self._apply_interception(actor, target, events)
            if int(move.get("power", 0)) > 0 and target.team != actor.team:
                self._land_hit(actor, target, move, previous_move_id, release, events)
            for mod in move.get("target_stat_mods", []):
                if target is actor:
                    break
                if int(mod["amount"]) > 0 and target.has_status("hexed"):
                    continue
                target.apply_stat_mod(mod["stat"], int(mod["amount"]), decay)
                if int(mod["amount"]) < 0:
                    actor.debuffs_applied += 1
                events.append({"type": "stat_mod", "target": target, "stat": mod["stat"], "amount": int(mod["amount"])})
            if move.get("dispel_buffs", False) and target.team != actor.team:
                removed = [m for m in target.stat_mods if m["amount"] > 0]
                target.stat_mods = [m for m in target.stat_mods if m["amount"] <= 0]
                if removed:
                    events.append({"type": "dispel", "target": target, "count": len(removed)})
            for effect in move.get("status_effects", []):
                if effect.get("target", "enemy") != "enemy" or target.team == actor.team:
                    continue
                self._apply_status(actor, target, effect, events)

        for mod in move.get("self_stat_mods", []):
            if int(mod["amount"]) > 0 and actor.has_status("hexed"):
                continue
            actor.apply_stat_mod(mod["stat"], int(mod["amount"]), decay)
            events.append({"type": "stat_mod", "target": actor, "stat": mod["stat"], "amount": int(mod["amount"])})
            if int(mod["amount"]) > 0:
                self._mirror_buff(actor, mod["stat"], int(mod["amount"]), decay, events)
        for effect in move.get("status_effects", []):
            if effect.get("target", "enemy") == "self":
                self._apply_status(actor, actor, effect, events)
        heal = float(move.get("heal_party", 0.0))
        if heal > 0:
            for ally in self.living(actor.team):
                before = ally.hp
                ally.heal(max(1, math.floor(ally.max_hp * heal)))
                events.append({"type": "heal", "target": ally, "amount": ally.hp - before})
        self._spend_riposte(actor, move)
        self._aftermath(actor, move, events)
        return events

    def _resolve_survival(self, unit: Unit, events: list) -> None:
        """After a hit: a survive_lethal passive that just fired announces
        itself and applies its surge (Resonance, then stat mods)."""
        if not unit.survived_pending:
            return
        unit.survived_pending = False
        entry = next((e for e in unit.passive_effects if e["effect"].get("type") == "survive_lethal"), None)
        if entry is None:
            return
        effect = entry["effect"]
        events.append({"type": "survive_lethal", "unit": unit, "name": entry["passive"]})
        amount = int(effect.get("resonance", 0))
        if amount > 0:
            events.append({"type": "resonance", "unit": unit, "amount": unit.add_resonance_amount(amount), "source": "passive"})
        for mod in effect.get("stat_mods", []):
            unit.apply_stat_mod(mod["stat"], int(mod["amount"]), self.stat_mod_duration(int(effect.get("duration", 1))) + 1)
            events.append({"type": "stat_mod", "target": unit, "stat": mod["stat"], "amount": int(mod["amount"])})

    @staticmethod
    def _spend_riposte(actor: Unit, move: dict) -> None:
        """A readied Riposte is spent by the next attack, hit or miss."""
        if int(move.get("power", 0)) > 0:
            actor.riposte_rounds = 0

    def _land_hit(self, actor: Unit, target: Unit, move: dict, previous_move_id: str, release: bool, events: list) -> None:
        was_debuffed = target.has_debuff()
        affinity = self.affinity_of(target, move)
        pierced = self.pierces_brace(actor, target, move) and not self.move_breaks_brace(move)
        was_braced = target.is_braced()
        base = self.damage_base(actor, target, move, previous_move_id, release) * self.timing_factor(actor)
        damage = self.roll_damage(base)
        target.take_damage(damage)
        if pierced:
            actor.brace_pierce_left -= 1
        events.append({
            "type": "damage", "actor": actor, "target": target, "amount": damage,
            "move_name": move.get("name", "?"), "ko": not target.is_alive(),
            "affinity": affinity, "pierced": pierced,
        })
        self._resolve_survival(target, events)
        steal = int(damage * float(move.get("lifesteal", 0.0)))
        opening = was_debuffed or target.has_status("exposed")
        if steal > 0 and actor.is_alive() and (opening or not move.get("lifesteal_requires_opening", False)):
            actor.heal(steal)
            events.append({"type": "lifesteal", "actor": actor, "amount": steal})
        drain = int(move.get("resonance_drain", 0))
        if drain > 0 and target.is_alive() and target.resonance > 0:
            drained = min(drain, target.resonance)
            target.resonance -= drained
            events.append({"type": "resonance_spent", "unit": target, "amount": drained})
        if move.get("staggers", False) and target.is_alive():
            self._stagger(target, events)
        if target.is_alive() and target.has_status("deflecting") and target is not actor:
            reflected = max(1, math.floor(damage * float(self.data.cfg("deflect_reflect"))))
            actor.take_damage(reflected)
            events.append({"type": "counter", "actor": target, "target": actor, "amount": reflected, "ko": not actor.is_alive()})
            self._resolve_survival(actor, events)
        thorns = sum(float(e["effect"].get("share", 0.0)) for e in target.passive_effects
                     if e["effect"].get("type") == "contact_retaliation")
        spines = min(max(1, math.floor(damage * thorns)), actor.hp - 1) if thorns > 0 else 0
        if spines > 0 and self.is_melee(move) and target.is_alive() and target is not actor:
            # Contact retaliation: a close blow on a thorned foe cuts back,
            # but thorns never fell the striker.
            actor.take_damage(spines)
            events.append({"type": "counter", "actor": target, "target": actor, "amount": spines,
                           "ko": False, "source": "thorns"})
        guarded = was_braced and not pierced and not self.move_breaks_brace(move)
        if guarded and target.is_alive() and target.riposte_eligible:
            # The guard held: the next attack is a Riposte.
            target.riposte_eligible = False
            target.riposte_rounds = int(self.data.cfg("riposte_rounds"))
            events.append({"type": "riposte", "unit": target})
            gained = target.add_resonance_amount(int(self.data.cfg("riposte_resonance")))
            if gained > 0:
                events.append({"type": "resonance", "unit": target, "amount": gained, "source": "riposte"})
        events.append({"type": "crest", "unit": actor, "event": "hit_landed"})
        events.append({"type": "crest", "unit": target, "event": "damage_taken"})
        if move.get("slot", "") == "gambit":
            actor.gambits_landed += 1
            events.append({"type": "crest", "unit": actor, "event": "gambit_hit"})
        if self.resolve_move_type(move, actor, target) == "magical":
            events.append({"type": "crest", "unit": actor, "event": "magical_hit"})
        if was_debuffed:
            events.append({"type": "crest", "unit": actor, "event": "hit_debuffed_target"})
        if target.has_status("hexed"):
            events.append({"type": "crest", "unit": actor, "event": "hit_hexed_target"})
        if release and was_braced:
            events.append({"type": "crest", "unit": target, "event": "telegraph_braced"})
        for bonus in _equipment_effects(actor, "resonance_vs_status"):
            if any(target.has_status(s) for s in bonus.get("statuses", [])) or (target.staggered and "staggered" in bonus.get("statuses", [])):
                events.append({"type": "resonance", "unit": actor, "amount": actor.add_resonance_amount(int(bonus.get("amount", 0))), "source": "equipment"})
        if affinity == "weak" and target.is_alive():
            events.append({"type": "crest", "unit": actor, "event": "weakness_hit"})
            self._stagger(target, events)
        if target.team == "enemy" and target.is_alive() and target.broken_rounds == 0:
            self._build_stagger(target, move, affinity, events)

        effect = actor.awakening_effect()
        if move.get("slot", "") == "gambit" and actor.awakening_effect_active("empowered_gambit"):
            steal = int(damage * float(effect.get("lifesteal", 0.0)))
            if steal > 0:
                actor.heal(steal)
                events.append({"type": "lifesteal", "actor": actor, "amount": steal})
        if target.is_alive() and target.awakening_effect_active("counter_stance"):
            reflected = max(1, math.floor(damage * float(target.awakening_effect().get("counter_damage", 0.0))))
            actor.take_damage(reflected)
            events.append({"type": "counter", "actor": target, "target": actor, "amount": reflected, "ko": not actor.is_alive()})
            self._resolve_survival(actor, events)
        if target.is_alive() and actor.awakening_effect_active("scorched_ground"):
            target.apply_status("scorched", int(effect.get("dot_duration", 3)), int(effect.get("dot_damage", 0)))
            events.append({"type": "status", "target": target, "status": "scorched"})
        if target.is_alive() and actor.surge_expose_ready:
            actor.surge_expose_ready = False
            target.apply_status("exposed", int(effect.get("expose_duration", 1)) + 1)
            events.append({"type": "status", "target": target, "status": "exposed"})

    def _build_stagger(self, target: Unit, move: dict, affinity: str, events: list) -> None:
        """Fill an enemy's stagger gauge; at 100 it Breaks."""
        gain = float(self.data.cfg("stagger_weak" if affinity == "weak" else "stagger_hit"))
        if move.get("staggers", False) or self.move_breaks_brace(move):
            gain = max(gain, float(self.data.cfg("stagger_break")))
        if self._timing == "perfect":
            gain += float(self.data.cfg("timed_perfect_stagger"))
        if "boss" in target.tags:
            gain *= float(self.data.cfg("stagger_boss_rate"))
        target.stagger = min(100, target.stagger + math.floor(gain))
        if target.stagger >= 100:
            target.stagger = 0
            target.broken_rounds = int(self.data.cfg("stagger_broken_rounds"))
            target.pending = None
            events.append({"type": "broken", "target": target})

    @staticmethod
    def _stagger(target: Unit, events: list) -> None:
        """Staggered: the guard drops and a wind-up slips a round."""
        target.staggered = True
        target.braced_rounds = 0
        delayed = False
        if target.pending is not None and not target.pending["delayed"]:
            target.pending["due_round"] += 1
            target.pending["delayed"] = True
            delayed = True
        events.append({"type": "stagger", "target": target, "delayed": delayed})

    def _apply_status(self, actor: Unit, target: Unit, effect: dict, events: list) -> None:
        status_name = effect.get("status", "")
        if target.team != actor.team and target.status_resist > 0 and self.dice.roll() < target.status_resist:
            events.append({"type": "resisted", "target": target, "status": status_name})
            return
        kind = self.data.status_kind(status_name)
        duration = int(effect.get("duration", 1)) + actor.status_duration_bonus()
        if kind != "dot":
            duration += 1
        if status_name == "hexed":
            target.stat_mods = [m for m in target.stat_mods if m["amount"] <= 0]
        target.apply_status(status_name, duration, int(effect.get("value", 0)))
        if target.team != actor.team:
            actor.statuses_applied += 1
            events.append({"type": "status", "target": target, "status": status_name})
            events.append({"type": "crest", "unit": actor, "event": "status_applied"})
        else:
            events.append({"type": "status", "target": target, "status": status_name})
        if status_name == "hexed" and actor.awakening_effect_active("hex_saturation"):
            for move_id in list(target.cooldowns):
                target.cooldowns[move_id] = int(target.cooldowns[move_id]) + int(actor.awakening_effect().get("cooldown_penalty", 1))

    def _aftermath(self, actor: Unit, move: dict, events: list) -> None:
        """Effects on the user whether the move hit or missed (a pounce
        leaves the attacker exposed either way)."""
        for effect in move.get("aftermath_self_statuses", []):
            actor.apply_status(effect["status"], int(effect.get("duration", 1)) + 1)
            events.append({"type": "status", "target": actor, "status": effect["status"]})

    def _mirror_buff(self, actor: Unit, stat_name: str, amount: int, duration: int, events: list) -> None:
        for unit in self.living(self.opposing(actor.team)):
            if unit.entity_passive_type() == "copy_last_buff" and not unit.has_status("hexed"):
                unit.apply_stat_mod(stat_name, amount, duration)
                events.append({"type": "mirror", "unit": unit, "stat": stat_name, "amount": amount})

    def _apply_interception(self, actor: Unit, target: Unit, events: list) -> Unit:
        # Cover: a Braced ally with the passive steps in front of the blow.
        for ally in self.living(target.team):
            if ally is not target and ally.is_braced() and not target.is_braced() and ally.covers():
                events.append({"type": "intercept", "protector": ally, "original_target": target})
                events.append({"type": "crest", "unit": ally, "event": "ally_protected"})
                return ally
        for ally in self.living(target.team):
            if ally is target or not ally.is_alive():
                continue
            if ally.entity_passive_type() != "intercept_adjacent":
                continue
            chance = float(ally.entity_passive().get("chance", 0.0))
            if self.dice.roll() < chance:
                events.append({"type": "intercept", "protector": ally, "original_target": target})
                events.append({"type": "crest", "unit": ally, "event": "ally_protected"})
                return ally
        return target

    # ── resonance and phases ────────────────────────────────────
    def _gain_for(self, unit: Unit, event: str) -> int:
        if not unit.crest:
            # A Crestless gauge fills only on the events its build names.
            amount = unit.resonance_gain.get(event)
        else:
            amount = unit.crest.get("resonance_gain", {}).get(event)
            if amount is None:
                amount = self.data.cfg("generic_resonance").get(event)
        if amount is None:
            return 0
        bonus = 0
        for effect in _equipment_effects(unit, "resonance_on_event"):
            if effect.get("event") == event:
                bonus += int(effect.get("amount", 0))
        # floor(x + 0.5): the same half-up rounding in both runtimes.
        return unit.add_resonance_amount(math.floor(float(amount + bonus) * self.resonance_multiplier() + 0.5))

    def _process_crest_events(self, events: list) -> None:
        for event in list(events):
            if event["type"] != "crest":
                continue
            unit: Unit = event["unit"]
            event["gained"] = self._gain_for(unit, event["event"])
        for unit in self.all_units():
            if not unit.awakening_announced and unit.awakening_ready():
                unit.awakening_announced = True
                events.append({"type": "awakening_ready", "unit": unit})

    def _check_surges(self, events: list) -> None:
        """crest_surge passives: close to falling, the Crest awakens by itself."""
        for unit in self.all_units():
            if not unit.is_alive() or unit.awakened or unit.has_status("rejected"):
                continue
            entry = next((e for e in unit.passive_effects if e["effect"].get("type") == "crest_surge"), None)
            if entry is None or unit.hp_ratio() >= float(entry["effect"]["below"]):
                continue
            form = self.data.cast[entry["effect"]["form"]]
            settled = bool(unit.crest) and unit.crest["id"] != form["crest_id"]
            if not unit.crest or (settled and entry["effect"].get("unsettles")):
                # Not his Crest yet, or no longer settled: he has the form's Crest and moves.
                unit.surge_return = {"crest": unit.crest, "moves": unit.moves}
                unit.crest = self.data.crests[form["crest_id"]]
                unit.moves = [copy.deepcopy(self.data.moves[m]) for m in form["move_ids"]]
            unit.surge(int(entry["effect"]["rounds"]) + 1)   # the rest of this round, then `rounds` more
            events.append({"type": "surge", "unit": unit, "name": entry["passive"], "line": entry["effect"]["line"]})
            events.append({"type": "awaken", "actor": unit, "effect": unit.awakening_effect().get("type", "")})
            before = unit.hp
            unit.heal(max(1, math.floor(unit.max_hp * float(entry["effect"]["mend"]))))
            events.append({"type": "heal", "target": unit, "amount": unit.hp - before})

    def _end_surges(self, events: list) -> None:
        for unit in self.all_units():
            if unit.surge_return is None or unit.awakening_active():
                continue
            unit.crest = unit.surge_return["crest"]
            unit.moves = unit.surge_return["moves"]
            unit.surge_return = None
            unit.resonance = 0
            line = next(e["effect"]["end_line"] for e in unit.passive_effects if e["effect"].get("type") == "crest_surge")
            events.append({"type": "surge_end", "unit": unit, "line": line})

    def _check_phases(self, events: list) -> None:
        for unit in list(self.enemy_units):
            if not unit.is_alive() or not unit.phases:
                continue
            while unit.phase_index + 1 < len(unit.phases):
                trigger = unit.phases[unit.phase_index + 1].get("trigger", {})
                kind = trigger.get("type", "")
                met = (kind == "hp_below" and unit.hp_ratio() < float(trigger.get("threshold", 0.0))) or (
                    kind == "round" and self.round_number >= int(trigger.get("round", 999)))
                if not met:
                    break
                _enter_phase(unit, unit.phase_index + 1, self.data, events)
                summon = unit.phases[unit.phase_index].get("summon")
                if summon:
                    self._summon(summon, events)

    def _summon(self, build: dict, events: list) -> None:
        unit = create_unit(build, "enemy", len(self.enemy_units), self.data)
        self.enemy_units.append(unit)
        events.append({"type": "summon", "unit": unit})

    # ── round end ───────────────────────────────────────────────
    @staticmethod
    def dot_amount(unit: Unit, status: dict) -> int:
        """A dot's tick: its flat value, or an escalating share of max HP
        (Poison steps up each tick, capped on bosses)."""
        spec = unit.status_spec(status["name"])
        steps = spec.get("escalate")
        if not steps:
            return int(status.get("value", 0))
        share = float(steps[min(int(status.get("step", 0)), len(steps) - 1)])
        if "boss" in unit.tags:
            share = min(share, float(spec.get("boss_cap", share)))
        status["step"] = int(status.get("step", 0)) + 1
        return max(1, math.floor(unit.max_hp * share))

    def end_round(self) -> list:
        events: list = []
        for unit in self.all_units():
            if not unit.is_alive():
                continue
            for status in list(unit.statuses):
                if self.data.status_kind(status["name"]) != "dot":
                    continue
                amount = self.dot_amount(unit, status)
                if amount > 0:
                    unit.lose_hp(amount)
                    events.append({"type": "dot", "target": unit, "status": status["name"], "amount": amount, "ko": not unit.is_alive()})
            if unit.is_alive() and unit.awakening_effect_active("resonance_surge"):
                # The surge strains its bearer but never knocks them out.
                recoil = min(max(1, math.floor(unit.max_hp * float(unit.awakening_effect().get("recoil", 0.0)))), unit.hp - 1)
                if recoil > 0:
                    unit.lose_hp(recoil)
                    events.append({"type": "recoil", "target": unit, "amount": recoil})
        self._check_surges(events)
        for unit in self.enemy_units:
            if unit.broken_rounds > 0:
                if unit.broken_skipped:
                    unit.broken_rounds -= 1
                    unit.broken_skipped = False
            elif not unit.hit_this_round:
                unit.stagger = max(0, unit.stagger - int(self.data.cfg("stagger_decay")))
        for unit in self.all_units():
            if unit.is_alive():
                unit.on_round_end()
        self._end_surges(events)
        self.round_number += 1
        self._check_phases(events)
        self._process_crest_events(events)
        return events


# ── Enemy decisions ──────────────────────────────────────────────────

def _profile(battle: Battle, name: str) -> dict:
    profiles = battle.data.cfg("ai_profiles")
    return profiles.get(name) or profiles["legacy"]


def _score(unit: Unit, move: dict, target: Unit, battle: Battle, profile: dict) -> float:
    low, high = battle.damage_range(unit, target, move, unit.last_move_id)
    if int(move.get("power", 0)) <= 0:
        low = high = 0
    accuracy = battle.accuracy_of(unit, move)
    mid = (low + high) / 2.0
    score = mid * accuracy * float(profile.get("damage", 1.0))
    if high >= target.hp and int(move.get("power", 0)) > 0:
        score += float(profile.get("ko", 0.0)) * accuracy
    for effect in move.get("status_effects", []):
        if effect.get("target", "enemy") == "enemy" and not target.has_status(effect.get("status", "")):
            score += float(profile.get("status", 0.0))
    for mod in move.get("target_stat_mods", []):
        if int(mod["amount"]) < 0 and not target.has_debuff():
            score += float(profile.get("debuff", 0.0))
    if unit.hp_ratio() < float(profile.get("self_risk_hp", 0.0)):
        for mod in move.get("self_stat_mods", []):
            if int(mod["amount"]) < 0:
                score -= float(profile.get("self_risk", 0.0))
    score += float(profile.get("finisher", 0.0)) * (1.0 - target.hp_ratio())
    if target.has_status("exposed") or target.staggered:
        score += float(profile.get("exposed", 0.0))
    score += float(profile.get("target_resonance", 0.0)) * target.resonance
    if "guard_break" in move.get("tags", []) and target.brace_streak >= 2:
        score += float(profile.get("punish_brace", 0.0))
    if "protected" in target.tags:
        score += float(profile.get("target_protected", 0.0))
    if move.get("dispel_buffs", False) and any(m["amount"] > 0 for m in target.stat_mods):
        score += float(profile.get("dispel", 0.0))
    return score


def choose_action(unit: Unit, battle: Battle) -> dict:
    """One enemy's action for this round. Mirrors EnemyAI.choose_action."""
    action = _choose_enemy_action(unit, battle)
    if unit.awakening_ready() and int(_profile(battle, unit.ai_profile).get("awaken", 1)) > 0:
        action["awaken"] = True
    return action


def _choose_enemy_action(unit: Unit, battle: Battle) -> dict:
    if unit.pending is not None:
        if unit.pending["due_round"] <= battle.round_number:
            return {"actor": unit, "kind": "move", "move": unit.pending["move"], "target": unit.pending["target"], "release": True}
        return {"actor": unit, "kind": "hold", "move": {}, "target": None}
    profile = _profile(battle, unit.ai_profile)

    candidates = [m for m in unit.command_moves() if unit.is_move_available(m)]
    # A Crestless boss spends a full gauge at once: an affordable Resonance Art
    # pre-empts the rotation (which does not advance) but never an entry move.
    arts = [m for m in candidates if int(m.get("resonance_cost", 0)) > 0] if unit.resonance_gain else []
    if arts and not unit.forced_move:
        candidates = arts
    elif unit.forced_move:
        forced = [m for m in candidates if Unit.move_id_of(m) == unit.forced_move]
        unit.forced_move = ""
        if forced:
            candidates = forced
    elif unit.rotation:
        step = unit.rotation[unit.rotation_index % len(unit.rotation)]
        unit.rotation_index += 1
        wanted = [step["move"]] if "move" in step else list(step.get("pick", []))
        narrowed = [m for m in candidates if Unit.move_id_of(m) in wanted]
        if narrowed:
            candidates = narrowed

    targets = battle.living(Battle.opposing(unit.team))
    best_score = -1.0
    best = {"actor": unit, "kind": "brace", "move": {}, "target": None}
    brace_below = float(profile.get("brace_below_hp", 0.0))
    if brace_below > 0.0 and unit.hp_ratio() < brace_below:
        best_score = float(profile.get("brace_value", 0.0))
    noise = float(profile.get("noise", 0.0))
    for move in candidates:
        if move.get("target_rule", "enemy") == "all_enemies":
            score = sum(_score(unit, move, t, battle, profile) for t in targets)
            if noise > 0.0:
                score += battle.dice.roll() * noise
            if score > best_score:
                best_score = score
                best = {"actor": unit, "kind": "move", "move": move, "target": targets[0] if targets else None}
            continue
        if move.get("target_rule", "enemy") == "self":
            score = float(profile.get("self_move", 6.0))
            if noise > 0.0:
                score += battle.dice.roll() * noise
            if score > best_score:
                best_score = score
                best = {"actor": unit, "kind": "move", "move": move, "target": unit}
            continue
        for target in targets:
            score = _score(unit, move, target, battle, profile)
            if noise > 0.0:
                score += battle.dice.roll() * noise
            if score > best_score:
                best_score = score
                best = {"actor": unit, "kind": "move", "move": move, "target": target}
    if best["kind"] == "move" and best["move"].get("telegraph", False):
        best["kind"] = "windup"
    return best


# ── Running battles (simulation and replay) ──────────────────────────

PlayerPolicy = Callable[[Unit, Battle], dict]


def run_round(battle: Battle, player_actions: list) -> list:
    """Resolve one round: the given player actions plus enemy AI.

    Returns the round's events in order. Mirrors the controller's
    _resolve_round + resolver.end_round sequence.
    """
    events: list = []
    actions = list(player_actions) + battle.plan_enemy_actions()
    for action in battle.order_actions(actions):
        if battle.outcome():
            break
        if not action["actor"].is_alive():
            continue
        if battle.press is not None:
            action["timing"] = battle.press(action)
        events.extend(battle.execute(action))
    events.extend(battle.end_round())
    return events


def run_battle(battle: Battle, policy: PlayerPolicy, max_rounds: int | None = None) -> dict:
    """Play a battle to its end with `policy` choosing every player action."""
    limit = max_rounds or int(battle.data.cfg("max_turns"))
    log: list = []
    while not battle.outcome() and battle.round_number <= limit:
        actions = [policy(unit, battle) for unit in battle.living("player")]
        log.extend(run_round(battle, actions))
    return {
        "outcome": battle.outcome() or "timeout",
        "rounds": battle.rounds_completed(),
        "log": log,
    }


def canonical(event: dict) -> str:
    """One event as a stable string, for parity logs."""
    def ref(value: Any) -> str:
        return value.ref if isinstance(value, Unit) else ("" if value is None else str(value))
    keys = ("type", "actor", "unit", "target", "protector", "original_target", "label", "event",
            "amount", "gained", "ko", "affinity", "pierced", "stat", "status", "statuses",
            "delayed", "effect", "item_id", "name", "count", "source", "move_name", "reason")
    parts = []
    for key in keys:
        if key in event:
            value = event[key]
            if isinstance(value, bool):
                value = int(value)
            if isinstance(value, list):
                value = ",".join(str(v) for v in value)
            parts.append(f"{key}={ref(value)}")
    return "|".join(parts)


# ── Player policies (simulation and parity scenarios) ────────────────
#
# Policies decide for player units. They never draw from the battle's
# Dice (a replay reproduces their decisions from the recorded commands),
# so stochastic policies carry their own random.Random.

def _action(unit: Unit, kind: str, move: dict | None = None, target: Unit | None = None, **extra) -> dict:
    action = {"actor": unit, "kind": kind, "move": move or {}, "target": target}
    action.update(extra)
    return action


def threatened_by_telegraph(unit: Unit, battle: Battle) -> bool:
    """A telegraphed attack aimed at this unit (or all of its side) lands this round."""
    for enemy in battle.living(Battle.opposing(unit.team)):
        pending = enemy.pending
        if pending is None or pending["due_round"] > battle.round_number:
            continue
        if pending["target"] is unit or pending["move"].get("target_rule") == "all_enemies":
            return True
    return False


def _expected(unit: Unit, move: dict, target: Unit, battle: Battle) -> float:
    if int(move.get("power", 0)) <= 0:
        return 0.0
    low, high = battle.damage_range(unit, target, move, unit.last_move_id)
    return (low + high) / 2.0 * battle.accuracy_of(unit, move)


def greedy_policy(unit: Unit, battle: Battle) -> dict:
    """Highest expected damage against any living enemy; Brace if nothing."""
    best, best_score = _action(unit, "brace"), 0.0
    for move in unit.command_moves():
        if not unit.is_move_available(move) or move.get("target_rule") == "self":
            continue
        for target in battle.living(Battle.opposing(unit.team)):
            score = _expected(unit, move, target, battle)
            if move.get("target_rule") == "all_enemies":
                score = sum(_expected(unit, move, t, battle) for t in battle.living(Battle.opposing(unit.team)))
            if score > best_score:
                best, best_score = _action(unit, "move", move, target), score
    if best["kind"] == "move" and best["move"].get("target_rule") == "all_enemies":
        best["target"] = battle.living(Battle.opposing(unit.team))[0]
    return best


def tactical_policy(unit: Unit, battle: Battle) -> dict:
    """A competent player: awaken when ready, Brace into telegraphs, heal
    when low, play weaknesses, finish wounded foes, set up when safe."""
    action = _tactical_action(unit, battle)
    if unit.awakening_ready():
        action["awaken"] = True
    return action


def _tactical_action(unit: Unit, battle: Battle) -> dict:
    enemies = battle.living(Battle.opposing(unit.team))
    allies = battle.living(unit.team)
    if threatened_by_telegraph(unit, battle):
        return _action(unit, "brace")
    fallen = [a for a in battle.player_units if not a.is_alive() and "protected" not in a.tags] if unit.team == "player" else []
    if fallen and battle.inventory.get("smelling_salts", 0) > 0:
        return _action(unit, "item", target=fallen[0], item_id="smelling_salts")
    wounded = [a for a in allies if a.hp_ratio() < 0.35]
    if wounded:
        for item_id in ("hi_potion", "potion"):
            if battle.inventory.get(item_id, 0) > 0:
                return _action(unit, "item", target=min(wounded, key=lambda a: (a.hp_ratio(), a.slot_index)), item_id=item_id)
    if unit.has_status("hexed") and battle.inventory.get("clearwater", 0) > 0:
        return _action(unit, "item", target=unit, item_id="clearwater")
    if not unit.command_moves() or "protected" in unit.tags:
        return _action(unit, "brace")
    if unit.crest and not unit.awakened and battle.inventory.get("resonance_tonic", 0) > 0 and unit.resonance >= 40:
        return _action(unit, "item", target=unit, item_id="resonance_tonic")
    best, best_score = _action(unit, "brace"), 1.0
    for move in unit.command_moves():
        if not unit.is_move_available(move):
            continue
        rule = move.get("target_rule", "enemy")
        if rule == "self":
            buffed = any(m["amount"] > 0 for m in unit.stat_mods)
            score = 0.0 if buffed else 9.0
            if score > best_score:
                best, best_score = _action(unit, "move", move, unit), score
            continue
        candidates = enemies if rule != "all_enemies" else enemies[:1]
        for target in candidates:
            if rule == "all_enemies":
                score = sum(_expected(unit, move, t, battle) for t in enemies)
            else:
                score = _expected(unit, move, target, battle)
                if battle.affinity_of(target, move) == "weak":
                    score *= 1.2
                low, _high = battle.damage_range(unit, target, move, unit.last_move_id)
                if int(move.get("power", 0)) > 0 and low >= target.hp:
                    score += 50.0
                if "target" in target.tags:
                    score *= 1.25
                for mod in move.get("target_stat_mods", []):
                    if mod["amount"] < 0 and not target.has_debuff():
                        score += 3.0
                for effect in move.get("status_effects", []):
                    if effect.get("target", "enemy") == "enemy" and not target.has_status(effect["status"]):
                        score += 4.0
            if score > best_score:
                best, best_score = _action(unit, "move", move, target), score
    return best


def random_policy_factory(seed: int) -> PlayerPolicy:
    rng = random.Random(seed)

    def policy(unit: Unit, battle: Battle) -> dict:
        options = [_action(unit, "brace")]
        for move in unit.command_moves():
            if not unit.is_move_available(move):
                continue
            if move.get("target_rule") == "self":
                options.append(_action(unit, "move", move, unit))
            else:
                for target in battle.living(Battle.opposing(unit.team)):
                    options.append(_action(unit, "move", move, target))
        action = options[rng.randrange(len(options))]
        if unit.awakening_ready() and rng.random() < 0.5:
            action["awaken"] = True
        return action

    return policy


def command_of(action: dict) -> dict:
    """An action as a replayable command (unit references, move ids)."""
    command = {"kind": action["kind"]}
    if action.get("move"):
        command["move"] = Unit.move_id_of(action["move"])
    if action.get("target") is not None:
        command["target"] = action["target"].ref
    if action.get("item_id"):
        command["item_id"] = action["item_id"]
    if action.get("awaken"):
        command["awaken"] = True
    return command


def action_of(command: dict, unit: Unit, battle: Battle) -> dict:
    """The inverse of command_of, resolving references in `battle`."""
    def find(ref: str) -> Unit | None:
        for candidate in battle.all_units():
            if candidate.ref == ref:
                return candidate
        return None
    move = next((m for m in unit.command_moves() if Unit.move_id_of(m) == command.get("move")), {}) if command.get("move") else {}
    return _action(unit, command["kind"], move, find(command["target"]) if command.get("target") else None,
                   **({"item_id": command["item_id"]} if command.get("item_id") else {}),
                   **({"awaken": True} if command.get("awaken") else {}))


def setup_policy(unit: Unit, battle: Battle) -> dict:
    """A setup-minded player: takes any available self-buff while unbuffed,
    otherwise plays like tactical_policy."""
    if not any(m["amount"] > 0 for m in unit.stat_mods) and not unit.has_status("hexed"):
        for move in unit.command_moves():
            if move.get("target_rule") == "self" and unit.is_move_available(move):
                return _action(unit, "move", move, unit, **({"awaken": True} if unit.awakening_ready() else {}))
    return tactical_policy(unit, battle)


POLICIES: dict = {"tactical": tactical_policy, "greedy": greedy_policy, "setup": setup_policy}
