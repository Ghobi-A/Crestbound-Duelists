extends Node
## The Rejected (hidden superboss) through the real autoloads: the grave and
## stranger by story stage, the 1% swap, the fight-only Defy Rejection, the
## hidden HP, the defeat that wakes Kai at the grave, and the victory that
## grants the forbidden passive, empties the grave, ends the swap and
## survives a save round trip.

var failures: Array[String] = []


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _route() -> Dictionary:
	return WorldCatalog.location("route_01")


func _grave(verb_text_or_dialogue: String) -> bool:
	for item in _route().get("interactions", []):
		if WorldCatalog.tile(item.get("tile", [0, 0])) == Vector2i(6, 29) and WorldCatalog.present(item):
			return str(item.get("dialogue", item.get("text", ""))).contains(verb_text_or_dialogue)
	return false


func _ready() -> void:
	await get_tree().process_frame
	check_before_the_court()
	check_after_the_court()
	check_battle_rules()
	check_defeat()
	check_victory()
	print("REJECTED_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


func check_before_the_court() -> void:
	GameState.start_story()
	var rare: Dictionary = _route().get("rare_encounter", {})
	check(str(rare.get("encounter", "")) == "the_rejected" and is_equal_approx(float(rare.get("probability", 0)), 0.01), "Route 01 carries the 1% swap")
	check(not WorldCatalog.present(rare), "no swap before the Court is sealed")
	var rng := RandomNumberGenerator.new()
	check(WorldEncounters.rare_swap("route01_roadside", rare.merged({"probability": 1.0}, true), rng) == "route01_roadside", "swap stays shut before the Court")
	check(_grave("no stone"), "the grave is an ordinary mound before the Court")
	check(GameData.get_encounter("the_rejected").get("rewards", {}).get("crowns", 0) == 0, "no crowns: nothing advertises it")


func check_after_the_court() -> void:
	GameState.advance_stage("aftermath")
	var rare: Dictionary = _route().get("rare_encounter", {})
	check(WorldCatalog.present(rare), "the swap opens after the Court")
	var rng := RandomNumberGenerator.new()
	check(WorldEncounters.rare_swap("route01_roadside", rare.merged({"probability": 1.0}, true), rng) == "the_rejected", "a forced roll swaps in the_rejected")
	check(WorldEncounters.rare_swap("", rare.merged({"probability": 1.0}, true), rng) == "", "only a rolled encounter can be swapped")
	check(_grave("rejected_grave"), "the disturbed grave offers the fight")
	check(_route().get("spawn_points", {}).has("rejected_grave"), "Kai can wake at the grave")


func check_battle_rules() -> void:
	var runtime := EncounterRuntime.from_data(GameData.get_encounter("the_rejected"), [GameState.member_build(GameState.member("kai"))], GameData)
	var kai: BattleUnit = runtime.player_units[0]
	var boss: BattleUnit = runtime.enemy_units[0]
	check(kai.survive_left == 1, "Defy Rejection is lent to Kai for this fight")
	check(not GameState.member("kai").get("passives", []).has("defy_rejection"), "...and not kept")
	check(boss.survive_left == 1, "the boss has Unnatural Persistence")
	check(boss.hp_hidden and boss.hp_text() == "???" and not kai.hp_hidden, "only the boss's HP is hidden")
	kai.take_damage(kai.max_hp * 9)
	check(kai.hp == 1 and kai.survived_pending, "a lethal hit leaves Kai at 1 HP")
	kai.apply_status("severed", 2)
	check(kai.add_resonance_amount(20) == 0, "Severed blocks Resonance")


func check_defeat() -> void:
	GameState.location_id = "route_01"
	GameState.current_scene = str(_route().scene)
	check(GameState.begin_world_battle("the_rejected"), "the grave starts the battle")
	var inventory_before := GameState.inventory.duplicate(true)
	var scene := GameState.finish_world_battle("defeat")
	check(GameState.location_id == "route_01" and GameState.location_spawn == "rejected_grave", "Kai wakes beside the grave")
	check(scene == str(_route().scene), "back on Route 01")
	check(GameState.has_flag("rejected_woke") and not GameState.has_flag("rejected_defeated"), "the wake line plays; the boss remains")
	check(GameState.inventory == inventory_before, "nothing is lost")


func check_victory() -> void:
	var lines := GameState.grant_encounter_rewards(GameData.get_encounter("the_rejected"))
	check(GameState.member("kai").get("passives", []).has("defy_rejection"), "victory grants Defy Rejection")
	check(lines.any(func(l): return str(l).contains("Defy Rejection")) and lines.has("Party fully restored"), "the reward lines name the forbidden ability and the rest: %s" % str(lines))
	check(GameState.member_build(GameState.member("kai")).get("passives", []).has("defy_rejection"), "it reaches every later battle")
	check(not WorldCatalog.present(_route().get("rare_encounter", {})), "the swap is gone for good")
	check(_grave("open and empty"), "the grave is empty")
	var saved := GameState.to_save_dict()
	GameState.start_story()
	GameState.from_save_dict(saved)
	check(GameState.has_flag("rejected_defeated") and GameState.member("kai").get("passives", []).has("defy_rejection"), "a save keeps the victory")
