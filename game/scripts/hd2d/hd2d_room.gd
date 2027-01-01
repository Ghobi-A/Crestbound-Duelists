class_name Hd2dRoom
extends Node3D
## A painted room as a stage set with the near wall taken away: the floor
## lies down, the back wall with its windows and sconces stands up behind it,
## and the side walls close it in.

const LOOK := preload("res://scripts/hd2d/hd2d_room.gdshader")
const BEAM := preload("res://scripts/hd2d/hd2d_beam.gdshader")
const DENSITY := 4.0
## Painted pieces that stand on the floor of a ruin instead of hanging on its wall.
const STANDING := ["court_pillar", "court_rubble", "court_rubble_b", "court_steps", "court_stair", "court_drowned"]
const STONE := {"candlelit": Vector3(0.92, 0.80, 0.68), "civic": Vector3(0.95, 0.93, 0.90), "classification": Vector3(0.80, 0.84, 0.95), "court": Vector3(0.50, 0.56, 0.70)}

var tiles := Vector2i.ONE
var floor_area := Rect2i()
var _picture: SubViewport
var _contact: Image


func build(painted: PaintedInterior, world: Hd2dWorld) -> void:
	tiles = Vector2i(str(painted.rows[0]).length(), painted.rows.size())
	floor_area = painted.floor_rect
	painted.visibility_layer = Hd2dWorld.FLAT
	var wet := false
	for child in painted.get_children():
		if not child is Node2D or (child as Node2D).z_index >= 30:
			continue                      # its own lighting passes: this view has real light
		var piece := child as Node2D
		if piece is Sprite2D and (piece as Sprite2D).texture.resource_path.get_file().get_basename() in STANDING:
			# No name: a prop on the map may share one, and would lend it its own solid shape.
			world.add_child(Hd2dProp.stand(piece, "", lift))
			continue
		Hd2dWorld.lay_flat(piece)
		wet = wet or not piece is Sprite2D
	_picture = world.flat_view(Rect2(Vector2.ZERO, Vector2(tiles) * Hd2d.TILE), DENSITY)
	_picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS if wet else SubViewport.UPDATE_ONCE
	_contact = Image.create(tiles.x * 4, tiles.y * 4, false, Image.FORMAT_R8)
	var style := painted.style
	var high := PaintedInterior.WALL_ROWS * Hd2d.TILE
	var x0 := float(floor_area.position.x) * Hd2d.TILE
	var x1 := float(floor_area.end.x) * Hd2d.TILE
	var y0 := float(floor_area.position.y) * Hd2d.TILE
	var y1 := float(floor_area.end.y) * Hd2d.TILE
	var floor_look := _look(style)
	floor_look.set_shader_parameter("shaded", 1.0)
	floor_look.set_shader_parameter("gloss", {"court": 0.75, "civic": 0.5, "classification": 0.6}.get(style, 0.15))
	for x in range(int(x0), int(x1), 96):     # in pieces, so each has its own nearest lamps
		for y in range(int(y0), int(y1) + 16, 96):
			_flat(Rect2(x, y, minf(96, x1 - x), minf(96, y1 + 16 - y)), 0.0, floor_look)
	var wall_look := _look(style)
	for x in range(int(x0), int(x1), 96):
		_upright(Rect2(x, y0 - high, minf(96, x1 - x), high), y0, wall_look)
	# The tops of the walls, as painted from above.
	_flat(Rect2(x0 - 16, y0 - high, 16, y1 - y0 + 16), high, wall_look)
	_flat(Rect2(x1, y0 - high, 16, y1 - y0 + 16), high, wall_look)
	var side_look := _look(style)
	side_look.set_shader_parameter("side", 1.0)
	side_look.set_shader_parameter("wall_tex", load(PaintedInterior.DIRECTORY + "stone_wall.png"))
	side_look.set_shader_parameter("stone", STONE.get(style, Vector3.ONE))
	side_look.set_shader_parameter("wall_high", high / Hd2d.TILE)
	_side(x0, y0, y1, high, side_look, 1.0)
	_side(x1, y0, y1, high, side_look, -1.0)
	for x in painted.windows:
		_beam(Vector2(x * Hd2d.TILE, y0), style)
	for sconce in painted.sconces:
		world.air.lamp(Hd2d.place(Vector2(sconce.x, y0), y0 - sconce.y) + Vector3(0, 0, 0.7),
			Color(0.5, 0.75, 1.0) if style == "court" else Hd2d.LAMP_WARM, 5.5, 0.8)


func finish() -> void:
	var shade := ImageTexture.create_from_image(_contact)
	for piece in get_children():
		if piece is MeshInstance3D and piece.material_override.shader == LOOK:
			piece.material_override.set_shader_parameter("contact", shade)


func press(at: Vector2, wide: float, deep: float) -> void:
	var area := Rect2(at.x - wide * 0.5, at.y - deep, wide, deep)
	for y in range(maxi(0, int(area.position.y / 4.0) - 1), mini(_contact.get_height(), int(area.end.y / 4.0) + 2)):
		for x in range(maxi(0, int(area.position.x / 4.0) - 1), mini(_contact.get_width(), int(area.end.x / 4.0) + 2)):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * 4.0
			var dark := 1.0 - smoothstep(0.0, 6.0, p.distance_to(p.clamp(area.position, area.end)))
			_contact.set_pixel(x, y, Color(maxf(dark, _contact.get_pixel(x, y).r), 0, 0))


func lift(_at: Vector2) -> float:
	return 0.0


func _look(_style: String) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = LOOK
	look.set_shader_parameter("painting", _picture.get_texture())
	return look


func _uv(at: Vector2) -> Vector2:
	return at / (Vector2(tiles) * Hd2d.TILE)


func _flat(area: Rect2, high: float, look: ShaderMaterial) -> void:
	_face([Hd2d.place(Vector2(area.position.x, area.end.y), high), Hd2d.place(area.end, high), Hd2d.place(Vector2(area.end.x, area.position.y), high), Hd2d.place(area.position, high)],
		[_uv(Vector2(area.position.x, area.end.y)), _uv(area.end), _uv(Vector2(area.end.x, area.position.y)), _uv(area.position)], Vector3.UP, look)


func _upright(area: Rect2, foot: float, look: ShaderMaterial) -> void:
	_face([Hd2d.place(Vector2(area.position.x, area.end.y), foot - area.end.y) , Hd2d.place(area.end, foot - area.end.y), Hd2d.place(Vector2(area.end.x, area.position.y), foot - area.position.y), Hd2d.place(area.position, foot - area.position.y)],
		[_uv(Vector2(area.position.x, area.end.y)), _uv(area.end), _uv(Vector2(area.end.x, area.position.y)), _uv(area.position)], Vector3.BACK, look)


func _side(x: float, y0: float, y1: float, high: float, look: ShaderMaterial, faces: float) -> void:
	var low_back := Hd2d.place(Vector2(x, y0))
	var low_front := Hd2d.place(Vector2(x, y1 + 16))
	var up := Vector3(0, high / Hd2d.TILE * Hd2d.UPRIGHT, 0)
	var long := (y1 + 16 - y0) / Hd2d.TILE
	var tall := high / Hd2d.TILE
	_face([low_back, low_front, low_front + up, low_back + up], [Vector2(0, tall), Vector2(long, tall), Vector2(long, 0), Vector2.ZERO], Vector3(faces, 0, 0), look)


func _face(corners: Array, uvs: Array, normal: Vector3, look: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(corners)
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([normal, normal, normal, normal])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uvs)
	# Front faces wind clockwise as seen from the side the normal points to.
	var a: Vector3 = corners[0]
	var turn: float = (corners[1] - a).cross(corners[2] - a).dot(normal)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2] if turn > 0.0 else [0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = look
	add_child(piece)
	return piece


func _beam(at: Vector2, style: String) -> void:
	## From high on the wall, down and into the room.
	if not GraphicsSettings.lighting():
		return
	var look := ShaderMaterial.new()
	look.shader = BEAM
	look.set_shader_parameter("colour", Color(1.0, 0.72, 0.46) if style == "court" else Color(1.0, 0.92, 0.74))
	look.set_shader_parameter("strength", 0.30 if style == "court" else 0.22)
	var top := Hd2d.place(at, 30.0) + Vector3(0, 0, 0.1)
	var end := Hd2d.place(at + Vector2(26, 62), 0.0)
	for lean in [-0.25, 0.25]:
		var wide := Vector3(0.62, 0, lean)
		var beam := _face([end - wide * 1.6, end + wide * 1.6, top + wide, top - wide], [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2.ZERO], Vector3.BACK, look)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
