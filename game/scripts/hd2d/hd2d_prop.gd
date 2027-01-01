class_name Hd2dProp
extends Node3D
## A painted prop stood up in the HD-2D view: a flat card, a tree with depth
## in its crown, or a solid block cut to the drawing's own outline. The cut
## sides continue the painting inwards, so slates run back over a roof and
## stones run round a corner.

const LEAF_LAYERS := [[0.55, 1.03, 0.80, true], [1.05, 0.96, 0.66, false]]   # back, size, shade, mirrored
var base := 0.0            # map y (pixels) of the line it stands on
var materials: Array[ShaderMaterial] = []


static func stand(sprite: Sprite2D, asset: String, relief: Callable, deepest := INF) -> Hd2dProp:
	## `deepest` is how far back it may go, in tiles, before it is in the way.
	var prop := Hd2dProp.new()
	var shape := Hd2d.shape(asset)
	var region := Hd2d.region_of(sprite)
	var size := Vector2(region.z, region.w)
	var box: Array = shape.get("box", [0, 0, size.x, size.y])
	var kind := str(shape.get("kind", "card"))
	var across := sprite.scale.abs()
	var left := sprite.position.x + sprite.offset.x * across.x
	var top := sprite.position.y + sprite.offset.y * across.y
	# It stands where the drawing ends, not on the anchor in the middle of its feet.
	prop.base = top + float(box[3]) * across.y
	var look := Hd2d.card_material(sprite)
	var tint := sprite.modulate
	look.set_shader_parameter("tint", tint)
	prop.materials.append(look)
	var lift: float = relief.call(Vector2(left + size.x * across.x * 0.5, prop.base))
	if kind == "hang":
		# Strung over the street: as high as a first floor, and so nearer.
		var high := 54.0
		prop.position = Hd2d.place(Vector2(left, prop.base), high)
		look.set_shader_parameter("sway", 0.0)
	else:
		prop.position = Hd2d.place(Vector2(left, prop.base), lift)
	if kind == "wall":
		prop._inner_wall(sprite, look, prop.base, float(box[2]) / size.x)
		return prop
	var unit := Vector3(across.x / Hd2d.TILE, across.y / Hd2d.TILE * Hd2d.UPRIGHT, 1.0)
	var front := MeshInstance3D.new()
	front.mesh = Hd2d.quad()
	front.material_override = look
	front.scale = Vector3(size.x * unit.x, size.y * unit.y, 1.0)
	front.position.y = -(size.y - float(box[3])) * unit.y
	if sprite.flip_h:
		front.scale.x *= -1.0
		front.position.x = size.x * unit.x
	prop.add_child(front)
	if kind == "tree":
		look.set_shader_parameter("sway", 0.05)
		look.set_shader_parameter("round_off", 0.9)
		prop._crown(front, look, tint)
	elif asset == "hedge" or asset == "interior_plant" or asset == "shrub":
		look.set_shader_parameter("sway", 0.02)
	if kind == "solid" and shape.has("outline"):
		prop.add_child(prop._block(shape, minf(float(shape.depth), deepest) * Hd2d.GROUND, size, box, unit, sprite.flip_h, look))
	return prop


func _inner_wall(sprite: Sprite2D, look: ShaderMaterial, foot: float, solid: float) -> void:
	## Painted from above: its top, running away from the viewer, and at the
	## near end the face of it. Stood up, the top is a storey off the floor.
	## `solid` is the share of the drawing's width before its soft shadow.
	var region := Hd2d.region_of(sprite)
	var high := PaintedInterior.WALL_ROWS * Hd2d.TILE
	var wide := region.z * solid * sprite.scale.x / Hd2d.TILE
	var long := region.w * sprite.scale.y - high          # of the top, in pixels
	var face := high / (region.w * sprite.scale.y)        # share of the painting
	var up := Vector3(0, high / Hd2d.TILE * Hd2d.UPRIGHT, 0)
	var back := Vector3(0, 0, -long / Hd2d.TILE * Hd2d.GROUND)
	var right := Vector3(wide, 0, 0)
	var o := Vector3.ZERO
	position = Hd2d.place(Vector2(sprite.position.x + sprite.offset.x * sprite.scale.x, foot))
	var s := solid
	var faces := [
		[o, right, right + up, up, Vector3.BACK, Vector2(0, 1), Vector2(s, 1), Vector2(s, 1.0 - face), Vector2(0, 1.0 - face), 1.0],
		[up, right + up, right + up + back, up + back, Vector3.UP, Vector2(0, 1.0 - face), Vector2(s, 1.0 - face), Vector2(s, 0), Vector2.ZERO, 1.0],
		[back, o, up, up + back, Vector3.LEFT, Vector2(0, 1), Vector2(s, 1), Vector2(s, 1.0 - face), Vector2(0, 1.0 - face), 0.7],
		[right, right + back, right + back + up, right + up, Vector3.RIGHT, Vector2(0, 1), Vector2(s, 1), Vector2(s, 1.0 - face), Vector2(0, 1.0 - face), 0.7],
	]
	for f: Array in faces:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(f.slice(0, 4))
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([f[4], f[4], f[4], f[4]])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(f.slice(5, 9))
		var paint := Color(1.0, f[9], 0.0)
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([paint, paint, paint, paint])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.material_override = look
		add_child(piece)


func _crown(front: MeshInstance3D, look: ShaderMaterial, tint: Color) -> void:
	for layer: Array in LEAF_LAYERS:
		var leaves := MeshInstance3D.new()
		leaves.mesh = front.mesh
		var shade: ShaderMaterial = look.duplicate()
		shade.set_shader_parameter("tint", Color(tint.r * layer[2], tint.g * layer[2], tint.b * layer[2], tint.a))
		leaves.material_override = shade
		leaves.scale = front.scale * Vector3(layer[1], layer[1], 1.0)
		leaves.position = front.position + Vector3(front.scale.x * (1.0 - layer[1]) * 0.5, 0.06 * front.scale.y, -float(layer[0]))
		if layer[3]:
			leaves.position.x += leaves.scale.x
			leaves.scale.x *= -1.0
		add_child(leaves)
		materials.append(shade)


func _block(shape: Dictionary, depth: float, size: Vector2, box: Array, unit: Vector3, flipped: bool, look: ShaderMaterial) -> MeshInstance3D:
	## The sides between the outline and the same outline `depth` further back.
	var points := PackedVector2Array()
	for p in shape.outline:
		points.append(Vector2(float(p[0]), float(p[1])))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var tiled := {}
	for edge in shape.get("roof", []):
		tiled[int(edge)] = true
	if not tiled.is_empty():
		var patch: Array = shape.slates
		look.set_shader_parameter("slates", Vector4(patch[0], patch[1], patch[2] - patch[0], patch[3] - patch[1]))
	var walked := 0.0              # along the outline, in the drawing's pixels
	# How far into the drawing the far edge of a side reaches for its paint.
	var reach := minf(depth / Hd2d.GROUND * Hd2d.TILE / (unit.x * Hd2d.TILE) * 0.75, minf(size.x, size.y) * (0.02 if shape.has("plain") else 0.24))
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var along := (b - a).normalized()
		if along == Vector2.ZERO:
			continue
		var started := walked
		walked += a.distance_to(b)
		var inward := Vector2(-along.y, along.x)      # clockwise on screen: the drawing is on the right
		if absf(along.x) > 0.96 and along.x < 0.0 and minf(a.y, b.y) > float(box[3]) - size.y * 0.06:
			continue                                   # the underside, on the ground
		var first := vertices.size()
		for corner: Vector2 in [a, b]:
			for back in 2:
				var x := (size.x - corner.x if flipped else corner.x) * unit.x
				vertices.append(Vector3(x, (float(box[3]) - corner.y) * unit.y, -depth * back))
				var outward := Vector3(-inward.x * (-1.0 if flipped else 1.0), inward.y, 0.0).normalized()
				normals.append(outward)
				if tiled.has(i):
					# Slates, as large as on the front; the shader lays them end to end.
					uvs.append(Vector2(started if corner == a else walked, depth * back / unit.x))
					colours.append(Color(1.0, 1.0 if back == 0 else 0.84, 1.0))
					continue
				var from := corner + inward * (size.x * 0.012 + reach * back)
				uvs.append(from.clamp(Vector2.ONE, size - Vector2.ONE) / size)
				colours.append(Color(1.0, 0.86 if back == 0 else 0.62, 0.0))
		indices.append_array([first, first + 2, first + 1, first + 1, first + 2, first + 3] if flipped \
			else [first, first + 1, first + 2, first + 1, first + 3, first + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sides := MeshInstance3D.new()
	sides.mesh = mesh
	sides.material_override = look
	return sides


func set_glow(amount: float) -> void:
	for look in materials:
		look.set_shader_parameter("glow", amount)
