extends Node2D
## A short, stage-local spiral for an awakened Flame cast.
const TINT := Color("b884ff")
const REFRACTION := preload("res://scripts/presentation/maelstrom_refraction.gdshader")
const IMPACT_TIME := 0.20

var _phase := 0.0
var _facing := 1.0
var _impact := false


static func cast(parent: Node2D, origin: Vector2, destination: Vector2, duration: float, facing: float) -> void:
	var vortex = _spawn(parent, origin)
	vortex._facing = facing
	var flight := vortex.create_tween()
	flight.tween_method(vortex._advance, 0.0, 1.0, duration)
	flight.parallel().tween_property(vortex, "position", destination, duration * 0.42).set_delay(duration * 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	flight.tween_callback(vortex.queue_free)


static func impact(parent: Node2D, at: Vector2) -> void:
	var vortex = _spawn(parent, at)
	vortex._impact = true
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
	if _impact:
		var radius := lerpf(4.0, 21.0, _phase)
		var opacity := (1.0 - _phase) * 0.72
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 36, Color(TINT, opacity), 1.4, true)
		draw_arc(Vector2.ZERO, radius * 0.82, _phase * TAU, _phase * TAU + PI * 1.4, 26,
			Color(TINT.lightened(0.6), opacity * 0.8), 0.8, true)
		return

	var travel := smoothstep(0.55, 0.9, _phase)
	var outer := lerpf(17.0, 7.0, travel)
	var opacity := smoothstep(0.0, 0.24, _phase)
	for arm in 3:
		var points := PackedVector2Array()
		var tail := PackedVector2Array()
		for i in 21:
			var t := float(i) / 20.0
			var angle := TAU * float(arm) / 3.0 + _facing * (_phase * TAU * 1.7 - t * 4.2)
			var point := Vector2(cos(angle), sin(angle) * 0.68) * lerpf(2.0, outer, t)
			point.x -= _facing * travel * t * t * 12.0
			points.append(point)
			if i < 14:
				tail.append(point)
		draw_polyline(points, Color(TINT, opacity * 0.38), 2.8, true)
		draw_polyline(tail, Color(TINT.lightened(0.65), opacity * 0.84), 0.9, true)
	draw_circle(Vector2.ZERO, lerpf(1.0, 2.7, travel), Color(TINT.lightened(0.75), opacity), true, -1.0, true)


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
