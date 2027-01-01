class_name BattleStage
extends Node2D
## Scene staging owns backgrounds and combatant geometry, never battle resolution.

const REJECTED_DISTORTION := preload("res://scripts/presentation/rejected_distortion.gdshader")
var _court_floor := false
var atmosphere: BattleAtmosphere
var depth: BattleDepth
var arena: Hd2dArena        # the HD-2D view's stage, when that is on


func build_background(location: String, own: Dictionary = {}) -> void:
	## `own` is an encounter's `battle_backdrop`: a corner of the place with
	## its own picture and its own light.
	_court_floor = location == "court_chamber"
	var light := str(own.get("light", "day"))
	var mood := light if light != "day" else BattleAtmosphere.mood_for(location)
	atmosphere = BattleAtmosphere.new()
	add_child(atmosphere)
	atmosphere.build(self, location, mood)
	depth = BattleDepth.new()
	add_child(depth)
	if GraphicsSettings.hd2d():
		arena = Hd2dArena.raise(self, location, _plate(location, own).get_file().get_basename(), mood)
	atmosphere.arena = arena
	depth.build(self, mood, arena == null)
	if arena != null:
		return
	var outdoor: Dictionary = WorldCatalog.location(location).get("battle_background", {})
	if own.is_empty() and not outdoor.is_empty():
		var place: Dictionary = WorldCatalog.location(location)
		if place.has("painted"):
			var painted := PaintedTerrain.new()
			painted.location_id = location + "_battle"
			painted.rows = outdoor.rows
			painted.path_material = str(place.painted.path_material)
			painted.z_index = -20
			add_child(painted)
		else:
			var terrain := WorldTerrain.new()
			terrain.rows = outdoor.rows
			terrain.z_index = -20
			add_child(terrain)
		for item in outdoor.get("props", []):
			var prop := WorldProp.create(item)
			prop.z_index = -19
			add_child(prop)
		return
	var path := _plate(location, own)
	if not ResourceLoader.exists(path):
		push_error("BattleStage: required background missing: " + path)
		return
	var background := TextureRect.new()
	background.texture = load(path)
	PresentationLayout.texture_box(background, Rect2(Vector2.ZERO, PresentationLayout.CANVAS))
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = backdrop_filter(background.texture)
	background.z_index = -20
	# A busy painted plate can be dimmed so the combatants read first.
	background.modulate = Color(str(WorldCatalog.location(location).get("battle_backdrop_tint", "#ffffff")))
	add_child(background)


static func _plate(location: String, own: Dictionary) -> String:
	## The painted backdrop, or "" for a place with a battlefield of its own.
	if own.has("image"):
		return "res://assets/battle/backgrounds/%s.png" % own.image
	var place := WorldCatalog.location(location)
	if not place.get("battle_background", {}).is_empty():
		return ""
	# A room can name its painted backdrop (the Hollow Court rooms share the
	# Court's painting; the Classification Hall has its own assessment floor).
	var backdrop := str(place.get("battle_backdrop", ""))
	if backdrop != "":
		return backdrop
	return "res://assets/rework/hollow_court.png" if location == "hollow_court" else "res://assets/battle/backgrounds/%s.png" % location


static func backdrop_filter(texture: Texture2D) -> CanvasItem.TextureFilter:
	## Native 320x180-multiple plates stay crisp. A painted backdrop at any
	## other size is resampled to the canvas: nearest filtering would double
	## an irregular set of its pixels (a 688 px plate shown at 1280 px) and
	## shimmer when shrunk, so it is filtered, with mipmaps when downscaled.
	var size := Vector2(texture.get_size())
	var cover := maxf(PresentationLayout.CANVAS.x / size.x, PresentationLayout.CANVAS.y / size.y)
	if is_equal_approx(cover, roundf(cover)):
		return CanvasItem.TEXTURE_FILTER_NEAREST
	return CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if cover < 1.0 else CanvasItem.TEXTURE_FILTER_LINEAR


func distort_background() -> void:
	# Capture the painted floor and props before rendering the fighters.
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	copy.z_index = -18
	add_child(copy)
	var grade := ColorRect.new()
	grade.size = PresentationLayout.CANVAS
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.z_index = -17
	var shader := ShaderMaterial.new()
	shader.shader = REJECTED_DISTORTION
	shader.set_shader_parameter("strength", 1.0)
	shader.set_shader_parameter("motion_scale", 1.0 if GraphicsSettings.lighting() else 0.0)
	grade.material = shader
	add_child(grade)


func combatant_home(unit: BattleUnit, count: int, opponent_count: int) -> Vector2:
	var home := PresentationLayout.stage_position(unit.team, unit.slot_index, count, unit.position, opponent_count)
	if unit.sprite_key() == "the_rejected":
		return Vector2(185.0, 117.0)
	if _court_floor and unit.position != "front":
		home.y = PresentationLayout.FRONT_Y - 3.0
	if _court_floor and unit.team == "enemy" and unit.sprite_key() != "sealed_choir":
		# The Court painting's dais sits at the arena centre; foes stand on the
		# floor in front of its steps rather than perched on them. The Choir
		# is the dais's own guardian and keeps its place on it.
		home.y += 7.0
	return home


func add_combatant(unit: BattleUnit, count: int, opponent_count: int = 3) -> DuelistSprite:
	var sprite := DuelistSprite.new()
	add_child(sprite)
	var home := combatant_home(unit, count, opponent_count)
	sprite.configure(unit, home)
	sprite.z_index = int(home.y)
	if atmosphere != null:
		atmosphere.light_fighter(sprite)
	return sprite
