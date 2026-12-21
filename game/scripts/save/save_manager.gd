extends Node
## SaveManager autoload — minimal JSON save/load for the prototype.
## Stores the GameState snapshot (name, class, Crest, Entity, party
## with formation positions, pending encounter, location, flags) in
## the user data directory.
##
## Save version 3 (the vertical slice): the roster carries member ids,
## loadouts, unlocked moves and charms; the run carries the story stage,
## owned charms, rewarded quests and the last checkpoint. Version-2 saves
## come from the class-first prototype story, which the slice replaced:
## they are migrated to a fresh chapter start that keeps crowns and items.
## Version-1 saves (grid-battle prototype) are ignored.
## Save version 4 adds Kai's level, XP and class mastery XP; a version-3
## save loads with the XP of every fight it had already won.
##
## Quick Battle (GameState.mode == "quick") never writes the save.

const SAVE_PATH := "user://crestbound_save.json"
const SAVE_VERSION := 4
const BACKUP_PATH := SAVE_PATH + ".backup"
const TEMP_PATH := SAVE_PATH + ".tmp"
const BACKUP_TEMP_PATH := BACKUP_PATH + ".tmp"


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(BACKUP_PATH)


func has_compatible_save() -> bool:
	return not _read_payload().is_empty()


func save_game() -> bool:
	if GameState.mode != "story" or GameState.temporary_playtest:
		return false
	var payload := {
		"save_version": SAVE_VERSION,
		"state": GameState.to_save_dict(),
	}
	if not _write_validated(TEMP_PATH, JSON.stringify(payload, "  ")):
		return false
	if not _read_file(SAVE_PATH).is_empty():
		if not _write_validated(BACKUP_TEMP_PATH, FileAccess.get_file_as_string(SAVE_PATH)):
			return false
		if DirAccess.rename_absolute(BACKUP_TEMP_PATH, BACKUP_PATH) != OK:
			return false
	return DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH) == OK


func _write_validated(path: String, content: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK and not _read_file(path).is_empty()


func load_game() -> bool:
	var payload := _read_payload()
	if payload.is_empty():
		return false
	var state: Dictionary = payload.state
	GameState.from_save_dict(migrate_v2(state) if int(payload.save_version) == 2 else state)
	return true


func _read_payload() -> Dictionary:
	var primary := _read_file(SAVE_PATH)
	return _read_file(BACKUP_PATH) if primary.is_empty() else primary


func backup_needed() -> bool:
	return _read_file(SAVE_PATH).is_empty() and not _read_file(BACKUP_PATH).is_empty()


func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_warning("Save file is corrupted (%s) — starting fresh." % json.get_error_message())
		return {}
	var payload: Dictionary = json.data if typeof(json.data) == TYPE_DICTIONARY else {}
	var version := int(payload.get("save_version", 0))
	var state: Variant = payload.get("state")
	if not state is Dictionary or state.is_empty():
		return {}
	if version == 2 or version == 3:
		return payload   # v2: migrate_v2; v3: from_save_dict fills in levels
	if version != SAVE_VERSION:
		push_warning("Save file is from an older prototype version — starting fresh.")
		return {}
	return payload


static func migrate_v2(state: Dictionary) -> Dictionary:
	## The class-first prototype story is gone; restart the chapter but
	## keep what the player earned in coin and supplies.
	var crowns := int(state.get("crowns", GameState.STARTING_CROWNS))
	var inventory: Dictionary = state.get("inventory", {}) if state.get("inventory", {}) is Dictionary else {}
	var previous_mode := GameState.mode
	GameState.start_story()
	GameState.crowns = maxi(crowns, GameState.STARTING_CROWNS)
	GameState.inventory = inventory.duplicate()
	GameState.set_flag("legacy_save_migrated")
	var migrated := GameState.to_save_dict()
	GameState.mode = previous_mode
	return migrated


func delete_save() -> void:
	for path in [SAVE_PATH, BACKUP_PATH, TEMP_PATH, BACKUP_TEMP_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
