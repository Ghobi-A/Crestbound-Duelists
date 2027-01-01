class_name Hd2dLens
extends Camera3D
## The tilted long lens of the HD-2D view and its focus pass.

const FOCUS := preload("res://scripts/hd2d/hd2d_focus.gdshader")
const TAPS := {"high": 28, "medium": 12, "low": 0}

var target := Vector3.ZERO        # what stands in the middle of the picture
var closeness := 1.0              # 1 as the map is played; less is nearer
var tilt := Hd2d.PITCH
var swing := 0.0                  # round the target, in radians
var pass_look: ShaderMaterial
var away := 0.0


func _init() -> void:
	fov = Hd2d.FOV
	near = 0.5
	far = 160.0
	pass_look = ShaderMaterial.new()
	pass_look.shader = FOCUS
	pass_look.render_priority = 127
	pass_look.set_shader_parameter("taps", int(TAPS[GraphicsSettings.preset()]))
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	var over := MeshInstance3D.new()
	over.mesh = sheet
	over.material_override = pass_look
	over.extra_cull_margin = 16384.0
	over.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(over)


func aim() -> void:
	away = Hd2d.VIEW_TILES * 0.5 / tan(deg_to_rad(fov) * 0.5) * closeness
	var back := Vector3(0, sin(tilt), cos(tilt)).rotated(Vector3.UP, swing) * away
	look_at_from_position(target + back, target, Vector3.UP)
	pass_look.set_shader_parameter("focus", away)


func frame(from: Transform3D, focal: float, shift: Vector2, sharp_at: float) -> void:
	## A picture taken off-centre: `focal` in canvas pixels, `shift` how far
	## (in canvas pixels) everything is moved across it. A battle uses this
	## to walk round the stage while the fighters' own plane holds still.
	global_transform = from
	set_frustum(2.0 * near * 90.0 / focal, Vector2(-shift.x, shift.y) * near / focal, near, far)
	pass_look.set_shader_parameter("focus", sharp_at)


func set_air(haze: Color, thick: float) -> void:
	pass_look.set_shader_parameter("haze", haze)
	pass_look.set_shader_parameter("thick", thick)
