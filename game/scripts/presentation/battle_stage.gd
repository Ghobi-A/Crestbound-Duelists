class_name BattleStage
extends Node2D
## Scene staging owns backgrounds and combatant geometry, never battle resolution.

var _court_floor := false


func build_background(location: String) -> void:
	_court_floor = location.begins_with("court_")
	var outdoor: Dictionary = WorldCatalog.location(location).get("battle_background", {})
	if not outdoor.is_empty():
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
	# A room can name its painted backdrop (the Hollow Court rooms share the
	# Court's painting; the Classification Hall has its own assessment floor).
	var backdrop := str(WorldCatalog.location(location).get("battle_backdrop", ""))
	var path := backdrop if backdrop != "" else ("res://assets/rework/hollow_court.png" if location == "hollow_court" else "res://assets/battle/backgrounds/%s.png" % location)
	if not ResourceLoader.exists(path):
		push_error("BattleStage: required background missing: " + path)
		return
	var background := TextureRect.new()
	background.texture = load(path)
	PresentationLayout.texture_box(background, Rect2(Vector2.ZERO, PresentationLayout.CANVAS))
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	background.z_index = -20
	# A busy painted plate can be dimmed so the combatants read first.
	background.modulate = Color(str(WorldCatalog.location(location).get("battle_backdrop_tint", "#ffffff")))
	add_child(background)


func add_combatant(unit: BattleUnit, count: int, opponent_count: int = 3) -> DuelistSprite:
	var sprite := DuelistSprite.new()
	add_child(sprite)
	var home := PresentationLayout.stage_position(unit.team, unit.slot_index, count, unit.position, opponent_count)
	if _court_floor and unit.position != "front":
		home.y = PresentationLayout.FRONT_Y - 3.0
	sprite.configure(unit, home)
	sprite.z_index = int(home.y)
	return sprite
