extends Node
## Presses through the debug menu as a playtester would: into the move viewer
## and out again, by the key and by the row, mid-move too, then to every point
## of both chapters.

const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_tree().current_scene = null
	Engine.time_scale = 4.0
	GameState.start_story()
	GameState.temporary_playtest = true
	WorldCatalog.travel({"destination_location": "greymere", "destination_spawn": "fountain", "transition_type": "fade"})
	await _settle()
	var here := get_tree().current_scene as WorldLocation
	check(here != null, "Greymere opens")
	var stood: Vector2i = here._player.tile
	for way in ["cancel", "row", "mid-move"]:
		here = get_tree().current_scene as WorldLocation
		here.open_menu()
		here._pause._debug_action("preview")
		await _settle()
		var viewer: Node = get_tree().current_scene
		check(viewer != null and viewer.has_method("leave"), "the viewer opens")
		if way == "row":
			viewer.row = viewer.rows.find(viewer.LEAVE)
			viewer.play_row()
		else:
			if way == "mid-move":
				viewer.row = 1
				viewer.play_row()
				await get_tree().create_timer(0.2).timeout
				check(viewer.busy, "a move is playing")
			var press := InputEventAction.new()
			press.action = "cancel"
			press.pressed = true
			Input.parse_input_event(press)
		await _settle()
		var back := get_tree().current_scene as WorldLocation
		check(back != null and back.location_id == "greymere" and back._player.tile == stood, "leaving by %s puts Kai back where he stood" % way)
	for chapter: String in StoryPoints.POINTS:
		for i in StoryPoints.POINTS[chapter].size():
			var point: Dictionary = StoryPoints.POINTS[chapter][i]
			var door := StoryPoints.jump(chapter, i)
			check(WorldCatalog.travel(door), "the jump travels: " + str(point.name))
			await _settle()
			var place := get_tree().current_scene as WorldLocation
			check(place != null and place.location_id == str(point.at[0]), "%s opens in %s" % [point.name, point.at[0]])
			if place != null:
				var said: String = str(place._dialogue._current_key) if place._dialogue.active and "_current_key" in place._dialogue else ("(talking)" if place._dialogue.active else "-")
				print("DEBUG_MENU: %-26s %-18s lv%d %s | %s | party %s" % [point.name, place.location_id, GameState.level, said,
					QuestMap.objective(QuestMap.followed_quest()).get("text", "-"), GameState.party.map(func(m: Dictionary) -> String: return str(m.id))])
	print("DEBUG_MENU_SMOKE: %d failures" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _settle() -> void:
	await get_tree().create_timer(0.3).timeout
	while SceneTransition._busy:
		await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
