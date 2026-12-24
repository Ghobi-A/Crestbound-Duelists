extends Node2D
class_name PaintedAtmosphere
## Sun lighting and grading for painted locations.
## Presentation only. Layers, cheapest first, gated by GraphicsSettings:
##   Low    — none (painted terrain and props only)
##   Medium — canopy shade, sun shafts, colour grade and vignette
##   High   — Medium plus a restrained highlight bloom

const DIRECTORY := "res://assets/environment/painted/"
const PASSES := [preload("res://scripts/overworld/painted_shade.gdshader"), preload("res://scripts/overworld/painted_sun.gdshader")]
const GRADE := preload("res://scripts/presentation/screen_grade.gdshader")
const FOUNTAIN := preload("res://scripts/overworld/fountain_shimmer.gdshader")
# Where the lit parts of authored props sit relative to the prop's tile
# origin (measured from the source art): each lamp's lantern and its light,
# and each fountain's basin (corner and size) and spout column.
const LANTERNS := {
	"lamp": [Vector2(11.8, -5.7), Color(1.0, 0.78, 0.42), 0.32],
	"crest_lamp": [Vector2(16.4, -20.6), Color(0.42, 0.74, 1.0), 0.40],
}
const BASINS := {
	"spring": [Rect2(Vector2(-16.5, -14.0), Vector2(50, 18)), Rect2(Vector2(6.5, -39.0), Vector2(3, 24))],
	"fountain": [Rect2(Vector2(-20.5, -21.0), Vector2(57, 22)), Rect2()],
}
const TILE := 16
var location_id := ""
var interior := false   # rooms bring their own light
var cold := false       # the Hollow Court's grade instead of candlelight
var map_tiles := Vector2.ONE
var props: Array = []
## The hour outdoors, from the story: the survey goes down at dusk, and
## Greymere wakes to "grey morning light". In Civara evening comes after the
## classification; the Trial's last bout is fought in low gold sun, the night
## before the Crossing is lamplight, and its gate opens at dawn. Other stages
## are plain day.
const HOURS := {
	"cordon": {"warm": Color(1.10, 0.96, 0.78), "cool": Color(0.88, 0.84, 0.98), "vignette": 0.16, "sun": 0.62, "halo": 1.35},
	"incident": {"warm": Color(0.86, 0.70, 0.74), "cool": Color(0.50, 0.54, 0.86), "vignette": 0.30, "sun": 0.10, "halo": 2.6},
	"aftermath": {"warm": Color(0.93, 0.95, 0.97), "cool": Color(0.78, 0.86, 0.98), "vignette": 0.16, "sun": 0.12, "halo": 0.8},
	"complete": {"warm": Color(1.02, 0.88, 0.76), "cool": Color(0.72, 0.72, 0.96), "vignette": 0.20, "sun": 0.34, "halo": 1.9},
	"duel": {"warm": Color(1.16, 0.98, 0.76), "cool": Color(0.90, 0.85, 0.94), "vignette": 0.15, "sun": 0.70, "halo": 1.3},
	"lodge_night": {"warm": Color(0.74, 0.74, 0.90), "cool": Color(0.46, 0.54, 0.86), "vignette": 0.26, "sun": 0.04, "halo": 2.4},
	"crossing": {"warm": Color(1.00, 0.92, 0.92), "cool": Color(0.74, 0.82, 1.00), "vignette": 0.18, "sun": 0.16, "halo": 1.6},
}
const DAY := {"warm": Color(1.04, 1.01, 0.92), "cool": Color(0.86, 0.95, 1.06), "vignette": 0.12, "sun": 0.48, "halo": 1.0}
const HOUR_PLACES := ["greymere", "route_01", "civara_forecourt", "civara_forum", "trial_yard", "crossing_gate", "lower_civara"]
const HOUR_CHANGE := 2.5   # seconds for the light to turn after a story beat
var _hour := ""
var _grade: ShaderMaterial
var _sun: ShaderMaterial
var _halo_gain := 1.0
var _halos: Array[Sprite2D] = []
var _clock := 0.0


func _ready() -> void:
	if not GraphicsSettings.lighting():
		return
	if interior:
		_build_grade()
		return
	var fields: Texture2D = load(DIRECTORY + "fields_%s.png" % location_id)
	for i in PASSES.size():
		var pass_node := Node2D.new()
		pass_node.z_index = 30 + i
		var shader := ShaderMaterial.new()
		shader.shader = PASSES[i]
		shader.set_shader_parameter("fields", fields)
		shader.set_shader_parameter("noise_tex", load(DIRECTORY + "noise.png"))
		shader.set_shader_parameter("map_tiles", map_tiles)
		if i == 1:
			shader.set_shader_parameter("strength", hour_look(location_id).sun)
			_sun = shader
		pass_node.material = shader
		pass_node.draw.connect(func(): pass_node.draw_rect(Rect2(Vector2.ZERO, map_tiles * TILE), Color.WHITE))
		add_child(pass_node)
	_build_prop_lights()
	_build_grade()
	_hour = hour()
	_halo_gain = hour_look(location_id).halo


static func hour() -> String:
	## Morning comes with the Choir's fall, a conversation before the story
	## stage itself moves on to the aftermath.
	if GameState.story_stage == "incident" and GameState.has_flag("court_sealed_choir_won"):
		return "aftermath"
	return GameState.story_stage


static func hour_look(place: String) -> Dictionary:
	if GameState.mode != "story" or not HOUR_PLACES.has(place):
		return DAY
	return HOURS.get(hour(), DAY)


func _turn_hour() -> void:
	## A story beat moved the clock while Kai stands here: let the light turn.
	_hour = hour()
	if _grade == null:
		return
	var look := hour_look(location_id)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for key in ["warm", "cool", "vignette"]:
		tween.tween_property(_grade, "shader_parameter/" + key, look[key], HOUR_CHANGE)
	if _sun != null:
		tween.tween_property(_sun, "shader_parameter/strength", look.sun, HOUR_CHANGE)
	tween.tween_property(self, "_halo_gain", look.halo, HOUR_CHANGE)


func _build_prop_lights() -> void:
	## Halos on lanterns and moving light on fountain basins.
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for item in props:
		var asset := str(item.asset)
		if not WorldCatalog.present(item):
			continue
		var origin := Vector2(WorldCatalog.tile(item.tile) * TILE)
		if LANTERNS.has(asset):
			var lantern: Array = LANTERNS[asset]
			var sprite := Sprite2D.new()
			sprite.texture = _halo(lantern[1])
			sprite.material = additive
			sprite.position = origin + lantern[0]
			sprite.scale = Vector2.ONE * float(lantern[2])
			sprite.z_index = 32
			add_child(sprite)
			_halos.append(sprite)
		elif BASINS.has(asset):
			var basin: Array = BASINS[asset]
			var glow := _halo(Color(1.0, 0.78, 0.42))
			var shimmer := Node2D.new()
			var shader := ShaderMaterial.new()
			shader.shader = FOUNTAIN
			shader.set_shader_parameter("noise_tex", load(DIRECTORY + "noise.png"))
			shimmer.material = shader
			shimmer.position = origin
			shimmer.z_index = 32
			shimmer.draw.connect(func():
				shimmer.draw_texture_rect(glow, basin[0], false)
				if basin[1].has_area():
					shimmer.draw_rect(basin[1], Color(1, 1, 1, 0.12)))
			add_child(shimmer)


static func _halo(light: Color) -> GradientTexture2D:
	## A lantern's glow: its own colour near the flame, deeper at the edge.
	var halo := GradientTexture2D.new()
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1.0, 0.5)
	halo.width = 64
	halo.height = 64
	var ramp := Gradient.new()
	ramp.set_color(0, Color(light, 0.23))
	ramp.set_color(1, Color(light.r, light.g * 0.77, light.b * 0.6 if light.r > light.b else light.b, 0.0))
	ramp.add_point(0.35, Color(light.r, light.g * 0.92, light.b * 0.86 if light.r > light.b else light.b, 0.07))
	halo.gradient = ramp
	return halo


func _build_grade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var rect := ColorRect.new()
	rect.size = PresentationLayout.CANVAS
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = grade_material("court" if interior and cold else ("interior" if interior else "outdoor"), location_id)
	if not interior:
		_grade = rect.material
	layer.add_child(rect)


static func grade_material(mood: String, place := "") -> ShaderMaterial:
	## The screen grade for one mood; shared with battle staging so a place
	## is graded the same whether the party walks it or fights in it.
	var shader := ShaderMaterial.new()
	shader.shader = GRADE
	shader.set_shader_parameter("bloom_enabled", GraphicsSettings.bloom())
	if mood == "court":
		# The Hollow Court: cool stone with a soft vignette.
		shader.set_shader_parameter("warm", Color(1.0, 0.96, 0.9))
		shader.set_shader_parameter("cool", Color(0.72, 0.76, 1.05))
		shader.set_shader_parameter("vignette", 0.32)
	elif mood == "interior":
		# Candle-lit rooms: warm highlights with clear edges.
		shader.set_shader_parameter("warm", Color(1.04, 1.0, 0.91))
		shader.set_shader_parameter("cool", Color(0.84, 0.86, 1.0))
		shader.set_shader_parameter("vignette", 0.19)
	elif mood == "dusk":
		shader.set_shader_parameter("warm", Color(1.04, 0.90, 0.78))
		shader.set_shader_parameter("cool", Color(0.72, 0.76, 0.98))
		shader.set_shader_parameter("vignette", 0.24)
	elif mood == "night":
		shader.set_shader_parameter("warm", Color(0.90, 0.92, 1.0))
		shader.set_shader_parameter("cool", Color(0.68, 0.72, 1.02))
		shader.set_shader_parameter("vignette", 0.28)
	elif mood == "outdoor":
		var look := hour_look(place)
		for key in ["warm", "cool", "vignette"]:
			shader.set_shader_parameter(key, look[key])
	return shader


func _process(delta: float) -> void:
	_clock += delta
	if _hour != "" and _hour != hour():
		_turn_hour()
	for i in _halos.size():
		# Slow candle-like flicker, desynchronised per lantern.
		_halos[i].modulate.a = _halo_gain * (0.82 + 0.12 * sin(_clock * 2.3 + i * 1.9) + 0.06 * sin(_clock * 5.1 + i))
