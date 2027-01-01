extends CanvasLayer
class_name DialogueBox
## Minimal reusable data-driven dialogue box.
##
## Dialogue files are JSON: { "key": [ {"speaker": "...", "lines": [...],
## "portrait": "..."} ] }. A key maps to a sequence of entries (a short
## conversation); each entry has a speaker and one or more lines.
## "portrait" is optional and names a sprite_key under assets/portraits/;
## "expression" selects neutral/determined/injured/surprised/intense and
## gracefully falls back to neutral when that authored crop is unavailable.
## (e.g. "elara", "townsfolk/farmboy") — an entry with no portrait, or one
## naming art that was never authored, just shows text at full width, so
## adding a portrait later is additive and never required. Advance with
## the interact action. Emits dialogue_finished(key) when the sequence ends.
##
## Text reveals letter by letter. Confirm (or Back) first completes the
## reveal, and the next press advances, so a line is never skipped unread.
## A conversation whose first entry sets "staging": "scene" is an authored
## story scene: StoryStage softens the location into a backdrop and stands
## the speakers up large (Kai left, the others right, facing him), and the
## panel grows into a nameplate tab over a wider serif text box. Everyday
## talk is staged the same way as soon as its speaker has a painting.
## An entry with "arrives": true keeps its speaker off the stage until then,
## and "shows": [portrait ids] on narration brings in the people it describes.
## Speakers without large art keep their small portrait inside the panel;
## signs, narration and unpainted passers-by keep the compact box.
##
## Story entries may also carry (Chapter One, StoryDirector):
##   "show_if"  conditions (WorldCatalog.condition_met), checked when the
##              conversation starts: one NPC conversation can hold a variant
##              for each point in the story without its own effects
##              revealing the next variant early;
##   "effects"  StoryDirector effects, applied once its last line is read;
##   "choices"  [{"label", "next"?, "effects"?, "show_if"?}] offered under
##              the last line; "next" continues with another conversation.
##              Answers that are Crests open CrestPreview in place of the list.

signal dialogue_finished(key: String)
signal choice_made(label: String)
signal entry_shown(entries: Array, index: int)   # a speaker begins (SceneCompany brings them over)

const PORTRAIT_PATH := "res://assets/portraits/%s/neutral.png"
const PORTRAIT_SIZE := Vector2(34, 38)
const PORTRAIT_MARGIN := Vector2(4, 3)
const TEXT_MARGIN_RIGHT := 6.0

const HURRY_AFTER := 0.35     # seconds Back is held before talk runs on by itself
const HURRY_PACE := 0.07      # then this long a page
const PUNCTUATION_PAUSE := 0.1  # extra seconds after . , ! ? ; : and dashes
const STORY_PANEL_RECT := Rect2(8, 126, 304, 50)
const STORY_TEXT_RECT := Rect2(10, 6, 284, 32)
const STORY_FONT_SIZE := 8
const STORY_TAB_HEIGHT := 11.0
const TAB_MARK := 13.0         # the crest at the nameplate's left

var active := false
var staged := false
var revealing := false

var _dialogue_data: Dictionary = {}
var _current_key := ""
var _entries: Array = []
var _entry_index := 0
var _line_index := 0
var _pages: Array[String] = []
var _page_index := 0

var _panel: UiPanel
var _panel_backing: ColorRect   # solid behind a staged panel, so the cast never ghosts through the words
var _portrait: TextureRect
var _portrait_frame: UiPanel
var _nameplate: ColorRect
var _speaker_label: Label
var _text_label: Label
var _advance_hint: HintBar
var _stage: StoryStage
var _tab: UiPanel
var _tab_label: Label
var _reveal := 0.0
var _pause := 0.0
var _next_blip_character := 1
var _held := 0.0             # how long Back has been down
var _speaker_key := ""
var _choices: Array = []     # the offered choices while the player decides
var _choice_index := 0
var _choice_box: Control
var _crests: CrestPreview      # stands in for the list when the answers are Crests
var _crest_hint: HintBar


func _ready() -> void:
	layer = 10
	_panel = UiPanel.create(PresentationLayout.DIALOGUE_RECT.position, PresentationLayout.DIALOGUE_RECT.size, UiStyle.COMMAND)
	_panel.clip_contents = true
	_panel_backing = ColorRect.new()
	_panel_backing.color = Color(UiStyle.SURFACE_INNER, 1.0)
	_panel_backing.position = STORY_PANEL_RECT.position + Vector2.ONE
	_panel_backing.size = STORY_PANEL_RECT.size - Vector2.ONE * 2.0
	_panel_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_backing.visible = false
	add_child(_panel_backing)
	add_child(_panel)

	_portrait_frame = UiPanel.create(PresentationLayout.PORTRAIT_RECT.position - Vector2(1, 1), PresentationLayout.PORTRAIT_RECT.size + Vector2(2, 2), UiStyle.NEUTRAL, false)
	_portrait_frame.visible = false
	_panel.add_child(_portrait_frame)
	_portrait = TextureRect.new()
	PresentationLayout.texture_box(_portrait, PresentationLayout.PORTRAIT_RECT)
	_portrait.visible = false
	_panel.add_child(_portrait)
	# Speaker plate: gold spaced capitals over a short hairline rule.
	_nameplate = ColorRect.new()
	_nameplate.color = Color(UiStyle.GOLD, 0.5)
	_nameplate.position = Vector2(6, 11.5)
	_nameplate.size = Vector2(80, UiStyle.HAIR)
	_nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_nameplate)

	_speaker_label = UiStyle.make_label(_panel, Rect2(7, 3, 280, 8), "", 6, UiStyle.GOLD_BRIGHT, UiStyle.MEDIUM, 1)
	_speaker_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	_text_label = UiStyle.make_label(_panel, Rect2(6, PresentationLayout.TEXT_TOP, 280, PresentationLayout.TEXT_HEIGHT), "", PresentationLayout.DIALOGUE_FONT_SIZE, UiStyle.TEXT)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.add_theme_constant_override("line_spacing", PresentationLayout.DIALOGUE_LINE_GAP)

	_advance_hint = HintBar.create(_panel, Rect2(0, 0, 65, 8), [["cancel", "Hold: skip"], ["interact", "Continue"]], HORIZONTAL_ALIGNMENT_RIGHT)
	_advance_hint.visible = false

	# Story staging sits under the panel; the nameplate tab rides above it.
	_stage = StoryStage.new()
	add_child(_stage)
	move_child(_stage, 0)
	_tab = UiPanel.create(Vector2.ZERO, Vector2(60, STORY_TAB_HEIGHT), UiStyle.COMMAND, false)
	_tab.visible = false
	add_child(_tab)
	_tab.add_child(UiDecor.create("mark", Rect2(4, 2, 7, 7)))
	_tab_label = UiStyle.make_label(_tab, Rect2(TAB_MARK, 1, 60, STORY_TAB_HEIGHT - 2), "", 7, UiStyle.GOLD_BRIGHT, UiStyle.DISPLAY)
	_tab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tab_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_choice_box = Control.new()
	_choice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_box.visible = false
	_choice_box.draw.connect(_draw_choices)
	add_child(_choice_box)
	_crests = CrestPreview.new()
	add_child(_crests)
	_crest_hint = HintBar.create(_panel, Rect2(STORY_PANEL_RECT.size.x - 108, STORY_PANEL_RECT.size.y - 10, 100, 8), [["move_v", "Compare"], ["interact", "Choose"]], HORIZONTAL_ALIGNMENT_RIGHT)
	_crest_hint.visible = false

	visible = false


func load_file(path: String) -> void:
	_dialogue_data = {}
	merge_file(path)


func merge_file(path: String) -> void:
	## Adds another file's conversations (Chapter One keeps its story in
	## chapter_one.json alongside the location's incidental talk).
	if not FileAccess.file_exists(path):
		push_error("Dialogue file not found: %s" % path)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_error("Invalid dialogue JSON in %s: %s" % [path, json.get_error_message()])
		return
	_dialogue_data.merge(json.data, true)


func has_key(key: String) -> bool:
	return _dialogue_data.has(key)


func play(key: String) -> void:
	if active:
		return
	if not _dialogue_data.has(key):
		push_error("Unknown dialogue key '%s'." % key)
		return
	_current_key = key
	if (_dialogue_data[key] as Array).is_empty():
		push_error("DialogueBox: empty conversation " + key)
		return
	_entries = _present(_dialogue_data[key])
	_entry_index = 0
	_line_index = 0
	if _entries.is_empty():
		# Every entry is conditional and none applies: nothing to say.
		_current_key = ""
		dialogue_finished.emit(key)
		return
	active = true
	visible = true
	var scene := str((_entries[0] as Dictionary).get("staging", "")) == "scene"
	staged = scene or _entries.any(func(entry: Dictionary) -> bool:
		var who := str(entry.get("portrait", ""))
		return who != StoryStage.PLAYER and StoryStage.painted(who))
	_layout(staged)
	if staged:
		_stage.begin(_entries)
		if scene:
			AudioRouter.duck(true)
	_show_current_line()


func _layout(story: bool) -> void:
	## Compact box for incidental talk; the wider serif panel for a staged scene.
	var rect := STORY_PANEL_RECT if story else PresentationLayout.DIALOGUE_RECT
	_panel.position = rect.position
	_panel.size = rect.size
	_panel.queue_redraw()
	_panel_backing.visible = story
	_nameplate.visible = not story
	_speaker_label.visible = not story
	_tab.visible = false
	var font_size := STORY_FONT_SIZE if story else PresentationLayout.DIALOGUE_FONT_SIZE
	_text_label.add_theme_font_override("font", UiStyle.font(UiStyle.SERIF if story else UiStyle.REGULAR))
	_text_label.add_theme_font_size_override("font_size", font_size)
	_text_label.position.y = STORY_TEXT_RECT.position.y if story else PresentationLayout.TEXT_TOP
	_text_label.size.y = STORY_TEXT_RECT.size.y if story else PresentationLayout.TEXT_HEIGHT
	_advance_hint.position = rect.size - Vector2(73, 10)
	if not story:
		_stage.clear()


func _font_size() -> int:
	return STORY_FONT_SIZE if staged else PresentationLayout.DIALOGUE_FONT_SIZE


func _text_height() -> float:
	return STORY_TEXT_RECT.size.y if staged else PresentationLayout.TEXT_HEIGHT


func _show_current_line() -> void:
	var entry: Dictionary = _entries[_entry_index]
	_speaker_label.text = str(entry.get("speaker", "")).to_upper()
	var lines: Array = entry.get("lines", [])
	_speaker_key = str(entry.get("portrait", ""))
	if not CrestPreview.offers(entry.get("choices", [])):
		_crests.close()
	if _line_index == 0:
		if staged:
			_stage.enter(_speaker_key, entry.get("shows", []))
		entry_shown.emit(_entries, _entry_index)
	var on_stage := staged and _stage.has_figure(_speaker_key)
	_apply_portrait("" if on_stage else _speaker_key, str(entry.get("expression", "neutral")))
	if staged:
		_stage.focus(_speaker_key)
		_place_tab(str(entry.get("speaker", "")))
	_pages = paginate(str(lines[_line_index]), _text_label.get_theme_font("font"), _font_size(), _text_label.size.x, _text_height())
	_page_index = 0
	_show_page(_pages[0])


func _show_page(text: String) -> void:
	_text_label.text = text
	_text_label.visible_characters = 0
	_reveal = 0.0
	_pause = 0.0
	_next_blip_character = 1
	revealing = true
	_advance_hint.visible = false
	if is_inf(ComfortSettings.text_rate()):
		complete_reveal()
	# Narration reads as a quieter voice than a character's line.
	_text_label.add_theme_color_override("font_color", UiStyle.TEXT if not _speaker_label.text.is_empty() else Color(UiStyle.TEXT, 0.82))


func complete_reveal() -> void:
	_text_label.visible_characters = -1
	revealing = false
	_advance_hint.visible = not is_choosing()


func confirm() -> void:
	## One press of Confirm/Back: finish the line if it is still appearing,
	## otherwise move on.
	if revealing:
		complete_reveal()
	else:
		_advance()


func _process(delta: float) -> void:
	if not active:
		return
	_hurry(delta)
	if not active or not revealing:
		return
	if _pause > 0.0:
		_pause -= delta
		return
	var total := _text_label.get_total_character_count()
	var before := _text_label.visible_characters
	_reveal += delta * ComfortSettings.text_rate()
	var shown := mini(int(_reveal), total)
	if shown > before:
		_text_label.visible_characters = shown
		var character := _text_label.text.substr(shown - 1, 1)
		if shown >= _next_blip_character and character.strip_edges() != "" and not _speaker_label.text.is_empty():
			AudioRouter.play_sfx("ui", "dialogue_blip")
			_next_blip_character = shown + 8
		# Let a clause land before the next begins.
		if shown < total and character in [".", ",", "!", "?", ";", ":", "—"]:
			_pause = PUNCTUATION_PAUSE * minf(1.0, 55.0 / ComfortSettings.text_rate())
			_reveal = float(shown)
	if shown >= total:
		complete_reveal()


func _hurry(delta: float) -> void:
	## Hold Back to run through talk already heard; a question always waits.
	if is_choosing() or not Input.is_action_pressed("cancel"):
		_held = 0.0
		return
	_held += delta
	if _held >= HURRY_AFTER:
		_held -= HURRY_PACE
		complete_reveal()
		_advance()


func _place_tab(speaker: String) -> void:
	## Center the nameplate below its figure, within the dialogue panel.
	_tab.visible = not speaker.is_empty()
	if speaker.is_empty():
		return
	var label := speaker.to_upper()
	var width := clampf(UiStyle.text_width(label, 7, UiStyle.DISPLAY, 0.0) + 8.0 + TAB_MARK, 40.0, 150.0)
	_tab.custom_minimum_size = Vector2(width, STORY_TAB_HEIGHT)
	_tab.size = _tab.custom_minimum_size
	_tab_label.size.x = width - TAB_MARK - 5.0
	_tab_label.text = label
	_tab_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var x := _stage.figure_x(_speaker_key)
	var left := STORY_PANEL_RECT.position.x + 6.0
	var right := STORY_PANEL_RECT.end.x - 6.0 - width
	if x < 0.0 and _portrait_frame.visible:
		x = STORY_PANEL_RECT.position.x + _portrait.position.x + _portrait.size.x / 2.0
	if x < 0.0:
		# A speaker with no figure keeps clear of whoever is standing there,
		# or the plate reads as somebody else's name.
		x = _stage.open_side()
	var at := clampf(x - width / 2.0, left, right)
	_tab.position = Vector2(at, STORY_PANEL_RECT.position.y - STORY_TAB_HEIGHT + 2.0)
	_tab.queue_redraw()


static func paginate(text: String, font: Font, font_size: int, width: float, height: float) -> Array[String]:
	# Measure with the actual font. Character fallback also handles long tokens.
	var pages: Array[String] = []
	var line := ""
	var page := ""
	var line_count := 0
	var gap := float(PresentationLayout.DIALOGUE_LINE_GAP)
	var capacity := maxi(1, floori((height + gap) / (font.get_height(font_size) + gap)))
	var wrapped: Array[String] = []
	for paragraph in text.split("\n", true):
		line = ""
		for word in paragraph.split(" ", false):
			var candidate := word if line.is_empty() else line + " " + word
			if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
				line = candidate
				continue
			if not line.is_empty():
				wrapped.append(line)
			line = ""
			for character in word:
				if not line.is_empty() and font.get_string_size(line + character, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
					wrapped.append(line)
					line = ""
				line += character
		wrapped.append(line)
	for row in wrapped:
		if line_count == capacity:
			pages.append(page)
			page = ""
			line_count = 0
		page += ("\n" if line_count > 0 else "") + row
		line_count += 1
	pages.append(page)
	return pages


func _apply_portrait(portrait_key: String, expression := "neutral") -> void:
	CharacterPresentation.apply_portrait(_portrait, StoryStage.resolve(portrait_key), expression)
	var shown := _portrait.texture != null
	_portrait_frame.visible = shown
	var padding := STORY_TEXT_RECT.position.x if staged else 6.0
	var text_x := PresentationLayout.PORTRAIT_RECT.end.x + padding if shown else padding
	var right_margin := padding if staged else PresentationLayout.RIGHT_MARGIN
	var text_width := _panel.size.x - text_x - right_margin
	_nameplate.position.x = text_x
	_nameplate.size.x = minf(text_width, UiStyle.text_width(_speaker_label.text.to_upper(), 6, UiStyle.MEDIUM, 1.0) + 10.0)
	_speaker_label.position.x = text_x
	_text_label.position.x = text_x
	_speaker_label.size.x = text_width
	_text_label.size.x = text_width


func _advance() -> void:
	AudioRouter.play_sfx("ui", "move", -6.0)
	if _page_index + 1 < _pages.size():
		_page_index += 1
		_show_page(_pages[_page_index])
		return
	var entry: Dictionary = _entries[_entry_index]
	var lines: Array = entry.get("lines", [])
	_line_index += 1
	if _line_index < lines.size():
		_show_current_line()
		return
	# The entry is read: its effects land, and a question waits for an answer.
	if entry.has("effects"):
		StoryDirector.apply(entry.effects)
	var offered: Array = entry.get("choices", []).filter(func(c): return WorldCatalog.present(c))
	if not offered.is_empty():
		_open_choices(offered)
		return
	_next_entry()


static func _present(entries: Array) -> Array:
	return entries.filter(func(entry): return WorldCatalog.present(entry))


func _next_entry() -> void:
	_entry_index += 1
	_line_index = 0
	if _entry_index < _entries.size():
		_show_current_line()
		return
	_finish()


func _open_choices(offered: Array) -> void:
	_choices = offered
	_choice_index = 0
	_advance_hint.visible = false
	if CrestPreview.offers(offered):
		_choice_index = _crests.ask(offered)
		_crest_hint.visible = true
		return
	_choice_box.visible = true
	_choice_box.queue_redraw()


func choose(index: int) -> void:
	## Picks an offered choice (also the entry point for tests and tools).
	if _choices.is_empty():
		return
	var choice: Dictionary = _choices[clampi(index, 0, _choices.size() - 1)]
	if _crests.visible:
		_crests.answered(index)
	_choices = []
	_choice_box.visible = false
	_crest_hint.visible = false
	AudioRouter.play_sfx("ui", "confirm")
	choice_made.emit(str(choice.get("label", "")))
	if choice.has("effects"):
		StoryDirector.apply(choice.effects)
	var next := str(choice.get("next", ""))
	if next == "" or not _dialogue_data.has(next):
		_next_entry()
		return
	_entries = _present(_dialogue_data[next])
	_entry_index = 0
	_line_index = 0
	if _entries.is_empty():
		_finish()
		return
	if staged:
		_stage.carry_on(_entries)
	_show_current_line()


func is_choosing() -> bool:
	return not _choices.is_empty()


func _draw_choices() -> void:
	var labels: Array = _choices.map(func(c): return str(c.get("label", "")))
	var width := 0.0
	for label in labels:
		width = maxf(width, UiStyle.text_width(label, 7, UiStyle.SERIF))
	var row := 11.0
	var box := Rect2(0, 0, width + 22.0, row * labels.size() + 6.0)
	var panel := _panel.get_rect()
	_choice_box.position = Vector2(panel.end.x - box.size.x - 4.0, panel.position.y - box.size.y - (STORY_TAB_HEIGHT if staged else 3.0))
	UiStyle.draw_panel(_choice_box, box, UiStyle.COMMAND, false)
	for i in labels.size():
		var band := Rect2(5, 3 + i * row, box.size.x - 9, row - 1)
		if i == _choice_index:
			UiStyle.draw_selection_band(_choice_box, band)
		UiStyle.draw_text(_choice_box, Vector2(9, band.position.y + 8), labels[i], 7,
			UiStyle.GOLD_BRIGHT if i == _choice_index else UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.SERIF)


func _finish() -> void:
	# Sequence finished.
	active = false
	visible = false
	revealing = false
	_crests.close()
	if staged:
		AudioRouter.duck(false)
	_stage.clear()
	_tab.visible = false
	var finished_key := _current_key
	_current_key = ""
	dialogue_finished.emit(finished_key)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if is_choosing():
		var step := int(event.is_action_pressed("move_down")) - int(event.is_action_pressed("move_up"))
		if step != 0:
			_choice_index = wrapi(_choice_index + step, 0, _choices.size())
			AudioRouter.play_sfx("ui", "move", -6.0)
			_choice_box.queue_redraw()
			if _crests.visible:
				_crests.point_at(_choice_index)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact"):
			get_viewport().set_input_as_handled()
			choose(_choice_index)
		elif event.is_action_pressed("cancel"):
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		confirm()
