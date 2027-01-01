class_name CrestPreview
extends Control
## The look at a Crest before Kai holds it. When a conversation offers Crests
## (a choice that leads to "class_confirm_<class>", or whose effects set a
## class), DialogueBox hands the answers to this page instead of its plain
## list: the six at the left, and at the right what the one under the cursor
## fights with: its stats, its three moves and its Art, and what wakes it.
## The card stays up while Almyra asks whether you are sure, and the two
## answers take the list's place.
##
## Presentation only: every word and number is read from the exported data,
## and DialogueBox still owns the cursor and the choice.

const FRAME := Rect2(6, 4, 308, 111)
const LIST_X := 11.0
const LIST_WIDTH := 76.0
const LIST_TOP := 20.0
const ROW := 15.3
const CARD_X := 95.0
const CARD_END := 308.0
const STATS_WIDTH := 56.0
const MOVES_X := 159.0
const MOVE_ROW := 16.2
const TOP := 31.0
const CONFIRM := "class_confirm_"

var class_id := ""            # whose card is up
var _rows: Array = []         # the answers: {label, class, words}
var _six: Array = []          # the Crests, kept for "let me choose again"
var _words := ""              # how the six were put to him: "Pressure. Advance, ..."
var _cursor := 0
var _asking := false          # the six are gone; "are you sure?"
var _card := Control.new()
var _fade: Tween


static func class_of(choice: Dictionary) -> String:
	## The class an answer would lead to, "" for any other answer.
	var found := str(choice.get("effects", {}).get("class", ""))
	if found == "" and str(choice.get("next", "")).begins_with(CONFIRM):
		found = str(choice.next).trim_prefix(CONFIRM)
	return found


static func offers(choices: Array) -> bool:
	return choices.any(func(c): return class_of(c) != "")


static func hue_of(of_class: String) -> Color:
	var crest := str(GameState.DEFAULT_CREST_BY_CLASS.get(of_class, ""))
	return PauseMenu.CREST_HUES.get(crest.trim_suffix("_crest"), UiStyle.GOLD)


static func moves_of(of_class: String) -> Array:
	## What he would take into the next fight: the three, then the Art.
	var record := GameData.get_class_record(of_class)
	var ids: Array = record.get("move_ids", []).duplicate()
	if str(record.get("art_move", "")) != "":
		ids.append(str(record.art_move))
	return ids


static func status_words(id: String) -> String:
	## A status by name and what it comes to: he has not met any of them yet.
	var title := str(GameData.datasets.get("combat_config", {}).get("statuses", {}).get(id, {}).get("name", id.capitalize()))
	match id:
		"exposed": return title + ": every hit finds a weakness"
		"hexed": return title + ": no buffs"
		"scorched": return title + ": burns each round"
		"evasive": return title + ": harder to hit"
		"deflecting": return title + ": returns %d%% of hits" % roundi(GameData.config_value("deflect_reflect") * 100)
	return title


static func words_for(move: Dictionary) -> String:
	## What a move does beyond its blow, in a line.
	var said := Array(str(ActionMenu._move_meta(move).effects).split("  ·  ", false))
	said = said.filter(func(line): return not str(line).begins_with("Awaken with it"))
	for effect in move.get("status_effects", []):
		var at := said.find(str(effect.get("status", "")).capitalize())
		if at >= 0: said[at] = status_words(str(effect.status))
	if said.is_empty():
		# A plain blow: what it strikes with, and from where.
		said = ActionMenu.move_tags(move).slice(1).map(func(tag): return tag[0])
	return " · ".join(said).replace("Heals you for ", "Heals ").replace(" of the damage", " of damage")


static func room_for(move: Dictionary) -> float:
	## The width its line may take: shorter beside a chance to miss.
	return CARD_END - MOVES_X - 17.0 - (20.0 if float(move.get("accuracy", 1.0)) < 1.0 else 0.0)


func _init() -> void:
	size = PresentationLayout.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_card.size = size
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)


func ask(choices: Array) -> int:
	## Puts the answers up; returns the row the cursor should start on.
	_rows = choices.map(func(c):
		var label := str(c.get("label", ""))
		return {"label": label.get_slice(":", 0), "class": class_of(c), "words": label.get_slice(":", 1).strip_edges() if ":" in label else ""})
	var classes := _rows.filter(func(r): return r["class"] != "")
	_asking = classes.size() == 1
	if not _asking: _six = _rows
	var start := 0
	for i in _rows.size():
		# Back from "let me choose again": on the one he was looking at.
		if not _asking and visible and _rows[i]["class"] == class_id: start = i
	visible = true
	point_at(start)
	return start


func point_at(index: int) -> void:
	_cursor = clampi(index, 0, _rows.size() - 1)
	var shown := str(_rows[_cursor]["class"])
	if _rows[_cursor].words != "": _words = _rows[_cursor].words
	if shown != "" and shown != class_id:
		class_id = shown
		if _fade != null and _fade.is_valid(): _fade.kill()
		if is_inside_tree():
			_card.modulate.a = 0.25
			_fade = create_tween()
			_fade.tween_property(_card, "modulate:a", 1.0, 0.14)
	queue_redraw()
	_card.queue_redraw()


func answered(index: int) -> void:
	## Between an answer and the next question: only the Crest he picked, or
	## the six again when he thinks better of it. Nothing to move between yet.
	point_at(index)
	_asking = str(_rows[_cursor]["class"]) != ""
	_rows = [] if _asking else _six
	for i in _rows.size():
		if _rows[i]["class"] == class_id: _cursor = i
	queue_redraw()


func close() -> void:
	visible = false
	class_id = ""
	_words = ""
	_rows = []
	_six = []


# ── Drawing ──────────────────────────────────────────────────────────

func _say(canvas: Control, at: Vector2, text: String, font_size: int, ink: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, face := UiStyle.INTERFACE) -> void:
	UiStyle.draw_text(canvas, at, text, font_size, ink, width, align, face)


func _draw() -> void:
	UiStyle.draw_gradient(self, FRAME.grow(-0.5), Color(0.035, 0.05, 0.08, 0.98), Color(0.05, 0.07, 0.11, 0.98))
	UiStyle.draw_panel(self, FRAME, UiStyle.COMMAND)
	draw_line(Vector2(CARD_X - 5, 11), Vector2(CARD_X - 5, FRAME.end.y - 7), Color(UiStyle.GOLD, 0.28), UiStyle.HAIR)
	UiStyle.draw_text(self, Vector2(LIST_X + 1, 14), "HOLD THIS ONE?" if _asking else "SIX PATTERNS", 5, UiStyle.GOLD_BRIGHT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 0.6)
	var top := LIST_TOP
	if _asking:
		UiStyle.draw_gem(self, Vector2(LIST_X + LIST_WIDTH / 2.0, 47), 19.0, hue_of(class_id))
		top = LIST_TOP + ROW * 4 - 4.0
	for i in _rows.size():
		var here := i == _cursor
		var band := Rect2(LIST_X, top + i * ROW, LIST_WIDTH, ROW - 1.5)
		if here:
			UiStyle.draw_selection_band(self, band)
		var ink := UiStyle.GOLD_BRIGHT if here else UiStyle.TEXT
		var x := band.position.x + 5.0
		if not _asking and _rows[i]["class"] != "":
			UiStyle.draw_gem(self, Vector2(x + 2.5, band.get_center().y), 3.6, hue_of(_rows[i]["class"]))
			x += 10.0
		_say(self, Vector2(x, band.position.y + 9.4), str(_rows[i].label), 7, ink, band.end.x - x - 2.0)


func _draw_card() -> void:
	if class_id == "":
		return
	var record := GameData.get_class_record(class_id)
	var crest := GameData.get_crest(str(GameState.DEFAULT_CREST_BY_CLASS.get(class_id, "")))
	var hue := hue_of(class_id)
	var width := CARD_END - CARD_X
	_say(_card, Vector2(CARD_X, 16), GameState.calling({"class_id": class_id, "crest_id": crest.get("id", "")}), 10, hue.lightened(0.45))
	_say(_card, Vector2(CARD_X, 15.5), _words if _words != "" else str(record.get("role", "")).capitalize(), 6, UiStyle.TEXT_DIM, width, HORIZONTAL_ALIGNMENT_RIGHT)
	UiStyle.draw_fade(_card, Vector2(CARD_X, 21), width, hue)
	_draw_stats(record.get("base_stats", {}))
	var moves := moves_of(class_id)
	for i in moves.size():
		_draw_move(GameData.get_move(str(moves[i])), TOP - 5.0 + i * MOVE_ROW)
	# What fills the gauge, and what it pays for.
	UiStyle.draw_fade(_card, Vector2(CARD_X, 93), width, Color(UiStyle.GOLD, 0.4))
	var feeds: Array = crest.get("resonance_gain", {}).keys().map(func(e): return str(PauseMenu.RESONANCE_EVENTS.get(str(e), str(e).replace("_", " "))).to_lower().replace("gambit", "Gambit").replace("hp", "HP").replace("hexed", "Hexed"))
	_note(101.0, "Resonance from", ", ".join(feeds))
	_note(109.5, "Awakened", CrestRuntime.effect_text(crest.get("awakening_effect", {})))


func _note(y: float, label: String, words: String) -> void:
	_say(_card, Vector2(CARD_X, y), label, 6, UiStyle.GOLD)
	_say(_card, Vector2(CARD_X + 44, y), words, 6, UiStyle.TEXT, CARD_END - CARD_X - 44)


func _draw_stats(stats: Dictionary) -> void:
	## Each bar against the best of the six, so they can be compared at a glance.
	for i in UiStyle.STAT_COLUMNS.size():
		var stat: Array = UiStyle.STAT_COLUMNS[i]
		var best := 1
		for id in GameState.DEFAULT_CREST_BY_CLASS:
			best = maxi(best, int(GameData.get_class_record(id).get("base_stats", {}).get(stat[0], 0)))
		var value := int(stats.get(stat[0], 0))
		var tone: Color = stat[3]
		var y := TOP + i * 10.8
		UiStyle.draw_glyph(_card, stat[2], Vector2(CARD_X + 3, y - 2.2), 2.5, tone)
		_say(_card, Vector2(CARD_X + 9, y), str(stat[1]), 6, UiStyle.TEXT_DIM)
		_say(_card, Vector2(CARD_X, y), str(value), 7, tone, STATS_WIDTH, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_bar(_card, Rect2(CARD_X + 9, y + 2, STATS_WIDTH - 9, 2.0), float(value) / best, tone, tone.lightened(0.24))


func _draw_move(move: Dictionary, y: float) -> void:
	var hue: Color = ActionMenu.KINDS.get(str(move.get("slot", "basic")), UiStyle.TEXT)
	var tile := Rect2(MOVES_X, y, 13, 13)
	UiStyle.draw_gradient(_card, tile, Color(hue, 0.30), Color(hue, 0.06), false, 2.0)
	UiStyle.draw_edge(_card, tile, Color(hue, 0.85), Color(hue, 0.3), false, 2.0)
	UiStyle.draw_glyph(_card, ActionMenu.glyph_for({"kind": "move", "move": move}), tile.get_center(), 3.4, hue.lightened(0.35))
	var x := MOVES_X + 17.0
	var room := room_for(move)
	_say(_card, Vector2(x, y + 6.0), str(move.get("name", "")), 7, UiStyle.TEXT)
	var kind := str(move.get("slot", "")).capitalize()
	if int(move.get("resonance_cost", 0)) > 0:
		kind += ", %d Resonance" % int(move.resonance_cost)
	_say(_card, Vector2(x + UiStyle.text_width(str(move.get("name", "")), 7, UiStyle.INTERFACE) + 4.0, y + 6.0), kind, 5, hue, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
	_say(_card, Vector2(x, y + 6.0), "Power", 5, UiStyle.TEXT_DIM, CARD_END - x - 11.0, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)
	_say(_card, Vector2(x, y + 6.4), str(int(move.get("power", 0))), 8, UiStyle.TEXT, CARD_END - x, HORIZONTAL_ALIGNMENT_RIGHT)
	var sure := roundi(float(move.get("accuracy", 1.0)) * 100)
	if sure < 100:
		_say(_card, Vector2(x, y + 13.0), "%d%% hit" % sure, 5, PauseMenu.CREST_HUES.ember.lightened(0.3), CARD_END - x, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)
	var words := words_for(move)
	var letter := 6 if UiStyle.text_width(words, 6) <= room else 5
	_say(_card, Vector2(x, y + 13.0), UnitStatusPanel.fit_text(words, letter, UiStyle.REGULAR, room), letter, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.REGULAR)
