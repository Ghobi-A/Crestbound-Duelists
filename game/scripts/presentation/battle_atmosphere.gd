class_name BattleAtmosphere
extends Node
## Battle lighting and grading: the location's key light on the floor and
## the fighters, then the same screen grade the overworld uses for that
## place. Presentation only; it never reads or changes battle state.
## Gated by GraphicsSettings like PaintedAtmosphere:
##   Low    — none (soft contact shadows are drawn by DuelistSprite anyway)
##   Medium — floor key/shade, fighter key light, colour grade and vignette
##   High   — Medium plus the grade's restrained highlight bloom

const SHADE := preload("res://scripts/presentation/battle_shade.gdshader")
const KEY := preload("res://scripts/presentation/battle_key.gdshader")
# Floor layers sit above the backdrop and props (z -20/-19) and the
# Rejected's distortion (-18/-17), below the framing shade (-10) and every
# combatant (z = home y).
const FLOOR_Z := -16
# Oversized so a shake or push-in never reveals an unlit edge.
const PAD := 12.0

# One look per kind of place. Key light is upper-left everywhere (art
# bible); its colour follows the place's palette rules: warm sun outdoors,
# cold moon-blue in the Hollow Court, candle warmth in Civara's halls. "dusk"
# and "night" are for encounters that name their own picture and light.
const MOODS := {
	"outdoor": {"key": Color(1.0, 0.88, 0.64), "shade": Color(0.70, 0.76, 0.92),
		"floor_shade": 0.42, "pool": 0.075, "fighter_key": 0.58, "fighter_shade": Color(0.66, 0.7, 0.9), "grade": 1.0},
	"court": {"key": Color(0.70, 0.80, 1.0), "shade": Color(0.62, 0.66, 0.86),
		"floor_shade": 0.2, "pool": 0.06, "fighter_key": 0.5, "fighter_shade": Color(0.74, 0.76, 0.92), "grade": 0.68},
	"interior": {"key": Color(1.0, 0.80, 0.55), "shade": Color(0.74, 0.74, 0.90),
		"floor_shade": 0.28, "pool": 0.07, "fighter_key": 0.5, "fighter_shade": Color(0.72, 0.72, 0.9), "grade": 0.85},
	"dusk": {"key": Color(1.0, 0.78, 0.56), "shade": Color(0.66, 0.68, 0.90),
		"floor_shade": 0.26, "pool": 0.06, "fighter_key": 0.5, "fighter_shade": Color(0.62, 0.64, 0.88), "grade": 0.8},
	"night": {"key": Color(0.72, 0.80, 1.0), "shade": Color(0.60, 0.62, 0.84),
		"floor_shade": 0.2, "pool": 0.07, "fighter_key": 0.5, "fighter_shade": Color(0.66, 0.68, 0.92), "grade": 0.8},
}

var mood := "outdoor"
var arena: Hd2dArena          # lit by blows too, in the HD-2D view
var _key: ShaderMaterial
var _flash_tween: Tween


static func mood_for(location: String) -> String:
	if location == "hollow_court" or location.begins_with("court_"):
		return "court"
	var place := WorldCatalog.location(location)
	return "interior" if bool(place.get("interior", false)) else "outdoor"


func build(stage: Node2D, location: String, light: String) -> void:
	mood = light
	if not GraphicsSettings.lighting():
		return
	var look: Dictionary = MOODS[mood]
	var shade := ShaderMaterial.new()
	shade.shader = SHADE
	shade.set_shader_parameter("shade", look.shade)
	shade.set_shader_parameter("strength", look.floor_shade)
	stage.add_child(_floor_rect(shade, FLOOR_Z))
	_key = ShaderMaterial.new()
	_key.shader = KEY
	_key.set_shader_parameter("key_color", look.key)
	_key.set_shader_parameter("strength", look.pool)
	stage.add_child(_floor_rect(_key, FLOOR_Z + 1))
	# Graded under the HUD (layer 5) so the interface keeps its own colours.
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	var grade := ColorRect.new()
	grade.size = PresentationLayout.CANVAS
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.material = PaintedAtmosphere.grade_material(mood, GameState.location_id)
	grade.material.set_shader_parameter("amount", look.grade)
	layer.add_child(grade)


func flash(at: Vector2, colour: Color, strength: float, seconds: float) -> void:
	## Reactive light: a significant blow or awakening briefly lights the
	## floor around `at` (stage coordinates) in its own colour. Not awaited
	## by anything, so it never changes combat timing.
	strength *= ComfortSettings.impact()
	if arena != null:
		arena.flash(at, colour, strength, seconds)
	if _key == null or strength <= 0.0:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var span := PresentationLayout.CANVAS + Vector2.ONE * PAD * 2.0
	_key.set_shader_parameter("flash_uv", (at + Vector2.ONE * PAD) / span)
	_key.set_shader_parameter("flash_color", colour)
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash, 0.0, strength, 0.05).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_method(_set_flash, strength, 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _set_flash(value: float) -> void:
	_key.set_shader_parameter("flash", value)


func light_fighter(sprite: DuelistSprite) -> void:
	if not GraphicsSettings.lighting():
		return
	var look: Dictionary = MOODS[mood]
	sprite.set_key_light(look.key, look.fighter_key, look.fighter_shade)


static func _floor_rect(material: ShaderMaterial, z: int) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = -Vector2.ONE * PAD
	rect.size = PresentationLayout.CANVAS + Vector2.ONE * PAD * 2.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	rect.z_index = z
	return rect
