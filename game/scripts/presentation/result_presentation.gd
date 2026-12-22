class_name ResultPresentation
extends CanvasLayer
## Dedicated result beat with optional authored ornament and geometric fallback.

signal acknowledged
## "continue", "retry" or "give_up" (retry choices only after a defeat
## in a battle that allows it).
signal chose(choice: String)

const WIDTH := 174.0
const INSET := 12.0
const ROW_HEIGHT := 14.0
const ROW_GAP := 3.0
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
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.031, 0.048, 0.85)
	shade.size = PresentationLayout.CANVAS
	add_child(shade)
	var key := "victory" if victory else "defeat"
	_choices = ["retry", "give_up"] if not victory and can_retry else ["continue"]
	var weak := GameState.weak_retry() if _choices.size() > 1 else {}
	if not weak.is_empty():
		# Retrying from a sliver of HP repeats the loss: lead with recovery.
		_choice_top = 58.0
		_cursor = 1
	var reward_lines := PackedStringArray()
	if victory:
		for reward in rewards:
			reward_lines.append_array(UiStyle.wrap(str(reward), WIDTH - INSET * 2, 7, UiStyle.MEDIUM))
	var footer_y := 33.0
	if not reward_lines.is_empty():
		footer_y = 45.0 + reward_lines.size() * 10.0
	elif _choices.size() > 1:
		footer_y = _choice_top + _choices.size() * (ROW_HEIGHT + ROW_GAP) + 1
	elif not victory:
		footer_y = 48.0
	var size := Vector2(WIDTH, footer_y + 17)
	var origin := ((PresentationLayout.CANVAS - size) / 2.0).round()
	var banner := UiPanel.create(origin, size, UiStyle.COMMAND if victory else UiStyle.NEUTRAL)
	add_child(banner)
	var ink := UiStyle.GOLD_BRIGHT if victory else UiStyle.TEXT
	var path := "res://assets/ui/results/%s.png" % key
	if ResourceLoader.exists(path):
		var ornament := TextureRect.new()
		ornament.texture = load(path)
		PresentationLayout.texture_box(ornament, Rect2(INSET, 8, 17, 17))
		banner.add_child(ornament)
	_label(banner, Rect2(0, 7, WIDTH, 22), key.to_upper(), 15, ink, UiStyle.DISPLAY)
	banner.with_divider(30)
	if not victory:
		_label(banner, Rect2(0, 34, WIDTH, 10), "Retry keeps your pre-battle HP and items." if can_retry else "The party has fallen", 7, UiStyle.TEXT_DIM, UiStyle.REGULAR)
	if not weak.is_empty():
		_label(banner, Rect2(0, 44, WIDTH, 10), "%s began this fight at %d / %d HP." % [weak.name, weak.hp, weak.max], 7, UiStyle.HP_LOW, UiStyle.MEDIUM)
	if not reward_lines.is_empty():
		_label(banner, Rect2(INSET, 34, WIDTH - INSET * 2, 10), "Rewards", 6, UiStyle.GOLD, UiStyle.SEMIBOLD, HORIZONTAL_ALIGNMENT_LEFT)
		for i in reward_lines.size():
			_label(banner, Rect2(INSET, 44 + i * 10, WIDTH - INSET * 2, 10), reward_lines[i], 7, UiStyle.TEXT, UiStyle.MEDIUM, HORIZONTAL_ALIGNMENT_LEFT)
	if _choices.size() > 1:
		_selection = UiDecor.create("selection", Rect2(INSET, _choice_top, WIDTH - INSET * 2, ROW_HEIGHT))
		banner.add_child(_selection)
		for i in _choices.size():
			var row_y := _choice_top + i * (ROW_HEIGHT + ROW_GAP)
			_choice_labels.append(_label(banner, Rect2(INSET + 6, row_y, WIDTH - INSET * 2 - 12, ROW_HEIGHT),
				"Retry the battle" if i == 0 else _exit_label(), 9, UiStyle.TEXT, UiStyle.INTERFACE, HORIZONTAL_ALIGNMENT_LEFT))
		_refresh_choices()
	var hints := [["move_v", "Choose"], ["interact", "Confirm"]] if _choices.size() > 1 else [["interact", "Continue"]]
	var footer := HintBar.create(banner, Rect2(INSET, footer_y, WIDTH - INSET * 2, 14), hints)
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


func _label(parent: Control, box: Rect2, text: String, font_size: int, colour: Color, weight: String, alignment := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := UiStyle.make_label(parent, box, text, font_size, colour, weight)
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
