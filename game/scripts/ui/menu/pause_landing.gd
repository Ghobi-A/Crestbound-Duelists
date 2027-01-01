class_name PauseLanding
extends Control
## The first page of the field menu: the world stays in view, with the menu
## on the left, the followed quest above it, a small map and the party's
## health on the right, and purse and Crest along the foot. It only shows;
## PauseMenu owns the selection and opens the pages.

const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")
const LIST := Rect2(5, 46, 74, 116)
const MAP := Rect2(250, 6, 64, 48)
const CARD := Rect2(240, 0, 75, 23)
const CARD_FOOT := 162.0        # the party stack ends here and grows upward
const CARD_PITCH := 25.0
const CARDS := 4
const LABELS := {"Equip": "Equipment", "Title": "Title Screen"}

var entries: Array = []
var selected := 0
var _portraits: Array[TextureRect] = []


static func create(parent: Node) -> PauseLanding:
	var landing := PauseLanding.new()
	landing.size = PresentationLayout.CANVAS
	landing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(landing)
	for i in CARDS:
		var portrait := TextureRect.new()
		landing.add_child(portrait)
		landing._portraits.append(portrait)
	return landing


func refresh(tabs: Array, tab: int) -> void:
	entries = tabs
	selected = tab
	for i in CARDS:
		var shown := i < GameState.party.size()
		_portraits[i].visible = shown
		if shown:
			PresentationLayout.texture_box(_portraits[i], Rect2(_card(i).position + Vector2(1.5, 1.5), Vector2(18, 20)))
			CharacterPresentation.apply_portrait(_portraits[i], str(GameState.member_build(GameState.party[i]).get("sprite_key", "")))
	queue_redraw()


func _card(index: int) -> Rect2:
	var count := mini(CARDS, GameState.party.size())
	return Rect2(CARD.position.x, CARD_FOOT - (count - index) * CARD_PITCH + 2.0, CARD.size.x, CARD.size.y)


func _draw() -> void:
	var deep := Color(UiStyle.OBSIDIAN, 0.84)
	var clear := Color(UiStyle.OBSIDIAN, 0.0)
	# The world, dimmed only where words sit on it.
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.OBSIDIAN, 0.22))
	UiStyle.draw_shade(self, Rect2(0, 0, 150, size.y), deep, clear, true)
	UiStyle.draw_shade(self, Rect2(size.x - 110, 0, 110, size.y), clear, Color(deep, 0.6), true)
	UiStyle.draw_shade(self, Rect2(0, size.y - 34, size.x, 34), clear, Color(UiStyle.OBSIDIAN, 0.96))
	_draw_quest()
	_draw_list()
	_draw_map()
	for i in mini(CARDS, GameState.party.size()):
		_draw_member(i)
	_draw_foot()


func _draw_quest() -> void:
	var place := WorldCatalog.location(str(GameState.location_id))
	UiStyle.draw_heading(self, Vector2(9, 13), str(place.get("hud_name", place.get("name", ""))).capitalize(), 128, 8)
	var quest := QuestMap.followed_quest()
	var step := QuestMap.objective(quest)
	if step.is_empty():
		return
	var y := 26.0
	if not quest.is_empty():
		UiStyle.draw_ornament(self, Vector2(11, y - 2.4), 2.6, UiStyle.GOLD_BRIGHT)
		UiStyle.draw_text(self, Vector2(18, y), str(quest.get("name", "")), 7, UiStyle.GOLD_BRIGHT, 130, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		y += 9.0
	var lines := UiStyle.wrap(str(step.get("text", "")), 142, 6, UiStyle.INTERFACE)
	for i in mini(2 if quest.is_empty() else 1, lines.size()):
		var more := i == 0 and lines.size() > 1 and not quest.is_empty()
		UiStyle.draw_text(self, Vector2(18, y + i * 8.0), lines[i] + (" …" if more else ""), 6, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	if not quest.is_empty():
		var steps: Array = quest.get("steps", [])
		var done := steps.filter(func(s: Dictionary) -> bool: return GameState.has_flag(str(s.get("flag", "")))).size()
		var at := 18.0 + UiStyle.text_width(str(quest.get("name", "")), 7, UiStyle.INTERFACE) + 6.0
		UiStyle.draw_text(self, Vector2(at, y - 9.0), "%d / %d" % [done, steps.size()], 6, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)


func _draw_list() -> void:
	UiStyle.draw_panel(self, LIST, UiStyle.COMMAND)
	var pitch := (LIST.size.y - 5.0) / entries.size()
	for i in entries.size():
		var band := Rect2(LIST.position + Vector2(3, 2.5 + i * pitch), Vector2(LIST.size.x - 6, pitch))
		var chosen := i == selected
		if chosen:
			UiStyle.draw_selection_band(self, band)
		elif i > 0 and i != selected + 1:
			UiStyle.draw_fade(self, band.position + Vector2(17, 0), band.size.x - 20, Color(UiStyle.TEXT, 0.13))
		var ink := UiStyle.GOLD_BRIGHT if chosen else UiStyle.TEXT
		var middle := band.position.y + band.size.y / 2.0
		_draw_icon(str(entries[i]), Vector2(band.position.x + 9, middle), ink)
		UiStyle.draw_text(self, Vector2(band.position.x + 18, middle + 2.6), LABELS.get(entries[i], entries[i]), 7, ink, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)


func _draw_map() -> void:
	var place := WorldCatalog.location(str(GameState.location_id))
	if place.get("rows", []).is_empty():
		return
	UiStyle.draw_panel(self, MAP, UiStyle.COMMAND)
	var quest := QuestMap.followed_quest()
	var goal := QuestMap.destination(quest)
	var at := Vector2(GameState.player_tile) + Vector2(0.5, 0.5)
	QuestMap.draw_view(self, MAP.grow(-3.5), place, at, 2.6, at, GameState.player_facing, QuestMap.local_waypoint(goal) if not goal.is_empty() else Vector2i(-1, -1),
		0.0, false, QuestMap.hue(quest), QuestMap.other_marks(quest, GameState.location_id))


func _draw_member(index: int) -> void:
	var entry: Dictionary = GameState.party[index]
	var build := GameState.member_build(entry)
	var hp := GameState.member_hp(entry)
	var hp_max := GameState.member_max_hp(entry)
	var card := _card(index)
	UiStyle.draw_panel(self, card, UiStyle.COMMAND, false)
	UiStyle.draw_portrait_frame(self, Rect2(card.position + Vector2(1.5, 1.5), Vector2(18, 20)))
	var x := card.position.x + 23.0
	var width := card.end.x - x - 4.0
	# Only Kai has a level; the others show their calling.
	var note := "Lv %d" % GameState.level if str(entry.get("id", "")) == "kai" else str(build.get("class_id", "")).capitalize()
	UiStyle.draw_text(self, Vector2(x, card.position.y + 8), str(entry.get("name", build.get("name", ""))).trim_prefix("Warden ").get_slice(" ", 0), 7, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	UiStyle.draw_text(self, Vector2(x, card.position.y + 8), note, 5, UiStyle.TEXT_DIM, width, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)
	var low := GameState.badly_hurt(entry, hp)
	UiStyle.draw_text(self, Vector2(x, card.position.y + 16), "HP", 5, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
	UiStyle.draw_text(self, Vector2(x, card.position.y + 16), "%d / %d" % [hp, hp_max], 6, UiStyle.HP_LOW if low else UiStyle.TEXT, width, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	UiStyle.draw_bar(self, Rect2(x, card.position.y + 18, width, 2), float(hp) / maxf(1.0, hp_max),
		UiStyle.HP_LOW if low else UiStyle.HP_FILL, UiStyle.HP_LOW.lightened(0.2) if low else UiStyle.HP_FILL_LIGHT)


func _draw_foot() -> void:
	UiStyle.draw_fade(self, Vector2(160, 165.5), -154, Color(UiStyle.GOLD, 0.55))
	UiStyle.draw_fade(self, Vector2(160, 165.5), 154, Color(UiStyle.GOLD, 0.55))
	UiStyle.draw_ornament(self, Vector2(160, 165.5), 1.8, UiStyle.GOLD)
	var x := 311.0
	var parts: Array = [["crest", GameState.calling({"class_id": GameState.player_class_id, "crest_id": GameState.player_crest_id})]] if str(GameState.player_crest_id) != "" else []
	parts.append(["coin", "%d Crowns" % GameState.crowns])
	for part in parts:
		var width := UiStyle.text_width(part[1], 6, UiStyle.INTERFACE)
		UiStyle.draw_text(self, Vector2(x - width, 175), part[1], 6, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		var at := Vector2(x - width - 6, 172.8)
		if part[0] == "crest":
			UiStyle.draw_crest(self, at, 3.4, UiStyle.GOLD_BRIGHT)
		else:
			UiStyle.draw_glyph(self, "coin", at, 3.0, UiStyle.GOLD_BRIGHT)
		x -= width + 18.0


func _draw_icon(tab: String, at: Vector2, ink: Color) -> void:
	var w := UiStyle.HAIR * 1.1
	var line := func(points: Array, closed := false) -> void:
		var path := PackedVector2Array()
		for p in points:
			path.append(at + Vector2(p[0], p[1]))
		if closed:
			path.append(path[0])
		draw_polyline(path, ink, w, true)
	match tab:
		"Party":
			for person in [[-2.3, 0.5, 0.8], [2.3, 0.5, 0.8], [0.0, 0.0, 1.0]]:
				var centre: Vector2 = at + Vector2(person[0], person[1])
				draw_circle(centre + Vector2(0, -1.7) * person[2], 1.25 * person[2], ink, true, -1.0, true)
				draw_colored_polygon(PackedVector2Array([centre + Vector2(-1.9, 2.9) * person[2], centre + Vector2(-1.3, 0.3) * person[2],
					centre + Vector2(1.3, 0.3) * person[2], centre + Vector2(1.9, 2.9) * person[2]]), ink)
		"Status":
			UiStyle.draw_glyph(self, "health", at, 2.9, ink)
		"Abilities":
			line.call([[-3, 3], [3, -3]])
			line.call([[3, 3], [-3, -3]])
			line.call([[-3, 1.2], [-1.2, 3]])
			line.call([[3, 1.2], [1.2, 3]])
		"Equip":
			line.call([[-1.3, -2.8], [-3.4, -1.6], [-2.5, 0.3], [-1.8, 0], [-1.8, 3], [1.8, 3], [1.8, 0], [2.5, 0.3], [3.4, -1.6], [1.3, -2.8], [0, -1.8]], true)
		"Class":
			line.call([[0, -3.4], [2.3, -0.6], [0, 3.4], [-2.3, -0.6]], true)
			line.call([[-2.3, -0.6], [2.3, -0.6]])
			line.call([[0, -3.4], [0, 3.4]])
		"Entities":
			for toe in [[-2.4, -0.6], [-0.9, -2.4], [0.9, -2.4], [2.4, -0.6]]:
				draw_circle(at + Vector2(toe[0], toe[1]), 0.85, ink, true, -1.0, true)
			draw_circle(at + Vector2(0, 1.5), 1.6, ink, true, -1.0, true)
		"Inventory":
			line.call([[-1.4, -1.4], [-3, 0.8], [-2.5, 3], [2.5, 3], [3, 0.8], [1.4, -1.4]], true)
			line.call([[-1.9, -3], [-1.4, -1.4], [1.4, -1.4], [1.9, -3]])
		"Journal":
			line.call([[0, -1.8], [-3.3, -2.7], [-3.3, 2.2], [0, 3], [3.3, 2.2], [3.3, -2.7]], true)
			line.call([[0, -1.8], [0, 3]])
		"Map":
			line.call([[-3.3, -2.2], [-1.1, -3], [1.1, -2.2], [3.3, -3], [3.3, 2.2], [1.1, 3], [-1.1, 2.2], [-3.3, 3]], true)
			line.call([[-1.1, -3], [-1.1, 2.2]])
			line.call([[1.1, -2.2], [1.1, 3]])
		"Settings":
			draw_arc(at, 1.9, 0.0, TAU, 16, ink, w, true)
			for i in 8:
				var ray := Vector2.from_angle(TAU * i / 8.0)
				draw_line(at + ray * 2.1, at + ray * 3.3, ink, w * 1.5, true)
		"Save":
			line.call([[-2, -3.1], [2, -3.1], [2, 3.1], [0, 1.4], [-2, 3.1]], true)
		"Title":
			UiStyle.draw_glyph(self, "home", at, 3.0, ink)
		_:
			UiStyle.draw_ornament(self, at, 2.2, ink)
