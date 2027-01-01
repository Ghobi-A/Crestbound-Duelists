extends Node2D
## Debug: every fighter's moves on a practice field, ordinary and Awakened.
## Nothing here touches the story, the save or the balance: the blows are
## made up, and only the real battle presentation plays them.
##
## Left / right: fighter. Up / down: move. Confirm: play it; the first row
## switches between the ordinary and the Awakened form. Cancel, or the last
## row: back to where the menu was opened.

const FIGHTERS := [
	["kai_unbonded", ""], ["kai_unsettled", ""],
	["kai", "warrior"], ["kai", "guardian"], ["kai", "assassin"], ["kai", "mage"], ["kai", "sorcerer"], ["kai", "neutral"],
	["almyra", ""], ["hale", ""], ["liora", ""], ["joey", ""],
	# The other side, with every blow it owns (and the heavies lent to it).
	["roadside_tough", "", ["tough_haymaker", "rowan_big_swing", "squire_shield_drop", "challenger_sky_cut", "reckless_charge", "danfor_shield_rush"]],
	["greymaw", "", []], ["riven_wisp", "", []], ["riven_husk", "", []], ["riven_anchor", "", []], ["sealed_choir", "", []],
]
const SWITCH := "(switch form)"
const LEAVE := "(leave the viewer)"
const REACTIONS := ["(awaken)", "(brace)", "(struck)", "(struck on guard)", "(victory)", "(defeat)"]
const FIELD := "trial_yard"
const PANEL := Rect2(224, 22, 92, 130)   # clear of both fighters
const VISIBLE := 14

var side := "player"            # the reel also films the far side
var fighter := 2
var row := 0
var awakened := false
var busy := false
var unit: BattleUnit
var target: BattleUnit
var rows: Array = []        # move records, or a reaction's name
var presentation: BattlePresentation
var sprites := {}
var hud: BattleHud
var _field: Node2D
var _list: Control
var _hints: HintBar
var _notes := {}            # move id -> how the fighter comes by it


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_list = Control.new()
	_list.size = PresentationLayout.CANVAS
	_list.draw.connect(_draw_list)
	layer.add_child(_list)
	_hints = HintBar.create(layer, Rect2(PANEL.position.x - 6, 156, PANEL.size.x + 8, 9), [["interact", "Play"], ["move_h", "Fighter"], ["cancel", "Leave"]], HORIZONTAL_ALIGNMENT_RIGHT)
	if fighter == 2 and GameState.player_class_id != "":
		for i in FIGHTERS.size():
			if FIGHTERS[i][1] == GameState.player_class_id: fighter = i
	build()


func fighter_name() -> String:
	var entry: Array = FIGHTERS[fighter]
	return GameState.calling({"class_id": entry[1], "crest_id": GameState.DEFAULT_CREST_BY_CLASS[entry[1]]}) if entry[1] != "" else {
		"kai_unbonded": "Kai: Unbonded", "kai_unsettled": "Kai: Unsettled"}.get(entry[0], str(entry[0]).capitalize())


func build() -> void:
	if _field != null:
		_field.queue_free()
	var entry: Array = FIGHTERS[fighter]
	var record := GameState.cast_build(str(entry[0]))
	if entry[1] != "":
		record = {"name": "Kai", "class_id": entry[1], "crest_id": GameState.DEFAULT_CREST_BY_CLASS[entry[1]],
			"sprite_key": "aren/" + str(entry[1]), "move_ids": _every_move(str(entry[1]))}
	var stands := "enemy" if entry.size() > 2 else side
	unit = BattleUnit.create(record, stands, GameData)
	target = BattleUnit.create(GameState.cast_build("kai_unbonded" if entry.size() > 2 else "danfor"), "enemy" if stands == "player" else "player", GameData)
	_field = Node2D.new()
	add_child(_field)
	var framing := Node2D.new()
	_field.add_child(framing)
	var stage := BattleStage.new()
	framing.add_child(stage)
	stage.build_background(FIELD)
	sprites = {unit: stage.add_combatant(unit, 1, 1), target: stage.add_combatant(target, 1, 1)}
	hud = BattleHud.new()
	_field.add_child(hud)
	hud.build_turn_rail([unit, target])
	hud.hide_menu()
	hud.visible = false
	presentation = BattlePresentation.new()
	_field.add_child(presentation)
	presentation.configure(stage, hud, sprites)
	set_awakened(awakened and _can_awaken())
	rows = moves()
	row = clampi(row, 0, rows.size() - 1)
	_list.queue_redraw()


func _every_move(class_id: String) -> Array:
	## The class's kit, its alternatives and what mastery teaches.
	var ids := GameState.class_moves(class_id)
	for id in GameState.mastery_moves(class_id):
		if not ids.has(id): ids.append(id)
	return ids


func _can_awaken() -> bool:
	return not unit.crest_record.is_empty()


func set_awakened(on: bool) -> void:
	awakened = on and _can_awaken()
	unit.awakened = awakened
	unit.awakening_rounds_left = 99 if awakened else 0
	(sprites[unit] as DuelistSprite).play("idle")
	(sprites[unit] as DuelistSprite).refresh()
	rows = moves()


func moves() -> Array:
	var list: Array = REACTIONS.duplicate() if _can_awaken() else REACTIONS.slice(1)
	var known: Array = unit.command_moves().duplicate()
	var entry: Array = FIGHTERS[fighter]
	if entry.size() > 2:
		known = _owned_by(str(entry[0]), entry[2]).map(GameData.get_move)
	elif entry[0] == "joey":
		known = ["joey_stone", "joey_point"].map(GameData.get_move)
	elif entry[0] == "kai_unbonded":
		for id in ["counterblow", "steady_footing", "trip", "follow_through", "second_wind"]:
			known.append(GameData.get_move(id))
	_note_sources()
	return ([SWITCH] if _can_awaken() else []) + known + list + [LEAVE]


static func _owned_by(build_id: String, lent: Array) -> Array:
	## Every move a foe has in any phase, then the lent ones.
	var record: Dictionary = GameState.cast_build(build_id)
	var ids: Array = record.get("move_ids", []).duplicate()
	for phase: Dictionary in record.get("phases", []):
		for beat: Dictionary in phase.get("rotation", []):
			ids.append_array(beat.get("pick", [beat.get("move", "")]))
	ids.append_array(lent)
	var seen: Array = []
	for id in ids:
		if GameData.has_move(str(id)) and not seen.has(str(id)):
			seen.append(str(id))
	return seen


func _note_sources() -> void:
	## Where each move comes from, so the list reads as a kit and what is
	## learned on top of it, not as one long set of commands.
	_notes.clear()
	var class_id := str(FIGHTERS[fighter][1])
	if class_id == "" or awakened:
		return
	for id in GameData.get_class_record(class_id).get("move_ids", []):
		_notes[str(id)] = "starts with"
	_notes[str(GameData.get_class_record(class_id).get("art_move", ""))] = "Art"
	var ranks: Array = GameState.mastery_moves(class_id)
	for i in ranks.size():
		_notes[str(ranks[i])] = "mastery %d" % (i + 1)


func play_row() -> void:
	if busy:
		return
	var entry: Variant = rows[row]
	if entry is String and entry == SWITCH:
		set_awakened(not awakened)
		return
	if entry is String and entry == LEAVE:
		leave()
		return
	busy = true
	_list.queue_redraw()
	if entry is Dictionary:
		await _play_move(entry)
	else:
		await _play_reaction(str(entry))
	busy = false
	_list.queue_redraw()


func _play_move(move: Dictionary) -> void:
	var own := str(move.get("target_rule", "")) == "self"
	var victim := unit if own else target
	var events: Array = [{"type": "action_start", "actor": unit, "target": victim, "label": str(move.name)}]
	if own:
		events.append({"type": "status", "target": unit, "status": "ready"})
	else:
		events.append({"type": "damage", "target": target, "amount": 42, "ko": false})
	await presentation.play_events({"kind": "move", "actor": unit, "move": unit.effective_move(move), "target": victim}, events)
	await get_tree().create_timer(0.6).timeout


func _play_reaction(kind: String) -> void:
	var sprite: DuelistSprite = sprites[unit]
	match kind:
		"(awaken)":
			set_awakened(false)
			unit.awakened = true
			unit.awakening_rounds_left = 99
			awakened = true
			await presentation.play_awakening(unit, CrestRuntime.awakening_banner_text(unit), BattlePresentation.palette_accent(unit))
			rows = moves()
		"(brace)":
			unit.braced_rounds = 1
			sprite.play("brace")
			await get_tree().create_timer(1.2).timeout
			unit.braced_rounds = 0
			sprite.refresh()
		"(struck)", "(struck on guard)":
			unit.braced_rounds = 1 if kind.ends_with("guard)") else 0
			if unit.is_braced():
				sprite.play("brace")
				await get_tree().create_timer(0.5).timeout
			var strike: Dictionary = target.command_moves()[0]
			await presentation.play_events({"kind": "move", "actor": target, "move": strike, "target": unit}, [
				{"type": "action_start", "actor": target, "target": unit, "label": str(strike.name)},
				{"type": "damage", "target": unit, "amount": 9, "ko": false}])
			unit.braced_rounds = 0
			sprite.refresh()
		"(victory)", "(defeat)":
			sprite.play(kind.trim_prefix("(").trim_suffix(")"))
			await get_tree().create_timer(1.6).timeout
			sprite.play("idle")
	sprite.refresh()


func leave() -> void:
	## Straight back to the map. Kai's tile and facing were kept when the menu
	## opened, and a map clears its spawn name on arrival, so there is no door
	## to travel through: reloading the map puts him where he stood.
	AudioRouter.play_sfx("ui", "cancel", -6.0)
	Engine.time_scale = 1.0
	SceneTransition.change_scene(GameState.current_scene if ResourceLoader.exists(GameState.current_scene) else "res://scenes/boot/boot.tscn", "fade")


func _unhandled_input(event: InputEvent) -> void:
	if SceneTransition._busy:
		return
	if event.is_action_pressed("cancel"):
		# Leaving never waits for the move on screen to finish.
		get_viewport().set_input_as_handled()
		leave()
		return
	if busy:
		return
	if event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
		fighter = wrapi(fighter + (1 if event.is_action_pressed("move_right") else -1), 0, FIGHTERS.size())
		row = 0
		build()
	elif event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
		row = wrapi(row + (1 if event.is_action_pressed("move_down") else -1), 0, rows.size())
	elif event.is_action_pressed("interact"):
		play_row()
	_list.queue_redraw()


func _draw_list() -> void:
	if busy:
		return
	_list.draw_rect(PANEL, Color(0.05, 0.05, 0.1, 0.86))
	_text(Vector2(PANEL.position.x + 4, PANEL.position.y + 9), "< %s >" % fighter_name(), 7, UiStyle.GOLD_BRIGHT)
	_text(Vector2(PANEL.position.x + 4, PANEL.position.y + 17), "Awakened" if awakened else "Ordinary form", 6, UiStyle.TEXT)
	var first := clampi(row - VISIBLE / 2, 0, maxi(0, rows.size() - VISIBLE))
	for i in range(first, mini(first + VISIBLE, rows.size())):
		var label: String = str(rows[i].name) if rows[i] is Dictionary else str(rows[i])
		_text(Vector2(PANEL.position.x + 6, PANEL.position.y + 27 + (i - first) * 7.4), ("> " if i == row else "  ") + label, 6,
			UiStyle.GOLD_BRIGHT if i == row else UiStyle.TEXT)
		var note := str(_notes.get(str(rows[i].id), "")) if rows[i] is Dictionary else ""
		if note != "":
			UiStyle.draw_text(_list, Vector2(PANEL.position.x + 2, PANEL.position.y + 27 + (i - first) * 7.4), note, 5, UiStyle.TEXT_DIM, PANEL.size.x - 6, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)


func _text(at: Vector2, text: String, size: int, colour: Color) -> void:
	UiStyle.draw_text(_list, at, text, size, colour, PANEL.size.x - 8, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
