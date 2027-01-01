extends Node
## GameState autoload — the current run: the roster (Kai and whoever is
## with him), loadouts, charms, inventory, crowns, quests, story stage,
## overworld position and flags. Persisted by SaveManager.
##
## Battle builds come from data/cast.yaml (exported "cast") merged with
## each member's own state: loadout, unlocked moves, charm and HP. Kai's
## build follows the story: Unbonded, then Unsettled after the Hollow
## Court, then his stabilised class after Civara.

signal flag_changed(flag_name: String)
signal quest_updated(quest_id: String, text: String)

# Development placeholder name; the player will be able to rename the
# protagonist (canon: player-named, "Kai" used for development).
const DEFAULT_PLAYER_NAME := "Kai"
const STORY_START_SCENE := "res://scenes/overworld/kai_house.tscn"

# Prototype default Crest for each class. Mirrors
# rpg_models.DEFAULT_CREST_BY_CLASS; the architecture allows any
# compatible pairing later — this is only the prototype default.
const DEFAULT_CREST_BY_CLASS := {
	"warrior": "crimson_crest",
	"guardian": "azure_crest",
	"mage": "ember_crest",
	"sorcerer": "eclipse_crest",
	"assassin": "glass_crest",
	"neutral": "verdant_crest",
}

# Classes that default to the back row in pre-battle positioning.
const BACK_ROW_CLASSES := ["mage", "sorcerer"]
const STARTING_CROWNS := 60

var player_name := DEFAULT_PLAYER_NAME
var player_class_id := ""
var player_crest_id := ""

## "story" writes saves; "quick" (Quick Battle) never touches the story save.
var mode := "story"
var story_stage := "morning"
## Chapter One in order (docs/VERTICAL_SLICE_SPEC.md), up to "complete", then
## the opening of Chapter Two (docs/CHAPTER_02_STORY.md). Map objects gate on
## these with show_if "stage>=..." / "stage<..." (WorldCatalog.present).
const STORY_STAGES := ["morning", "village", "abnormal", "cordon", "incident", "aftermath", "civara", "complete", "festival", "registration", "candidates", "practicals", "duel", "lodge_night", "crossing"]

# The roster: member dictionaries with a stable "id" ("kai", "almyra",
# ...): {id, name, cast?, class_id, crest_id, entity_id, position,
# sprite_key, loadout, unlocked_moves, equipment, current_hp?}.
# Order matters for encounters without an explicit player_party: the
# first `player_slots` members become the active party.
var party: Array = []

# The encounter id the next battle scene should load.
var pending_encounter := "hollow_court_battle"

var current_scene := "res://scenes/overworld/greymere.tscn"
var player_tile := Vector2i(11, 9)
var flags: Dictionary = {}  # e.g. {"hollow_court_cleared": true}
var tracked_quest_id := ""
var location_id := "greymere"
var location_spawn := "approach"
# Transient: the location a door or road exit just left, so the next
# location can tell a real arrival from a reload or a battle return.
var arrived_from := ""
var location_revision := 1
var player_facing := Vector2i(0,-1)
var world_encounters: Dictionary = {} # saved cooldowns and RNG states by location
var world_battle: Dictionary = {} # transient return context, never serialized
var crowns := STARTING_CROWNS
var level := 1                 # Kai's level (data/progression.yaml)
var xp := 0                    # total experience
var class_xp: Dictionary = {}  # class id -> mastery XP
var inventory: Dictionary = {} # item id -> quantity
var equipment_owned: Array = [] # charm ids, each wearable by one member
var quests_rewarded: Array = [] # quest ids whose reward was granted
var checkpoint: Dictionary = {} # last recovery point {location, spawn}
var last_rewards: Array = [] # transient: reward lines for the results screen
var retry_snapshot: Dictionary = {} # transient: HP and items before a battle


# ── New games ────────────────────────────────────────────────────────

func _reset() -> void:
	temporary_playtest = false
	playtest_options.clear()
	debug_full_resonance = false
	player_name = DEFAULT_PLAYER_NAME
	player_tile = Vector2i(11, 9)
	flags = {}
	world_encounters = {}
	world_battle = {}
	location_revision = 1
	player_facing = Vector2i(0,-1)
	crowns = STARTING_CROWNS
	level = 1
	xp = 0
	class_xp = {}
	inventory = {}
	equipment_owned = []
	tracked_quest_id = ""
	quests_rewarded = []
	checkpoint = {}
	last_rewards = []
	retry_snapshot = {}
	arrived_from = ""


func start_story() -> void:
	## A new story: Kai, Unbonded, at home in Greymere. His class is chosen
	## in Civara (docs/STORY_OUTLINE.md).
	_reset()
	mode = "story"
	story_stage = "morning"
	player_class_id = ""
	player_crest_id = ""
	current_scene = STORY_START_SCENE
	location_id = "kai_house"
	location_spawn = "bed"
	pending_encounter = ""
	party = [new_member("kai", "kai_unbonded")]
	party[0]["unlocked_moves"] = cast_build("kai_unbonded").get("move_ids", []).duplicate()
	for item_id in GameData.starting_inventory():
		inventory[item_id] = int(GameData.starting_inventory()[item_id])
	# Danfor keeps the south road shut until the morning's lesson.
	set_flag("south_road_closed")


func start_new_game(class_id: String) -> void:
	## The class-first prototype party (Kai, Almyra, Liora). Used by Quick
	## Battle and the battle tools; the story starts with start_story().
	_reset()
	player_class_id = class_id
	player_crest_id = DEFAULT_CREST_BY_CLASS.get(class_id, "")
	current_scene = "res://scenes/overworld/greymere.tscn"
	location_id = "greymere"
	location_spawn = "approach"
	pending_encounter = "hollow_court_battle"
	story_stage = "legacy"
	_build_default_party()


func start_quick_battle(class_id: String) -> void:
	## Quick Battle: any class, straight to a challenge. Never saves.
	start_new_game(class_id)
	mode = "quick"
	inventory = GameData.quick_battle_inventory()


func _build_default_party() -> void:
	# Prototype party: Kai + Warden Almyra + Liora Sen.
	party = [
		{
			"id": "kai",
			"name": player_name,
			"class_id": player_class_id,
			"crest_id": player_crest_id,
			"entity_id": "",
			"position": default_position_for(player_class_id),
			"sprite_key": "aren/%s" % player_class_id,
			"loadout": [],
			"unlocked_moves": class_moves(player_class_id),
			"equipment": "",
		},
		{
			"id": "almyra",
			"name": "Warden Almyra",
			"class_id": "guardian",
			"crest_id": "azure_crest",
			"entity_id": "storm_lion",
			"position": "front",
			"sprite_key": "elara",
			"loadout": [],
			"unlocked_moves": [],
			"equipment": "",
		},
		{
			"id": "liora",
			"name": "Liora Sen",
			"class_id": "mage",
			"crest_id": "ember_crest",
			"entity_id": "ash_seraph",
			"position": "back",
			"sprite_key": "mira",
			"loadout": [],
			"unlocked_moves": [],
			"equipment": "",
		},
	]


static func default_position_for(class_id: String) -> String:
	return "back" if BACK_ROW_CLASSES.has(class_id) else "front"


# ── Roster and builds ────────────────────────────────────────────────

func cast_build(cast_id: String) -> Dictionary:
	var build: Dictionary = GameData.datasets.get("cast", {}).get(cast_id, {}).duplicate(true)
	# What the story has given this build by now (data/cast.yaml stage_passives).
	for stage in build.get("stage_passives", {}):
		if stage_index(story_stage) >= stage_index(str(stage)):
			build["passives"] = build.get("passives", []) + build.stage_passives[stage]
	return build


func class_moves(class_id: String) -> Array:
	## Every move a Duelist of the class can know: default kit + alternatives.
	var record := GameData.get_class_record(class_id) if class_id != "" else {}
	return record.get("move_ids", []).duplicate() + record.get("unlockable_moves", []).duplicate()


func new_member(member_id: String, cast_id: String) -> Dictionary:
	var base := cast_build(cast_id)
	return {
		"id": member_id,
		"cast": cast_id,
		"name": str(base.get("name", member_id.capitalize())),
		"position": str(base.get("position", "front")),
		"sprite_key": str(base.get("sprite_key", "")),
		"loadout": [],
		"unlocked_moves": [],
		"equipment": "",
	}


func member(member_id: String) -> Dictionary:
	for candidate in party:
		if str(candidate.get("id", "")) == member_id:
			return candidate
	return {}


func add_member(member_id: String, cast_id: String) -> Dictionary:
	if not member(member_id).is_empty():
		return member(member_id)
	var entry := new_member(member_id, cast_id)
	party.append(entry)
	return entry


func remove_member(member_id: String) -> void:
	party = party.filter(func(m): return str(m.get("id", "")) != member_id)


func member_build(entry: Dictionary) -> Dictionary:
	## A battle build for a roster member: its cast record (if any) with the
	## member's own class, position, loadout, charm and HP on top.
	var build := cast_build(str(entry.get("cast", ""))) if str(entry.get("cast", "")) != "" else {}
	for key in ["name", "class_id", "crest_id", "entity_id", "position", "sprite_key", "current_hp"]:
		if entry.has(key) and (key == "current_hp" or str(entry[key]) != "" or not build.has(key)):
			build[key] = entry[key]
	build["id"] = str(entry.get("id", ""))
	if build.id == "kai":
		build["level"] = level
	var loadout: Array = entry.get("loadout", [])
	if not loadout.is_empty():
		build["move_ids"] = loadout.duplicate()
	if not GameData.bonded_entities_enabled():
		build["entity_id"] = ""
		if build.has("move_ids"):
			build["move_ids"] = build.move_ids.filter(func(m): return str(GameData.get_move(str(m)).get("class_id", "")) != "entity")
	var worn := worn_pieces(entry)
	if worn.size() == 1 and str(entry.get("equipment", "")) != "":
		build["equipment"] = str(entry.equipment)
	elif not worn.is_empty():
		build["equipment"] = worn
	var passives: Array = build.get("passives", []).duplicate()
	for passive_id in entry.get("passives", []):
		if not passives.has(passive_id): passives.append(passive_id)
	if not passives.is_empty():
		build["passives"] = passives
	return build


func member_stats(entry: Dictionary) -> Dictionary:
	## Base stats from the member's build: explicit stats or the class base,
	## with any stat_scale applied (floored, as BattleUnit.create does).
	var build := member_build(entry)
	var stats: Dictionary = build.get("stats", {}) if build.get("stats", {}) is Dictionary else {}
	if stats.is_empty():
		stats = GameData.get_class_record(str(build.get("class_id", ""))).get("base_stats", {}) if str(build.get("class_id", "")) != "" else {}
	var scale: Dictionary = build.get("stat_scale", {}) if build.get("stat_scale", {}) is Dictionary else {}
	var result := {}
	for stat in ["hp", "atk", "def", "mag", "res", "spd"]:
		var value := float(stats.get(stat, 1 if stat == "hp" else 0))
		if scale.has(stat):
			value = floorf(value * float(scale[stat]))
		result[stat] = int(value)
	BattleUnit.apply_level(result, build, "player", GameData)
	return result


func member_max_hp(entry: Dictionary) -> int:
	## Max HP from the member's build: explicit stats or class base, scaled.
	return maxi(1, int(member_stats(entry).hp))


func member_hp(entry: Dictionary) -> int:
	return int(entry.get("current_hp", member_max_hp(entry)))


func equipped_moves(entry: Dictionary) -> Array:
	## The loadout, else the build's kit, else the class's default kit (what
	## BattleUnit.create equips for a class build with no move list).
	var loadout: Array = entry.get("loadout", [])
	if not loadout.is_empty():
		return loadout
	var build := member_build(entry)
	var kit: Array = build.get("move_ids", [])
	if not kit.is_empty() or str(build.get("class_id", "")) == "":
		return kit
	return GameData.get_class_record(str(build.class_id)).get("move_ids", []).duplicate()


func active_party(slots: int) -> Array:
	## The builds that enter the next battle: the first `slots` members.
	## Pre-battle setup reorders `party` to change selection/formation.
	var builds: Array = []
	for entry in party.slice(0, mini(slots, party.size())):
		builds.append(member_build(entry))
	return builds


func encounter_party(encounter: Dictionary) -> Array:
	## The player side of an encounter: its authored player_party (roster
	## ids or cast ids) or, without one, the first player_slots members.
	## Companions fight at the encounter's level; Kai at his own.
	var authored: Array = encounter.get("player_party", [])
	var builds: Array = []
	if authored.is_empty():
		builds = active_party(int(encounter.get("player_slots", 3)))
	for entry in authored:
		if entry is Dictionary:
			builds.append(entry.duplicate(true))
		elif not member(str(entry)).is_empty():
			builds.append(member_build(member(str(entry))))
		else:
			var build := cast_build(str(entry))
			build["id"] = str(entry)
			builds.append(build)
	for build in builds:
		if str(build.get("id", "")) != "kai" and not build.has("level"):
			build["level"] = int(encounter.get("level", 1))
	return builds


func set_kai_profile(cast_id: String) -> void:
	## Kai's story kits: kai_unbonded, kai_unsettled.
	var kai := member("kai")
	kai["cast"] = cast_id
	kai["loadout"] = []
	var build := cast_build(cast_id)
	for move_id in build.get("move_ids", []):
		if not kai.unlocked_moves.has(move_id):
			kai.unlocked_moves.append(move_id)


var playtest_options := {}
var temporary_playtest := false
var debug_full_resonance := false   # debug menu: the next battle opens with a full gauge


static func debug_enabled() -> bool:
	## The playtest debug menu: a debug build, or the web build opened with
	## ?debug=1. Never shown on the plain public link.
	if OS.is_debug_build() and not OS.has_feature("web"):
		return true
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('debug') === '1' ? 'yes' : 'no'", true)) == "yes"
	return false


func debug_set_class(class_id: String) -> void:
	if not debug_enabled():
		return
	temporary_playtest = true
	## Debug only: Kai takes another class's kit and Crest without touching
	## story flags (Civara's classification still happens as written).
	_apply_class(class_id)


func stabilise_class(class_id: String) -> void:
	## Civara: Kai deliberately stabilises one resonance pattern. His class
	## becomes his build identity; its default kit is equipped.
	_apply_class(class_id)
	set_flag("class_" + class_id)
	set_flag("class_stabilised")


func _apply_class(class_id: String) -> void:
	player_class_id = class_id
	player_crest_id = DEFAULT_CREST_BY_CLASS.get(class_id, "")
	var kai := member("kai")
	kai["cast"] = ""
	kai["class_id"] = class_id
	kai["crest_id"] = player_crest_id
	kai["sprite_key"] = "aren/%s" % class_id
	kai["position"] = default_position_for(class_id)
	var techniques := learned_techniques(kai)
	kai["loadout"] = GameData.get_class_record(class_id).get("move_ids", []).duplicate()
	kai["unlocked_moves"] = GameData.get_class_record(class_id).get("move_ids", []).duplicate()
	# The Crest replaces the kit he was handed, not what people taught him.
	for move_id in techniques:
		unlock_move("kai", str(move_id))
	class_xp[class_id] = int(class_xp.get(class_id, 0))
	for move_id in mastery_moves_learned(class_id):
		unlock_move("kai", str(move_id))
	_drop_unsuitable_gear(kai)
	kai.erase("current_hp")


# ── Level and class mastery (data/progression.yaml) ──────────────────

func progression() -> Dictionary:
	return GameData.datasets.get("progression", {})


func level_for_xp(total: int) -> int:
	var reached := 1
	for needed in progression().get("xp_to_level", []):
		if total >= int(needed):
			reached += 1
	return mini(reached, int(progression().get("max_level", 1)))


func xp_for_next_level() -> int:
	## Total XP for the next level, or -1 at the cap.
	var curve: Array = progression().get("xp_to_level", [])
	return int(curve[level - 1]) if level - 1 < curve.size() else -1


func mastery_rank(class_id: String) -> int:
	var rank := 0
	for needed in progression().get("mastery", {}).get("rank_xp", []):
		if int(class_xp.get(class_id, 0)) >= int(needed):
			rank += 1
	return rank


func mastery_moves(class_id: String) -> Array:
	return progression().get("mastery", {}).get("moves", {}).get(class_id, [])


func mastery_moves_learned(class_id: String) -> Array:
	return mastery_moves(class_id).slice(0, mastery_rank(class_id))


func gain_xp(amount: int) -> Array:
	## Experience for Kai (and mastery XP for his class). Returns reward lines.
	var lines: Array = []
	if amount <= 0:
		return lines
	xp += amount
	lines.append("%d XP" % amount)
	var reached := level_for_xp(xp)
	if reached > level:
		var kai := member("kai")
		var before := member_max_hp(kai) if not kai.is_empty() else 0
		level = reached
		if not kai.is_empty() and kai.has("current_hp"):
			kai["current_hp"] = int(kai.current_hp) + member_max_hp(kai) - before
		lines.append("Level up: %s reached level %d" % [player_name, level])
	if player_class_id != "" and story_stage != "legacy":
		var rank := mastery_rank(player_class_id)
		class_xp[player_class_id] = int(class_xp.get(player_class_id, 0)) + amount
		var moves := mastery_moves(player_class_id)
		for i in range(rank, mastery_rank(player_class_id)):
			if i < moves.size() and unlock_move("kai", str(moves[i])):
				lines.append("Mastery rank %d: learned %s" % [i + 1, str(GameData.get_move(str(moves[i])).get("name", moves[i]))])
	return lines


func debug_level_up() -> void:
	## Debug only: Kai jumps to the next level.
	var next := xp_for_next_level()
	if next > 0:
		gain_xp(next - xp)


func debug_max_mastery() -> void:
	## Debug only: the current class's mastery maxes out, teaching every move.
	if player_class_id == "":
		return
	var ranks: Array = progression().get("mastery", {}).get("rank_xp", [0])
	class_xp[player_class_id] = int(ranks[-1])
	for move_id in mastery_moves(player_class_id):
		unlock_move("kai", str(move_id))


func unlock_move(member_id: String, move_id: String) -> bool:
	var entry := member(member_id)
	if entry.is_empty() or entry.get("unlocked_moves", []).has(move_id):
		return false
	entry.unlocked_moves.append(move_id)
	return true


func learned_techniques(kai: Dictionary) -> Array:
	## What people taught Kai on the road: his own moves that no story kit
	## hands him. They stay his whatever Crest he takes.
	var handed: Array = []
	for cast_id in ["kai_unbonded", "kai_unsettled"]:
		handed.append_array(cast_build(cast_id).get("move_ids", []))
	return kai.get("unlocked_moves", []).filter(func(m): return str(GameData.get_move(str(m)).get("class_id", "")) == "kai" and not handed.has(m))


func learn_move(member_id: String, move_id: String) -> String:
	## Unlocks a move and, when a loadout slot is free, equips it, so a new
	## technique is ready in the very next fight. Returns the reward line.
	if not unlock_move(member_id, move_id):
		return ""
	var move_name := str(GameData.get_move(move_id).get("name", move_id))
	var equipped := equipped_moves(member(member_id)).duplicate()
	if equipped.size() < 4:
		equipped.append(move_id)
		if set_loadout(member_id, equipped):
			return "New move: %s, equipped" % move_name
	return "New move: %s. Equip it from Abilities" % move_name


func set_loadout(member_id: String, move_ids: Array) -> bool:
	## Equip up to four unlocked moves (Basic, Signature, Gambit, Flex).
	var entry := member(member_id)
	if entry.is_empty() or move_ids.is_empty() or move_ids.size() > 4:
		return false
	for move_id in move_ids:
		if not entry.get("unlocked_moves", []).has(move_id) and not equipped_moves(entry).has(move_id):
			return false
	entry["loadout"] = move_ids.duplicate()
	return true


const GEAR_SLOTS := ["main_hand", "off_hand", "armour"]


func worn_pieces(entry: Dictionary) -> Array:
	## Every piece a member wears, in slot order (main hand, off hand, armour, charm).
	var worn: Array = []
	var gear: Dictionary = entry.get("gear", {}) if entry.get("gear", {}) is Dictionary else {}
	for slot in GEAR_SLOTS:
		if str(gear.get(slot, "")) != "":
			worn.append(str(gear[slot]))
	if str(entry.get("equipment", "")) != "":
		worn.append(str(entry.equipment))
	return worn


func worn_in(entry: Dictionary, slot: String) -> String:
	if slot == "accessory":
		return str(entry.get("equipment", ""))
	var gear: Dictionary = entry.get("gear", {}) if entry.get("gear", {}) is Dictionary else {}
	return str(gear.get(slot, ""))


func member_class(entry: Dictionary) -> String:
	return str(member_build(entry).get("class_id", ""))


func can_wear(entry: Dictionary, piece_id: String) -> bool:
	## Gear lists the classes that may wear it; an empty list is anyone's.
	var classes: Array = GameData.get_equipment(piece_id).get("classes", [])
	return classes.is_empty() or classes.has(member_class(entry))


func wearers(piece_id: String) -> Array:
	## The party members whose class may wear a piece.
	return party.filter(func(entry): return can_wear(entry, piece_id))


func gear_change(entry: Dictionary, piece_id: String) -> Dictionary:
	## What a member's numbers would become: {stat: [now, then]} for each stat
	## that moves when `piece_id` replaces what is worn in its slot.
	var bonus := func(id: String) -> Dictionary:
		var sums := {}
		for effect in GameData.get_equipment(id).get("effects", []) if id != "" else []:
			if str(effect.get("type", "")) == "stat_bonus":
				sums[str(effect.stat)] = int(sums.get(str(effect.stat), 0)) + int(effect.amount)
		return sums
	var stats := member_stats(entry)
	for worn in worn_pieces(entry):
		var adds: Dictionary = bonus.call(str(worn))
		for stat in adds: stats[stat] = int(stats.get(stat, 0)) + int(adds[stat])
	var gained: Dictionary = bonus.call(piece_id)
	var lost: Dictionary = bonus.call(worn_in(entry, str(GameData.get_equipment(piece_id).get("slot", "accessory"))))
	var change := {}
	for stat in ["atk", "mag", "def", "res", "spd"]:
		var by := int(gained.get(stat, 0)) - int(lost.get(stat, 0))
		if by != 0: change[stat] = [int(stats.get(stat, 0)), int(stats.get(stat, 0)) + by]
	return change


func calling(build: Dictionary) -> String:
	## A Duelist's Crest and class as one name: "Azure Guardian". The Crest
	## decides the class, so the player never has to match two lists.
	var crest_id := str(build.get("crest_id", ""))
	var class_id := str(build.get("class_id", ""))
	var crest := str(GameData.get_crest(crest_id).get("name", crest_id)) if crest_id != "" else ""
	var trade := str(GameData.get_class_record(class_id).get("name", class_id.capitalize())) if class_id != "" else ""
	if crest != "" and trade != "":
		return "%s %s" % [crest.trim_suffix(" Crest"), trade]
	return crest if crest != "" else (trade if trade != "" else "Unbonded")


# What feeds a Crest's Resonance, and the stat that helps it along.
const CREST_LIKES := {"braced": ["def", "res"], "damage_taken": ["def", "res"], "ally_protected": ["def", "res"],
	"gambit_used": ["atk"], "gambit_hit": ["atk"], "hit_landed": ["spd", "atk"],
	"magical_hit": ["mag"], "status_applied": ["mag"], "hit_hexed_target": ["mag"], "hit_debuffed_target": ["mag"]}


func suits_crest(entry: Dictionary, piece_id: String) -> bool:
	## A hint, never a rule (gear is limited by class): the piece feeds this
	## Crest's Resonance, or its main stat serves what does, or it covers the
	## Crest's weakness.
	var crest := GameData.get_crest(str(member_build(entry).get("crest_id", ""))) if str(member_build(entry).get("crest_id", "")) != "" else {}
	var gains: Dictionary = crest.get("resonance_gain", {})
	if gains.is_empty(): return false
	var liked := {}
	for event in gains:
		if int(gains[event]) >= 8:
			for stat in CREST_LIKES.get(event, []): liked[stat] = true
	var main := {"stat": "", "amount": 0}
	for effect in GameData.get_equipment(piece_id).get("effects", []):
		match str(effect.get("type", "")):
			"resonance_on_event":
				if gains.has(str(effect.event)): return true
			"affinity":
				for prop in crest.get("affinity_profile", {}).get("weak", []):
					if prop in effect.get("remove_weak", []) or prop in effect.get("add_resist", []): return true
			"stat_bonus":
				if int(effect.amount) > int(main.amount): main = effect
	return liked.has(str(main.stat))


func _set_worn(entry: Dictionary, slot: String, piece_id: String) -> void:
	if slot == "accessory":
		entry["equipment"] = piece_id
		return
	var gear: Dictionary = entry.get("gear", {}) if entry.get("gear", {}) is Dictionary else {}
	gear[slot] = piece_id
	entry["gear"] = gear


func equip(member_id: String, piece_id: String, slot := "accessory") -> bool:
	## Wear an owned piece in its slot (or "" to clear `slot`). Each piece
	## is worn by one member; gear must suit the wearer's class.
	var entry := member(member_id)
	if entry.is_empty():
		return false
	if piece_id == "":
		_set_worn(entry, slot, "")
		return true
	var piece := GameData.get_equipment(piece_id)
	if piece.is_empty() or not equipment_owned.has(piece_id) or not can_wear(entry, piece_id):
		return false
	var piece_slot := str(piece.get("slot", "accessory"))
	for other in party:
		if worn_in(other, piece_slot) == piece_id:
			_set_worn(other, piece_slot, "")
	_set_worn(entry, piece_slot, piece_id)
	return true


func wear_if_bare(piece_id: String) -> bool:
	## A first find goes straight on, so it is never forgotten in the bag.
	## Kai only, and only into an empty slot; nothing worn is ever swapped.
	var kai := member("kai")
	var slot := str(GameData.get_equipment(piece_id).get("slot", "accessory"))
	return not kai.is_empty() and worn_in(kai, slot) == "" and equip("kai", piece_id)


func _drop_unsuitable_gear(entry: Dictionary) -> void:
	## After a class change: gear the new class can't wear goes back in the bag.
	for slot in GEAR_SLOTS:
		var piece := worn_in(entry, slot)
		if piece != "" and not can_wear(entry, piece):
			_set_worn(entry, slot, "")


# ── Flags, quests and rewards ────────────────────────────────────────

func set_flag(flag_name: String, value: bool = true) -> void:
	var changed := bool(flags.get(flag_name, false)) != value
	flags[flag_name] = value
	if changed and value:
		flag_changed.emit(flag_name)
		_update_quests(flag_name)


func stage_index(stage: String) -> int:
	return STORY_STAGES.find(stage)


func advance_stage(stage: String) -> void:
	## Stages only move forward; replaying a beat never rewinds the chapter.
	if stage_index(stage) > stage_index(story_stage):
		story_stage = stage
		if str(GameData.datasets.get("quests", {}).get(tracked_quest_id, {}).get("kind", "")) == "side":
			tracked_quest_id = ""   # the story has moved on, and the HUD goes with it
		# Quests and dialogue can key off a stage like any other flag.
		set_flag("stage_" + stage)


func has_flag(flag_name: String) -> bool:
	return flags.get(flag_name, false)


func quest_state(quest: Dictionary) -> String:
	## "hidden", "active" or "complete", derived only from flags.
	if not has_flag(str(quest.get("start_flag", ""))) and str(quest.get("start_flag", "")) != "":
		return "hidden"
	for step in quest.get("steps", []):
		if not has_flag(str(step.flag)):
			return "hidden" if _lapsed(quest) else "active"
	return "complete"


func _lapsed(quest: Dictionary) -> bool:
	## Some people can't wait: past a story stage, an errand nobody got to is
	## over, and the journal lets go of it (data: `lapses: {at, unless}`).
	var ends: Dictionary = quest.get("lapses", {})
	return not ends.is_empty() and not has_flag(str(ends.get("unless", ""))) \
			and stage_index(story_stage) >= stage_index(str(ends.at))


func quest_steps_done(quest: Dictionary) -> int:
	var done := 0
	for step in quest.get("steps", []):
		if has_flag(str(step.flag)):
			done += 1
	return done


func _update_quests(flag_name: String) -> void:
	for quest in GameData.datasets.get("quests", {}).values():
		var started := str(quest.get("start_flag", "")) == flag_name
		var stepped := false
		for step in quest.get("steps", []):
			if str(step.flag) == flag_name:
				stepped = true
		if not started and not stepped:
			continue
		# Getting on with the main story puts the HUD back on it, whatever
		# errand was being followed.
		if str(quest.get("kind", "")) == "main" and tracked_quest_id != str(quest.id):
			tracked_quest_id = ""
		# A story that sets off at once (data: `guides: <step flag>`) is what
		# the HUD follows until that step, unless the player pinned another.
		if quest.has("guides"):
			if started and tracked_quest_id == "":
				tracked_quest_id = str(quest.id)
			elif flag_name == str(quest.guides) and tracked_quest_id == str(quest.id):
				tracked_quest_id = ""
		var state := quest_state(quest)
		if state == "complete" and not quests_rewarded.has(str(quest.id)):
			quests_rewarded.append(str(quest.id))
			var lines := apply_rewards(quest.get("reward", {}))
			quest_updated.emit(str(quest.id), "%s complete" % str(quest.name) + ("" if lines.is_empty() else ": " + ", ".join(lines)))
		elif started:
			quest_updated.emit(str(quest.id), "New: %s" % str(quest.name))
		elif state == "active":
			quest_updated.emit(str(quest.id), "%s updated" % str(quest.name))


# ── Lore and mini-games (side quests) ───────────────────────────────

func read_lore(lore_id: String) -> Dictionary:
	## Kai reads a carving or a notice: its flag marks the journal entry (and
	## the quest step). An Eidros stone also starts "What the Stones Remember"
	## (lore.yaml, `starts`).
	var entry: Dictionary = GameData.datasets.get("lore", {}).get(lore_id, {})
	if entry.is_empty():
		push_error("GameState: unknown lore entry " + lore_id)
		return {}
	if entry.has("starts"):
		set_flag(str(entry.starts))
	set_flag(str(entry.flag))
	return entry


func lore_found() -> Array:
	## The lore entries Kai has read, in authored order.
	var found: Array = []
	for entry in GameData.datasets.get("lore", {}).values():
		if has_flag(str(entry.flag)):
			found.append(entry)
	found.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	return found


func minigame_round_cleared(game_id: String, round_index: int) -> Array:
	## A timing round was cleared: its flag (a quest step) and, the first
	## time only, its prize. Returns the reward lines.
	var game: Dictionary = GameData.datasets.get("minigames", {}).get(game_id, {})
	var rounds: Array = game.get("rounds", [])
	if round_index < 0 or round_index >= rounds.size():
		return []
	var flag := str(rounds[round_index].flag)
	if has_flag(flag):
		return []
	var lines := apply_rewards(rounds[round_index].get("prize", {}))
	set_flag(flag)
	return lines


func minigame_won(game_id: String) -> void:
	for flag in GameData.datasets.get("minigames", {}).get(game_id, {}).get("win_flags", []):
		set_flag(str(flag))


func apply_rewards(reward: Dictionary) -> Array:
	## Grants crowns, items, charms, move unlocks and flags. Returns the
	## lines shown to the player.
	var lines: Array = []
	if bool(reward.get("recover", false)):
		# A big fight ends with the party restored (data: rewards.recover).
		recover_party()
		lines.append("Party fully restored")
	if int(reward.get("crowns", 0)) > 0:
		crowns += int(reward.crowns)
		lines.append("%d crowns" % int(reward.crowns))
	lines.append_array(gain_xp(int(reward.get("xp", 0))))
	for item_id in reward.get("items", {}):
		var count := int(reward.items[item_id])
		inventory[item_id] = int(inventory.get(item_id, 0)) + count
		lines.append("%s × %d" % [str(ItemCatalog.get_item(str(item_id)).get("name", item_id)), count])
	for charm_id in reward.get("equipment", []):
		if not equipment_owned.has(charm_id):
			equipment_owned.append(charm_id)
			lines.append("Charm: %s%s" % [str(GameData.get_equipment(str(charm_id)).get("name", charm_id)), " (worn)" if wear_if_bare(str(charm_id)) else ""])
	for passive_id in reward.get("passives", []):
		var kai := member("kai")
		if not kai.is_empty() and not kai.get("passives", []).has(passive_id):
			var owned: Array = kai.get("passives", []).duplicate()
			owned.append(passive_id)
			kai["passives"] = owned
			var passive := GameData.get_passive(str(passive_id))
			lines.append("%s: %s" % [str(passive.get("category", "ability")).capitalize(), str(passive.get("name", passive_id))])
	for move_id in reward.get("unlocks", []):
		var learned := learn_move("kai", str(move_id))
		if learned != "":
			lines.append(learned)
	for flag_name in reward.get("flags", []):
		set_flag(str(flag_name))
	return lines


func grant_encounter_rewards(encounter: Dictionary) -> Array:
	## Victory rewards, granted once per encounter (repeat fights such as
	## grass encounters pay their crowns every time unless `once` is set).
	var reward: Dictionary = encounter.get("rewards", {})
	var once := bool(reward.get("once", true))
	var flag_name := "%s_rewarded" % str(encounter.get("id", ""))
	if reward.is_empty() or (once and has_flag(flag_name)):
		last_rewards = []
		return last_rewards
	last_rewards = apply_rewards(reward)
	if once:
		set_flag(flag_name)
	return last_rewards


func record_marks(sheet: Dictionary) -> void:
	## An examiner's marks become story flags, <sheet id>_<mark>_<grade>, and so
	## does a commendation. A repeated examination replaces the old marks.
	for row in sheet.get("rows", []):
		for grade in ["good", "fair", "poor"]:
			var flag_name := "%s_%s_%s" % [sheet.id, row.id, grade]
			if grade == str(row.grade):
				set_flag(flag_name)
			elif has_flag(flag_name):
				set_flag(flag_name, false)
	if str(sheet.get("commendation_flag", "")) != "":
		set_flag(str(sheet.commendation_flag), bool(sheet.commended))


# ── Battle bookkeeping ───────────────────────────────────────────────

func snapshot_for_retry() -> void:
	## Remember HP and items before a battle, so a retry starts the same.
	var hp: Dictionary = {}
	for entry in party:
		if entry.has("current_hp"):
			hp[str(entry.id)] = int(entry.current_hp)
	retry_snapshot = {"hp": hp, "inventory": inventory.duplicate()}


func restore_retry_snapshot() -> void:
	if retry_snapshot.is_empty():
		return
	for entry in party:
		if retry_snapshot.hp.has(str(entry.id)):
			entry["current_hp"] = int(retry_snapshot.hp[str(entry.id)])
		else:
			entry.erase("current_hp")
	inventory = retry_snapshot.inventory.duplicate()


func ready_retry() -> void:
	## Try again: the supplies the battle began with, and everyone rested, so
	## a second attempt is never harder than the first.
	restore_retry_snapshot()
	recover_party()


func store_battle_results(units: Array, battle_inventory: Dictionary) -> void:
	## Carry HP (at least 1) and spent items out of a won or fled battle.
	for unit in units:
		var entry := member(str(unit.member_id))
		if not entry.is_empty():
			entry["current_hp"] = maxi(1, int(unit.hp))
	inventory = battle_inventory.duplicate()
	for item_id in inventory.keys():
		if int(inventory[item_id]) <= 0:
			inventory.erase(item_id)


func badly_hurt(entry: Dictionary, hp: int) -> bool:
	## Low enough that a fight is likely lost before it starts (UI warnings only).
	return hp * 5 <= member_max_hp(entry) * 2


func weak_retry() -> Dictionary:
	## The first Duelist whose last battle began badly hurt: {name, hp, max},
	## or {}. The results screen says so, since Retry starts rested instead.
	for entry in party:
		if retry_snapshot.get("hp", {}).has(str(entry.id)):
			var hp := int(retry_snapshot.hp[str(entry.id)])
			if badly_hurt(entry, hp):
				return {"name": str(entry.get("name", "")), "hp": hp, "max": member_max_hp(entry)}
	return {}


func recover_party() -> void:
	## A recovery point: everyone back to full.
	for entry in party:
		entry.erase("current_hp")


func set_checkpoint(location: String, spawn: String) -> void:
	checkpoint = {"location": location, "spawn": spawn}


# ── Items ────────────────────────────────────────────────────────────

func purchase_item(id: String) -> String:
	var item := ItemCatalog.get_item(id)
	if item.is_empty():
		return "Unavailable."
	var price := int(item.get("price", 0))
	if price <= 0 or crowns < price:
		return "Not enough crowns."
	crowns -= price
	inventory[id] = int(inventory.get(id, 0)) + 1
	return "Purchased %s." % str(item.name)


func purchase_charm(id: String) -> String:
	var charm := GameData.get_equipment(id)
	if charm.is_empty():
		return "Unavailable."
	if equipment_owned.has(id):
		return "Already owned."
	var price := int(charm.get("price", 0))
	if price <= 0 or crowns < price:
		return "Not enough crowns."
	crowns -= price
	equipment_owned.append(id)
	return "Purchased %s." % str(charm.name)


func use_item(id: String, party_index: int) -> String:
	var item := ItemCatalog.get_item(id)
	if item.is_empty() or int(inventory.get(id, 0)) <= 0:
		return "None left."
	if party_index < 0 or party_index >= party.size():
		return "No such Duelist."
	var entry: Dictionary = party[party_index]
	var hp_max := member_max_hp(entry)
	var hp := member_hp(entry)
	var heal := ItemCatalog.field_heal(item)
	if heal <= 0:
		return "%s can only be used in battle." % str(item.name)
	if hp >= hp_max:
		return "Already at full health."
	entry["current_hp"] = mini(hp_max, hp + heal)
	inventory[id] = int(inventory[id]) - 1
	return "%s recovered %d HP." % [str(entry.name), int(entry.current_hp) - hp]


func collect_world_item(item: Dictionary) -> String:
	var flag := str(item.get("flag", ""))
	var id := str(item.get("item", ""))
	var quantity := int(item.get("quantity", 1))
	if has_flag(flag): return "Nothing else here." if str(item.get("text", "")) != "" else "The chest is empty."
	if item.has("loot") and flag != "":
		# A chest of several things: money, items, charms (same shape as rewards).
		var finds := apply_rewards(item.loot)
		set_flag(flag)
		SaveManager.save_game()
		return "%s\nFound: %s." % [str(item.get("text", "")), ", ".join(PackedStringArray(finds))]
	if str(item.get("equipment", "")) != "" and flag != "":
		var charm_id := str(item.equipment)
		var charm := GameData.get_equipment(charm_id)
		if charm.is_empty(): return "These supplies are unavailable."
		if not equipment_owned.has(charm_id): equipment_owned.append(charm_id)
		var worn := wear_if_bare(charm_id)
		set_flag(flag)
		SaveManager.save_game()
		return "Found a charm: %s.%s" % [str(charm.name), " Kai puts it on." if worn else ""]
	var record := ItemCatalog.get_item(id)
	if flag == "" or quantity < 1 or record.is_empty(): return "These supplies are unavailable."
	inventory[id] = int(inventory.get(id, 0)) + quantity
	set_flag(flag)
	SaveManager.save_game()
	var found := "Found %d × %s." % [quantity, str(record.name)]
	# A searched spot can describe itself before the find.
	return found if str(item.get("text", "")) == "" else "%s\n%s" % [str(item.text), found]


# ── Persistence ──────────────────────────────────────────────────────

func to_save_dict() -> Dictionary:
	return {
		"player_name": player_name,
		"player_class_id": player_class_id,
		"player_crest_id": player_crest_id,
		"story_stage": story_stage,
		"party": party,
		"pending_encounter": pending_encounter,
		"current_scene": current_scene,
		"player_tile": {"x": player_tile.x, "y": player_tile.y},
		"flags": flags,
		"location_id": location_id,
		"location_spawn": location_spawn,
		"location_revision": location_revision,
		"player_facing": [player_facing.x, player_facing.y],
		"crowns": crowns,
		"level": level,
		"xp": xp,
		"class_xp": class_xp,
		"inventory": inventory,
		"equipment_owned": equipment_owned,
		"tracked_quest_id": tracked_quest_id,
		"quests_rewarded": quests_rewarded,
		"checkpoint": checkpoint,
		"world_encounters": world_encounters,
	}


func from_save_dict(data: Dictionary) -> void:
	temporary_playtest = false
	playtest_options.clear()
	debug_full_resonance = false
	world_battle = {}
	last_rewards = []
	retry_snapshot = {}
	mode = "story"
	world_encounters = data.get("world_encounters", {}) if typeof(data.get("world_encounters", {})) == TYPE_DICTIONARY else {}
	player_name = data.get("player_name", DEFAULT_PLAYER_NAME)
	player_class_id = data.get("player_class_id", "")
	player_crest_id = data.get("player_crest_id", "")
	story_stage = str(data.get("story_stage", "legacy"))
	party = data.get("party", [])
	for i in party.size():
		var entry: Dictionary = party[i]
		if not entry.has("position"):
			entry["position"] = default_position_for(entry.get("class_id", ""))
		if not entry.has("id"):
			entry["id"] = ["kai", "almyra", "liora"][i] if i < 3 else "member_%d" % i
		for key in ["loadout", "unlocked_moves"]:
			if not entry.get(key, []) is Array:
				entry[key] = []
			entry[key] = entry.get(key, []).map(func(v): return str(v))
		if not entry.has("equipment"):
			entry["equipment"] = ""
		if not entry.get("gear", {}) is Dictionary:
			entry["gear"] = {}
		if entry.has("current_hp"):
			entry["current_hp"] = int(entry.current_hp)
	pending_encounter = data.get("pending_encounter", "hollow_court_battle")
	current_scene = data.get("current_scene", "res://scenes/overworld/greymere.tscn")
	var tile: Dictionary = data.get("player_tile", {"x": 11, "y": 9})
	player_tile = Vector2i(int(tile.get("x", 11)), int(tile.get("y", 9)))
	flags = data.get("flags", {})
	location_id = str(data.get("location_id","greymere"))
	location_spawn = str(data.get("location_spawn","approach"))
	location_revision = int(data.get("location_revision",0))
	var facing: Array = data.get("player_facing",[0,1])
	player_facing = Vector2i(int(facing[0]),int(facing[1]))
	crowns = maxi(0, int(data.get("crowns", STARTING_CROWNS)))
	inventory = data.get("inventory", {}) if typeof(data.get("inventory", {})) == TYPE_DICTIONARY else {}
	for item_id in inventory.keys():
		inventory[item_id] = int(inventory[item_id])
	equipment_owned = data.get("equipment_owned", []) if data.get("equipment_owned", []) is Array else []
	tracked_quest_id = str(data.get("tracked_quest_id", ""))
	quests_rewarded = data.get("quests_rewarded", []) if data.get("quests_rewarded", []) is Array else []
	checkpoint = data.get("checkpoint", {}) if data.get("checkpoint", {}) is Dictionary else {}
	class_xp = {}
	if data.has("xp"):
		xp = maxi(0, int(data.get("xp", 0)))
		var saved: Variant = data.get("class_xp", {})
		if saved is Dictionary:
			for class_id in saved:
				class_xp[str(class_id)] = maxi(0, int(saved[class_id]))
	else:
		# Save v3 (before levels): Kai earns the XP of every fight already won.
		xp = 0
		for encounter_id in GameData.datasets.get("encounters", {}):
			if has_flag("%s_rewarded" % encounter_id):
				xp += int(GameData.get_encounter(str(encounter_id)).get("rewards", {}).get("xp", 0))
		if player_class_id != "":
			class_xp[player_class_id] = 0
	level = level_for_xp(xp)
	var kai := member("kai")
	if player_class_id != "" and not kai.is_empty():
		for move_id in mastery_moves_learned(player_class_id):
			unlock_move("kai", str(move_id))


# ── Field battles ────────────────────────────────────────────────────

func begin_world_battle(encounter_id: String, victory_flag: String = "", opening: String = "") -> bool:
	if not world_battle.is_empty() or GameData.get_encounter(encounter_id).is_empty() or party.is_empty(): return false
	var map_data := WorldCatalog.location(location_id)
	world_battle = {
		"recovery": map_data.get("recovery", {"location":"greymere", "spawn":"approach"}),
		"grace": int(map_data.get("return_grace_steps", 8)),
		"scene": current_scene,
		"location": location_id,
		"tile": player_tile,
		"facing": player_facing,
		"victory_flag": victory_flag,
		"encounter": encounter_id,
		"opening": opening,   # "surprise": Kai came at them from behind
	}
	pending_encounter = encounter_id
	location_spawn = ""
	return true


func finish_world_battle(outcome: String) -> String:
	if world_battle.is_empty(): return ""
	var context := world_battle.duplicate()
	world_battle = {}
	current_scene = str(context.scene)
	location_id = str(context.location)
	location_spawn = ""
	player_tile = context.tile
	player_facing = context.facing
	var encounter_state: Dictionary = world_encounters.get(location_id, {})
	encounter_state.cooldown = int(context.get("grace", 8))
	world_encounters[location_id] = encounter_state
	if outcome == "victory" and str(context.victory_flag) != "": set_flag(str(context.victory_flag))
	if outcome == "fled":
		restore_retry_snapshot()
	if outcome == "defeat":
		# A lost roadside bout retreats home, with a usable party and no win flag.
		for entry in party: entry.erase("current_hp")
		location_id = str(context.recovery.location)
		location_spawn = str(context.recovery.spawn)
		if str(checkpoint.get("location", "")) == str(context.location):
			# He rested on this very map: wake there, not back at its gate.
			location_id = str(checkpoint.location)
			location_spawn = str(checkpoint.spawn)
		# Some foes leave you somewhere else entirely (encounter `defeat_return`).
		var elsewhere: Dictionary = GameData.get_encounter(str(context.get("encounter", ""))).get("defeat_return", {})
		if not elsewhere.is_empty():
			location_id = str(elsewhere.location)
			location_spawn = str(elsewhere.spawn)
			for flag_name in elsewhere.get("flags", []):
				set_flag(str(flag_name))
		current_scene = str(WorldCatalog.location(location_id).scene)
	SaveManager.save_game()
	return current_scene
