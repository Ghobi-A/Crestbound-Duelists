class_name Hd2d
extends RefCounted
## The rules of the HD-2D view: where a place on the painted map stands in
## the 3D world, and what the light is like.
##
## The painted game stays the game: maps, movement, collision, story and
## battles run in 2D exactly as before. This view stands the same paintings
## up in a real 3D scene (perspective, sun and lamplight, cast shadows, depth
## of field) and follows what the 2D nodes do. One tile is one unit.
##
## The camera looks down at PITCH. Ground is stretched by GROUND and upright
## things by UPRIGHT, so that at the centre of the picture everything has the
## size and place it was painted with; perspective does the rest. Something
## painted `lift` pixels above the ground at map y belongs `lift` pixels
## nearer the viewer (place()), which is why a hill, a quay wall or a shelf
## can be raised without the painting ever coming apart.

const TILE := 16.0
const PITCH := deg_to_rad(39.0)
const FOV := 25.0                        # vertical; a long lens, like a model on a table
const VIEW_TILES := 180.0 / TILE         # the 2D game's view, top to bottom
const MSAA := {"high": Viewport.MSAA_4X, "medium": Viewport.MSAA_2X, "low": Viewport.MSAA_DISABLED}
const SHEET := preload("res://scripts/hd2d/hd2d_card.gdshader")
const SHAPES := "res://assets/environment/hd2d_props.json"

static var GROUND := 1.0 / sin(PITCH)
static var UPRIGHT := 1.0 / cos(PITCH)

## The hour outdoors (PaintedAtmosphere.hour()). `sun` is the way its light
## travels; `haze` is what distance fades to; `lamps` is how much lanterns
## and lit windows give.
const DAY := {"sun": Vector3(0.55, -0.95, -0.62), "colour": Color(1.0, 0.94, 0.82), "power": 0.62,
	"sky": Color(0.66, 0.74, 0.90), "fill": 0.46, "haze": Color(0.66, 0.78, 0.84), "thick": 0.42, "lamps": 0.25, "motes": Color(1.0, 0.95, 0.7, 0.5)}
const HOURS := {
	"morning": {"sun": Vector3(0.75, -0.70, -0.55), "colour": Color(1.0, 0.90, 0.74), "power": 0.58,
		"sky": Color(0.68, 0.74, 0.92), "fill": 0.44, "haze": Color(0.80, 0.80, 0.80), "thick": 0.55, "lamps": 0.3, "motes": Color(1.0, 0.95, 0.75, 0.55)},
	"cordon": {"sun": Vector3(0.95, -0.52, -0.38), "colour": Color(1.0, 0.79, 0.56), "power": 0.74,
		"sky": Color(0.62, 0.58, 0.86), "fill": 0.36, "haze": Color(0.90, 0.62, 0.50), "thick": 0.55, "lamps": 0.9, "motes": Color(1.0, 0.78, 0.45, 0.6)},
	"incident": {"sun": Vector3(0.95, -0.55, -0.35), "colour": Color(0.78, 0.62, 0.95), "power": 0.42,
		"sky": Color(0.48, 0.48, 0.86), "fill": 0.32, "haze": Color(0.40, 0.34, 0.62), "thick": 0.6, "lamps": 1.25, "motes": Color(0.78, 0.60, 1.0, 0.6)},
	"aftermath": {"sun": Vector3(0.7, -0.75, -0.5), "colour": Color(0.92, 0.92, 0.94), "power": 0.46,
		"sky": Color(0.70, 0.76, 0.90), "fill": 0.48, "haze": Color(0.76, 0.80, 0.86), "thick": 0.7, "lamps": 0.3, "motes": Color(0.9, 0.95, 1.0, 0.45)},
	"complete": {"sun": Vector3(0.95, -0.52, -0.38), "colour": Color(1.0, 0.79, 0.56), "power": 0.72,
		"sky": Color(0.62, 0.58, 0.86), "fill": 0.36, "haze": Color(0.90, 0.62, 0.50), "thick": 0.5, "lamps": 0.9, "motes": Color(1.0, 0.78, 0.45, 0.6)},
	"duel": {"sun": Vector3(0.95, -0.50, -0.42), "colour": Color(1.0, 0.76, 0.42), "power": 0.8,
		"sky": Color(0.68, 0.60, 0.82), "fill": 0.38, "haze": Color(0.95, 0.70, 0.48), "thick": 0.5, "lamps": 0.8, "motes": Color(1.0, 0.8, 0.45, 0.6)},
	"lodge_night": {"sun": Vector3(0.6, -0.85, -0.5), "colour": Color(0.50, 0.62, 1.0), "power": 0.26,
		"sky": Color(0.36, 0.44, 0.82), "fill": 0.26, "haze": Color(0.12, 0.16, 0.34), "thick": 0.7, "lamps": 1.9, "motes": Color(0.6, 0.7, 1.0, 0.4)},
	"crossing": {"sun": Vector3(0.9, -0.42, -0.5), "colour": Color(1.0, 0.78, 0.70), "power": 0.44,
		"sky": Color(0.56, 0.62, 0.92), "fill": 0.40, "haze": Color(0.80, 0.72, 0.80), "thick": 0.8, "lamps": 1.1, "motes": Color(1.0, 0.86, 0.8, 0.5)},
}
## Indoors: candles and hearths do the work, the "sun" only models the room.
const ROOMS := {
	"candlelit": {"sun": Vector3(0.55, -1.0, -0.55), "colour": Color(1.0, 0.90, 0.76), "power": 0.42,
		"sky": Color(0.86, 0.82, 0.86), "fill": 0.50, "haze": Color(0.05, 0.035, 0.03), "thick": 0.0, "lamps": 1.5, "motes": Color(1.0, 0.86, 0.6, 0.4)},
	"civic": {"sun": Vector3(0.55, -1.0, -0.55), "colour": Color(1.0, 0.92, 0.80), "power": 0.38,
		"sky": Color(0.80, 0.80, 0.88), "fill": 0.42, "haze": Color(0.05, 0.045, 0.05), "thick": 0.0, "lamps": 1.2, "motes": Color(1.0, 0.9, 0.7, 0.4)},
	"classification": {"sun": Vector3(0.55, -1.0, -0.55), "colour": Color(0.90, 0.92, 1.0), "power": 0.36,
		"sky": Color(0.74, 0.80, 0.96), "fill": 0.42, "haze": Color(0.04, 0.05, 0.08), "thick": 0.0, "lamps": 1.2, "motes": Color(0.8, 0.9, 1.0, 0.4)},
	"court": {"sun": Vector3(0.5, -1.0, -0.6), "colour": Color(1.0, 0.95, 0.90), "power": 0.58,
		"sky": Color(1.0, 0.93, 0.82), "fill": 0.62, "haze": Color(0.035, 0.045, 0.08), "thick": 0.25, "lamps": 1.6, "motes": Color(0.7, 0.8, 1.0, 0.45)},
}
## Painted battle plates (BattleAtmosphere's moods). A plate has its light
## painted in, so the floor in the sun must look exactly as painted; `shade`
## is how much of the painting is left in shadow. The sun is low, over the
## viewer's left shoulder like the fighters' key light: long shadows into the stage.
const STAGES := {
	"outdoor": {"sun": Vector3(0.86, -0.64, -0.92), "shade": Color(0.44, 0.50, 0.66), "haze": Color(0.66, 0.78, 0.84), "lamps": 0.35, "motes": Color(1.0, 0.93, 0.66, 0.45)},
	"dusk": {"sun": Vector3(0.90, -0.58, -0.90), "shade": Color(0.40, 0.40, 0.54), "haze": Color(0.42, 0.40, 0.48), "lamps": 0.8, "motes": Color(1.0, 0.76, 0.48, 0.45)},
	"night": {"sun": Vector3(0.86, -0.64, -0.92), "shade": Color(0.42, 0.42, 0.56), "haze": Color(0.44, 0.44, 0.62), "lamps": 0.8, "motes": Color(0.74, 0.78, 1.0, 0.4)},
	"court": {"sun": Vector3(0.80, -0.70, -0.92), "shade": Color(0.36, 0.38, 0.52), "haze": Color(0.05, 0.06, 0.12), "lamps": 1.0, "motes": Color(0.74, 0.82, 1.0, 0.4)},
	"interior": {"sun": Vector3(0.80, -0.70, -0.92), "shade": Color(0.42, 0.44, 0.56), "haze": Color(0.10, 0.12, 0.20), "lamps": 1.0, "motes": Color(1.0, 0.90, 0.72, 0.4)},
}
const LAMP_COLOURS := {"violet": Color(0.72, 0.45, 1.0), "crest": Color(0.45, 0.72, 1.0)}
const LAMP_WARM := Color(1.0, 0.74, 0.42)

static var _shapes: Dictionary = {}
static var _quad: ArrayMesh


static func place(at: Vector2, lift := 0.0) -> Vector3:
	## Where a point painted at map pixel `at`, `lift` pixels off the ground
	## below it, stands in the world.
	return Vector3(at.x / TILE, lift / TILE * UPRIGHT, (at.y + lift) / TILE * GROUND)


static func hour_light(place_id: String) -> Dictionary:
	if GameState.mode != "story" or not PaintedAtmosphere.HOUR_PLACES.has(place_id):
		return DAY
	return HOURS.get(PaintedAtmosphere.hour(), DAY)


static func stage_light(mood: String) -> Dictionary:
	## Sky alone gives `shade`; the sun on level ground adds exactly the rest.
	var look: Dictionary = STAGES[mood].duplicate()
	look.sky = look.shade
	look.fill = 1.0
	look.colour = Color(1.0 - look.shade.r, 1.0 - look.shade.g, 1.0 - look.shade.b)
	look.power = 1.0 / -(look.sun as Vector3).normalized().y
	return look


static func shape(asset: String) -> Dictionary:
	## How a prop stands up (tools/build_hd2d_props.py).
	if _shapes.is_empty():
		_shapes = JSON.parse_string(FileAccess.get_file_as_string(SHAPES))
	return _shapes.get(asset, {})


static func quad() -> ArrayMesh:
	## One upright unit: x 0..1 to the right, y 0..1 up, UV as in the painting.
	if _quad == null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(0, 1, 0), Color(0, 1, 0), Color(0, 1, 0), Color(0, 1, 0)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
		_quad = ArrayMesh.new()
		_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _quad


static func card_material(sprite: Sprite2D) -> ShaderMaterial:
	## A material showing what `sprite` shows, colour key and re-roofing included.
	var look := ShaderMaterial.new()
	look.shader = SHEET
	look.set_shader_parameter("atlas", sprite.texture)
	look.set_shader_parameter("region", region_of(sprite))
	var flat := sprite.material as ShaderMaterial
	if flat != null and flat.shader.resource_path.ends_with("colour_key.gdshader"):
		if bool(flat.get_shader_parameter("use_colour_key")):
			look.set_shader_parameter("key_mode", 2 if bool(flat.get_shader_parameter("magenta_key")) else 1)
	elif flat != null and flat.shader == WorldProp.ROOF_SHADER:
		for key in ["hue_shift", "saturation_scale", "value_scale"]:
			look.set_shader_parameter(key, flat.get_shader_parameter(key))
	return look


static func region_of(sprite: Sprite2D) -> Vector4:
	var r := sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, sprite.texture.get_size())
	return Vector4(r.position.x, r.position.y, r.size.x, r.size.y)
