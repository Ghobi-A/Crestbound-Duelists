extends Node2D
## Variable-size party battle scene (1v1 / 2v2 / 3v3 / asymmetric).
##
## Round loop: the player selects one action per living party member
## (Basic / Signature / Gambit / Brace, then a target for offensive
## moves), reviews the round plan, confirms — then all committed
## player and enemy actions resolve by initiative (Brace first, then
## probabilistic speed). Cooldowns, statuses and Crest state tick at
## round end. No grid, no movement phase: positioning is decided
## before battle (front/back) and expressed through combat rules.

const OVERWORLD_SCENE := "res://scenes/overworld/greymere.tscn"
const BOOT_SCENE := "res://scenes/boot/boot.tscn"
const QUICK_BATTLE_SCENE := "res://scenes/ui/quick_battle.tscn"
const BATTLE_SCENE := "res://scenes/battle/party_battle.tscn"

## Where the floating party cards begin (battle_hud.gd); combatants stand
## above it. The background itself covers the whole canvas.
const BACKGROUND_HEIGHT := PresentationLayout.BATTLE_HEIGHT

## Formation staging. Two clear halves rather than a shared diagonal, so
## the sides read as opposing at a glance; front/back use one shared
## depth convention for both teams — front is always closer to the
## camera (larger Y) — so the read is consistent instead of mirrored.
const FRONT_Y := PresentationLayout.FRONT_Y
const BACK_Y := PresentationLayout.BACK_Y
const ONBOARDING_FLAG := "battle_onboarding_seen"
const ONBOARDING_TITLE := "BATTLE BASICS"
const ONBOARDING_BODY := "Choose each Duelist's action and target.\nBrace acts first and reduces incoming damage.\nBuild Resonance to awaken your Crest.\nAs a ring closes, press Confirm: hit harder, or soften a blow."

const HURRY_AFTER := 0.5    # seconds Confirm is held before a round speeds up
const HURRY_RATE := 3.0
const LATE_TAP := 0.2         # a tap meant for the last ring does not choose the next move

enum State { INTRO, SELECT_MENU, SELECT_TARGET, PREVIEW, RESOLVING, RESULT }

var playtest_log := PackedStringArray()
var prior_speed := 1.0
var playtest_panel: Label
var playtest_counts := {}
var runtime: EncounterRuntime
var resolver: BattleResolver
var hud: BattleHud
var dialogue: DialogueBox
var target_selector := TargetSelector.new()

var state: State = State.INTRO
var sprites: Dictionary = {}      # BattleUnit -> DuelistSprite
var selection_order: Array = []   # living player units, selection sequence
var selection_index := 0
var planned_actions: Array = []
var pending_move: Dictionary = {}
var awaken_armed := false   # the unit being commanded Awakens with its action
var pending_item := ""          # item chosen from the bag, awaiting a target
var menu_mode := "commands"     # "commands" | "items"
var last_used: Dictionary = {}  # BattleUnit -> {move_id, target}: where its menu opens next
var _pace := 1.0                # what this battle multiplies the clock by just now
var _hurry_held := 0.0
var _hurry_armed := false  # Confirm has been let go since the round began
var stage: Node2D                 # background + unit sprites (shakeable)
var onboarding: OnboardingPanel
var presentation: BattlePresentation
var result_presentation: ResultPresentation
var mark_sheet: MarkSheet
var _rejected_revealed := false
var _epilogue_played := false   # an encounter's `epilogue_dialogue` runs once, before the result
var _deaf := 0.0                # seconds left of LATE_TAP
var marks := BattleMarks.new()  # what an examiner notes down (an encounter's `assessment`)


func _ready() -> void:
	runtime = EncounterRuntime.start(GameState.pending_encounter, GameData, GameState)
	if GameState.debug_full_resonance:
		# Playtest debug menu: the party opens with a full gauge (this battle only).
		GameState.debug_full_resonance = false
		for unit in runtime.player_units:
			if not unit.crest_record.is_empty():
				unit.resonance = 100
	GameState.snapshot_for_retry()
	prior_speed = Engine.time_scale
	if GameState.temporary_playtest:
		var options := GameState.playtest_options
		var kai: BattleUnit = runtime.player_units[0]
		if options.has("hp"):
			kai.hp = maxi(1, roundi(kai.max_hp * float(options.hp) / 100.0))
		if options.has("gauge"):
			kai.resonance = int(options.gauge)
		if options.get("awakening") == "spent":
			kai.awakened = true
		Engine.time_scale = float(options.get("speed", 1))
		var seed_value := int(options.get("seed", 0))
		playtest_log.append("Encounter %s | seed %d" % [GameState.pending_encounter, seed_value])
		resolver = BattleResolver.new(runtime, GameData, BattleDice.seeded(seed_value))
	else:
		resolver = BattleResolver.new(runtime, GameData)
	var framing := Node2D.new()
	add_child(framing)
	stage = BattleStage.new()
	framing.add_child(stage)
	_stage_background()
	if GameState.pending_encounter == "the_rejected":
		(stage as BattleStage).distort_background()
	_stage_units()
	_build_hud()
	presentation = BattlePresentation.new()
	add_child(presentation)
	presentation.configure(stage, hud, sprites)
	presentation.summoned.connect(_on_summoned)
	if bool(runtime.encounter.get("hidden", false)) and GraphicsSettings.lighting():
		var foes: Array = []
		for unit in sprites:
			if unit.team == "enemy": foes.append(sprites[unit])
		AnomalyGlitch.attach(self, foes, hud)
	# Bosses name their own theme; one not delivered yet plays its fallback
	# (AudioRouter.MUSIC_FALLBACK). The map's track resumes afterwards.
	AudioRouter.remember_music()
	var location := str(runtime.encounter.get("location", ""))
	var default_music := "danfor_spar" if location in ["greymere", "route_01"] else "battle"
	AudioRouter.play_music(str(runtime.encounter.get("music", default_music)), 0.5)
	AudioRouter.stop_ambience()
	_build_dialogue()
	_build_onboarding()
	_show_objective()
	hud.set_title(str(runtime.encounter.get("name", "Battle")).trim_prefix("The "))
	hud.set_phase("ROUND %d" % runtime.round_number)
	hud.set_footer_note(str(runtime.encounter.get("battlefield_effect", {}).get("name", "")))
	if onboarding.active:
		return
	_start_intro()


func _build_onboarding() -> void:
	onboarding = OnboardingPanel.new()
	add_child(onboarding)
	if GameState.has_flag(ONBOARDING_FLAG):
		return
	onboarding.dismissed.connect(_on_onboarding_dismissed)
	onboarding.show_panel(ONBOARDING_TITLE, ONBOARDING_BODY)


func _on_onboarding_dismissed() -> void:
	GameState.set_flag(ONBOARDING_FLAG)
	_start_intro()


func _start_intro() -> void:
	if GameState.pending_encounter == "the_rejected" and not _rejected_revealed:
		_rejected_revealed = true
		hud.visible = false
		var reveal := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		for unit: BattleUnit in runtime.enemy_units:
			var foe: DuelistSprite = sprites[unit]
			foe.modulate.a = 0.0
			reveal.tween_property(foe, "modulate:a", 1.0, 0.66).set_delay(0.20)
		await reveal.finished
		hud.visible = true
	var intro_key: String = runtime.encounter.get("intro_dialogue", "")
	if intro_key != "" and dialogue.has_key(intro_key):
		dialogue.play(intro_key)
	else:
		_start_selection()


func _stage_background() -> void:
	(stage as BattleStage).build_background(str(runtime.encounter.get("location", "")), runtime.encounter.get("battle_backdrop", {}))


func _stage_units() -> void:
	for unit in runtime.all_units():
		var count := runtime.player_units.size() if unit.team == "player" else runtime.enemy_units.size()
		sprites[unit] = (stage as BattleStage).add_combatant(unit, count)


func stage_position(unit: BattleUnit) -> Vector2:
	var count := runtime.player_units.size() if unit.team == "player" else runtime.enemy_units.size()
	return BattleStage.spot(unit, count)


func _build_hud() -> void:
	hud = BattleHud.new()
	add_child(hud)
	hud.build_turn_rail(runtime.all_units())


func _build_dialogue() -> void:
	dialogue = DialogueBox.new()
	var location: String = runtime.encounter.get("location", "")
	var dialogue_path := "res://data/dialogue/%s.json" % str(runtime.encounter.get("dialogue_file", location))
	if FileAccess.file_exists(dialogue_path):
		dialogue.load_file(dialogue_path)
	dialogue.dialogue_finished.connect(_on_dialogue_finished)
	add_child(dialogue)


func _on_dialogue_finished(key: String) -> void:
	if key == runtime.encounter.get("intro_dialogue", "__none__"):
		_start_selection()
	elif key == runtime.encounter.get("epilogue_dialogue", "__none__"):
		_finish(true)
	elif key == runtime.encounter.get("victory_dialogue", "__none__"):
		_leave_after_victory()
	elif key == runtime.encounter.get("defeat_dialogue", "__none__"):
		_leave_after_defeat()


# ── Action selection ─────────────────────────────────────────────────

func _start_selection() -> void:
	state = State.SELECT_MENU
	AudioRouter.play_sfx("battle", "round_start")
	selection_order = runtime.living("player")
	selection_index = 0
	planned_actions = []
	awaken_armed = false
	for unit in runtime.player_units:
		hud.mark_planned(unit, false)
	hud.set_phase("ROUND %d" % runtime.round_number)
	hud.set_message("")
	hud.set_turn_order(resolver.projected_order(runtime.all_units()))
	hud.refresh_rows()
	_open_menu_for_current()


func _current_unit() -> BattleUnit:
	return selection_order[selection_index]


func _open_menu_for_current() -> void:
	state = State.SELECT_MENU
	_clear_all_highlights()
	var unit := _current_unit()
	hud.highlight_unit(unit)
	hud.set_message(_incoming_telegraph_hint(unit))
	menu_mode = "commands"
	pending_item = ""
	hud.action_menu.awaken_armed = awaken_armed
	hud.show_menu(unit, runtime.can_flee(), available_inventory())
	hud.action_menu.recall(str(last_used.get(unit, {}).get("move_id", "")))
	var prompts := [["move_v", "Action"], ["interact", "Select"]]
	if selection_index > 0:
		prompts.append(["cancel", "Edit previous"])
	hud.set_commands(prompts)
	if sprites.has(unit):
		sprites[unit].set_highlighted("selected")
	queue_redraw()


func _incoming_telegraph_hint(unit: BattleUnit) -> String:
	if runtime.round_number == 1 and str(runtime.encounter.get("opening", "")) == "surprise":
		return "Caught off guard: Exposed until this round ends. Hit hard."
	for foe in runtime.living("enemy"):
		var pending: Dictionary = foe.pending
		if pending.is_empty() or int(pending.due_round) > runtime.round_number:
			continue
		var move: Dictionary = pending.move
		if pending.target == unit or move.get("target_rule", "") == "all_enemies":
			var name := str(move.get("name", "Charged attack"))
			for effect in move.get("aftermath_self_statuses", []):
				if effect.get("status") == "exposed":
					return "%s lands now. Brace, then counter while it is Exposed." % name
			return "%s lands this round. Brace reduces the hit." % name
	return ""


# ── Target highlighting (presentation only; target_selector.gd,
# battle_resolver.gd, battle_unit.gd and encounter_runtime.gd are never
# touched by any of this) ─────────────────────────────────────────────

func _clear_all_highlights() -> void:
	for u in sprites:
		sprites[u].clear_highlight()
	hud.highlight_enemy(null)
	_clear_target_dim()


func _clear_target_dim() -> void:
	for u in sprites:
		sprites[u].modulate = Color.WHITE


func _clear_target_side() -> void:
	for u in target_selector.targets:
		if sprites.has(u):
			sprites[u].clear_highlight()
	_clear_target_dim()
	hud.highlight_enemy(null)


func _refresh_target_highlights() -> void:
	var current := target_selector.current()
	hud.highlight_enemy(current)
	for u in target_selector.targets:
		if sprites.has(u):
			sprites[u].set_highlighted("target" if u == current else "")
	_apply_target_dim()


func _apply_target_dim() -> void:
	var current := target_selector.current()
	for u in target_selector.targets:
		if sprites.has(u):
			sprites[u].modulate = Color.WHITE if u == current else Color(0.55, 0.55, 0.65)


func _commit_action(action: Dictionary) -> void:
	if awaken_armed:
		action["awaken"] = true
		awaken_armed = false
	planned_actions.append(action)
	hud.mark_planned(action.actor, true)
	hud.hide_menu()
	hud.hide_info()
	selection_index += 1
	if action.kind == "move":
		last_used[action.actor] = {"move_id": action.actor.move_id_of(action.move), "target": action.target}
	if selection_order.size() == 1:
		_resolve_round()   # a plan of one line was just confirmed
	elif selection_index >= selection_order.size():
		_open_preview()
	else:
		_open_menu_for_current()


func _open_preview() -> void:
	state = State.PREVIEW
	hud.highlight_unit(null)
	hud.hide_menu()
	hud.hide_info()
	_clear_all_highlights()
	hud.set_commands([["move_h", "Choose"], ["interact", "Confirm"], ["cancel", "Edit plan"]])
	hud.round_preview.open(planned_actions)
	queue_redraw()


func _reopen_last_selection() -> void:
	hud.round_preview.close()
	if planned_actions.is_empty():
		_start_selection()
		return
	var last: Dictionary = planned_actions.pop_back()
	hud.mark_planned(last.actor, false)
	awaken_armed = bool(last.get("awaken", false))
	selection_index = maxi(0, selection_index - 1)
	_open_menu_for_current()


func _process(delta: float) -> void:
	_deaf = maxf(0.0, _deaf - delta / Engine.time_scale)
	# The playback runs at the chosen battle speed, and faster still while
	# Confirm is held: pressed again for it, or the press that chose the round
	# would send it racing. Choosing is never hurried.
	if state != State.RESOLVING:
		_hurry_held = 0.0
		_hurry_armed = false
		hud.show_hurry(false)
		_set_pace(1.0)
		return
	var held := Input.is_action_pressed("interact")
	_hurry_armed = _hurry_armed or not held
	_hurry_held = _hurry_held + delta / _pace if held and _hurry_armed else 0.0
	hud.show_hurry(_hurry_held >= HURRY_AFTER)
	_set_pace(maxf(ComfortSettings.battle_rate(), HURRY_RATE if _hurry_held >= HURRY_AFTER else 1.0))


func _set_pace(pace: float) -> void:
	if not is_equal_approx(pace, _pace):
		Engine.time_scale = Engine.time_scale / _pace * pace
		_pace = pace


func _exit_tree() -> void:
	_set_pace(1.0)
	if playtest_log.size() > 0:
		Engine.time_scale = prior_speed


func _record_playtest(events: Array) -> void:
	if GameState.temporary_playtest:
		for entry in events:
			var actor = entry.get("actor", entry.get("unit", entry.get("target")))
			var team := str(actor.team) if actor is BattleUnit else "battle"
			var key := "%s %s" % [team, entry.type]
			playtest_counts[key] = int(playtest_counts.get(key, 0)) + int(entry.get("amount", 1))
			playtest_log.append("%d | %s" % [runtime.round_number, BattleResolver.canonical(entry)])


func _unhandled_input(event: InputEvent) -> void:
	if GameState.temporary_playtest and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			if playtest_panel == null:
				playtest_panel = Label.new()
				hud.add_child(playtest_panel)
				playtest_panel.position = Vector2(5, 5)
				playtest_panel.add_theme_font_size_override("font_size", 7)
				var box := StyleBoxFlat.new()
				box.bg_color = Color(0.05, 0.05, 0.08, 0.95)
				playtest_panel.add_theme_stylebox_override("normal", box)
				playtest_panel.hide()
			playtest_panel.visible = not playtest_panel.visible
			var lines := PackedStringArray([playtest_log[0], "Round %d" % runtime.round_number])
			for key in playtest_counts:
				if str(key).get_slice(" ", 1) in ["damage", "heal", "lifesteal", "resonance_spent", "item_used", "awaken"]:
					lines.append("%s: %d" % [key, playtest_counts[key]])
			playtest_panel.text = "\n".join(lines)
			return
		if event.keycode == KEY_F7:
			DisplayServer.clipboard_set("\n".join(playtest_log))
			return
		if event.keycode == KEY_F6 and state in [State.SELECT_MENU, State.PREVIEW, State.SELECT_TARGET]:
			GameState.restore_retry_snapshot()
			get_tree().reload_current_scene()
			return
	if onboarding != null and onboarding.active:
		return
	if dialogue != null and dialogue.active:
		return
	if not event.is_pressed() or event.is_echo():
		return
	if _deaf > 0.0 and event.is_action_pressed("interact"):
		return
	match state:
		State.SELECT_MENU:
			_menu_input(event)
		State.SELECT_TARGET:
			_target_input(event)
		State.PREVIEW:
			_preview_input(event)


func _menu_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_up"):
		hud.action_menu.move_cursor(-1)
		AudioRouter.play_sfx("ui", "move")
	elif event.is_action_pressed("move_down"):
		hud.action_menu.move_cursor(1)
		AudioRouter.play_sfx("ui", "move")
	elif event.is_action_pressed("cancel"):
		if menu_mode == "items":
			AudioRouter.play_sfx("ui", "cancel")
			_open_menu_for_current()
		elif selection_index > 0:
			AudioRouter.play_sfx("ui", "cancel")
			_reopen_last_selection()
	elif event.is_action_pressed("interact"):
		var entry := hud.action_menu.current_entry()
		if not entry.enabled:
			AudioRouter.play_sfx("ui", "denied")
			hud.action_menu.refuse()
			return
		AudioRouter.play_sfx("ui", "confirm")
		if entry.kind == "flee":
			_try_flee()
			return
		var unit := _current_unit()
		if entry.kind == "brace":
			_commit_action({"actor": unit, "kind": "brace", "move": {}, "target": null})
			return
		if entry.kind == "awaken":
			# Awaken is free: arm it, then the unit still picks its action.
			awaken_armed = not awaken_armed
			var keep := hud.action_menu.cursor
			_open_menu_for_current()
			hud.action_menu.move_cursor(keep - hud.action_menu.cursor)
			return
		if entry.kind == "items":
			_open_bag()
			return
		if entry.kind == "back":
			_open_menu_for_current()
			return
		if entry.kind == "item":
			pending_item = str(entry.item_id)
			pending_move = {}
			var revive := str(GameData.get_item(pending_item).get("battle_effect", {}).get("type", "")) == "revive"
			if target_selector.open_allies(unit, runtime, revive):
				state = State.SELECT_TARGET
				_refresh_target_info()
				_refresh_target_highlights()
				queue_redraw()
			else:
				AudioRouter.play_sfx("ui", "denied")
				hud.action_menu.refuse()
			return
		pending_move = entry.move
		if pending_move.get("target_rule", "enemy") == "self":
			_commit_action({"actor": unit, "kind": "move", "move": pending_move, "target": unit})
			return
		if target_selector.open(unit, runtime, last_used.get(unit, {}).get("target")):
			state = State.SELECT_TARGET
			_refresh_target_info()
			_refresh_target_highlights()
			queue_redraw()


func _open_bag() -> void:
	menu_mode = "items"
	hud.action_menu.build_items(_current_unit(), available_inventory())
	hud.set_commands([["move_v", "Item"], ["interact", "Select"], ["cancel", "Back"]])


func _target_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left") or event.is_action_pressed("move_up"):
		target_selector.cycle(-1)
		AudioRouter.play_sfx("ui", "move")
		_refresh_target_info()
		_refresh_target_highlights()
		queue_redraw()
	elif event.is_action_pressed("move_right") or event.is_action_pressed("move_down"):
		target_selector.cycle(1)
		AudioRouter.play_sfx("ui", "move")
		_refresh_target_info()
		_refresh_target_highlights()
		queue_redraw()
	elif event.is_action_pressed("cancel"):
		AudioRouter.play_sfx("ui", "cancel")
		var previous := hud.action_menu.cursor
		hud.hide_info()
		_clear_target_side()
		if pending_item != "":
			# Back to the bag, not all the way to the commands.
			pending_item = ""
			state = State.SELECT_MENU
			hud.show_menu(_current_unit(), runtime.can_flee(), available_inventory())
			_open_bag()
		else:
			_open_menu_for_current()
		# Comparing targets should not lose the inspected move or item.
		hud.action_menu.move_cursor(previous - hud.action_menu.cursor)
	elif event.is_action_pressed("interact"):
		AudioRouter.play_sfx("ui", "confirm")
		var unit := _current_unit()
		var target := target_selector.current()
		if sprites.has(target):
			sprites[target].flash_confirm()
		if pending_item != "":
			_commit_action({"actor": unit, "kind": "item", "move": {}, "target": target, "item_id": pending_item})
			pending_item = ""
			return
		_commit_action({
			"actor": unit, "kind": "move",
			"move": pending_move, "target": target,
		})
		queue_redraw()


func _refresh_target_info() -> void:
	var prompts := [["interact", "Confirm"], ["cancel", "Back"]]
	if target_selector.targets.size() > 1:
		prompts.push_front(["move_h", "Target"])
	hud.set_commands(prompts)
	if pending_item != "":
		var target := target_selector.current()
		var item := GameData.get_item(pending_item)
		hud.show_info("%s\n%s  HP %d/%d\n%s" % [str(item.get("name", "")), target.display_name, target.hp, target.max_hp, str(item.get("description", ""))])
		return
	hud.show_info(target_selector.estimate_text(_current_unit(), pending_move, resolver))


func available_inventory() -> Dictionary:
	## The bag minus items already committed this round.
	var bag := runtime.inventory.duplicate()
	for action in planned_actions:
		if action.kind == "item":
			bag[action.item_id] = int(bag.get(action.item_id, 0)) - 1
	return bag


func _preview_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
		hud.round_preview.toggle_cursor()
	elif event.is_action_pressed("cancel"):
		_reopen_last_selection()
	elif event.is_action_pressed("interact"):
		if hud.round_preview.confirmed():
			hud.round_preview.close()
			_resolve_round()
		else:
			_reopen_last_selection()


# ── Round resolution ─────────────────────────────────────────────────

func _resolve_round() -> void:
	state = State.RESOLVING
	hud.set_phase("ROUND %d — resolution" % runtime.round_number)
	hud.highlight_unit(null)
	hud.set_commands([["interact", "Tap as the ring closes  ·  Hold: faster"]] if ComfortSettings.value("timing") else [["interact", "Hold: faster"]])
	_clear_all_highlights()
	queue_redraw()

	# The resolver owns every rule (Resonance, phases, telegraphs, damage
	# over time); presentation only plays back the authoritative events.
	var all_actions := planned_actions.duplicate()
	all_actions.append_array(resolver.plan_enemy_actions())
	var ordered := resolver.order_actions(all_actions)
	for action in ordered:
		if runtime.outcome() != "":
			break
		if not action.actor.is_alive():
			continue
		presentation.hold_health(runtime.all_units())
		var timed := resolver.can_time(action)
		var again := Callable()
		if timed and ComfortSettings.value("timing"):
			var before := resolver.remember()
			again = func(met: String) -> Array:
				var retold := resolver.execute_again(before, action, met)
				_remember_surge(retold)
				return retold
		elif timed:
			action["timing"] = "good"   # no rings: every blow is met well enough
		var events := resolver.execute(action)
		_remember_surge(events)
		events = await presentation.play_events(action, events, again)
		_note_surge(events)
		marks.observe(action, events, runtime)
		_record_playtest(events)
		hud.refresh_rows()

	presentation.hold_health(runtime.all_units())
	var round_end := resolver.end_round()
	_remember_surge(round_end)
	_note_surge(round_end)
	marks.observe({}, round_end, runtime)
	_record_playtest(round_end)
	await presentation.play_round_end(round_end)
	_show_objective()
	hud.refresh_rows()
	for sprite in sprites.values():
		sprite.refresh()

	match runtime.outcome():
		"victory":
			_finish(true)
		"defeat":
			_finish(false)
		_:
			_deaf = LATE_TAP
			_start_selection()


func _remember_surge(events: Array) -> void:
	for event: Dictionary in events:
		if str(event.type) == "surge":
			(event.unit as BattleUnit).surge_unseen = true   # until its turn in the playback


func _note_surge(events: Array) -> void:
	## Who was there in the Court speaks of it afterwards (dialogue
	## "crest_answered"); on the ridge and by the grave he was alone.
	if str(runtime.encounter.get("location", "")).begins_with("court_") \
			and events.any(func(event: Dictionary) -> bool: return str(event.type) == "surge"):
		GameState.set_flag("crest_answered")


func _on_summoned(unit: BattleUnit) -> void:
	## A boss phase brought a new enemy onto the field.
	sprites[unit] = (stage as BattleStage).add_combatant(unit, runtime.enemy_units.size())
	# Those already there step aside to the spots for one more.
	for other: BattleUnit in runtime.enemy_units:
		var sprite: DuelistSprite = sprites[other]
		sprite.home_position = stage_position(other)
		sprite.position = sprite.home_position
		sprite.z_index = int(sprite.home_position.y)
	hud.build_turn_rail(runtime.all_units())
	hud.refresh_rows()


func _play_events(action: Dictionary, events: Array) -> void:
	## Compatibility entry point for tools/tests; all sequencing lives in one layer.
	await presentation.play_events(action, events)



func _show_objective() -> void:
	## The objective and, where it counts, its progress ("Survive the Assault 2/4").
	var objective: Dictionary = GameData.get_objective(runtime.encounter.get("objective", "defeat_all"))
	var progress := runtime.objective_progress()
	hud.set_objective(str(objective.get("name", "Defeat all enemies")) + ("  " + progress if progress != "" else ""))


# ── Battle end ───────────────────────────────────────────────────────

func _finish(player_won: bool) -> void:
	state = State.RESULT
	hud.hide_menu()
	hud.hide_info()
	var epilogue := str(runtime.encounter.get("epilogue_dialogue", ""))
	if player_won and epilogue != "" and not _epilogue_played and dialogue.has_key(epilogue):
		# The fallen foe has the last word: music cut to silence, then it fades away.
		_epilogue_played = true
		AudioRouter.stop_music(0.05)
		hud.set_phase("")
		for unit in sprites:
			if unit.team == "enemy":
				create_tween().tween_property(sprites[unit], "modulate:a", 0.0, 2.4).set_delay(0.8)
		dialogue.play(epilogue)
		return
	# An examined bout concludes: it is marked, not won or lost, and the story
	# goes on either way (`concludes` and `assessment` in encounters.yaml).
	var concludes := bool(runtime.encounter.get("concludes", false))
	var sheet := marks.evaluate(runtime, player_won)
	GameState.record_marks(sheet)
	hud.set_phase("CONCLUDED" if concludes else "VICTORY" if player_won else "DEFEAT")
	hud.set_message("")
	var rewards: Array = []
	if player_won or concludes:
		GameState.store_battle_results(runtime.player_units, runtime.inventory)
		rewards = GameState.grant_encounter_rewards(runtime.encounter)
	# Story battles offer Retry unless data says otherwise; field battles only
	# when they opt in (an optional boss), so roadside losses still send you home.
	var can_retry := not player_won and not concludes and bool(runtime.encounter.get("retry", GameState.world_battle.is_empty()))
	hud.visible = false   # the result speaks alone, over the field
	if player_won and not bool(runtime.encounter.get("silent_result", false)):
		await presentation.celebrate(runtime.player_units)
	if not sheet.is_empty():
		mark_sheet = MarkSheet.new()
		add_child(mark_sheet)
		mark_sheet.chose.connect(_after_result.bind(player_won))
		mark_sheet.show_sheet(sheet, rewards)
		return
	result_presentation = ResultPresentation.new()
	add_child(result_presentation)
	result_presentation.chose.connect(_after_result.bind(player_won))
	result_presentation.show_result(player_won, rewards, can_retry, bool(runtime.encounter.get("silent_result", false)))


func _after_result(choice: String, player_won: bool) -> void:
	if choice == "retry":
		# Same battle and supplies as when it began, everyone rested.
		GameState.ready_retry()
		SceneTransition.change_scene(BATTLE_SCENE, "spectral")
		return
	if GameState.mode == "quick":
		# Quick Battle never enters the story: back to its own screen.
		SceneTransition.change_scene(QUICK_BATTLE_SCENE, "gold" if player_won else "defeat")
		return
	if not GameState.world_battle.is_empty():
		if player_won:
			_leave_after_victory()
		else:
			var concluded := bool(runtime.encounter.get("concludes", false))
			SceneTransition.change_scene(GameState.finish_world_battle("defeat"), "fade" if concluded else "defeat")
		return
	var key: String = runtime.encounter.get("victory_dialogue" if player_won else "defeat_dialogue", "")
	if key != "" and dialogue.has_key(key):
		dialogue.play(key)
	elif player_won:
		_leave_after_victory()
	else:
		_leave_after_defeat()


func _leave_after_defeat() -> void:
	## Giving up a story battle: back to the last recovery point, rested.
	GameState.restore_retry_snapshot()
	if GameState.checkpoint.is_empty():
		SceneTransition.change_scene(BOOT_SCENE, "defeat")
		return
	GameState.recover_party()
	GameState.location_id = str(GameState.checkpoint.location)
	GameState.location_spawn = str(GameState.checkpoint.spawn)
	GameState.current_scene = str(WorldCatalog.location(GameState.location_id).scene)
	SaveManager.save_game()
	SceneTransition.change_scene(GameState.current_scene, "defeat")


func _try_flee() -> void:
	if state != State.SELECT_MENU or GameState.world_battle.is_empty(): return
	if not runtime.flee(): return
	state = State.RESULT
	hud.hide_menu()
	hud.hide_info()
	SceneTransition.change_scene(GameState.finish_world_battle("fled"), "travel")


func _leave_after_victory() -> void:
	var encounter_id: String = runtime.encounter.get("id", GameState.pending_encounter)
	# Every won encounter is recorded the same way, wherever it was fought.
	GameState.set_flag("%s_won" % encounter_id)
	var after: Dictionary = runtime.encounter.get("return", {})
	if not GameState.world_battle.is_empty():
		var scene := GameState.finish_world_battle("victory")
		if after.is_empty():
			SceneTransition.change_scene(scene, "gold")
			return
	# Story battles say in data where play resumes and what they unlock.
	for flag_name in after.get("flags", []):
		GameState.set_flag(str(flag_name))
	if not after.is_empty():
		GameState.location_id = str(after.get("location", GameState.location_id))
		GameState.location_spawn = str(after.get("spawn", ""))
		GameState.current_scene = str(WorldCatalog.location(GameState.location_id).get("scene", GameState.current_scene))
		SaveManager.save_game()
		SceneTransition.change_scene(GameState.current_scene, "gold")
		return
	if GameState.pending_encounter == "hollow_court_battle":
		GameState.set_flag("hollow_court_cleared")
		GameState.set_flag("post_battle_scene_pending")
		# WorldLocation resolves this named spawn from the authored map.
		GameState.location_id = "greymere"
		GameState.location_spawn = "court_return"
	SaveManager.save_game()
	SceneTransition.change_scene(OVERWORLD_SCENE, "gold")


# Selection/target markers now live on DuelistSprite itself
# (set_highlighted/flash_confirm), sized from the sprite's own manifest
# instead of a hardcoded box here — see _clear_all_highlights and
# _refresh_target_highlights above.
