class_name Hd2dActor
extends Node3D
## Somebody (or a goat) walking the 2D map, as a card in the 3D world. It
## copies whatever its 2D sprite shows, frame by frame.

const SMOOTH := 34.0      # 2D steps land on whole pixels; the eye should not see them here
static var _blob: StandardMaterial3D

var source: Node2D
var at := Vector2.INF     # map pixels
var _sprite: Sprite2D
var _card := MeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _look: ShaderMaterial
var _call: Label3D
var _relief: Callable


static func of(node: Node2D, relief: Callable) -> Hd2dActor:
	var sprite := sprite_in(node)
	if sprite == null:
		return null
	var actor := Hd2dActor.new()
	actor.source = node
	actor._sprite = sprite
	actor._relief = relief
	actor._look = Hd2d.card_material(sprite)
	actor._look.set_shader_parameter("round_off", 0.35)
	actor._card.mesh = Hd2d.quad()
	actor._card.material_override = actor._look
	actor.add_child(actor._card)
	var pool := QuadMesh.new()
	pool.size = Vector2(0.95, 0.62)
	pool.orientation = PlaneMesh.FACE_Y
	actor._shadow.mesh = pool
	actor._shadow.material_override = _contact()
	actor._shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	actor._shadow.position.y = 0.03
	actor.add_child(actor._shadow)
	actor.follow(0.0)
	return actor


static func sprite_in(node: Node2D) -> Sprite2D:
	for child in node.get_children():
		if child is Sprite2D and (child as Sprite2D).texture != null:
			return child
	return null


static func _contact() -> StandardMaterial3D:
	if _blob == null:
		_blob = StandardMaterial3D.new()
		_blob.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blob.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob.albedo_color = Color(0.02, 0.03, 0.06, 0.55)
		_blob.albedo_texture = BattleDepth._soft_dot()
	return _blob


func follow(delta: float) -> bool:
	## False once the 2D node is gone.
	if not is_instance_valid(source) or source.is_queued_for_deletion() or not is_instance_valid(_sprite):
		return false
	var to := (source as OverworldPlayer).glide() if source is OverworldPlayer else source.position
	at = to if at == Vector2.INF or source is OverworldPlayer or at.distance_to(to) > 40.0 else at.lerp(to, 1.0 - exp(-SMOOTH * delta))
	visible = source.visible
	position = Hd2d.place(at, _relief.call(at))
	var across := _sprite.scale.abs()
	var region := Hd2d.region_of(_sprite)
	var wide := region.z * across.x / Hd2d.TILE
	var left := (_sprite.position.x + _sprite.offset.x * across.x) / Hd2d.TILE
	# Below the anchor a boot is nearer the viewer, not under the ground.
	var foot := (_sprite.position.y + (_sprite.offset.y + region.w) * across.y) / Hd2d.TILE
	_card.scale = Vector3(-wide if _sprite.flip_h else wide, region.w * across.y / Hd2d.TILE * Hd2d.UPRIGHT, 1.0)
	_card.position = Vector3(left + (wide if _sprite.flip_h else 0.0), 0.0, foot * Hd2d.GROUND)
	_look.set_shader_parameter("region", region)
	_look.set_shader_parameter("tint", source.modulate * _sprite.modulate)
	_shout()
	return true


func _shout() -> void:
	var label: Label = null
	for child in source.get_children():
		if child is Label and not child.is_queued_for_deletion():
			label = child
	if label == null:
		if _call != null:
			_call.queue_free()
			_call = null
	elif _call == null:
		_call = Label3D.new()
		_call.text = label.text
		_call.modulate = label.get_theme_color("font_color")
		_call.font = label.get_theme_font("font")
		_call.font_size = 96
		_call.pixel_size = 0.011
		_call.outline_size = 24
		_call.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_call.no_depth_test = true
		_call.position = Vector3(0, 2.7, 0)
		add_child(_call)
