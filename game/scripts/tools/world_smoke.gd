extends Node
## Drives actual movement, interactions, fades and save/load across all interiors.
var failures: Array[String] = []
var world: WorldLocation

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _ready() -> void:
	get_tree().current_scene = null # keep the harness alive across real scene changes
	GameState.start_new_game("neutral")
	GameState.set_flag("overworld_onboarding_seen")
	Engine.time_scale = 8
	SceneTransition.change_scene("res://scenes/overworld/greymere.tscn")
	await settled()
	check(world.location_id == "greymere", "new game location")
	check(world._player.tile == Vector2i(17,29), "approach spawn")
	# Every step sounds exactly once, even on frames so long a step begins
	# past its midpoint (a slow browser tab). Drive the player directly.
	var walker := world._player
	var start_tile := walker.tile
	var heard := walker.footfalls
	var steps := 0
	Input.action_press("move_left")
	for i in 10:
		var before := walker.tile
		walker._process(0.13)
		if walker.tile != before: steps += 1
		check(not (walker._footfall_due and walker._step_progress >= 0.5), "footstep skipped on a long frame")
	Input.action_release("move_left")
	while walker.is_moving(): walker._process(0.13)
	check(steps >= 3 and walker.footfalls - heard == steps, "footsteps %d for %d steps on long frames" % [walker.footfalls - heard, steps])
	await walk_to(start_tile)
	# Interacting leans the drawn body toward the target and settles back,
	# without moving the tile or the camera.
	var body: Sprite2D = walker._sprite._sprite
	var camera_before: Vector2 = world._camera.position
	walker.reach()
	var leaned := false
	for i in 12:
		await get_tree().process_frame
		leaned = leaned or body.position.length() > 0.5
	await get_tree().create_timer(0.3).timeout
	check(leaned and body.position == Vector2.ZERO and walker.tile == start_tile, "interact anticipation lean")
	check(world._camera.position == camera_before, "anticipation moved the camera")
	# The south road leaves town from its left, centre and right lanes, with
	# a real held key and no button press; the route's west mouth comes back
	# the same way, and an arrival never bounces straight back.
	for lane in [0, 1, 2]:
		await walk_to(Vector2i(16 + lane, 31))
		await hold("move_down", 0.5)
		await settled()
		check(world.location_id == "route_01", "town exit lane %d reaches Route 01" % lane)
		check(world._player.tile == Vector2i(5,18), "route arrival spawn, lane %d" % lane)
		await get_tree().create_timer(0.4).timeout
		check(world.location_id == "route_01", "no bounce back after arriving, lane %d" % lane)
		await walk_to(Vector2i(3, 17 + lane))
		await hold("move_left", 0.5)
		await settled()
		check(world.location_id == "greymere" and world._player.tile == Vector2i(17,29), "route exit lane %d returns to town" % lane)
	# Standing on the edge row, or walking along it, never travels: only
	# pushing outward does.
	await walk_to(Vector2i(16,31))
	await hold("move_right", 0.3)
	await get_tree().create_timer(0.3).timeout
	check(world.location_id == "greymere", "walking along the edge row does not travel")
	await walk_to(Vector2i(17,29))
	# Townsfolk turn to face you from whichever side you talk to them.
	var faced := 0
	for tile in world._npc_tiles:
		for side in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
			if not world.is_walkable(tile + side):
				continue
			await walk_to(tile + side)
			world._player.facing = -side
			interact()
			var expected: String = {Vector2i.LEFT: "west", Vector2i.RIGHT: "east", Vector2i.DOWN: "down", Vector2i.UP: "up"}[side]
			check(world._npc_tiles[tile]._sprite._facing == expected, "%s faces the player from %s" % [world._npc_tiles[tile].npc_name, expected])
			faced += 1
			while world._dialogue.active: world._dialogue._advance()
	check(faced >= 2 * world._npc_tiles.size(), "townsfolk faced from several sides")
	# They breathe while idle, each on its own phase. Sampled several times,
	# since two samples a whole breath apart can land on the same scale.
	var first: Array[Vector2] = []
	for npc in world._npc_tiles.values():
		first.append(npc._sprite._sprite.scale)
	var changed: Dictionary = {}
	for _sample in 8:
		await get_tree().create_timer(0.07).timeout
		var index := 0
		for npc in world._npc_tiles.values():
			if not npc._sprite._sprite.scale.is_equal_approx(first[index]): changed[index] = true
			index += 1
	var moved := changed.size()
	check(moved == world._npc_tiles.size(), "townsfolk breathe while idle")
	await walk_to(Vector2i(17,29))
	# Every unlocked building in town, including ones added later.
	var buildings: Array[Dictionary] = []
	for candidate in world.definition.doors:
		if not bool(candidate.get("locked", false)) and bool(WorldCatalog.location(str(candidate.destination_location)).get("interior", false)): buildings.append(candidate)
	check(buildings.size() >= 6, "explorable buildings")
	for door in buildings:
		var building: String = str(door.building_id)
		var target := WorldCatalog.tile(door.tile)
		await walk_to(target + Vector2i.DOWN)
		world._player.facing = Vector2i.UP
		check(world.context_verb() == "Enter", "contextual entrance: " + building)
		check(not world.is_walkable(target), "door must require interaction")
		interact()
		await settled()
		check(world.location_id == door.destination_location, "entered: " + building)
		check(not world._player.movement_locked, "movement restored: " + building)
		var saved_tile := world._player.tile
		world._remember_position()
		check(SaveManager.save_game(), "interior save")
		GameState.player_tile = Vector2i(-9,-9)
		check(SaveManager.load_game(), "interior load")
		SceneTransition.change_scene(GameState.current_scene)
		await settled()
		check(world._player.tile == saved_tile, "restored interior tile")
		# Traverse to every resident and inspectable furnishing using live movement.
		for tile in world._npc_tiles:
			await approach(tile)
			interact()
			if world.location_id == "gell_shop":
				check(world._trade.active, "shopkeeper opens shop")
				world._trade.close()
			else:
				check(world._dialogue.active, "resident dialogue")
				while world._dialogue.active: world._dialogue._advance()
		for tile in world._interactions:
			await approach(tile)
			interact()
			if world._trade.active:
				check(world.location_id == "gell_shop", "only shop counter opens trade")
				world._trade.close()
			else:
				check(world._dialogue.active, "furniture inspection")
				while world._dialogue.active: world._dialogue._advance()
		var plants := 0
		for child in world.get_children():
			if child is WorldProp:
				var item: Dictionary = child.get_meta("definition", {})
				var footprint := WorldCatalog.footprint(item)
				if item.get("align_to_footprint", false):
					var center_x := float(footprint.position.x * 2 + footprint.size.x) * 8.0
					check(is_equal_approx(child.position.x, center_x), "furniture aligns to its footprint: " + building)
				if item.get("asset") == "interior_plant":
					plants += 1
					check(not world.is_walkable(footprint.position), "plant blocks its visible tile: " + building)
		check(plants > 0, "authored plants present: " + building)
		await approach(Vector2i(10, 12))
		check(world.context_verb() == "Leave", "left half of interior door: " + building)
		var exit_tile := Vector2i(11, 12)
		await approach(exit_tile)
		check(world.context_verb() == "Leave", "contextual exit")
		interact()
		await settled()
		check(world.location_id == "greymere", "returned to town")
		check(world._player.tile == WorldCatalog.tile(world.definition.spawn_points[door.return_spawn].tile), "correct outside door")
	# The sealed gate uses the original story key and enters original party setup.
	await approach(Vector2i(17,5))
	interact()
	check(world._dialogue.active, "Court dialogue starts")
	while world._dialogue.active: world._dialogue._advance()
	while SceneTransition._busy: await get_tree().process_frame
	check(get_tree().current_scene.scene_file_path == "res://scenes/ui/party_setup.tscn", "Court reaches party setup")
	check(GameState.location_spawn == "court_return", "Court return saved")
	# Exercise the battle-return location contract; combat itself is exercised by presentation_smoke.
	GameState.set_flag("post_battle_scene_pending")
	SceneTransition.change_scene("res://scenes/overworld/greymere.tscn")
	await settled()
	check(world._player.tile == Vector2i(17,7), "battle return spawn")
	while world._dialogue.active: world._dialogue._advance()
	Engine.time_scale = 1
	# A room must own every node it builds: a dry interior used to leave its
	# water node behind on each visit.
	for id in ["inn", "court_stair", "court_gallery", "court_chamber"]:
		var strays := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var room := PaintedInterior.new()
		room.setup(WorldCatalog.location(id))
		add_child(room)
		room.free()
		check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= strays, "%s leaves nodes behind" % id)
	print("WORLD_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)

func settled() -> void:
	while SceneTransition._busy: await get_tree().process_frame
	await get_tree().process_frame
	world = get_tree().current_scene as WorldLocation

func hold(action: String, seconds: float) -> void:
	## Hold a direction like a player would, letting go as soon as the map
	## changes (or after `seconds`), so arrival spawns can be checked.
	var from := world
	Input.action_press(action)
	var left := seconds
	while left > 0.0 and not SceneTransition._busy and is_instance_valid(from) and get_tree().current_scene == from:
		await get_tree().process_frame
		left -= get_process_delta_time()
	Input.action_release(action)
	while SceneTransition._busy: await get_tree().process_frame

func interact() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	world._unhandled_input(event)

func approach(target: Vector2i) -> void:
	for direction in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
		if world.is_walkable(target+direction):
			await walk_to(target+direction)
			world._player.facing = -direction
			return
	check(false,"No approach to " + str(target))

func walk_to(goal: Vector2i) -> void:
	var start := world._player.tile
	var frontier: Array[Vector2i] = [start]
	var parents: Dictionary = {start:start}
	while not frontier.is_empty() and not parents.has(goal):
		var tile: Vector2i = frontier.pop_front()
		for direction in [Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
			var next: Vector2i = tile+direction
			if world.is_walkable(next) and not parents.has(next):
				parents[next] = tile
				frontier.append(next)
	if not parents.has(goal):
		check(false,"No route to " + str(goal))
		return
	var path: Array[Vector2i] = []
	var cursor := goal
	while cursor != start:
		path.push_front(cursor)
		cursor = parents[cursor]
	for next in path:
		var delta := next-world._player.tile
		var action: String = {Vector2i.UP:"move_up",Vector2i.DOWN:"move_down",Vector2i.LEFT:"move_left",Vector2i.RIGHT:"move_right"}[delta]
		Input.action_press(action)
		var frames := 0
		while world._player.tile != next and frames < 120:
			await get_tree().process_frame
			frames += 1
		Input.action_release(action)
		while world._player.is_moving(): await get_tree().process_frame
		check(world._player.tile == next,"Movement reached " + str(next))
