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
const WIDTHS := {"window": 16.0, "banner": 11.0, "sconce": 9.0,
	"court_pillar": 30.0, "court_brazier": 9.0, "court_rubble": 18.0, "court_rubble_b": 18.0, "court_stair": 40.0}

## Rugs per room: [centre in tiles, width in tiles, texture].
const RUGS := {
	"kai_house": [[Vector2(7.5, 8.2), 5.0, "rug"], [Vector2(13.7, 7.0), 2.5, "rug"]],
	"lena_house": [[Vector2(9.5, 8.2), 5.0, "rug_green"], [Vector2(15.4, 7.0), 2.7, "rug_green"]],
	"joey_home": [[Vector2(8.5, 8.2), 5.0, "rug_red"], [Vector2(15.4, 7.0), 2.7, "rug_red"]],
	"inn": [[Vector2(6.5, 7.6), 8.2, "rug_red"]],
	"gell_shop": [[Vector2(9.0, 8.5), 5.0, "rug_green"]],
	"silas_study": [[Vector2(6.5, 8.4), 5.6, "rug"]],
	"civara_registry": [[Vector2(11.0, 7.6), 6.0, "rug"]],
	"civara_provisioner": [[Vector2(11.0, 7.6), 5.0, "rug_red"]],
	"registry_room": [[Vector2(10.6, 7.4), 3.6, "rug"]],
	"accord_hall": [[Vector2(13.0, 10.2), 4.6, "rug"], [Vector2(13.0, 13.5), 2.4, "rug"]],
	"candidates_lodge": [[Vector2(7.5, 7.7), 5.6, "rug_red"], [Vector2(17.0, 7.2), 3.4, "rug"]],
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
## "candlelit" (homes and shops), "classification" (cobbles), "civic"
## (Civara's halls, paved like its squares) or "court": the Hollow Court's
## cold underground stone with still water on "~" tiles.
var style := "candlelit"
const COURT_TINT := Color(0.50, 0.58, 0.73)
const NIGHT_STAGES := ["lodge_night"]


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
	var floors := {"candlelit": ["wood_floor.png", Vector2(8, 4)], "civic": ["paving.png", Vector2(6.8, 6.8)]}
	var boards: Array = floors.get(style, ["cobble.png", Vector2(4, 4)])
	room.set_shader_parameter("floor_tex", load(DIRECTORY + str(boards[0])))
	room.set_shader_parameter("floor_span", boards[1])
	room.set_shader_parameter("doormat", 1.0 if style == "candlelit" else 0.0)
	room.set_shader_parameter("wall_tex", load(DIRECTORY + "stone_wall.png"))
	room.set_shader_parameter("stone_tex", load(DIRECTORY + ("paving.png" if style == "civic" else "cobble.png")))
	room.set_shader_parameter("noise_tex", load(DIRECTORY + "noise.png"))
	room.set_shader_parameter("floor_rect", _vec4(floor_rect))
	room.set_shader_parameter("door_rect", _vec4(door_rect))
	room.set_shader_parameter("wall_rows", float(WALL_ROWS))
	room.set_shader_parameter("wall_warmth", 0.15 if style == "court" else 1.0)
	material = room
	if style == "court":
		modulate = COURT_TINT   # the decor; the room itself takes it as a uniform
		room.set_shader_parameter("tint", Vector3(COURT_TINT.r, COURT_TINT.g, COURT_TINT.b))
		_build_water()
		_dress_court()
		if location_id == "court_chamber":
			_build_chamber_inlay()
	else:
		_dress_back_wall()
		if style in ["candlelit", "civic"]:
			_dress_floor()
	_ground_furniture()
	if GraphicsSettings.lighting():
		_build_light()


func _build_water() -> void:
	## A painted pool. The depth gradient and the broken stone coping are baked
	## once into an overlay; only the shimmer and drifting leaves redraw.
	var cells: Array[Vector2i] = []
	for y in rows.size():
		for x in str(rows[y]).length():
			if _water_at(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	if cells.is_empty():
		return   # before the node exists: a dry room must not leave one behind
	var water := Node2D.new()
	water.z_as_relative = false
	water.z_index = -17
	var texture: Texture2D = preload("res://assets/environment/painted/water.png")
	var source_step := texture.get_size() / 4.0
	water.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var lo := cells[0]
	var hi := cells[0]
	for tile in cells:
		lo = Vector2i(mini(lo.x, tile.x), mini(lo.y, tile.y))
		hi = Vector2i(maxi(hi.x, tile.x), maxi(hi.y, tile.y))
	var overlay := ImageTexture.create_from_image(_bake_pool(cells, lo, hi))
	water.draw.connect(func() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		for tile: Vector2i in cells:
			var cell := Rect2(Vector2(tile) * TILE, Vector2.ONE * TILE)
			var sample := Rect2(Vector2(tile.x % 4, tile.y % 4) * source_step, source_step)
			water.draw_texture_rect_region(texture, cell, sample, Color(1.35, 1.7, 1.85))
		# Shimmer: short highlight strokes drifting with the current.
		for tile: Vector2i in cells:
			var h := (tile.x * 7 + tile.y * 13) % 5
			if h > 1:
				continue
			var cell_pos := Vector2(tile) * TILE
			var drift := fmod(t * 3.0 + h * 5.0 + tile.x * 2.3, TILE - 8.0)
			var y := 5.0 + float((tile.x * 5 + tile.y * 3) % 7)
			var glow := 0.35 + 0.2 * sin(t * 1.7 + tile.x + tile.y * 2.0)
			water.draw_line(cell_pos + Vector2(drift, y), cell_pos + Vector2(drift + 6.0, y), Color(0.85, 1.0, 1.0, glow), 0.9)
		# A few leaves drift slowly along the pool.
		var first := Vector2(lo) * TILE
		var span := Vector2(hi - lo + Vector2i.ONE) * TILE
		for i in 5:
			var x := first.x + fmod(i * 61.0 + t * (1.5 + i * 0.4), span.x)
			var y := first.y + 7.0 + fmod(i * 23.0, maxf(1.0, span.y - 14.0)) + sin(t * 0.8 + i) * 1.5
			if not _water_at(Vector2i(int(x / TILE), int(y / TILE))):
				continue
			water.draw_circle(Vector2(x, y), 1.3, Color("8d9c50"), true, -1.0, true)
			water.draw_circle(Vector2(x + 0.6, y - 0.4), 0.6, Color("c3cf7a"), true, -1.0, true)
		water.draw_texture(overlay, Vector2(lo) * TILE)
		_draw_causeway(water)
	)
	add_child(water)
	get_tree().process_frame.connect(water.queue_redraw)


func _bake_pool(cells: Array[Vector2i], lo: Vector2i, hi: Vector2i) -> Image:
	## Per pixel: distance to the nearest bank decides depth shade, and a
	## ragged band of coping stones (with the odd missing stone) at the rim.
	var size := (hi - lo + Vector2i.ONE) * TILE
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for tile in cells:
		for py in TILE:
			for px in TILE:
				var world := Vector2(tile * TILE) + Vector2(px + 0.5, py + 0.5)
				var dist := 99.0
				var along := 0.0
				for oy in [-1, 0, 1]:
					for ox in [-1, 0, 1]:
						var other := tile + Vector2i(ox, oy)
						if (ox == 0 and oy == 0) or _water_at(other):
							continue
						var r := Rect2(Vector2(other * TILE), Vector2.ONE * TILE)
						var d := Vector2(maxf(maxf(r.position.x - world.x, 0.0), world.x - r.end.x),
							maxf(maxf(r.position.y - world.y, 0.0), world.y - r.end.y)).length()
						if d < dist:
							dist = d
							along = world.x if oy != 0 else world.y
				var stone := int(floor(along / 5.0)) + (tile.x * 3 + tile.y * 5)
				var width := 4.0 + float(abs(stone * 7) % 3)
				var colour := Color(0, 0, 0, 0)
				if dist < width and abs(stone * 13) % 9 != 0:
					var shade := 0.82 + 0.06 * float(abs(stone * 5) % 4)
					colour = Color(1.25 * shade, 1.1 * shade, 0.92 * shade, 1.0)
					if dist < 0.9:
						colour = Color(1.0, 0.96, 0.86, 1.0)
					elif dist > width - 0.9 or fmod(along, 5.0) < 0.7:
						colour = Color(0.30, 0.27, 0.25, 1.0)
					if abs(stone * 11) % 7 == 1 and dist > 1.0 and dist < 2.0:
						colour = Color(0.62, 0.80, 0.42, 1.0)
				elif dist < width + 3.0:
					colour = Color(0.55, 0.88, 0.85, 0.22 * (1.0 - (dist - width) / 3.0))
				else:
					var deep := clampf((dist - width - 3.0) / 28.0, 0.0, 1.0)
					colour = Color(0.02, 0.06, 0.15, 0.08 + 0.42 * deep)
				image.set_pixel(tile.x * TILE + px - lo.x * TILE, tile.y * TILE + py - lo.y * TILE, colour)
	return image


func _draw_causeway(water: Node2D) -> void:
	## Walkable tiles with water on both sides along one axis read as wet slabs.
	for y in rows.size():
		for x in str(rows[y]).length():
			var tile := Vector2i(x, y)
			if _water_at(tile) or str(rows[y])[x] in ["#", "_"]:
				continue
			var across := (_water_at(tile + Vector2i.LEFT) or _water_at(tile + Vector2i(-2, 0))) \
				and (_water_at(tile + Vector2i.RIGHT) or _water_at(tile + Vector2i(2, 0)))
			if not across:
				continue
			var cell := Rect2(Vector2(tile) * TILE, Vector2.ONE * TILE)
			for half in 2:
				var slab := Rect2(cell.position + Vector2(1.0, 1.0 + half * 8.0), Vector2(TILE - 2.0, 6.5))
				water.draw_rect(slab, Color("a9a596"))
				water.draw_line(slab.position, slab.position + Vector2(slab.size.x, 0), Color("e0dccb"), 0.7)
				water.draw_line(slab.position + Vector2(0, slab.size.y), slab.end, Color("23303a"), 0.9)
				water.draw_rect(Rect2(slab.position + Vector2(0, slab.size.y - 1.2), Vector2(slab.size.x, 1.2)), Color(0.2, 0.45, 0.5, 0.35))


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
	var near := 1 if style == "civic" else 2   # a hall is deeper than a home
	for item in props:
		var footprint := WorldCatalog.footprint(item)
		if footprint.position.y > floor_rect.position.y + near:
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
				var pane := _decor_sprite("window", Vector2(centre, wall_foot - 3), -14)
				add_child(pane)
				if GameState.story_stage in NIGHT_STAGES:
					pane.modulate = Color(0.30, 0.40, 0.72)   # no sun to throw on the floor
				else:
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
	for layout: Array in RUGS.get(location_id, []):
		var rug := Sprite2D.new()
		rug.texture = load(DIRECTORY + str(layout[2]) + ".png")
		rug.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rug.scale = Vector2.ONE * float(layout[1]) * TILE / rug.texture.get_width()
		rug.position = Vector2(layout[0]) * TILE
		rug.z_as_relative = false
		rug.z_index = -18
		add_child(rug)


func _ground_furniture() -> void:
	## A soft pool of shade under each piece, so nothing floats on the boards.
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	fall.colors = PackedColorArray([Color(0.03, 0.02, 0.04, 0.62), Color(0.03, 0.02, 0.04, 0.42), Color(0.03, 0.02, 0.04, 0.0)])
	var shade := GradientTexture2D.new()
	shade.gradient = fall
	shade.width = 64
	shade.height = 32
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5)
	shade.fill_to = Vector2(1.0, 0.5)
	for item in props:
		if not WorldCatalog.present(item) or str(item.asset) in ["partition", "wall_door"]:
			continue
		var footprint := WorldCatalog.footprint(item)
		var wide := float(WorldCatalog.asset(str(item.asset)).width)
		var pool := Sprite2D.new()
		pool.texture = shade
		pool.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		pool.scale = Vector2(wide * 1.16, clampf(wide * 0.36, 7.0, 17.0)) / Vector2(64, 32)
		pool.position = Vector2(WorldCatalog.tile(item.tile) * TILE) + Vector2(8, 6)
		if item.get("align_to_footprint", false):
			pool.position.x = (footprint.position.x + footprint.size.x * 0.5) * TILE
		pool.z_as_relative = false
		pool.z_index = -17
		add_child(pool)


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
			mosaic.draw_colored_polygon(PackedVector2Array([ray * 13, ray * 22 + tangent * 3,
				ray * 31, ray * 22 - tangent * 3]), bronze)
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
