class_name Hd2dWorld
extends Node3D
## The HD-2D view of a WorldLocation. The 2D map keeps running underneath
## (movement, collision, story, HUD); its drawing is switched off for the
## window and this scene is shown instead. Everything here is read from the
## 2D nodes, so whatever the game does on a map appears without being told.

const HIDDEN := 1 << 10       # canvas layer of what only the 2D game uses
const FLAT := 1 << 11         # and of what is drawn on the ground (or a wall) of the 3D one
const TALK := 0.80            # the lens comes in when people speak
const PLAIN := 0xFFFFFFFF

var map: WorldLocation
var lens: Hd2dLens
var ground: Hd2dGround
var room: Hd2dRoom
var growth: Hd2dGrowth
var air := Hd2dAir.new()
var _wanted: Dictionary = {}      # the light that air.light is easing towards
var _hour := ""
var _actors: Array[Hd2dActor] = []
var _props: Dictionary = {}       # Sprite2D -> Hd2dProp
var _new: Array[Node] = []
var _pieces: SubViewport
var _look := Vector2.INF


static func show_for(location: WorldLocation) -> Hd2dWorld:
	var view := Hd2dWorld.new()
	view.name = "Hd2dWorld"
	view.map = location
	location.add_child(view)
	return view


func _ready() -> void:
	process_priority = 20          # after the player, the map's camera and the road company
	var window := get_viewport()
	window.canvas_cull_mask = PLAIN & ~(HIDDEN | FLAT)
	Hd2dAir.open(window)
	map.visibility_layer = HIDDEN | FLAT
	add_child(air)
	_wanted = _light_here()
	for child in map.get_children():
		if child is PaintedTerrain:
			ground = Hd2dGround.new()
			add_child(ground)
			ground.build(map.location_id, child.rows, child.path_material, map.definition.get("relief", []))
		elif child is PaintedInterior:
			room = Hd2dRoom.new()
			add_child(room)
			room.build(child, self)
	for child in map.get_children():
		_take(child)
	_build_lamps()
	air.stir(_wanted.motes, Vector3(11, 2.6, 9))
	if ground != null:
		_pieces = flat_view(Rect2(Vector2.ZERO, Vector2(ground.tiles) * Hd2d.TILE), 4.0 if ground.tiles.x < 64 else 3.0)
		_pieces.render_target_update_mode = SubViewport.UPDATE_ONCE
		ground.finish(_pieces.get_texture())
		growth = Hd2dGrowth.dress(ground, map.definition.props)
		add_child(growth)
	elif room != null:
		room.finish()
	lens = Hd2dLens.new()
	add_child(lens)
	lens.make_current()
	map.child_entered_tree.connect(func(node: Node) -> void: _new.append(node))
	_set_light(_wanted)
	_process(0.0)


func _exit_tree() -> void:
	var window := get_viewport()
	window.canvas_cull_mask = PLAIN
	window.msaa_3d = Viewport.MSAA_DISABLED
	if is_instance_valid(map) and not map.is_queued_for_deletion():
		map.visibility_layer = 1
		_pick_up(map)


func lift(at: Vector2) -> float:
	if ground != null:
		return ground.lift(at)
	return room.lift(at) if room != null else 0.0


func flat_view(area: Rect2, density: float) -> SubViewport:
	## The FLAT part of the 2D map, drawn to a texture `density` texels a pixel.
	var view := SubViewport.new()
	add_child(view)
	view.world_2d = map.get_world_2d()
	view.canvas_cull_mask = FLAT
	view.transparent_bg = true
	view.disable_3d = true
	view.size = Vector2i(area.size * density)
	view.canvas_transform = Transform2D(0.0, Vector2.ONE * density, 0.0, -area.position * density)
	return view


static func lay_flat(node: CanvasItem) -> void:
	node.visibility_layer = FLAT
	for child in node.get_children():
		if child is CanvasItem:
			lay_flat(child)


static func _pick_up(node: Node) -> void:
	## Undoes lay_flat() everywhere below `node`.
	for child in node.get_children():
		if child is CanvasItem and (child as CanvasItem).visibility_layer == FLAT:
			(child as CanvasItem).visibility_layer = 1
		_pick_up(child)


# ── What stands on the map ───────────────────────────────────────────

func _take(node: Node) -> void:
	## Finds out what a child of the 2D map is, and stands it up.
	if not node is Node2D or node is PaintedTerrain or node is PaintedInterior or node is PaintedAtmosphere \
			or node is WorldAtmosphere or node is Camera2D or node.is_queued_for_deletion():
		return
	if node is Sprite2D:
		_take_prop(node)
		return
	var actor := Hd2dActor.of(node, lift)
	if actor != null:
		add_child(actor)
		_actors.append(actor)
	elif not (node is OverworldPlayer or node is OverworldNPC):
		lay_flat(node)             # steps, exit marks, reeds: drawn on the ground
		if _pieces != null:
			_pieces.render_target_update_mode = SubViewport.UPDATE_ONCE


func _take_prop(sprite: Sprite2D) -> void:
	if sprite.texture == null:
		return
	var asset := str(sprite.get_meta("definition").asset) if sprite.has_meta("definition") else "shrub"
	if sprite is WorldProp and sprite.region_enabled and Hd2d.shape(asset).is_empty():
		asset = str(sprite.name)
	if str(Hd2d.shape(asset).get("kind", "")) == "flat":
		lay_flat(sprite)
		return
	var prop := Hd2dProp.stand(sprite, asset, lift, _room_behind(sprite, asset))
	add_child(prop)
	_props[sprite] = prop
	if str(Hd2d.shape(asset).get("kind", "")) not in ["hang", "wall"]:
		var wide := sprite.region_rect.size.x * sprite.scale.x if sprite.region_enabled else sprite.texture.get_width() * sprite.scale.x
		var tree := str(Hd2d.shape(asset).get("kind", "")) == "tree"
		var middle := sprite.position.x + (sprite.offset.x + (sprite.region_rect.size.x if sprite.region_enabled else float(sprite.texture.get_width())) * 0.5) * sprite.scale.x
		if ground != null:
			ground.press(Vector2(middle, prop.base), wide * (0.45 if tree else 0.82), 8.0 if tree else clampf(wide * 0.3, 4.0, 40.0), 0.9)
		elif room != null:
			room.press(Vector2(middle, prop.base), wide * 0.7, clampf(wide * 0.3, 3.0, 14.0))


func _room_behind(sprite: Sprite2D, asset: String) -> float:
	## How far back a block may go, in tiles, before it covers somebody the
	## painted map shows. Its back is seen as its front, moved up the screen.
	var shape := Hd2d.shape(asset)
	var deepest := float(shape.get("depth", 0.0))
	if not shape.has("outline") or deepest < 0.5:
		return deepest
	var corner := sprite.position + sprite.offset * sprite.scale
	var outline := PackedVector2Array()
	var span := Rect2(corner, Vector2.ZERO)
	for p in shape.outline:
		var x := float(sprite.region_rect.size.x) - float(p[0]) if sprite.flip_h else float(p[0])
		outline.append(corner + Vector2(x, float(p[1])) * sprite.scale)
	span = Rect2(outline[0], Vector2.ZERO)
	for at in outline:
		span = span.expand(at)
	var far := deepest * Hd2d.TILE
	var foot := corner.y + float(shape.box[3]) * sprite.scale.y
	var first := Vector2i((span.position - Vector2(0, far)) / Hd2d.TILE)
	var last := Vector2i(Vector2(span.end.x, foot) / Hd2d.TILE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var tile := Vector2i(x, y)
			if not (map.is_walkable(tile) or map._npc_tiles.has(tile)):
				continue
			var feet := Vector2(tile * 16) + Vector2(8, 14)
			for high: float in [6.0, 15.0]:
				var there := feet - Vector2(0, high)
				if Geometry2D.is_point_in_polygon(there, outline):
					continue              # behind it in the painting too
				var back := 1.0
				while back < minf(far, foot - feet.y):
					if Geometry2D.is_point_in_polygon(there + Vector2(0, back), outline):
						far = back
					back += 1.0
	return maxf(far / Hd2d.TILE - 0.1, 0.12)


func _process(delta: float) -> void:
	for node in _new:
		if is_instance_valid(node) and node.get_parent() == map:
			_take(node)
	_new.clear()
	for actor in _actors.duplicate():
		if not actor.follow(delta):
			_actors.erase(actor)
			actor.queue_free()
	for sprite in _props.keys():
		if not is_instance_valid(sprite):
			_props[sprite].queue_free()
			_props.erase(sprite)
	if growth != null:
		var walkers: Array[Vector3] = []
		for actor in _actors:
			if actor.source is OverworldPlayer:
				walkers.push_front(actor.position)
			elif not actor.source is OverworldNPC:
				walkers.append(actor.position)
		growth.part(walkers)
	_turn_light(delta)
	_aim(delta)


# ── The lens ─────────────────────────────────────────────────────────

func _aim(delta: float) -> void:
	## Kai is held exactly as the 2D camera holds him, map edges included; only
	## what a conversation does to the framing is eased.
	var flat := map._camera
	var talking: bool = map._dialogue.active
	var half := PresentationLayout.CANVAS * 0.5
	var low := Vector2(flat.limit_left, flat.limit_top) + half
	var high := (Vector2(flat.limit_right, flat.limit_bottom) - half).max(low)
	if map.map_width() * Hd2d.TILE < PresentationLayout.CANVAS.x:
		low.x = map.map_width() * Hd2d.TILE * 0.5
		high.x = low.x
	var kai := map._player.glide()
	var look := (kai + map._look_ahead()).clamp(low, high)
	if talking:
		look = (kai + Vector2(0, -10) + flat.offset * TALK).clamp(low * TALK, high + half * (1.0 - TALK) + flat.offset)
	var ease := 1.0 - exp(-5.0 * delta)
	if _look == Vector2.INF:
		_look = Vector2.ZERO
		lens.closeness = TALK if talking else 1.0
	lens.closeness = lerpf(lens.closeness, TALK if talking else 1.0, ease)
	# _look is how far the framing is from where the 2D camera would be.
	var plain := (kai + map._look_ahead()).clamp(low, high)
	_look = _look.lerp(look - plain, ease) if delta > 0.0 else look - plain
	lens.target = Hd2d.place(plain + _look, 0.0)
	lens.aim()
	air.carry(lens.target + Vector3(0, 2.6, 1.0))


# ── The light ────────────────────────────────────────────────────────

func _light_here() -> Dictionary:
	if map.definition.has("painted_interior"):
		return Hd2d.ROOMS.get(str(map.definition.painted_interior.get("style", "candlelit")), Hd2d.ROOMS.candlelit)
	return Hd2d.hour_light(map.location_id)


func _set_light(now: Dictionary) -> void:
	air.set_light(now)
	if lens != null:
		lens.set_air(now.haze, float(now.thick) if GraphicsSettings.lighting() else 0.0)
	for prop: Hd2dProp in _props.values():
		prop.set_glow(float(now.lamps))


func _turn_light(delta: float) -> void:
	## A story beat moves the clock while Kai stands here: the light turns.
	if _hour != PaintedAtmosphere.hour():
		_hour = PaintedAtmosphere.hour()
		_wanted = _light_here()
	if delta <= 0.0 or air.light == _wanted:
		return
	var next := {}
	var step := minf(1.0, delta / PaintedAtmosphere.HOUR_CHANGE * 2.5)
	for key in _wanted:
		next[key] = lerp(air.light[key], _wanted[key], step)
	if absf(float(next.power) - float(_wanted.power)) < 0.004:
		next = _wanted
	_set_light(next)


func _build_lamps() -> void:
	var indoors := ground == null
	for light in map.definition.get("lights", []):
		if not WorldCatalog.present(light):
			continue
		var at := Vector2(WorldCatalog.tile(light.tile)) * Hd2d.TILE + Vector2(8, 8)
		air.lamp(Hd2d.place(at, lift(at)) + Vector3(0, 1.5 if indoors else 2.1, 0.7), Hd2d.LAMP_COLOURS.get(str(light.color), Hd2d.LAMP_WARM), 6.5 if indoors else 5.5, 1.0)
