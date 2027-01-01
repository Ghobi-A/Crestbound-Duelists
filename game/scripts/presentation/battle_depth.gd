class_name BattleDepth
extends Node
## Environmental depth for battle staging: background depth of field and
## haze over the painted plate, foreground occluders and ambient particles,
## with parallax on the layers that are really separate (foreground nearer
## than the fighters, motes in the air behind them). Presentation only; it follows the camera the
## presentation already drives (the framing node's push-ins and the
## stage's shake) and never touches battle state. Gated by GraphicsSettings:
##   Low    — none
##   Medium — haze, foreground, light particles, parallax
##   High   — Medium with depth of field and the full particle count

const DEPTH := preload("res://scripts/presentation/battle_depth.gdshader")
const HAZE := preload("res://scripts/presentation/battle_haze.gdshader")
const PAINTED := "res://assets/environment/painted/"
const DEPTH_Z := -18       # over the backdrop (-20) and props (-19), under the floor light (-16)
const PARTICLES_Z := -14   # behind every combatant (z = home y)
const FOREGROUND_Z := 160  # in front of the fighting plane, still under the HUD layers
const AIR_PARALLAX := 0.8   # motes behind the fighters move less than the camera
const NEAR_PARALLAX := 1.35 # foreground occluders move more

# Per kind of place (see BattleAtmosphere.mood_for). far_y/near_y bound
# the blend from the far band to the fighting floor, in logical y, read
# from each plate's own horizon.
const LOOKS := {
	"outdoor": {"far_y": 30.0, "near_y": 60.0, "blur": 0.9, "haze": Color(0.80, 0.87, 0.93), "haze_strength": 0.12,
		"motes": Color(1.0, 0.92, 0.62, 0.55), "motes_drift": Vector2(2.5, -1.2), "foreground": "leaves"},
	"court": {"far_y": 52.0, "near_y": 100.0, "blur": 0.5, "haze": Color(0.50, 0.58, 0.78), "haze_strength": 0.045,
		"motes": Color(0.74, 0.82, 1.0, 0.42), "motes_drift": Vector2(0.6, 1.4), "spectral": Color(0.72, 0.52, 1.0, 0.6),
		"foreground": ""},
	"interior": {"far_y": 52.0, "near_y": 96.0, "blur": 0.6, "haze": Color(0.62, 0.58, 0.66), "haze_strength": 0.08,
		"motes": Color(1.0, 0.88, 0.7, 0.35), "motes_drift": Vector2(1.0, 0.8), "foreground": ""},
	"dusk": {"far_y": 40.0, "near_y": 80.0, "blur": 0.5, "haze": Color(0.52, 0.60, 0.78), "haze_strength": 0.06,
		"motes": Color(0.86, 0.80, 0.72, 0.35), "motes_drift": Vector2(2.5, -0.6), "foreground": ""},
	"night": {"far_y": 40.0, "near_y": 84.0, "blur": 0.5, "haze": Color(0.46, 0.48, 0.70), "haze_strength": 0.08,
		"motes": Color(0.70, 0.76, 1.0, 0.35), "motes_drift": Vector2(0.4, -0.5), "foreground": ""},
}

var stage: Node2D
var _framing: Node2D
var _depth: ShaderMaterial
var _foreground: Node2D
var _air: Node2D            # ambient motes, behind the fighting plane
var _look: Dictionary


func build(stage_: Node2D, mood: String, flat := true) -> void:
	## `flat`: the backdrop is a picture; the HD-2D stage has depth of its own.
	stage = stage_
	_framing = stage.get_parent() as Node2D
	if not GraphicsSettings.lighting():
		set_process(false)
		return
	_look = LOOKS[mood]
	if flat:
		_build_depth()
	_build_particles()
	_build_foreground(str(_look.foreground))


func _build_depth() -> void:
	_depth = ShaderMaterial.new()
	_depth.shader = DEPTH if GraphicsSettings.depth_of_field() else HAZE
	_depth.set_shader_parameter("pad", BattleAtmosphere.PAD)
	_depth.set_shader_parameter("canvas", PresentationLayout.CANVAS)
	_depth.set_shader_parameter("far_y", _look.far_y)
	_depth.set_shader_parameter("near_y", _look.near_y)
	if GraphicsSettings.depth_of_field():
		_depth.set_shader_parameter("blur_lod", _look.blur)
	_depth.set_shader_parameter("haze", _look.haze)
	_depth.set_shader_parameter("haze_strength", _look.haze_strength)
	var rect := ColorRect.new()
	rect.position = -Vector2.ONE * BattleAtmosphere.PAD
	rect.size = PresentationLayout.CANVAS + Vector2.ONE * BattleAtmosphere.PAD * 2.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _depth
	rect.z_index = DEPTH_Z
	stage.add_child(rect)


func _process(_delta: float) -> void:
	if _framing == null:
		return
	# Screen transform of the stage: q = zoom * p + offset (logical px).
	var zoom := _framing.scale.x
	var offset := _framing.position + stage.position * zoom
	_follow(_foreground, NEAR_PARALLAX, zoom, offset)
	_follow(_air, AIR_PARALLAX, zoom, offset)


static func _follow(layer: Node2D, depth: float, zoom: float, offset: Vector2) -> void:
	## Places a stage child so it is drawn as if under zoom^depth and
	## depth * offset: depth > 1 is nearer the camera, < 1 farther. At rest
	## (zoom 1, no offset) this is the identity.
	if layer == null:
		return
	var layer_zoom := pow(zoom, depth)
	layer.scale = Vector2.ONE * layer_zoom / zoom
	layer.position = (offset * depth - offset) / zoom


func _build_particles() -> void:
	var full := GraphicsSettings.bloom()   # High keeps the full count
	var dot := _soft_dot()
	_air = Node2D.new()
	_air.z_index = PARTICLES_Z
	stage.add_child(_air)
	_air.add_child(_motes(dot, _look.motes, _look.motes_drift, 26 if full else 13, Rect2(-10, 8, 340, 120)))
	if _look.has("spectral"):
		# Faint Riven motes rising off the Court floor toward the dormant node.
		_air.add_child(_motes(dot, _look.spectral, Vector2(0.0, -3.2), 8 if full else 4, Rect2(40, 96, 240, 34)))
	if str(_look.foreground) == "leaves":
		_air.add_child(_leaves(4 if full else 2))


func _motes(texture: Texture2D, colour: Color, drift: Vector2, amount: int, area: Rect2) -> CPUParticles2D:
	var motes := CPUParticles2D.new()
	motes.texture = texture
	motes.amount = amount
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.position = area.get_center()
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = area.size * 0.5
	motes.direction = drift.normalized() if drift != Vector2.ZERO else Vector2.UP
	motes.spread = 35.0
	motes.gravity = Vector2.ZERO
	motes.initial_velocity_min = drift.length() * 0.6
	motes.initial_velocity_max = drift.length() * 1.4
	motes.scale_amount_min = 0.05
	motes.scale_amount_max = 0.11
	motes.color = colour
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color.WHITE)
	fade.add_point(0.75, Color.WHITE)
	motes.color_ramp = fade
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	motes.material = additive
	return motes


func _leaves(amount: int) -> CPUParticles2D:
	## A few leaves drifting down from the canopy, behind the fighters.
	var leaves := CPUParticles2D.new()
	leaves.texture = _leaf()
	leaves.amount = amount
	leaves.lifetime = 11.0
	leaves.preprocess = 11.0
	leaves.position = Vector2(160, -6)
	leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	leaves.emission_rect_extents = Vector2(170, 4)
	leaves.direction = Vector2(0.4, 1.0).normalized()
	leaves.spread = 20.0
	leaves.gravity = Vector2(1.5, 2.0)
	leaves.initial_velocity_min = 4.0
	leaves.initial_velocity_max = 8.0
	leaves.angular_velocity_min = -60.0
	leaves.angular_velocity_max = 60.0
	leaves.angle_min = 0.0
	leaves.angle_max = 360.0
	leaves.scale_amount_min = 0.7
	leaves.scale_amount_max = 1.0
	leaves.color = Color(0.42, 0.55, 0.26, 0.85)
	return leaves


func _build_foreground(kind: String) -> void:
	## Out-of-focus occluders at the frame's top corners, nearer the camera
	## than the fighters: they move more than the camera on push-ins and
	## shakes. Built from existing (pre-blurred) environment art, darkened;
	## they stay clear of the combat lane, which runs edge to edge in a 3v3,
	## so the Court gets none (edge pillars hid the outer fighters).
	if kind == "":
		return
	_foreground = Node2D.new()
	_foreground.z_index = FOREGROUND_Z
	stage.add_child(_foreground)
	if kind == "leaves":
		var leaves: Texture2D = load(PAINTED + "leaves_blur.png")
		_occluder(leaves, Vector2(-30, -34), 0.46, false, Color(0.30, 0.38, 0.26, 0.85))
		_occluder(leaves, Vector2(276, -40), 0.44, true, Color(0.30, 0.38, 0.26, 0.8))


func _occluder(texture: Texture2D, at: Vector2, scale: float, flip: bool, tint: Color) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	sprite.scale = Vector2.ONE * scale
	sprite.flip_h = flip
	sprite.modulate = tint
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_foreground.add_child(sprite)


static func _soft_dot() -> Texture2D:
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 32
	texture.height = 32
	return texture


static func _leaf() -> Texture2D:
	var image := Image.create(5, 3, false, Image.FORMAT_RGBA8)
	for x in 5:
		for y in 3:
			var inside := absf(x - 2.0) / 2.6 + absf(y - 1.0) / 1.4 <= 1.0
			image.set_pixel(x, y, Color(1, 1, 1, 1.0 if inside else 0.0))
	return ImageTexture.create_from_image(image)
