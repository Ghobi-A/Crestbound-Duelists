extends Node
## Whoever speaks in a scene is in the picture when they do (SceneCompany):
## for every conversation with a speaker who lives elsewhere, they have come
## by their line, stand on free ground of their own, and are gone again
## afterwards with the people of the map back in their places.
##     shots=<folder>  also saves a picture at each line (not headless)

const SCENES := [
	{"location": "greymere", "dialogue": "abnormal_signs", "stage": "abnormal", "tile": [17, 15]},
	{"location": "greymere", "dialogue": "almyra_arrives", "stage": "cordon", "tile": [17, 12]},
	{"location": "greymere", "dialogue": "danfor_cordon", "stage": "cordon", "tile": [17, 10], "flags": ["heard_the_note"]},
	{"location": "greymere", "dialogue": "aftermath", "stage": "aftermath", "tile": [18, 12], "flags": ["wick_helped"]},
	{"location": "greymere", "dialogue": "the_rope", "stage": "cordon", "tile": [17, 8],
		"flags": ["wick_helped", "herbs_delivered", "ferris_ledger_returned", "crates_delivered", "joey_wager_won", "hobb_stays"]},
	{"location": "greymere", "dialogue": "custody_decided", "stage": "aftermath", "tile": [18, 12]},
	{"location": "route_01", "dialogue": "duchess_camp", "stage": "village", "tile": [63, 21], "flags": ["duchess_asked"]},
	{"location": "gell_shop", "dialogue": "gell_talk", "stage": "village", "tile": [11, 6]},
	{"location": "civara_hall", "dialogue": "civara_classification", "stage": "civara", "tile": [14, 9]},
	{"location": "court_chamber", "dialogue": "chamber_choir", "stage": "incident", "tile": [14, 9], "flags": ["kai_bonded"]},
	{"location": "trial_yard", "dialogue": "ch2_yard", "stage": "candidates", "tile": [18, 20], "class": "warrior"},
	{"location": "crossing_gate", "dialogue": "ch2_severin", "stage": "crossing", "tile": [16, 17], "class": "warrior"},
]
const UNSEEN := ["player", ""]

var failures: Array[String] = []
var walked := 0
var shots := ""


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("shots="):
			shots = argument.trim_prefix("shots=")
	if shots == "":
		Engine.time_scale = 10.0
	await get_tree().process_frame
	for scene in SCENES:
		await play(scene)
	# Who was there when a fight began is there when it is won.
	await around_a_fight("duchess_camp", "duchess_loose", Vector2i(63, 21), ["duchess_asked", "duchess_seen_road"], "route01_rustlers_won", ["hobb", "wick", "joey"], "joey")
	await around_a_fight("buyers_hollow", "hobb_ledge", Vector2i(77, 10), ["route01_rustlers_won", "duchess_loose", "duchess_found", "wick_asked"], "route01_buyers_won", ["hobb", "ridge_cutter", "hired_sword"], "")
	await chamber()
	await chase()
	check(walked >= 15, "only %d people ever walked in" % walked)
	print("SCENE_COMPANY_SMOKE: %d people walked in, %d failures" % [walked, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func play(scene: Dictionary) -> void:
	GameState.start_story()
	GameState.story_stage = str(scene.stage)
	GameState.player_class_id = str(scene.get("class", ""))
	for flag in scene.get("flags", []):
		GameState.set_flag(flag)
	for trigger in WorldCatalog.location(scene.location).get("triggers", []):
		GameState.set_flag("seen_" + str(trigger.id))   # the scene under test and nothing else
	GameState.location_id = str(scene.location)
	GameState.location_revision = 1
	GameState.location_spawn = ""
	GameState.player_tile = Vector2i(scene.tile[0], scene.tile[1])
	var map: WorldLocation = load(str(WorldCatalog.location(scene.location).scene)).instantiate()
	add_child(map)
	await get_tree().create_timer(0.1).timeout
	check(map._player.tile == GameState.player_tile and map.is_walkable(map._player.tile), "%s: Kai cannot stand at %s" % [scene.dialogue, scene.tile])
	var company: SceneCompany = map._scene
	var entries := DialogueBox._present(map._dialogue._dialogue_data[scene.dialogue])
	check(not entries.is_empty(), str(scene.dialogue) + ": nothing to say")
	var people := map.get_children().filter(func(node): return node is OverworldNPC).size()
	for i in entries.size():
		company.gather(entries, i)
		if i == 0 or not company.people().is_empty():
			await get_tree().create_timer(SceneCompany.LONGEST + 0.3).timeout
		for key in [str(entries[i].get("portrait", ""))] + entries[i].get("shows", []):
			if not UNSEEN.has(str(key)):
				_in_the_picture(map, scene, str(key), str(entries[i].get("speaker", "")))
		if shots != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [shots, scene.dialogue, i])
	walked += company.people().size()
	var spots: Array = company.people().map(func(person): return company._here[person].spot)
	for spot in spots:
		check(spots.count(spot) == 1, "%s: two people on one tile" % scene.dialogue)
		check(map.is_walkable(spot) and spot != map._player.tile, "%s: somebody stands in something at %s" % [scene.dialogue, spot])
	company.part()
	await get_tree().create_timer(SceneCompany.LONGEST + 0.5).timeout
	check(company.people().is_empty(), "%s: still there afterwards: %s" % [scene.dialogue, company.people()])
	check(map.get_children().filter(func(node): return node is OverworldNPC and node.visible).size() == people, "%s: somebody from the map is missing afterwards" % scene.dialogue)
	map.queue_free()
	await get_tree().process_frame


func around_a_fight(before: String, after: String, tile: Vector2i, flags: Array, won: String, people: Array, joins: String) -> void:
	GameState.start_story()
	GameState.story_stage = "village"
	for flag in flags:
		GameState.set_flag(flag)
	for trigger in WorldCatalog.location("route_01").get("triggers", []):
		GameState.set_flag("seen_" + str(trigger.id))
	GameState.location_id = "route_01"
	GameState.location_revision = 1
	GameState.player_tile = tile
	var stood := {}
	for half in 2:
		var map: WorldLocation = load(str(WorldCatalog.location("route_01").scene)).instantiate()
		add_child(map)
		# The scene is played here, not by the map as well.
		map.definition = map.definition.merged({"triggers": []}, true)
		if half == 1:
			# Before a frame can clear them: a real return opens on this line.
			check(map._scene._stood.size() >= people.size(), "%s: only %s were remembered" % [after, map._scene._stood])
		var entries := DialogueBox._present(map._dialogue._dialogue_data[before if half == 0 else after])
		for i in entries.size():
			map._scene.gather(entries, i)
			if half == 0:
				await get_tree().create_timer(SceneCompany.LONGEST + 0.3).timeout
		for person: String in people:
			var at := _whereabouts(map, person)
			if half == 0:
				stood[person] = at
			check(at.size() == 1, "%s: %d of %s in the picture" % [before if half == 0 else after, at.size(), person])
			check(at == stood[person], "%s: %s was at %s before the fight and is at %s after it" % [after, person, stood[person], at])
		if half == 0:
			map._scene.stay()
			GameState.set_flag(won)
		else:
			for entry in entries:
				for flag in entry.get("effects", {}).get("flags", []):
					GameState.set_flag(flag)
			map._refresh_story_state()
			map._scene.part()
			var until := Time.get_ticks_msec() + 4000
			while Time.get_ticks_msec() < until and not map._scene.people().is_empty():
				if joins != "":
					check(_whereabouts(map, joins).size() == 1, "%s: %d of %s while the scene breaks up" % [after, _whereabouts(map, joins).size(), joins])
				await get_tree().process_frame
			check(map._scene.people().is_empty(), "%s: still there afterwards: %s" % [after, map._scene.people()])
		map.queue_free()
		await get_tree().process_frame


func chamber() -> void:
	## Three fights and a film in the Radial Chamber, and Joey keeps to his
	## place behind the plinth from Kai's first step in to the last of them.
	GameState.start_story()
	GameState.story_stage = "incident"
	GameState.location_id = "court_chamber"
	GameState.location_revision = 1
	var steps := [
		["chamber_joey", ["court_gallery_husk_won"]], ["chamber_anchor", ["court_protect_joey_won"]],
		["chamber_bond", ["court_anchor_won"]], ["chamber_choir", ["kai_bonded"]],
	]
	for step in steps:
		for flag in step[1]:
			GameState.set_flag(flag)
		for trigger in WorldCatalog.location("court_chamber").get("triggers", []):
			GameState.set_flag("seen_" + str(trigger.id))
		GameState.player_tile = Vector2i(3, 12)
		var map: WorldLocation = load(str(WorldCatalog.location("court_chamber").scene)).instantiate()
		add_child(map)
		var entries := DialogueBox._present(map._dialogue._dialogue_data[step[0]])
		for i in entries.size():
			map._scene.gather(entries, i)
			check(_whereabouts(map, "joey") == [Vector2i(14, 9)], "%s: Joey is at %s" % [step[0], _whereabouts(map, "joey")])
		check(not map._scene.people().has("joey"), "%s: Joey crosses the room to speak" % step[0])
		map._scene.stay()
		map.queue_free()
		await get_tree().process_frame


func _whereabouts(map: WorldLocation, person: String) -> Array:
	## The tile of everybody on the map who can be seen and is this person.
	var at := []
	if map._scene._here.has(person) and map._scene._here[person].node.modulate.a > 0.99:
		at.append(SceneCompany._tile_of(map._scene._here[person].node))
	var own := map._scene._resident(person, "")
	if own != null and own.visible:
		at.append(own.tile)
	var mate := map._company.follower(func(record: Dictionary) -> bool: return SceneCompany._is(record, person, ""))
	if mate != null and mate.visible:
		at.append(SceneCompany._tile_of(mate))
	return at


func chase() -> void:
	## Kai runs flat out after Duchess. However fast he goes, there is one
	## goat on the road: never a second already waiting at the next spot.
	GameState.start_story()
	GameState.story_stage = "village"
	GameState.set_flag("duchess_asked")
	GameState.location_id = "route_01"
	GameState.location_revision = 1
	GameState.player_tile = Vector2i(10, 12)
	var map: WorldLocation = load(str(WorldCatalog.location("route_01").scene)).instantiate()
	add_child(map)
	await get_tree().process_frame
	for trigger in map.definition.get("triggers", []):
		GameState.set_flag("seen_" + str(trigger.id))
	Engine.time_scale = 1.0
	var way := [Vector2i(10, 12), Vector2i(36, 12), Vector2i(36, 20), Vector2i(52, 22), Vector2i(64, 22)]
	var most := 0
	var fewest := 9
	for leg in way.size() - 1:
		var steps := maxi(absi(way[leg + 1].x - way[leg].x), absi(way[leg + 1].y - way[leg].y))
		for step in steps:
			var tile := Vector2i(Vector2(way[leg]).lerp(Vector2(way[leg + 1]), float(step + 1) / steps).round())
			map._player.tile = tile
			map._player.position = SceneCompany._centre(tile)
			map._company.stepped(tile)
			await get_tree().create_timer(0.07).timeout
			var goats := map.get_children().filter(func(node): return node is Node2D and node.visible and not node.is_queued_for_deletion() \
				and (node == map._company._runaway.get("node") or (node is OverworldNPC and node.npc_name == "Duchess"))).size()
			most = maxi(most, goats)
			fewest = mini(fewest, goats)
	await get_tree().create_timer(4.0).timeout
	check(most == 1 and fewest == 1, "chasing Duchess showed between %d and %d goats" % [fewest, most])
	check(GameState.has_flag("duchess_seen_road"), "Duchess was never chased to the camp")
	var tied: OverworldNPC = map._npc_tiles.get(Vector2i(69, 22))
	check(tied != null and tied.visible and map._company._runaway.is_empty(), "Duchess did not end up tied at the camp")
	map.queue_free()
	await get_tree().process_frame


func _in_the_picture(map: WorldLocation, scene: Dictionary, key: String, called: String) -> void:
	var company: SceneCompany = map._scene
	var person := SceneCompany._person(key)
	if company._walks_with_kai(person, called):
		return
	var at := Vector2.INF
	if company._here.has(person):
		var guest: Dictionary = company._here[person]
		check(guest.node.modulate.a > 0.99 and SceneCompany._tile_of(guest.node) == guest.spot, "%s: %s has not arrived" % [scene.dialogue, key])
		at = guest.node.position
	else:
		var own := company._resident(person, called)
		if own != null and own.visible:
			at = own.position
	check(at != Vector2.INF, "%s: %s speaks from nowhere" % [scene.dialogue, key])
	check(at == Vector2.INF or company._frame(0.0).has_point(at), "%s: %s speaks from out of the picture" % [scene.dialogue, key])
