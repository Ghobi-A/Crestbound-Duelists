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
const WIDTHS := {"window": 20.0, "banner": 11.0, "sconce": 9.0,
	"court_pillar": 30.0, "court_brazier": 9.0, "court_rubble": 18.0, "court_rubble_b": 18.0, "court_stair": 40.0}

const RUGS := {
	"kai_house": [Vector2(0.51, 0.48), 0.41, Color("9fb2e3")],
	"lena_house": [Vector2(0.31, 0.56), 0.28, Color("d5ad9d")],
	"joey_home": [Vector2(0.51, 0.60), 0.32, Color("ceb58b")],
	"inn": [Vector2(0.49, 0.55), 0.48, Color("d2888c")],
	"gell_shop": [Vector2(0.42, 0.34), 0.30, Color("b6c599")],
	"silas_study": [Vector2(0.40, 0.48), 0.37, Color("a898c6")],
	"civara_registry": [Vector2(0.50, 0.44), 0.38, Color("a4cbd8")],
	"civara_provisioner": [Vector2(0.50, 0.37), 0.24, Color("d1b79d")],
}
var location_id := ""
var rows: Array = []
var props: Array = []
var exits: Array = []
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
	location_id = str(location.id)
	rows = location.rows
	props = location.props
	exits = location.get("exits", [])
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
	room.set_shader_parameter("wall_warmth", 0.15 if style == "court" else 1.0)
	material = room
	if style == "court":
		modulate = COURT_TINT
		_build_water()
		_dress_court()
		if location_id == "court_chamber":
			_build_chamber_inlay()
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
	# Stone coping sits inside the non-walkable water cell. Keep the
	# entire silhouette off the adjacent walkable bank.
	for block in range(2):
		var start := edge + side * (-8.0 + float(block) * 8.0)
		var depth := 2.4 + float((seed + block * 3) % 4) * 0.65
		var slab := PackedVector2Array([start, start + side * 7.6,
			start + side * 7.0 - outward * depth, start + side * 0.8 - outward * (depth + 0.8)])
		water.draw_colored_polygon(slab, Color("4a5357") if block == 0 else Color("586163"))
		water.draw_line(slab[0], slab[1], Color("818a84"), 0.7)
		water.draw_line(slab[2], slab[3], Color("222f3d"), 0.8)
	var points := PackedVector2Array()
	for i in range(5):
		var inset := float((i * 3 + seed) % 4) * 0.6 if i % 4 != 0 else 0.0
		points.append(edge + side * (i * 4.0 - 8.0) - outward * (5.0 + inset))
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


func _dress_court() -> void:
	## The Hollow Court's ruin dressing: broken pillars and cold braziers along
	## the back wall, rubble against the walls, and a stair at each exit so no
	## doorway reads as a black slab. Decor only; collision stays the map's.
	var used := _wall_columns_in_use()
	for exit in exits:
		for tile in exit.get("tiles", []):
			for dx in range(-2, 3):
				used[int(tile[0]) + dx] = true
	var wall_foot := float(floor_rect.position.y * TILE)
	var x := floor_rect.position.x + 1
	var turn := 0
	while x < floor_rect.end.x - 1:
		if used.has(x) or used.has(x + 1):
			x += 1
			continue
		if turn % 2 == 0:
			_decor("court_pillar", Vector2((x + 1) * TILE, wall_foot + 12), -13)
		else:
			_decor("court_brazier", Vector2((x + 0.5) * TILE, wall_foot - 2), -14)
			sconces.append(Vector2((x + 0.5) * TILE, wall_foot - 22))
		turn += 1
		x += 4
	# Rubble against the side walls, seeded by the room so it never moves.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(location_id)
	for i in 3:
		var left := i % 2 == 0
		var row := rng.randi_range(floor_rect.position.y + 3, floor_rect.end.y - 2)
		var col := floor_rect.position.x if left else floor_rect.end.x - 1
		var piece := _decor_sprite("court_rubble" if i < 2 else "court_rubble_b", Vector2((col + 0.5) * TILE, (row + 0.6) * TILE), -16)
		piece.flip_h = not left
		add_child(piece)
	for exit in exits:
		var tiles: Array = exit.get("tiles", [])
		if tiles.is_empty():
			continue
		var direction: Array = exit.get("direction", [0, 0])
		var foot := Vector2(float(tiles[-1][0]), float(tiles[-1][1]) + 1.0) * TILE
		var stair := _decor_sprite("court_stair", foot + Vector2(-6.0 * float(direction[0]), 2), -15)
		stair.flip_h = int(direction[0]) > 0
		add_child(stair)


func _dress_floor() -> void:
	# The rug sits under the room's centre, below the furniture.
	var rug_tex: Texture2D = load(DIRECTORY + "rug.png")
	var rug := Sprite2D.new()
	rug.texture = rug_tex
	rug.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var layout: Array = RUGS.get(location_id, [Vector2(0.5, 0.55), 0.42, Color.WHITE])
	var width := minf(floor_rect.size.x * float(layout[1]), 8.5) * TILE
	rug.scale = Vector2.ONE * width / rug_tex.get_width()
	rug.position = (Vector2(floor_rect.position) + Vector2(floor_rect.size) * Vector2(layout[0])) * TILE
	rug.modulate = layout[2]
	rug.z_as_relative = false
	rug.z_index = -18
	add_child(rug)


func _build_chamber_inlay() -> void:
	var mosaic := Node2D.new()
	mosaic.position = (Vector2(floor_rect.position) + Vector2(floor_rect.size) * Vector2(0.53, 0.58)) * TILE
	mosaic.z_as_relative = false
	mosaic.z_index = -18
	mosaic.draw.connect(func() -> void:
		var bronze := Color(0.84, 0.68, 0.42, 0.86)
		var patina := Color(0.10, 0.20, 0.25, 0.28)
		mosaic.draw_circle(Vector2.ZERO, 35.0, patina, true, -1.0, true)
		for radius in [14.0, 28.0, 35.0]:
			mosaic.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, bronze, 1.15, true)
		for i in 8:
			var ray := Vector2.from_angle(TAU * i / 8.0)
			var tangent := ray.orthogonal()
			mosaic.draw_colored_polygon(PackedVector2Array([ray * 13, ray * 31,
				ray * 22 + tangent * 3, ray * 18, ray * 22 - tangent * 3]), bronze)
	)
	add_child(mosaic)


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
