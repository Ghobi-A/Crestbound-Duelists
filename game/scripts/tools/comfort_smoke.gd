extends Node
## The small comforts, driven through the real nodes: running, talk that runs
## on while Back is held, a lone fighter's plan, the menu that remembers, the
## battle speed, and a first charm that goes straight on.
var failures: Array[String] = []


class Field extends Node:
	func is_walkable(_tile: Vector2i) -> bool: return true


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	seed(41)
	await get_tree().process_frame
	# The settings of whoever runs this are put back at the end.
	var kept := FileAccess.get_file_as_bytes(GraphicsSettings.PATH)
	GameState.start_new_game("warrior")
	GameState.set_flag("battle_onboarding_seen")
	check_settings()
	check_running()
	await check_hurried_talk()
	check_first_charm()
	await check_lone_fight()
	if kept.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GraphicsSettings.PATH))
	else:
		FileAccess.open(GraphicsSettings.PATH, FileAccess.WRITE).store_buffer(kept)
	print("COMFORT_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


func check_settings() -> void:
	ComfortSettings.set_value("battle_speed", "normal")
	ComfortSettings.set_value("run", "hold")
	for step in 5: ComfortSettings.step("battle_speed", 1)
	check(ComfortSettings.value("battle_speed") == "faster", "Battle speed stops at the fastest")
	check(ComfortSettings.battle_rate() > 1.0, "A faster battle speed is faster")
	for step in 5: ComfortSettings.step("battle_speed", -1)
	check(is_equal_approx(ComfortSettings.battle_rate(), 1.0), "Battle speed returns to normal")
	check(ComfortSettings.runs(true) and not ComfortSettings.runs(false), "Hold to run")
	ComfortSettings.step("run", 1)
	check(ComfortSettings.runs(false) and not ComfortSettings.runs(true), "Always run, hold to walk")
	ComfortSettings.step("run", 1)
	GraphicsSettings._view = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GraphicsSettings.PATH))
	var panel := SettingsPanel.new()
	add_child(panel)
	check(SettingsPanel._choice("view") == "HD-2D", "A new player starts in HD-2D")
	for view in ["Painted", "HD-2D", "Painted"]:
		panel.change("view", 1)
		check(SettingsPanel._choice("view") == view, "World view changes to " + view)
		GraphicsSettings._view = ""        # as the next start of the game reads it
		check(SettingsPanel._choice("view") == view, "World view is still %s after a restart" % view)
	panel.change("view", 1)
	panel.queue_free()
	for row in SettingsPanel.ROWS:
		check(ComfortSettings.DEFAULTS.has(row[0]) == (SettingsPanel.CHOICES.has(row[0]) and row[0] not in ["graphics", "view"]), "Settings row has a value: " + str(row[0]))


func _tiles_in(seconds: float, run: bool) -> int:
	var field := Field.new()
	var player := OverworldPlayer.new()
	add_child(field)
	add_child(player)
	player.set_process(false)
	player.setup(field, Vector2i.ZERO)
	Input.action_press("move_right")
	if run: Input.action_press("run")
	for frame in roundi(seconds * 60.0): player._process(1.0 / 60.0)
	Input.action_release("move_right")
	Input.action_release("run")
	var walked := player.tile.x
	player.queue_free()
	field.queue_free()
	return walked


func check_running() -> void:
	GameState.set_flag("has_run", false)
	var walked := _tiles_in(2.0, false)
	check(not GameState.has_flag("has_run"), "Walking leaves the run hint up")
	var ran := _tiles_in(2.0, true)
	check(ran >= roundi(walked * 1.5), "Running covers more ground (%d against %d tiles)" % [ran, walked])
	check(GameState.has_flag("has_run"), "The run hint goes once he has run")


func check_hurried_talk() -> void:
	var box := DialogueBox.new()
	add_child(box)
	box._dialogue_data = {
		"long": [{"speaker": "Joey", "lines": ["One.", "Two.", "Three.", "Four."]}, {"speaker": "Kai", "lines": ["Well?"], "choices": [{"label": "Yes"}, {"label": "No"}]}],
	}
	box.set_process(false)
	box.play("long")
	box._process(0.2)
	check(box._line_index == 0, "Talk waits to be read")
	Input.action_press("cancel")
	for frame in 8: box._process(1.0 / 60.0)
	check(box._entry_index == 0 and box._line_index == 0, "A tap of Back does not run the talk on")
	for frame in 90: box._process(1.0 / 60.0)
	check(box.is_choosing(), "Holding Back runs the talk on to the question")
	for frame in 90: box._process(1.0 / 60.0)
	check(box.active and box.is_choosing(), "A question waits for its answer")
	Input.action_release("cancel")
	box.queue_free()
	await get_tree().process_frame


func check_first_charm() -> void:
	GameState.equipment_owned.clear()
	GameState.equip("kai", "")
	var said: Array = GameState.apply_rewards({"equipment": ["lucky_hobnail"]})
	check(GameState.worn_in(GameState.member("kai"), "accessory") == "lucky_hobnail" and str(said[0]).ends_with("(worn)"), "A first charm goes on")
	said = GameState.apply_rewards({"equipment": ["whetstone_token"]})
	check(GameState.worn_in(GameState.member("kai"), "accessory") == "lucky_hobnail" and not str(said[0]).ends_with("(worn)"), "A second one waits in the bag")


func _act(scene: Node, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	scene._unhandled_input(event)


func _tap() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame


func check_rings(scene: Node) -> void:
	## A ring closes on whoever is struck; Confirm as it closes meets the blow.
	check(TimedPress.judge(0.03) == "perfect" and TimedPress.judge(-0.1) == "good" and TimedPress.judge(0.2) == "", "How near a press came is what it is worth")
	var foe: BattleUnit = scene.runtime.enemy_units[0]
	for offset: float in [0.0, -0.1, -0.35]:
		var ring := TimedPress.open(scene.stage, [scene.sprites[foe]], false, 0.6)
		ring.set_process(false)   # the clock is set by hand: headless frames are uneven
		ring._clock = ring._length + offset
		await _tap()
		var first := ring.quality
		ring._clock = ring._length
		await _tap()
		check(ring.close() == first and first == TimedPress.judge(offset), "A press %.2f s off is answered once (%s)" % [offset, first])
		ring.queue_free()
	# The same blow, met and not met: one set of dice, and only the worth differs.
	var kai: BattleUnit = scene.runtime.player_units[0]
	var resolver: BattleResolver = scene.resolver
	var action := {"actor": kai, "kind": "move", "move": kai.moves[0], "target": foe}
	check(resolver.can_time(action) and not resolver.can_time({"actor": kai, "kind": "brace", "move": {}, "target": null}), "Blows are timed, a Brace is not")
	var dealt := {}
	for met: String in ["", "good", "perfect"]:
		var before := resolver.remember()
		resolver.execute(action)
		var hits := resolver.execute_again(before, action, met).filter(func(e): return e.type == "damage")
		dealt[met] = int(hits[0].amount) if not hits.is_empty() else 0
		resolver.execute_again(before, {"actor": kai, "kind": "hold", "move": {}, "target": null}, "")
	check(dealt[""] > 0 and dealt["good"] >= dealt[""] and dealt["perfect"] > dealt["good"], "Meeting a blow makes it land harder (%s)" % str(dealt))
	ComfortSettings.step("timing", 1)
	check(not ComfortSettings.value("timing"), "The rings can be turned off")
	ComfortSettings.step("timing", 1)


func check_lone_fight() -> void:
	GameState.pending_encounter = "route01_roadside"
	GameState.party = GameState.party.filter(func(m): return str(m.id) == "kai")
	var scene: Node = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	while scene.dialogue.active: scene.dialogue._advance()
	check(scene.selection_order.size() == 1 and scene.runtime.enemy_units.size() > 1, "Kai alone against several")
	for unit in scene.runtime.all_units():   # nobody falls while the menu is being tested
		unit.max_hp = 9999
		unit.hp = 9999
	var menu: ActionMenu = scene.hud.action_menu
	var wanted := -1
	for i in range(1, menu.entries.size()):
		var move: Dictionary = menu.entries[i].move
		if menu.entries[i].kind == "move" and str(move.get("target_rule", "enemy")) == "enemy" and int(move.get("cooldown", 0)) == 0:
			wanted = i
			break
	if wanted < 0: wanted = 0
	menu.move_cursor(wanted - menu.cursor)
	var chosen := str(menu.current_entry().move_id)
	_act(scene, "interact")
	_act(scene, "move_right")
	var struck: BattleUnit = scene.target_selector.current()
	check(struck == scene.runtime.enemy_units[1], "The second foe is picked")
	_act(scene, "interact")
	check(scene.state == scene.State.RESOLVING, "One fighter's plan needs no second confirm")
	ComfortSettings.set_value("battle_speed", "fast")
	await get_tree().process_frame
	await get_tree().process_frame
	check(is_equal_approx(Engine.time_scale, 1.5), "The round plays at the chosen speed (%.2f)" % Engine.time_scale)
	Input.action_press("interact")
	for frame in 90:
		await get_tree().process_frame
		if Engine.time_scale > 2.0: break
	check(is_equal_approx(Engine.time_scale, 3.0), "Holding Confirm hurries it (%.2f)" % Engine.time_scale)
	Input.action_release("interact")
	ComfortSettings.set_value("battle_speed", "faster")
	var frames := 0
	while scene.state == scene.State.RESOLVING and frames < 4000:
		await get_tree().process_frame
		frames += 1
	await get_tree().process_frame
	check(scene.state == scene.State.SELECT_MENU, "The next round opens")
	check(is_equal_approx(Engine.time_scale, 1.0), "Choosing is never hurried (%.2f)" % Engine.time_scale)
	check(menu.current_entry().enabled, "A move still recovering is passed over for one that is ready")
	_act(scene, "interact")
	check(scene.state == scene.State.SELECT_MENU, "A tap too late for the last ring does not choose a move")
	await get_tree().create_timer(0.25).timeout
	scene.runtime.player_units[0].cooldowns.clear()
	scene._open_menu_for_current()
	check(str(menu.current_entry().get("move_id", "")) == chosen, "The menu opens on the move used last")
	_act(scene, "interact")
	check(scene.target_selector.current() == struck, "And on the foe struck last")
	ComfortSettings.set_value("battle_speed", "normal")
	await check_rings(scene)
	scene.queue_free()
	await get_tree().process_frame
	check(is_equal_approx(Engine.time_scale, 1.0), "Leaving a battle leaves the clock alone")
