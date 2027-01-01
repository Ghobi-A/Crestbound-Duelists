extends Node
## The story end to end, headless, through the real autoloads and the real
## story layer: DialogueBox (conversations, choices, show_if variants),
## StoryDirector (effects), WorldCatalog (show_if, triggers) and GameState
## (stages, flags, quests, saves). Battles are taken as won by recording what
## the battle scene records on victory (combat itself is covered by the
## parity replays); scene changes are checked as the requests the story makes.
##
## New Game -> Kai's house -> goats and the spar -> village -> abnormal signs
## -> Almyra's arrival and the cordon -> the incident -> the Hollow Court
## (stair, gallery, chamber, bond, Choir) -> aftermath and the custody
## choice -> Civara, classification and the assessment -> the ending.
## Then the opening of Chapter Two: the borrowed room -> the Forum -> the
## Accord Hall -> the yard, the arena, both practicals and the duel -> the
## Lodge -> the gate of the Crossing.
## Also: Greymaw's den (present, beaten, gone, persisted), Retry rules and a
## save/load round trip mid-chapter.

var failures: Array[String] = []
var dialogue: DialogueBox
var last_travel := {}


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	await get_tree().process_frame
	await check_real_arrival()
	await check_cordon_refresh()
	await check_stair_exits()
	await check_civara_road()
	await check_film_on_the_way()
	dialogue = DialogueBox.new()
	add_child(dialogue)
	dialogue.load_file("res://data/dialogue/greymere.json")
	dialogue.merge_file(WorldLocation.CHAPTER_DIALOGUE)
	dialogue.merge_file(WorldLocation.CHAPTER_TWO_DIALOGUE)
	run_chapter()
	run_chapter_two()
	check_chapter_two_choices()
	check_greymaw_and_retry()
	check_marker_stones()
	check_quick_battle()
	print("STORY_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


func check_real_arrival() -> void:
	## The real scenes: New Game opens Kai's house and its arrival beat plays
	## once the fade has finished (a trigger must not be lost to the fade),
	## and Kai stands on the map in his village clothes.
	get_tree().current_scene = null
	Engine.time_scale = 10
	GameState.start_story()
	SceneTransition.change_scene(GameState.current_scene)
	var house: WorldLocation = null
	for _frame in 600:
		await get_tree().process_frame
		house = get_tree().current_scene as WorldLocation
		if house != null and not SceneTransition._busy and house._dialogue.active:
			break
	check(house != null and house.location_id == "kai_house", "New Game loads Kai's house")
	if house == null:
		return
	check(house._dialogue.active and house._dialogue._current_key == "morning_wake", "the wake-up scene plays on arrival")
	check(house._player.tile == WorldCatalog.tile(WorldCatalog.location("kai_house").spawn_points.bed.tile), "Kai wakes by his bed")
	check(house._player._has_sheet, "Kai has a map sprite before he has a class")
	while house._dialogue.active:
		house._dialogue.complete_reveal()
		house._dialogue.confirm()
	check_pause_menu(house)
	Engine.time_scale = 1
	get_tree().current_scene = null
	house.queue_free()
	await get_tree().process_frame
	await check_closed_south_road()


func check_closed_south_road() -> void:
	## Playtest softlock: before the lesson, stepping onto the south road
	## played Danfor's line, and closing it played it again from the same
	## tile, forever. The line plays once and Kai is turned back north.
	var town: WorldLocation = load("res://scenes/overworld/greymere.tscn").instantiate()
	add_child(town)
	await get_tree().process_frame
	await get_tree().process_frame
	while town._dialogue.active:
		town._dialogue.complete_reveal()
		town._dialogue.confirm()
	var road := Vector2i(17, 31)
	town._player.tile = road
	town._on_player_stepped(road)
	check(town._dialogue.active and town._dialogue._current_key == "south_road_closed", "Danfor stops Kai at the closed south road")
	var lines := 0
	while town._dialogue.active and lines < 20:
		town._dialogue.complete_reveal()
		town._dialogue.confirm()
		lines += 1
	await get_tree().process_frame
	check(not town._dialogue.active and lines < 20, "the closed-road line does not loop")
	check(town._player.tile == road + Vector2i.UP, "Kai is turned back off the closed road")
	check(not town.movement_blocked(), "Kai can walk again after the closed road")
	# Playtest: Kai's door to the square took the long way round the east
	# lane. The lane west and the link north make it a short walk.
	var from := WorldCatalog.tile(WorldCatalog.location("greymere").spawn_points.kai_return.tile)
	var steps := path_length(town, from, Vector2i(17, 16))
	# 31 is the grid distance itself; the old way round was 41.
	check(steps > 0 and steps <= 32, "Kai's house to the square is a short walk (%d steps)" % steps)
	town.queue_free()
	await get_tree().process_frame


func check_cordon_refresh() -> void:
	var map := preload("res://scripts/ui/menu/quest_map.gd")
	GameState.start_story()
	GameState.advance_stage("village")
	GameState.set_flag("talked_silas_ridge")
	var day: Dictionary = GameData.datasets.quests.main_greymere_day
	for errand in ["goats_rounded", "greymere_spar_danfor_won", "talked_gell_story", "talked_lena_story"]:
		GameState.set_flag(errand)
	# The marker follows the goat from one sighting to the next.
	check(map.destination(day) == ["greymere", 17, 15], "Joey has news in the square")
	GameState.set_flag("duchess_asked")
	check(map.destination(day) == ["route_01", 19, 12], "Duchess was seen at the first bend")
	for sighting in ["duchess_seen_bend", "duchess_seen_pond", "duchess_seen_road"]:
		GameState.set_flag(sighting)
	check(map.destination(day) == ["route_01", 61, 22], "her tracks lead to the camp")
	GameState.set_flag("route01_rustlers_won")
	check(map.destination(day) == ["route_01", 77, 8], "and then to the hollow")
	GameState.set_flag("duchess_found")
	check(map.destination({}) == ["greymere", 17, 15], "Return after the ridge")
	GameState.advance_stage("abnormal")
	var town: WorldLocation = load("res://scenes/overworld/greymere.tscn").instantiate()
	add_child(town)
	await get_tree().process_frame
	await get_tree().process_frame
	town._player.tile = Vector2i(17, 15)
	town._on_player_stepped(town._player.tile)
	for i in 80:
		if not town._dialogue.active: break
		town._dialogue.complete_reveal()
		town._dialogue.confirm()
	var gate := Vector2i(17, 9)
	check(GameState.story_stage == "cordon" and town._npc_tiles.has(gate), "Danfor arrives without reloading town")
	check(not town._npc_tiles.has(Vector2i(20, 26)), "Old Danfor tile released")
	check(map.destination({}) == ["greymere", 17, 9], "Cordon leads to Danfor")
	town._player.tile = gate + Vector2i.DOWN
	town._player.facing = Vector2i.UP
	town._try_interact()
	check(town._dialogue.active and town._dialogue._current_key == "danfor_cordon", "Cordon interaction works")
	town.queue_free()
	await get_tree().process_frame

	GameState.start_story()
	GameState.advance_stage("village")
	var shop: WorldLocation = load("res://scenes/overworld/gell_shop.tscn").instantiate()
	add_child(shop)
	await get_tree().process_frame
	await get_tree().process_frame
	var delivery: Dictionary = GameData.datasets.quests.side_gell_crates
	GameState.set_flag("gell_crates_asked")
	shop._refresh_story_state()
	check(shop._interactions.has(Vector2i(4, 9)) and map.destination(delivery) == ["gell_shop", 4, 9], "Crate available without re-entry")
	GameState.set_flag("crates_picked")
	shop._refresh_story_state()
	check(not shop._interactions.has(Vector2i(4, 9)) and map.destination(delivery) == ["inn", 12, 4], "Deliver to Senna")
	GameState.set_flag("crates_delivered")
	check(map.destination(delivery).is_empty(), "Completed delivery clears marker")
	shop.queue_free()
	await get_tree().process_frame


func check_stair_exits() -> void:
	Engine.time_scale = 10
	GameState.advance_stage("incident")
	for passage in WorldCatalog.location("court_stair").exits:
		check(StoryDirector.travel({"location": "court_stair"}), "The stair can be entered")
		var stair := await wait_for_world("court_stair")
		if stair == null:
			break
		var edge := WorldCatalog.tile(passage.tiles[0])
		var direction := WorldCatalog.tile(passage.direction)
		if passage.has("show_if"):
			check(not WorldCatalog.present(passage) and not stair.try_exit(edge, direction), "The Wisp bars the way down")
			for flag in passage.show_if: GameState.set_flag(str(flag))
		stair._player.tile = edge
		stair._player.facing = direction
		check(stair.context_verb().begins_with(str(passage.verb)), "The stair shows the outward passage interaction")
		if direction == Vector2i.LEFT:
			press(stair, "interact")
		else:
			check(stair.try_exit(edge, direction), "Walking east activates the lower passage")
		var destination := await wait_for_world(str(passage.destination_location))
		if destination == null:
			break
		var spawn: Dictionary = destination.definition.spawn_points[passage.destination_spawn]
		check(destination._player.tile == WorldCatalog.tile(spawn.tile), "The passage places Kai at its arrival tile")
	Engine.time_scale = 1
	var current := get_tree().current_scene
	if current is WorldLocation:
		get_tree().current_scene = null
		current.queue_free()
		await get_tree().process_frame


func check_civara_road() -> void:
	Engine.time_scale = 10
	GameState.advance_stage("civara")
	check(StoryDirector.travel({"location": "civara_forecourt"}), "Travel to the forecourt")
	var civara := await wait_for_world("civara_forecourt")
	if civara != null:
		civara._player.tile = Vector2i(15, 23)
		civara._player.facing = Vector2i.DOWN
		check(civara.is_walkable(civara._player.tile) and civara.context_verb().begins_with("Return"), "The south road is walkable and marked")
		press(civara, "interact")
		var greymere := await wait_for_world("greymere")
		if greymere != null:
			check(greymere._player.tile == Vector2i(17, 8), "The south road returns Kai to Greymere's north arch")
			greymere._player.tile = Vector2i(17, 6)
			greymere._player.facing = Vector2i.UP
			check(greymere.context_verb().begins_with("Travel"), "The north arch offers travel back to Civara")
			press(greymere, "interact")
			greymere._dialogue.complete_reveal()
			greymere._dialogue.confirm()
			greymere._dialogue.choose(0)
			check(await wait_for_world("civara_forecourt") != null, "The return trip uses the same story save")
	Engine.time_scale = 1
	var current := get_tree().current_scene
	if current is WorldLocation:
		get_tree().current_scene = null
		current.queue_free()
		await get_tree().process_frame


func wait_for_world(id: String) -> WorldLocation:
	for _frame in 600:
		await get_tree().process_frame
		var world := get_tree().current_scene as WorldLocation
		if world == null or world.location_id != id or SceneTransition._busy:
			continue
		var lines := 0
		while world._dialogue.active and lines < 20:
			world._dialogue.complete_reveal()
			world._dialogue.confirm()
			lines += 1
		return world
	check(false, "Travel did not arrive in " + id)
	return null


func play_out(world: WorldLocation) -> void:
	## The scene a place opens with, to its end: always the first choice.
	for _frame in 120:
		if world._dialogue.active:
			break
		await get_tree().process_frame
	check(world._dialogue.active, "a scene opens in " + world.location_id)
	for _line in 60:
		if not is_instance_valid(world) or not world._dialogue.active:
			return
		if world._dialogue.is_choosing():
			world._dialogue.choose(0)
		else:
			world._dialogue.complete_reveal()
			world._dialogue.confirm()


func press(node: Node, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	node._unhandled_input(event)


func check_loadout(menu: PauseMenu) -> void:
	## Abilities: a list unrolls from a slot and holds every move to choose from.
	var page := menu._loadout
	var kai := GameState.member("kai")
	var held := func() -> Array: return GameState.equipped_moves(kai).duplicate()
	var choose := func(id: String) -> void:
		press(menu, "interact")
		check(page.picking, "A slot opens its list")
		for step in page.options().size():
			if str(page.options()[page.pick].id) == id: break
			press(menu, "move_down")
		check(str(page.options()[page.pick].id) == id, "The list offers %s" % (id if id != "" else "an empty slot"))
		press(menu, "interact")
		check(not page.picking, "Choosing shuts the list")
	var before: Array = held.call()
	check(page.slots().size() == LoadoutPage.MOVE_SLOTS, "All four slots show, the empty ones too")
	choose.call("steady_footing")
	check(held.call()[0] == "steady_footing" and held.call().size() == before.size(), "A move takes the chosen slot")
	choose.call(str(before[0]))
	check(held.call() == before, "And gives it back")
	if before.size() > 1:
		choose.call(str(before[1]))
		check(held.call()[0] == before[1] and held.call()[1] == before[0], "Two equipped moves change places")
		choose.call(str(before[0]))
	if before.size() < LoadoutPage.MOVE_SLOTS:
		page.slot = before.size()
		choose.call("steady_footing")
		check(held.call() == before + ["steady_footing"], "An empty slot takes another move")
		choose.call("")
		check(held.call() == before, "And can be left empty again")
	press(menu, "interact")
	press(menu, "cancel")
	check(menu.paged and not page.picking and held.call() == before, "Back shuts the list and keeps the moves")
	GameState.set_loadout("kai", ["steady_footing"])
	page.slot = 0
	check(not page.options().any(func(c): return str(c.id) == ""), "The last move cannot be taken off")
	GameState.set_loadout("kai", before)
	# Equip is the same page for gear.
	GameState.equipment_owned.append("travellers_coat")
	var worn := GameState.worn_in(kai, "armour")
	menu.select_tab("Equip")
	press(menu, "interact")
	page.slot = 2
	choose.call("travellers_coat")
	check(GameState.worn_in(kai, "armour") == "travellers_coat", "Equip wears what is chosen")
	GameState.equip("kai", worn, "armour")
	GameState.equipment_owned.erase("travellers_coat")
	press(menu, "cancel")


func check_pause_menu(house: WorldLocation) -> void:
	## The field menu on the real scene: it opens on Back, blocks the field,
	## swaps a move in the loadout, changes a volume, and closes.
	press(house, "cancel")
	var menu := house._pause
	check(menu.visible and house._menu_open and house.movement_blocked(), "Back opens the field menu over a frozen field")
	for tab_name in PauseMenu.TABS:
		menu.select_tab(tab_name)
		menu._page.queue_redraw()
	check(menu.current_tab() == "Title", "every tab can be shown")
	GameState.unlock_move("kai", "steady_footing")
	menu.select_tab("Abilities")
	press(menu, "interact")
	check_loadout(menu)
	menu.select_tab("Settings")
	press(menu, "interact")
	var level := AudioSettings.level("Master")
	press(menu, "move_left")
	check(AudioSettings.level("Master") == level - 1, "Settings lowers the master volume")
	press(menu, "move_right")
	check(AudioSettings.level("Master") == level, "and raises it back")
	press(menu, "cancel")
	press(menu, "cancel")
	check(not menu.visible and not house._menu_open, "Back closes the menu")


# ── Helpers ──────────────────────────────────────────────────────────

func talk(key: String, choices: Array = []) -> Dictionary:
	## Plays a conversation to the end, answering choices in order (first
	## option when none is given). Returns the deferred story effects.
	check(dialogue.has_key(key), "conversation exists: " + key)
	dialogue.play(key)
	var guard := 0
	while dialogue.active and guard < 500:
		guard += 1
		if dialogue.is_choosing():
			dialogue.choose(int(choices.pop_front()) if not choices.is_empty() else 0)
		else:
			dialogue.complete_reveal()
			dialogue.confirm()
	check(not dialogue.active, "conversation ends: " + key)
	return StoryDirector.take_pending()


func arrive(location_id: String, tile := Vector2i(-1, -1)) -> String:
	## The trigger WorldLocation would play on arriving (no tile) or on
	## stepping onto `tile`; "" when none fires. Records one-shot triggers.
	GameState.location_id = location_id
	for trigger in WorldCatalog.location(location_id).get("triggers", []):
		var once := bool(trigger.get("once", true))
		if once and GameState.has_flag("seen_" + str(trigger.id)):
			continue
		if not WorldCatalog.present(trigger):
			continue
		var area: Array = trigger.get("area", [])
		if area.is_empty() != (tile == Vector2i(-1, -1)):
			continue
		if not area.is_empty() and not Rect2i(int(area[0]), int(area[1]), int(area[2]), int(area[3])).has_point(tile):
			continue
		if once:
			GameState.set_flag("seen_" + str(trigger.id))
		return str(trigger.dialogue)
	return ""


func play_arrival(location_id: String, expected: String, choices: Array = [], tile := Vector2i(-1, -1)) -> Dictionary:
	var key := arrive(location_id, tile)
	check(key == expected, "%s plays %s (got '%s')" % [location_id, expected, key])
	return talk(key, choices) if key != "" else {}


func win(encounter_id: String, trainer_id := "") -> void:
	## What BattleController records on a victory.
	var encounter := GameData.get_encounter(encounter_id)
	check(not encounter.is_empty(), "encounter exists: " + encounter_id)
	GameState.grant_encounter_rewards(encounter)
	GameState.set_flag(encounter_id + "_won")
	if trainer_id != "":
		GameState.set_flag(trainer_id + "_defeated")
	for flag in encounter.get("return", {}).get("flags", []):
		GameState.set_flag(str(flag))


func expect_battle(next: Dictionary, encounter_id: String) -> void:
	check(str(next.get("battle", "")) == encounter_id, "story starts battle %s (got %s)" % [encounter_id, str(next)])


func npc(location_id: String, name: String) -> Dictionary:
	for resident in WorldCatalog.location(location_id).get("npcs", []):
		if str(resident.name) == name and WorldCatalog.present(resident):
			return resident
	return {}


func stage(expected: String) -> void:
	check(GameState.story_stage == expected, "stage is %s (got %s)" % [expected, GameState.story_stage])


# ── The chapter ──────────────────────────────────────────────────────

func run_chapter() -> void:
	GameState.start_story()
	check(GameState.current_scene.ends_with("kai_house.tscn") and GameState.location_spawn == "bed", "New Game wakes Kai at home")
	check(WorldCatalog.location("kai_house").spawn_points.has("bed"), "Kai's house has a bed spawn")
	check(GameState.player_class_id == "" and GameState.member_build(GameState.member("kai")).get("crest_id", "") == "", "no class or Crest before Civara")
	play_arrival("kai_house", "morning_wake")
	talk("kai_note")
	check(GameState.has_flag("read_lena_note"), "Lena's note")
	# The south road waits for Danfor's lesson.
	var road: Dictionary = WorldCatalog.location("greymere").exits[0]
	check(not WorldCatalog.present(road), "south road closed in the morning")
	check(arrive("greymere") == "", "nothing fires on entering town in the morning")
	check(arrive("greymere", Vector2i(17, 31)) == "south_road_closed", "Danfor turns Kai back at the south road")
	check(npc("greymere", "Liora Sen").is_empty() and npc("inn", "Joey").is_empty(), "Liora is not in Greymere; Joey is not duplicated")
	# Joey's goats, then Danfor's lesson.
	var goats := talk("joey_talk")
	check(str(goats.get("minigame", "")) == "orchard_roundup", "the goat round-up is played, not told")
	check(not GameState.has_flag("goats_rounded"), "the goats are still loose")
	expect_battle(talk(str(GameData.datasets.minigames.orchard_roundup.after_dialogue)), "greymere_spar_danfor")
	check(GameState.has_flag("goats_rounded"), "goats rounded up")
	win("greymere_spar_danfor")
	play_arrival("greymere", "after_spar")
	stage("village")
	check(WorldCatalog.present(road), "south road opens after the lesson")
	# The village round.
	talk("gell_talk", [1])
	check(GameState.has_flag("talked_gell_story") and GameState.has_flag("gell_crates_asked"), "Gell's account and his favour")
	talk("lena_talk")
	check(GameState.has_flag("talked_lena_story") and GameState.has_flag("lena_herbs_asked"), "Lena patches the scrape")
	talk("silas_talk", [0])
	check(GameState.has_flag("talked_silas_ridge"), "Silas's question")
	talk("ferris_talk")
	check(GameState.has_flag("ferris_rumour_heard"), "Ferris's rumour")
	# Side quests resolve from flags.
	GameState.set_flag("herbs_gathered")
	talk("lena_talk")
	check(GameState.has_flag("herbs_delivered"), "herbs delivered")
	GameState.set_flag("crates_picked")
	talk("senna_talk")
	check(GameState.has_flag("crates_delivered"), "lamp oil delivered")
	talk("joey_talk")
	check(GameState.has_flag("joey_wager_offered"), "Joey's wager offered")
	win("route01_rowan", "route01_rowan")
	win("route01_challenger", "route01_challenger")
	expect_battle(talk("joey_talk"), "joey_wager")
	win("joey_wager")
	for quest in ["side_lena_herbs", "side_gell_crates", "side_joey_wager"]:
		check(GameState.quest_state(GameData.datasets.quests[quest]) == "complete", quest + " complete")
	# The sixth goat: up the road, through the camp and to the hollow.
	play_arrival("greymere", "duchess_missing", [1])
	check(GameState.has_flag("duchess_asked"), "Kai goes after Duchess")
	check(npc("route_01", "Hobb").size() > 0 and arrive("greymere") == "", "two strangers are camped at the Ridge Foot")
	expect_battle(play_arrival("route_01", "duchess_camp", [0], Vector2i(60, 22)), "route01_rustlers")
	win("route01_rustlers")
	play_arrival("route_01", "duchess_loose")
	check(npc("route_01", "Hobb").is_empty(), "the rustlers leave")
	check(arrive("route_01", Vector2i(77, 8)) == "", "the hollow waits for Duchess")
	GameState.set_flag("duchess_seen_camp")
	var home := play_arrival("route_01", "duchess_hollow", [0], Vector2i(77, 8))
	check(str(home.get("travel", {}).get("location", "")) == "greymere", "all three go home")
	check(GameState.quest_state(GameData.datasets.quests.main_greymere_day) == "complete", "A Day in Greymere complete")
	# Abnormal signs, Almyra's arrival and the cordon.
	play_arrival("greymere", "abnormal_signs")
	stage("abnormal")
	check(arrive("greymere") == "", "Almyra waits for the square, not the gate")
	talk(arrive("greymere", Vector2i(17, 15)))
	stage("cordon")
	check(GameState.has_flag("almyra_arrived") and GameState.has_flag("cordon_up"), "inspection and cordon")
	check(not npc("greymere", "Warden Almyra").is_empty() and not npc("greymere", "Specialist Hale").is_empty(), "the inspection party at the arch")
	# Save mid-chapter and load it back.
	var saved := GameState.to_save_dict()
	GameState.start_story()
	GameState.from_save_dict(saved)
	stage("cordon")
	check(GameState.has_flag("joey_wager_won") and GameState.member("kai").cast == "kai_unbonded", "the save keeps flags and Kai's kit")
	# The incident.
	var next := talk("danfor_cordon")
	stage("incident")
	check(GameState.has_flag("rope_held"), "somebody holds the rope")
	check(next.get("travel", {}).get("location", "") == "court_stair", "Kai goes down after Joey")
	check(npc("greymere", "Danfor").get("dialogue", "") != "danfor_cordon", "the cordon scene does not repeat")
	# The Hollow Court.
	play_arrival("court_stair", "court_stair_arrive")
	check(not npc("court_stair", "Riven Wisp").is_empty(), "a Wisp waits on the stair")
	check(not WorldCatalog.present(WorldCatalog.location("court_stair").exits[1]), "the Wisp holds the way down")
	win("court_stair_wisp", "court_stair_wisp")
	check(npc("court_stair", "Riven Wisp").is_empty(), "the beaten Riven is gone")
	check(WorldCatalog.present(WorldCatalog.location("court_stair").exits[1]), "the way down opens")
	check(not WorldCatalog.present(WorldCatalog.location("court_gallery").exits[1]), "the far passage is guarded")
	expect_battle(play_arrival("court_gallery", "gallery_almyra", [], Vector2i(22, 5)), "court_gallery_husk")
	win("court_gallery_husk")
	play_arrival("court_gallery", "gallery_almyra_freed")
	check(not GameState.member("almyra").is_empty(), "Almyra joins")
	play_arrival("court_gallery", "gallery_almyra_rest", [], Vector2i(26, 12))
	check(WorldCatalog.present(WorldCatalog.location("court_gallery").exits[1]), "the way to the chamber opens")
	expect_battle(play_arrival("court_chamber", "chamber_joey"), "court_protect_joey")
	win("court_protect_joey")
	expect_battle(play_arrival("court_chamber", "chamber_anchor"), "court_anchor")
	win("court_anchor")
	next = play_arrival("court_chamber", "chamber_bond")
	check(str(next.get("cinematic", "")) == "bond_memory", "the bond plays the impossible memory")
	check(FileAccess.file_exists("res://data/cinematics/bond_memory.json"), "bond memory timeline exists")
	check(GameState.has_flag("kai_bonded") and GameState.member("kai").cast == "kai_unsettled", "Kai bonds: the Unsettled Crest")
	check(not npc("court_chamber", "The Sealed Choir").is_empty() and npc("court_chamber", "Riven Anchor").is_empty(), "the Choir rises where the anchor stood")
	var before_choice := GameState.to_save_dict().duplicate(true)
	var classes := ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
	for i in classes.size():
		GameState.from_save_dict(before_choice.duplicate(true))
		var awakened := play_arrival("court_chamber", "chamber_choir", [i, 0])
		check(str(awakened.get("cinematic", "")) == "crest_awakening_" + classes[i], "confirming plays the Crest awakening: " + str(awakened))
		check(FileAccess.file_exists("res://data/cinematics/crest_awakening_%s.json" % classes[i]), "awakening timeline exists: " + classes[i])
		expect_battle(play_arrival("court_chamber", "chamber_choir", [0]), "court_sealed_choir")
		check(GameState.player_class_id == classes[i], "the Choir uses the chosen Crest: " + classes[i])
		var selected := GameState.to_save_dict().duplicate(true)
		GameState.from_save_dict(selected)
		expect_battle(play_arrival("court_chamber", "chamber_choir", [0]), "court_sealed_choir")
		check(GameState.player_class_id == classes[i], "reloading before the Choir preserves the Crest")
	check_crest_cards(before_choice, classes)
	# Backing out of the confirm offers the six again; nothing is applied until "Yes".
	GameState.from_save_dict(before_choice.duplicate(true))
	check(str(play_arrival("court_chamber", "chamber_choir", [1, 1, 2, 0]).get("cinematic", "")) == "crest_awakening_mage", "choosing again plays the new Crest")
	check(not GameState.has_flag("class_guardian"), "backing out of the confirm leaves no trace of the first pick")
	check(GameState.player_class_id == "mage", "choosing again replaces the first pick")
	expect_battle(play_arrival("court_chamber", "chamber_choir", [0]), "court_sealed_choir")
	win("court_sealed_choir")
	var after: Dictionary = GameData.get_encounter("court_sealed_choir").return
	check(after.location == "greymere" and WorldCatalog.location("greymere").spawn_points.has(str(after.spawn)), "the climax returns to Greymere")
	# Aftermath: the custody conversation, every question, then the choice.
	next = play_arrival("greymere", "aftermath", [0, 1, 2, 3, 0])
	stage("civara")
	check(GameState.has_flag("custody_choice_made"), "Kai chooses classification")
	check(next.get("travel", {}).get("location", "") == "civara_forecourt", "the north road leads to Civara")
	check(npc("greymere", "Joey").get("dialogue", "") == "joey_aftermath", "Greymere is in its aftermath")
	check(npc("greymere", "Warden Almyra").is_empty(), "Almyra has gone ahead to Civara")
	# A save made past the Choir in an older build can still choose at Civara.
	var modern := GameState.to_save_dict().duplicate(true)
	GameState.set_flag("class_stabilised", false)
	expect_battle(talk("civara_classification", [2, 0]), "civara_assessment_mage")
	GameState.from_save_dict(modern)
	# Civara.
	play_arrival("civara_forecourt", "civara_arrive")
	check(GameState.has_flag("arrived_civara") and GameState.checkpoint.get("location", "") == "civara_forecourt", "Civara checkpoint")
	expect_battle(play_arrival("civara_hall", "civara_classification", [0, 0]), "civara_assessment_mage")
	check(GameState.player_class_id == "mage" and GameState.member("kai").sprite_key == "aren/mage", "Kai stabilises the chosen class")
	check(GameState.has_flag("class_mage"), "class flag for the assessor")
	check(arrive("civara_hall") == "civara_assess_retry", "a lost assessment can be taken again")
	win("civara_assessment_mage")
	next = play_arrival("civara_hall", "civara_after")
	stage("complete")
	check(str(next.get("cinematic", "")) == "chapter_one_ending" and str(next.get("scene", "")).ends_with("end_of_demo.tscn"), "the ending, then the end-of-demo screen")
	check(ResourceLoader.exists("res://scenes/ui/end_of_demo.tscn"), "end-of-demo scene exists")
	var licence: Dictionary = GameData.datasets.quests.main_classification
	check(GameState.quest_steps_done(licence) == 3 and GameState.quest_state(licence) == "active", "classified, with the Trial and the licence still ahead")


# ── Chapter Two, as far as the gate ─────────────────────────────────

func guide() -> Array:
	## Where the journal's marker points.
	var map := preload("res://scripts/ui/menu/quest_map.gd")
	return map.destination(map.followed_quest())


func open_way(location_id: String, destination: String) -> bool:
	var place := WorldCatalog.location(location_id)
	for way in place.get("doors", []) + place.get("exits", []):
		if str(way.destination_location) == destination and WorldCatalog.present(way):
			return true
	return false


func judge(encounter_id: String, grades: Dictionary) -> void:
	## What BattleController records when a practical is over, however it went.
	var encounter := GameData.get_encounter(encounter_id)
	check(encounter.has("assessment") and bool(encounter.get("concludes", false)), encounter_id + " is marked, not won or lost")
	var rows := []
	for id in grades:
		rows.append({"id": id, "grade": grades[id]})
	GameState.record_marks({"id": encounter.assessment.get("id", encounter_id), "rows": rows, "commended": false})
	for flag in encounter.get("defeat_return", encounter["return"]).get("flags", []):
		GameState.set_flag(str(flag))


func check_film_on_the_way() -> void:
	## A conversation that sends Kai somewhere by way of a film: the film plays,
	## the save already stands in the new place, and the scene opens there.
	Engine.time_scale = 10
	for flag in ["custody_choice_made", "arrived_civara", "civara_classified", "civara_assessment_won", "seen_civara_after"]:
		GameState.set_flag(flag)
	GameState.advance_stage("complete")
	check(StoryDirector.travel({"location": "civara_hall"}), "Travel to the Hall")
	var hall := await wait_for_world("civara_hall")
	if hall != null:
		await play_out(hall)
		check(GameState.story_stage == "festival", "Almyra's evening lines end by going up to the room")
		var film: CinematicPlayer = null
		for _frame in 600:
			await get_tree().process_frame
			film = get_tree().current_scene as CinematicPlayer
			if film != null and not SceneTransition._busy:
				break
		check(film != null and str(film.timeline.get("id", "")) == "chapter_two_opening", "the opening film plays on the way up")
		check(GameState.location_id == "registry_room" and GameState.current_scene.ends_with("registry_room.tscn"), "the save already stands in the borrowed room")
		if film != null:
			film.skip()
		var room := await wait_for_world("registry_room")
		if room != null:
			await play_out(room)
			check(GameState.has_flag("seen_ch2_wake"), "the bells wake Kai in the borrowed room")
			check(room._player.tile == WorldCatalog.tile(WorldCatalog.location("registry_room").spawn_points.bed.tile), "Kai wakes by the bed")
	Engine.time_scale = 1
	var current := get_tree().current_scene
	if current != null and current != self:
		get_tree().current_scene = null
		current.queue_free()
		await get_tree().process_frame


func run_chapter_two() -> void:
	## Follows on from run_chapter's save, only ever going where the journal points.
	stage("complete")
	check(guide() == ["civara_hall", 12, 8], "the journal sends Kai to Almyra (got %s)" % str(guide()))
	var next := play_arrival("civara_hall", "ch2_lodging", [1])
	stage("complete")
	check(next.is_empty() and npc("civara_hall", "Warden Almyra").get("dialogue", "") == "ch2_lodging", "there is still time to go back to Greymere")
	check(not npc("greymere", "Joey").is_empty(), "Joey is in Greymere that evening")
	check(npc("civara_hall", "Liora Sen").get("dialogue", "") == "liora_hall", "Liora is still at her desk")
	next = talk("ch2_lodging")
	stage("festival")
	check(str(next.get("cinematic", "")) == "chapter_two_opening" and next.get("travel", {}).get("location", "") == "registry_room", "up to the room, by way of the opening film")
	check(npc("greymere", "Joey").is_empty(), "Joey has gone to stay with his aunt")
	# The first morning.
	play_arrival("registry_room", "ch2_wake")
	check(guide() == ["civara_forecourt", 18, 11], "the journal follows Almyra's note (got %s)" % str(guide()))
	check(not open_way("civara_forecourt", "civara_forum"), "the Forum waits for the morning scene")
	play_arrival("civara_forecourt", "ch2_forecourt")
	check(open_way("civara_forecourt", "civara_forum"), "the Forum opens")
	check(not npc("civara_forecourt", "Warden Almyra").is_empty(), "Almyra stays in the square with her letter")
	GameState.location_id = "civara_forecourt"
	check(preload("res://scripts/ui/menu/quest_map.gd").local_waypoint(guide()).x == 29, "the journal points up the street to the Forum")
	play_arrival("civara_forum", "ch2_forum")
	check(open_way("civara_forum", "accord_hall") and not open_way("civara_forum", "trial_yard"), "register first, then the yard")
	check(arrive("civara_forum", Vector2i(37, 12)) == "ch2_yard_shut", "the guard keeps the arch")
	# The Accord Hall: the clerk, the Provost, then Liora, in that order.
	play_arrival("accord_hall", "ch2_answering")
	stage("registration")
	talk("ch2_rusk")
	talk("ch2_medical")
	check(not GameState.has_flag("rusk_heard") and not GameState.has_flag("medical_done"), "the desks keep their order")
	check(guide() == ["accord_hall", 15, 7], "the register comes first (got %s)" % str(guide()))
	talk("ch2_register")
	check(GameState.has_flag("registered") and guide() == ["accord_hall", 18, 9], "then the Provost")
	talk("ch2_rusk", [1, 0])
	check(GameState.has_flag("rusk_heard") and guide() == ["accord_hall", 8, 12], "then the medical")
	talk("ch2_medical", [1])
	check(GameState.has_flag("waiver_struck") and GameState.has_flag("medical_done"), "the waiver, with a line struck out")
	check(GameState.quest_state(GameData.datasets.quests.main_registration) == "complete", "Your Own Name complete")
	check(open_way("civara_forum", "trial_yard"), "the east arch opens")
	# The yard, the arena and the two practicals.
	play_arrival("trial_yard", "ch2_yard")
	stage("candidates")
	check(npc("trial_yard", "Rin").is_empty(), "Rin is up in the stands")
	check(talk("ch2_garrick").is_empty() and guide() == ["trial_yard", 25, 8], "the Marshal sends Kai to watch a bout first")
	talk("ch2_arena")
	stage("practicals")
	check(not npc("trial_yard", "Rin").is_empty(), "Rin comes down to the yard")
	expect_battle(talk("ch2_garrick"), "trial_practical_garrick")
	judge("trial_practical_garrick", {"objective": "good", "control": "poor", "method": "good"})
	play_arrival("trial_yard", "ch2_one_after")
	expect_battle(talk("ch2_garrick"), "trial_practical_road")
	judge("trial_practical_road", {"people": "good", "objective": "good", "method": "fair"})
	play_arrival("trial_yard", "ch2_two_after")
	stage("duel")
	check(guide() == ["trial_yard", 14, 13], "the duel is Rin's (got %s)" % str(guide()))
	expect_battle(talk("ch2_rin"), "trial_duel_rin_" + GameState.player_class_id)
	judge("trial_duel_rin_" + GameState.player_class_id, {"endurance": "good", "control": "fair", "method": "good", "bout": "poor"})
	play_arrival("trial_yard", "ch2_duel_after")
	stage("lodge_night")
	for name in ["Rin", "Marek", "Dagny", "Sorrel", "Evander Loring", "Lucien Voss", "Severin", "Liora Sen"]:
		check(npc("trial_yard", name).is_empty(), name + " has left the yard for the night")
	check(arrive("trial_yard", Vector2i(35, 12)) == "ch2_road_shut", "the road to the Crossing is shut until the bell")
	# The Lodge: the letter, the cards, then sleep.
	play_arrival("candidates_lodge", "ch2_night")
	talk("ch2_bed")
	stage("lodge_night")
	talk("ch2_night_rin", [1])
	check(GameState.has_flag("want_free") and GameState.has_flag("night_rin_talked"), "Kai's answer is kept")
	next = talk("ch2_bed")
	stage("crossing")
	check(next.get("travel", {}).get("location", "") == "crossing_gate", "the bell, and the gate")
	check(npc("candidates_lodge", "Rin").is_empty() and not npc("crossing_gate", "Rin").is_empty(), "everybody has gone on to the gate")
	next = play_arrival("crossing_gate", "ch2_gate", [], Vector2i(15, 15))
	check(GameState.has_flag("chapter_two_opening_complete") and str(next.get("scene", "")).ends_with("end_of_demo.tscn"), "Joey at the gate, and the pause")
	for quest in ["main_practicals", "main_first_bell"]:
		check(GameState.quest_state(GameData.datasets.quests[quest]) == "complete", quest + " complete")
	check(open_way("trial_yard", "crossing_gate") and open_way("crossing_gate", "trial_yard"), "the city is still there to walk about in")
	var saved := GameState.to_save_dict()
	GameState.start_story()
	GameState.from_save_dict(saved)
	stage("crossing")
	check(GameState.has_flag("trial_practical_garrick_control_poor"), "the Marshal's marks are in the save")


func check_crest_cards(before_choice: Dictionary, classes: Array) -> void:
	## Each Crest can be looked over before it is held: the card follows the
	## cursor, stays for "are you sure?", and is gone once he has answered.
	GameState.from_save_dict(before_choice.duplicate(true))
	dialogue.play("chamber_choir")
	while dialogue.active and not dialogue.is_choosing():
		check(not dialogue._crests.visible, "no card before the question")
		dialogue.complete_reveal()
		dialogue.confirm()
	var card: CrestPreview = dialogue._crests
	for i in classes.size():
		check(card.visible and card.class_id == classes[i], "the card shows %s: %s" % [classes[i], card.class_id])
		var moves := CrestPreview.moves_of(card.class_id)
		check(moves.size() == GameData.get_class_record(classes[i]).move_ids.size() + 1, "its moves and its Art: %s" % [moves])
		for id in moves:
			var move := GameData.get_move(str(id))
			check(UiStyle.text_width(CrestPreview.words_for(move), 5) <= CrestPreview.room_for(move), "%s is told in full: %s" % [id, CrestPreview.words_for(move)])
		var press := InputEventAction.new()
		press.action = "move_down"
		press.pressed = true
		dialogue._unhandled_input(press)
	check(card.class_id == classes[0], "past the last is the first again")
	dialogue.choose(3)
	while dialogue.active and not dialogue.is_choosing():
		check(card.visible and card.class_id == classes[3] and card._rows.is_empty(), "the card stays, with only his pick, while she asks again")
		dialogue.complete_reveal()
		dialogue.confirm()
	dialogue.choose(1)
	while dialogue.active and not dialogue.is_choosing():
		dialogue.complete_reveal()
		dialogue.confirm()
	check(dialogue._choice_index == 3 and card.class_id == classes[3], "choosing again starts from the one he looked at")
	dialogue.choose(0)
	while dialogue.active and not dialogue.is_choosing():
		dialogue.complete_reveal()
		dialogue.confirm()
	dialogue.choose(0)
	check(not card.visible, "the card is gone once he holds one")
	StoryDirector.take_pending()
	check(GameState.player_class_id == classes[0], "and he holds the one he confirmed")


func check_chapter_two_choices() -> void:
	## The optional half: the bet, the jacket, the badge, the seep, and Joey's
	## last lesson for a player who left Greymere without it.
	GameState.start_story()
	GameState.advance_stage("practicals")
	GameState.stabilise_class("warrior")
	GameState.crowns = 9
	dialogue.play("ch2_odds")
	while dialogue.active and not dialogue.is_choosing():
		dialogue.complete_reveal()
		dialogue.confirm()
	check(dialogue._choices.size() == 1, "nine crowns will not buy a ten-crown bet")
	dialogue.choose(0)
	StoryDirector.take_pending()
	GameState.crowns = 64
	talk("ch2_odds")
	check(GameState.has_flag("bet_on_self") and GameState.crowns == 54, "ten crowns on Greymere")
	talk("ch2_odds")
	check(GameState.crowns == 54, "one slip each")
	GameState.advance_stage("lodge_night")
	var before_offer := GameState.to_save_dict().duplicate(true)
	talk("ch2_odds", [0])
	check(GameState.crowns == 104 and GameState.has_flag("bet_sold"), "the slip sold back for fifty")
	GameState.from_save_dict(before_offer)
	talk("ch2_odds", [1])
	check(GameState.crowns == 54 and GameState.has_flag("bet_kept"), "or kept")
	# The jacket comes with a signature, and says so.
	talk("ch2_sponsor", [0, 0])
	check(GameState.has_flag("sponsor_read") and GameState.has_flag("sponsor_signed") and GameState.equipment_owned.has("orsolo_jacket"), "read, signed, worn")
	# The wrong face: a badge, its seller, and the man who sold him the likeness.
	talk("ch2_badges")
	talk("ch2_odds")
	check(GameState.has_flag("wrong_face_traced") and guide_for("side_wrong_face") == ["civara_forum", 10, 15], "back to the badges")
	talk("ch2_badges", [0])
	check(GameState.has_flag("badge_corrected") and GameState.quest_state(GameData.datasets.quests.side_wrong_face) == "complete", "The Wrong Face complete")
	# The seep: shut it now, or watch it first.
	GameState.set_flag("medical_done")
	GameState.set_flag("seep_heard")
	check(not npc("lower_civara", "Liora Sen").is_empty() and npc("trial_yard", "Liora Sen").is_empty(), "Liora is down by the canal")
	expect_battle(talk("ch2_seep_liora", [0]), "lower_civara_seep")
	expect_battle(talk("ch2_seep_liora", [1]), "lower_civara_seep_open")
	win("lower_civara_seep_open")
	check(GameState.has_flag("seep_closed") and GameState.has_flag("seep_watched"), "the ten seconds are remembered")
	play_arrival("lower_civara", "ch2_seep_after")
	check(str(npc("lower_civara", "Laundress").get("text", "")).begins_with("Three steps gone"), "and so are the steps")
	check(GameState.quest_state(GameData.datasets.quests.side_ten_seconds) == "complete", "Ten Seconds complete")
	# Joey's training, left unfinished in Greymere, waits at the gate.
	for flag in ["joey_training_asked", "joey_crates_restacked", "joey_blade_returned"]:
		GameState.set_flag(flag)
	GameState.advance_stage("crossing")
	check(guide_for("side_joey_training").is_empty(), "nobody knows where Joey is")
	GameState.set_flag("chapter_two_opening_complete")
	check(guide_for("side_joey_training") == ["crossing_gate", 21, 15], "until the gate")
	expect_battle(talk("ch2_gate_joey"), "joey_spar")


func guide_for(quest_id: String) -> Array:
	return preload("res://scripts/ui/menu/quest_map.gd").destination(GameData.datasets.quests[quest_id])


func check_greymaw_and_retry() -> void:
	GameState.start_story()
	GameState.advance_stage("village")
	var greymaw := npc("route_01", "Old Greymaw")
	check(not greymaw.is_empty() and greymaw.get("encounter", "") == "greymaw_den", "Old Greymaw waits in the den")
	var den := GameData.get_encounter("greymaw_den")
	check(bool(den.get("retry", false)), "the den fight offers Retry")
	check(not bool(GameData.get_encounter("route01_roadside").get("retry", false)), "roadside fights still send Kai home")
	win("greymaw_den", "greymaw_den")
	check(npc("route_01", "Old Greymaw").is_empty(), "a beaten Greymaw is gone")
	check(GameState.equipment_owned.has("greymaw_fang"), "the Greymaw Fang")
	var saved := GameState.to_save_dict()
	GameState.start_story()
	GameState.from_save_dict(saved)
	check(npc("route_01", "Old Greymaw").is_empty() and GameState.equipment_owned.has("greymaw_fang"), "Greymaw's defeat persists")
	talk("ferris_talk")
	check(GameState.has_flag("greymaw_den_won"), "Ferris hears about it")
	# Unbeaten, Greymaw leaves the chapter once the Court opens.
	GameState.start_story()
	GameState.advance_stage("incident")
	check(npc("route_01", "Old Greymaw").is_empty(), "Greymaw is out of reach after the incident")


func check_marker_stones() -> void:
	## The five stones stay within reach after the Choir, and the journal
	## points at one that is still unread.
	var stones := {"shard_waystone": ["greymere", Vector2i(31, 8)], "shard_offering_stone": ["greymere", Vector2i(6, 31)],
		"shard_stair_stone": ["court_stair", Vector2i(11, 6)]}
	GameState.start_new_game("warrior")
	GameState.advance_stage("aftermath")
	for id in stones:
		var place := WorldCatalog.location(stones[id][0])
		var at: Vector2i = stones[id][1]
		check(place.interactions.any(func(i): return i.tile == [at.x, at.y] or Vector2i(int(i.tile[0]), int(i.tile[1])) == at), "a stone stands at %s %s" % [stones[id][0], at])
		for prop in place.get("props", []):
			# A crown is three tiles wide and stands up to three tiles above its trunk.
			if str(prop.asset) == "tree":
				check(not (absi(int(prop.tile[0]) - at.x) <= 1 and int(prop.tile[1]) - at.y in [0, 1, 2]), "no tree hides the stone at %s" % at)
	for stage in ["aftermath", "civara"]:
		GameState.advance_stage(stage)
		var way: Dictionary = {}
		for entry in WorldCatalog.location("greymere").interactions:
			if int(entry.tile[0]) == 17 and int(entry.tile[1]) == 5 and WorldCatalog.present(entry): way = entry
		check(not way.is_empty(), "the arch answers at " + stage)
		var after := talk(str(way.dialogue), [0 if stage == "aftermath" else 1])
		check(str(after.get("travel", {}).get("location", "")) == "court_stair", "and leads back down at " + stage)


func check_quick_battle() -> void:
	## Every class against every challenge builds a real battle from data,
	## with the chosen Entity, and Quick Battle never writes the story save.
	var quick := preload("res://scripts/ui/quick_battle.gd")
	for class_id in quick.CLASSES:
		for challenge in quick.CHALLENGES:
			GameState.start_quick_battle(class_id)
			GameState.member("kai")["entity_id"] = "storm_lion"
			var id := str(challenge[1])
			id = id % class_id if "%s" in id else id
			var encounter := GameData.get_encounter(id)
			check(not encounter.is_empty(), "Quick Battle challenge exists: " + id)
			var builds := GameState.encounter_party(encounter)
			check(builds.size() == int(encounter.player_slots), "Quick Battle party fills %s" % id)
			var runtime := EncounterRuntime.from_data(encounter, builds, GameData, GameState.inventory)
			check(runtime.player_units.size() == builds.size() and not runtime.enemy_units.is_empty(), "Quick Battle builds %s as %s" % [id, class_id])
			check(runtime.player_units[0].entity_id == ("storm_lion" if GameData.bonded_entities_enabled() else ""), "Kai's chosen Entity fights with him only while Entities are on")
			check(GameState.mode == "quick" and not SaveManager.save_game(), "Quick Battle never saves")


func path_length(town: WorldLocation, from: Vector2i, to: Vector2i) -> int:
	## Fewest steps between two tiles on the real collision (-1: no way).
	var seen := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at == to:
			return int(seen[at])
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = at + direction
			if seen.has(next) or next.x < 0 or next.y < 0 or next.x >= town.map_width() or next.y >= town.map_height():
				continue
			if town.is_walkable(next) or next == to:
				seen[next] = int(seen[at]) + 1
				queue.append(next)
	return -1
