extends Node
## The HD-2D view, on every map and every battle stage: it stands up
## everything the 2D game drew, hides nowhere Kai can walk, lets go cleanly
## when the view is switched back, and keeps the fighters' plane to the pixel.
var failures: Array[String] = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	seed(41)
	await get_tree().process_frame
	get_tree().current_scene = null
	GameState.start_new_game("warrior")
	GameState.set_flag("overworld_onboarding_seen")
	GraphicsSettings._view = GraphicsSettings.HD2D      # this run only; not saved
	WorldCatalog.location("greymere")        # reads the catalogue
	var maps := 0
	for id: String in WorldCatalog._locations:
		var place := WorldCatalog.location(id)
		if (place.has("painted") or place.has("painted_interior")) and ResourceLoader.exists(str(place.get("scene", ""))):
			maps += 1
			await check_map(id)
	check(maps >= 20, "Only %d maps were tried" % maps)
	var stages := 0
	for id: String in WorldCatalog._locations:
		if WorldCatalog.location(id).has("battle_background") or WorldCatalog.location(id).has("battle_backdrop"):
			stages += 1
			await check_stage(id, {})
	for own in [{"image": "wolf_ridge", "light": "dusk"}, {"image": "unmarked_grave", "light": "night"}]:
		stages += 1
		await check_stage("route_01", own)
	print("HD2D_SMOKE: %d failures, %d maps, %d stages" % [failures.size(), maps, stages])
	get_tree().quit(0 if failures.is_empty() else 1)


func check_map(id: String) -> void:
	var map: WorldLocation = load(str(WorldCatalog.location(id).scene)).instantiate()
	add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame
	var view := map._view
	check(view != null, id + ": no HD-2D view")
	if view == null:
		map.free()
		return
	check((view.ground != null) != (view.room != null), id + ": neither ground nor room")
	var standing := 0
	var people := 0
	for child in map.get_children():
		if child is WorldProp and str(Hd2d.shape(str(child.get_meta("definition").asset)).get("kind", "")) != "flat":
			standing += 1
			check(view._props.has(child), "%s: %s does not stand" % [id, child.get_meta("definition").asset])
			check(not Hd2d.shape(str(child.get_meta("definition").asset)).is_empty(), "%s: %s has no shape; run tools/build_hd2d_props.py" % [id, child.get_meta("definition").asset])
		elif child is OverworldNPC or child is OverworldPlayer:
			people += 1
	check(view._actors.size() >= people, "%s: %d of %d people" % [id, view._actors.size(), people])
	check(get_viewport().get_camera_3d() == view.lens, id + ": the lens is not in use")
	check(get_viewport().canvas_cull_mask & Hd2dWorld.HIDDEN == 0, id + ": the flat map still shows")
	if view.ground != null:
		check_woods(id, map, view)
	check_sight(id, map, view)
	map._player.position += Vector2(3, 2)
	view._process(0.1)
	var kai: Hd2dActor = view._actors.filter(func(a: Hd2dActor) -> bool: return a.source == map._player)[0]
	check(kai.position.is_equal_approx(Hd2d.place(map._player.glide(), view.lift(map._player.glide()))), id + ": Kai is not where he stands")
	GraphicsSettings._view = GraphicsSettings.PAINTED
	map.refresh_view()
	check(map._view == null and map.visibility_layer == 1 and get_viewport().canvas_cull_mask == Hd2dWorld.PLAIN, id + ": the flat map did not come back")
	check(left_flat(map) == 0, "%s: %d things stayed hidden" % [id, left_flat(map)])
	GraphicsSettings._view = GraphicsSettings.HD2D
	map.refresh_view()
	check(map._view != null, id + ": the view did not come back")
	map.free()
	await get_tree().process_frame


func left_flat(node: Node) -> int:
	var count := 0
	for child in node.get_children():
		count += int(child is CanvasItem and (child as CanvasItem).visibility_layer != 1) + left_flat(child)
	return count


func check_woods(id: String, map: WorldLocation, view: Hd2dWorld) -> void:
	## No tree this view adds may stand in front of a tile Kai can walk on.
	for trunk: Vector2i in view.growth.planted:
		for y in range(trunk.y - Hd2dGrowth.TREE_HIDES.y, trunk.y + 1):
			for x in range(trunk.x - Hd2dGrowth.TREE_HIDES.x, trunk.x + Hd2dGrowth.TREE_HIDES.x + 1):
				check(not map.is_walkable(Vector2i(x, y)), "%s: a tree at %s hides %s" % [id, trunk, Vector2i(x, y)])


func check_sight(id: String, map: WorldLocation, view: Hd2dWorld) -> void:
	## On every tile Kai can stand on, nothing solid may come between him and
	## the lens unless the painted map hides him there as well.
	var blocks: Array = []
	for sprite: Sprite2D in view._props:
		var prop: Hd2dProp = view._props[sprite]
		var shape := Hd2d.shape(str(sprite.get_meta("definition").asset) if sprite.has_meta("definition") else "shrub")
		if shape.has("outline"):
			var sides: MeshInstance3D = prop.get_child(prop.get_child_count() - 1)
			var bounds := sides.global_transform * sides.get_aabb()
			blocks.append([sprite, prop, sides.mesh.generate_triangle_mesh(), sides.global_transform.affine_inverse(), bounds])
	var hidden: Array[String] = []
	for y in map.map_height():
		for x in map.map_width():
			if not map.is_walkable(Vector2i(x, y)):
				continue
			var feet := Vector2(x * 16 + 8, y * 16 + 14)
			var chest := Hd2d.place(feet, view.lift(feet)) + Vector3(0, 0.85, 0)
			var lens := chest + view.lens.global_basis.z * 30.0
			for block: Array in blocks:
				var sprite: Sprite2D = block[0]
				if block[1].base <= feet.y or not (block[4] as AABB).grow(0.1).intersects_segment(chest, lens):
					continue
				if not (block[2] as TriangleMesh).intersect_segment(block[3] * chest, block[3] * lens).is_empty() and not _painted_over(sprite, feet - Vector2(0, 10.6)):
					hidden.append("%s by %s" % [Vector2i(x, y), sprite.name])
	check(hidden.is_empty(), "%s: %d walkable tiles hidden: %s" % [id, hidden.size(), ", ".join(hidden.slice(0, 6))])


func _painted_over(sprite: Sprite2D, at: Vector2) -> bool:
	## Whether the painted map draws this prop over that spot, or right beside it.
	var image := sprite.texture.get_image()
	for beside in [Vector2.ZERO, Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3)]:
		var pixel: Vector2 = (at + beside - sprite.position) / sprite.scale - sprite.offset
		if sprite.flip_h:
			pixel.x = sprite.region_rect.size.x - pixel.x
		if Rect2(Vector2.ZERO, sprite.region_rect.size).has_point(pixel) and image.get_pixelv(Vector2i(sprite.region_rect.position + pixel)).a > 0.3:
			return true
	return false


func check_stage(location: String, own: Dictionary) -> void:
	var framing := Node2D.new()
	add_child(framing)
	var stage := BattleStage.new()
	framing.add_child(stage)
	stage.build_background(location, own)
	var name_ := "%s %s" % [location, own.get("image", "")]
	check(stage.arena != null, name_ + ": no stage")
	if stage.arena == null:
		framing.free()
		return
	await get_tree().process_frame
	# Whatever the 2D camera does, the fighters' plane follows it exactly.
	var arena := stage.arena
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	for take in 6:
		var zoom := 1.0 if take == 0 else dice.randf_range(1.0, 1.7)
		framing.scale = Vector2.ONE * zoom
		framing.position = Vector2.ZERO if take == 0 else Vector2(dice.randf_range(-1, 0) * 320.0 * (zoom - 1.0), dice.randf_range(-1, 0) * 180.0 * (zoom - 1.0))
		stage.position = Vector2.ZERO if take == 0 else Vector2(dice.randf_range(-3, 3), dice.randf_range(-2, 2))
		arena._process(0.2)
		for at in [Vector2(40, 60), Vector2(160, 90), Vector2(270, 121)]:
			var there: Vector3 = arena._rest * Vector3((at.x - 160.0) / arena._focal * arena._plane, -(at.y - 90.0) / arena._focal * arena._plane, -arena._plane)
			var shown := arena.lens.unproject_position(there) / get_viewport().get_visible_rect().size * PresentationLayout.CANVAS
			var wanted: Vector2 = (at + stage.position) * zoom + framing.position
			check(shown.distance_to(wanted) < 0.05, "%s: %s shown at %s, not %s" % [name_, at, shown, wanted])
		var floor_at := arena.ground_at(Vector2(120, 128))
		check(absf(floor_at.y) < 0.001 and arena.lens.unproject_position(floor_at).distance_to(Vector2(120, 128) / PresentationLayout.CANVAS * get_viewport().get_visible_rect().size) < 0.2, name_ + ": the floor is not under the fighters")
	arena.flash(Vector2(120, 110), Color.WHITE, 0.6, 0.2)
	framing.free()
	await get_tree().process_frame
