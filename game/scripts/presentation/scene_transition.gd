extends CanvasLayer
## Short semantic scene transitions. Awakening is deliberately not handled here.

var _veil: ColorRect
var _distortion: ColorRect
var _transition_grade: ShaderMaterial
var _busy := false


func _ready() -> void:
	layer = 100
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_distortion = ColorRect.new()
	_distortion.size = Vector2(320, 180)
	_distortion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_grade = ShaderMaterial.new()
	_transition_grade.shader = preload("res://scripts/presentation/rejected_distortion.gdshader")
	_distortion.material = _transition_grade
	_distortion.add_child(capture)
	capture.show_behind_parent = true
	add_child(_distortion)
	_distortion.hide()
	_veil = ColorRect.new()
	_veil.size = Vector2(320, 180)
	_veil.color = Color(0.08, 0.07, 0.12, 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)


func change_scene(path: String, style := "fade") -> void:
	if _busy:
		return
	_busy = true
	var color := Color(0.08, 0.07, 0.12, 0.0)
	if style == "spectral":
		color = Color(0.22, 0.12, 0.34, 0.0)
	elif style == "gold":
		color = Color(0.42, 0.30, 0.08, 0.0)
	elif style == "defeat":
		color = Color(0.05, 0.05, 0.08, 0.0)
	_veil.color = color
	var close := create_tween()
	if style == "rejected":
		_distortion.show()
		_transition_grade.set_shader_parameter("strength", 0.0)
		_transition_grade.set_shader_parameter("motion_scale", 1.0 if GraphicsSettings.lighting() else 0.0)
		close.tween_property(_transition_grade, "shader_parameter/strength", 1.0, 0.60).set_trans(Tween.TRANS_SINE)
		close.parallel().tween_property(_veil, "color:a", 1.0, 0.32).set_delay(0.44)
	else:
		close.tween_property(_veil, "color:a", 1.0, 0.16)
	await close.finished
	_distortion.hide()
	get_tree().change_scene_to_file(path)
	var open := create_tween()
	open.tween_property(_veil, "color:a", 0.0, 0.18)
	await open.finished
	_busy = false
