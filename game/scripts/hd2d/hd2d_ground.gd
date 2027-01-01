class_name Hd2dGround
extends Node3D
## The painted map as real ground: water lies lower than its banks, the woods
## stand a little higher than the meadow, and hills can be authored
## (`relief` on a map: [{from, to, lift}], rows and pixels). Presentation
## only: where Kai may walk still comes from the map rows.

const SHADER := preload("res://scripts/hd2d/hd2d_ground.gdshader")
const CHUNK := 12          # tiles across: small, so each is lit by its nearest lamps
const STEPS := 3           # corners per tile
const BEYOND := Vector4i(16, 18, 16, 8)   # tiles of ground past the map: left, top, right, bottom
const QUAY := 12.5         # a city canal's wall, in pixels, as the painted ground draws it
const POND := 7.0
const WOODS := 9.0
const CONTACT := 4         # shade cells per tile

var tiles := Vector2i.ONE
var rows: Array = []
var material: ShaderMaterial
var _fields: Image
var _paved := false
var _hills: Array = []
var _shade: Image


func build(place: String, map_rows: Array, path: String, hills: Array, around := Rect2i()) -> void:
	## `around` limits it to the part of the map a battle can see.
	rows = map_rows
	tiles = Vector2i(str(rows[0]).length(), rows.size())
	_paved = path == "paving"
	_hills = hills
	var flat := PaintedTerrain.ground_material(place, rows, path)
	_fields = (flat.get_shader_parameter("fields") as Texture2D).get_image()
	if _fields.is_compressed():
		_fields.decompress()
	material = ShaderMaterial.new()
	material.shader = SHADER
	for uniform in flat.shader.get_shader_uniform_list():
		var value: Variant = flat.get_shader_parameter(uniform.name)
		if value != null:
			material.set_shader_parameter(uniform.name, value)
	_shade = Image.create(tiles.x * CONTACT, tiles.y * CONTACT, false, Image.FORMAT_R8)
	for y in range(-BEYOND.y, tiles.y + BEYOND.w, CHUNK):
		for x in range(-BEYOND.x, tiles.x + BEYOND.z, CHUNK):
			if around.has_area() and not around.intersects(Rect2i(x, y, CHUNK, CHUNK)):
				continue
			_chunk(Rect2i(x, y, mini(CHUNK, tiles.x + BEYOND.z - x), mini(CHUNK, tiles.y + BEYOND.w - y)))


func field(at: Vector2) -> Color:
	## The material fields at map pixel `at`: r path, g water, b woods, a tall grass.
	var size := Vector2(_fields.get_size())
	var p := (at / (Vector2(tiles) * Hd2d.TILE) * size - Vector2(0.5, 0.5)).clamp(Vector2.ZERO, size - Vector2.ONE * 1.001)
	var x := int(p.x)
	var y := int(p.y)
	return _fields.get_pixel(x, y).lerp(_fields.get_pixel(x + 1, y), p.x - x) \
		.lerp(_fields.get_pixel(x, y + 1).lerp(_fields.get_pixel(x + 1, y + 1), p.x - x), p.y - y)


func lift(at: Vector2) -> float:
	## How far the ground at map pixel `at` rises over the meadow, in pixels.
	var here := field(at)
	var high := WOODS * smoothstep(0.35, 0.95, here.b)
	for hill in _hills:
		high += float(hill.lift) * smoothstep(float(hill.from) * Hd2d.TILE, float(hill.to) * Hd2d.TILE, at.y)
	if _paved:
		return high - _canal(at)
	return high - POND * smoothstep(0.50, 0.70, here.g)


func _canal(at: Vector2) -> float:
	## Under a north bank the painting shows QUAY pixels of wall.
	var tile := Vector2i((at / Hd2d.TILE).floor()).clamp(Vector2i.ZERO, tiles - Vector2i.ONE)
	if str(rows[tile.y])[tile.x] != "~":
		return 0.0
	var bank := tile.y
	while bank > 0 and str(rows[bank - 1])[tile.x] == "~" and tile.y - bank < 2:
		bank -= 1
	return clampf(at.y - bank * Hd2d.TILE, 0.0, QUAY)


func _chunk(area: Rect2i) -> void:
	var inside := Rect2i(Vector2i.ZERO, tiles).grow(1).intersects(area)
	var steps := STEPS if inside else 1
	var columns := area.size.x * steps + 1
	var lines := area.size.y * steps + 1
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in lines:
		for i in columns:
			var tile := Vector2(area.position) + Vector2(i, j) / steps
			var at := tile * Hd2d.TILE
			var high := lift(at)
			vertices.append(Hd2d.place(at, high))
			uvs.append(tile)
			normals.append(Vector3((lift(at - Vector2(3, 0)) - lift(at + Vector2(3, 0))) / 6.0 * Hd2d.UPRIGHT, 1.0,
				(lift(at - Vector2(0, 3)) - lift(at + Vector2(0, 3))) / 6.0 * Hd2d.UPRIGHT / Hd2d.GROUND).normalized() if inside else Vector3.UP)
			if i > 0 and j > 0:
				var here := vertices.size() - 1
				indices.append_array([here - columns - 1, here - columns, here, here - columns - 1, here, here - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	add_child(piece)


func press(at: Vector2, wide: float, deep: float, strength := 1.0) -> void:
	## Shade where something `wide` by `deep` pixels meets the ground at `at` (its front middle).
	var cell := Hd2d.TILE / CONTACT
	var area := Rect2(at.x - wide * 0.5, at.y - deep, wide, deep)
	var reach := area.grow(6.0)
	for y in range(maxi(0, int(reach.position.y / cell)), mini(_shade.get_height(), int(reach.end.y / cell) + 1)):
		for x in range(maxi(0, int(reach.position.x / cell)), mini(_shade.get_width(), int(reach.end.x / cell) + 1)):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
			var off := p.distance_to(p.clamp(area.position, area.end))
			var dark := strength * (1.0 - smoothstep(0.0, 6.0, off))
			if dark > _shade.get_pixel(x, y).r:
				_shade.set_pixel(x, y, Color(dark, 0, 0))


func finish(overlay: Texture2D) -> void:
	material.set_shader_parameter("contact", ImageTexture.create_from_image(_shade))
	material.set_shader_parameter("overlay", overlay)
	material.set_shader_parameter("overlay_on", 1.0 if overlay != null else 0.0)
