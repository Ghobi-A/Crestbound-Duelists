class_name Hd2dAir
extends Node3D
## Sun, sky, lamps and what floats between them: the light of an HD-2D
## scene, whether a map or a battle (tables in Hd2d).

var light: Dictionary = {}
var _sun := DirectionalLight3D.new()
var _sky := Environment.new()
var _lamps: Array[OmniLight3D] = []
var _motes: CPUParticles3D
var _clock := 0.0


func _init() -> void:
	_sun.shadow_enabled = true
	_sun.shadow_opacity = 0.92
	_sun.shadow_bias = 0.07
	_sun.shadow_normal_bias = 1.6
	_sun.shadow_blur = 1.4
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 58.0
	add_child(_sun)
	_sky.background_mode = Environment.BG_COLOR
	_sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_sky.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var sky := WorldEnvironment.new()
	sky.environment = _sky
	add_child(sky)


static func open(window: Viewport) -> void:
	## What the window needs while a 3D scene is behind the interface.
	window.msaa_3d = Hd2d.MSAA[GraphicsSettings.preset()]
	RenderingServer.directional_shadow_atlas_set_size(4096 if GraphicsSettings.bloom() else 2048, true)


func set_light(now: Dictionary) -> void:
	light = now.duplicate()
	_sun.look_at_from_position(Vector3.ZERO, now.sun, Vector3.UP)
	_sun.light_color = now.colour
	_sun.light_energy = float(now.power)
	_sky.background_color = now.haze
	_sky.ambient_light_color = now.sky
	_sky.ambient_light_energy = float(now.fill)


func lamp(at: Vector3, colour: Color, reach: float, power: float) -> OmniLight3D:
	var lit := OmniLight3D.new()
	lit.position = at
	lit.light_color = colour
	lit.omni_range = reach
	lit.omni_attenuation = 1.2
	lit.set_meta("power", power)
	add_child(lit)
	_lamps.append(lit)
	return lit


func _process(delta: float) -> void:
	_clock += delta
	for i in _lamps.size():
		var flicker := 0.88 + 0.08 * sin(_clock * 7.3 + i * 2.1) + 0.04 * sin(_clock * 17.0 + i)
		_lamps[i].light_energy = float(_lamps[i].get_meta("power")) * float(light.get("lamps", 1.0)) * flicker


func stir(colour: Color, spread: Vector3) -> void:
	## Dust in the light.
	if not GraphicsSettings.lighting():
		return
	_motes = dots(60 if GraphicsSettings.bloom() else 28, 0.09, 9.0)
	_motes.emission_box_extents = spread
	_motes.direction = Vector3(1, 0.3, 0.2)
	_motes.spread = 60.0
	_motes.initial_velocity_min = 0.1
	_motes.initial_velocity_max = 0.45
	_motes.color = colour
	add_child(_motes)


func carry(at: Vector3) -> void:
	if _motes != null:
		_motes.position = at


static func dots(amount: int, size: float, life: float) -> CPUParticles3D:
	## Soft glowing specks that fade in and out.
	var dot := QuadMesh.new()
	dot.size = Vector2(size, size)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = BattleDepth._soft_dot()
	dot.material = look
	var specks := CPUParticles3D.new()
	specks.mesh = dot
	specks.amount = amount
	specks.lifetime = life
	specks.preprocess = life
	specks.local_coords = false
	specks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	specks.gravity = Vector3.ZERO
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color.WHITE)
	fade.add_point(0.7, Color.WHITE)
	specks.color_ramp = fade
	specks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return specks
