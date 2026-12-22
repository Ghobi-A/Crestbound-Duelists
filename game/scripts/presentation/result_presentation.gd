class_name ResultPresentation
extends CanvasLayer
## Dedicated result beat with optional authored ornament and geometric fallback.

signal acknowledged
## "continue", "retry" or "give_up" (retry choices only after a defeat
## in a battle that allows it).
signal chose(choice: String)

const WIDTH := 174.0
const INSET := 12.0
const ROW_HEIGHT := 15.0
const ROW_GAP := 3.0
const CONTINUE_WIDTH := 100.0
const REWARD_ROW := 13.0
const REWARD_WIDTH := 250.0
const REWARD_ICON := 13.0       # room for the icon left of its words
const REWARD_GAP := 16.0

func _exit_label() -> String:
	if GameState.mode == "quick":
		return "Back to Quick Battle"
	if not GameState.world_battle.is_empty() or not GameState.checkpoint.is_empty():
		return "Retreat and recover"
	return "Return to title"


var _active := false
var _choices: Array = []
var _cursor := 0
var _choice_top := 48.0
var _choice_labels: Array[Label] = []
var _selection: UiDecor


func show_result(victory: bool, rewards: Array = [], can_retry := false, silent := false) -> void:
	## `silent`: no result music or sting (encounters with `silent_result`).
	layer = 20
	_active = true
	var shade := _backdrop(victory)
	var key := "victory" if victory else "defeat"
	_choices = ["retry", "give_up"] if not victory and can_retry else ["continue"]
	var weak := GameState.weak_retry() if _choices.size() > 1 else {}
	_choice_top = 66.0
	if not weak.is_empty():
		# Retrying from a sliver of HP repeats the loss: lead with recovery.
		_choice_top = 76.0
		_cursor = 1
	var footer_y := 58.0
	var rows := _reward_rows(rewards) if victory else []
	if victory:
		_choice_top = 62.0 + (rows.size() * REWARD_ROW + 14.0 if not rows.is_empty() else 0.0)
		footer_y = _choice_top + ROW_HEIGHT
	elif _choices.size() > 1:
		footer_y = _choice_top + _choices.size() * (ROW_HEIGHT + ROW_GAP) + 4
	elif not victory:
		footer_y = 68.0
	var size := Vector2(WIDTH, footer_y + 14)
	var origin := ((PresentationLayout.CANVAS - size) / 2.0).round()
	# The words stand in open space: the mark, the outcome, then the choice.
	var banner := Control.new()
	banner.position = origin
	banner.size = size
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)
	var ink := UiStyle.GOLD_BRIGHT if victory else UiStyle.TEXT
	var accent := UiStyle.GOLD if victory else UiStyle.CRIMSON.lightened(0.15)
	# An authored ornament, when there is one, takes the drawn mark's place.
	var path := "res://assets/ui/results/%s.png" % key
	var authored := ResourceLoader.exists(path)
	if authored:
		var ornament := TextureRect.new()
		ornament.texture = load(path)
		PresentationLayout.texture_box(ornament, Rect2(WIDTH / 2.0 - 11, -1, 22, 22))
		banner.add_child(ornament)
	banner.draw.connect(func() -> void:
		var middle := WIDTH / 2.0
		for i in 6:
			banner.draw_circle(Vector2(middle, 10), 20.0 - i * 2.6, Color(accent, 0.03))
		if not authored:
			UiStyle.draw_crest(banner, Vector2(middle, 10), 11.0, UiStyle.GOLD if victory else accent.lightened(0.15))
		for side in [-1.0, 1.0]:
			UiStyle.draw_fade(banner, Vector2(middle, 47), side * 82.0, accent)
		UiStyle.draw_ornament(banner, Vector2(middle, 47), 2.4, accent.lightened(0.3)))
	_label(banner, Rect2(0, 21, WIDTH, 26), key.to_upper(), 20, ink, UiStyle.DISPLAY, HORIZONTAL_ALIGNMENT_CENTER, 3)
	if not victory:
		_label(banner, Rect2(0, 51, WIDTH, 10), "Retry keeps your pre-battle HP and items." if can_retry else "The party has fallen", 7, UiStyle.TEXT_DIM, UiStyle.REGULAR)
	if not weak.is_empty():
		_label(banner, Rect2(0, 62, WIDTH, 10), "%s began this fight at %d / %d HP." % [weak.name, weak.hp, weak.max], 7, UiStyle.HP_LOW, UiStyle.MEDIUM)
	if victory:
		_add_rewards(banner, rows)
		var plate := Rect2((WIDTH - CONTINUE_WIDTH) / 2.0, _choice_top, CONTINUE_WIDTH, ROW_HEIGHT)
		banner.add_child(UiDecor.create("selection", plate))
	if _choices.size() > 1:
		for i in _choices.size():
			banner.add_child(UiDecor.create("button", Rect2(INSET, _choice_top + i * (ROW_HEIGHT + ROW_GAP), WIDTH - INSET * 2, ROW_HEIGHT)))
		_selection = UiDecor.create("selection", Rect2(INSET, _choice_top, WIDTH - INSET * 2, ROW_HEIGHT))
		banner.add_child(_selection)
		for i in _choices.size():
			var row_y := _choice_top + i * (ROW_HEIGHT + ROW_GAP)
			banner.add_child(UiDecor.create("glyph:" + ("retry" if i == 0 else "home"), Rect2(INSET + 7, row_y, 8, ROW_HEIGHT)))
			_choice_labels.append(_label(banner, Rect2(INSET + 22, row_y, WIDTH - INSET * 2 - 28, ROW_HEIGHT),
				"Retry the battle" if i == 0 else _exit_label(), 8, UiStyle.TEXT, UiStyle.INTERFACE, HORIZONTAL_ALIGNMENT_LEFT))
		_refresh_choices()
	var hints := [["move_v", "Choose"], ["interact", "Confirm"]] if _choices.size() > 1 else [["interact", "Continue"]]
	var footer := HintBar.create(banner, Rect2(INSET, _choice_top + 0.5 if victory else footer_y, WIDTH - INSET * 2, 14), hints)
	footer.colour = UiStyle.TEXT
	shade.modulate.a = 0.0
	banner.modulate.a = 0.0
	banner.position.y += 4
	var enter := create_tween().set_parallel(true)
	enter.tween_property(shade, "modulate:a", 1.0, 0.18)
	enter.tween_property(banner, "modulate:a", 1.0, 0.22)
	enter.tween_property(banner, "position:y", origin.y, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if silent:
		AudioRouter.stop_music(0.05)
	else:
		AudioRouter.play_music(key, 0.2)
		if not AudioRouter.has_cue("music", key):
			AudioRouter.play_sfx("battle", key)


func _backdrop(victory: bool) -> ColorRect:
	## Blue silk or crimson cloud; still when shake and flashes are off, and a
	## plain shade on the Low preset.
	var shade := ColorRect.new()
	shade.size = PresentationLayout.CANVAS
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(UiStyle.OBSIDIAN, 1.0) if victory else Color("1a0a10")
	if GraphicsSettings.preset() != GraphicsSettings.LOW:
		var look := ShaderMaterial.new()
		look.shader = preload("res://scripts/presentation/result_backdrop.gdshader")
		look.set_shader_parameter("victory", victory)
		look.set_shader_parameter("drift", 0.0 if ComfortSettings.impact() <= 0.0 else 1.0)
		shade.material = look
	add_child(shade)
	return shade


func _reward_rows(rewards: Array) -> Array:
	## Rewards side by side, wrapped to the rail: [[{text, width}], ...].
	var rows: Array = []
	var used := 0.0
	for reward in rewards:
		var text := str(reward)
		var width := UiStyle.text_width(text, 8, UiStyle.INTERFACE) + REWARD_ICON
		if rows.is_empty() or used + width > REWARD_WIDTH:
			rows.append([])
			used = 0.0
		rows[-1].append({"text": text, "width": width})
		used += width + REWARD_GAP
	return rows


func _add_rewards(banner: Control, rows: Array) -> void:
	if rows.is_empty():
		return
	var rail := Control.new()
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.draw.connect(func() -> void:
		var middle := WIDTH / 2.0
		for y in [56.0, 62.0 + rows.size() * REWARD_ROW]:
			for side in [-1.0, 1.0]:
				UiStyle.draw_fade(rail, Vector2(middle, y), side * 118.0, Color(UiStyle.GOLD, 0.75))
		for i in rows.size():
			var span := -REWARD_GAP
			for entry in rows[i]:
				span += float(entry.width) + REWARD_GAP
			var x := middle - span / 2.0
			var y := 59.0 + i * REWARD_ROW
			for entry in rows[i]:
				_draw_reward_icon(rail, str(entry.text), Vector2(x + 5.0, y + REWARD_ROW / 2.0))
				UiStyle.draw_text(rail, Vector2(x + REWARD_ICON, y + REWARD_ROW / 2.0 + 3.0), str(entry.text), 8, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
				x += float(entry.width) + REWARD_GAP)
	banner.add_child(rail)


func _draw_reward_icon(canvas: Control, text: String, at: Vector2) -> void:
	for item in ItemCatalog.all():
		if text.begins_with(str(item.get("name", "?")) + " ×"):
			UiIcons.draw_item(canvas, str(item.id), Rect2(at - Vector2(6, 6), Vector2(12, 12)))
			return
	if text.ends_with(" crowns"):
		UiStyle.draw_glyph(canvas, "coin", at, 4.0, UiStyle.GOLD_BRIGHT)
	elif text == "Party fully restored":
		UiStyle.draw_glyph(canvas, "health", at, 3.6, UiStyle.HP_FILL_LIGHT)
	else:
		UiStyle.draw_crest(canvas, at, 4.4, UiStyle.GOLD_BRIGHT)


func _label(parent: Control, box: Rect2, text: String, font_size: int, colour: Color, weight: String, alignment := HORIZONTAL_ALIGNMENT_CENTER, spacing := 0) -> Label:
	var label := UiStyle.make_label(parent, box, text, font_size, colour, weight, spacing)
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _refresh_choices() -> void:
	_selection.position.y = _choice_top + _cursor * (ROW_HEIGHT + ROW_GAP)
	for i in _choice_labels.size():
		_choice_labels[i].add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT if i == _cursor else UiStyle.TEXT)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if _choices.size() > 1 and (event.is_action_pressed("move_up") or event.is_action_pressed("move_down")):
		_cursor = wrapi(_cursor + 1, 0, _choices.size())
		_refresh_choices()
		AudioRouter.play_sfx("ui", "move")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		_active = false
		get_viewport().set_input_as_handled()
		AudioRouter.play_sfx("ui", "confirm")
		chose.emit(str(_choices[_cursor]))
		acknowledged.emit()
		queue_free()
