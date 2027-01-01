extends Node
class_name SceneCompany
## Whoever speaks in a scene is there for it. When a conversation has a line
## for somebody who is elsewhere (indoors, across the village, off down the
## road), they walk into frame a line before they need it, stand by Kai, and
## walk back when it is over: to the spot the story now gives them, or away.
##
## An entry brings in its speaker ("portrait"), and anyone its narration puts
## in the scene ("shows": [portrait ids]). "arrives" holds a speaker back until
## their own line. Presentation only: nobody here blocks a tile, and the
## authored people of the map are only hidden while their double is walking.

const TILE := 16
const PACE := 5.5           # tiles per second ...
const LONGEST := 2.4        # ... but nobody is waited for longer than this
const NEAR := 4             # steps from Kai somebody may stand
const DOOR_REACH := 18      # steps from the scene to their own front door
const FADE := 0.16
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var _map: WorldLocation
var _here: Dictionary = {}  # person -> {node, sprite, spot, walk, leaving}


func setup(map: WorldLocation) -> void:
	_map = map


func gather(entries: Array, index: int) -> void:
	## Called with every new entry of a conversation.
	for i in range(index, mini(index + 2, entries.size())):
		var entry: Dictionary = entries[i]
		if i > index and bool(entry.get("arrives", false)):
			continue
		var wanted: Array = [str(entry.get("portrait", ""))]
		wanted.append_array(entry.get("shows", []))
		for key in wanted:
			if str(key) != "" and str(key) != StoryStage.PLAYER:
				_bring(str(key), str(entry.get("speaker", "")) if key == wanted[0] else "")


func part() -> void:
	## The conversation is over and the map is up to date with it.
	for person in _here:
		var guest: Dictionary = _here[person]
		guest.leaving = true
		var from := _tile_of(guest.node)
		var own := _resident(person, str(guest.name))
		var route: Array[Vector2i] = []
		if own != null:
			own.visible = false
			route = _route(from, own.tile)
		if route.is_empty():
			if own != null:
				own.visible = true
			route = _way_in(person, from)
			route.reverse()
		_walk(person, route, own)


func people() -> Array:
	return _here.keys()


func spot_of(key: String) -> Vector2i:
	return _here[_person(key)].spot if _here.has(_person(key)) else Vector2i(-1, -1)


# ── Who ──────────────────────────────────────────────────────────────

static func _person(key: String) -> String:
	## One id for a person, whichever of their names a file uses.
	var aliases: Dictionary = OverworldSprite.authored_manifest().get("aliases", {})
	return str(aliases.get(key, CharacterPresentation.record_for(key).get("canonical_id", key)))


func _resident(person: String, called: String) -> OverworldNPC:
	## Their authored place on this map, if the story has them here now.
	for i in _map._people:
		var record: Dictionary = _map.definition.npcs[i]
		if _person(str(record.sprite_key)) == person or (called != "" and str(record.name) == called):
			return _map._npc_tiles.get(WorldCatalog.tile(record.tile))
	return null


func _walks_with_kai(person: String, called: String) -> bool:
	return _map.definition.get("followers", []).any(func(record: Dictionary) -> bool:
		return WorldCatalog.present(record) and (_person(str(record.sprite_key)) == person or str(record.name) == called))


func _bring(key: String, called: String) -> void:
	var person := _person(key)
	if _walks_with_kai(person, called):
		return
	if _here.has(person):
		if _here[person].leaving:
			_here[person].leaving = false
			_walk(person, _route(_tile_of(_here[person].node), _here[person].spot), null)
		return
	var own := _resident(person, called)
	if own != null and _frame(-8.0, 44.0).has_point(own.position):
		return
	var spot := _room_by_kai()
	if spot == Vector2i(-1, -1):
		return
	var route: Array[Vector2i] = []
	if own != null:
		route = _from_out_of_frame(_route(own.tile, spot))
	if route.is_empty():
		route = _way_in(person, spot)
	var node := Node2D.new()
	_map.add_child(node)
	var sprite := OverworldSprite.new()
	if route.is_empty() or not sprite.attach(node, key):
		node.queue_free()
		return
	node.position = _centre(route[0])
	node.modulate.a = 0.0
	_here[person] = {"node": node, "sprite": sprite, "spot": spot, "walk": null, "leaving": false, "name": called}
	if own != null:
		own.visible = false
	_walk(person, route, null)


# ── Where ────────────────────────────────────────────────────────────

static func _centre(tile: Vector2i) -> Vector2:
	return Vector2(tile * TILE) + Vector2.ONE * (TILE / 2.0)


static func _tile_of(node: Node2D) -> Vector2i:
	return Vector2i((node.position / TILE).floor())


func _frame(margin: float, foot := 0.0) -> Rect2:
	## What the camera shows of the map, less the dialogue panel at its foot.
	var half := PresentationLayout.CANVAS / 2.0
	var room := Vector2(_map.map_width(), _map.map_height()) * TILE
	var middle := _map._player.position + _map._look_ahead()
	for axis in 2:
		middle[axis] = clampf(middle[axis], minf(half[axis], room[axis] / 2.0), maxf(room[axis] - half[axis], room[axis] / 2.0))
	return Rect2(middle - half, PresentationLayout.CANVAS).grow(margin).grow_individual(0, 0, 0, -foot)


func _steps_from(start: Vector2i, limit: int) -> Dictionary:
	## tile -> the tile before it, walking out from `start`; in order of distance.
	var before := {start: start}
	var edge: Array[Vector2i] = [start]
	for step in limit:
		var next: Array[Vector2i] = []
		for tile in edge:
			for side in SIDES:
				var to := tile + side
				if not before.has(to) and to != _map._player.tile and _map.is_walkable(to):
					before[to] = tile
					next.append(to)
		if next.is_empty():
			break
		edge = next
	return before


func _route(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	## Walked back from `to`, so `from` may be somebody's own (blocked) tile.
	var before := _steps_from(to, 90)
	var at := from
	if not before.has(from):
		at = Vector2i(-1, -1)
		for side in SIDES:
			if before.has(from + side):
				at = from + side
				break
		if at == Vector2i(-1, -1):
			return []
	var route: Array[Vector2i] = [from]
	while at != to:
		if at != from:
			route.append(at)
		at = before[at]
	if to != from:
		route.append(to)
	return route


func _from_out_of_frame(route: Array[Vector2i]) -> Array[Vector2i]:
	## Only the part of a walk that can be seen, from just outside the picture.
	var seen := _frame(14.0)
	for i in range(route.size() - 1, -1, -1):
		if not seen.has_point(_centre(route[i])):
			return route.slice(i)
	return route


func _way_in(person: String, spot: Vector2i) -> Array[Vector2i]:
	## Where somebody who is not on this map comes from: their own front door
	## when it is close, else out of frame, else the way out of the room.
	var steps := _steps_from(spot, 40)
	var start := Vector2i(-1, -1)
	for door in _map.definition.get("doors", []):
		var step: Vector2i = WorldCatalog.tile(door.tile) + Vector2i.DOWN
		if steps.has(step) and _lives_at(person, str(door.destination_location)) and _length(steps, step) <= DOOR_REACH:
			return _trace(steps, step)
	var seen := _frame(14.0)
	var last := spot
	for tile: Vector2i in steps:
		last = tile
		if not seen.has_point(_centre(tile)):
			start = tile
			break
	if start == Vector2i(-1, -1):
		for exit in _map.definition.get("exits", []):
			for tile in exit.get("tiles", []):
				if steps.has(WorldCatalog.tile(tile)):
					return _trace(steps, WorldCatalog.tile(tile))
		start = last
	return _trace(steps, start)


static func _trace(steps: Dictionary, from: Vector2i) -> Array[Vector2i]:
	var route: Array[Vector2i] = [from]
	while steps[route[-1]] != route[-1]:
		route.append(steps[route[-1]])
	return route


static func _length(steps: Dictionary, from: Vector2i) -> int:
	return _trace(steps, from).size()


static func _lives_at(person: String, place: String) -> bool:
	return WorldCatalog.location(place).get("npcs", []).any(func(record: Dictionary) -> bool:
		return WorldCatalog.present(record) and _person(str(record.sprite_key)) == person)


func _room_by_kai() -> Vector2i:
	## A free tile a couple of steps from him: beside or beyond him rather
	## than below, where the words are.
	var kai := _map._player.tile
	var taken: Array = _here.values().map(func(guest): return guest.spot)
	taken.append_array(_map._company._trail)
	taken.append(kai + _map._player.facing)
	var best := Vector2i(-1, -1)
	var best_score := INF
	for tile: Vector2i in _steps_from(kai, NEAR):
		if taken.has(tile) or tile == kai:
			continue
		var away := tile - kai
		var score := absf(Vector2(away).length() - 2.0) + (2.5 * away.y if away.y > 0 else 0.0) + (0.6 if away.x == 0 else 0.0)
		for other: Vector2i in taken:
			if other != kai and (other - tile).length_squared() == 1:
				score += 0.35   # shoulder to shoulder only when it is crowded
		if score < best_score:
			best = tile
			best_score = score
	return best


# ── Walking ──────────────────────────────────────────────────────────

func _walk(person: String, route: Array[Vector2i], home: OverworldNPC) -> void:
	var guest: Dictionary = _here[person]
	var node: Node2D = guest.node
	var sprite: OverworldSprite = guest.sprite
	if guest.walk != null:
		(guest.walk as Tween).kill()
	var walk := node.create_tween()
	guest.walk = walk
	var leaving: bool = guest.leaving
	var paces := maxi(0, route.size() - 1)
	var time := minf(paces / PACE, LONGEST)
	if not leaving:
		walk.parallel().tween_property(node, "modulate:a", 1.0, FADE)
	if paces > 0:
		walk.parallel().tween_method(func(along: float) -> void:
			var leg := mini(int(along), paces - 1)
			var from := route[leg]
			var to := route[leg + 1]
			node.position = _centre(from).lerp(_centre(to), along - leg).round()
			sprite.set_facing(to - from)
			sprite.set_walk_phase(along - leg, leg % 2)
			, 0.0, float(paces), time)
	walk.tween_callback(func() -> void:
		sprite.rest()
		if not leaving:
			sprite.set_facing(RoadCompany._quarter(_map._player.tile - guest.spot)))
	if not leaving:
		return
	if is_instance_valid(home):
		walk.tween_callback(func() -> void:
			if is_instance_valid(home):
				home.visible = true)
	else:
		walk.tween_property(node, "modulate:a", 0.0, FADE)
	walk.tween_callback(func() -> void:
		_here.erase(person)
		node.queue_free())
