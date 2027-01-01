class_name CrestFx
extends RefCounted
## The pieces every Crest attack is built from: one shader quad or one spray
## each, in stage coordinates, freeing itself. CrestCast composes them.
## Presentation only.

const DIR := "res://scripts/presentation/fx/"
const SHADERS := {
	"vortex": preload("res://scripts/presentation/fx/vortex.gdshader"),
	"slash": preload("res://scripts/presentation/fx/slash.gdshader"),
	"jet": preload("res://scripts/presentation/fx/jet.gdshader"),
	"wave": preload("res://scripts/presentation/fx/wave.gdshader"),
	"geyser": preload("res://scripts/presentation/fx/geyser.gdshader"),
	"blast": preload("res://scripts/presentation/fx/blast.gdshader"),
	"sun": preload("res://scripts/presentation/fx/sun.gdshader"),
	"fissure": preload("res://scripts/presentation/fx/fissure.gdshader"),
	"shock": preload("res://scripts/presentation/fx/shock.gdshader"),
}
const DOMAIN := preload("res://scripts/presentation/fx/domain.gdshader")
const SEVER := preload("res://scripts/presentation/fx/sever.gdshader")
const ROOT := preload("res://scripts/presentation/fx/root.gdshader")

## Deep shadow, body, white heat, and the odd thread, for each Crest.
const PALETTES := {
	"crimson": [Color("3a0008"), Color("e8202c"), Color("ffe6c4"), Color("ff7a3c")],
	"azure": [Color("06205e"), Color("2c7df0"), Color("eefaff"), Color("7fe0ff")],
	"ember": [Color("8c1c00"), Color("ff8418"), Color("fff6cf"), Color("ffd75a")],
	"violet_black": [Color("1c0644"), Color("9a4dff"), Color("f4e6ff"), Color("59b8ff")],
	"pale_glass": [Color("0e3f5e"), Color("58cfee"), Color("ffffff"), Color("d6c9ff")],
	"verdant": [Color("0b3d1c"), Color("48cf62"), Color("f3ffd6"), Color("c8f06a")],
	"unsettled": [Color("2a0d4a"), Color("a66bff"), Color("ffe9a8"), Color("ffc64a")],
	"riven": [Color("2b0f45"), Color("ffae2c"), Color("fff3c4"), Color("a066ff")],
	"beast": [Color("30070a"), Color("d9cfc0"), Color("ffffff"), Color("ff5b3a")],
	"plain": [Color("4a4034"), Color("d8c49a"), Color("ffffff"), Color("fff1c8")],
}

## Dust and broken stone keep the floor's colours, whoever kicked them up.
const DUST := [Color("7a6a50"), Color("b8a27c"), Color("d8c8a4", 0.62), Color("d8c8a4")]
const RUBBLE := [Color("1d1612"), Color("5a4a3a"), Color("a8947a"), Color("a8947a")]

static var _shapes := {}


## A shader on a rectangle that keeps its own clock, so a paused or slowed
## battle pauses and slows it too.
class Quad extends ColorRect:
	var clock := 0.0
	var sheet: ShaderMaterial

	func _process(delta: float) -> void:
		clock += delta
		sheet.set_shader_parameter("clock", clock)

	func put(value: Variant, key: String) -> void:
		sheet.set_shader_parameter(key, value)

	func at(where: Vector2) -> void:
		position = where - size * 0.5

	func drive(key: String, from: float, to: float, seconds: float, delay := 0.0, ease_ := Tween.EASE_IN_OUT) -> Tween:
		put(from, key)
		var run := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(ease_)
		run.tween_method(put.bind(key), from, to, maxf(seconds, 0.01)).set_delay(delay)
		return run

	func glide(from: Vector2, to: Vector2, seconds: float, delay := 0.0, trans := Tween.TRANS_QUAD, ease_ := Tween.EASE_IN) -> Tween:
		at(from)
		var run := create_tween().set_trans(trans).set_ease(ease_)
		run.tween_method(at, from, to, maxf(seconds, 0.01)).set_delay(delay)
		return run

	func swell(from: Vector2, to: Vector2, seconds: float, delay := 0.0) -> Tween:
		scale = from
		var run := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		run.tween_property(self, "scale", to, maxf(seconds, 0.01)).set_delay(delay)
		return run

	func gone(after: float) -> void:
		create_tween().tween_callback(queue_free).set_delay(after)


static func palette(unit: BattleUnit) -> Array:
	## The Crest's colours. A caster with no Crest still throws its class's own,
	## and what never had one has the colours of what it is.
	var key := unit.sprite_key()
	if key.begins_with("riven_") and key != "riven_raider" or key == "sealed_choir":
		return PALETTES.riven
	if key == "greymaw":
		return PALETTES.beast
	if unit.crest_record.is_empty() and unit.class_id in ["mage", "sorcerer"]:
		return PALETTES.ember if unit.class_id == "mage" else PALETTES.violet_black
	return PALETTES.get(str(unit.crest_record.get("visual_theme", {}).get("palette", "")), PALETTES.plain)


static func quad(parent: Node, kind: String, centre: Vector2, size: Vector2, colours: Array, z: int, params := {}) -> Quad:
	var rect := Quad.new()
	rect.sheet = ShaderMaterial.new()
	rect.sheet.shader = SHADERS[kind]
	rect.material = rect.sheet
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = size
	rect.pivot_offset = size * 0.5
	rect.z_index = z
	rect.at(centre)
	rect.put(colours[0], "deep")
	rect.put(colours[1], "main")
	rect.put(colours[2], "hot")
	rect.put(colours[3], "accent")
	for key: String in params:
		rect.put(params[key], key)
	parent.add_child(rect)
	return rect


static func slash(parent: Node, centre: Vector2, size: float, angle: float, colours: Array, z: int, seconds := 0.30, span := 2.5, girth := 0.42, squash := 1.0) -> Quad:
	## A crescent bulging toward `angle`; a negative size cuts the other way.
	var cut := quad(parent, "slash", centre, Vector2.ONE * absf(size), colours, z, {"span": span, "girth": girth, "seed": randf() * 40.0})
	cut.rotation = angle
	cut.scale = Vector2(1.0, squash * signf(size))
	cut.drive("progress", 0.0, 1.0, seconds, 0.0, Tween.EASE_OUT)
	cut.gone(seconds)
	return cut


static func blast(parent: Node, centre: Vector2, size: float, colours: Array, z: int, seconds := 0.45, rays := 0.0) -> Quad:
	var ball := quad(parent, "blast", centre, Vector2.ONE * size, colours, z, {"seed": randf() * 40.0, "rays": rays * ComfortSettings.impact()})
	ball.drive("progress", 0.0, 1.0, seconds, 0.0, Tween.EASE_OUT)
	ball.gone(seconds)
	return ball


static func shock(parent: Node, centre: Vector2, size: float, colours: Array, z: int, seconds := 0.45, squash := 0.32, thickness := 0.22) -> Quad:
	var ring := quad(parent, "shock", centre, Vector2.ONE * size, colours, z, {"seed": randf() * 40.0, "thickness": thickness})
	ring.scale = Vector2(1.0, squash)
	ring.drive("progress", 0.0, 1.0, seconds, 0.0, Tween.EASE_OUT)
	ring.gone(seconds)
	return ring


static func fissure(parent: Node, centre: Vector2, size: float, colours: Array, z: int, seconds := 1.1) -> Quad:
	var crack := quad(parent, "fissure", centre, Vector2.ONE * size, colours, z, {"seed": floorf(randf() * 200.0)})
	crack.scale = Vector2(1.0, 0.34)
	crack.drive("progress", 0.0, 1.0, seconds, 0.0, Tween.EASE_OUT)
	crack.gone(seconds)
	return crack


static func jet(parent: Node, from: Vector2, to: Vector2, width: float, colours: Array, z: int, rise: float, hold: float, fall: float, params := {}) -> Quad:
	## A torrent from one point to another: it reaches, burns, and thins out.
	var length := from.distance_to(to)
	var settings := {"aspect": length / width, "grow": 0.0}
	settings.merge(params, true)
	var torrent := quad(parent, "jet", from.lerp(to, 0.5), Vector2(length, width), colours, z, settings)
	torrent.rotation = from.angle_to_point(to)
	torrent.drive("grow", 0.0, 1.0, rise, 0.0, Tween.EASE_OUT)
	torrent.drive("fade", 0.0, 1.0, fall, rise + hold, Tween.EASE_IN)
	torrent.gone(rise + hold + fall)
	return torrent


static func pillar(parent: Node, foot: Vector2, height: float, width: float, colours: Array, z: int, hold := 0.18, params := {}, fall := 0.40) -> Quad:
	var settings := {"flare": -0.35, "speed": 6.0}
	settings.merge(params, true)
	return jet(parent, foot + Vector2(0, 3), foot - Vector2(0, height), width, colours, z, 0.11, hold, fall, settings)


static func wave(parent: Node, foot: Vector2, size: Vector2, facing: float, colours: Array, z: int) -> Quad:
	## Stands on `foot` (the middle of its base) and runs the way it faces.
	var water := quad(parent, "wave", foot - Vector2(0, size.y * 0.5), size, colours, z, {"swell": 0.0, "aspect": size.x / size.y})
	water.scale.x = facing
	return water


static func geyser(parent: Node, foot: Vector2, size: Vector2, colours: Array, z: int, rise := 0.16, hold := 0.24, fall := 0.42) -> Quad:
	## Water thrown up out of the floor at `foot`.
	var water := quad(parent, "geyser", foot - Vector2(0, size.y * 0.5 - 2.0), size, colours, z, {"grow": 0.0, "aspect": size.y / size.x, "seed": randf() * 30.0, "grain": clampf(size.x / 42.0, 1.0, 2.2)})
	water.drive("grow", 0.10, 1.0, rise, 0.0, Tween.EASE_OUT)
	water.drive("fade", 0.0, 1.0, fall, rise + hold, Tween.EASE_IN)
	water.gone(rise + hold + fall)
	return water


static func vortex(parent: Node, centre: Vector2, size: float, colours: Array, z: int, params := {}) -> Quad:
	return quad(parent, "vortex", centre, Vector2.ONE * size, colours, z, params)


static func domain(parent: Node, picture: String, centre: Vector2, rim: Color, wash: Color, duotone: float, open: float, hold: float, shut := 0.35) -> void:
	## The place a Crest answers from, seen behind the fighters for a moment.
	if not GraphicsSettings.lighting() or not ResourceLoader.exists(picture):
		return
	var view := TextureRect.new()
	view.texture = load(picture)
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.position = Vector2(-24, -14)
	view.size = PresentationLayout.CANVAS + Vector2(48, 28)
	view.z_index = -12
	var sheet := ShaderMaterial.new()
	sheet.shader = DOMAIN
	sheet.set_shader_parameter("rim", rim)
	sheet.set_shader_parameter("wash", wash)
	sheet.set_shader_parameter("duotone", duotone)
	sheet.set_shader_parameter("centre", (centre - view.position) / view.size)
	view.material = sheet
	parent.add_child(view)
	view.add_to_group("crest_domain")
	var put := func(value: Variant, key: String) -> void: sheet.set_shader_parameter(key, value)
	var run := view.create_tween().set_trans(Tween.TRANS_SINE)
	run.tween_method(put.bind("open"), 0.0, 1.0, open)
	run.parallel().tween_method(put.bind("zoom"), 1.0, 1.10, open + hold)
	run.parallel().tween_method(put.bind("clock"), 0.0, open + hold + shut, open + hold + shut)
	run.tween_interval(hold)
	run.tween_property(view, "modulate:a", 0.0, shut)
	run.tween_callback(view.queue_free)
	# Nothing of the old place hangs in front of the new one.
	var stage := parent.get_parent() as BattleStage
	if stage != null and stage.depth != null and is_instance_valid(stage.depth._foreground):
		var near := stage.depth._foreground.create_tween()
		near.tween_property(stage.depth._foreground, "modulate:a", 0.0, open * 0.6)
		near.tween_interval(open * 0.4 + hold)
		near.tween_property(stage.depth._foreground, "modulate:a", 1.0, shut)


static func close_domains(tree: SceneTree) -> void:
	## The next fighter to act does it where the fight is.
	for view: CanvasItem in tree.get_nodes_in_group("crest_domain"):
		view.remove_from_group("crest_domain")
		view.create_tween().tween_property(view, "self_modulate:a", 0.0, 0.14)


static func sever(parent: Node, at: Vector2, along: Vector2, tint: Color, hold := 0.24) -> void:
	## The whole picture is cut and slides along the cut, then closes.
	if not GraphicsSettings.lighting():
		return
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	copy.z_index = 158
	parent.add_child(copy)
	var pane := ColorRect.new()
	pane.position = Vector2(-20, -20)
	pane.size = PresentationLayout.CANVAS + Vector2(40, 40)
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.z_index = 159
	var sheet := ShaderMaterial.new()
	sheet.shader = SEVER
	var on_screen: Vector2 = parent.get_viewport().get_canvas_transform() * ((parent as Node2D).global_transform * at)
	sheet.set_shader_parameter("centre", on_screen / parent.get_viewport().get_visible_rect().size)
	sheet.set_shader_parameter("along", along)
	sheet.set_shader_parameter("tint", tint)
	pane.material = sheet
	parent.add_child(pane)
	var put := func(value: Variant, key: String) -> void: sheet.set_shader_parameter(key, value)
	var power := ComfortSettings.impact()
	var run := pane.create_tween()
	run.tween_method(put.bind("reach"), 0.0, 1.0, 0.05)
	run.parallel().tween_method(put.bind("light"), power, power, 0.05)
	run.tween_method(put.bind("slip"), 0.0, 0.020 * power, 0.06).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	run.tween_interval(hold)
	run.tween_method(put.bind("slip"), 0.020 * power, 0.0, 0.10).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	run.parallel().tween_method(put.bind("light"), power, 0.0, 0.16)
	run.tween_callback(copy.queue_free)
	run.tween_callback(pane.queue_free)


static func root(parent: Node, foot: Vector2, height: float, lean: float, colours: Array, z: int, rise: float, hold: float, girth := 5.0) -> void:
	## A thorned root that tears up out of the floor, bows out away from `lean`
	## and closes over at the top like a claw.
	var line := Line2D.new()
	line.z_index = z
	line.width = girth
	line.texture = _shape("blank")
	line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(0.55, 0.72))
	taper.add_point(Vector2(1.0, 0.05))
	line.width_curve = taper
	var sheet := ShaderMaterial.new()
	sheet.shader = ROOT
	sheet.set_shader_parameter("seed", randf() * 50.0)
	sheet.set_shader_parameter("length_px", height)
	sheet.set_shader_parameter("glow", colours[1])
	line.material = sheet
	line.position = foot
	parent.add_child(line)
	var phase := randf() * TAU
	var bow := randf_range(0.42, 0.62)
	var spine := func(along: float) -> Vector2:
		var bend := lean * height * (pow(along, 2.6) * 0.95 - bow * sin(along * PI * 0.86) * 0.75)
		return Vector2(bend + sin(along * 8.0 + phase) * height * 0.035 * along, -height * (along - 0.26 * pow(along, 4.0)))
	var thorns: Array[Line2D] = []
	for i in clampi(int(height / 9.0), 2, 7):
		var thorn := Line2D.new()
		thorn.width = girth * 0.62
		thorn.width_curve = _point()
		thorn.default_color = Color(0.20, 0.15, 0.09).lerp(colours[1], 0.10 + 0.25 * randf())
		line.add_child(thorn)
		thorns.append(thorn)
	var shape := func(grown: float) -> void:
		var points := PackedVector2Array()
		var steps := 22
		for i in steps + 1:
			points.append(spine.call(float(i) / steps * grown))
		line.points = points
		for i in thorns.size():
			var along := (0.22 + 0.62 * (i + 0.5) / thorns.size()) * grown
			var at: Vector2 = spine.call(along)
			var way: Vector2 = (spine.call(along + 0.03) - at).normalized()
			var out := way.rotated(1.15 if i % 2 == 0 else -1.15) * girth * (1.5 - 0.7 * along) * clampf(grown, 0.0, 1.0)
			thorns[i].points = PackedVector2Array([at, at + out * 0.6, at + out + way * girth * 0.35])
	shape.call(0.02)
	var run := line.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	run.tween_method(shape, 0.02, 1.0, rise)
	run.parallel().tween_method(func(value: float) -> void: sheet.set_shader_parameter("clock", value), 0.0, 2.0, rise + hold)
	run.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	run.tween_method(shape, 1.0, 0.02, 0.26)
	run.tween_callback(line.queue_free)


static func spray(parent: Node, at: Vector2, shape: String, colours: Array, z: int, how := {}) -> CPUParticles2D:
	## One burst of small things: "spark", "drop", "shard", "leaf", "ember", "dust".
	## `how`: count, speed, way (Vector2), spread (degrees), pull, life, size, over (seconds to emit), reach (box).
	var burst := CPUParticles2D.new()
	burst.position = at
	burst.z_index = z
	burst.texture = _shape(shape)
	var count := int(how.get("count", 18))
	burst.amount = maxi(4, count if GraphicsSettings.lighting() else count / 2)
	burst.one_shot = true
	var life := float(how.get("life", 0.6))
	var over := float(how.get("over", 0.0))
	burst.lifetime = life
	burst.explosiveness = 0.94 if over <= 0.0 else clampf(1.0 - over / life, 0.0, 0.9)
	burst.lifetime_randomness = 0.45
	burst.direction = how.get("way", Vector2.UP)
	burst.spread = float(how.get("spread", 180.0))
	var speed := float(how.get("speed", 70.0))
	burst.initial_velocity_min = speed * 0.35
	burst.initial_velocity_max = speed
	burst.gravity = Vector2(0, float(how.get("pull", 90.0)))
	burst.radial_accel_min = float(how.get("inward", 0.0)) * -1.0
	burst.radial_accel_max = burst.radial_accel_min
	burst.tangential_accel_min = float(how.get("swirl", 0.0))
	burst.tangential_accel_max = burst.tangential_accel_min
	burst.damping_min = float(how.get("drag", 30.0)) * 0.5
	burst.damping_max = float(how.get("drag", 30.0))
	if how.has("reach"):
		burst.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		burst.emission_rect_extents = how.reach
	var size := float(how.get("size", 1.0)) / 16.0
	burst.scale_amount_min = size * 0.5
	burst.scale_amount_max = size * 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.6, 0.8))
	shrink.add_point(Vector2(1.0, 0.0))
	if shape == "dust":     # a puff opens as it thins
		shrink.clear_points()
		shrink.add_point(Vector2(0.0, 0.45))
		shrink.add_point(Vector2(1.0, 1.6))
	burst.scale_amount_curve = shrink
	burst.particle_flag_align_y = shape in ["spark", "drop"]
	if shape in ["shard", "leaf", "dust"]:
		burst.angle_max = 360.0
		burst.angular_velocity_min = -420.0
		burst.angular_velocity_max = 420.0
	var ramp := Gradient.new()
	ramp.set_color(0, colours[2])
	ramp.set_color(1, Color(colours[1], 0.0))
	ramp.add_point(0.35, colours[1].lerp(colours[2], 0.35))
	ramp.add_point(0.8, Color(colours[1], 0.25 if shape == "dust" else 0.85))
	burst.color_ramp = ramp
	if shape in ["spark", "ember"] and GraphicsSettings.lighting():
		var glow := CanvasItemMaterial.new()
		glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		burst.material = glow
	parent.add_child(burst)
	burst.emitting = true
	burst.create_tween().tween_callback(burst.queue_free).set_delay(life + over + 0.1)
	return burst


static func _point() -> Curve:
	if not _shapes.has("point"):
		var taper := Curve.new()
		taper.add_point(Vector2(0.0, 1.0))
		taper.add_point(Vector2(1.0, 0.0))
		_shapes["point"] = taper
	return _shapes["point"]


static func _shape(kind: String) -> Texture2D:
	## The small pictures the sprays are made of, drawn once.
	if _shapes.has(kind):
		return _shapes[kind]
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / 16.0 - Vector2.ONE
			var a := 0.0
			var light := 1.0
			match kind:
				"blank": a = 1.0
				"spark":     # a streak along its flight
					a = clampf(1.0 - pow(absf(p.x) * 5.5, 1.4) - pow(absf(p.y), 2.0), 0.0, 1.0)
				"drop":
					var wide := 0.42 * sqrt(maxf(0.0, 1.0 - pow((p.y - 0.25) / 0.7, 2.0))) * smoothstep(-0.95, 0.5, p.y + 0.35)
					a = clampf((wide - absf(p.x)) * 9.0, 0.0, 1.0)
					light = 0.8 + 0.4 * float(p.x < -0.06)
				"shard":     # a splinter of glass, one face lit
					var edge := 0.55 - absf(p.y + p.x * 0.35) * 0.62
					a = clampf((edge - absf(p.x)) * 12.0, 0.0, 1.0) if absf(p.y) < 0.92 else 0.0
					light = 1.0 if p.x + p.y * 0.2 < 0.0 else 0.62
				"leaf":
					var width := 0.40 * sin(clampf((p.y + 0.9) / 1.8, 0.0, 1.0) * PI)
					a = clampf((width - absf(p.x)) * 12.0, 0.0, 1.0)
					light = 0.55 if absf(p.x) < 0.05 else (1.0 if p.x < 0.0 else 0.78)
				"dust":      # a lumpy puff, thin at the edges
					var lump := 0.62 + 0.13 * sin(p.angle() * 3.0 + 0.7) + 0.09 * sin(p.angle() * 5.0 + 2.1)
					var from_edge := clampf((lump - p.length()) / 0.42, 0.0, 1.0)
					a = from_edge * 0.55
					light = 0.86 + 0.14 * clampf(-p.y - p.x * 0.5, -1.0, 1.0)
				_:           # ember: a soft round grain
					a = pow(clampf(1.0 - p.length(), 0.0, 1.0), 1.3)
			image.set_pixel(x, y, Color(light, light, light, a))
	image.generate_mipmaps()
	_shapes[kind] = ImageTexture.create_from_image(image)
	return _shapes[kind]
