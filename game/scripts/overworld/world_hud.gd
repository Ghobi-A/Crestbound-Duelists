extends CanvasLayer
class_name WorldHud
## Exploration HUD: a location plate top-left and a context prompt
## bottom-right. Both plates dissolve into the scene instead of boxing it
## in, so the authored town stays the focus. Quest updates
## (GameState.quest_updated) show briefly under the location plate. The
## field menu is PauseMenu (ui/menu/pause_menu.gd).
const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")
var location_label: Label
var _place: Control
var _place_tween: Tween
var _objective: Label
var _objective_plate: UiPanel
var _quest_mark: Control
var _quest_name: Label               # says which quest, for a moment, when that changes
var _name_tween: Tween
var _followed_id := "?"
var _choices: Array[Dictionary] = []  # quests the HUD could follow
var prompt: HintBar
var _notice: UiPanel
var _notice_label: Label
var _notice_tween: Tween
var _map: Control                    # the minimap, top right (Settings: Minimap)
var _map_place: Dictionary = {}
var _map_at := Vector2(-1, -1)        # where Kai stands, in tiles
var _map_facing := Vector2i.DOWN
var _map_beat := 0
var _map_target := Vector2i(-1, -1)
var _map_hue := QuestMap.MAIN_MARK
var _map_others: Array = []
var _pending_notices: Array[String] = []
var _notice_showing := false
var _caption: Control               # what is said in passing, foot of the screen
var _captions: Array = []           # {speaker, line} still to come
var _caption_speaker := ""
var _caption_lines: Array = []
var _caption_time := 0.0
var _caption_age := 0.0
const CAPTION_WIDTH := 196.0
const CAPTION_FONT_SIZE := 7
const CAPTION_LINE := 9.0
const CAPTION_MIN := 1.3
const CAPTION_PER_WORD := 0.23      # an easy reading pace while walking
const NOTICE_SECONDS := 2.6
const NOTICE_WIDTH := 180.0
const NOTICE_PADDING := 6.0
const NOTICE_FONT_SIZE := 6
const NOTICE_LINE_GAP := 1
const HUD_HEIGHT := 12.0
const MAP_SIZE := Vector2(74, 52)     # the minimap, frame and all
const MAP_FRAME := 2.0
const MAP_FOOT := 10.0                 # under it, a pip for each quest to follow
const NAME_SECONDS := 2.6
const MAP_TILE := 3.0                 # canvas pixels to a tile: some 23 by 16 tiles in view
const MAP_PULSE := 1.6                # seconds between the objective's rings
const MAP_MARGIN := 6.0
const OBJECTIVE_WIDTH := 200.0

func _ready() -> void:
	layer = 5
	# After WorldLocation (priority 10) has shown or hidden the HUD this frame.
	process_priority = 20
	var canvas := PresentationLayout.CANVAS
	# The place name shows on arrival, then fades so the world stays clean.
	var plate := Control.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	_place = plate
	plate.add_child(UiDecor.create("fade_left", Rect2(0, 0, 150, HUD_HEIGHT)))
	var mark := UiDecor.create("rule", Rect2(3, HUD_HEIGHT / 2.0 - 2, 6, 4))
	plate.add_child(mark)
	location_label = UiStyle.make_label(plate, Rect2(12, 1.8, 136, 9), "", 6, UiStyle.GOLD_BRIGHT, UiStyle.DISPLAY, 1)
	_objective_plate = UiPanel.create(Vector2(6, HUD_HEIGHT + 3), Vector2(186, 14), UiStyle.NEUTRAL, false)
	_objective_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_objective_plate)
	_quest_mark = Control.new()
	_quest_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_mark.position = Vector2(8.5, 7)
	_quest_mark.draw.connect(_draw_quest_mark)
	_objective_plate.add_child(_quest_mark)
	_quest_name = UiStyle.make_label(_objective_plate, Rect2(16, 1, 166, 8), "", 6, UiStyle.GOLD, UiStyle.INTERFACE)
	_quest_name.visible = false
	_objective = UiStyle.make_label(_objective_plate, Rect2(16, 1, 166, 12), "", 7, UiStyle.TEXT, UiStyle.INTERFACE)
	_objective.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_objective_plate.visible = false
	_notice = UiPanel.create(Vector2(6, HUD_HEIGHT + 3), Vector2(NOTICE_WIDTH, 20), UiStyle.NEUTRAL, false)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.modulate.a = 0.0
	add_child(_notice)
	_notice_label = UiStyle.make_label(_notice, Rect2(NOTICE_PADDING, NOTICE_PADDING, NOTICE_WIDTH - 2 * NOTICE_PADDING, 8), "", NOTICE_FONT_SIZE, UiStyle.TEXT, UiStyle.MEDIUM)
	_notice_label.add_theme_constant_override("line_spacing", NOTICE_LINE_GAP)
	_map = Control.new()
	_map.size = MAP_SIZE + Vector2(0, MAP_FOOT)
	_map.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_map.accept_event()
			follow_next(1))                # a click, or a tap on a phone
	_map.position = Vector2(canvas.x - MAP_SIZE.x - MAP_MARGIN, MAP_MARGIN)
	_map.clip_contents = true
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_map.draw.connect(_draw_minimap)
	add_child(_map)
	_caption = Control.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.modulate.a = 0.0
	_caption.draw.connect(_draw_caption)
	add_child(_caption)
	GameState.quest_updated.connect(_on_quest_updated)
	refresh_objective()
	add_child(UiDecor.create("fade_right", Rect2(canvas.x - 150, canvas.y - HUD_HEIGHT, 150, HUD_HEIGHT)))
	prompt = HintBar.create(self, Rect2(canvas.x - 150, canvas.y - HUD_HEIGHT, 144, HUD_HEIGHT), [["cancel", "Menu"]], HORIZONTAL_ALIGNMENT_RIGHT)

func show_context(verb: String) -> void:
	# The action you can take right now leads, lit; the menu stays behind it.
	prompt.colour = UiStyle.TEXT if verb != "" else UiStyle.TEXT_DIM
	var items: Array = [["cancel", "Menu"]]
	if verb != "":
		items.push_front(["interact", verb])
	elif not GameState.has_flag("has_run") and not InputDevice.touch_pad():
		items.push_front(["run", "Hold to run"])   # until he has tried it once
	elif _choices.size() > 1 and not GameState.has_flag("has_switched_quest") and not InputDevice.touch_pad():
		items.push_front(["member", "Follow another quest"])
	prompt.set_items(items)
	prompt.queue_redraw()

func _on_quest_updated(_quest_id: String, text: String) -> void:
	# Most quest flags are set mid-conversation, while the HUD is hidden:
	# hold each line until the HUD is back, so it is seen and heard.
	_pending_notices.append(text)
	refresh_objective()


func follow_next(step: int) -> void:
	## The HUD and the minimap turn to the next quest under way.
	if not QuestMap.follow_next(step):
		return
	GameState.set_flag("has_switched_quest")
	AudioRouter.play_sfx("ui", "move", -4.0)
	refresh_objective()


func _unhandled_input(event: InputEvent) -> void:
	# Not while a conversation or the menu is up: the HUD is hidden then.
	var step := int(event.is_action_pressed("member_next")) - int(event.is_action_pressed("member_prev"))
	if visible and step != 0 and not event.is_echo():
		get_viewport().set_input_as_handled()
		follow_next(step)


func show_location(place_name: String) -> void:
	## Arrival title: the place's name for a moment, then nothing.
	location_label.text = place_name
	if _place_tween:
		_place_tween.kill()
	_place.modulate.a = 1.0
	_place_tween = create_tween()
	_place_tween.tween_interval(2.5)
	_place_tween.tween_property(_place, "modulate:a", 0.0, 0.8)


func show_map(place: Dictionary, at: Vector2, facing: Vector2i) -> void:
	## Called every frame with where Kai stands, in tiles. A room you can see
	## all of needs no map.
	var rows: Array = place.get("rows", [])
	_map.visible = bool(ComfortSettings.value("minimap")) and not rows.is_empty() and str(rows[0]).length() > 22
	if not _map.visible:
		return
	if str(place.get("id", "")) != str(_map_place.get("id", "")):
		_map_place = place
		_aim_minimap()
	# It moves as Kai does; standing still, only the objective's ring does.
	var beat := int(Time.get_ticks_msec() / 60.0)
	if at != _map_at or facing != _map_facing or (beat != _map_beat and _map_target.x >= 0):
		_map_at = at
		_map_facing = facing
		_map_beat = beat
		_map.queue_redraw()


func _aim_minimap() -> void:
	var quest := QuestMap.followed_quest()
	_map_hue = QuestMap.hue(quest)
	_map.mouse_filter = Control.MOUSE_FILTER_STOP if _choices.size() > 1 else Control.MOUSE_FILTER_IGNORE
	if _map_place.is_empty():
		return
	var goal := QuestMap.destination(quest)
	_map_target = QuestMap.local_waypoint(goal) if not goal.is_empty() else Vector2i(-1, -1)
	_map_others = QuestMap.other_marks(quest, str(_map_place.get("id", "")))
	_map.queue_redraw()


func _draw_minimap() -> void:
	if _map_place.is_empty():
		return
	var plate := Rect2(Vector2.ZERO, MAP_SIZE)
	var pulse := fmod(Time.get_ticks_msec() / 1000.0, MAP_PULSE) / MAP_PULSE
	_map.draw_rect(plate, Color(0.04, 0.06, 0.09, 0.9))
	QuestMap.draw_view(_map, plate.grow(-MAP_FRAME), _map_place, _map_at, MAP_TILE, _map_at, _map_facing, _map_target, pulse, false, _map_hue, _map_others)
	_map.draw_rect(plate.grow(-0.5), Color(UiStyle.GOLD, 0.75), false, 0.8)
	_map.draw_rect(plate.grow(-MAP_FRAME), Color(0.04, 0.06, 0.09, 0.8), false, 0.7)
	if _choices.size() > 1:
		_draw_choices(Rect2(0, MAP_SIZE.y, MAP_SIZE.x, MAP_FOOT))


func _draw_choices(foot: Rect2) -> void:
	## A pip for each quest under way, the followed one lit, between the keys that turn to another.
	_map.draw_rect(foot, Color(0.04, 0.06, 0.09, 0.72))
	var middle := foot.get_center().y + 0.5
	if InputDevice.touch_pad():
		UiStyle.draw_text(_map, Vector2(4, middle + 1.8), "Tap", 5, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	else:
		UiStyle.draw_key_cap(_map, Vector2(3, middle), InputDevice.cap("member_prev"), "")
		UiStyle.draw_key_cap(_map, Vector2(foot.end.x - 9.4, middle), InputDevice.cap("member_next"), "")
	var gap := minf(6.5, 46.0 / _choices.size())
	var followed := QuestMap.followed_quest()
	for i in _choices.size():
		var at := Vector2(foot.get_center().x + (i - (_choices.size() - 1) * 0.5) * gap, middle)
		var lit := _choices[i] == followed
		QuestMap.draw_diamond(_map, at, 2.0 if lit else 1.2, QuestMap.hue(_choices[i]) if lit else Color(QuestMap.hue(_choices[i]), 0.55))


func say(speaker: String, lines: Array) -> void:
	## Something said in passing: captions over the world, read while walking.
	## They wait for a conversation or a menu to close, and never hold Kai up.
	for line in lines:
		_captions.append({"speaker": speaker, "line": str(line)})


func _show_caption() -> void:
	if _captions.is_empty():
		return
	var next: Dictionary = _captions.pop_front()
	var name_width := UiStyle.text_width(str(next.speaker), CAPTION_FONT_SIZE, UiStyle.DISPLAY)
	_caption_lines = UiStyle.wrap(str(next.line), CAPTION_WIDTH, CAPTION_FONT_SIZE, UiStyle.MEDIUM)
	_caption_speaker = str(next.speaker)
	var wide := name_width
	for line in _caption_lines:
		wide = maxf(wide, UiStyle.text_width(line, CAPTION_FONT_SIZE, UiStyle.MEDIUM))
	var tall := _caption_lines.size() * CAPTION_LINE + (CAPTION_LINE if _caption_speaker != "" else 0.0) + 7.0
	_caption.size = Vector2(wide + 18.0, tall)
	_caption.position = Vector2((PresentationLayout.CANVAS.x - _caption.size.x) / 2.0, PresentationLayout.CANVAS.y - HUD_HEIGHT - 4.0 - tall).round()
	_caption.queue_redraw()
	_caption_time = CAPTION_MIN + str(next.line).split(" ").size() * CAPTION_PER_WORD
	_caption_age = 0.0


func _draw_caption() -> void:
	var middle := _caption.size.x / 2.0
	# Ink that thins out to either side, so the road shows round the words.
	for side in [-1.0, 1.0]:
		var edge: float = middle + side * (middle + 14.0)
		_caption.draw_polygon(PackedVector2Array([Vector2(middle, 0), Vector2(edge, 0), Vector2(edge, _caption.size.y), Vector2(middle, _caption.size.y)]),
			PackedColorArray([Color(0.03, 0.05, 0.08, 0.78), Color(0.03, 0.05, 0.08, 0.0), Color(0.03, 0.05, 0.08, 0.0), Color(0.03, 0.05, 0.08, 0.78)]))
	var y := 8.5
	if _caption_speaker != "":
		UiStyle.draw_text(_caption, Vector2(0, y), _caption_speaker, CAPTION_FONT_SIZE, UiStyle.GOLD_BRIGHT, _caption.size.x, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.DISPLAY)
		y += CAPTION_LINE
	for line in _caption_lines:
		UiStyle.draw_text(_caption, Vector2(0, y), line, CAPTION_FONT_SIZE, UiStyle.TEXT, _caption.size.x, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.MEDIUM)
		y += CAPTION_LINE


func _run_captions(delta: float) -> void:
	if not visible:
		return
	if _caption_time <= 0.0:
		_caption.modulate.a = 0.0
		_show_caption()
		return
	_caption_age += delta
	_caption_time -= delta
	_caption.modulate.a = minf(clampf(_caption_age / 0.18, 0.0, 1.0), clampf(_caption_time / 0.3, 0.0, 1.0))


func _draw_quest_mark() -> void:
	# The Crest for the story; an errand has its map mark.
	if _map_hue == QuestMap.MAIN_MARK:
		UiStyle.draw_crest(_quest_mark, Vector2.ZERO, 5.0, UiStyle.accent_color(UiStyle.NEUTRAL))
	else:
		QuestMap.draw_diamond(_quest_mark, Vector2.ZERO, 3.0, _map_hue)


func _name_quest(quest: Dictionary) -> void:
	## Opens the objective's plate by a line, for which quest this is.
	if _name_tween:
		_name_tween.kill()
	_quest_name.text = QuestMap.title(quest)
	_quest_name.add_theme_color_override("font_color", QuestMap.hue(quest).lightened(0.15))
	_set_named(1.0)
	_name_tween = create_tween()
	_name_tween.tween_interval(NAME_SECONDS)
	_name_tween.tween_method(_set_named, 1.0, 0.0, 0.25)


func _set_named(amount: float) -> void:
	_quest_name.visible = amount > 0.0
	_quest_name.modulate.a = amount
	_objective.position.y = 1.0 + 7.0 * amount
	_objective_plate.custom_minimum_size.y = 14.0 + 7.0 * amount
	_objective_plate.size.y = _objective_plate.custom_minimum_size.y
	_quest_mark.position.y = _objective_plate.size.y / 2.0
	_objective_plate.queue_redraw()
	_notice.position.y = HUD_HEIGHT + (_objective_plate.size.y + 5.0 if _objective_plate.visible else 3.0)


func refresh_objective() -> void:
	_choices = QuestMap.followable()
	_aim_minimap()
	_quest_mark.queue_redraw()
	var quest := QuestMap.followed_quest()
	var objective := QuestMap.objective(quest)
	_objective_plate.visible = not objective.is_empty()
	_objective.text = str(objective.get("text", ""))
	# The plate is only as long as its sentence, so it hides less of the town.
	_objective.size.x = minf(OBJECTIVE_WIDTH, maxf(UiStyle.text_width(_objective.text, 7, UiStyle.INTERFACE), UiStyle.text_width(QuestMap.title(quest), 6, UiStyle.INTERFACE) + 2.0 if _choices.size() > 1 else 0.0) + 2.0)
	_objective_plate.custom_minimum_size = Vector2(_objective.size.x + 21.0, _objective_plate.custom_minimum_size.y)
	_objective_plate.size = _objective_plate.custom_minimum_size
	_objective_plate.queue_redraw()
	_notice.position.y = HUD_HEIGHT + (_objective_plate.size.y + 5.0 if _objective_plate.visible else 3.0)
	# Turned to another quest, by the player or by the story: say which.
	var id := str(quest.get("id", ""))
	if id != _followed_id and _followed_id != "?":
		_name_quest(quest)
	_followed_id = id


func _process(delta: float) -> void:
	_run_captions(delta)
	if _notice_showing or _pending_notices.is_empty() or not visible:
		return
	_show_notice(_pending_notices.pop_front())


func _show_notice(text: String) -> void:
	## A journal entry changed: a line under the location plate, then gone.
	_notice_showing = true
	var lines := UiStyle.wrap(text, NOTICE_WIDTH - 2 * NOTICE_PADDING, NOTICE_FONT_SIZE, UiStyle.MEDIUM)
	var line_height := ceilf(UiStyle.font(UiStyle.MEDIUM).get_height(NOTICE_FONT_SIZE))
	_notice_label.text = "\n".join(lines)
	_notice_label.size.y = lines.size() * line_height + (lines.size() - 1) * NOTICE_LINE_GAP
	_notice.size.y = _notice_label.size.y + 2 * NOTICE_PADDING
	_notice.queue_redraw()
	_notice.modulate.a = 1.0
	AudioRouter.play_sfx("ui", "quest")
	_notice_tween = create_tween()
	_notice_tween.tween_interval(NOTICE_SECONDS)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.5)
	_notice_tween.tween_callback(func() -> void: _notice_showing = false)
