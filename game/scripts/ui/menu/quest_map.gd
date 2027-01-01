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
		"stair": ["court_stair", 23, 11], "almyra": ["court_gallery", 25, 12],
		"joey": ["court_chamber", 19, 7], "seal": ["court_chamber", 12, 4], "choir": ["court_chamber", 12, 4],
	},
	"main_classification": {
		"civara": ["civara_hall", 15, 7], "stabilise": ["civara_hall", 15, 7],
		"assessment": ["civara_hall", 6, 6],
	},
	"main_registration": {
		"forecourt": ["civara_forecourt", 18, 11], "hall": ["accord_hall", 12, 12], "register": ["accord_hall", 15, 7],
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
	"side_joey_training": {"crates": ["greymere", 28, 11], "blade": ["greymere", 20, 13], "spar": ["greymere", 14, 14]},
	"side_lena_herbs": {"gather": ["route_01", 27, 7], "deliver": ["lena_house", 6, 10]},
	"side_eidros_shards": {
		"waystone": ["greymere", 31, 8], "pond": ["greymere", 6, 31], "stair": ["court_stair", 11, 6],
		"rings": ["court_gallery", 9, 5], "names": ["court_gallery", 12, 13],
	},
	"side_wrong_face": {"trace": ["civara_forum", 33, 13], "settle": ["civara_forum", 10, 15]},
	"side_ten_seconds": {"find": ["lower_civara", 23, 13], "close": ["lower_civara", 23, 13]},
}

const TERRAIN := {
	".": Color("304a40"), "g": Color("40644b"), ":": Color("7e7771"),
	"^": Color("9a8a72"), "~": Color("294b65"), "w": Color("795c49"),
	"#": Color("242e3c"),
}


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
	if not story_hint().is_empty():
		return {}
	var story := {}
	for id: String in DESTINATIONS:
		var quest: Dictionary = quests.get(id, {})
		if str(quest.get("kind", "")) == "main" and GameState.quest_state(quest) == "active":
			story = quest
	return story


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
	if step.get("id") == "almyra" and not GameState.has_flag("court_gallery_husk_won"):
		return ["court_gallery", 25, 5]   # she is pinned here; the Husk's tile is empty until she is free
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


static func draw_map(canvas: CanvasItem, rect: Rect2, location: Dictionary, player: Vector2i, target: Vector2i, mark := 1.0) -> void:
	## `mark` scales the player, exit and objective marks (smaller on the minimap).
	var rows: Array = location.get("rows", [])
	if rows.is_empty():
		return
	var scale := minf(rect.size.x / str(rows[0]).length(), rect.size.y / rows.size())
	var size := Vector2(str(rows[0]).length(), rows.size()) * scale
	var origin := rect.get_center() - size * 0.5
	canvas.draw_rect(rect, Color("121923"))
	for y in rows.size():
		var line := str(rows[y])
		for x in line.length():
			if line[x] != "_":
				canvas.draw_rect(Rect2(origin + Vector2(x, y) * scale, Vector2.ONE * scale),
					TERRAIN.get(line[x], Color("556453")))
	for prop: Dictionary in location.get("props", []):
		if not WorldCatalog.present(prop):
			continue
		var footprint := WorldCatalog.footprint(prop)
		if footprint.has_area():
			canvas.draw_rect(Rect2(origin + Vector2(footprint.position) * scale, Vector2(footprint.size) * scale), Color("263040"))
	for passage: Dictionary in location.get("doors", []) + location.get("exits", []):
		if passage.get("locked", false) or not WorldCatalog.present(passage):
			continue
		var cell := WorldCatalog.tile(passage.tile if passage.has("tile") else passage.tiles[0])
		canvas.draw_circle(origin + (Vector2(cell) + Vector2(0.5, 0.5)) * scale, 1.4 * mark, Color("a2bac8"))
	if target.x >= 0:
		var point := origin + (Vector2(target) + Vector2(0.5, 0.5)) * scale
		UiStyle.draw_glyph(canvas, "slot_gambit", point, 4.5 * mark, UiStyle.GOLD_BRIGHT)
	if player.x >= 0:
		var point := origin + (Vector2(player) + Vector2(0.5, 0.5)) * scale
		canvas.draw_circle(point, 3.1 * mark, Color("102231"), true, -1.0, true)
		canvas.draw_circle(point, 1.9 * mark, Color("83e4ff"), true, -1.0, true)
