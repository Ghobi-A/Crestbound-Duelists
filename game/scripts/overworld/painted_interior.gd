extends Node2D
class_name PaintedInterior
## Painted interior room (locations with a "painted_interior" block): the
## room shader, back-wall decor (windows, banners, candle sconces), a rug,
## and candle/window lighting. Presentation only; collision
## still reads the map rows and the authored furniture props.

const DIRECTORY := "res://assets/environment/painted/"
const ROOM := preload("res://scripts/overworld/painted_interior.gdshader")
const PASSES := [preload("res://scripts/overworld/painted_interior_shade.gdshader"), preload("res://scripts/overworld/painted_interior_glow.gdshader")]
const TILE := 16
const WALL_ROWS := 2
# Display widths (logical px) of decor, scaled from their source art.
const WIDTHS := {"window": 20.0, "banner": 11.0, "sconce": 9.0}

var rows: Array = []
var props: Array = []
var lights: Array = []
var floor_rect := Rect2i()
var door_rect := Rect2i()
var windows: Array[float] = []
var sconces: Array[Vector2] = []
## "candlelit" (Greymere homes) or "court": the Hollow Court's cold
## underground stone with still water on "~" tiles.
var style := "candlelit"
const COURT_TINT := Color(0.50, 0.58, 0.73)


func setup(location: Dictionary) -> void:
	rows = location.rows
	props = location.props
	lights = location.lights
	floor_rect = _bounds(["w", ":", "~"])
	door_rect = _bounds([":"])
	style = str(location.get("painted_interior", {}).get("style", "candlelit"))


func _ready() -> void:
	var room := ShaderMaterial.new()
	room.shader = ROOM
	room.set_shader_parameter("floor_tex", load(DIRECTORY + ("wood_floor.png" if style == "candlelit" else "cobble.png")))
	room.set_shader_parameter("wall_tex", load(DIRECTORY + "stone_wall.png"))
	room.set_shader_parameter("stone_tex", load(DIRECTORY + "cobble.png"))
	room.set_shader_parameter("noise_tex", load(DIRECTORY + "noise.png"))
	room.set_shader_parameter("floor_rect", _vec4(floor_rect))
	room.set_shader_parameter("door_rect", _vec4(door_rect))
	room.set_shader_parameter("wall_rows", float(WALL_ROWS))
	material = room
	if style == "court":
		modulate = COURT_TINT
		_build_water()
	else:
		_dress_back_wall()
		if style == "candlelit":
			_dress_floor()
	if GraphicsSettings.lighting():
		_build_light()


func _build_water() -> void:
	## Keep the causeway and ledges readable, with a continuous painted pool
	## and a cold highlight where water meets walkable stone.
	var water := Node2D.new()
	water.z_as_relative = false
	water.z_index = -17
	var texture: Texture2D = preload("res://assets/environment/painted/water.png")
	var source_step := texture.get_size() / 4.0
	water.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	water.draw.connect(func() -> void:
		for y in rows.size():
			for x in str(rows[y]).length():
				if not _water_at(Vector2i(x, y)):
					continue
				var cell := Rect2(Vector2(x, y) * TILE, Vector2.ONE * TILE)
				var sample := Rect2(Vector2(x % 4, y % 4) * source_step, source_step)
				water.draw_texture_rect_region(texture, cell, sample, Color(0.88, 1.0, 1.0))
				water.draw_rect(cell, Color(0.14, 0.46, 0.56, 0.20))
				for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					if not _water_at(Vector2i(x, y) + direction):
						_draw_water_edge(water, cell.get_center(), Vector2(direction), x + y)
				if (x * 3 + y * 5) % 4 == 0:
					var ripple := cell.position + Vector2(2 + (y % 3), 4 + (x % 7))
					water.draw_line(ripple, ripple + Vector2(8, 0), Color(0.58, 0.83, 0.87, 0.35), 0.65)
	)
	add_child(water)


func _draw_water_edge(water: Node2D, center: Vector2, outward: Vector2, seed: int) -> void:
	var side := outward.orthogonal()
	var edge := center + outward * 7.5
	var points := PackedVector2Array()
	for i in range(5):
		var inset := float((i * 3 + seed) % 4) * 0.6 if i % 4 != 0 else 0.0
		points.append(edge + side * (i * 4.0 - 8.0) - outward * inset)
	water.draw_polyline(points, Color("2d5561"), 2.0)
	water.draw_polyline(points, Color("83a9a7"), 0.65)


func _water_at(tile: Vector2i) -> bool:
	return tile.y >= 0 and tile.y < rows.size() and tile.x >= 0 and tile.x < str(rows[tile.y]).length() and str(rows[tile.y])[tile.x] == "~"


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(str(rows[0]).length(), rows.size()) * TILE), Color.WHITE)


func _bounds(symbols: Array) -> Rect2i:
	var found := Rect2i()
	var first := true
	for y in rows.size():
		for x in str(rows[y]).length():
			if symbols.has(str(rows[y])[x]):
				var cell := Rect2i(x, y, 1, 1)
				found = cell if first else found.merge(cell)
				first = false
	return found


static func _vec4(r: Rect2i) -> Vector4:
	return Vector4(r.position.x, r.position.y, r.end.x, r.end.y)


func _wall_columns_in_use() -> Dictionary:
	## Columns hidden behind furniture standing against the back wall.
	var used := {}
	for item in props:
		var footprint := WorldCatalog.footprint(item)
		if footprint.position.y > floor_rect.position.y + 2:
			continue
		for x in range(footprint.position.x, footprint.end.x):
			used[x] = true
	return used


func _dress_back_wall() -> void:
	## Windows, banners and candle sconces fill the free stretches of the
	## back wall, alternating so no two of a kind sit side by side.
	var used := _wall_columns_in_use()
	var wall_foot := float(floor_rect.position.y * TILE)
	var x := floor_rect.position.x
	var kinds := ["window", "sconce", "banner", "sconce"]
	var turn := 0
	while x < floor_rect.end.x:
		var free_run := 0
		while x + free_run < floor_rect.end.x and not used.has(x + free_run):
			free_run += 1
		if free_run < 2:
			x += maxi(1, free_run)
			continue
		var kind: String = kinds[turn % kinds.size()]
		var centre := (x + (1.0 if kind == "window" else 0.5)) * TILE
		match kind:
			"window":
				_decor("window", Vector2(centre, wall_foot - 3), -14)
				windows.append(centre / TILE)
			"banner":
				_decor("banner", Vector2(centre, wall_foot - 6), -14)
			"sconce":
				_decor("sconce", Vector2(centre, wall_foot - 12), -14)
				sconces.append(Vector2(centre, wall_foot - 19))
		turn += 1
		x += 3 if kind == "window" else 2


func _dress_floor() -> void:
	# The rug sits under the room's centre, below the furniture.
	var rug_tex: Texture2D = load(DIRECTORY + "rug.png")
	var rug := Sprite2D.new()
	rug.texture = rug_tex
	rug.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var width := minf(floor_rect.size.x * 0.42, 7.0) * TILE
	rug.scale = Vector2.ONE * width / rug_tex.get_width()
	rug.position = (Vector2(floor_rect.position) + Vector2(floor_rect.size) * Vector2(0.5, 0.55)) * TILE
	rug.z_as_relative = false
	rug.z_index = -18
	add_child(rug)


func _decor(kind: String, foot: Vector2, z: int) -> void:
	add_child(_decor_sprite(kind, foot, z))


func _decor_sprite(kind: String, foot: Vector2, z: int) -> Sprite2D:
	var texture: Texture2D = load(DIRECTORY + kind + ".png")
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.centered = false
	sprite.offset = Vector2(-texture.get_width() / 2.0, -texture.get_height())
	sprite.scale = Vector2.ONE * float(WIDTHS[kind]) / texture.get_width()
	sprite.position = foot
	if z != 0:
		# Wall decor sits behind everything; z is absolute, not relative to
		# this node's own -20.
		sprite.z_as_relative = false
		sprite.z_index = z
	return sprite


func _build_light() -> void:
	var points := PackedVector2Array()
	for light in lights:
		points.append(Vector2(WorldCatalog.tile(light.tile)) + Vector2(0.5, 0.6))
	for sconce in sconces:
		points.append(sconce / TILE + Vector2(0, 1.2))
	var shafts := PackedFloat32Array(windows)
	for i in PASSES.size():
		var pass_node := Node2D.new()
		pass_node.z_as_relative = false
		pass_node.z_index = 30 + i
		var shader := ShaderMaterial.new()
		shader.shader = PASSES[i]
		shader.set_shader_parameter("noise_tex", load(DIRECTORY + "noise.png"))
		shader.set_shader_parameter("lights", points)
		shader.set_shader_parameter("light_count", mini(points.size(), 8))
		shader.set_shader_parameter("windows", shafts)
		shader.set_shader_parameter("window_count", mini(shafts.size(), 4))
		shader.set_shader_parameter("floor_rect", _vec4(floor_rect))
		pass_node.material = shader
		pass_node.draw.connect(func(): pass_node.draw_rect(Rect2(Vector2.ZERO, Vector2(str(rows[0]).length(), rows.size()) * TILE), Color.WHITE))
		add_child(pass_node)
