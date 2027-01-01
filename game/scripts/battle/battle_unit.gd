extends RefCounted
class_name BattleUnit
## Battle-side Duelist model for the variable-size party battle system.
## Slot-based (front/back) — there is no grid. All stats, moves, Crest,
## Entity and equipment behaviour come from GameData (exported from the
## YAML in data/); no balance values are hardcoded here.
##
## Mirrors party_combat.Unit rule for rule (Combat System 3.0); replay
## parity (combat_parity_smoke.gd) holds the two together.

var display_name := ""
var member_id := ""         # roster id ("kai", "almyra", ...) for player units
var class_id := ""
var crest_id := ""
var entity_id := ""
var equipment_id := ""
var team := "player"        # "player" | "enemy"
var position := "front"     # "front" | "back"
var slot_index := 0
var tags: Array = []
var _sprite_key := ""       # art sheet key ("aren/mage", "riven_raider", ...)

var class_record: Dictionary = {}
var crest_record: Dictionary = {}
var entity_record: Dictionary = {}
var equipment_record: Dictionary = {}
var base_stats: Dictionary = {}
var affinity: Dictionary = {"weak": [], "resist": []}
var moves: Array = []       # equipped move records, in loadout order
var awakened_moves: Array = []   # the class's Awakened kit (classes.yaml awakened_move_ids)
var status_specs: Dictionary = {}    # combat_config statuses
var status_resist := 0.0             # chance to shrug off a status an enemy applies
var damage_scale := 1.0              # how hard everything it does lands
var status_immunity: Dictionary = {} # status -> rounds it cannot land
var stagger := 0                     # enemy stagger gauge, 0-100
var broken_rounds := 0               # >0: Broken: actions lost, hits land harder
var broken_skipped := false          # lost an action to Break this round
var ranged_stance := false           # committed a ranged move this round
var ai_profile := "legacy"
var phases: Array = []
var phase_index := 0
var rotation: Array = []
var rotation_index := 0
var forced_move := ""
## A Crestless boss's own gauge: Resonance per event (hit_landed, damage_taken ...).
var resonance_gain: Dictionary = {}

var max_hp := 1
var hp := 1

var cooldowns: Dictionary = {}   # move_id -> rounds remaining
var stat_mods: Array = []        # {stat, amount, turns}
var statuses: Array = []         # {name, turns, value}
var braced_rounds := 0           # >0 means BRACED

# Resonance / awakening state.
var resonance := 0               # 0-100 visible meter
var awakened := false
var awakening_rounds_left := 0
var awakening_announced := false
var bloom_index := 0
var surge_expose_ready := false
var hits_taken := 0
var statuses_applied := 0
var debuffs_applied := 0
var gambits_landed := 0
var used_move_ids: Array = []
var last_move_id := ""

# Round-scoped state (Combat System 3.0).
var hit_this_round := false
var staggered := false
var braced_this_round := false
var brace_streak := 0
var riposte_eligible := false   # this Brace can still earn a Riposte
var brace_repeat := false       # braced last round too: a weaker guard
var riposte_rounds := 0         # >0: the next attack is a Riposte
var riposte_moves: Dictionary = {} # move id -> the move offered instead while a Riposte is ready
var pending: Dictionary = {}     # telegraph: {move, target, due_round, delayed}
var brace_pierce_left := 0
var passive_effects: Array = []   # [{passive, effect}]
var survive_left := 0
var survived_pending := false
var surge_return: Dictionary = {}   # a borrowed Crest: {crest_id, crest, moves} to go back to, and who he `looks` like meanwhile
var shown_hp := -1       # presentation: HP as the player has seen it land, -1 = as it is
var surge_unseen := false # presentation: its Crest has answered, but the player has not seen it yet
var hp_hidden := false   # presentation: the HUD shows ??? (encounter `hide_hp`)


## Level growth (progression.json), after stat_scale. Players add their
## class's per-level growth; foes scale by enemy_growth (not SPD). Mirrors
## party_combat.apply_level.
static func apply_level(base: Dictionary, build: Dictionary, team_: String, game_data: Node) -> void:
	var levels := int(build.get("level", 1)) - 1
	var progression: Dictionary = game_data.datasets.get("progression", {})
	if levels <= 0 or progression.is_empty():
		return
	if team_ == "enemy":
		var factor := 1.0 + float(progression.enemy_growth) * levels
		for stat_name in base.keys():
			if stat_name != "spd":
				base[stat_name] = maxi(1, floori(float(base[stat_name]) * factor))
		return
	var growth_table: Dictionary = progression.growth
	var class_key := str(build.get("class_id", ""))
	var growth: Dictionary = growth_table.get(class_key if class_key != "" else "unbonded", growth_table.unbonded)
	for stat_name in growth:
		base[stat_name] = int(base.get(stat_name, 0)) + int(growth[stat_name]) * levels


static func create(build: Dictionary, team_: String, game_data: Node, slot := 0) -> BattleUnit:
	var unit := BattleUnit.new()
	unit.display_name = str(build.get("name", "Duelist"))
	unit.member_id = str(build.get("id", ""))
	unit.class_id = str(build.get("class_id", ""))
	unit.crest_id = str(build.get("crest_id", ""))
	unit.entity_id = str(build.get("entity_id", ""))
	var worn: Array = build.get("equipment", []) if build.get("equipment", "") is Array else [build.get("equipment", "")]
	worn = worn.filter(func(i): return str(i) != "")
	unit.equipment_id = ",".join(worn.map(func(i): return str(i)))
	unit.team = team_
	unit.slot_index = slot
	unit.position = str(build.get("position", "front"))
	unit.tags = build.get("tags", []).duplicate()
	unit._sprite_key = str(build.get("sprite_key", ""))
	unit.class_record = game_data.get_class_record(unit.class_id) if unit.class_id != "" else {}
	if unit.crest_id != "":
		unit.crest_record = game_data.get_crest(unit.crest_id)
	if unit.crest_record.is_empty() and build.get("resonance_gain", {}) is Dictionary:
		unit.resonance_gain = (build.get("resonance_gain", {}) as Dictionary).duplicate()
	var bonded: bool = game_data.bonded_entities_enabled()
	if not bonded:
		unit.entity_id = ""
	if unit.entity_id != "":
		unit.entity_record = game_data.get_entity(unit.entity_id)
	# Every worn piece as one record: their effects, in slot order. Mirrors Python.
	var effects: Array = []
	for piece_id in worn:
		effects.append_array(game_data.get_equipment(str(piece_id)).get("effects", []))
	if not effects.is_empty():
		unit.equipment_record = {"id": unit.equipment_id, "effects": effects}
	var explicit_stats: Variant = build.get("stats", null)
	unit.base_stats = (explicit_stats if explicit_stats is Dictionary and not explicit_stats.is_empty() else unit.class_record.get("base_stats", {})).duplicate()
	var scale: Dictionary = build.get("stat_scale", {}) if build.get("stat_scale", {}) is Dictionary else {}
	for stat_name in scale:
		unit.base_stats[stat_name] = maxi(1, floori(float(unit.base_stats[stat_name]) * float(scale[stat_name])))
	apply_level(unit.base_stats, build, team_, game_data)
	var move_ids: Array = []
	var explicit_moves: Variant = build.get("move_ids", null)
	if explicit_moves is Array and not explicit_moves.is_empty():
		move_ids = explicit_moves.duplicate()
	else:
		move_ids = unit.class_record.get("move_ids", []).duplicate()
		var granted := str(unit.entity_record.get("granted_move", ""))
		if granted != "" and game_data.has_move(granted):
			move_ids.append(granted)
	if not bonded:
		move_ids = move_ids.filter(func(m): return str(game_data.get_move(str(m)).get("class_id", "")) != "entity")
	# A Crest bearer always carries its class's Resonance Art. Mirrors Python.
	var art := str(unit.class_record.get("art_move", ""))
	if not unit.crest_record.is_empty() and art != "" and game_data.has_move(art) and not move_ids.has(art):
		move_ids.append(art)
	unit.moves = []
	for move_id in move_ids:
		unit.moves.append(game_data.get_move(str(move_id)).duplicate(true))
	var swaps: Dictionary = build.get("riposte_moves", {})
	for move_id in swaps:
		unit.riposte_moves[str(move_id)] = game_data.get_move(str(swaps[move_id])).duplicate(true)
	unit.status_specs = game_data.config_dict("statuses")
	unit.status_resist = float(build.get("status_resist", 0.0))
	unit.damage_scale = float(build.get("damage_scale", 1.0))
	unit.awakened_moves = []
	if not unit.crest_record.is_empty():
		for move_id in unit.class_record.get("awakened_move_ids", []):
			if game_data.has_move(str(move_id)):
				unit.awakened_moves.append(game_data.get_move(str(move_id)).duplicate(true))
	var explicit_affinity: Variant = build.get("affinity", null)
	if explicit_affinity is Dictionary and not explicit_affinity.is_empty():
		unit.affinity = explicit_affinity.duplicate(true)
	elif unit.crest_record.has("affinity_profile"):
		unit.affinity = unit.crest_record.affinity_profile.duplicate(true)
	unit.affinity["weak"] = unit.affinity.get("weak", []).duplicate()
	unit.affinity["resist"] = unit.affinity.get("resist", []).duplicate()
	for effect in unit.equipment_effects("affinity"):
		for key in ["weak", "resist"]:
			for prop in effect.get("add_" + key, []):
				if not unit.affinity[key].has(prop):
					unit.affinity[key].append(prop)
			unit.affinity[key] = unit.affinity[key].filter(func(p): return not effect.get("remove_" + key, []).has(p))
	unit.ai_profile = str(build.get("ai_profile", "legacy"))
	unit.phases = build.get("phases", []).duplicate(true)
	for passive_id in build.get("passives", []):
		var passive: Dictionary = game_data.get_passive(str(passive_id))
		for effect in passive.get("effects", []):
			unit.passive_effects.append({"passive": passive.get("name", passive_id), "effect": effect})
			if str(effect.get("type", "")) == "survive_lethal":
				unit.survive_left += int(effect.get("charges", 1))
	unit.max_hp = int(unit.base_stats.get("hp", 1))
	if team_ == "player" and build.has("current_hp"):
		unit.hp = clampi(int(build.get("current_hp")), 1, unit.max_hp)
	else:
		unit.hp = unit.max_hp
	for effect in unit.equipment_effects("brace_pierce"):
		unit.brace_pierce_left += int(effect.get("charges", 1))
	if not unit.phases.is_empty():
		unit.enter_phase(0, game_data, [])
	return unit


func enter_phase(index: int, game_data: Node, events: Array) -> void:
	var phase: Dictionary = phases[index]
	phase_index = index
	if not phase.get("move_ids", []).is_empty():
		moves = []
		for move_id in phase.move_ids:
			moves.append(game_data.get_move(str(move_id)).duplicate(true))
	if str(phase.get("ai_profile", "")) != "":
		ai_profile = str(phase.ai_profile)
	if phase.get("affinity", null) is Dictionary:
		affinity = phase.affinity.duplicate(true)
		affinity["weak"] = affinity.get("weak", []).duplicate()
		affinity["resist"] = affinity.get("resist", []).duplicate()
	rotation = phase.get("rotation", []).duplicate(true)
	rotation_index = 0
	forced_move = str(phase.get("entry_move", ""))
	for status in phase.get("entry_statuses", []):
		apply_status(str(status.status), int(status.get("duration", 1)) + 1)
	for passive_id in phase.get("passives", []):
		var passive: Dictionary = game_data.get_passive(str(passive_id))
		for effect in passive.get("effects", []):
			passive_effects.append({"passive": passive.get("name", passive_id), "effect": effect})
	if index > 0:
		events.append({"type": "phase", "unit": self, "name": str(phase.get("name", "")), "banner": str(phase.get("banner", ""))})


func ref() -> String:
	return ("p" if team == "player" else "e") + str(slot_index)


# ── Stats ────────────────────────────────────────────────────────────

func base_stat(stat_name: String) -> int:
	return int(base_stats.get(stat_name, 1))


func stat(stat_name: String) -> int:
	var total := base_stat(stat_name)
	for mod in stat_mods:
		if mod.stat == stat_name:
			total += int(mod.amount)
	var effect := awakening_effect()
	if awakening_effect_active("counter_stance") and stat_name in ["def", "res"]:
		total += int(effect.get("defense_bonus", 0))
	if awakening_effect_active("overgrowth"):
		var cycle: Array = effect.get("stat_bloom", {}).get("cycle", ["atk", "def", "mag", "res", "spd"])
		if not cycle.is_empty() and cycle[bloom_index % cycle.size()] == stat_name:
			total += int(effect.get("stat_bloom", {}).get("amount", 0))
	for bonus in equipment_effects("stat_bonus"):
		if str(bonus.get("stat", "")) == stat_name:
			total += int(bonus.get("amount", 0))
	for status in statuses:
		var scales: Dictionary = status_spec(str(status.name)).get("stat_scale", {})
		if scales.has(stat_name):
			total = floori(total * float(scales[stat_name]))
	return maxi(1, total)


func status_spec(status_name: String) -> Dictionary:
	return status_specs.get(status_name, {})


func status_factor(key: String) -> float:
	## The product of a multiplier field over the bearer's statuses.
	var factor := 1.0
	for status in statuses:
		var spec := status_spec(str(status.name))
		if spec.has(key):
			factor *= float(spec[key])
	return factor


func status_factor_complement(key: String) -> float:
	## The chance none of the bearer's statuses' `key` chances fires.
	var keep := 1.0
	for status in statuses:
		keep *= 1.0 - float(status_spec(str(status.name)).get(key, 0.0))
	return keep


func equipment_effects(effect_type: String) -> Array:
	return equipment_record.get("effects", []).filter(func(e): return str(e.get("type", "")) == effect_type)


func is_alive() -> bool:
	return hp > 0


func is_braced() -> bool:
	return braced_rounds > 0


func covers() -> bool:
	## Bracing also takes the blows aimed at an unguarded ally (passive cover_on_brace).
	return not tags.has("protected") and passive_effects.any(func(entry): return str(entry.effect.get("type", "")) == "cover_on_brace")


func hp_ratio() -> float:
	return float(hp) / max_hp


func sprite_key() -> String:
	return _sprite_key


func has_status(status_name: String) -> bool:
	for status in statuses:
		if status.name == status_name:
			return true
	return false


func has_debuff() -> bool:
	for mod in stat_mods:
		if int(mod.amount) < 0:
			return true
	return false


# ── Moves / cooldowns ────────────────────────────────────────────────

func command_moves() -> Array:
	## The commands offered this turn: while Awakened, the class's Awakened
	## kit (a transformed moveset); otherwise the equipped moves. Under a
	## borrowed Crest those are the borrowed form's. Mirrors Python.
	if awakening_active() and not awakened_moves.is_empty() and surge_return.is_empty():
		return awakened_moves
	if riposte_rounds > 0 and not riposte_moves.is_empty():
		# The guard held: a build may answer with another move (Kai's Strike
		# becomes Counterblow before he has a Crest).
		return moves.map(func(m): return riposte_moves.get(move_id_of(m), m))
	return moves


func awakening_requirement() -> int:
	return int(crest_record.get("awakening_condition", {}).get("min_resonance", 0))


func move_id_of(move: Dictionary) -> String:
	return move.get("id", move.get("name", ""))


func cooldown_of(move: Dictionary) -> int:
	return int(cooldowns.get(move_id_of(move), 0))


func is_move_available(move: Dictionary) -> bool:
	return cooldown_of(move) <= 0 and not is_move_blocked_by_hex(move) and resonance >= resonance_cost_of(move)


func resonant() -> bool:
	## A Crest bearer holding a full gauge: every hit lands harder.
	return not crest_record.is_empty() and resonance >= 100


func awakening_active() -> bool:
	return awakened and awakening_rounds_left > 0


func resonance_cost_of(move: Dictionary) -> int:
	## A Resonance Art's price; free while Awakened.
	return 0 if awakening_active() else int(move.get("resonance_cost", 0))


func effective_move(move: Dictionary) -> Dictionary:
	## A move as it resolves now: an Art's `awakened` override applies while Awakened.
	if awakening_active() and move.has("awakened") and not (move.awakened as Dictionary).is_empty():
		move = move.merged(move.awakened, true)
	if str(move.get("slot", "")) == "basic" and str(move.get("element", "")) == "":
		# A weapon's innate element carries into the basic attack.
		for effect in equipment_effects("basic_element"):
			return move.merged({"element": str(effect.element)}, true)
	return move


func is_move_blocked_by_hex(move: Dictionary) -> bool:
	return bool(move.get("is_buff_move", false)) and has_status("hexed")


func note_move_used(move: Dictionary) -> void:
	var move_id := move_id_of(move)
	last_move_id = move_id
	if not used_move_ids.has(move_id):
		used_move_ids.append(move_id)
	var cooldown := int(move.get("cooldown_turns", 0))
	if cooldown > 0:
		# +1 because cooldowns tick at the end of the round in which the
		# move was used; net effect: unavailable for `cooldown` rounds.
		cooldowns[move_id] = cooldown + 1


# ── Effects ──────────────────────────────────────────────────────────

func apply_stat_mod(stat_name: String, amount: int, duration: int) -> void:
	## Same-direction reapplication refreshes the existing rider rather than
	## stacking another copy. Keep the stronger magnitude; opposite-direction
	## effects remain independent and cancel naturally in stat().
	if amount == 0:
		return
	for mod in stat_mods:
		var same_direction := (int(mod.amount) > 0) == (amount > 0)
		if mod.stat == stat_name and same_direction:
			if absi(amount) > absi(int(mod.amount)):
				mod.amount = amount
			mod.turns = maxi(int(mod.turns), duration)
			return
	stat_mods.append({"stat": stat_name, "amount": amount, "turns": duration})


func apply_status(status_name: String, duration: int, value := 0) -> void:
	if int(status_immunity.get(status_name, 0)) > 0:
		return
	for status in statuses:
		if status.name == status_name:
			status.turns = maxi(int(status.turns), duration)
			status.value = maxi(int(status.get("value", 0)), value)
			return
	statuses.append({"name": status_name, "turns": duration, "value": value, "step": 0})


func remove_statuses(names: Array) -> Array:
	var removed: Array = []
	for status in statuses:
		if names.has(status.name):
			removed.append(status.name)
	statuses = statuses.filter(func(s): return not names.has(s.name))
	return removed


func seen_hp() -> int:
	## HP on the HUD. A round is resolved before it is played, so the gauges
	## wait for each blow to land (BattlePresentation.hold_health).
	return hp if shown_hp < 0 else shown_hp


func seen_ratio() -> float:
	return float(seen_hp()) / max_hp


func hp_text(separator := "/") -> String:
	## HP as the HUD shows it.
	return "???" if hp_hidden else "%d%s%d" % [seen_hp(), separator, max_hp]


func take_damage(amount: int) -> void:
	hp = maxi(0, hp - amount)
	if hp == 0 and survive_left > 0:
		# survive_lethal: a knockout hit leaves 1 HP instead.
		hp = 1
		survive_left -= 1
		survived_pending = true
	hits_taken += 1
	hit_this_round = true


func lose_hp(amount: int) -> void:
	## Damage over time and recoil: not a hit.
	hp = maxi(0, hp - amount)


func heal(amount: int) -> void:
	amount = floori(amount * status_factor("heal_scale"))
	hp = mini(max_hp, hp + amount)


func brace(extra_rounds: int = 0) -> void:
	# A fresh guard can earn a Riposte; a repeat Brace still protects but cannot.
	riposte_eligible = brace_streak == 0
	brace_repeat = brace_streak > 0
	braced_rounds = 1 + extra_rounds
	braced_this_round = true


# ── Round lifecycle ──────────────────────────────────────────────────

func on_round_end() -> void:
	for move_id in cooldowns.keys():
		cooldowns[move_id] = maxi(0, int(cooldowns[move_id]) - 1)
	for mod in stat_mods:
		mod.turns -= 1
	stat_mods = stat_mods.filter(func(mod): return mod.turns > 0)
	for status_name in status_immunity.keys():
		status_immunity[status_name] = int(status_immunity[status_name]) - 1
		if int(status_immunity[status_name]) <= 0:
			status_immunity.erase(status_name)
	for status in statuses:
		status.turns -= 1
		var rounds := int(status_spec(str(status.name)).get("immunity_rounds", 0))
		if int(status.turns) <= 0 and rounds > 0:
			status_immunity[str(status.name)] = rounds
	statuses = statuses.filter(func(status): return status.turns > 0)
	if braced_rounds > 0:
		braced_rounds -= 1
	if braced_rounds == 0:
		riposte_eligible = false
	if riposte_rounds > 0:
		riposte_rounds -= 1
	if awakening_rounds_left > 0:
		awakening_rounds_left -= 1
		if str(awakening_effect().get("type", "")) == "overgrowth":
			bloom_index += 1
	brace_streak = brace_streak + 1 if braced_this_round else 0
	braced_this_round = false
	hit_this_round = false
	ranged_stance = false
	staggered = false


# ── Crest passives ───────────────────────────────────────────────────

func passive() -> Dictionary:
	return crest_record.get("passive_modifier", {})


func awakening_effect() -> Dictionary:
	return crest_record.get("awakening_effect", {})


func damage_dealt_multiplier(target: BattleUnit) -> float:
	var multiplier := 1.0
	var passive_mod := passive()
	match passive_mod.get("type", ""):
		"low_hp_damage_bonus":
			if hp_ratio() < float(passive_mod.get("threshold", 0.5)):
				multiplier += float(passive_mod.get("amount", 0.0))
		"bonus_vs_debuffed":
			if target != null and target.has_debuff():
				multiplier += float(passive_mod.get("amount", 0.0))
		"glass_edge":
			multiplier += float(passive_mod.get("damage_dealt_bonus", 0.0))
	return multiplier


func damage_taken_multiplier() -> float:
	var multiplier := 1.0
	if passive().get("type", "") == "glass_edge":
		multiplier += float(passive().get("damage_taken_penalty", 0.0))
	return multiplier * status_factor("damage_taken")


func brace_multiplier_bonus() -> float:
	if passive().get("type", "") == "brace_bonus":
		return float(passive().get("brace_multiplier_bonus", 0.0))
	return 0.0


func status_duration_bonus() -> int:
	if passive().get("type", "") == "status_duration_bonus":
		return int(passive().get("extra_turns", 0))
	return 0


func initiative_bonus() -> int:
	var bonus := 0
	if awakening_effect_active("overgrowth"):
		bonus += int(awakening_effect().get("initiative_bonus", 0))
	for effect in equipment_effects("initiative_bonus"):
		bonus += int(effect.get("amount", 0))
	return bonus


# ── Entity passives ──────────────────────────────────────────────────

func entity_passive() -> Dictionary:
	return entity_record.get("passive_effect", {})


func entity_passive_type() -> String:
	return str(entity_passive().get("type", ""))


# ── Resonance / awakening ────────────────────────────────────────────

func add_resonance_amount(amount: int) -> int:
	## Adds Resonance if this unit bears a Crest that has not yet awakened.
	## Returns the amount actually gained.
	if (crest_record.is_empty() and resonance_gain.is_empty()) or awakening_active() or amount <= 0 or has_status("severed"):
		return 0
	var before := resonance
	resonance = clampi(resonance + amount, 0, 100)
	return resonance - before


func awakening_condition_met() -> bool:
	var condition: Dictionary = crest_record.get("awakening_condition", {})
	var count := int(condition.get("count", 999))
	match str(condition.get("type", "")):
		"hp_below":
			return hp_ratio() < float(condition.get("threshold", 0.0))
		"hits_taken":
			return hits_taken >= count
		"statuses_applied":
			return statuses_applied >= count
		"debuffs_applied":
			return debuffs_applied >= count
		"gambits_landed":
			return gambits_landed >= count
		"unique_moves_used":
			return used_move_ids.size() >= count
		"none":
			return true
	return false


func awakening_ready() -> bool:
	## True when the Awaken command is available: once per battle, with the
	## meter at the Crest's minimum and its condition met.
	if awakened or crest_record.is_empty() or not is_alive() or has_status("rejected"):
		return false
	if resonance < awakening_requirement():
		return false
	return awakening_condition_met()


func awaken() -> void:
	# Awakening spends the whole gauge; it refills for Arts once the
	# awakening ends (Awaken itself stays once per battle).
	resonance = 0
	awakened = true
	awakening_rounds_left = int(awakening_effect().get("duration", 0))
	bloom_index = 0
	if str(awakening_effect().get("type", "")) == "resonance_surge":
		surge_expose_ready = true


func surge(rounds: int) -> void:
	## The Crest awakens by itself: the gauge is neither needed nor spent.
	var held := resonance
	awaken()
	resonance = held
	awakening_rounds_left = rounds


func awakening_effect_active(effect_type: String) -> bool:
	if not awakened or awakening_rounds_left <= 0:
		return false
	return str(awakening_effect().get("type", "")) == effect_type
