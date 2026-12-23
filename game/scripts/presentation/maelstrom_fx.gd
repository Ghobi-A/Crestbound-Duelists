extends Node2D
## The violet ring and glass-like warp where an awakened void chain bites.
const TINT := Color("b884ff")
const REFRACTION := preload("res://scripts/presentation/maelstrom_refraction.gdshader")
const IMPACT_TIME := 0.20

var _phase := 0.0


static func impact(parent: Node2D, at: Vector2) -> void:
	var vortex = _spawn(parent, at)
	if GraphicsSettings.lighting():
		vortex._add_refraction()
	var fade := vortex.create_tween()
	fade.tween_method(vortex._advance, 0.0, 1.0, IMPACT_TIME)
	fade.tween_callback(vortex.queue_free)


static func _spawn(parent: Node2D, at: Vector2) -> Node2D:
	var vortex := new()
	vortex.position = at
	vortex.z_index = 148
	parent.add_child(vortex)
	return vortex


func _advance(value: float) -> void:
	_phase = value
	queue_redraw()


func _draw() -> void:
	var radius := lerpf(4.0, 21.0, _phase)
	var opacity := (1.0 - _phase) * 0.72
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, Color(TINT, opacity), 1.4, true)
	draw_arc(Vector2.ZERO, radius * 0.82, _phase * TAU, _phase * TAU + PI * 1.4, 26,
		Color(TINT.lightened(0.6), opacity * 0.8), 0.8, true)


func _add_refraction() -> void:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	copy.rect = Rect2(-Vector2.ONE * 32.0, Vector2.ONE * 64.0)
	copy.z_index = -2
	add_child(copy)
	var lens := ColorRect.new()
	lens.position = -Vector2.ONE * 24.0
	lens.size = Vector2.ONE * 48.0
	lens.z_index = -1
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = REFRACTION
	lens.material = material
	add_child(lens)
	var distortion := create_tween()
	distortion.tween_method(func(progress: float) -> void:
		material.set_shader_parameter("progress", progress),
		0.0, 1.0, IMPACT_TIME)

	# The downstream screen grade needs the whole composed frame after this local copy.
	var composite := BackBufferCopy.new()
	composite.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	composite.z_index = 1
	add_child(composite)
