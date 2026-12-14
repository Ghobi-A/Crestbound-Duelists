extends RefCounted
class_name BattleReadiness
## The party's condition at a story battle's confirmation (dialogue entries
## with "readiness": true): who is hurt, what healing is in the bag, and
## where the last rest was. Reads GameState and item data only; the choice
## itself, its battle and any recovery stay where they were.

const LOW_HP := 0.5


static func summary(encounter_id: String) -> Dictionary:
	## {text, low}: low when anyone joining the fight is below LOW_HP.
	var encounter: Dictionary = GameData.get_encounter(encounter_id)
	if encounter.is_empty():
		return {}
	var parts: Array[String] = []
	var low := false
	for build in GameState.encounter_party(encounter):
		var hp := GameState.member_hp(build)
		var max_hp := GameState.member_max_hp(build)
		low = low or float(hp) / max_hp < LOW_HP
		parts.append("%s %d/%d HP" % [UnitStatusPanel.card_name(str(build.get("name", "?"))).capitalize(), hp, max_hp])
	parts.append("Healing items %d" % healing_items())
	var rest: Dictionary = WorldCatalog.location(str(GameState.checkpoint.get("location", ""))) if not GameState.checkpoint.is_empty() else {}
	parts.append(("Last rest: %s" % str(rest.get("name", "")).capitalize()) if not rest.is_empty() else "No rest point yet")
	return {"text": "  ·  ".join(parts), "low": low}


static func healing_items() -> int:
	var total := 0
	for item_id in GameState.inventory:
		if str(GameData.get_item(str(item_id)).get("battle_effect", {}).get("type", "")) == "heal":
			total += int(GameState.inventory[item_id])
	return total
