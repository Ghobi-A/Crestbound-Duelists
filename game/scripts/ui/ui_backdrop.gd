class_name UiBackdrop
extends ColorRect
## What sits behind a full-screen page: the live scene softened into dark
## obsidian glass, so a menu still belongs to the place it was opened in.
## The Low preset gets the same colours without reading the screen.

const SHADER := preload("res://scripts/ui/ui_backdrop.gdshader")


static func create(parent: Node, dim := 0.72) -> UiBackdrop:
	var backdrop := UiBackdrop.new()
	backdrop.size = PresentationLayout.CANVAS
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.color = Color(UiStyle.OBSIDIAN, 0.94)
	if GraphicsSettings.preset() != GraphicsSettings.LOW:
		var material_ := ShaderMaterial.new()
		material_.shader = SHADER
		material_.set_shader_parameter("dim", dim)
		backdrop.material = material_
	parent.add_child(backdrop)
	return backdrop
