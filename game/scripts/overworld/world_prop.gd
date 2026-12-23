extends Sprite2D
class_name WorldProp
## Every object uses a source-region anchor and a metadata-defined tile footprint.
const ROOF_SHADER := preload("res://scripts/overworld/roof_variant.gdshader")
const CLOTH_SHADER := preload("res://scripts/overworld/hung_cloth.gdshader")
static func create(item: Dictionary) -> WorldProp:
	var asset := str(item.asset)
	if item.has("collected_flag") and GameState.has_flag(str(item.collected_flag)):
		asset = str(item.get("collected_asset", asset))
	var data := WorldCatalog.asset(asset)
	var sprite := WorldProp.new()
	sprite.name = asset
	sprite.set_meta("definition", item.duplicate(true))
	sprite.texture = load(str(data.sheet))
	sprite.region_enabled = true
	sprite.region_rect = CharacterPresentation.rect(data.region)
	sprite.region_filter_clip_enabled = true
	sprite.centered = false
	sprite.offset = -Vector2(float(data.anchor[0]),float(data.anchor[1]))
	var factor := float(data.width) / float(data.region[2])
	sprite.scale = Vector2.ONE * factor
	if item.has("stretch"):
		# A battlefield shows the ground from lower down: wider and flatter.
		sprite.scale *= Vector2(float(item.stretch[0]), float(item.stretch[1]))
	sprite.position = Vector2(WorldCatalog.tile(item.tile) * 16) + Vector2(8, 8)
	if item.get("align_to_footprint", false):
		var footprint := WorldCatalog.footprint(item)
		sprite.position.x = float(footprint.position.x * 2 + footprint.size.x) * 8.0
	# Painted 1254px source: filtered minification keeps it clean at 2x-6x output.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if data.get("nearest", false) else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Variants reuse another building's art until authored art exists: they
	# may be mirrored and re-roofed (see environment.json "placeholder").
	sprite.flip_h = bool(data.get("flip_h", false))
	if data.has("tint"):
		sprite.modulate = Color(str(data.tint))
	if item.has("shade"):
		sprite.modulate *= Color(str(item.shade))   # further back, in the shade of what stands in front
	if data.has("roof"):
		var roof := ShaderMaterial.new()
		roof.shader = ROOF_SHADER
		for key in data.roof:
			roof.set_shader_parameter(key, float(data.roof[key]))
		sprite.material = roof
	if data.has("sway"):
		# Bunting and washing stir on their lines, lower edges most.
		var cloth := ShaderMaterial.new()
		cloth.shader = CLOTH_SHADER
		var sheet := sprite.texture.get_size()
		cloth.set_shader_parameter("top", float(data.region[1]) / sheet.y)
		cloth.set_shader_parameter("tall", float(data.region[3]) / sheet.y)
		cloth.set_shader_parameter("amount", float(data.sway))
		cloth.set_shader_parameter("phase", float(sprite.position.x) * 0.13)
		sprite.material = cloth
	if item.asset == "bridge": sprite.z_index = -9
	# What lies on the ground, or hangs above everyone's heads.
	if data.has("layer"): sprite.z_index = int(data.layer)
	if item.get("disturbed_soil", false):
		var soil := Sprite2D.new()
		soil.material = ShaderMaterial.new()
		soil.material.shader = preload("res://scripts/overworld/soil_edge.gdshader")
		# A small patch at the ground's own scale; the shader rounds it off.
		soil.texture = AtlasTexture.new()
		soil.texture.atlas = preload("res://assets/environment/painted/dirt.png")
		soil.texture.region = Rect2(0, 0, 171, 101)
		soil.scale = Vector2(32.0, 19.0) / soil.texture.get_size() / factor
		soil.position.y = 2.0 / factor
		soil.show_behind_parent = true
		sprite.add_child(soil)
	return sprite
