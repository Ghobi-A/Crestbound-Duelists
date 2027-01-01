extends Node2D
class_name CinematicPlayer
## Plays an authored cinematic timeline (game/data/cinematics/*.json):
## painted shots with camera moves and cross-fades, animated elements laid
## out in each shot's own image pixels, letterboxed narration subtitles,
## screen pulses and one-shot audio cues. Presentation only: no game state
## changes except where the movie leads afterwards.
##
## Audio is optional. Every cue names an AudioRouter slot (music, voice,
## world sfx); a missing file is silent, so recordings drop in by name.

const TIMELINE := "res://data/cinematics/opening_the_last_accord.json"
const ASSETS := "res://assets/cinematics/opening/"
const OVERWORLD_SCENE := "res://scenes/overworld/greymere.tscn"
const VIEW := Vector2(320, 180)
const BAR := 16.0                 # letterbox bar height, top and bottom
const SKIP_HOLD := 0.9            # seconds Confirm must be held to skip
const HINT_TIME := 2.5
const DEPTH := "res://assets/cinematics/depth/"     # tools/build_cinematic_depth.py
const MIST := "res://assets/cinematics/mist.png"
const MIDDLE := 0.35              # the depth that stays put as the camera moves
const NARRATION_VOLUME_DB := -2.0

## Where the movie leads when it ends or is skipped. The boot screen sets
## it to itself for "Watch Opening"; a new story game goes to Greymere.
static var return_scene := OVERWORLD_SCENE
## The timeline the next instance plays; story beats (the bond memory, the
## ending) point it at their own timeline, then it resets to the opening.
static var timeline_path := TIMELINE


static func play_next(id: String, then_scene := "") -> void:
	## Queue a story cinematic (game/data/cinematics/<id>.json). It returns
	## to `then_scene`, or to the scene Kai is in.
	timeline_path = "res://data/cinematics/%s.json" % id
	return_scene = then_scene if then_scene != "" else GameState.current_scene

var timeline: Dictionary = {}
var assets := ASSETS              # the timeline's image folder ("assets")
var time := 0.0
var finished := false
var _duration := 0.0
var _shots: Array[Dictionary] = []      # {data, node, texture_size}
var _cues_fired: Dictionary = {}
var _hold := 0.0
var _hint_left := 0.0
var _overlay: Node2D
var _vignette: Texture2D
var _pulse_alpha := 0.0
var _camera_viewport: Viewport
var _previous_transform_snap := false


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color.BLACK)
	timeline = load_timeline(timeline_path)
	timeline_path = TIMELINE
	assets = str(timeline.get("assets", ASSETS))
	if timeline.is_empty():
		_finish()
		return
	# The painted shots use fractional camera movement on the logical canvas.
	_camera_viewport = get_viewport()
	_previous_transform_snap = _camera_viewport.snap_2d_transforms_to_pixel
	_camera_viewport.snap_2d_transforms_to_pixel = false
	_duration = float(timeline.get("duration", 0.0))
	AudioRouter.stop_music(0.6)
	AudioRouter.stop_ambience()
	for shot in timeline.get("shots", []):
		_shots.append(_build_shot(shot))
	_overlay = Node2D.new()
	_overlay.z_index = 200
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_vignette = _edge_shade()
	_apply(0.0)


func _exit_tree() -> void:
	if is_instance_valid(_camera_viewport):
		_camera_viewport.snap_2d_transforms_to_pixel = _previous_transform_snap


static func load_timeline(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.open(path, FileAccess.READ).get_as_text()) != OK or not json.data is Dictionary:
		return {}
	return json.data


func _process(delta: float) -> void:
	if finished:
		return
	_hint_left = maxf(0.0, _hint_left - delta)
	if Input.is_action_pressed("interact"):
		_hold += delta
		if _hold >= SKIP_HOLD:
			skip()
			return
	else:
		_hold = 0.0
	time += delta
	_fire_cues(time)
	_apply(time)
	if time >= _duration:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if finished or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("cancel") and _hint_left > 0.0:
		skip()
		return
	_hint_left = HINT_TIME


func skip() -> void:
	## Cut every sound and jump to the end of the movie.
	AudioRouter.stop_voices()
	AudioRouter.stop_music(0.3)
	_finish()


func _finish() -> void:
	if finished:
		return
	finished = true
	for cue in timeline.get("end_cues", []):
		_play_cue(cue)
	# A skip can land while the fade into the movie is still running, and a
	# transition ignores requests while busy, so wait for it to settle.
	while SceneTransition._busy:
		await get_tree().process_frame
	SceneTransition.change_scene(return_scene)


# ── Shots ────────────────────────────────────────────────────────────────

func _build_shot(data: Dictionary) -> Dictionary:
	var node := Node2D.new()
	node.visible = false
	add_child(node)
	var size := Vector2(VIEW)
	var painting: Sprite2D = null
	var depth: Image = null
	if data.has("image"):
		var path := _path(str(data.image))
		if ResourceLoader.exists(path):
			var sprite := Sprite2D.new()
			sprite.texture = load(path)
			sprite.centered = false
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			sprite.modulate = Color(str(data.get("shade", "#ffffff")))   # a painting set back behind a figure
			node.add_child(sprite)
			size = sprite.texture.get_size()
			var map := DEPTH + str(data.image).get_file() + ".png"
			if ResourceLoader.exists(map):
				var material := ShaderMaterial.new()
				material.shader = preload("res://scripts/cinematics/parallax.gdshader")
				material.set_shader_parameter("depth", load(map))
				material.set_shader_parameter("middle", MIDDLE)
				sprite.material = material
				painting = sprite
				depth = (load(map) as Texture2D).get_image()
				if depth.is_compressed():
					depth.decompress()
	for element in data.get("elements", []):
		var built := _build_element(element)
		if built != null:
			built.set_meta("element", element)
			built.set_meta("middle", _middle(element))
			built.set_meta("depths", _depths(element, depth, size))
			node.add_child(built)
	return {"data": data, "node": node, "size": size, "painting": painting, "slide": Vector2.ZERO, "dolly": 0.0, "focus": size / 2.0}


func _middle(element: Dictionary) -> Vector2:
	## Where an element's picture is, measured from its node: lines are drawn
	## in the painting's own pixels, and boxes hang from their corner.
	if element.has("paths"):
		var sum := Vector2.ZERO
		for path: Array in element.paths:
			sum += Vector2(path[0][0], path[0][1])
		return sum / maxf(1.0, element.paths.size())
	if element.get("size") is Array:
		return Vector2(element.size[0], element.size[1]) / 2.0
	return Vector2.ZERO


func _depths(element: Dictionary, map: Image, size: Vector2) -> Vector2:
	## How near an element is where it starts and where it ends up: its own
	## `depth` (above 1 is nearer than the painting), or the painting's there,
	## so a flame stays on its lantern. MIDDLE does not slide.
	if element.has("depth"):
		return Vector2.ONE * float(element.depth)
	if map == null:
		return Vector2.ONE * MIDDLE
	var from: Array = element.get("at", element.get("from", [0, 0]))
	var middle := _middle(element)
	var near: Array[float] = []
	for spot: Array in [from, element.get("to", from)]:
		var share := ((Vector2(spot[0], spot[1]) + middle) / size).clamp(Vector2.ZERO, Vector2.ONE * 0.999)
		near.append(map.get_pixelv(Vector2i(share * Vector2(map.get_size()))).r)
	return Vector2(near[0], near[1])


func _path(key: String) -> String:
	## A picture in the timeline's own folder, or anywhere by full path.
	## {kai} is Kai as the player knows him by now.
	if key.contains("{kai}"):
		key = key.replace("{kai}", "kai_" + (GameState.player_class_id if GameState.player_class_id != "" else "unbonded"))
	return (key if key.begins_with("res://") else assets + key) + ".png"


func _jolt(t: float) -> Vector2:
	## Timeline "shakes": {at, strength in view pixels, length}.
	var total := Vector2.ZERO
	for shake in timeline.get("shakes", []):
		var dt := t - float(shake.at)
		var length := float(shake.get("length", 0.5))
		if dt >= 0.0 and dt < length:
			var left := float(shake.strength) * pow(1.0 - dt / length, 2.0) * ComfortSettings.impact()
			total += Vector2(sin(dt * 61.0), sin(dt * 47.0 + 1.3)) * left
	return total


func _apply(t: float) -> void:
	for shot in _shots:
		var data: Dictionary = shot.data
		var start := float(data.start)
		var length := float(data.duration)
		var node: Node2D = shot.node
		var hold := float(data.get("hold", 0.0))   # stays under the next shot's cross-fade
		if t < start or t > start + length + hold:
			node.visible = false
			continue
		node.visible = true
		var local := t - start
		var alpha := 1.0
		var fade_in := float(data.get("fade_in", 0.0))
		var fade_out := float(data.get("fade_out", 0.0))
		if fade_in > 0.0:
			alpha = minf(alpha, smoothstep(0.0, fade_in, local))
		if fade_out > 0.0:
			alpha = minf(alpha, 1.0 - smoothstep(length - fade_out, length, local))
		node.modulate.a = alpha
		node.z_index = int(data.get("layer", 0))
		_place_camera(node, shot.size, data.get("camera", {}), local, length)
		_deepen(shot, data.get("camera", {}), t)
		node.position += _jolt(t)
		for child in node.get_children():
			if child.has_meta("element"):
				_update_element(child, child.get_meta("element"), local)
				_slide(child, shot)
	_pulse_alpha = 0.0
	for beat in timeline.get("pulses", []):
		var dt := t - float(beat)
		if dt >= 0.0 and dt < 0.5:
			_pulse_alpha = maxf(_pulse_alpha, (1.0 - dt / 0.5) * 0.35)
	_overlay.queue_redraw()


func _place_camera(node: Node2D, size: Vector2, camera: Dictionary, local: float, length: float) -> void:
	## camera.from / camera.to = [centre_x, centre_y, zoom] in image pixels;
	## zoom 1 covers the view. Eased so moves start and settle gently.
	## `by` ends the move early; what is left creeps a little closer.
	var by := minf(float(camera.get("by", length)), length)
	var u := clampf(local / maxf(0.01, by), 0.0, 1.0)
	var cover := maxf(VIEW.x / size.x, VIEW.y / size.y)
	var a: Array = camera.get("from", [size.x / 2.0, size.y / 2.0, 1.0])
	var b: Array = camera.get("to", a)
	var e := u if str(camera.get("ease", "in_out")) == "linear" else u * u * (3.0 - 2.0 * u)
	var centre := Vector2(lerpf(a[0], b[0], e), lerpf(a[1], b[1], e))
	var scale_value := cover * maxf(1.0, lerpf(float(a[2]), float(b[2]), e) + 0.012 * maxf(0.0, local - by))
	# Never show past the painting: keep the whole view inside the image.
	var half := VIEW / 2.0 / scale_value
	centre = Vector2(clampf(centre.x, half.x, maxf(half.x, size.x - half.x)), clampf(centre.y, half.y, maxf(half.y, size.y - half.y)))
	node.scale = Vector2.ONE * scale_value
	node.position = VIEW / 2.0 - centre * scale_value


func _deepen(shot: Dictionary, camera: Dictionary, t: float) -> void:
	## Parallax: how far this moment's camera has come from the middle of its
	## move, and a slow drift of its own so a held shot is never quite still.
	var size: Vector2 = shot.size
	var a: Array = camera.get("from", [size.x / 2.0, size.y / 2.0, 1.0])
	var b: Array = camera.get("to", a)
	var node: Node2D = shot.node
	var centre := (VIEW / 2.0 - node.position) / node.scale.x
	var middle := Vector2(a[0] + b[0], a[1] + b[1]) / 2.0
	var reach := Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])) / 2.0
	var away := (centre - middle).limit_length(maxf(reach, 1.0))
	var drift := Vector2(sin(t * 0.55) * 1.5, sin(t * 0.41 + 1.0) * 0.7) * ComfortSettings.impact()
	var strength := float(camera.get("depth", 1.0))
	shot.slide = (-away * minf(0.42, 26.0 / maxf(reach, 1.0)) + drift) * strength
	var cover := maxf(VIEW.x / size.x, VIEW.y / size.y)
	shot.dolly = (node.scale.x / cover / maxf(0.01, (float(a[2]) + float(b[2])) / 2.0) - 1.0) * 0.5 * strength
	shot.focus = centre
	if shot.painting != null:
		var material: ShaderMaterial = shot.painting.material
		material.set_shader_parameter("shift", shot.slide / size)
		material.set_shader_parameter("dolly", shot.dolly)
		material.set_shader_parameter("focus", centre / size)


func _slide(node: Node2D, shot: Dictionary) -> void:
	var depths: Vector2 = node.get_meta("depths")
	var near := lerpf(depths.x, depths.y, float(node.get_meta("travelled", 0.0))) - MIDDLE
	if not is_zero_approx(near):
		node.position += (shot.slide + (node.position + node.get_meta("middle") - shot.focus) * float(shot.dolly)) * near


# ── Elements (image-pixel coordinates inside their shot) ────────────────

func _build_element(element: Dictionary) -> Node2D:
	match str(element.type):
		"sprite", "dissolve", "banner":
			var path := _path(str(element.key))
			if not ResourceLoader.exists(path):
				return null
			var sprite := Sprite2D.new()
			sprite.texture = load(path)
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			var frames := int(element.get("frames", 1))
			if frames > 1:
				sprite.region_enabled = true
				sprite.region_rect = Rect2(0, 0, sprite.texture.get_width() / frames, sprite.texture.get_height())
			# `tall` in place of `scale`: this many pixels high, whatever the picture's size.
			var tall := float(element.get("tall", 0.0))
			sprite.scale = Vector2.ONE * (tall / sprite.texture.get_height() if tall > 0.0 else float(element.get("scale", 1.0)))
			sprite.flip_h = bool(element.get("flip", false))
			if element.has("tint"):
				# Atmospheric perspective: distant forms take on the haze colour.
				sprite.self_modulate = Color(str(element.tint))
			if element.type == "dissolve":
				var material := ShaderMaterial.new()
				material.shader = preload("res://scripts/cinematics/dissolve.gdshader")
				material.set_shader_parameter("glow", Color(str(element.get("color", "#cfe8ff"))))
				sprite.material = material
				var whole := Vector2(sprite.texture.get_size()) * Vector2(1.0 / frames, 1.0)
				sprite.add_child(_particles(element, whole))
				if element.has("gather_by"):
					# Light drawn in from all around it while it takes shape.
					var drawn := _particles(element, whole * 1.5)
					drawn.direction = Vector2.ZERO
					drawn.initial_velocity_min = 0.0
					drawn.initial_velocity_max = 0.0
					drawn.radial_accel_min = -46.0
					drawn.radial_accel_max = -18.0
					drawn.set_meta("gathers", true)
					sprite.add_child(drawn)
			elif element.type == "banner":
				var cloth := ShaderMaterial.new()
				cloth.shader = preload("res://scripts/cinematics/banner.gdshader")
				sprite.material = cloth
			return sprite
		"mist":
			var cloud := Sprite2D.new()
			cloud.texture = load(MIST)
			cloud.centered = false
			var box := Vector2(element.size[0], element.size[1])
			cloud.scale = box / Vector2(cloud.texture.get_size())
			var fog := ShaderMaterial.new()
			fog.shader = preload("res://scripts/cinematics/mist.gdshader")
			fog.set_shader_parameter("tint", Color(str(element.get("color", "#ffffff"))))
			fog.set_shader_parameter("repeats", box / float(element.get("grain", 260.0)))
			fog.set_shader_parameter("drift", Vector2(float(element.get("drift", 0.02)), 0.0))
			fog.set_shader_parameter("feather", float(element.get("feather", 0.3)))
			cloud.material = fog
			return cloud
		"motes":
			var holder := Node2D.new()
			holder.add_child(_particles(element, Vector2(element.size[0], element.size[1])))
			return holder
		"glow":
			var glow := Sprite2D.new()
			glow.texture = _radial(Color(str(element.get("color", "#ffd890"))))
			glow.material = CanvasItemMaterial.new()
			(glow.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			glow.scale = Vector2.ONE * float(element.get("radius", 24.0)) / 32.0
			return glow
		"strokes", "crack":
			var holder := Node2D.new()
			for stroke in element.get("paths", []):
				var line := Line2D.new()
				line.width = float(element.get("width", 1.5))
				line.default_color = Color(str(element.get("color", "#2a1a10")))
				line.joint_mode = Line2D.LINE_JOINT_ROUND
				line.begin_cap_mode = Line2D.LINE_CAP_ROUND
				line.end_cap_mode = Line2D.LINE_CAP_ROUND
				line.antialiased = true
				if element.type == "crack":
					line.material = CanvasItemMaterial.new()
					(line.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				line.set_meta("points", stroke)
				holder.add_child(line)
			return holder
		"text":
			var label := Node2D.new()
			label.draw.connect(func() -> void:
				var size := int(element.get("size", 14))
				var tracking := float(element.get("tracking", 2.0))
				var face := str(element.get("face", UiStyle.DISPLAY))
				var width := UiStyle.text_width(str(element.text), size, face, tracking)
				UiStyle.draw_text(label, Vector2(-width / 2.0, size * 0.35), str(element.text), size,
					Color(str(element.get("color", "#3a2414"))), -1.0, HORIZONTAL_ALIGNMENT_LEFT, face, tracking))
			return label
		"clip":
			return _build_clip(element)
		"ring":
			var ring := Node2D.new()
			ring.material = CanvasItemMaterial.new()
			(ring.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			ring.draw.connect(func() -> void:
				var radius := float(element.get("radius", 120.0)) * float(ring.get_meta("open", 0.0))
				var ink := Color(str(element.get("color", "#ffffff")))
				# Flat on the ground unless told to stand up.
				ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, float(element.get("squash", 0.32))))
				for band in 3:
					ring.draw_arc(Vector2.ZERO, maxf(0.5, radius - band * 5.0), 0.0, TAU, 72, Color(ink, 0.8 - band * 0.27), 3.0 - band * 0.6, true))
			return ring
		"shadow":
			var shade := Sprite2D.new()
			shade.texture = _radial(Color(str(element.get("color", "#000000"))))
			shade.scale = Vector2(float(element.get("radius", 30.0)) / 32.0 * 1.6, float(element.get("radius", 30.0)) / 32.0)
			return shade
	return null


func _build_clip(element: Dictionary) -> Sprite2D:
	## A fighter from the battle cast, playing its own clips: `states` run in
	## order and the last one repeats. `at` is where the feet are.
	var sheet := "res://assets/battle/cast/" + str(element.sheet)
	if not ResourceLoader.exists(sheet + ".png") or not FileAccess.file_exists(sheet + ".json"):
		return null
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sheet + ".json"))
	var sprite := Sprite2D.new()
	sprite.texture = load(sheet + ".png")
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.centered = false
	var flip := bool(element.get("flip", false))
	var anchor := Vector2(info.anchor[0], info.anchor[1])
	sprite.flip_h = flip
	sprite.offset = -Vector2(float(info.frame_width) - anchor.x if flip else anchor.x, anchor.y)
	sprite.scale = Vector2.ONE * float(element.get("scale", 1.0))
	sprite.set_meta("info", info)
	return sprite


func _pose_clip(sprite: Sprite2D, element: Dictionary, since: float) -> void:
	var info: Dictionary = sprite.get_meta("info")
	var states: Array = element.get("states", ["idle"])
	var left := maxf(0.0, since) * float(element.get("speed", 1.0))
	var frame := 0
	for i in states.size():
		var state: Dictionary = info.states[str(states[i])]
		var count := int(state.count)
		var length := count / float(state.fps)
		var last := i == states.size() - 1
		if left < length or last:
			var step := int(left * float(state.fps))
			frame = int(state.start) + (step % count if last and not bool(element.get("hold_last", false)) else mini(step, count - 1))
			break
		left -= length
	var cell := Vector2(info.frame_width, info.frame_height)
	var columns := int(info.columns)
	sprite.region_rect = Rect2(Vector2(frame % columns, frame / columns) * cell, cell)
	# Out of the dark: the figure starts as a shape and takes its colours.
	var dark := Color(str(element.get("silhouette", "#ffffff")))
	sprite.self_modulate = dark.lerp(Color(str(element.get("tint", "#ffffff"))), smoothstep(0.0, 1.0, since / maxf(0.01, float(element.get("reveal", 0.01)))))


func _update_element(node: Node2D, element: Dictionary, local: float) -> void:
	var t0 := float(element.get("start", 0.0))
	var t1 := float(element.get("end", 9999.0))
	var u := clampf((local - t0) / maxf(0.01, t1 - t0), 0.0, 1.0)
	var active := local >= t0 and local <= t1 + float(element.get("linger", 0.0))
	node.visible = active or bool(element.get("persist", false)) and local > t0
	var from: Array = element.get("at", element.get("from", [0, 0]))
	var to: Array = element.get("to", from)
	# `by` ends the move before the element does; `ease` shapes it.
	var gone := clampf((local - t0) / maxf(0.01, float(element.get("by", t1)) - t0), 0.0, 1.0)
	match str(element.get("ease", "linear")):
		"out": gone = 1.0 - pow(1.0 - gone, 3.0)
		"in": gone = gone * gone * gone
		"in_out": gone = smoothstep(0.0, 1.0, gone)
	node.set_meta("travelled", gone)
	node.position = Vector2(lerpf(from[0], to[0], gone), lerpf(from[1], to[1], gone))
	if element.has("bob"):
		# [height, times a second]: a host's tread, a great beast's breath.
		node.position.y -= absf(sin(local * PI * float(element.bob[1]))) * float(element.bob[0])
	var fade := float(element.get("fade", 0.4))
	var alpha := smoothstep(t0, t0 + fade, local) * (1.0 - smoothstep(t1 - fade, t1, local)) if fade > 0.0 else 1.0
	if bool(element.get("persist", false)) and local > t1:
		alpha = 1.0
	alpha *= float(element.get("alpha", 1.0))
	match str(element.type):
		"sprite":
			var frames := int(element.get("frames", 1))
			if frames > 1:
				var sprite := node as Sprite2D
				var frame := int(local * float(element.get("fps", 8.0))) % frames
				var w := sprite.texture.get_width() / frames
				sprite.region_rect = Rect2(frame * w, 0, w, sprite.texture.get_height())
		"clip":
			_pose_clip(node as Sprite2D, element, local - t0)
		"ring":
			node.set_meta("open", 1.0 - pow(1.0 - u, 2.4))
			node.queue_redraw()
		"dissolve":
			# Hold whole until `dissolve_at`, then break apart into light.
			# `gather_by` runs it backwards first: light takes the form's shape,
			# and the form then comes up through the light.
			var gathers := element.has("gather_by")
			var at := float(element.get("dissolve_at", t1 if gathers else t0))
			var progress := clampf((local - at) / maxf(0.01, t1 - at), 0.0, 1.0)
			var material: ShaderMaterial = (node as Sprite2D).material
			var gathered := 1.0
			if gathers and local < at:
				gathered = smoothstep(0.0, 1.0, (local - t0) / maxf(0.01, float(element.gather_by) - t0))
				progress = 1.0 - gathered
				material.set_shader_parameter("light", 1.0 - smoothstep(0.35, 1.0, gathered))
			material.set_shader_parameter("soft", 0.9 if gathered < 1.0 else 0.0)
			material.set_shader_parameter("progress", progress)
			for child in node.get_children():
				if child is CPUParticles2D:
					child.emitting = active and (gathered < 0.8 if child.has_meta("gathers") else local >= at)
		"banner", "mist":
			((node as Sprite2D).material as ShaderMaterial).set_shader_parameter("clock", local + float(element.get("phase", 0.0)))
		"motes":
			for child in node.get_children():
				if child is CPUParticles2D:
					child.emitting = active
		"glow":
			var pulse := float(element.get("pulse", 0.0))
			var flicker := 1.0 + pulse * sin(local * TAU * float(element.get("rate", 0.5)))
			node.scale = Vector2.ONE * float(element.get("radius", 24.0)) / 32.0 * lerpf(float(element.get("grow_from", 1.0)), 1.0, u) * flicker
			node.scale.y *= float(element.get("stretch", 1.0))   # a tall light, for a tall thing lit from within
		"strokes", "crack":
			# Paths draw in one after another, each over its own share of the window.
			var paths := node.get_children()
			var per := 1.0 / maxf(1.0, paths.size())
			for i in paths.size():
				var line := paths[i] as Line2D
				var points: Array = line.get_meta("points")
				var part := clampf((u - i * per) / per, 0.0, 1.0) if not bool(element.get("together", false)) else u
				line.clear_points()
				var reach := part * (points.size() - 1)
				for p in points.size():
					if p > reach + 1.0:
						break
					var point := Vector2(points[p][0], points[p][1])
					if p > reach and p > 0:
						var prev := Vector2(points[p - 1][0], points[p - 1][1])
						point = prev.lerp(point, reach - floorf(reach))
					line.add_point(point - node.position)
		"text":
			node.queue_redraw()
	node.modulate.a = alpha


func _particles(element: Dictionary, area: Vector2) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = int(element.get("amount", 40))
	p.lifetime = float(element.get("lifetime", 4.0))
	p.preprocess = p.lifetime if element.type == "motes" else 0.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = area * 0.5 * float(element.get("spread", 1.0))
	if element.type == "motes":
		p.position = area * 0.5
	p.direction = Vector2(float(element.get("drift", 0.15)), -1.0)
	p.spread = 25.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = float(element.get("speed", 6.0)) * 0.5
	p.initial_velocity_max = float(element.get("speed", 6.0))
	p.scale_amount_min = float(element.get("mote", 1.5)) * 0.6
	p.scale_amount_max = float(element.get("mote", 1.5))
	var colour := Color(str(element.get("color", "#ffe6a8")))
	var ramp := Gradient.new()
	ramp.set_color(0, Color(colour, 0.0))
	ramp.add_point(0.2, colour)
	ramp.set_color(ramp.get_point_count() - 1, Color(colour, 0.0))
	p.color_ramp = ramp
	p.material = CanvasItemMaterial.new()
	(p.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.emitting = false
	return p


func _edge_shade() -> Texture2D:
	## The picture darkens towards its corners (timeline "vignette", 0 to 1).
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0))
	gradient.add_point(0.55, Color(0, 0, 0, 0))
	gradient.add_point(0.8, Color(0, 0, 0, 0.35))
	gradient.set_color(gradient.get_point_count() - 1, Color(0, 0, 0, 0.9))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.06, 1.06)
	texture.width = 160
	texture.height = 90
	return texture


func _radial(colour: Color) -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(colour, colour.a))
	gradient.set_color(1, Color(colour, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


# ── Overlay: letterbox, narration, title, pulses, skip hint ─────────────

func _draw_overlay() -> void:
	var canvas := _overlay
	var t := time
	canvas.draw_texture_rect(_vignette, Rect2(Vector2.ZERO, VIEW), false, Color(1, 1, 1, float(timeline.get("vignette", 0.6))))
	if _pulse_alpha > 0.0:
		canvas.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.55, 0.62, 0.8, _pulse_alpha * 0.25))
	for flash in timeline.get("flashes", []):
		# A burst of one colour over everything, scaled by the impact setting.
		var dt := t - float(flash.at)
		var length := float(flash.get("length", 0.7))
		if dt >= -0.08 and dt < length:
			var burst := clampf((dt + 0.08) / 0.08, 0.0, 1.0) * pow(1.0 - maxf(0.0, dt) / length, 2.0)
			canvas.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(Color(str(flash.get("color", "#ffffff"))), burst * float(flash.get("alpha", 0.8)) * ComfortSettings.impact()))
	for block in timeline.get("fades", []):
		var a := _window_alpha(t, block)
		if a > 0.0:
			canvas.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0, 0, 0, a))
	canvas.draw_rect(Rect2(0, 0, VIEW.x, BAR), Color.BLACK)
	canvas.draw_rect(Rect2(0, VIEW.y - BAR, VIEW.x, BAR), Color.BLACK)
	for line in timeline.get("narration", []):
		var a := _window_alpha(t, line)
		if a <= 0.0:
			continue
		# A soft shade under the words, so they read over a bright picture.
		for step in 10:
			canvas.draw_rect(Rect2(0, VIEW.y - BAR - 3.0 * (10 - step), VIEW.x, 3.0), Color(0, 0, 0, a * 0.06 * (step + 1)))
		var rows: Array = str(line.text).split("\n")
		var aside := float(line.get("x", 0.0))   # clear of a figure that fills one side
		var y := VIEW.y - BAR - 3.0 - (rows.size() - 1) * 8.0
		for row in rows:
			UiStyle.draw_text(canvas, Vector2(1 + aside, y + 0.6), row, 7, Color(0, 0, 0, 0.8 * a), VIEW.x, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SERIF)
			UiStyle.draw_text(canvas, Vector2(aside, y), row, 7, Color(0.93, 0.9, 0.82, a), VIEW.x, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SERIF)
			y += 8.0
	for title in timeline.get("titles", []):
		var a := _window_alpha(t, title)
		if a <= 0.0:
			continue
		if title.has("crest"):
			# The game's mark, `crest` pixels in radius, in place of words.
			UiStyle.draw_crest(canvas, Vector2(VIEW.x / 2.0 + float(title.get("x", 0.0)), float(title.y)), float(title.crest),
				Color(str(title.get("color", "#e0bd6f")), a))
			continue
		var size := int(title.get("size", 14))
		var tracking := float(title.get("tracking", 4.0))
		UiStyle.draw_text(canvas, Vector2(float(title.get("x", 0.0)), float(title.y)), str(title.text), size,
			Color(str(title.get("color", "#e9dcb8")), a), VIEW.x, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.DISPLAY, tracking)
	if _hint_left > 0.0:
		var a := minf(1.0, _hint_left / 0.5)
		var hint := "Hold %s to skip  ·  %s skip now" % [InputDevice.cap("interact"), InputDevice.cap("cancel")]
		UiStyle.draw_text(canvas, Vector2(0, VIEW.y - 5.0), hint, 5, Color(0.75, 0.72, 0.66, a * 0.85), VIEW.x - 6.0, HORIZONTAL_ALIGNMENT_RIGHT)
		if _hold > 0.0:
			canvas.draw_rect(Rect2(VIEW.x - 66.0, VIEW.y - 3.0, 60.0 * clampf(_hold / SKIP_HOLD, 0.0, 1.0), 0.8), Color(0.9, 0.82, 0.6, a))


static func _window_alpha(t: float, block: Dictionary) -> float:
	var start := float(block.start)
	var end := float(block.end)
	var fade := float(block.get("fade", 0.5))
	if t < start or t > end:
		return 0.0
	return minf(smoothstep(start, start + fade, t), 1.0 - smoothstep(end - fade, end, t)) * float(block.get("alpha", 1.0))


# ── Audio cues ───────────────────────────────────────────────────────────

func _fire_cues(t: float) -> void:
	var cues: Array = timeline.get("cues", [])
	for i in cues.size():
		if not _cues_fired.has(i) and t >= float(cues[i].at):
			_cues_fired[i] = true
			_play_cue(cues[i])


func _play_cue(cue: Dictionary) -> void:
	match str(cue.kind):
		"music":
			AudioRouter.play_music(str(cue.id), float(cue.get("fade", 1.5)))
		"music_stop":
			AudioRouter.stop_music(float(cue.get("fade", 1.0)))
		"voice":
			AudioRouter.play_voice(str(cue.id), NARRATION_VOLUME_DB)
		_:
			AudioRouter.play_sfx(str(cue.kind), str(cue.id), float(cue.get("volume_db", 0.0)))
