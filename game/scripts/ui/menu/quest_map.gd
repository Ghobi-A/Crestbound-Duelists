extends RefCounted
## Objective destinations use map coordinates, never change quest flags,
## and are only revealed for the current step of a started quest.

const DESTINATIONS := {
	"main_greymere_day": {
		"goats": ["greymere", 15, 20], "spar": ["greymere", 20, 26],
		"gell": ["gell_shop", 11, 5], "lena": ["lena_house", 6, 10], "silas": ["silas_study", 10, 9],
	},
	"main_inspection": {"arrival": ["greymere", 17, 15], "cordon": ["greymere", 17, 9]},
	"main_hollow_court": {
		"stair": ["court_stair", 24, 12], "almyra": ["court_gallery", 25, 5],
		"joey": ["court_chamber", 19, 7], "seal": ["court_chamber", 12, 4], "choir": ["court_chamber", 12, 4],
	},
	"main_classification": {
		"civara": ["civara_hall", 15, 7], "classification": ["civara_hall", 15, 7],
		"assessment": ["civara_hall", 6, 6], "register": ["accord_hall", 15, 7], "licence": ["trial_yard", 19, 14],
	},
	"main_registration": {
		"forecourt": ["civara_forecourt", 18, 11], "hall": ["accord_hall", 12, 12], "register": ["accord_hall", 15, 7], "licence": ["trial_yard", 19, 14],
		"provost": ["accord_hall", 18, 9], "medical": ["accord_hall", 8, 12],
	},
	"main_practicals": {
		"yard": ["trial_yard", 19, 14], "marshal": ["trial_yard", 19, 14], "arena": ["trial_yard", 25, 8],
		"one": ["trial_yard", 19, 14], "two": ["trial_yard", 19, 14], "rin": ["trial_yard", 14, 13],
	},
	"main_first_bell": {
		"lodge": ["candidates_lodge", 9, 8], "cards": ["candidates_lodge", 9, 8], "sleep": ["candidates_lodge", 15, 5],
		"gate": ["crossing_gate", 15, 15],
	},
	"side_other_end": {
		"hollow": ["route_01", 77, 9], "ledge": ["route_01", 77, 9], "rope": ["greymere", 17, 6], "after": ["greymere", 15, 19],
	},
	"side_gell_crates": {"pickup": ["gell_shop", 4, 9], "deliver": ["inn", 12, 4]},
	"side_grey_wolf": {"den": ["route_01", 10, 28]},
	"side_joey_wager": {"first": ["route_01", 41, 24], "rematch": ["greymere", 15, 20]},
	"side_ferris_ledger": {"find": ["route_01", 7, 15], "return": ["greymere", 14, 27]},
	"side_goat_pen": {"pen": ["greymere", 43, 19]},
	"side_fountain_ripple": {"first": ["greymere", 24, 25], "second": ["greymere", 24, 25], "third": ["greymere", 24, 25]},
	"side_almyra_report": {"deliver": ["civara_registry", 10, 7]},
	"side_joey_training": {"crates": ["greymere", 28, 11], "blade": ["greymere", 20, 13], "spar": ["greymere", 14, 14]},
	"side_lena_herbs": {"gather": ["route_01", 27, 7], "deliver": ["lena_house", 6, 10]},
	"side_eidros_shards": {
		"waystone": ["greymere", 31, 8], "pond": ["greymere", 6, 31], "stair": ["court_stair", 11, 6],
		"rings": ["court_gallery", 9, 5], "names": ["court_gallery", 12, 13],
	},
	"side_wrong_face": {"trace": ["civara_forum", 33, 13], "settle": ["civara_forum", 10, 15]},
	"side_ten_seconds": {"find": ["lower_civara", 23, 13], "close": ["lower_civara", 23, 13]},
}

# A painted miniature of each place (tools/build_maps.py), this many pixels a tile.
const PICTURES := "res://assets/ui/maps/%s.png"
const PICTURE_TILE := 12.0
const MAIN_MARK := UiStyle.GOLD_BRIGHT
const SIDE_MARK := Color("d9a6ff")
const KAI_MARK := Color("8ff0ff")
const PASSAGE_MARK := Color("fff0c4")
const PERSON_MARK := Color("e8f6e4")
const MARK_INK := Color("0c1420")

static var _pictures: Dictionary = {}


static func story_hint() -> Dictionary:
	# Between journal entries, guide the player to the next story trigger.
	# Never add a quest, reveal a secret or change the player's pinned quest.
	match GameState.story_stage:
		"village":
			if GameState.has_flag("duchess_found"):
				return {"text": "Return to Greymere.", "goal": ["greymere", 17, 15]}
		"cordon":
			return {"text": "Find Danfor at the north arch.", "goal": ["greymere", 17, 9]}
		"complete":
			return {"text": "Ask Almyra where you're sleeping, in the Classification Hall.", "goal": ["civara_hall", 12, 8]}
		"crossing":
			if GameState.has_flag("chapter_two_opening_complete"):
				return {"text": "To be continued: the Crossing."}
	return {}


static func followed_quest() -> Dictionary:
	## The quest the HUD and the map guide: the player's pin while it is
	## active, or else the story itself, so a new game is never without a
	## direction. The latest story quest wins (DESTINATIONS lists them in
	## story order; the exported data is alphabetical), so an errand skipped
	## in the morning never points Kai back out of the Court.
	var quests: Dictionary = GameData.datasets.get("quests", {})
	var pinned: Dictionary = quests.get(GameState.tracked_quest_id, {})
	if not pinned.is_empty() and GameState.quest_state(pinned) == "active":
		return pinned
	return story_quest()


static func story_quest() -> Dictionary:
	## The chapter's own quest, {} between two of its journal entries.
	var quests: Dictionary = GameData.datasets.get("quests", {})
	if not story_hint().is_empty():
		return {}
	var story := {}
	for id: String in DESTINATIONS:
		var quest: Dictionary = quests.get(id, {})
		if str(quest.get("kind", "")) == "main" and GameState.quest_state(quest) == "active":
			story = quest
	return story


static func followable() -> Array[Dictionary]:
	## What the HUD could follow now: the story first ({} while only a hint
	## leads it), then every errand under way.
	var all: Array[Dictionary] = []
	var story := story_quest()
	var followed := followed_quest()
	if not story.is_empty() or not story_hint().is_empty():
		all.append(story)
	for quest: Dictionary in GameData.datasets.get("quests", {}).values():
		if GameState.quest_state(quest) == "active" and quest != story and (str(quest.kind) == "side" or quest == followed):
			all.append(quest)
	return all


static func follow(quest: Dictionary) -> void:
	GameState.tracked_quest_id = "" if quest == story_quest() else str(quest.id)


static func follow_next(step: int) -> bool:
	var all := followable()
	if all.size() < 2:
		return false
	follow(all[wrapi(all.find(followed_quest()) + step, 0, all.size())])
	return true


static func title(quest: Dictionary) -> String:
	return str(quest.get("name", "The story"))


static func hue(quest: Dictionary) -> Color:
	## Gold for the story, violet for an errand, wherever a quest is marked.
	return SIDE_MARK if str(quest.get("kind", "main")) == "side" else MAIN_MARK


static func other_marks(shown: Dictionary, place: String) -> Array:
	## [tile, colour] of every other quest whose next step is in `place`.
	var marks: Array = []
	for quest in followable():
		var goal := destination(quest)
		if quest != shown and not goal.is_empty() and str(goal[0]) == place:
			marks.append([Vector2i(goal[1], goal[2]), hue(quest)])
	return marks


static func objective(quest: Dictionary) -> Dictionary:
	if quest.is_empty():
		return story_hint()
	for step: Dictionary in quest.get("steps", []):
		if not GameState.has_flag(str(step.flag)):
			return step
	return {}


static func _duchess() -> Array:
	## Wherever the goat was last seen making for, one sighting at a time.
	if not GameState.has_flag("duchess_asked"):
		return ["greymere", 17, 15]
	if GameState.has_flag("route01_rustlers_won"):
		return ["route_01", 77, 8]
	for record: Dictionary in WorldCatalog.location("route_01").get("runaways", []):
		for spot: Dictionary in record.spots:
			if WorldCatalog.present(spot) and not GameState.has_flag(str(spot.flag)):
				return ["route_01", int(spot.tile[0]), int(spot.tile[1])]
	return ["route_01", 61, 22]   # the camp at the Ridge Foot


static func destination(quest: Dictionary) -> Array:
	var step := objective(quest)
	if quest.is_empty():
		return step.get("goal", [])
	if step.get("id") == "duchess":
		return _duchess()
	if step.get("id") == "after" and quest.get("id") == "side_other_end" \
			and GameState.stage_index(GameState.story_stage) < GameState.stage_index("aftermath"):
		return []   # he is holding the rope: nobody to find until it is over
	if step.get("id") == "spar" and quest.get("id") == "side_joey_training" \
			and GameState.stage_index(GameState.story_stage) >= GameState.stage_index("festival"):
		# He has left Greymere; nobody knows where until the gate of the Crossing.
		return ["crossing_gate", 21, 15] if GameState.has_flag("chapter_two_opening_complete") else []
	return DESTINATIONS.get(str(quest.get("id", "")), {}).get(str(step.get("id", "")), [])


static func local_waypoint(goal: Array) -> Vector2i:
	# Follow currently open passages. A special story transition may have
	# no physical exit, so fall back to known route hints at the town gate.
	var origin := GameState.location_id
	if goal.is_empty():
		return Vector2i(-1, -1)
	if goal[0] == origin:
		return Vector2i(goal[1], goal[2])
	var queue: Array[Dictionary] = [{"id": origin, "first": Vector2i(-1, -1)}]
	var seen := {origin: true}
	while not queue.is_empty():
		var node := queue.pop_front() as Dictionary
		var location := WorldCatalog.location(str(node.id))
		var passages: Array = location.get("doors", []) + location.get("exits", [])
		if node.id == "greymere":
			passages.append({"destination_location": "court_stair", "tile": [17, 5],
				"show_if": ["stage>=incident"]})
			passages.append({"destination_location": "civara_forecourt", "tile": [17, 5],
				"show_if": ["stage>=civara"]})
		for passage: Dictionary in passages:
			var next := str(passage.destination_location)
			if seen.has(next) or passage.get("locked", false) or not WorldCatalog.present(passage):
				continue
			var first: Vector2i = node.first
			if node.id == origin:
				first = WorldCatalog.tile(passage.tile if passage.has("tile") else passage.tiles[0])
			if next == goal[0]:
				return first
			seen[next] = true
			queue.append({"id": next, "first": first})
	return Vector2i(-1, -1)


static func draw_map(canvas: CanvasItem, rect: Rect2, location: Dictionary, player: Vector2i, target: Vector2i, names := false,
		colour := MAIN_MARK, others: Array = []) -> void:
	## The whole place, as large as `rect` allows.
	var rows: Array = location.get("rows", [])
	if rows.is_empty():
		return
	var tiles := Vector2(str(rows[0]).length(), rows.size())
	var tile := minf(rect.size.x / tiles.x, rect.size.y / tiles.y)
	var fitted := Rect2(rect.get_center() - tiles * tile * 0.5, tiles * tile)
	draw_view(canvas, fitted, location, tiles * 0.5, tile, Vector2(player) + Vector2(0.5, 0.5), GameState.player_facing, target, 0.0, names, colour, others)


static func draw_view(canvas: CanvasItem, rect: Rect2, location: Dictionary, centre: Vector2, tile: float,
		player: Vector2, facing: Vector2i, target: Vector2i, pulse := 0.0, names := false,
		colour := MAIN_MARK, others: Array = []) -> void:
	## The part of a place round `centre` (in tiles), `tile` canvas pixels to
	## a tile, held inside the place's own edges. The ground and buildings are
	## its painted miniature; what can change is drawn on top: ways out,
	## people, the objective and Kai. Nothing leaves the frame: an objective
	## out of view becomes an arrow on its edge.
	var rows: Array = location.get("rows", [])
	if rows.is_empty():
		return
	var tiles := Vector2(str(rows[0]).length(), rows.size())
	var half := rect.size / tile * 0.5
	for axis in 2:
		centre[axis] = tiles[axis] * 0.5 if half[axis] * 2.0 >= tiles[axis] else clampf(centre[axis], half[axis], tiles[axis] - half[axis])
	var origin := rect.get_center() - centre * tile
	canvas.draw_rect(rect, MARK_INK)
	var picture := _picture(str(location.get("id", "")))
	if picture != null:
		var shown := rect.intersection(Rect2(origin, tiles * tile))
		canvas.draw_texture_rect_region(picture, shown, Rect2((shown.position - origin) / tile * PICTURE_TILE, shown.size / tile * PICTURE_TILE))
	var size := clampf(tile / 3.0, 0.75, 1.25)
	for person: Dictionary in location.get("npcs", []):
		var at := origin + (Vector2(WorldCatalog.tile(person.tile)) + Vector2(0.5, 0.5)) * tile
		if WorldCatalog.present(person) and rect.grow(-1.0).has_point(at):
			canvas.draw_circle(at, 1.25 * size, MARK_INK, true, -1.0, true)
			canvas.draw_circle(at, 0.8 * size, PERSON_MARK, true, -1.0, true)
	var taken: Array[Rect2] = []
	for passage: Dictionary in location.get("doors", []) + location.get("exits", []):
		if passage.get("locked", false) or not WorldCatalog.present(passage):
			continue
		var cells: Array = passage.get("tiles", [passage.get("tile", [0, 0])])
		var middle := (Vector2(WorldCatalog.tile(cells[0])) + Vector2(WorldCatalog.tile(cells[-1]))) * 0.5 + Vector2(0.5, 0.5)
		var at := origin + middle * tile
		if not rect.grow(-1.5).has_point(at):
			continue
		if passage.has("direction"):
			_draw_pointer(canvas, at, Vector2(WorldCatalog.tile(passage.direction)), 2.6 * size, PASSAGE_MARK)
		else:
			canvas.draw_rect(Rect2(at - Vector2(1.5, 1.9) * size, Vector2(3.0, 3.8) * size), MARK_INK)
			canvas.draw_rect(Rect2(at - Vector2(0.9, 1.3) * size, Vector2(1.8, 2.6) * size), PASSAGE_MARK)
		if names:
			_draw_name(canvas, rect, at, str(WorldCatalog.location(str(passage.destination_location)).get("name", "")), taken)
	for mark: Array in others:
		var at := origin + (Vector2(mark[0]) + Vector2(0.5, 0.5)) * tile
		if mark[0] != target and rect.grow(-3.0).has_point(at):
			draw_diamond(canvas, at, 2.1 * size, mark[1])
	if target.x >= 0:
		var at := origin + (Vector2(target) + Vector2(0.5, 0.5)) * tile
		var inner := rect.grow(-4.0)
		if inner.has_point(at):
			canvas.draw_arc(at, (3.6 + pulse * 2.6) * size, 0.0, TAU, 20, Color(colour, 0.85 * (1.0 - pulse)), 0.8, true)
			draw_diamond(canvas, at, 3.1 * size, colour)
		else:
			var from := rect.get_center()
			var way := at - from
			var reach := minf(inner.size.x * 0.5 / maxf(absf(way.x), 0.001), inner.size.y * 0.5 / maxf(absf(way.y), 0.001))
			_draw_pointer(canvas, from + way * reach + way.normalized() * sin(pulse * PI) * 1.2, way.normalized(), 3.6, colour)
	if player.x >= 0.0:
		_draw_pointer(canvas, origin + player * tile, Vector2(facing) if facing != Vector2i.ZERO else Vector2.DOWN, 3.5 * size, KAI_MARK)


static func _picture(id: String) -> Texture2D:
	# Kept, because a canvas does not hold on to what it has drawn.
	if not _pictures.has(id):
		_pictures[id] = load(PICTURES % id) if ResourceLoader.exists(PICTURES % id) else null
	return _pictures[id]


static func _draw_pointer(canvas: CanvasItem, at: Vector2, way: Vector2, size: float, colour: Color) -> void:
	## An arrowhead with a notched tail, inked all round.
	var side := way.orthogonal()
	for layer: Array in [[size + 1.1, MARK_INK], [size, colour]]:
		var r: float = layer[0]
		canvas.draw_colored_polygon(PackedVector2Array([at + way * r, at - way * r * 0.75 + side * r * 0.78,
			at - way * r * 0.3, at - way * r * 0.75 - side * r * 0.78]), layer[1])


static func draw_diamond(canvas: CanvasItem, at: Vector2, size: float, colour := MAIN_MARK) -> void:
	for layer: Array in [[size + 1.0, MARK_INK], [size, colour], [size * 0.42, MARK_INK]]:
		var r: float = layer[0]
		canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.82, 0), at + Vector2(0, r), at + Vector2(-r * 0.82, 0)]), layer[1])


static func _draw_name(canvas: CanvasItem, rect: Rect2, at: Vector2, name: String, taken: Array[Rect2]) -> void:
	## Where a way leads, under it, unless another name is already there.
	name = name.get_slice(" \u2014 ", 0).capitalize().replace("'S", "'s")
	var width := UiStyle.text_width(name, 5, UiStyle.MEDIUM) + 4.0
	var box := Rect2(at + Vector2(-width * 0.5, 3.0), Vector2(width, 6.5))
	box.position.x = clampf(box.position.x, rect.position.x, rect.end.x - width)
	if box.end.y > rect.end.y:
		box.position.y = at.y - 9.5
	for other in taken:
		if other.intersects(box):
			return
	taken.append(box)
	canvas.draw_rect(box, Color(MARK_INK, 0.78))
	UiStyle.draw_text(canvas, box.position + Vector2(0, 5.0), name, 5, UiStyle.TEXT, width, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.MEDIUM)
