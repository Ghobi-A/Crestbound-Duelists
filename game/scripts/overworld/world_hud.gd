extends CanvasLayer
class_name WorldHud
## Exploration HUD: a location plate top-left, a context prompt bottom-right
## and the pause menu. Both plates dissolve into the scene instead of
## boxing it in, so the authored town stays the focus. Quest updates
## (GameState.quest_updated) show briefly under the location plate.
const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")
var location_label: Label
var _place: Control
var _place_tween: Tween
var _objective: Label
var _objective_plate: UiPanel
var prompt: HintBar
var menu: UiPanel
var _scrim: ColorRect
var menu_status: Label
var _menu_rows: Array[Label] = []
var _menu_band: UiDecor
var _notice: UiPanel
var _notice_label: Label
var _notice_tween: Tween
var _pending_notices: Array[String] = []
var _notice_showing := false
const NOTICE_SECONDS := 2.6
const NOTICE_WIDTH := 180.0
const NOTICE_PADDING := 6.0
const NOTICE_FONT_SIZE := 6
const NOTICE_LINE_GAP := 1
const MENU_SIZE := Vector2(150, 110)
const MENU_PADDING := 10.0
const HUD_HEIGHT := 12.0
const ROW_TOP := 22.0
const ROW_HEIGHT := 11.0
const CHOICES := ["Resume", "Save game", "Inventory", "Graphics", "Title screen"]
const GRAPHICS_ROW := 3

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
	# The marker is the atlas's objective icon: the UI fonts carry no ◆ glyph.
	var marker := TextureRect.new()
	marker.texture = UiIcons.make_texture("objective")
	marker.position = Vector2(5, 3.5)
	marker.size = Vector2(7, 7)
	marker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	marker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	marker.modulate = UiStyle.GOLD_BRIGHT
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_plate.add_child(marker)
	_objective = UiStyle.make_label(_objective_plate, Rect2(15, 1, 166, 12), "", 7, UiStyle.GOLD_BRIGHT, UiStyle.MEDIUM)
	_objective.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_objective_plate.visible = false
	_notice = UiPanel.create(Vector2(6, HUD_HEIGHT + 3), Vector2(NOTICE_WIDTH, 20), UiStyle.NEUTRAL, false)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.modulate.a = 0.0
	add_child(_notice)
	_notice_label = UiStyle.make_label(_notice, Rect2(NOTICE_PADDING, NOTICE_PADDING, NOTICE_WIDTH - 2 * NOTICE_PADDING, 8), "", NOTICE_FONT_SIZE, UiStyle.TEXT, UiStyle.MEDIUM)
	_notice_label.add_theme_constant_override("line_spacing", NOTICE_LINE_GAP)
	GameState.quest_updated.connect(_on_quest_updated)
	refresh_objective()
	add_child(UiDecor.create("fade_right", Rect2(canvas.x - 150, canvas.y - HUD_HEIGHT, 150, HUD_HEIGHT)))
	prompt = HintBar.create(self, Rect2(canvas.x - 150, canvas.y - HUD_HEIGHT, 144, HUD_HEIGHT), [["cancel", "Menu"]], HORIZONTAL_ALIGNMENT_RIGHT)
	_scrim = ColorRect.new()
	_scrim.color = Color(0.02, 0.03, 0.06, 0.62)
	_scrim.size = canvas
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.visible = false
	add_child(_scrim)
	menu = UiPanel.create(((canvas - MENU_SIZE) / 2).round(), MENU_SIZE, UiStyle.COMMAND).with_divider(15)
	add_child(menu)
	var title := UiStyle.make_label(menu, Rect2(0, 4, MENU_SIZE.x, 9), "PAUSED", 6, UiStyle.GOLD_BRIGHT, UiStyle.MEDIUM, 2)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_band = UiDecor.create("selection", Rect2(MENU_PADDING + 6, ROW_TOP, MENU_SIZE.x - 2 * MENU_PADDING - 8, ROW_HEIGHT - 2))
	menu.add_child(_menu_band)
	for i in CHOICES.size():
		var row := UiStyle.make_label(menu, Rect2(MENU_PADDING + 11, ROW_TOP + i * ROW_HEIGHT, 110, ROW_HEIGHT - 2), CHOICES[i], 6, UiStyle.TEXT, UiStyle.MEDIUM)
		row.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_menu_rows.append(row)
	menu_status = UiStyle.make_label(menu, Rect2(MENU_PADDING, 80, MENU_SIZE.x - 2 * MENU_PADDING, 8), "", 5, UiStyle.TEXT_DIM)
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HintBar.create(menu, Rect2(MENU_PADDING, 95, MENU_SIZE.x - 2 * MENU_PADDING, 10), [["interact", "Select"], ["cancel", "Return"]])
	menu.visible = false

func show_context(verb: String) -> void:
	# The action you can take right now leads, lit; the menu stays behind it.
	prompt.colour = UiStyle.TEXT if verb != "" else UiStyle.TEXT_DIM
	prompt.set_items([["interact", verb], ["cancel", "Menu"]] if verb != "" else [["cancel", "Menu"]])
	prompt.queue_redraw()

func show_menu(cursor: int, status: String) -> void:
	_scrim.visible = true
	menu.visible = true
	var selected := clampi(cursor, 0, CHOICES.size() - 1)
	_menu_band.position.y = ROW_TOP + selected * ROW_HEIGHT
	for i in _menu_rows.size():
		_menu_rows[i].add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT if i == selected else UiStyle.TEXT_DIM)
	_menu_rows[GRAPHICS_ROW].text = "Graphics: " + GraphicsSettings.preset().capitalize()
	menu_status.text = status


func hide_menu() -> void:
	menu.visible = false
	_scrim.visible = false


func _on_quest_updated(_quest_id: String, text: String) -> void:
	# Most quest flags are set mid-conversation, while the HUD is hidden:
	# hold each line until the HUD is back, so it is seen and heard.
	_pending_notices.append(text)
	refresh_objective()


func show_location(place_name: String) -> void:
	## Arrival title: the place's name for a moment, then nothing.
	location_label.text = place_name
	if _place_tween:
		_place_tween.kill()
	_place.modulate.a = 1.0
	_place_tween = create_tween()
	_place_tween.tween_interval(2.5)
	_place_tween.tween_property(_place, "modulate:a", 0.0, 0.8)


func refresh_objective() -> void:
	var quest: Dictionary = GameData.datasets.get("quests", {}).get(GameState.tracked_quest_id, {})
	_objective_plate.visible = not quest.is_empty() and GameState.quest_state(quest) == "active"
	var objective := QuestMap.objective(quest) if _objective_plate.visible else QuestMap.story_hint()
	_objective_plate.visible = not objective.is_empty()
	_objective.text = str(objective.get("text", ""))
	_notice.position.y = HUD_HEIGHT + (19 if _objective_plate.visible else 3)


func _process(_delta: float) -> void:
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
