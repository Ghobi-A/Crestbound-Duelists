class_name UiBackdrop
extends ColorRect
## What sits behind a full-screen page: the live scene softened into dark
## obsidian glass, so a menu still belongs to the place it was opened in.
## The Low preset gets the same colours without reading the screen.

const SHADER := preload("res://scripts/ui/ui_backdrop.gdshader")


static func create(parent: Node, dim := 0.72, ember := 0.0, sharp := false) -> UiBackdrop:
	## `sharp` keeps the scene in focus and shades only the top, for words
	## that share the frame with the fighters.
	var backdrop := UiBackdrop.new()
	backdrop.size = PresentationLayout.CANVAS
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.color = Color(UiStyle.OBSIDIAN, 0.55 if sharp else 0.94)
	if GraphicsSettings.preset() != GraphicsSettings.LOW:
		var material_ := ShaderMaterial.new()
		material_.shader = SHADER
		material_.set_shader_parameter("dim", dim)
		material_.set_shader_parameter("ember", ember)
		material_.set_shader_parameter("sharp", sharp)
		backdrop.material = material_
	parent.add_child(backdrop)
	return backdrop
