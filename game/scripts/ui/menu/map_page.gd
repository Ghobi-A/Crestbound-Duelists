class_name MapPage
extends Control
## Map: every quest under way down the left, and the place at the right with a
## mark for each of them. Up/Down looks at a quest; Confirm has the HUD and
## the minimap follow it; Left/Right turns between where Kai is and where the
## quest is. PauseMenu owns the input.

const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")
const LIST := Rect2(6, 20, 104, 142)
const CHART := Rect2(114, 20, 200, 142)
const ROW := 12.5
const ROWS := 6                 # in view at once
const DETAIL := 97.0            # below the list, from the panel's top

var row := 0
var away := false               # showing the quest's own place


func _init() -> void:
	size = PresentationLayout.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func open() -> void:
	away = false
	row = maxi(0, QuestMap.followable().find(QuestMap.followed_quest()))


func looked_at() -> Dictionary:
	var quests := QuestMap.followable()
	return {} if quests.is_empty() else quests[clampi(row, 0, quests.size() - 1)]


func handle(vertical: int, horizontal: int, confirm: bool) -> void:
	var quests := QuestMap.followable()
	if vertical != 0 and quests.size() > 1:
		row = wrapi(row + vertical, 0, quests.size())
		AudioRouter.play_sfx("ui", "move", -6.0)
	elif horizontal != 0:
		away = not away and _elsewhere()
		AudioRouter.play_sfx("ui", "move", -6.0)
	elif confirm and not quests.is_empty():
		QuestMap.follow(looked_at())
		AudioRouter.play_sfx("ui", "confirm", -6.0)
	away = away and _elsewhere()
	queue_redraw()


func hints() -> Array:
	var items: Array = [["cancel", "Back"]]
	if _elsewhere():
		items.push_front(["move_h", "Here / There"])
	if QuestMap.followable().size() > 1:
		items.push_front(["interact", "Follow"])
		items.push_front(["move_v", "Quest"])
	return items


func _elsewhere() -> bool:
	var goal := QuestMap.destination(looked_at())
	return not goal.is_empty() and str(goal[0]) != GameState.location_id


func _draw() -> void:
	_draw_quests()
	_draw_chart()


func _draw_quests() -> void:
	UiStyle.draw_panel(self, LIST, UiStyle.COMMAND)
	var x := LIST.position.x + 8
	var width := LIST.size.x - 16
	UiStyle.draw_text(self, Vector2(x, LIST.position.y + 11.5), "QUESTS", 6, UiStyle.GOLD_BRIGHT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 1.0)
	UiStyle.draw_fade(self, Vector2(x, LIST.position.y + 15), width, Color(UiStyle.GOLD, 0.6))
	var quests := QuestMap.followable()
	if quests.is_empty():
		UiStyle.draw_text(self, Vector2(x, LIST.position.y + 27), "Nothing under way.", 6, UiStyle.TEXT_DIM)
		return
	var followed := QuestMap.followed_quest()
	var first := clampi(row - ROWS + 2, 0, maxi(0, quests.size() - ROWS))
	for i in range(first, mini(first + ROWS, quests.size())):
		var band := Rect2(LIST.position.x + 4, LIST.position.y + 18 + (i - first) * ROW, LIST.size.x - 8, ROW - 0.5)
		var here := i == row
		if here:
			UiStyle.draw_selection_band(self, band, UiStyle.COMMAND)
		var at := Vector2(band.position.x + 7, band.get_center().y)
		var hue := QuestMap.hue(quests[i])
		if quests[i] == followed:
			draw_arc(at, 3.9, 0.0, TAU, 20, Color(hue, 0.7), 0.6, true)
			QuestMap.draw_diamond(self, at, 2.3, hue)
		else:
			QuestMap.draw_diamond(self, at, 1.6, Color(hue, 0.75))
		UiStyle.draw_text(self, Vector2(band.position.x + 14, band.get_center().y + 2.3),
			UnitStatusPanel.fit_text(QuestMap.title(quests[i]), 6, UiStyle.INTERFACE, band.size.x - 17), 6,
			UiStyle.GOLD_BRIGHT if here else UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	# What the one being looked at asks for next, and where.
	var quest := looked_at()
	var y := LIST.position.y + DETAIL
	UiStyle.draw_fade(self, Vector2(x, y), width, Color(UiStyle.GOLD, 0.35))
	y += 9
	for line in UiStyle.wrap(str(QuestMap.objective(quest).get("text", "")), width, 6):
		UiStyle.draw_text(self, Vector2(x, y), line, 6, UiStyle.TEXT)
		y += 7.4
	var goal := QuestMap.destination(quest)
	var place := "Nowhere to go yet." if goal.is_empty() else "You are here." if str(goal[0]) == GameState.location_id \
			else str(WorldCatalog.location(str(goal[0])).get("name", "")).get_slice(" \u2014 ", 0).capitalize().replace("'S", "'s")
	UiStyle.draw_text(self, Vector2(x, LIST.end.y - 5), place, 5, UiStyle.GOLD, width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
	if quest == followed:
		UiStyle.draw_text(self, Vector2(x, LIST.end.y - 5), "Following", 5, QuestMap.hue(quest), width, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)


func _draw_chart() -> void:
	UiStyle.draw_panel(self, CHART, UiStyle.COMMAND)
	var quest := looked_at()
	var goal := QuestMap.destination(quest)
	var id := str(goal[0]) if away and not goal.is_empty() else GameState.location_id
	var location := WorldCatalog.location(id)
	var x := CHART.position.x + 8
	var width := CHART.size.x - 16
	UiStyle.draw_text(self, Vector2(x, CHART.position.y + 11.5), str(location.get("name", id)).to_upper(), 6, UiStyle.GOLD_BRIGHT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 1.0)
	UiStyle.draw_fade(self, Vector2(x, CHART.position.y + 15), width, Color(UiStyle.GOLD, 0.6))
	var local := id == GameState.location_id
	var target := Vector2i(-1, -1)
	if not goal.is_empty():
		target = QuestMap.local_waypoint(goal) if local else Vector2i(goal[1], goal[2])
	QuestMap.draw_map(self, Rect2(CHART.position + Vector2(5, 18), CHART.size - Vector2(10, 22)), location,
		GameState.player_tile if local else Vector2i(-1, -1), target, true, QuestMap.hue(quest), QuestMap.other_marks(quest, id))
