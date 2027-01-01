extends Node
## Executes real Godot nodes headlessly. This does NOT certify raster appearance.
var failures: Array[String] = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	seed(41)
	await get_tree().process_frame
	check(GameData.load_ok, "GameData failed")
	await check_classes()
	await check_dialogue()
	await check_story_dialogue()
	await check_command_feedback()
	await check_formations()
	await check_enemy_hud()
	await check_world_and_setup()
	await check_quest_tracking()
	await check_battle_flow(false)
	await check_battle_flow(true)
	await check_battle_choreography()
	await check_story_awakening()
	await check_guard_and_spell_beats()
	await check_awakened_form()
	await check_awaken_rider_order()
	print("PRESENTATION_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


func seed_party() -> void:
	GameState.start_new_game("warrior")
	GameState.set_flag("overworld_onboarding_seen")
	GameState.set_flag("battle_onboarding_seen")


func check_classes() -> void:
	var atlas_regions: Array[Rect2] = []
	for class_id in GameState.DEFAULT_CREST_BY_CLASS:
		GameState.start_new_game(class_id)
		var key := "aren/" + str(class_id)
		var record := CharacterPresentation.record_for(key)
		check(record.get("class_id", "") == class_id, "Class resolves to wrong outfit: " + key)
		var region := CharacterPresentation.rect(record.battle_rect)
		check(not atlas_regions.has(region), "Classes share an outfit crop: " + key)
		atlas_regions.append(region)
		check(CharacterPresentation.portrait(key) != null, "Class portrait missing: " + key)
		var parent := Node2D.new()
		add_child(parent)
		var walker := OverworldSprite.new()
		check(walker.attach(parent, key), "Class overworld missing: " + key)
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			walker.set_facing(direction)
			var bounds := Rect2(Vector2.ZERO, walker._sprite.texture.get_size())
			check(bounds.encloses(walker._sprite.region_rect), "Class direction out of atlas: " + key)
		for side in ["player", "enemy"]:
			var unit := BattleUnit.create(GameState.party[0], side, GameData)
			var stage := BattleStage.new()
			parent.add_child(stage)
			var sprite := stage.add_combatant(unit, 1)
			check(sprite._has_sheet and sprite._sprite.flip_h == (side == "enemy"), "Class facing failed: " + key)
		parent.queue_free()
		await get_tree().process_frame


func check_dialogue() -> void:
	var box := DialogueBox.new()
	add_child(box)
	await get_tree().process_frame
	var keys: Array[String] = ["aren/warrior", "elara", "mira"]
	for path in ["res://data/dialogue/greymere.json", "res://data/dialogue/hollow_court.json"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for entries in data.values():
			for entry in entries:
				var key: String = str(entry.get("portrait", ""))
				if not key.is_empty() and not keys.has(key): keys.append(key)
	for key in keys:
		box._apply_portrait(key, "determined")
		await get_tree().process_frame
		check(box._portrait.texture != null, "Missing portrait: " + key)
		check(box._portrait.size == PresentationLayout.PORTRAIT_RECT.size, "Portrait expanded: " + key)
		check(box._text_label.position.x >= box._portrait.position.x + box._portrait.size.x, "Portrait/text collision: " + key)
	var original := "A long sentence about the Hollow Court and its forgotten history. ".repeat(40)
	var font: Font = box._text_label.get_theme_font("font")
	var pages := DialogueBox.paginate(original, font, 8, 180, 28)
	check(pages.size() > 1, "Long dialogue not paginated")
	var reconstructed := " ".join(pages).replace("\n", " ").strip_edges()
	check(reconstructed == original.strip_edges(), "Pagination lost or reordered words")
	for page in pages:
		for line in page.split("\n"):
			check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= 180, "Text exceeds line width")
	box._dialogue_data = {"test": [{"speaker": "An exceptionally long speaker title", "portrait": "elara", "lines": [original, "Final line."]}]}
	box.play("test")
	var advances := 0
	while box.active and advances < 500:
		box._advance()
		advances += 1
	check(not box.active and advances > 2, "Dialogue did not finish after all pages")
	box.queue_free()
	await get_tree().process_frame


func press(event: InputEvent) -> void:
	## A real press and release through Input, as the player makes it.
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	var release := event.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().process_frame


func key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


func pad_event(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


func check_story_dialogue() -> void:
	## Staged story scenes: the reveal, Confirm completing it before advancing,
	## keyboard and controller parity, staging, missing art and long lines.
	seed_party()
	var box := DialogueBox.new()
	add_child(box)
	await get_tree().process_frame
	box.load_file("res://data/dialogue/greymere.json")
	box.play("court_entrance")
	await get_tree().process_frame
	check(box.staged and box._stage.visible, "Story key did not stage")
	check(box._stage.has_figure("elara") and box._stage.has_figure("mira"), "Story cast missing from stage")
	check(box._stage.has_figure(StoryStage.player_key()), "Kai missing from story stage")
	check(box._stage.figure_x(StoryStage.player_key()) < 160.0 and box._stage.figure_x("elara") > 160.0, "Story eyelines not opposed")
	check(box.revealing and box._text_label.visible_characters < box._text_label.get_total_character_count(), "Line did not reveal gradually")
	check(not box._advance_hint.visible, "Continue cue shown before the line finished")
	# Confirm (Z) completes the reveal and stays on the line.
	var at := [box._entry_index, box._line_index, box._page_index]
	await press(key_event(KEY_Z))
	check(not box.revealing and box._text_label.visible_characters == -1, "Confirm did not complete the reveal")
	check([box._entry_index, box._line_index, box._page_index] == at, "First confirm skipped the line")
	check(box._advance_hint.visible, "Continue cue missing after reveal")
	# The next press advances; a controller A press behaves the same.
	await press(pad_event(JOY_BUTTON_A))
	check([box._entry_index, box._line_index, box._page_index] != at and box.revealing, "Second confirm did not advance")
	await press(pad_event(JOY_BUTTON_A))
	check(not box.revealing, "Controller confirm did not complete the reveal")
	# The reveal finishes on its own too.
	await press(key_event(KEY_Z))
	for i in 400:
		if not box.revealing: break
		await get_tree().process_frame
	check(not box.revealing, "Reveal never finished on its own")
	# Walk to Almyra's line: she is lit and forward, the others sink.
	var guard := 0
	while box.active and str(box._entries[box._entry_index].get("portrait", "")) != "elara" and guard < 50:
		box.confirm()
		guard += 1
	await get_tree().create_timer(0.3).timeout
	var almyra: Node2D = box._stage._figures["almyra"]
	var liora: Node2D = box._stage._figures["liora"]
	check((almyra.get_meta("sheet") as Dictionary).has("painting"), "Conversation should use the detailed painting, not the battle sheet")
	check(almyra.modulate.r > 0.95 and liora.modulate.r < 0.7 and almyra.get_index() > liora.get_index(), "Active speaker not emphasised")
	check(box._tab.visible and box._tab_label.text == "WARDEN ALMYRA", "Nameplate missing for the speaker")
	check(is_equal_approx(box._tab.get_rect().get_center().x, box._stage.figure_x("almyra")), "Nameplate not aligned with the speaking figure")
	check(not box._portrait.visible, "Staged speaker also shown as a small portrait")
	check(box._stage.get_index() < box._panel.get_index() and box._stage.get_index() < box._tab.get_index(), "Story figures drawn over the panel")
	for holder in box._stage._figures.values():
		check((holder as Node2D).z_index == 0 and not (holder as Node2D).z_as_relative == false, "Story figure escapes the layer order")
	guard = 0
	while box.active and guard < 200:
		box.confirm()
		guard += 1
	check(not box.active and not box._stage.visible and not box._tab.visible, "Story scene did not close cleanly")
	# Incidental chat keeps the compact box.
	box.play("toby_flavor")
	await get_tree().process_frame
	check(box.staged and box._stage.has_figure("joey"), "Everyday talk should show a painted speaker")
	while box.active:
		box.confirm()
	box.play("stranger_flavor")   # narration, with no one to stand up
	await get_tree().process_frame
	check(not box.staged and not box._stage.visible and box._panel.size == PresentationLayout.DIALOGUE_RECT.size, "Incidental dialogue was staged")
	while box.active:
		box.confirm()
	# A staged scene with a speaker who has no large art, and a long line.
	var long_line := "The seal on the Hollow Court was laid by hands older than any banner in Greymere, and it has held. ".repeat(6)
	box._dialogue_data["staged_test"] = [{"staging": "scene", "speaker": "Clerk", "portrait": "townsfolk/elder_woman", "lines": [long_line]}]
	box.play("staged_test")
	await get_tree().process_frame
	check(box.staged and not box._stage.has_figure("townsfolk/elder_woman"), "Speaker without art got a figure")
	check(box._portrait.visible, "Speaker without large art lost their portrait")
	check(box._pages.size() > 1, "Long staged line not paginated")
	var font: Font = box._text_label.get_theme_font("font")
	var rows := 0
	for page in box._pages:
		rows = maxi(rows, page.split("\n").size())
	var line_height := font.get_height(DialogueBox.STORY_FONT_SIZE) + PresentationLayout.DIALOGUE_LINE_GAP
	check(rows * line_height <= DialogueBox.STORY_TEXT_RECT.size.y + PresentationLayout.DIALOGUE_LINE_GAP, "Staged page overflows the panel")
	var reconstructed := " ".join(box._pages).replace("\n", " ").strip_edges()
	check(reconstructed == long_line.strip_edges(), "Staged pagination lost words")
	while box.active:
		box.confirm()
	box.queue_free()
	await get_tree().process_frame


func check_command_feedback() -> void:
	## Unavailable battle commands can be focused, say why, and refuse.
	seed_party()
	var unit := BattleUnit.create(GameState.party[0], "player", GameData)
	var resting: Dictionary = unit.moves[1]
	unit.cooldowns[unit.move_id_of(resting)] = 2
	var menu := ActionMenu.new()
	add_child(menu)
	menu.build_for(unit)
	check(menu.current_entry().enabled, "Command menu opened on an unavailable move")
	var guard := 0
	while menu.current_entry().move != resting and guard < 10:
		menu.move_cursor(1)
		guard += 1
	check(menu.current_entry().move == resting and not menu.current_entry().enabled, "Cursor cannot focus an unavailable move")
	check("ready in 2 rounds" in str(menu.current_entry().description), "Unavailable move gives no reason")
	var rest := menu.position.x
	menu.refuse()
	menu.refuse()
	await get_tree().create_timer(0.3).timeout
	check(is_equal_approx(menu.position.x, rest), "Refusal shake left the menu displaced")
	menu.queue_free()
	# Hint caps follow the device the player last used.
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_B
	await press(pad)
	check(InputDevice.cap("interact") == "A" and InputDevice.cap("cancel") == "B", "Hints did not switch to controller")
	await press(key_event(KEY_X))
	check(InputDevice.cap("interact") == "Z" and InputDevice.cap("cancel") == "X", "Hints did not switch back to keys")
	var bar := HintBar.create(self, Rect2(0, 0, 320, 12), [["move_v", "Choose"], ["interact", "Confirm"], ["cancel", "Back"]])
	check(bar.content_width() > 40.0 and bar.content_width() < 320.0, "Hint bar does not fit the canvas")
	bar.queue_free()
	await get_tree().process_frame


func check_formations() -> void:
	seed_party()
	for encounter_id in GameData.datasets.encounters:
		var runtime := EncounterRuntime.start(encounter_id, GameData, GameState)
		var stage := BattleStage.new()
		add_child(stage)
		for unit in runtime.all_units():
			if unit.sprite_key().is_empty():
				# Later data-only encounters lack art assignments. Report the coverage
				# gap explicitly; do not substitute an unrelated combatant or certify it.
				print("ART_COVERAGE_GAP: %s / %s" % [encounter_id, unit.display_name])
				continue
			var count := runtime.player_units.size() if unit.team == "player" else runtime.enemy_units.size()
			for row in ["front", "back"]:
				unit.position = row
				var sprite := stage.add_combatant(unit, count)
				check(sprite._has_sheet, "Missing sprite " + unit.sprite_key())
				if not sprite._has_sheet:
					continue
				check(sprite._sprite.flip_h == (unit.team == "enemy"), "Wrong facing " + unit.sprite_key())
				var anchor := PresentationLayout.mirrored_anchor(sprite._anchor, sprite._frame_w, sprite._sprite.flip_h)
				check((sprite._sprite.position + anchor * sprite._display_scale).length() < 0.01, "Foot anchor drift")
				check(sprite.position.y < PresentationLayout.BATTLE_HEIGHT - 8, "Combatant enters HUD")
				# One formation for every fight: no fighter and no place moves it.
				check(sprite.home_position == BattleStage.spot(unit, count), "%s stands off the formation in %s" % [unit.sprite_key(), encounter_id])
				check(sprite.home_position.y == (PresentationLayout.FRONT_Y if row == "front" or count == 1 else PresentationLayout.BACK_Y), "%s is off the ground line in %s" % [unit.sprite_key(), encounter_id])
				check(sprite.position.x < PresentationLayout.BATTLE_LANE_SPLIT if unit.team == "player" else sprite.position.x >= PresentationLayout.BATTLE_LANE_SPLIT, "Team crosses its battle lane")
				check(sprite.position.x < PresentationLayout.BATTLE_MENU_LEFT, "Combatant anchor enters the command lane")
		stage.queue_free()
		await get_tree().process_frame


func check_enemy_hud() -> void:
	seed_party()
	var builds: Array = GameData.get_encounter("hollow_court_battle").enemy_party
	for sizes in [[1,1],[2,2],[3,1],[3,3]]:
		var hud := BattleHud.new()
		add_child(hud)
		await get_tree().process_frame
		var players: Array = []
		var enemies: Array = []
		for i in sizes[0]:
			var player := BattleUnit.create(GameState.party[i], "player", GameData)
			player.slot_index = i
			players.append(player)
		for i in sizes[1]:
			var enemy := BattleUnit.create(builds[i], "enemy", GameData)
			enemy.slot_index = i
			enemies.append(enemy)
		hud.build_turn_rail(players + enemies)
		check(hud._tokens.size() == players.size() + enemies.size(), "Turn rail count %s" % str(sizes))
		hud.highlight_unit(players[0])
		var placed: Array = hud._tokens.values()
		placed.sort_custom(func(a, b): return a.position.x < b.position.x)
		var prior_end := 0.0
		for token in placed:
			check(token.position.x >= prior_end and token.position.x + token.size.x <= 236, "Turn tokens overlap or reach the title box")
			prior_end = token.position.x + token.size.x
		check(hud._tokens[players[0]].lead, "Commanded Duelist leads the rail")
		for enemy in enemies:
			check(hud._tokens[enemy].unit == enemy, "Turn token must read authoritative unit")
		enemies[0].take_damage(5)
		hud.refresh_rows()
		hud.highlight_enemy(enemies[0])
		check(hud._tokens[enemies[0]].selected, "Selected enemy token")
		check(hud._rows[enemies[0]].highlighted and hud._rows[players[0]].highlighted,
			"Target and acting ally are both identified on the deck")
		var card_end := 0.0
		for unit in players + enemies:
			var card: UnitStatusPanel = hud._rows[unit]
			check(card.unit == unit, "HP card must read authoritative unit")
			check(card.position.x >= card_end and card.position.x + card.size.x <= BattleHud.CARD_AREA.size.x,
				"HP cards fit inside the deck for %s" % str(sizes))
			card_end = card.position.x + card.size.x
		var existing_row: UnitStatusPanel = hud._rows[enemies[0]]
		var summon := BattleUnit.create(builds[0], "enemy", GameData)
		hud.build_turn_rail(players + enemies + [summon])
		check(hud._rows.has(summon) and hud._rows[enemies[0]] == existing_row,
			"Summons enter the deck without replacing existing cards")
		hud.queue_free()
		await get_tree().process_frame


func check_world_and_setup() -> void:
	seed_party()
	var world: Node = load("res://scenes/overworld/greymere.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame
	check(world._player._has_sheet, "Overworld hero missing")
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		world._player._sprite.set_facing(direction)
		check(world._player._sprite._sprite.region_rect.size == Vector2(world._player._sprite.frame_width, world._player._sprite.frame_height), "Overworld crop invalid")
	world._play_dialogue("kassian_flavor")
	check(world._camera.offset.y > 0, "Dialogue camera safe area not applied")
	# A quest update during a conversation waits for the HUD, then shows and chimes.
	GameState.quest_updated.emit("smoke_quest", "Smoke quest updated")
	await get_tree().process_frame
	check(world._hud._notice.modulate.a < 0.1, "Quest notice shown behind the dialogue")
	while world._dialogue.active: world._dialogue._advance()
	check(world._camera.offset == Vector2.ZERO, "Dialogue camera not restored")
	for i in 3: await get_tree().process_frame
	check(world._hud._notice.modulate.a > 0.9 and world._hud._notice_label.text == "Smoke quest updated", "Quest notice not shown after the dialogue")
	var notice_label: Label = world._hud._notice_label
	var font_height := notice_label.get_theme_font("font").get_height(notice_label.get_theme_font_size("font_size"))
	check(notice_label.size.y >= font_height, "Quest notice text has no room to draw")
	# Creature moves play their own sounds (moves.yaml sfx); each must load.
	var named := 0
	for move in GameData.datasets.get("moves", {}).values():
		if str(move.get("sfx", "")) == "":
			continue
		named += 1
		var paths := AudioRouter.variants("battle", str(move.sfx))
		check(not paths.is_empty() and load(str(paths[0])) is AudioStream, "No sound for %s (%s)" % [move.id, move.sfx])
	check(named >= 16, "Creature moves lost their sounds")
	world.queue_free()
	await get_tree().process_frame
	var setup: Node = load("res://scenes/ui/party_setup.tscn").instantiate()
	add_child(setup)
	await get_tree().process_frame
	for i in GameState.party.size():
		setup._cursor = i
		setup._refresh()
		await get_tree().process_frame
		check(setup._portrait.size == Vector2(34, 40), "Party portrait expanded")
	setup.queue_free()
	await get_tree().process_frame


func check_battle_flow(force_defeat: bool) -> void:
	seed_party()
	seed(41)
	var scene: Node = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	while scene.dialogue.active: scene.dialogue._advance()
	var input := InputEventAction.new()
	input.pressed = true
	input.action = "interact"
	scene.hud.action_menu.move_cursor(1)
	scene._unhandled_input(input)
	check(scene.state == scene.State.SELECT_TARGET, "Second command enters targeting")
	check(scene.hud._chrome.hints.items[0][1] == "Target", "Target cycling hint")
	input.action = "cancel"
	scene._unhandled_input(input)
	check(scene.state == scene.State.SELECT_MENU and scene.hud.action_menu.cursor == 1, "Back keeps the compared move")
	scene.hud.action_menu.move_cursor(-1)
	# Test-only health fixtures make both result screens deterministic while
	# attacks, targeting, AI and damage still run through the actual runtime.
	if force_defeat:
		for unit in scene.runtime.player_units: unit.hp = 1
	else:
		for unit in scene.runtime.enemy_units: unit.hp = 1
	Engine.time_scale = 50
	var steps := 0
	while scene.state != scene.State.RESULT and steps < 20000:
		if scene.state == scene.State.SELECT_MENU:
			if force_defeat: scene.hud.action_menu.cursor = scene.hud.action_menu.entries.size() - 1
		if scene.state in [scene.State.SELECT_MENU, scene.State.SELECT_TARGET, scene.State.PREVIEW]:
			var event := InputEventAction.new()
			event.action = "interact"
			event.pressed = true
			scene._unhandled_input(event)
		await get_tree().process_frame
		steps += 1
	check(scene.state == scene.State.RESULT, "Battle did not reach result")
	print("BATTLE_SMOKE_RESULT: force_defeat=%s victory=%s defeat=%s" % [force_defeat, scene.runtime.victory(), scene.runtime.defeat()])
	check(scene.runtime.defeat() if force_defeat else scene.runtime.victory(), "Unexpected battle result")
	if not force_defeat:
		var poses: Array = scene.runtime.player_units.filter(func(u): return u.is_alive() and scene.sprites[u].has_frames("victory"))
		check(not poses.is_empty() and poses.all(func(u): return scene.sprites[u]._state == "victory"), "The party holds its victory pose")
	while scene.result_presentation == null and steps < 21000:
		await get_tree().process_frame
		steps += 1
	check(scene.result_presentation != null, "Result presentation missing")
	if force_defeat and scene.result_presentation != null:
		var result: ResultPresentation = scene.result_presentation
		check(result._choice_labels.size() == 2, "Defeat retry choices missing")
		if result._choice_labels.size() == 2:
			var first := result._choice_labels[0].get_rect()
			var second := result._choice_labels[1].get_rect()
			check(first.end.y < second.position.y, "Defeat retry choices overlap")
			await press(pad_event(JOY_BUTTON_DPAD_DOWN))
			check(result._selection.position.y == second.position.y, "Defeat focus did not move to Give up")
	Engine.time_scale = 1
	scene.queue_free()
	await get_tree().process_frame


func check_quest_tracking() -> void:
	var map_logic := preload("res://scripts/ui/menu/quest_map.gd")
	GameState.start_story()
	var menu := PauseMenu.new()
	add_child(menu)
	menu.open()
	check(menu._landing.visible and not menu._page.visible, "The field menu should open on its landing")
	menu.tab = menu.tabs.find("Inventory")
	await press(pad_event(JOY_BUTTON_A))
	check(menu.paged and menu.in_content and menu._page.visible and not menu._landing.visible, "Confirm should open the chosen page")
	await press(pad_event(JOY_BUTTON_B))
	check(menu.visible and not menu.paged and menu._landing.visible, "Back should return to the landing")
	menu.select_tab("Journal")
	menu.in_content = true
	menu._content_input(0, 0, true)
	var quest: Dictionary = menu._map_quest()
	check(quest.get("id") == "main_greymere_day" and GameState.tracked_quest_id == quest.get("id"),
		"Journal should track the selected main quest")
	check(map_logic.local_waypoint(map_logic.destination(quest)) == Vector2i(10, 12),
		"Map should mark the door from Kai's house to Greymere")
	GameState.set_flag("goats_rounded")
	check(map_logic.destination(quest) == ["greymere", 20, 26],
		"Tracked destination should follow the next incomplete objective")
	var saved := GameState.to_save_dict().duplicate(true)
	GameState.start_story()
	GameState.from_save_dict(saved)
	check(GameState.tracked_quest_id == quest.id, "Quest tracking should survive a save round trip")
	var side: Dictionary = GameData.datasets.quests.side_lena_herbs
	GameState.set_flag(str(side.start_flag))
	menu._content_input(0, 1, false)
	check(menu._journal_entries().any(func(entry: Dictionary) -> bool: return entry.id == side.id),
		"Side filter should reveal an accepted side quest")
	for step: Dictionary in side.steps:
		GameState.set_flag(str(step.flag))
	menu._content_input(0, 1, false)
	check(menu._journal_entries().any(func(entry: Dictionary) -> bool: return entry.id == side.id),
		"Completed side quests should move to the Completed filter")
	menu.select_tab("Map")
	menu.in_content = true
	# The map lists every quest under way; choosing one has the HUD follow it.
	var crates: Dictionary = GameData.datasets.quests.side_gell_crates
	GameState.tracked_quest_id = ""
	GameState.set_flag(str(crates.start_flag))
	menu._map.open()
	check(menu._map.looked_at().get("id") == "main_greymere_day" and map_logic.followable().size() == 2, "The map opens on the quest being followed")
	menu._content_input(1, 0, false)
	check(menu._map.looked_at().id == crates.id and GameState.tracked_quest_id == "", "Looking at a quest does not yet follow it")
	menu._content_input(0, 1, false)
	check(menu._map.away, "Map should switch to the objective area")
	menu._content_input(0, 0, true)
	check(map_logic.followed_quest() == crates, "Confirm follows an errand from the map")
	menu._refresh()
	await get_tree().process_frame
	var hud := WorldHud.new()
	add_child(hud)
	check(map_logic.hue(crates) == hud._map_hue and hud._objective.text == str(crates.steps[0].text), "The HUD and minimap follow the errand")
	hud.follow_next(1)
	check(map_logic.followed_quest().id == "main_greymere_day" and hud._quest_name.visible, "The next one is the story again, and the HUD names it")
	hud.follow_next(-1)
	GameState.set_flag("spar_done" if GameState.has_flag("goats_rounded") else "goats_rounded")
	hud.queue_free()
	GameState.tracked_quest_id = ""
	for quest_id in GameData.datasets.quests:
		for step: Dictionary in GameData.datasets.quests[quest_id].steps:
			check(map_logic.DESTINATIONS.get(quest_id, {}).has(step.id) or step.id in ["duchess"], "%s / %s has no place on the map" % [quest_id, step.id])
	await get_tree().process_frame
	menu.queue_free()
	await get_tree().process_frame


func check_battle_choreography() -> void:
	seed_party()
	GameState.pending_encounter = "court_sealed_choir"
	var scene: Node = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	var presentation: BattlePresentation = scene.presentation
	var boss: BattleUnit = scene.runtime.enemy_units[0]
	var hero: BattleUnit = scene.runtime.player_units[0]
	var source: DuelistSprite = scene.sprites[hero]
	var target: DuelistSprite = scene.sprites[boss]
	var slash := GameData.get_move("power_slash")
	var style := presentation._attack_style(hero, slash, "physical")
	var motion := presentation._strike_motion(source, target, style, false)
	check(style == "cleave" and (target.home_position - source.home_position - motion).length() < 30.0,
		"Warrior strike must reach weapon distance before impact")
	var pilot_moves := {
		"warrior": "armor_break", "guardian": "shield_bash", "assassin": "lethal_edge",
		"mage": "arcane_bolt", "sorcerer": "voidfire", "neutral": "wild_card",
	}
	for kit: String in pilot_moves:
		var move_id: String = pilot_moves[kit]
		var sheet := "res://assets/battle/cast/kai_%s.png" % kit
		var state: Dictionary = VisualAsset.sidecar_for(sheet).get("states", {}).get(move_id, {})
		check(not state.is_empty() and int(state.get("contact", -1)) < int(state.get("count", 0)),
			"Missing contact pose for %s" % move_id)
		check(AudioRouter.has_cue("battle", "impact_" + move_id), "Missing pilot cue for %s" % move_id)
	check(source.attack_state_for("armor_break") == "armor_break", "Warrior move should select authored take")
	check(source.attack_state_for("power_slash") == "attack", "Other moves should use the class attack")
	var armor_break := GameData.get_move("armor_break")
	var strike := {"kind": "move", "actor": hero, "target": boss, "move": armor_break}
	await presentation.play_events(strike, scene.resolver.execute(strike))
	var move := GameData.get_move("choir_requiem")
	var action := {"kind": "windup", "actor": boss, "target": hero, "move": move}
	await presentation.play_events(action, scene.resolver.execute(action))
	action.kind = "move"
	action.release = true
	scene.runtime.round_number += 1
	var events: Array = scene.resolver.execute(action)
	var hits := events.filter(func(event: Dictionary) -> bool: return event.type == "damage")
	check(hits.size() == scene.runtime.player_units.size(), "Requiem should resolve against the whole party")
	await presentation.play_events(action, events)
	await get_tree().create_timer(0.45).timeout
	check((scene.stage.get_parent() as Node2D).transform.is_equal_approx(Transform2D.IDENTITY),
		"Battle camera should restore neutral framing after Requiem")
	for sprite: DuelistSprite in scene.sprites.values():
		check(sprite.position.is_equal_approx(sprite.home_position),
			"Combatant drifted away from their formation mark")
	scene.queue_free()
	await get_tree().process_frame


func check_story_awakening() -> void:
	## The Crest is chosen before the Choir: Kai enters it with the gauge
	## charged (encounter start_resonance), carries his class's Resonance Art,
	## Awakens to make it free, and each Art does its job in the real scene.
	for class_id in ["warrior", "guardian", "mage", "sorcerer", "neutral", "assassin"]:
		GameState.start_story()
		GameState.set_flag("battle_onboarding_seen")
		GameState.stabilise_class(class_id)
		GameState.pending_encounter = "court_sealed_choir"
		var scene = load("res://scenes/battle/party_battle.tscn").instantiate()
		add_child(scene)
		await get_tree().process_frame
		var kai: BattleUnit = scene.runtime.player_units[0]
		var enemy: BattleUnit = scene.runtime.enemy_units[0]
		var resolver: BattleResolver = scene.resolver
		var art: Dictionary = {}
		for move in kai.moves:
			if str(move.get("slot", "")) == "art": art = move
		check(not art.is_empty() and str(art.id) == str(GameData.get_class_record(class_id).art_move), "Kai carries his class's Resonance Art: " + class_id)
		check(kai.is_move_available(art) and not kai.awakening_ready(), "The Choir starts with enough gauge for the Art (Awaken needs it full): " + class_id)
		kai.awaken()   # each Crest's own condition is met mid-fight; force it here
		check(kai.awakening_active() and kai.is_move_available(art), "Awakening makes the Art free: " + class_id)
		resolver.dice = BattleDice.replay([0, 0, 0, 0])
		kai.hp -= 30
		if class_id == "assassin":
			enemy.apply_status("exposed", 2)
		var hp := kai.hp
		var enemy_hp := enemy.hp
		var action := {"kind": "move", "actor": kai, "target": enemy, "move": art}
		var events := resolver.execute(action)
		await scene.presentation.play_events(action, events)
		match class_id:
			"guardian":
				check(kai.has_status("deflecting"), "Aegis Rebuke deflects")
				var strike: Dictionary = GameData.get_move("power_slash")
				var reduced := resolver.damage_base(enemy, kai, strike)
				kai.statuses = kai.statuses.filter(func(s): return s.name != "deflecting")
				check(reduced < resolver.damage_base(enemy, kai, strike), "Deflecting reduces forecast damage")
			"mage":
				check(kai.hp == hp and enemy.hp < enemy_hp and enemy.has_status("scorched"), "Fireball damages and Scorches")
			"assassin":
				check(kai.hp > hp and enemy.hp < enemy_hp, "Siphon Edge drains an Exposed enemy")
			"neutral":
				check(kai.has_status("evasive"), "Wayfarer's Bow makes Kai Evasive")
			_:
				check(enemy.hp < enemy_hp, "The Art deals damage: " + class_id)
		scene.queue_free()
		await get_tree().process_frame


func check_guard_and_spell_beats() -> void:
	## Regression for the Brace "blue box" (a placeholder draw_rect that
	## authored sheets still drew beside the body) and for spell beats that
	## left trails behind: Brace is a silhouette rim that lights, holds,
	## flashes on a guarded hit and clears on expiry and on defeat; spell
	## and telegraph nodes never outlive their beat.
	seed_party()
	GameState.pending_encounter = "greymere_spar_danfor"
	var scene: Node = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	while scene.dialogue.active: scene.dialogue._advance()
	var presentation: BattlePresentation = scene.presentation
	var hero: BattleUnit = scene.runtime.player_units[0]
	var foe: BattleUnit = scene.runtime.enemy_units[0]
	var guard: DuelistSprite = scene.sprites[hero]
	check(guard.has_rim(), "Authored battle art must carry the silhouette rim material")
	check(guard.has_frames("brace"), "Kai's sheet should carry the authored Brace pose")
	var brace := {"kind": "brace", "actor": hero, "move": {}, "target": null}
	await presentation.play_events(brace, scene.resolver.execute(brace))
	await get_tree().create_timer(0.4).timeout
	check(hero.is_braced() and guard.rim_kind() == "guard" and guard.rim_strength > 0.2, "Brace should hold a lit guard rim")
	var nodes_before: int = scene.stage.get_child_count()
	var strike := {"kind": "move", "actor": foe, "target": hero, "move": foe.moves[0]}
	await presentation.play_events(strike, scene.resolver.execute(strike))
	await get_tree().create_timer(0.5).timeout
	check(guard.rim_kind() == "guard", "A guarded hit keeps the guard until Brace lapses")
	hero.braced_rounds = 0
	guard.refresh()
	await get_tree().create_timer(0.35).timeout
	check(guard.rim_kind() == "" and guard.rim_strength < 0.05, "The guard rim must clear when Brace expires")
	check(guard._sprite_pivot.scale.is_equal_approx(Vector2.ONE), "The held crouch must release with Brace")
	hero.brace()
	guard.refresh()
	await get_tree().create_timer(0.3).timeout
	hero.hp = 0
	guard.play("defeat")
	await get_tree().create_timer(0.35).timeout
	check(guard.rim_strength < 0.05, "Defeat must clear the guard rim")
	hero.hp = hero.max_hp
	# A spell's gather, release and projectile leave nothing behind.
	var mage_move := {"id": "arcane_bolt", "name": "Arcane Bolt", "move_type": "magical", "slot": "signature",
		"power": 10, "accuracy": 1.0, "target_rule": "enemy", "tags": [], "animation_key": "bolt"}
	presentation._spell_beats(hero, guard, scene.sprites[foe], [foe] as Array[BattleUnit], mage_move, "signature", 0.3, false)
	await get_tree().create_timer(1.2).timeout
	check(scene.stage.get_child_count() <= nodes_before, "Spell beats must free every node they create")
	# A telegraph's reticles last exactly as long as the threat.
	foe.pending = {"move": foe.moves[0], "target": hero, "due_round": 99, "delayed": false}
	presentation._mark_threats(foe)
	check(presentation._threats.has(foe) and presentation._threats[foe].size() == 1, "A wind-up marks its target")
	foe.pending = {}
	presentation.sync_threats()
	check(not presentation._threats.has(foe), "Released telegraphs clear their reticles")
	scene.queue_free()
	await get_tree().process_frame




func check_awakened_form() -> void:
	## The Awakened form is a sheet of its own: it goes on with the
	## transformation, keeps to its own clips, stages its spells across the
	## field, and comes off when the awakening ends.
	var preset := GraphicsSettings._preset
	GraphicsSettings._preset = "medium"
	GameState.start_new_game("sorcerer")
	GameState.set_flag("battle_onboarding_seen")
	GameState.pending_encounter = "civara_assessment_sorcerer"
	var scene: Node = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	while scene.dialogue.active: scene.dialogue._advance()
	var hero: BattleUnit = scene.runtime.player_units[0]
	var target: BattleUnit = scene.runtime.enemy_units[0]
	var sprite: DuelistSprite = scene.sprites[hero]
	var presentation: BattlePresentation = scene.presentation
	var flame := GameData.get_move("flame")
	var void_chain := GameData.get_move("void_chain")
	var impact := [{"type": "damage", "target": target}]
	check(not sprite.is_awakened_form(), "Nobody opens a battle in the Awakened form")
	presentation._play_strike(hero, target, flame, "magic", "basic", impact)
	for frame in 60:
		await get_tree().process_frame
		if sprite._state == "attack":
			break
	check(sprite._state == "attack" and sprite._attack_state == "maelstrom" and sprite._sprite.texture == sprite._base_texture, "Normal Flame must draw the Maelstrom clip of the ordinary form")
	await get_tree().create_timer(0.65).timeout
	hero.awaken()
	sprite.play("awaken")
	check(sprite.is_awakened_form() and sprite._sprite.texture == sprite._awake_texture, "The transformation must put on the Awakened sheet")
	check(sprite.clip_contact("awaken") > 0.5, "The transformation must name the frame where the light breaks")
	check(sprite.attack_state_for("flame") == "void_chain", "A Flame armed with Awaken must play the awakened basic")
	check(sprite.attack_state_for("voidfire") == "event_horizon", "An ordinary gambit must keep to the Awakened sheet")
	sprite.play("idle")
	var nodes_before: int = scene.stage.get_child_count()
	await presentation._play_strike(hero, target, void_chain, "magic", "basic", impact)
	var clip: Dictionary = sprite.state_frames("void_chain")
	check(sprite._attack_state == "void_chain" and sprite._sprite.texture == sprite._awake_texture, "Void Chain must draw its own Awakened clip")
	check(absi(sprite._frame - int(clip.contact)) <= 1, "Void Chain's contact frame must meet the blow")
	check(scene.stage.get_child_count() > nodes_before, "Void Chain must reach across the field")
	await get_tree().create_timer(1.2).timeout
	check(sprite._state == "idle" and sprite._sprite.texture == sprite._awake_texture, "An awakened fighter must rest in the Awakened form")
	check(scene.stage.get_child_count() <= nodes_before, "Awakened effects must clean up after themselves")
	hero.awakening_rounds_left = 0
	sprite.refresh()
	check(not sprite.is_awakened_form() and sprite._sprite.texture == sprite._base_texture, "Expired awakening must restore the ordinary form")
	check(sprite.attack_state_for("flame") == "maelstrom", "Expired awakening must restore the ordinary moves")
	GraphicsSettings._preset = preset
	scene.queue_free()
	await get_tree().process_frame


func check_awaken_rider_order() -> void:
	## Awaken armed alongside a Crest Art: the transformation plays first,
	## then the Art's strike plays exactly once.
	seed_party()
	GameState.pending_encounter = "civara_assessment_warrior"
	var scene: Node = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	while scene.dialogue.active: scene.dialogue._advance()
	scene.resolver.dice = BattleDice.seeded(5)
	var hero: BattleUnit = scene.runtime.player_units[0]
	var target: BattleUnit = scene.runtime.enemy_units[0]
	var sprite: DuelistSprite = scene.sprites[hero]
	var art: Dictionary = {}
	for command: Dictionary in hero.command_moves():
		if command.get("slot") == "art":
			art = command
	hero.resonance = hero.awakening_requirement()
	var action := {"kind": "move", "actor": hero, "move": art, "target": target, "awaken": true}
	var events: Array = scene.resolver.execute(action)
	check(events.size() > 2 and BattlePresentation._opens_awakening(events, events[0]), "Awaken armed with a move must open with its own action_start")
	check(not BattlePresentation._opens_awakening(events, events.filter(func(e: Dictionary) -> bool: return e.type == "action_start").back()), "The move's own action_start must still play its strike")
	var states: Array[String] = []
	var done := [false]
	var play := func() -> void:
		await scene.presentation.play_events(action, events)
		done[0] = true
	play.call()
	for frame in 900:
		if done[0]:
			break
		if states.is_empty() or states.back() != sprite._state:
			states.append(sprite._state)
		await get_tree().process_frame
	check(done[0], "Awaken with an Art must finish presenting")
	check(states.has("awaken") and states.has("attack") and states.find("awaken") < states.find("attack"), "The transformation must play before the Art's strike: %s" % [states])
	check(states.count("attack") == 1, "The Art's strike must play once when Awaken rides on it: %s" % [states])
	scene.queue_free()
	await get_tree().process_frame
