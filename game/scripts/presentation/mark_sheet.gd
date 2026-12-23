class_name MarkSheet
extends CanvasLayer
## An examiner's report after a marked bout: what was judged, how it went, and
## what they had to say. It is written out line by line, as a clerk would, and
## it says "concluded" rather than won or lost, because the story goes on
## either way. Rows come from BattleMarks.evaluate().

signal chose(choice: String)   # always "continue"

const LEFT := 40.0
const RIGHT := 280.0
const TOP := 58.0
const ROW := 17.0
const LINE_X := 96.0
const STAMP := 0.34            # seconds between rows
const INK := {"good": UiStyle.GOLD_BRIGHT, "fair": UiStyle.TEXT, "poor": UiStyle.HP_LOW}
const PIPS := {"good": 3, "fair": 2, "poor": 1}

var _sheet: Dictionary = {}
var _rewards: Array = []
var _written := 0              # rows on the page so far
var _done := false
var _page: Control
var _footer: HintBar


func show_sheet(sheet: Dictionary, rewards: Array) -> void:
	layer = 20
	_sheet = sheet
	_rewards = rewards
	var shade := ColorRect.new()
	shade.size = PresentationLayout.CANVAS
	shade.color = UiStyle.OBSIDIAN
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if GraphicsSettings.preset() != GraphicsSettings.LOW:
		var look := ShaderMaterial.new()
		look.shader = preload("res://scripts/presentation/result_backdrop.gdshader")
		look.set_shader_parameter("victory", true)
		look.set_shader_parameter("drift", 0.0 if ComfortSettings.impact() <= 0.0 else 1.0)
		shade.material = look
	add_child(shade)
	_page = Control.new()
	_page.size = PresentationLayout.CANVAS
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_page)
	add_child(_page)
	_footer = HintBar.create(_page, Rect2(110, 162, 100, 14), [["interact", "Continue"]])
	_footer.colour = UiStyle.TEXT
	_footer.visible = false
	shade.modulate.a = 0.0
	_page.modulate.a = 0.0
	var enter := create_tween().set_parallel(true)
	enter.tween_property(shade, "modulate:a", 1.0, 0.2)
	enter.tween_property(_page, "modulate:a", 1.0, 0.25)
	AudioRouter.play_music(str(sheet.get("music", "civara")), 0.6)
	await enter.finished
	for row in _sheet.rows:
		await get_tree().create_timer(STAMP).timeout
		if _done or not is_inside_tree():
			return
		_written += 1
		AudioRouter.play_sfx("ui", "confirm" if str(row.grade) == "good" else "move")
		_page.queue_redraw()
	await get_tree().create_timer(STAMP).timeout
	if is_inside_tree():
		_finish_writing()


func _finish_writing() -> void:
	if _done:
		return
	_done = true
	_written = _sheet.rows.size()
	_footer.visible = true
	if bool(_sheet.get("commended", false)):
		AudioRouter.play_sfx("ui", "unlock")
	_page.queue_redraw()


func _draw_page() -> void:
	var middle := PresentationLayout.CANVAS.x / 2.0
	UiStyle.draw_crest(_page, Vector2(middle, 13), 8.0, UiStyle.GOLD)
	_centred("BOUT CONCLUDED", 34, 15, UiStyle.GOLD_BRIGHT, UiStyle.DISPLAY, 2.0)
	for side in [-1.0, 1.0]:
		UiStyle.draw_fade(_page, Vector2(middle, 40), side * 104.0, UiStyle.GOLD)
	UiStyle.draw_ornament(_page, Vector2(middle, 40), 2.2, UiStyle.GOLD_BRIGHT)
	_centred("%s   ·   %s" % [str(_sheet.title), str(_sheet.examiner)], 50, 7, UiStyle.TEXT_DIM, UiStyle.INTERFACE)
	for i in _written:
		var row: Dictionary = _sheet.rows[i]
		var y := TOP + i * ROW
		var ink: Color = INK[str(row.grade)]
		_page.draw_rect(Rect2(LEFT, y, RIGHT - LEFT, ROW - 2.0), Color(UiStyle.OBSIDIAN, 0.42))
		UiStyle.draw_text(_page, Vector2(LEFT + 6, y + 10), str(row.label).to_upper(), 6, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE, 0.6)
		UiStyle.draw_text(_page, Vector2(LINE_X, y + 10.5), str(row.line), 8, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.SERIF)
		for pip in 3:
			var at := Vector2(RIGHT - 24.0 + pip * 8.0, y + 7.5)
			if pip < int(PIPS[str(row.grade)]):
				UiStyle.draw_ornament(_page, at, 2.6, ink)
			else:
				_page.draw_circle(at, 0.9, Color(UiStyle.TEXT_FAINT, 0.8), true, -1.0, true)
	if not _done:
		return
	var y: float = TOP + _sheet.rows.size() * ROW + 13.0
	var remark := str(_sheet.get("remark", ""))
	if remark != "":
		_centred("“%s”" % remark, y, 9, UiStyle.GOLD_BRIGHT if bool(_sheet.commended) else UiStyle.TEXT, UiStyle.SERIF)
		y += 13.0
	if not _rewards.is_empty():
		_centred("   ·   ".join(_rewards), y, 7, UiStyle.TEXT_DIM, UiStyle.INTERFACE)


func _centred(text: String, y: float, size: int, colour: Color, weight: String, tracking := 0.0) -> void:
	var width := UiStyle.text_width(text, size, weight, tracking)
	UiStyle.draw_text(_page, Vector2((PresentationLayout.CANVAS.x - width) / 2.0, y), text, size, colour, -1, HORIZONTAL_ALIGNMENT_LEFT, weight, tracking)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or _page == null or _page.modulate.a < 0.99:
		return
	get_viewport().set_input_as_handled()
	if not _done:
		_finish_writing()   # a second press reads the whole sheet at once
		return
	set_process_unhandled_input(false)
	AudioRouter.play_sfx("ui", "confirm")
	chose.emit("continue")
	queue_free()
