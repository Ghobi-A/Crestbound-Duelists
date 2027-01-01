class_name Hd2dArena
extends Node3D
## The HD-2D view of a battle: a stage in real depth behind the 2D fighters.
## A painted plate is cut into its houses, trees and pillars
## (tools/build_battle_sets.py), each standing at its own distance; Civara's
## battlefields are built from the same ground and houses as its streets.
##
## The fighters, their effects and all timing stay as they are in 2D. The
## camera here answers the 2D staging (BattleStage's push-ins and shakes) so
## that the plane the fighters stand on matches theirs to the pixel, and
## everything nearer or farther moves as it would in life. Their shadows are
## cast by their own animation frames.

const SETS := "res://assets/battle/backgrounds/sets/"
const FLOOR := preload("res://scripts/hd2d/hd2d_plate_floor.gdshader")
const PIECE := preload("res://scripts/hd2d/hd2d_plate_piece.gdshader")
const MIST := preload("res://scripts/hd2d/hd2d_mist.gdshader")
const CENTRE := Vector2(160, 90)
const PLATE_FOV := 32.0          # vertical, for plates: a shorter lens, so the distance is far
const PLATE_PITCH := 0.1267       # radians: the plates' own horizon, about y 50
const SPARE := Vector2(30, 20)    # picture kept beyond the frame, for shakes and swings
const WALK := 0.75                # share of a push-in the camera walks; the lens does the rest
const SWAY := Vector2(0.55, 0.10) # tiles it drifts while nothing happens
const ENTRANCE := Vector2(5.5, 1.1)
const ENTRANCE_TIME := 1.6
const BEAMS := {"sun": Color(1.0, 0.92, 0.62), "dusk": Color(1.0, 0.66, 0.42), "sky": Color(0.62, 0.78, 1.0), "moon": Color(0.70, 0.88, 1.0)}

static var _sets: Dictionary = {}

var stage: Node2D
var lens := Hd2dLens.new()
var air := Hd2dAir.new()
var _framing: Node2D
var _rest := Transform3D.IDENTITY
var _focal := 0.0                 # of the resting camera, in canvas pixels
var _plane := 0.0                 # how far off the fighters' plane is, at rest
var _eye := Transform3D.IDENTITY  # the camera now, and what it takes
var _now_focal := 1.0
var _shift := Vector2.ZERO
var _casters: Dictionary = {}     # DuelistSprite -> MeshInstance3D
var _flash := OmniLight3D.new()
var _flash_tween: Tween
var _floor_look: ShaderMaterial
var _seal_light := 0.0            # of the gold in the floor, at rest
var _seal_tween: Tween
var _clock := 0.0


static func raise(stage_: Node2D, location: String, plate: String, light: String) -> Hd2dArena:
	## `plate` is the picture the 2D battle would show; without one the place
	## has a battlefield of its own. Null when there is nothing to build from.
	var arena := Hd2dArena.new()
	arena.name = "Hd2dArena"
	arena.stage = stage_
	arena._framing = stage_.get_parent() as Node2D
	var field: Dictionary = WorldCatalog.location(location).get("battle_background", {})
	if plate != "" and sets().has(plate):
		arena._build_plate(plate, location, light)
	elif plate == "" and not field.is_empty():
		arena._build_field(location, field)
	else:
		arena.free()
		return null
	stage_.add_child(arena)
	return arena


static func sets() -> Dictionary:
	if _sets.is_empty():
		_sets = JSON.parse_string(FileAccess.get_file_as_string(SETS + "sets.json"))
	return _sets


func _ready() -> void:
	process_priority = 20             # after the presentation has moved its camera
	Hd2dAir.open(get_viewport())
	add_child(air)
	add_child(lens)
	lens.make_current()
	_flash.omni_range = 9.0
	_flash.light_energy = 0.0
	add_child(_flash)
	_process(0.0)


func _exit_tree() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED


# ── A painted plate ──────────────────────────────────────────────────

func _build_plate(plate: String, location: String, mood: String) -> void:
	var set_: Dictionary = sets()[plate]
	_focal = CENTRE.y / tan(deg_to_rad(PLATE_FOV) * 0.5)
	var basis := Basis(Vector3.RIGHT, -PLATE_PITCH)
	# As high as it must be for the fighters' line to show at its painted size.
	var down := basis * Vector3(0, -(float(set_.stand) - CENTRE.y) / _focal, -1.0)
	_plane = _focal / Hd2d.TILE
	_rest = Transform3D(basis, Vector3(0, -down.y * _plane, 0))
	var light := Hd2d.stage_light(mood)
	air.set_light(light)
	lens.set_air(light.haze, 0.0)
	lens.pass_look.set_shader_parameter("far_blur", 3.4)
	lens.pass_look.set_shader_parameter("near_blur", 3.0)
	lens.pass_look.set_shader_parameter("sharp", 5.0)
	lens.pass_look.set_shader_parameter("far_reach", 26.0)
	air.stir(light.motes, Vector3(9, 2.4, 6))
	air.carry(_seen(Vector2(160, 84), _plane))
	var atlas: Texture2D = load(SETS + plate + ".png")
	var tint := Color(str(WorldCatalog.location(location).get("battle_backdrop_tint", "#ffffff")))
	_floor_look = _paint(FLOOR, atlas, tint, [0, 0, 320, 180], [0, 0, set_.plate[0], set_.plate[1]])
	_lay_floor(set_, _floor_look)
	for piece: Dictionary in set_.pieces:
		var away := float(piece.depth) if piece.has("depth") else _depth_of_line(float(piece.foot))
		var area := Rect2(piece.box[0], piece.box[1], float(piece.box[2]) - float(piece.box[0]), float(piece.box[3]) - float(piece.box[1]))
		if area.position.x < 2.0:
			area = area.grow_individual(SPARE.x, 0, 0, 0)
		if area.end.x > 318.0:
			area = area.grow_individual(0, 0, SPARE.x, 0)
		if area.position.y < 2.0:
			area = area.grow_individual(0, SPARE.y, 0, 0)
		_stand(area, away, _paint(PIECE, atlas, tint, piece.box, piece.region))
	if not GraphicsSettings.lighting():
		return
	if set_.has("seal"):
		_seal_light = float(set_.seal.strength)
		_floor_look.set_shader_parameter("seal", Vector4(set_.seal.at[0], set_.seal.at[1], set_.seal.reach[0], set_.seal.reach[1]))
		_floor_look.set_shader_parameter("seal_colour", Hd2d.LAMP_COLOURS[str(set_.seal.colour)])
		_floor_look.set_shader_parameter("seal_light", _seal_light)
	for lamp: Dictionary in set_.lamps:
		_burn(lamp)
	for beam: Dictionary in set_.beams:
		_shine(beam)
	for mist: Dictionary in set_.mist:
		_drift(mist)


func _paint(shader: Shader, atlas: Texture2D, tint: Color, box: Array, region: Array) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("atlas", atlas)
	look.set_shader_parameter("atlas_size", atlas.get_size())
	look.set_shader_parameter("box", Vector4(box[0], box[1], box[2], box[3]))
	look.set_shader_parameter("region", Vector4(region[0], region[1], region[2], region[3]))
	look.set_shader_parameter("rest", Projection(_rest.affine_inverse()))
	look.set_shader_parameter("focal", _focal)
	look.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	return look


func _seen(at: Vector2, away: float) -> Vector3:
	## What the resting camera sees at picture point `at`, `away` tiles off.
	return _rest * Vector3((at.x - CENTRE.x) / _focal * away, -(at.y - CENTRE.y) / _focal * away, -away)


func _depth_of_line(y: float) -> float:
	## How far off the floor is where the picture shows it at height y.
	return _rest.origin.y / -(_rest.basis * Vector3(0, -(y - CENTRE.y) / _focal, -1.0)).y


func _lay_floor(set_: Dictionary, look: ShaderMaterial) -> void:
	## The floor lies down to its far edge, then bends up into the distance.
	var edge := float(set_.floor)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()      # shadows are looked up along them
	var indices := PackedInt32Array()
	var lines := int((180 + SPARE.y * 2) / 4) + 1
	var columns := int((320 + SPARE.x * 2) / 20) + 1
	for j in lines:
		var y := -SPARE.y + j * 4.0
		var rise := clampf((edge - y) / (edge * 0.35), 0.0, 1.0)
		var away := lerpf(_depth_of_line(maxf(y, edge)), float(set_.far), smoothstep(0.0, 1.0, rise))
		for i in columns:
			vertices.append(_seen(Vector2(-SPARE.x + i * 20.0, y), away))
			normals.append(Vector3.UP)
			if i > 0 and j > 0:
				var here := vertices.size() - 1
				indices.append_array([here - columns - 1, here - columns, here, here - columns - 1, here, here - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var laid := MeshInstance3D.new()
	laid.mesh = mesh
	laid.material_override = look
	laid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(laid)


func _stand(area: Rect2, away: float, look: Material) -> MeshInstance3D:
	## `look` on a card facing the resting camera, filling `area` of its picture.
	var card := MeshInstance3D.new()
	card.mesh = Hd2d.quad()
	card.material_override = look
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.transform = Transform3D(_rest.basis * Basis().scaled(Vector3(area.size.x, area.size.y, 1.0) * Vector3(away / _focal, away / _focal, 1.0)),
		_seen(Vector2(area.position.x, area.end.y), away))
	add_child(card)
	return card


func _burn(lamp: Dictionary) -> void:
	var at := Vector2(lamp.at[0], lamp.at[1])
	var away := _depth_of_line(float(lamp.foot)) - 0.6
	var colour: Color = Hd2d.LAMP_COLOURS.get(str(lamp.colour), Hd2d.LAMP_WARM)
	air.lamp(_seen(at, away), colour, 9.0, float(lamp.power))
	if not bool(lamp.get("fire", false)):
		return
	var sparks := Hd2dAir.dots(14 if GraphicsSettings.bloom() else 7, 0.11, 1.6)
	sparks.position = _seen(at, away)
	sparks.emission_box_extents = Vector3(0.35, 0.1, 0.1)
	sparks.direction = Vector3.UP
	sparks.spread = 22.0
	sparks.initial_velocity_min = 0.7
	sparks.initial_velocity_max = 1.9
	sparks.color = colour.lightened(0.25)
	add_child(sparks)


func _shine(beam: Dictionary) -> void:
	## A shaft of light, widening as it falls.
	var from := Vector2(beam.from[0], beam.from[1])
	var to := Vector2(beam.to[0], beam.to[1])
	var away := _depth_of_line(float(beam.foot))
	var across := (to - from).orthogonal().normalized() * float(beam.wide) * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([_seen(from - across * 0.7, away), _seen(from + across * 0.7, away), _seen(to + across * 1.4, away), _seen(to - across * 1.4, away)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var look := ShaderMaterial.new()
	look.shader = Hd2dRoom.BEAM
	look.set_shader_parameter("colour", BEAMS[str(beam.colour)])
	look.set_shader_parameter("strength", float(beam.strength))
	var shaft := MeshInstance3D.new()
	shaft.mesh = mesh
	shaft.material_override = look
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)


func _drift(mist: Dictionary) -> void:
	var foot := float(mist.foot)
	var look := ShaderMaterial.new()
	look.shader = MIST
	look.set_shader_parameter("noise_tex", load(PaintedTerrain.DIRECTORY + "noise.png"))
	look.set_shader_parameter("colour", Vector3(mist.colour[0], mist.colour[1], mist.colour[2]))
	look.set_shader_parameter("strength", float(mist.strength))
	_stand(Rect2(-SPARE.x, foot - float(mist.high), 320.0 + SPARE.x * 2.0, float(mist.high)), float(mist.get("depth", _depth_of_line(foot))), look)


# ── A battlefield built from the map's own pieces ────────────────────

func _build_field(location: String, field: Dictionary) -> void:
	var middle := Hd2d.place(CENTRE)
	_focal = CENTRE.y / tan(deg_to_rad(Hd2d.FOV) * 0.5)
	var away := _focal / Hd2d.TILE
	_rest = Transform3D(Basis(Vector3.RIGHT, -Hd2d.PITCH), middle + Vector3(0, sin(Hd2d.PITCH), cos(Hd2d.PITCH)) * away)
	_plane = -(_rest.affine_inverse() * Hd2d.place(Vector2(CENTRE.x, PresentationLayout.FRONT_Y - 7.0))).z
	var light := Hd2d.hour_light(location)
	air.set_light(light)
	lens.set_air(light.haze, float(light.thick) if GraphicsSettings.lighting() else 0.0)
	air.stir(light.motes, Vector3(11, 2.6, 9))
	air.carry(middle + Vector3(0, 2.6, 0))
	var ground := Hd2dGround.new()
	add_child(ground)
	ground.build(location + "_battle", field.rows, str(WorldCatalog.location(location).painted.path_material), [])
	for item: Dictionary in field.get("props", []):
		var painted := WorldProp.create(item)
		var asset := str(item.asset)
		if str(Hd2d.shape(asset).get("kind", "")) == "flat":
			_lay_down(painted)
		else:
			var prop := Hd2dProp.stand(painted, asset, ground.lift)
			prop.set_glow(float(light.lamps))
			add_child(prop)
			var wide := painted.region_rect.size.x * painted.scale.x
			ground.press(Vector2(painted.position.x + painted.offset.x * painted.scale.x + wide * 0.5, prop.base), wide * 0.82, clampf(wide * 0.3, 4.0, 40.0), 0.9)
			if asset.ends_with("lamp"):
				air.lamp(prop.position + Vector3(wide / Hd2d.TILE * 0.5, 2.1, 0.7), Hd2d.LAMP_COLOURS.crest if asset == "crest_lamp" else Hd2d.LAMP_WARM, 6.0, 1.0)
		painted.free()
	ground.finish(null)


func _lay_down(painted: Sprite2D) -> void:
	## A circle or a mosaic, painted on the ground.
	var region := Hd2d.region_of(painted)
	var across := painted.scale.abs()
	var corner := painted.position + painted.offset * across
	var size := Vector2(region.z, region.w) * across
	var card := MeshInstance3D.new()
	card.mesh = Hd2d.quad()
	card.material_override = Hd2d.card_material(painted)
	(card.material_override as ShaderMaterial).set_shader_parameter("round_off", 0.0)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.transform = Transform3D(Basis(Vector3(size.x / Hd2d.TILE, 0, 0), Vector3(0, 0, -size.y / Hd2d.TILE * Hd2d.GROUND), Vector3.UP), Hd2d.place(corner + Vector2(0, size.y)) + Vector3(0, 0.02, 0))
	add_child(card)


# ── The camera ───────────────────────────────────────────────────────

func _process(delta: float) -> void:
	_clock += delta
	var zoom := _framing.scale.x
	var moved := _framing.position + stage.position * zoom + CENTRE * (zoom - 1.0)
	# What the 2D staging does to the fighters' plane, done by walking there:
	# a point X tiles across it must land on zoom * (centre + 16 X) + offset.
	var near := pow(zoom, WALK)
	var away := _plane / near
	_now_focal = Hd2d.TILE * _rest_scale() * zoom * away
	var per_tile := _now_focal / away
	var walk := -moved * WALK / per_tile + _wander()
	_shift = moved + walk * per_tile
	_eye = Transform3D(_rest.basis, _rest.origin + _rest.basis * Vector3(walk.x, -walk.y, away - _plane))
	lens.frame(_eye, _now_focal, _shift, away)
	_cast()


func _rest_scale() -> float:
	return _focal / _plane / Hd2d.TILE


func _wander() -> Vector2:
	## It is never quite still, and it comes in from the side.
	var calm := ComfortSettings.impact()
	var sway := Vector2(sin(_clock * 0.41), sin(_clock * 0.29 + 1.0)) * SWAY * calm
	var left := 1.0 - clampf(_clock / ENTRANCE_TIME, 0.0, 1.0)
	return sway + ENTRANCE * Vector2(-1, -1) * left * left * left * calm


func ground_at(at: Vector2) -> Vector3:
	## The floor under canvas point `at`, through the camera as it stands now.
	var ray := _eye.basis * Vector3((at.x - CENTRE.x - _shift.x) / _now_focal, -(at.y - CENTRE.y - _shift.y) / _now_focal, -1.0)
	return _eye.origin + ray * (_eye.origin.y / maxf(0.02, -ray.y))


# ── What the fighters do to the stage ────────────────────────────────

func _cast() -> void:
	## A card with each fighter's current frame, seen only by the sun.
	for child in stage.get_children():
		if child is DuelistSprite and not _casters.has(child):
			_casters[child] = null
	for fighter in _casters.keys():
		var caster: MeshInstance3D = _casters[fighter]
		if not is_instance_valid(fighter) or fighter.is_queued_for_deletion():
			if caster != null:
				caster.queue_free()
			_casters.erase(fighter)
			continue
		var shown: Sprite2D = fighter.shown_sprite()
		if shown == null:
			continue
		if caster == null:
			caster = MeshInstance3D.new()
			caster.mesh = Hd2d.quad()
			caster.material_override = Hd2d.card_material(shown)
			caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			add_child(caster)
			_casters[fighter] = caster
		caster.visible = fighter.visible and shown.visible and fighter.modulate.a * shown.modulate.a > 0.4
		var look := caster.material_override as ShaderMaterial
		look.set_shader_parameter("atlas", shown.texture)
		look.set_shader_parameter("region", Hd2d.region_of(shown))
		# In a leap the feet leave the floor line; the shadow stays on it.
		var line := maxf(fighter.position.y, minf(fighter.home_position.y, PresentationLayout.BACK_Y))
		var zoom := _framing.scale.x
		var foot := ground_at((Vector2(fighter.position.x, line) + stage.position) * zoom + _framing.position)
		var unit := zoom * -(_eye.affine_inverse() * foot).z / _now_focal
		# The frame's corners as the 2D game has them, leaning and stretching included.
		var pose := Transform2D(fighter.transform.x, fighter.transform.y, Vector2(0, fighter.position.y - line)) * shown.get_relative_transform_to_parent(fighter)
		var frame := shown.get_rect()
		var left := frame.end.x if shown.flip_h else frame.position.x
		var right := frame.position.x if shown.flip_h else frame.end.x
		var corner := pose * Vector2(left, frame.end.y)
		var along := pose * Vector2(right, frame.end.y) - corner
		var up := pose * Vector2(left, frame.position.y) - corner
		caster.transform = Transform3D(Basis(Vector3(along.x, -along.y, 0) * unit, Vector3(up.x, -up.y, 0) * unit, Vector3.BACK), foot + Vector3(corner.x, -corner.y, 0) * unit)


func rouse(colour: Color) -> void:
	## A foe enters a new phase: a seal in the floor flares, and burns on
	## brighter than before in the new colour.
	if _seal_light <= 0.0:
		return
	_seal_light = minf(_seal_light * 1.5, 2.4)
	_floor_look.set_shader_parameter("seal_colour", colour)
	if _seal_tween != null and _seal_tween.is_valid():
		_seal_tween.kill()
	_seal_tween = create_tween()
	_seal_tween.tween_method(func(value: float) -> void: _floor_look.set_shader_parameter("seal_light", value),
		_seal_light + 3.0 * ComfortSettings.impact(), _seal_light, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func flash(at: Vector2, colour: Color, strength: float, seconds: float) -> void:
	## A heavy blow lights the stage from where it lands (stage coordinates).
	if not GraphicsSettings.lighting() or strength <= 0.0:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var zoom := _framing.scale.x
	_flash.position = ground_at((at + stage.position) * zoom + _framing.position) + Vector3(0, 1.4, 0.5)
	_flash.light_color = colour
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "light_energy", strength * 2.6, 0.05).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_flash, "light_energy", 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
