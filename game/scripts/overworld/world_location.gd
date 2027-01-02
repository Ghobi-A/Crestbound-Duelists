extends Node2D
class_name WorldLocation
## Shared playable map: terrain, object footprints, residents and metadata doors.
@export var location_id := "greymere"
const TILE := 16
var definition: Dictionary
var _player: OverworldPlayer
var _camera: Camera2D
var _dialogue: DialogueBox
var _hud: WorldHud
var _last_trigger := ""  # the trigger whose line is playing or just played
var _turn_back := Vector2i.ZERO  # its step_back, applied when the line closes
var _trade: TradePanel
var _minigame: MiniGameOverlay
var _resident_stage := ""
var _people: Array = []         # which of the location's npcs stand here now
var _npc_tiles: Dictionary = {}
var _blocked: Dictionary = {}
var _doors: Dictionary = {}
var _interactions: Dictionary = {}
var _exits: Dictionary = {}   # edge tile -> exit (walk outward to travel)
var _camera_follow := Vector2.ZERO
const CAMERA_LOOK_AHEAD := Vector2(0, -24)
## Civara's fronts stand taller than the view above Kai's head, so near a
## location's "facades" row the camera looks further up. It depends only on
## where he stands, never on time, so he still holds steady on screen.
const FACADE_LOOK := -54.0
const FACADE_REACH := 6.0   # tiles over which the view lifts
const CHAPTER_DIALOGUE := "res://data/dialogue/chapter_one.json"
const CHAPTER_TWO_DIALOGUE := "res://data/dialogue/chapter_two.json"
const SIDE_QUEST_DIALOGUE := "res://data/dialogue/side_quests.json"
const CINEMATIC_SCENE := "res://scenes/cinematics/opening.tscn"
var _engagement_busy := false
var _pending_world_encounter := ""
var _pending_victory_flag := ""
var _encounter_rng := RandomNumberGenerator.new()
var _encounter_state: Dictionary = {}
var _trainers: Dictionary = {}
var _menu_open := false
var _pause: PauseMenu
var _company: RoadCompany       # who walks with Kai, runs from him, or talks as he goes
var _scene: SceneCompany         # who comes over for a conversation
const PARTY_SETUP_SCENE := "res://scenes/ui/party_setup.tscn"
const BATTLE_SCENE := "res://scenes/battle/party_battle.tscn"
var _pending_opening := ""      # "surprise" when Kai came at them from behind
const VIEW_GROUP := "world_view"
var _view: Hd2dWorld            # the 3D picture of this map, when it is chosen

func _ready() -> void:
	process_priority = 10   # after the player has moved this frame
	definition = WorldCatalog.location(location_id)
	if definition.is_empty():
		push_error("Unknown world location: " + location_id)
		return
	# Returning from an interrupted setup/scene never leaves a stale encounter lock.
	if not GameState.world_battle.is_empty(): GameState.finish_world_battle("cancel")
	y_sort_enabled = true
	# travel() records where we came from; reloads and battle returns don't.
	var arriving := GameState.arrived_from != "" and GameState.arrived_from != location_id
	GameState.arrived_from = ""
	_encounter_state = GameState.world_encounters.get(location_id, {"cooldown": 0})
	if arriving:
		# Every entry, not only the first visit, starts with breathing room.
		_encounter_state.cooldown = maxi(int(_encounter_state.get("cooldown", 0)), int(definition.get("arrival_grace_steps", 0)))
	_encounter_rng.seed = int(definition.get("encounter_seed", 1901))
	if _encounter_state.has("rng_state"): _encounter_rng.state = int(str(_encounter_state.rng_state))
	_build_world()
	_build_dialogue()
	_build_npcs()
	_build_player()
	_build_camera()
	_hud = WorldHud.new()
	add_child(_hud)
	_scene = SceneCompany.new()
	add_child(_scene)
	_scene.setup(self)
	_company = RoadCompany.new()
	add_child(_company)
	_company.setup(self, _hud)
	_dialogue.entry_shown.connect(_scene.gather)
	_trade = TradePanel.new()
	add_child(_trade)
	_minigame = MiniGameOverlay.new()
	add_child(_minigame)
	_minigame.finished.connect(_on_minigame_finished)
	_pause = PauseMenu.new()
	add_child(_pause)
	_pause.closed.connect(_on_menu_closed)
	_pause.save_requested.connect(_on_menu_save)
	_pause.title_requested.connect(func() -> void: SceneTransition.change_scene("res://scenes/boot/boot.tscn"))
	add_to_group(VIEW_GROUP)
	refresh_view()
	_hud.show_location(str(definition.get("hud_name", definition.name)).to_upper())
	GameState.current_scene = str(definition.scene)
	GameState.location_id = location_id
	GameState.location_revision = 1
	GameState.player_tile = _player.tile
	AudioRouter.play_music(str(definition.music_id))
	AudioRouter.play_ambience(str(definition.get("ambience_id", "")))
	_location_started()
	SaveManager.save_game()
	# Story beats that start as Kai arrives (authored "triggers" with no area).
	_arrival_triggers()

func refresh_view() -> void:
	## Shows the map as the "World view" setting says, now and when it changes.
	var can := definition.has("painted") or definition.has("painted_interior")
	if GraphicsSettings.hd2d() and can and _view == null:
		_view = Hd2dWorld.show_for(self)
	elif not GraphicsSettings.hd2d() and _view != null:
		_view.free()
		_view = null


func _build_world() -> void:
	if definition.has("painted"):
		var painted := PaintedTerrain.new()
		painted.location_id = location_id
		painted.rows = definition.rows
		painted.path_material = str(definition.painted.path_material)
		painted.z_index = -20
		add_child(painted)
		var lighting := PaintedAtmosphere.new()
		lighting.location_id = location_id
		lighting.map_tiles = painted.map_tiles()
		lighting.props = definition.props
		add_child(lighting)
	elif definition.has("painted_interior"):
		var room := PaintedInterior.new()
		room.setup(definition)
		room.z_index = -20
		add_child(room)
		var finish := PaintedAtmosphere.new()
		finish.interior = true
		finish.cold = str(definition.painted_interior.get("style", "")) == "court"
		finish.map_tiles = Vector2(map_width(), map_height())
		add_child(finish)
	else:
		var terrain := WorldTerrain.new()
		terrain.rows = definition.rows
		terrain.interior = bool(definition.interior)
		terrain.z_index = -20
		add_child(terrain)
	for item in definition.props:
		if not WorldCatalog.present(item): continue
		add_child(WorldProp.create(item))
		var footprint := WorldCatalog.footprint(item)
		for y in range(footprint.position.y, footprint.end.y):
			for x in range(footprint.position.x, footprint.end.x):
				_blocked[Vector2i(x,y)] = true
	if definition.has("painted"):
		PaintedDressing.build(self, definition.rows, _blocked, str(definition.painted.path_material) == "paving")
		_add_flights()
	_add_reeds()
	for door in definition.doors:
		var tile := WorldCatalog.tile(door.tile)
		if not WorldCatalog.present(door):
			door = door.duplicate()
			door["locked"] = true
		_doors[tile] = door
		_blocked[tile] = true
	_refresh_interactions()
	for exit in definition.get("exits", []):
		for edge in exit.tiles:
			_exits[WorldCatalog.tile(edge)] = exit
		if exit.get("marker", false) or definition.get("painted_interior", {}).get("style", "") == "court":
			_add_exit_marker(exit)
			# Painted rooms carry their own stair art (PaintedInterior), a street
			# simply runs on, and a flight of steps is drawn whole.
			if not definition.has("painted_interior") and bool(exit.get("steps", true)):
				_add_exit_threshold(exit)
	if definition.has("painted_interior"):
		return
	var atmosphere := WorldAtmosphere.new()
	atmosphere.lights = definition.lights.filter(WorldCatalog.present)
	atmosphere.interior = bool(definition.interior)
	atmosphere.bounds = Rect2(Vector2.ZERO, Vector2(str(definition.rows[0]).length(), definition.rows.size()) * 16.0)
	atmosphere.z_index = 8
	add_child(atmosphere)

func _build_dialogue() -> void:
	_dialogue = DialogueBox.new()
	_dialogue.load_file("res://data/dialogue/greymere.json")
	# Chapter One's story scenes (StoryDirector effects, choices, staging).
	_dialogue.merge_file(CHAPTER_DIALOGUE)
	_dialogue.merge_file(CHAPTER_TWO_DIALOGUE)
	_dialogue.merge_file(SIDE_QUEST_DIALOGUE)
	_dialogue.dialogue_finished.connect(_on_dialogue_finished)
	add_child(_dialogue)

func _refresh_interactions() -> void:
	_interactions.clear()
	for item in definition.interactions:
		if WorldCatalog.present(item):
			_interactions[WorldCatalog.tile(item.tile)] = item


func _refresh_story_state() -> void:
	# A conversation can open a pickup or move the cordon without a map load.
	_refresh_interactions()
	_refresh_people()
	_company.refresh()
	_hud.refresh_objective()


func _refresh_people() -> void:
	## Rebuilt only when somebody has come or gone.
	if _resident_stage != GameState.story_stage or _present_people() != _people:
		for npc in _npc_tiles.values():
			remove_child(npc)
			npc.queue_free()
		_npc_tiles.clear()
		_trainers.clear()
		_build_npcs()


func _present_people() -> Array:
	return range(definition.npcs.size()).filter(func(i: int) -> bool: return WorldCatalog.present(definition.npcs[i]))


func _build_npcs() -> void:
	_resident_stage = GameState.story_stage
	_people = _present_people()
	for item in definition.npcs:
		if not WorldCatalog.present(item): continue
		var npc := OverworldNPC.new()
		add_child(npc)
		npc.setup(str(item.name),WorldCatalog.tile(item.tile),str(item.dialogue),PlaceholderPalette.NPC_COLOR,str(item.sprite_key),WorldCatalog.tile(item.facing))
		_npc_tiles[npc.tile] = npc
		if item.has("encounter"): _trainers[npc.tile] = item
		elif item.has("text"):
			var key := "resident_%s_%s" % [npc.tile.x, npc.tile.y]
			_dialogue._dialogue_data[key] = [{"speaker": str(item.name), "lines": [str(item.text)]}]
			npc.dialogue_key = key

func _build_player() -> void:
	var spawns: Dictionary = definition.spawn_points
	var spawn_id := GameState.location_spawn
	if GameState.location_revision != 1 or GameState.location_id != location_id:
		spawn_id = "approach" if location_id == "greymere" else "entrance"
	var tile := GameState.player_tile
	var facing := GameState.player_facing
	if spawns.has(spawn_id):
		tile = WorldCatalog.tile(spawns[spawn_id].tile)
		facing = WorldCatalog.tile(spawns[spawn_id].facing)
	if not is_walkable(tile):
		var fallback: Dictionary = spawns.values()[0]
		tile = WorldCatalog.tile(fallback.tile)
		facing = WorldCatalog.tile(fallback.facing)
	GameState.location_spawn = ""
	_player = OverworldPlayer.new()
	add_child(_player)
	_player.facing = facing
	_player.setup(self,tile)
	_player.stepped_onto.connect(_on_player_stepped)

func _build_camera() -> void:
	_camera = Camera2D.new()
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = map_width()*TILE
	_camera.limit_bottom = map_height()*TILE
	if definition.has("painted_interior"):
		# Frame the back wall rather than the empty rows below the room.
		_camera.limit_bottom = (_room_bottom()+1)*TILE
	# Smooth the target, then round once; Camera2D subpixel smoothing is disabled.
	_camera.position_smoothing_enabled = false
	_camera_follow = _player.position + _look_ahead()
	_camera.position = _camera_follow.round()
	add_child(_camera)
	_camera.make_current()

func _look_ahead() -> Vector2:
	if not definition.has("facades"):
		return CAMERA_LOOK_AHEAD
	var steps := _player.position.y / TILE - float(definition.facades) - 1.5
	return Vector2(0, lerpf(FACADE_LOOK, CAMERA_LOOK_AHEAD.y, smoothstep(0.0, FACADE_REACH, steps)))


func _room_bottom() -> int:
	for y in range(map_height()-1, -1, -1):
		if str(definition.rows[y]).contains("#"): return y
	return map_height()-1

func map_width() -> int: return definition.rows[0].length()
func map_height() -> int: return definition.rows.size()

func tile_char(tile: Vector2i) -> String:
	if tile.x < 0 or tile.y < 0 or tile.x >= map_width() or tile.y >= map_height(): return "#"
	return definition.rows[tile.y][tile.x]

func surface_at(tile: Vector2i) -> String:
	## Footstep surface: boards in homes and shops, stone in the Court and
	## the Hall, cobbles on paved paths, dirt outside.
	if bool(definition.get("interior", false)):
		return "cobble" if str(definition.get("painted_interior", {}).get("style", "")) in ["court", "classification", "civic"] else "wood"
	var path_symbols := str(definition.get("painted", {}).get("path_symbols", ":"))
	if tile_char(tile) in path_symbols:
		return "cobble" if str(definition.get("painted", {}).get("path_material", "")) in ["cobble", "paving"] else "dirt"
	return "grass"

func is_walkable(tile: Vector2i) -> bool:
	return not tile_char(tile) in definition.get("blocked_symbols", ["#","~","_"]) and not _blocked.has(tile) and not _npc_tiles.has(tile)

func movement_blocked() -> bool:
	return _dialogue.active or _menu_open or (_trade.active or _minigame.active) or SceneTransition._busy or _engagement_busy

func _process(_delta: float) -> void:
	if _player == null: return
	_player.movement_locked = movement_blocked()
	# Locked to the player's whole-pixel position (this node processes after
	# the player), so the character holds still on screen while the world
	# scrolls under them; an eased, separately rounded camera made the
	# player shimmer a pixel back and forth every frame.
	_camera_follow = _player.position + _look_ahead()
	_camera.position = _camera_follow.round()
	_hud.visible = not (_dialogue.active or _menu_open)
	_hud.show_context(context_verb())
	_hud.show_map(definition, _player.position / 16.0, _player.facing)

func _add_reeds() -> void:
	## Marshwort clumps on gatherable water tiles, so the spot reads at a glance.
	for item in definition.interactions:
		if not item.get("reeds", false) or not WorldCatalog.present(item):
			continue
		var clump := Node2D.new()
		clump.z_index = -14
		clump.position = Vector2(WorldCatalog.tile(item.tile) * TILE)
		clump.draw.connect(func() -> void:
			for i in 7:
				var x := 2.0 + i * 2.0
				var top := 3.0 + float((i * 5) % 6)
				clump.draw_line(Vector2(x, 15), Vector2(x + (i % 3 - 1) * 1.5, top), Color("3f6b3a"), 1.2)
				clump.draw_line(Vector2(x + 0.5, 15), Vector2(x + 0.5 + (i % 3 - 1), top + 2), Color("7fae5a"), 0.8)
			for leaf in [Vector2(4, 9), Vector2(10, 7), Vector2(13, 11)]:
				clump.draw_circle(leaf, 1.6, Color("9cc76a"), true, -1.0, true))
		add_child(clump)

func _add_flights() -> void:
	## Civara's steps ("^" on a paved map): treads cut from the street's own
	## stone between two low parapets. The high end is always the north one.
	if str(definition.painted.path_material) != "paving":
		return
	var stone: Texture2D = load("res://assets/environment/painted/paving.png")
	var seen := {}
	for y in map_height():
		for x in map_width():
			if definition.rows[y][x] != "^" or seen.has(Vector2i(x, y)):
				continue
			var size := Vector2i.ONE
			while x + size.x < map_width() and definition.rows[y][x + size.x] == "^": size.x += 1
			while y + size.y < map_height() and definition.rows[y + size.y][x] == "^": size.y += 1
			for j in size.y:
				for i in size.x: seen[Vector2i(x + i, y + j)] = true
			var flight := Node2D.new()
			flight.z_index = -15
			flight.position = Vector2(x, y) * TILE
			var wide := float(size.x * TILE)
			var tall := float(size.y * TILE)
			flight.draw.connect(func() -> void:
				var steps := size.y * 3
				var rise := tall / steps
				for i in steps:
					var top := i * rise
					var tone := 0.92 + 0.10 * float((i * 7) % 5) / 4.0
					var from := Rect2(float((i * 97) % 200), float((i * 61) % 480), wide * 4.7, rise * 4.7)
					flight.draw_texture_rect_region(stone, Rect2(0, top, wide, rise), from, Color(tone, tone, tone))
					flight.draw_rect(Rect2(0, top, wide, 0.8), Color(1.0, 0.95, 0.84, 0.34))
					flight.draw_rect(Rect2(0, top + rise - 1.7, wide, 1.7), Color(0.10, 0.08, 0.10, 0.62))
				for side in [0.0, wide - 4.0]:
					flight.draw_texture_rect_region(stone, Rect2(side, -3, 4, tall + 3), Rect2(40, 20, 19, minf(490.0, tall * 4.7)), Color(1.10, 1.06, 0.98))
					flight.draw_rect(Rect2(side, -3, 0.8, tall + 3), Color(1.0, 0.95, 0.84, 0.45))
					flight.draw_rect(Rect2(side + 3.2, -3, 0.8, tall + 3), Color(0.10, 0.08, 0.10, 0.60))
				flight.draw_rect(Rect2(4, 0, 2.4, tall), Color(0.10, 0.08, 0.10, 0.22)))
			add_child(flight)


func _add_exit_threshold(exit: Dictionary) -> void:
	if not WorldCatalog.present(exit) or exit.tiles.is_empty():
		return
	var threshold := Node2D.new()
	threshold.z_index = -15
	var direction := Vector2(WorldCatalog.tile(exit.direction))
	for tile in exit.tiles:
		threshold.position += (Vector2(WorldCatalog.tile(tile)) + Vector2(0.5, 0.5)) * TILE
	threshold.position /= exit.tiles.size()
	threshold.rotation = Vector2.UP.angle_to(direction)
	var width := float(exit.tiles.size() * TILE)
	threshold.draw.connect(func() -> void:
		threshold.draw_rect(Rect2(-width / 2.0, -8, width, 23), Color(0.07, 0.09, 0.11, 0.85))
		for step in 4:
			var y := -8.0 + step * 5.5
			var stone := Color("59606a").lightened(0.05 * step)
			threshold.draw_rect(Rect2(-width / 2.0 + 3, y, width - 6, 5), stone)
			threshold.draw_line(Vector2(-width / 2.0 + 3, y + 4), Vector2(width / 2.0 - 3, y + 4), Color("a39980"), 0.7)
		for side in [-1, 1]:
			var edge: float = side * (width / 2.0 - 2)
			threshold.draw_line(Vector2(edge, -8), Vector2(edge, 15), Color("b99c65"), 1.5)
			threshold.draw_circle(Vector2(edge, 13), 1.8, Color("ffd589"), true, -1.0, true)
		if location_id == "civara_forecourt" and direction == Vector2.DOWN:
			for i in range(3):
				var y := 28.0 + i * 12.0
				threshold.draw_polyline(PackedVector2Array([Vector2(-6, y + 5), Vector2(0, y), Vector2(6, y + 5)]),
					Color("ad986f"), 1.2, true)
	)
	add_child(threshold)


func _add_exit_marker(exit: Dictionary) -> void:
	var marker := Node2D.new()
	marker.z_index = -10
	var center := Vector2.ZERO
	for tile in exit.tiles:
		center += Vector2(WorldCatalog.tile(tile) * TILE) + Vector2.ONE * (TILE * 0.5)
	center /= exit.tiles.size()
	var direction := Vector2(WorldCatalog.tile(exit.direction))
	marker.position = center - direction * (TILE if direction.y != 0.0 else 2.0)
	var destination := WorldCatalog.location(str(exit.destination_location))
	var destination_name := str(destination.get("hud_name", destination.name)).trim_prefix("THE ")
	# A small gold chevron only; the destination is named in the prompt
	# when Kai is at the exit, so no signboards float over the world.
	marker.draw.connect(func():
		var tip := direction * 6.0
		var side := direction.orthogonal() * 4.0
		var shade := Color(0.05, 0.06, 0.08, 0.55)
		marker.draw_colored_polygon(PackedVector2Array([tip + Vector2(0.6, 0.8), -direction * 2.0 + side + Vector2(0.6, 0.8),
			-direction * 2.0 - side + Vector2(0.6, 0.8)]), shade)
		marker.draw_colored_polygon(PackedVector2Array([tip, -direction * 2.0 + side, -direction * 2.0 - side]),
			UiStyle.GOLD_BRIGHT)
	)
	marker.visible = WorldCatalog.present(exit)
	add_child(marker)


func _exit_at(from: Vector2i, direction: Vector2i) -> Dictionary:
	var exit: Dictionary = _exits.get(from, {})
	if exit.is_empty() or WorldCatalog.tile(exit.direction) != direction or not WorldCatalog.present(exit):
		return {}
	return exit


func try_exit(from: Vector2i, direction: Vector2i) -> bool:
	## Walking outward off a road mouth travels; anything else is a wall.
	var exit := _exit_at(from, direction)
	if exit.is_empty() or movement_blocked(): return false
	_remember_position()
	if WorldCatalog.travel(exit):
		_player.movement_locked = true
		AudioRouter.play_sfx("world", "travel")
		return true
	return false

func context_verb() -> String:
	if _player.is_moving() or _menu_open or _dialogue.active or (_trade.active or _minigame.active) or _engagement_busy: return ""
	var exit := _exit_at(_player.tile, _player.facing)
	if not exit.is_empty():
		var destination := WorldCatalog.location(str(exit.destination_location))
		var place := str(destination.get("hud_name", destination.get("name", ""))).trim_prefix("THE ").capitalize()
		return "%s: %s" % [str(exit.get("verb", "Travel")), place] if place != "" else str(exit.get("verb", "Travel"))
	var target := _player.tile + _player.facing
	if _npc_tiles.has(target): return "Surprise" if _unseen(target) else "Talk"
	if _doors.has(target): return "Inspect" if _doors[target].locked else str(_doors[target].verb)
	if _interactions.has(target): return str(_interactions[target].verb)
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or _dialogue.active or (_trade.active or _minigame.active) or SceneTransition._busy or _player.is_moving() or _engagement_busy: return
	if _menu_open: return  # the pause menu handles its own input
	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		open_menu()
	elif event.is_action_pressed("interact"):
		_try_interact()


func open_menu() -> void:
	## The field menu (PauseMenu): party, status, loadouts, class, Entities,
	## the bag, the journal, settings, saving and the title screen.
	_menu_open = true
	_remember_position()
	_pause.open()


func _on_menu_closed() -> void:
	_menu_open = false
	_hud.refresh_objective()


func _on_menu_save() -> void:
	_remember_position()
	var saved := SaveManager.save_game()
	if saved: AudioRouter.play_sfx("ui", "save")
	_pause.set_status("Saved." if saved else "Save failed.")

func _try_interact() -> void:
	if try_exit(_player.tile, _player.facing):
		get_viewport().set_input_as_handled()
		return
	var target := _player.tile + _player.facing
	if _npc_tiles.has(target) or _doors.has(target) or _interactions.has(target):
		_player.reach()
	if _npc_tiles.has(target):
		# Whoever you talk to turns to face you, whichever side you came from.
		var unseen := _unseen(target)
		_npc_tiles[target].face(-_player.facing)
		if _trainers.has(target):
			var trainer: Dictionary = _trainers[target]
			if GameState.has_flag(str(trainer.id) + "_defeated"):
				_show_text(str(trainer.after), str(trainer.name), str(trainer.get("sprite_key", "")))
			else: _engage_trainer(trainer, false, unseen)
		elif location_id == "gell_shop" and _npc_tiles[target].npc_name == "Gell" \
				and (GameState.story_stage == "legacy" or GameState.has_flag("talked_gell_story")):
			# Gell has his say once; after that, talking to him is shopping.
			_trade.open(true)
		else:
			_play_dialogue(_npc_tiles[target].dialogue_key)
	elif _doors.has(target):
		var door: Dictionary = _doors[target]
		if bool(door.locked):
			AudioRouter.play_sfx("ui", "denied")
			_play_dialogue(str(door.locked_dialogue_id))
		else:
			_remember_position()
			if WorldCatalog.travel(door):
				_player.movement_locked = true
				AudioRouter.play_sfx("world", "door")
	elif _interactions.has(target):
		var interaction: Dictionary = _interactions[target]
		if interaction.get("kind", "") == "chest":
			AudioRouter.play_sfx("world", "chest")
			var flag := str(interaction.get("flag", ""))
			var already_collected := GameState.has_flag(flag)
			_show_text(GameState.collect_world_item(interaction))
			if not already_collected and GameState.has_flag(flag):
				AudioRouter.play_sfx("world", "pickup")
			for child in get_children():
				if child is WorldProp:
					var item: Dictionary = child.get_meta("definition", {})
					if item.get("collected_flag", "") == interaction.get("flag", "") and item.has("collected_asset"):
						add_child(WorldProp.create(item))
						child.queue_free()
		elif interaction.get("kind", "") == "shop":
			_trade.open(true, str(interaction.get("shop_title", "GELL'S GOODS")))
		elif interaction.get("kind", "") == "recovery":
			# A recovery point: the party rests, and play resumes here.
			GameState.recover_party()
			GameState.set_checkpoint(location_id, str(interaction.get("spawn", "entrance")))
			SaveManager.save_game()
			AudioRouter.play_sfx("world", "recovery")
			_show_text(str(interaction.get("text", "You rest a while. Everyone is back on their feet.")))
		elif interaction.get("kind", "") == "lore":
			# An Eidros carving: what it says lives in lore.yaml (the journal's
			# Lore page shows the same entry).
			AudioRouter.play_sfx("world", "interact")
			var entry := GameState.read_lore(str(interaction.lore))
			var key := "local_lore"
			_dialogue._dialogue_data[key] = []
			if str(interaction.get("text", "")) != "":
				_dialogue._dialogue_data[key].append({"speaker": "", "lines": [str(interaction.text)]})
			if not entry.is_empty():
				_dialogue._dialogue_data[key].append({"speaker": str(entry.title), "lines": [str(entry.text)]})
			_play_dialogue(key)
		elif interaction.get("kind", "") == "court":
			_play_dialogue("court_entrance_cleared" if GameState.has_flag("hollow_court_cleared") else "court_entrance")
		elif interaction.has("dialogue"):
			AudioRouter.play_sfx("world", "interact")
			_play_dialogue(str(interaction.dialogue))
		else:
			# Reading a sign or clue can mark progress (a quest step, a rumour).
			if str(interaction.get("flag", "")) != "" and not GameState.has_flag(str(interaction.flag)):
				GameState.set_flag(str(interaction.flag))
			var inspection_key := "local_inspection"
			_dialogue._dialogue_data[inspection_key] = [{"speaker":"", "lines":[str(interaction.text)]}]
			_play_dialogue(inspection_key)

func _play_dialogue(key: String) -> void:
	if not _dialogue.has_key(key): return
	_player.movement_locked = true
	_camera.offset = Vector2(0,PresentationLayout.DIALOGUE_RECT.size.y/2.0)
	_dialogue.play(key)

func _on_dialogue_finished(_key: String) -> void:
	_camera.offset = Vector2.ZERO
	_player.movement_locked = false
	_refresh_story_state()
	# What the conversation set in motion (StoryDirector), once it has closed.
	var next := StoryDirector.take_pending()
	if next.is_empty() and _pending_world_encounter == "":
		_scene.part()
	else:
		_scene.stay()   # they are still there when Kai is back from it
	if next.has("battle"):
		_pending_world_encounter = str(next.battle)
		_pending_victory_flag = str(next.battle) + "_won"
	elif next.has("travel") and not next.has("cinematic"):
		_player.movement_locked = true
		_remember_position()
		if not StoryDirector.travel(next.travel):
			_player.movement_locked = false
			_scene.part()
		return
	elif next.has("minigame"):
		_player.movement_locked = true
		if not _minigame.open(str(next.minigame)):
			_player.movement_locked = false
			_scene.part()
		return
	elif next.has("cinematic") or next.has("scene"):
		_player.movement_locked = true
		_remember_position()
		if next.has("travel"):
			# The film plays on the way: it leads out into the new place.
			StoryDirector.place(next.travel)
		SaveManager.save_game()
		if next.has("cinematic"):
			CinematicPlayer.play_next(str(next.cinematic), str(next.get("scene", "")))
		SceneTransition.change_scene(CINEMATIC_SCENE if next.has("cinematic") else str(next.scene), "fade")
		return
	elif _turn_back != Vector2i.ZERO:
		# A closed way (a guard's "not yet"): step Kai back out of it, so the
		# same line cannot fire again while he stands there.
		_step_player_back(_turn_back)
		_turn_back = Vector2i.ZERO
	elif not _dialogue.active and _run_triggers(_player.tile, false, _last_trigger):
		return
	if _pending_world_encounter != "":
		var encounter := _pending_world_encounter
		_pending_world_encounter = ""
		_remember_position()
		var opening := _pending_opening
		_pending_opening = ""
		if GameState.begin_world_battle(encounter, _pending_victory_flag, opening):
			_player.movement_locked = true
			SaveManager.save_game()
			var hidden := bool(GameData.get_encounter(encounter).get("hidden", false))
			SceneTransition.change_scene(_battle_door(encounter, hidden), "defeat" if hidden else "spectral")
		else:
			_scene.part()   # no fight after all
		_engagement_busy = false

static func _battle_door(encounter_id: String, hidden: bool) -> String:
	## A Duelist on their own has no line to arrange, so the fight starts at
	## once. Badly hurt, the party screen still offers the way back.
	var alone := int(GameData.get_encounter(encounter_id).get("player_slots", 3)) == 1
	var hurt := GameState.party.is_empty() or GameState.badly_hurt(GameState.party[0], GameState.member_hp(GameState.party[0]))
	return BATTLE_SCENE if alone and not hurt and not hidden else PARTY_SETUP_SCENE


func _on_minigame_finished(_won: bool, lines: Array) -> void:
	_player.movement_locked = false
	var after := str(_minigame.game.get("after_dialogue", ""))
	if after != "":
		# A story game hands back to the story, whatever the result.
		_play_dialogue(after)
		return
	SaveManager.save_game()
	var text := _minigame.result_text()
	if not lines.is_empty():
		text += "  " + ", ".join(lines)
	_show_text(text)

func _remember_position() -> void:
	GameState.player_tile = _player.tile
	GameState.player_facing = _player.facing
	GameState.location_id = location_id
	GameState.current_scene = str(definition.scene)

func _on_player_stepped(tile: Vector2i) -> void:
	_remember_position()
	if not encounters_allowed(): return
	_company.stepped(tile)
	if _run_triggers(tile, false): return
	var grace := int(_encounter_state.get("cooldown", 0)) > 0
	if not grace:
		for origin in _trainers:
			var trainer: Dictionary = _trainers[origin]
			if GameState.has_flag(str(trainer.id) + "_defeated"): continue
			if WorldEncounters.sees_player(origin, WorldCatalog.tile(trainer.facing), tile, int(trainer.get("sight", 4)), is_walkable):
				_engage_trainer(trainer, true)
				return
	var encounter := WorldEncounters.roll_step(tile_char(tile), definition.get("encounter_zones", []), _encounter_state, _encounter_rng)
	encounter = WorldEncounters.rare_swap(encounter, definition.get("rare_encounter", {}), _encounter_rng)
	_encounter_state.rng_state = str(_encounter_rng.state)
	GameState.world_encounters[location_id] = _encounter_state
	if encounter != "" and bool(GameData.get_encounter(encounter).get("hidden", false)):
		# No sting and no announcement: the world simply goes dark.
		_pending_world_encounter = encounter
		_pending_victory_flag = ""
		_engagement_busy = true
		AudioRouter.stop_music(2.0)
	elif encounter != "":
		_pending_world_encounter = encounter
		_pending_victory_flag = ""
		_engagement_busy = true
		AudioRouter.play_sfx("world", "encounter")
		_show_text(str(definition.get("encounter_message", "A challenger appears. Prepare your party!")))

func encounters_allowed() -> bool:
	return not (_dialogue.active or _menu_open or (_trade.active or _minigame.active) or _engagement_busy or SceneTransition._busy or not GameState.world_battle.is_empty())

func _show_text(text: String, speaker: String = "", sprite_key: String = "") -> void:
	var event_key := "world_event"
	var entry := {"speaker": speaker, "lines": [text]}
	if StoryStage.painted(sprite_key):
		entry["portrait"] = sprite_key
	_dialogue._dialogue_data[event_key] = [entry]
	_play_dialogue(event_key)

func _unseen(tile: Vector2i) -> bool:
	## Kai is about to speak to somebody still waiting for a fight, from
	## anywhere but in front of them.
	if not _trainers.has(tile) or GameState.has_flag(str(_trainers[tile].id) + "_defeated"):
		return false
	return _player.tile - tile != WorldCatalog.tile(_trainers[tile].facing)


func _engage_trainer(trainer: Dictionary, alerted: bool, unseen := false) -> void:
	if not encounters_allowed(): return
	_engagement_busy = true
	_pending_opening = "surprise" if unseen else ""
	_player.movement_locked = true
	_pending_world_encounter = str(trainer.encounter)
	_pending_victory_flag = str(trainer.id) + "_defeated"
	AudioRouter.play_sfx("world", "encounter")
	if alerted:
		var marker := Label.new()
		marker.text = "!"
		marker.position = Vector2(-3,-38)
		marker.add_theme_font_size_override("font_size", 12)
		marker.add_theme_color_override("font_color", UiStyle.GOLD_BRIGHT)
		_npc_tiles[WorldCatalog.tile(trainer.tile)].add_child(marker)
		await get_tree().create_timer(0.45).timeout
		if not is_inside_tree(): return
		marker.queue_free()
	_show_text(str(trainer.get("surprised", trainer.intro) if unseen else trainer.intro), str(trainer.name), str(trainer.get("sprite_key", "")))

func _location_started() -> void:
	pass


func _arrival_triggers() -> void:
	## Arrival beats wait for the fade into this location to finish, so the
	## scene opens on the conversation rather than during the transition.
	await get_tree().process_frame
	while SceneTransition._busy:
		if not is_inside_tree(): return
		await get_tree().process_frame
	if is_inside_tree() and not _run_triggers(_player.tile, true):
		_scene.forget()
		_company.speak(_player.tile, true)


func _step_player_back(direction: Vector2i) -> void:
	var to := _player.tile + direction
	_player.tile = to
	_player.position = Vector2(to * _player.TILE) + Vector2(_player.TILE / 2.0, _player.TILE / 2.0)
	_player.facing = direction
	if _player._has_sheet:
		_player._sprite.set_facing(direction)
	_remember_position()


func _run_triggers(tile: Vector2i, entering: bool, skip_id := "") -> bool:
	## Authored story beats: {id, dialogue, show_if?, area?: [x, y, w, h],
	## once?: true}. Without an area a trigger fires on arriving; with one,
	## on stepping into it. A one-shot trigger records "seen_<id>"; a battle
	## beat stays repeatable (once: false, gated on its own win flag) so a
	## lost fight can always be taken up again.
	if _dialogue.active or SceneTransition._busy or not GameState.world_battle.is_empty():
		return false
	for trigger in definition.get("triggers", []):
		# The beat that just played does not fire again from where it fired.
		if skip_id != "" and str(trigger.id) == skip_id:
			continue
		var once := bool(trigger.get("once", true))
		if once and GameState.has_flag("seen_" + str(trigger.id)):
			continue
		if not WorldCatalog.present(trigger) or not _dialogue.has_key(str(trigger.dialogue)):
			continue
		var area: Array = trigger.get("area", [])
		if area.is_empty():
			if not entering:
				continue
		elif not Rect2i(int(area[0]), int(area[1]), int(area[2]), int(area[3])).has_point(tile):
			continue
		if once:
			GameState.set_flag("seen_" + str(trigger.id))
		_last_trigger = str(trigger.id)
		var back: Array = trigger.get("step_back", [])
		_turn_back = Vector2i(int(back[0]), int(back[1])) if back.size() == 2 else Vector2i.ZERO
		_play_dialogue(str(trigger.dialogue))
		return true
	return false
