extends Node2D
class_name DuelistSprite
## Visual representation of one Duelist in the party battle scene.
## Plays states (idle/attack/hit/defeat/brace/awaken) from the
## generated 24x32 sprite sheets (tools/generate_sprites.py); falls
## back to an original placeholder chip when a build has no sheet.
## Bonded Entities appear as a translucent manifestation behind the
## Duelist, loaded from assets/entities/<id>/idle.png.

signal animation_finished(state: String)

const MANIFEST_PATH := "res://assets/battle/sheet_manifest.json"
# Styles whose clip already turns, leaps or vanishes with the whole body.
const WHOLE_BODY_STYLES := ["whirl", "flurry", "descend", "blink", "glint", "ascend"]
var unit: BattleUnit
var home_position := Vector2.ZERO

var _sprite: Sprite2D
var _base_texture: Texture2D
# The awakened form's own sheet (<record>_awakened.png), worn while the
# awakening lasts. Fighters without one keep their ordinary art and the rim.
var _awake_texture: Texture2D
var _worn_path := ""               # the sheet being drawn from
var _own_path := ""                # his own, once he has worn another's
var _awake_states: Dictionary = {}
var _awake_slots: Dictionary = {}   # move slot -> the clip a move outside the kit plays
var _aliases: Dictionary = {}   # move id -> the clip that stands in for it
var _awake_form := false
var trail_tint := Color(1.0, 0.84, 0.42)   # the Crest's colour, for awakened afterimages
var _sprite_pivot: Node2D   # animates around the character's feet; see _setup_sheet()
var _entity_sprite: Sprite2D
var _manifest: Dictionary = {}
var _has_sheet := false

# Per-instance frame geometry. Defaults match the global manifest's
# generated 24x32 sheets; a sidecar (see below) overrides them per
# character, so an authored hero and a generated placeholder can share
# a battle with no code change.
var _frame_w := 24
var _frame_h := 32
var _states: Dictionary = {}
var _attack_state := "attack"
var _anchor := Vector2(12, 22)   # feet, in frame pixels; see docs/AUTHORED_ART_PIPELINE.md
var _atlas_rect := Rect2()
var _display_scale := 1.0

# Where "feet" sit relative to this node's origin, for the contact shadow
# and highlight rings. The legacy placeholder sheets draw centered with a
# hand-tuned -10 offset, so their floor sits a few px below origin; a
# sidecar's anchor is exact, so its floor point IS the origin.
var _feet_y := 6.0
var _state := "idle"
var _frame := 0
var _frame_clock := 0.0
var _frame_rate_scale := 1.0
var _holding := false   # a non-looping animation finished; hold last frame
var _play_serial := 0   # bumped by play(); a hit-stop never overrides a newer state
var _columns := 0       # frame grid width; 0 = a single row
var _entity_clock := 0.0
var _entity_frame := 0
var _entity_frame_count := 2
var _entity_fps := 1.67
var _entity_states: Dictionary = {}
var _entity_state := "idle"
var _tween: Tween
var _pivot_tween: Tween   # squash/stretch/rotation on _sprite_pivot; see play()

# Target-highlighting (Phase 4). Kept independent of _tween/_state so a
# combat animation (attack/hit/defeat) never fights a highlight, and a
# highlight change never interrupts a combat animation.
var _highlight_kind := ""   # "", "selected" (gold, the acting unit), "target" (violet)
var _highlight_tween: Tween
var _ring_bob := 0.0
var _confirm_flash_t := 0.0
var _confirm_tween: Tween
# Silhouette rim (guard_rim.gdshader): Brace's steel guard, Awaken's gold
# surge, Hex's violet taint. One material per sprite; presentation only.
const RIM_GUARD := Color(0.62, 0.82, 1.0, 0.95)
const RIM_AWAKE := Color(1.0, 0.84, 0.42, 0.9)
const RIM_HEX := Color(0.74, 0.48, 1.0, 0.75)
const RIM_THREAT := Color(1.0, 0.42, 0.3, 0.9)
const RIM_EVASIVE := Color(0.55, 1.0, 0.68, 0.8)
const RIM_DEFLECT := Color(0.6, 0.85, 1.0, 1.0)
var _aura_clock := 0.0   # awakened units shed rising motes (bounded, presentation only)
var _rim: ShaderMaterial
var _shadow_texture: Texture2D   # soft contact shadow (see _draw_contact_shadow)
var _rim_tween: Tween
var _rim_kind := ""        # the steady rim now shown: "", "guard", "awake", "hex"
var rim_strength := 0.0:
	set(value):
		rim_strength = value
		if _rim != null: _rim.set_shader_parameter("rim_strength", value)


static func sheet_path_for(key: String) -> String:
	if key == "":
		return ""
	for candidate in [
		"res://assets/characters/%s/battle.png" % key,
		"res://assets/enemies/%s/battle.png" % key,
	]:
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


func configure(unit_: BattleUnit, home: Vector2) -> void:
	unit = unit_
	home_position = home
	position = home
	_load_manifest()
	_setup_sheet()
	_setup_entity()
	trail_tint = BattlePresentation.palette_accent(unit)
	refresh()


func _load_manifest() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var json := JSON.new()
	if json.parse(FileAccess.open(MANIFEST_PATH, FileAccess.READ).get_as_text()) == OK:
		_manifest = json.data


func _setup_sheet() -> void:
	var record := CharacterPresentation.record_for(unit.sprite_key())
	if not record.is_empty():
		_setup_registered_sprite(record)
		return
	var path := sheet_path_for(unit.sprite_key())
	if path == "":
		push_error("DuelistSprite: required art missing for " + unit.sprite_key())
		return
	var sidecar := _load_sidecar(path)
	if sidecar.is_empty() and _manifest.is_empty():
		return  # no per-character layout and no global fallback to size against
	_sprite = Sprite2D.new()
	_sprite.texture = load(path)
	_sprite.region_enabled = true
	if not sidecar.is_empty():
		_frame_w = int(sidecar.get("frame_width", _frame_w))
		_frame_h = int(sidecar.get("frame_height", _frame_h))
		_states = sidecar.get("states", {})
		var a: Array = sidecar.get("anchor", [_frame_w / 2.0, _frame_h])
		_anchor = Vector2(a[0], a[1])
		# Sidecar art is anchored explicitly, so draw it unscaled from its
		# own top-left rather than the placeholder sheets' centered pivot.
		_sprite.centered = false
		_sprite.position = -_anchor
		_feet_y = 0.0
	else:
		_frame_w = int(_manifest.get("frame_width", 24))
		_frame_h = int(_manifest.get("frame_height", 32))
		_states = _manifest.get("states", {})
		_sprite.position = Vector2(0, -10)  # feet roughly on home position
	# A single authored frame has no attack/hit/defeat art of its own, so
	# combat states are sold with motion instead: squash/stretch/rotation
	# tweened on the art alone, never on `self`, so the contact shadow and
	# highlight rings — drawn in this node's own _draw() — stay flat on
	# the ground instead of tilting with the character. Rotating/scaling
	# `_sprite` directly would pivot around its top-left corner (its own
	# node origin under centered=false); wrapping it in a pivot placed at
	# `self`'s origin — which staging already puts at the character's
	# feet — makes those transforms pivot there instead.
	_sprite_pivot = Node2D.new()
	add_child(_sprite_pivot)
	_sprite_pivot.add_child(_sprite)
	var native_facing := str(sidecar.get("native_facing", "right"))
	_sprite.flip_h = PresentationLayout.needs_flip(native_facing, unit.team)
	if not sidecar.is_empty():
		_sprite.position = -PresentationLayout.mirrored_anchor(_anchor, _frame_w, _sprite.flip_h)
	_has_sheet = true
	_apply_frame()


static func battle_scale(manifest: Dictionary, record: Dictionary, anchor_y: float) -> float:
	## The visible body (head to foot anchor, measured by
	## tools/audit_character_scale.py) is drawn at battle_body_display, so a
	## sheet with extra headroom is not drawn smaller than the cast. Records
	## without a measurement keep the old foot-anchor divisor.
	if record.has("battle_body_height") and manifest.has("battle_body_display"):
		return float(manifest.battle_body_display) / maxf(1.0, float(record.battle_body_height))
	return float(manifest.get("display_height", 44)) / maxf(1.0, anchor_y)


func _setup_animated_sprite(record: Dictionary) -> bool:
	## Authored battle animation (tools/build_battle_sheets.py): a frame grid
	## with idle/attack/hit/defeat states, scaled by its measured body height.
	var path := str(record.get("battle_sheet", ""))
	var sidecar := VisualAsset.sidecar_for(path) if path != "" else {}
	if sidecar.is_empty() or not ResourceLoader.exists(path):
		return false
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.region_enabled = true
	_sprite.region_filter_clip_enabled = true
	_sprite.centered = false
	_wear(path, sidecar)
	_attach_rim()
	_sprite_pivot = Node2D.new()
	add_child(_sprite_pivot)
	_sprite_pivot.add_child(_sprite)
	_feet_y = 0.0
	_has_sheet = true
	_apply_frame()
	return true


func _wear(path: String, sidecar: Dictionary) -> void:
	## The sheet this Duelist is drawn from: its own, or for a while another
	## form's (an unsettled Crest gives Kai back his old one).
	_worn_path = path
	_frame_w = int(sidecar.frame_width)
	_frame_h = int(sidecar.frame_height)
	_columns = int(sidecar.get("columns", 0))
	_states = sidecar.states.duplicate()
	_states.merge(sidecar.get("borrowed", {}))   # clips made of frames it already has
	_anchor = Vector2(sidecar.anchor[0], sidecar.anchor[1])
	var manifest := CharacterPresentation.manifest()
	_display_scale = float(manifest.get("battle_body_display", 39)) / maxf(1.0, float(sidecar.body_height))
	# Beasts and Riven constructs are drawn at their own size, not a person's.
	_display_scale *= float(sidecar.get("size", 1.0))
	_sprite.texture = load(path)
	_base_texture = _sprite.texture
	_aliases = sidecar.get("aliases", {})
	var awake_path := path.replace(".png", "_awakened.png")
	var awake := VisualAsset.sidecar_for(awake_path)
	_awake_texture = null
	_awake_states = {}
	_awake_slots = {}
	if not awake.is_empty() and ResourceLoader.exists(awake_path):
		_awake_texture = load(awake_path)
		_awake_states = awake.states.duplicate(true)
		for state: Dictionary in _awake_states.values():
			state["awakened"] = true
		_awake_slots = awake.get("slots", {})
	_sprite.flip_h = PresentationLayout.needs_flip(str(sidecar.get("native_facing", "right")), unit.team)
	_sprite.scale = Vector2.ONE * _display_scale
	_sprite.position = -PresentationLayout.mirrored_anchor(_anchor, _frame_w, _sprite.flip_h) * _display_scale


func _dress() -> void:
	## Out of his own clothes while another form's Crest is his, and back.
	if _own_path == "" and not unit.surge_return.is_empty():
		_own_path = _worn_path
	if _own_path == "":
		return
	var path := _own_path
	if not unit.surge_return.is_empty():
		path = str(CharacterPresentation.record_for(str(unit.surge_return.looks)).get("battle_sheet", path))
	if path == _worn_path:
		return
	_awake_form = false
	_frame = 0
	_frame_clock = 0.0
	_wear(path, VisualAsset.sidecar_for(path))
	_apply_frame()


func _shed_aura_mote() -> void:
	## One rising spark of the Crest's light; frees itself.
	var mote := Polygon2D.new()
	var r := randf_range(0.8, 1.5)
	mote.polygon = PackedVector2Array([Vector2(0, -r * 1.6), Vector2(r, 0), Vector2(0, r * 1.6), Vector2(-r, 0)])
	mote.color = Color(trail_tint.lightened(0.35) if _awake_form else RIM_AWAKE, 0.9)
	var material := CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mote.material = material
	mote.position = Vector2(randf_range(-9.0, 9.0), randf_range(-26.0, -4.0))
	mote.z_index = 2
	add_child(mote)
	var tween := mote.create_tween()
	tween.tween_property(mote, "position:y", mote.position.y - 14.0, 0.7).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mote, "modulate:a", 0.0, 0.7)
	tween.tween_callback(mote.queue_free)


func _attach_rim() -> void:
	_rim = ShaderMaterial.new()
	_rim.shader = load("res://scripts/battle/guard_rim.gdshader")
	# About one layout pixel of rim, whatever the sheet's resolution.
	_rim.set_shader_parameter("rim_texels", clampf(1.1 / maxf(0.01, _display_scale), 1.0, 12.0))
	_rim.set_shader_parameter("rim_strength", 0.0)
	_sprite.material = _rim


func has_rim() -> bool:
	return _rim != null


func rim_kind() -> String:
	return _rim_kind


func _tween_rim(target: float, color: Color, seconds: float, peak := -1.0) -> void:
	## Fades the rim to `target` (optionally flashing to `peak` first).
	if _rim == null:
		return
	if _rim_tween != null and _rim_tween.is_valid():
		_rim_tween.kill()
	_rim.set_shader_parameter("rim_color", color)
	_rim_tween = create_tween()
	if peak >= 0.0:
		_rim_tween.tween_property(self, "rim_strength", peak, 0.06).set_ease(Tween.EASE_OUT)
	_rim_tween.tween_property(self, "rim_strength", target, seconds).set_trans(Tween.TRANS_SINE)


func _awake_rim() -> Color:
	## The transformed body already shines: its rim takes the Crest's colour.
	return Color(trail_tint.lightened(0.3), 0.9) if _awake_form else RIM_AWAKE


func guard_contact() -> void:
	## A blow lands on Brace: a hard bright flash along the silhouette.
	_tween_rim(0.45 if _rim_kind == "guard" else 0.0, RIM_GUARD, 0.22, 1.35)


func sync_status_rim() -> void:
	## The steady rim follows the unit's state: Brace first, then Awaken,
	## then Hex. Cleared on defeat and whenever the state lapses.
	if _rim == null or unit == null:
		return
	var kind := ""
	if unit.is_alive():
		if not unit.pending.is_empty():
			kind = "threat"   # a telegraph is coiled: the caster burns until release
		elif unit.is_braced():
			kind = "guard"
		elif unit.has_status("deflecting"):
			kind = "deflect"
		elif unit.awakening_active() and not unit.surge_unseen:
			kind = "awake"
		elif unit.has_status("hexed"):
			kind = "hex"
		elif unit.has_status("evasive"):
			kind = "evasive"
	if kind == _rim_kind:
		return
	var was := _rim_kind
	_rim_kind = kind
	match kind:
		"threat": _tween_rim(0.38, RIM_THREAT, 0.2, 1.1)
		"guard": _tween_rim(0.4, RIM_GUARD, 0.18, 1.1 if was != "guard" else -1.0)
		"awake": _tween_rim(0.22 if _awake_form else 0.4, _awake_rim(), 0.25, 1.0)
		"hex": _tween_rim(0.28, RIM_HEX, 0.25)
		"deflect": _tween_rim(0.5, RIM_DEFLECT, 0.2, 1.2)
		"evasive": _tween_rim(0.3, RIM_EVASIVE, 0.25, 0.8)
		_: _tween_rim(0.0, RIM_GUARD if was == "guard" else (_awake_rim() if was == "awake" else RIM_HEX), 0.22)


func state_frames(state: String) -> Dictionary:
	## The frames of `state` in the form now worn: the awakened sheet first
	## while Awakened, then the fighter's own.
	if _awake_form and _awake_states.has(state):
		return _awake_states[state]
	return _states.get(state, {})


func has_frames(state: String) -> bool:
	## True when the art itself animates this state; tweens then only add
	## secondary motion (lunge, knockback, flash), never squash or topple.
	return int(state_frames(state).get("count", 1)) > 1


func attack_state_for(move_id: String) -> String:
	## A move's own clip; else the clip its sheet names for it; else "attack".
	## The awakened form keeps to its own clips, so it never changes clothes.
	if _awake_form:
		if _awake_states.has(move_id) and move_id not in ["", "idle", "hit"]:
			return move_id
		var slot := str(GameData.get_move(move_id).get("slot", "basic")) if GameData.has_move(move_id) else "basic"
		return str(_awake_slots.get(slot, _awake_slots.get("basic", "attack")))
	for name: String in [move_id, str(_aliases.get(move_id, ""))]:
		if name not in ["", "idle", "hit", "defeat"] and has_frames(name):
			return name
	return "attack"


func is_awakened_form() -> bool:
	return _awake_form


func set_awakened_form(on: bool) -> void:
	## Swap to (or from) the awakened sheet. The transformation clip turns it
	## on; refresh() turns it off when the awakening lapses.
	on = on and not _awake_states.is_empty()
	if on == _awake_form:
		return
	_awake_form = on
	_frame = 0
	_frame_clock = 0.0
	if _has_sheet:
		_apply_frame()


func contact_time(move_id := "") -> float:
	## Seconds from the start of "attack" to the frame where the blow lands
	## (0 for art without authored attack frames).
	return clip_contact(attack_state_for(move_id))


func clip_contact(state: String) -> float:
	if not has_frames(state):
		return 0.0
	var attack := state_frames(state)
	return float(attack.get("contact", 0)) / maxf(1.0, float(attack.get("fps", 12)))


func _setup_registered_sprite(record: Dictionary) -> void:
	if _setup_animated_sprite(record):
		return
	var texture := CharacterPresentation.atlas(record)
	if texture == null:
		return
	_atlas_rect = CharacterPresentation.rect(record.battle_rect)
	_frame_w = int(_atlas_rect.size.x)
	_frame_h = int(_atlas_rect.size.y)
	_anchor = Vector2(record.foot_anchor[0], record.foot_anchor[1])
	_display_scale = battle_scale(CharacterPresentation.manifest(), record, _anchor.y)
	_states = {"idle": {"start": 0, "count": 1, "fps": 2, "loop": true}}
	_sprite = Sprite2D.new()
	_sprite.texture = texture
	_sprite.material = CharacterPresentation.key_material(record)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.region_enabled = true
	_sprite.region_filter_clip_enabled = true
	_sprite.centered = false
	_sprite.flip_h = PresentationLayout.needs_flip(str(CharacterPresentation.manifest().native_facing), unit.team)
	_sprite.scale = Vector2.ONE * _display_scale
	_sprite.position = -PresentationLayout.mirrored_anchor(_anchor, _frame_w, _sprite.flip_h) * _display_scale
	_sprite_pivot = Node2D.new()
	add_child(_sprite_pivot)
	_sprite_pivot.add_child(_sprite)
	_feet_y = 0.0
	_has_sheet = true
	_apply_frame()


func _load_sidecar(sheet_path: String) -> Dictionary:
	## An authored sheet's layout lives beside it as <name>.json
	## (battle.png -> battle.json). Absent entirely for the generated
	## placeholder sheets, which size against the global manifest instead.
	var sidecar_path := sheet_path.get_basename() + ".json"
	if not FileAccess.file_exists(sidecar_path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.open(sidecar_path, FileAccess.READ).get_as_text()) != OK:
		push_warning("DuelistSprite: malformed sidecar %s" % sidecar_path)
		return {}
	return json.data


func _setup_entity() -> void:
	if unit.entity_record.is_empty():
		return
	var path := "res://assets/entities/%s/idle.png" % unit.entity_id
	if not ResourceLoader.exists(path):
		return
	_entity_sprite = Sprite2D.new()
	_entity_sprite.texture = load(path)
	var sidecar := VisualAsset.sidecar_for(path)
	var frame_size := VisualAsset.positive_size(sidecar, Vector2i(32, 32))
	var entity_anchor := VisualAsset.anchor(sidecar, Vector2(frame_size.x / 2.0, frame_size.y))
	_entity_frame_count = maxi(1, int(sidecar.get("frame_count", 2)))
	_entity_fps = maxf(0.1, float(sidecar.get("fps", 1.67)))
	_entity_states = sidecar.get("states", {})
	_entity_sprite.region_enabled = true
	_entity_sprite.region_rect = Rect2(Vector2.ZERO, frame_size)
	_entity_sprite.centered = false
	_entity_sprite.offset = -entity_anchor
	# Tucked just behind its own bearer (formation slots are ~42 px apart, so
	# the old 24 px offset put a companion beside the neighbouring ally). An
	# enemy's companion sits a step farther back so the bearer never hides it.
	var default_offset := Vector2(-13, -7) if unit.team == "player" else Vector2(22, -5)
	# A sidecar's stage_offset is authored for the player side (+x toward the
	# enemy); enemy bearers mirror it so the companion keeps its place.
	var raw_offset = sidecar.get("stage_offset", null)
	if raw_offset is Array and raw_offset.size() == 2:
		var side := 1.0 if unit.team == "player" else -1.0
		_entity_sprite.position = Vector2(float(raw_offset[0]) * side, float(raw_offset[1]))
	else:
		_entity_sprite.position = default_offset
	# A companion placed at its bearer's feet (below the floor anchor) is in
	# front of them; one tucked behind draws behind.
	_entity_sprite.z_index = 1 if _entity_sprite.position.y > 0.0 else -1
	if sidecar.has("display_height"):
		# Painted HD art: scale to its display height, face the opponent and
		# draw as a solid companion rather than an additive apparition.
		_entity_sprite.scale = Vector2.ONE * float(sidecar.display_height) / float(frame_size.y)
		_entity_sprite.flip_h = str(sidecar.get("native_facing", "right")) != ("right" if unit.team == "player" else "left")
		if _entity_sprite.flip_h:
			_entity_sprite.offset.x = entity_anchor.x - frame_size.x
		_entity_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_entity_sprite.region_filter_clip_enabled = true
		_entity_sprite.modulate = Color(1, 1, 1, 0.92)
	else:
		# Legacy small sheets read as an additive, softly filtered spirit.
		_entity_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_entity_sprite.region_filter_clip_enabled = true
		var spirit := CanvasItemMaterial.new()
		spirit.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_entity_sprite.material = spirit
		_entity_sprite.modulate = Color(1, 1, 1, 0.62)
	add_child(_entity_sprite)


func _process(delta: float) -> void:
	if _rim_kind == "awake" and GraphicsSettings.lighting() and is_inside_tree():
		_aura_clock += delta
		if _aura_clock >= 0.22:
			_aura_clock = 0.0
			_shed_aura_mote()
	if _entity_sprite != null:
		_entity_clock += delta
		var entity_step := 1.0 / _entity_fps
		if _entity_clock >= entity_step:
			var elapsed_frames := floori(_entity_clock / entity_step)
			_entity_clock = fmod(_entity_clock, entity_step)
			var frame_width := _entity_sprite.region_rect.size.x
			var state: Dictionary = _entity_states.get(_entity_state, _entity_states.get("idle", {}))
			var start := int(state.get("start", 0))
			var count := maxi(1, int(state.get("count", _entity_frame_count)))
			_entity_frame = (_entity_frame + elapsed_frames) % count
			_entity_sprite.region_rect.position.x = (start + _entity_frame) * frame_width

	if not _has_sheet or _holding:
		return
	var state: Dictionary = _effective_state(_state)
	if state.is_empty():
		return
	_frame_clock += delta * _frame_rate_scale
	var count := int(state.get("count", 1))
	var previous := _frame
	while _frame < count and _frame_clock >= _frame_step(state):
		_frame_clock -= _frame_step(state)
		_frame += 1
	if _frame == previous:
		return
	if _frame >= count:
		if bool(state.get("loop", false)):
			var step := _frame_step(state)
			_frame = floori(_frame_clock / step) % count
			_frame_clock = fmod(_frame_clock, step)
		else:
			_frame = int(state.get("count", 1)) - 1
			if _state == "defeat":
				_holding = true  # stay collapsed
				animation_finished.emit("defeat")
			elif _state == "victory":
				_holding = true  # the fight is over; nobody goes back on guard
				animation_finished.emit("victory")
			elif _state == "brace" and unit != null and unit.is_braced():
				_holding = true  # hold the raised guard for as long as Brace lasts
				animation_finished.emit("brace")
			else:
				var finished := _state
				_state = "idle"
				_frame_rate_scale = 1.0
				_frame = 0
				animation_finished.emit(finished)
	_apply_frame()


func _frame_step(state: Dictionary) -> float:
	return 1.0 / maxf(1.0, float(state.get("fps", 4)))


func _apply_frame() -> void:
	if not _has_sheet:
		return
	if _atlas_rect.has_area():
		_sprite.region_rect = _atlas_rect
		return
	var state: Dictionary = _effective_state(_state)
	var index := int(state.get("start", 0)) + _frame
	if state.has("frames"):
		index = int(state.frames[mini(_frame, state.frames.size() - 1)])
	if _columns > 0:
		_sprite.texture = _awake_texture if state.has("awakened") else _base_texture
		_sprite.region_rect = Rect2((index % _columns) * _frame_w, (index / _columns) * _frame_h, _frame_w, _frame_h)
	else:
		_sprite.region_rect = Rect2(index * _frame_w, 0, _frame_w, _frame_h)
	if _rim != null:
		var r := _sprite.region_rect
		_rim.set_shader_parameter("region", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))


func _effective_state(name: String) -> Dictionary:
	## A sheet that only authors some states (an idle-only single-frame
	## sheet, say) falls back to "idle" for the rest, per
	## docs/AUTHORED_ART_PIPELINE.md, rather than freezing on whatever
	## frame happened to be on screen or erroring out.
	if name == "attack" and not state_frames(_attack_state).is_empty():
		return state_frames(_attack_state)
	if not state_frames(name).is_empty():
		return state_frames(name)
	return state_frames("idle")


func refresh() -> void:
	visible = unit == null or unit.is_alive() or _state == "defeat"
	if _state == "brace" and unit != null and not unit.is_braced():
		_release_brace()
	if _state in ["idle", "brace"] and unit != null and not unit.surge_unseen:
		_dress()
		set_awakened_form(unit.awakening_active())
	sync_status_rim()
	queue_redraw()


func _release_brace() -> void:
	## Brace has lapsed (round end, a new action, defeat): drop the guard and
	## stand back up from the held crouch.
	_state = "idle" if unit == null or unit.is_alive() else _state
	_holding = false
	_frame = 0
	_frame_clock = 0.0
	if _sprite_pivot != null:
		if _pivot_tween != null and _pivot_tween.is_valid():
			_pivot_tween.kill()
		_pivot_tween = create_tween()
		_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE)
	_apply_frame()


func effect_origin() -> Vector2:
	## Screen-space origin above the feet for VFX and combat floats. This remains
	## correct for any authored frame because `_anchor` owns its geometry.
	return position + Vector2(0, -maxf(12.0, _anchor.y * _display_scale * 0.55))


func play_entity_state(state: String) -> void:
	if _entity_sprite == null:
		return
	_entity_state = state if _entity_states.has(state) else "idle"
	_entity_frame = 0
	var visual: Dictionary = _entity_states.get(_entity_state, {})
	_entity_fps = maxf(0.1, float(visual.get("fps", _entity_fps)))
	var start := int(visual.get("start", 0))
	_entity_sprite.region_rect.position.x = start * _entity_sprite.region_rect.size.x
	# Entities briefly step forward for emphasis, then return to a subordinate idle.
	_entity_sprite.modulate.a = 1.0 if state in ["appear", "hit", "awaken"] else 0.72
	if state != "idle":
		var tween := create_tween()
		tween.tween_interval(clampf(float(visual.get("duration", 0.32)), 0.08, 0.8))
		tween.tween_callback(play_entity_state.bind("idle"))


func set_highlighted(kind: String) -> void:
	## "" clears, "selected" marks the acting unit (gold), "target" marks
	## the current target during selection (violet). Drives a small
	## looping bob so a locked-in ring reads as "active", not static.
	if _highlight_kind == kind:
		return
	_highlight_kind = kind
	if is_instance_valid(_highlight_tween):
		_highlight_tween.kill()
	if kind == "":
		_ring_bob = 0.0
	else:
		_highlight_tween = create_tween().set_loops()
		_highlight_tween.tween_method(_set_ring_bob, 0.0, -1.5, 0.5)
		_highlight_tween.tween_method(_set_ring_bob, -1.5, 0.0, 0.5)
	queue_redraw()


func clear_highlight() -> void:
	set_highlighted("")


func _set_ring_bob(value: float) -> void:
	_ring_bob = value
	queue_redraw()


func flash_confirm() -> void:
	## A brief brighter pop on the confirmed target, independent of the
	## ring state above: the controller opens the next unit's menu (or
	## the round preview) on the very next call, which synchronously
	## clears _highlight_kind. If the flash shared that state it would
	## be killed before a single frame rendered it, so it gets its own
	## tweened value that nothing else touches.
	if is_instance_valid(_confirm_tween):
		_confirm_tween.kill()
	_confirm_flash_t = 1.0
	_confirm_tween = create_tween()
	_confirm_tween.tween_method(_set_confirm_flash, 1.0, 0.0, 0.22)


func _set_confirm_flash(value: float) -> void:
	_confirm_flash_t = value
	queue_redraw()


func hit_stop(duration: float) -> void:
	## Freeze this combatant's current motion (mid-strike) for `duration`.
	var running: Array = []
	for tween in [_tween, _pivot_tween]:
		if tween != null and tween.is_running():
			tween.pause()
			running.append(tween)
	var frozen := _holding
	var serial := _play_serial
	_holding = true
	await get_tree().create_timer(duration).timeout
	if serial != _play_serial:
		return  # a new state started during the freeze; it owns the motion now
	_holding = frozen
	for tween in running:
		if is_instance_valid(tween) and tween.is_valid():
			tween.play()


func contact_flash(duration: float) -> void:
	## The contact frame: a hard white pop on the art alone, before the hit.
	if _sprite == null:
		return
	_sprite.self_modulate = Color(2.2, 2.2, 2.2)
	await get_tree().create_timer(duration).timeout
	if is_instance_valid(_sprite):
		_sprite.self_modulate = Color.WHITE


func play(state: String, motion := Vector2.ZERO, contact := 0.0, style := "strike", move_id := "", heavy := false) -> void:
	if state == "awaken":
		_dress()
		set_awakened_form(true)   # its clip begins in the old clothes
	_attack_state = attack_state_for(move_id) if state == "attack" else "attack"
	_play_serial += 1
	_state = state
	_frame = 0
	_frame_clock = 0.0
	var authored_contact := contact_time(move_id) if state == "attack" else 0.0
	_frame_rate_scale = authored_contact / contact if authored_contact > 0.0 and contact > 0.0 else 1.0
	_holding = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _pivot_tween != null and _pivot_tween.is_valid():
		_pivot_tween.kill()
	# A leftover highlight bob must never fight a combat animation's own
	# position/modulate tween.
	if is_instance_valid(_highlight_tween):
		_highlight_tween.kill()
		_ring_bob = 0.0
	if state == "guard_impact" and has_frames("brace") and unit != null and unit.is_braced():
		# A blow on a held guard keeps the raised-guard pose on screen.
		_state = "brace"
		_frame = int(state_frames("brace").get("count", 1)) - 1
		_holding = true
	if state == "defeat":
		sync_status_rim()   # whatever was lit goes dark with the unit
	if _has_sheet:
		_apply_frame()
		# Every state starts from a clean pivot transform, whatever the
		# previous state left it at (brace's held crouch, in particular,
		# would otherwise leak into the next unrelated animation).
		if _sprite_pivot != null:
			_sprite_pivot.z_index = 0
			_sprite_pivot.scale = Vector2.ONE
			_sprite_pivot.rotation = 0.0
		# Single-frame art has no attack/hit/defeat pose of its own, so
		# these states are sold with motion instead: a position/modulate
		# tween on `self` (unchanged from before) plus squash, stretch and
		# rotation on `_sprite_pivot`, which pivots at the character's
		# feet rather than the sprite's own top-left corner (see
		# _setup_sheet()) — so a "lean" or "topple" reads as the body
		# moving, not the art sliding around inside its own frame.
		var lean := 1.0 if unit.team == "player" else -1.0   # attacks lean toward the enemy side
		match state:
			"attack":
				_animate_attack(motion, contact, style, heavy)
			"hit":
				var knockback := motion if motion != Vector2.ZERO else Vector2(-3.0 * lean, 0)
				_tween = create_tween()
				_tween.tween_property(self, "modulate", Color(1, 0.55, 0.55), 0.07)
				_tween.parallel().tween_property(self, "position", home_position + knockback, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_tween.tween_property(self, "modulate", Color.WHITE, 0.15)
				_tween.parallel().tween_property(self, "position", home_position, 0.16)
				if _sprite_pivot != null and not has_frames("hit"):
					_pivot_tween = create_tween()
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(1.12, 0.85), 0.05)
					_pivot_tween.parallel().tween_property(_sprite_pivot, "rotation", deg_to_rad(-10.0 * lean), 0.05)
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2.ONE, 0.17)
					_pivot_tween.parallel().tween_property(_sprite_pivot, "rotation", 0.0, 0.17)
			"dodge", "guard_impact":
				_animate_evade_or_guard(motion, state == "guard_impact")
			"defeat":
				_tween = create_tween()
				_tween.tween_property(self, "modulate", Color(0.6, 0.55, 0.6), 0.4)
				# A collapse, not just a colour fade: the unit topples and
				# sinks, and — unlike the other states — this pose is left
				# in place (defeat never springs back to idle).
				if not has_frames("defeat"):
					_tween.parallel().tween_property(self, "position", home_position + Vector2(0, 4), 0.4)
				if _sprite_pivot != null and not has_frames("defeat"):
					_pivot_tween = create_tween()
					_pivot_tween.tween_property(_sprite_pivot, "rotation", deg_to_rad(78.0 * lean), 0.4)
					_pivot_tween.parallel().tween_property(_sprite_pivot, "scale", Vector2(0.88, 0.82), 0.4)
			"brace":
				# Plant, then raise the guard: a short dip into the feet, a
				# set back toward the own side, then a held stance until
				# Brace lapses (refresh() releases it). Authored brace
				# frames carry the raised weapon; tweens only add weight.
				var back := Vector2(-2.5 * lean, 0.0)
				_tween = create_tween().set_trans(Tween.TRANS_QUAD)
				_tween.tween_property(self, "position", home_position + Vector2(0, 2.0), 0.07).set_ease(Tween.EASE_OUT)
				_tween.tween_property(self, "position", home_position + back, 0.12).set_ease(Tween.EASE_OUT)
				_tween.tween_property(self, "position", home_position, 0.2).set_ease(Tween.EASE_IN_OUT)
				if _sprite_pivot != null:
					_pivot_tween = create_tween()
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(1.06, 0.88), 0.07)
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(0.96, 0.97) if has_frames("brace") else Vector2(0.93, 0.95), 0.14)
				_rim_kind = ""   # re-arm the steady rim with its confirming flash
				get_tree().create_timer(0.16).timeout.connect(sync_status_rim)
			"item":
				# A quick lift of the item, then back into stance; a green
				# rim pulse says the item took.
				_tween = create_tween().set_trans(Tween.TRANS_SINE)
				_tween.tween_property(self, "position", home_position + Vector2(0, -3), 0.1)
				_tween.tween_property(self, "position", home_position, 0.14)
				_tween_rim(0.0, Color(0.55, 0.95, 0.6, 0.9), 0.3, 0.9)
				_rim_kind = ""
				get_tree().create_timer(0.32).timeout.connect(sync_status_rim)
			"charge", "phase":
				_animate_boss_tell(style, lean, state == "phase")
			"intercept":
				_tween = create_tween().set_trans(Tween.TRANS_QUAD)
				_tween.tween_property(self, "position", home_position + motion, 0.13).set_ease(Tween.EASE_OUT)
				_tween.tween_interval(maxf(0.12, contact))
				_tween.tween_property(self, "position", home_position, 0.18)
				if _sprite_pivot != null:
					_pivot_tween = create_tween()
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(1.10, 0.88), 0.13)
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2.ONE, maxf(0.12, contact) + 0.18)
			"awaken":
				_tween_rim(0.22 if _awake_form else 0.4, _awake_rim(), 0.45, 1.3)
				_rim_kind = "awake"
				var lifts := {"warrior": Vector2(0, -5), "guardian": Vector2(0, 1),
					"assassin": Vector2(-6 * lean, -4), "mage": Vector2(0, -8),
					"sorcerer": Vector2(0, -12)}
				var lift: Vector2 = lifts.get(unit.class_id, Vector2(0, -3))
				_tween = create_tween()
				_tween.tween_property(self, "position", home_position + lift, 0.12)
				_tween.tween_property(self, "position", home_position, 0.18)
				if _sprite_pivot != null:
					_pivot_tween = create_tween()
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(1.18, 1.18), 0.14)
					_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2.ONE, 0.22)
		return
	# Placeholder path (no sheet available for this build).
	match state:
		"attack":
			_animate_attack(motion, contact, style, heavy)
			_tween.tween_callback(_emit_done.bind("attack"))
		"dodge", "guard_impact":
			_animate_evade_or_guard(motion, state == "guard_impact")
			_tween.tween_callback(_emit_done.bind(state))
		"hit":
			_tween = create_tween()
			_tween.tween_property(self, "modulate", Color(1, 0.4, 0.4), 0.06)
			_tween.tween_property(self, "modulate", Color.WHITE, 0.12)
			_tween.tween_callback(_emit_done.bind("hit"))
		"defeat":
			_tween = create_tween()
			_tween.tween_property(self, "modulate", Color(0.4, 0.4, 0.5, 0.0), 0.35)
			_tween.tween_callback(_emit_done.bind("defeat"))
		_:
			refresh()
			_emit_done.call_deferred(state)
	queue_redraw()


func _animate_attack(motion: Vector2, contact: float, style: String, heavy: bool) -> void:
	if motion == Vector2.ZERO and contact <= 0.0:
		motion = Vector2(6 if unit.team == "player" else -6, 0)
	var windup := contact if contact > 0.0 else maxf(contact_time(), 0.10)
	var facing := 1.0 if unit.team == "player" else -1.0
	var anticipation := 0.31
	var load_pose := Vector2(-facing * 5.0, 1.0)
	var waypoint := motion * 0.73
	var follow := Vector2(facing * 3.0, 0)
	var recovery := 0.24
	match style:
		"rush":
			anticipation = 0.22
			load_pose = Vector2(-facing * 10.0, 4)
			waypoint = motion * 0.51 + Vector2(0, 2)
			follow = Vector2(facing * 7, 2)
			recovery = 0.36
		"bow":
			anticipation = 0.52
			load_pose = Vector2(-facing * 7.0, 2)
			waypoint = Vector2(-facing * 5.0, 0)
			follow = Vector2(-facing * 2.0, 0)
		"storm":
			anticipation = 0.48
			load_pose = Vector2(-facing * 3.0, 1)
			waypoint = Vector2(facing * 2.0, -13)
			follow = Vector2(0, 4)
			recovery = 0.34
		"pounce":
			anticipation = 0.53
			load_pose = Vector2(-facing * 7.0, 5)
			waypoint = motion * 0.66 + Vector2(0, -24)
			follow = Vector2(facing * 6, 5)
			recovery = 0.38
		"requiem":
			anticipation = 0.57
			load_pose = Vector2(0, -9)
			waypoint = Vector2(0, -16)
			follow = Vector2(0, 6)
			recovery = 0.38
		"fracture":
			anticipation = 0.56
			load_pose = Vector2(-facing * 7.0, 0)
			waypoint = motion * 0.29 + Vector2(0, -8)
			follow = Vector2(facing * 5, 3)
			recovery = 0.34
		"slam":
			anticipation = 0.36
			load_pose = Vector2(-facing * 6.0, 3)
			waypoint = motion * 0.83 + Vector2(0, -13)
			follow = Vector2(0, 4)
			recovery = 0.35
		"surge":
			anticipation = 0.46
			load_pose = Vector2(-facing * 2.0, 2)
			waypoint = Vector2(-facing * 3.0, -5)
			follow = Vector2(-facing * 5.0, 2)
			recovery = 0.31
		"cleave":
			load_pose = Vector2(-facing * 9.0, 3)
			waypoint += Vector2(0, -4)
			follow = Vector2(facing * 5.0, 3)
			recovery = 0.32
		"shield":
			anticipation = 0.41
			load_pose = Vector2(-facing * 4.0, 4)
			waypoint.y += 2.0
			follow = Vector2(-facing * 4, 1)
			recovery = 0.30
		"dash":
			anticipation = 0.20
			load_pose = Vector2(-facing * 3.0, 3)
			waypoint += Vector2(0, -9)
			follow = Vector2(facing * 9, -3)
			recovery = 0.20
		"vault":
			load_pose = Vector2(-facing * 4.0, 4)
			waypoint = motion * 0.62 + Vector2(0, -19)
			follow = Vector2(-facing * 5, -5)
			recovery = 0.31
		"channel":
			anticipation = 0.45
			load_pose = Vector2(-facing * 3.0, 1.0)
			waypoint = motion * 0.52 + Vector2(0, -3)
			follow = Vector2(-facing * 3.0, 0)
		"toll":
			# A standing stone: it only shudders, down and then up.
			anticipation = 0.60
			load_pose = Vector2(-facing * 1.0, 2)
			waypoint = Vector2(0, 3)
			follow = Vector2(0, -2)
			recovery = 0.30
		"sweep":
			# Undercut Sweep: drop low, skim in under the guard, rise out of it.
			anticipation = 0.30
			load_pose = Vector2(-facing * 6.0, 6.0)
			waypoint = motion * 0.78 + Vector2(0, 6)
			follow = Vector2(facing * 8.0, 5)
			recovery = 0.30
		"loose":
			# Wayfarer's Bow: no approach; a step back to draw, a hold, the shot.
			anticipation = 0.55
			load_pose = Vector2(-facing * 5.0, 1.0)
			waypoint = Vector2(-facing * 6.0, 0)
			motion = Vector2(-facing * 4.0, 0)
			follow = Vector2(-facing * 2.0, 0)
			recovery = 0.22
		"whirl":
			# Runs in and turns the whole body through the line.
			anticipation = 0.24
			load_pose = Vector2(-facing * 8.0, 2)
			waypoint = motion * 0.58
			follow = Vector2(facing * 12.0, 0)
			recovery = 0.40
		"flurry":
			# In at once, then the cuts land on the spot, creeping forward.
			anticipation = 0.16
			load_pose = Vector2(-facing * 6.0, 2)
			waypoint = motion * 0.88
			follow = Vector2(facing * 7.0, 0)
			recovery = 0.38
		"descend":
			# The clip carries the leap; the arc carries it across the field.
			anticipation = 0.30
			load_pose = Vector2(-facing * 9.0, 2)
			waypoint = motion * 0.66 + Vector2(0, -26)
			follow = Vector2(0, 2)
			recovery = 0.44
		"blink":
			# Stands, is gone, and is already there.
			anticipation = 0.46
			load_pose = Vector2(facing * 7.0, 0)
			waypoint = motion * 0.96
			follow = Vector2(facing * 6.0, 0)
			recovery = 0.32
		"glint":
			# A held breath, then one line through the target.
			anticipation = 0.74
			load_pose = Vector2(-facing * 7.0, 0)
			waypoint = motion * 0.55
			follow = Vector2(facing * 5.0, 0)
			recovery = 0.46
		"bulwark":
			anticipation = 0.44
			load_pose = Vector2(-facing * 6.0, 0)
			waypoint = motion * 0.62
			follow = Vector2(facing * 4.0, 0)
			recovery = 0.40
		"ascend":
			# Lifts off the floor, hangs, and throws from there.
			anticipation = 0.62
			load_pose = Vector2(0, -14)
			waypoint = Vector2(-facing * 4.0, -17)
			follow = Vector2(-facing * 4.0, 3)
			recovery = 0.48
		"lash":
			anticipation = 0.42
			load_pose = Vector2(-facing * 7.0, 0)
			waypoint = motion * 0.5
			follow = Vector2(-facing * 3.0, 0)
			recovery = 0.34
		"counter":
			# Out of the guard: no wind-up to speak of, all of it forward.
			anticipation = 0.12
			load_pose = Vector2(-facing * 2.0, 3)
			waypoint = motion * 0.82
			follow = Vector2(facing * 8.0, -3)
			recovery = 0.30
		"invoke":
			anticipation = 0.48
			load_pose = Vector2(-facing * 2.0, -3)
			waypoint = motion * 0.52 + Vector2(0, -10)
			follow = Vector2(-facing * 2.0, -2)
			recovery = 0.34
	if heavy:
		load_pose *= 1.42
		follow *= 1.45
		recovery += 0.07
	var load_time := windup * anticipation
	var approach := windup * (1.0 - anticipation) * 0.64
	var release := windup - load_time - approach
	_tween = create_tween().set_trans(Tween.TRANS_QUAD)
	if _sprite_pivot != null and absf(motion.x) > 22.0:
		_tween.tween_callback(_raise_attack_pose)
	_tween.tween_property(self, "position", home_position + load_pose, load_time).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", home_position + waypoint, approach).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "position", home_position + motion, release).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", home_position + motion + follow, 0.055).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", home_position, recovery).set_ease(Tween.EASE_IN_OUT)
	if _sprite_pivot != null:
		_tween.tween_callback(_restore_pose_depth)
	if _sprite_pivot == null:
		return
	_queue_trail(style, heavy, load_time, approach + release)
	var profiles := {
		"sweep": [Vector2(1.13, 0.77), -17.0, Vector2(1.16, 0.82), 22.0, 15.0],
		"toll": [Vector2(1.03, 0.96), 0.0, Vector2(0.97, 1.05), 0.0, 0.0],
		"bow": [Vector2(0.94, 1.05), -12.0, Vector2(1.08, 0.96), 4.0, -6.0],
		"storm": [Vector2(0.92, 1.05), -27.0, Vector2(1.09, 1.09), 28.0, 8.0],
		"cleave": [Vector2(1.08, 0.89), -13.0, Vector2(1.12, 0.98), 15.0, 10.0],
		"shield": [Vector2(1.12, 0.85), -5.0, Vector2(1.15, 0.92), 8.0, -10.0],
		"dash": [Vector2(1.17, 0.81), -10.0, Vector2(1.16, 0.89), 20.0, 12.0],
		"channel": [Vector2(0.96, 1.045), -5.0, Vector2(1.05, 1.02), 7.0, -4.0],
		"surge": [Vector2(0.90, 0.94), -6.0, Vector2(1.14, 1.07), 9.0, -7.0],
		"invoke": [Vector2(0.91, 1.09), -9.0, Vector2(1.13, 1.06), 6.0, 11.0],
		"pounce": [Vector2(1.19, 0.73), -6.0, Vector2(1.18, 0.91), 12.0, 9.0],
		"requiem": [Vector2(0.93, 1.08), -2.0, Vector2(1.15, 1.10), 4.0, -4.0],
		"fracture": [Vector2(0.94, 1.08), -12.0, Vector2(1.16, 0.93), 17.0, -10.0],
	}
	var profile: Array = profiles.get(style, [Vector2(1.07, 0.91), -8.0, Vector2(0.94, 1.06), 12.0, 5.0])
	# Existing pose frames still lead. Heavier attacks exaggerate the body
	# silhouette, and static sheets use the full range of motion.
	var intensity := 1.0 if heavy or not has_frames(_attack_state) else 0.57
	if style in WHOLE_BODY_STYLES:
		intensity = 0.0   # the clip turns, leaps or vanishes by itself; tilting it would fight that
	_pivot_tween = create_tween().set_trans(Tween.TRANS_QUAD)
	_queue_body_pose(Vector2.ONE.lerp(profile[0], intensity), profile[1] * facing * intensity, load_time)
	_queue_body_pose(Vector2.ONE.lerp(profile[2], intensity), profile[3] * facing * intensity, approach + release)
	_queue_body_pose(Vector2.ONE.lerp(Vector2(1.04, 0.96), minf(1.0, intensity * 2.0)), profile[4] * facing * intensity, 0.055)
	_queue_body_pose(Vector2.ONE, 0.0, recovery)


func _queue_body_pose(stretch: Vector2, angle: float, duration: float) -> void:
	_pivot_tween.tween_property(_sprite_pivot, "scale", stretch, duration)
	_pivot_tween.parallel().tween_property(_sprite_pivot, "rotation", deg_to_rad(angle), duration)


func _animate_boss_tell(style: String, facing: float, phase: bool) -> void:
	var offset := Vector2(-4 * facing, -5)
	var stretch := Vector2(0.96, 1.06)
	var angle := -5.0
	match style:
		"pounce":
			offset = Vector2(-7 * facing, 4)
			stretch = Vector2(1.20, 0.76)
			angle = -9.0
		"requiem":
			offset = Vector2(0, -13)
			stretch = Vector2(1.05, 1.13)
			angle = 0.0
		"fracture":
			offset = Vector2(-6 * facing, -4)
			stretch = Vector2(0.87, 1.13)
			angle = 15.0
	var hold := 0.25 if phase else 0.15
	_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, "position", home_position + offset, 0.16)
	_tween.tween_interval(hold)
	_tween.tween_property(self, "position", home_position, 0.18)
	if _sprite_pivot != null:
		_pivot_tween = create_tween().set_trans(Tween.TRANS_SINE)
		_queue_body_pose(stretch, angle * facing, 0.16)
		_pivot_tween.tween_interval(hold)
		_queue_body_pose(Vector2.ONE, 0.0, 0.18)


func _raise_attack_pose() -> void:
	# Advance in front of formation allies while leaving their UI anchored.
	_sprite_pivot.z_index = 18


func _restore_pose_depth() -> void:
	_sprite_pivot.z_index = 0


func _queue_trail(style: String, heavy: bool, delay: float, travel: float) -> void:
	## Afterimages while the body is moving fast: a pair for the quick styles,
	## a full ribbon in the Crest's colour for an awakened attack.
	if not GraphicsSettings.lighting():
		return
	var count := 0
	if _awake_form:
		count = 6 if style in ["blink", "glint", "flurry", "whirl", "descend"] else 4
	elif style in ["dash", "counter"]:
		count = 3
	elif heavy or style in ["rush", "sweep", "vault"]:
		count = 2
	for i in count:
		var at := delay + travel * (0.25 + 0.75 * float(i) / float(maxi(1, count)))
		var serial := _play_serial
		get_tree().create_timer(at).timeout.connect(func() -> void:
			if is_instance_valid(self) and is_inside_tree() and serial == _play_serial: _trail_echo())


func _trail_echo() -> void:
	if _sprite == null:
		return
	var echo := _sprite.duplicate(0) as Sprite2D
	var pose := _sprite.global_transform
	get_parent().add_child(echo)
	echo.global_transform = pose
	echo.z_index = z_index - 1
	echo.modulate = Color(trail_tint.lightened(0.2), 0.42) if _awake_form else Color(0.58, 0.67, 1.0, 0.27)
	var fade := echo.create_tween()
	fade.tween_property(echo, "modulate:a", 0.0, 0.24 if _awake_form else 0.14)
	fade.tween_callback(echo.queue_free)


func _animate_evade_or_guard(motion: Vector2, guarded: bool) -> void:
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", home_position + motion, 0.055)
	_tween.tween_property(self, "position", home_position, 0.18)
	if guarded and _sprite_pivot != null:
		_pivot_tween = create_tween()
		_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(1.03, 0.89), 0.055)
		_pivot_tween.tween_property(_sprite_pivot, "scale", Vector2(0.92, 0.94), 0.13)


func _emit_done(state: String) -> void:
	if state != "defeat":
		_state = "idle"
		refresh()
	animation_finished.emit(state)


func shown_sprite() -> Sprite2D:
	## Whatever picture stands for this unit now (the HD-2D stage casts its shadow).
	return _sprite if _sprite != null else _entity_sprite


func _draw_contact_shadow() -> void:
	## Grounds every unit on the arena floor. Sized from the manifest's
	## frame width rather than a fixed constant, so a future sprite-size
	## migration (Phase 3B) does not require touching this. Two soft layers:
	## a wide penumbra cast away from the upper-left key light, and a
	## tighter contact core under the feet.
	var frame_w := float(_frame_w) * _display_scale
	var half_w := frame_w * 0.4
	var half_h := frame_w * 0.16
	var feet := Vector2(0.0, _feet_y)  # roughly where the sprite's feet sit below home_position
	var soft := _soft_shadow_texture()
	var cast := Vector2(half_w * 0.16, half_h * 0.22)
	if not GraphicsSettings.hd2d():      # there the sun casts it
		draw_texture_rect(soft, Rect2(feet + cast - Vector2(half_w * 1.18, half_h * 1.12),
			Vector2(half_w * 2.36, half_h * 2.24)), false, Color(1, 1, 1, 0.74))
	draw_texture_rect(soft, Rect2(feet - Vector2(half_w * 0.62, half_h * 0.55),
		Vector2(half_w * 1.24, half_h * 1.1)), false, Color(1, 1, 1, 0.66))


func _soft_shadow_texture() -> Texture2D:
	if _shadow_texture == null:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.02, 0.02, 0.05, 1.0))
		ramp.set_color(1, Color(0.02, 0.02, 0.05, 0.0))
		ramp.add_point(0.45, Color(0.02, 0.02, 0.05, 0.62))
		var texture := GradientTexture2D.new()
		texture.gradient = ramp
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 32
		_shadow_texture = texture
	return _shadow_texture


func set_key_light(color: Color, strength: float, shade: Color) -> void:
	## The location's key light on this fighter's silhouette (see
	## guard_rim.gdshader). Upper-left on screen, mirrored into texture
	## space for a flipped sheet. Presentation only.
	if _rim == null:
		return
	var toward := Vector2(-1.0, -1.0).normalized()
	if _sprite.flip_h:
		toward.x = -toward.x
	_rim.set_shader_parameter("key_dir", toward)
	_rim.set_shader_parameter("key_color", color)
	_rim.set_shader_parameter("shade_color", shade)
	_rim.set_shader_parameter("key_strength", strength)
	# About one layout pixel, whatever the sheet's resolution.
	_rim.set_shader_parameter("key_texels", clampf(1.0 / maxf(0.01, _display_scale), 1.0, 10.0))


func _draw_ring(radius_scale: float, color: Color) -> void:
	var frame_w := float(_frame_w) * _display_scale
	var half_w := frame_w * radius_scale
	var half_h := half_w * 0.4
	var feet_y := _feet_y + _ring_bob
	var points := PackedVector2Array()
	for i in 20:
		var angle := TAU * float(i) / 20.0
		points.append(Vector2(cos(angle) * half_w, feet_y + sin(angle) * half_h))
	draw_polyline(points + PackedVector2Array([points[0]]), color, 1.0)


func _draw_highlight() -> void:
	## Ring markers sit at the unit's base — around the contact shadow,
	## never over the torso or face — so they never obscure the sprite.
	if _highlight_kind == "selected":
		_draw_ring(0.46, PlaceholderPalette.CREST_GOLD)
	elif _highlight_kind == "target":
		_draw_ring(0.46, PlaceholderPalette.SPECTRAL_VIOLET)
	if _confirm_flash_t > 0.0:
		var flash := PlaceholderPalette.CREST_GOLD_BRIGHT
		flash.a = _confirm_flash_t
		_draw_ring(0.5 + 0.25 * _confirm_flash_t, flash)


func _draw() -> void:
	if unit == null:
		return
	_draw_contact_shadow()
	_draw_highlight()
	if not _has_sheet and OS.is_debug_build():
		# Original placeholder chip for builds without generated art.
		var body := PlaceholderPalette.class_color(unit.class_id)
		var outline := PlaceholderPalette.PLAYER_OUTLINE if unit.team == "player" else PlaceholderPalette.ENEMY_TINT
		if not unit.entity_record.is_empty() and _entity_sprite == null:
			var entity_color := EntityRuntime.manifestation_color(unit.entity_record)
			var offset := Vector2(10, -14) if unit.team == "player" else Vector2(-10, 10)
			draw_circle(offset, 6.0, entity_color)
			draw_circle(offset + Vector2(0, -4), 3.5, entity_color)
		draw_rect(Rect2(-7, -4, 14, 13), outline)
		draw_rect(Rect2(-6, -3, 12, 11), body)
		draw_rect(Rect2(-4, -11, 8, 8), Color("e8c8a0"))
	# State overlays shown in both render modes, sized against this
	# instance's own frame geometry so they still wrap the sprite once a
	# sidecar swaps in art much bigger than the 24x32 placeholder box.
	var body_top_left := (
		Vector2(-_anchor.x, -_anchor.y) * _display_scale if _has_sheet and _feet_y == 0.0
		else Vector2(-_frame_w / 2.0, -10 - _frame_h / 2.0)
	)
	var body_size := Vector2(_frame_w, _frame_h) * _display_scale
	if _rim != null:
		return  # authored art shows these states as silhouette rims instead
	if unit.awakening_active() and not unit.surge_unseen:
		draw_rect(Rect2(body_top_left - Vector2(1, 1), body_size + Vector2(2, 2)),
			Color(1.0, 0.85, 0.3, 0.85), false, 1.0)
	if unit.is_braced():
		draw_rect(Rect2(body_top_left.x, body_top_left.y + body_size.y * 0.35, 3, body_size.y * 0.25),
			PlaceholderPalette.STEEL_GUARD)
	if unit.has_status("hexed"):
		draw_rect(Rect2(body_top_left.x + body_size.x - 5, body_top_left.y + 2, 4, 4),
			PlaceholderPalette.TILE_CREST_NODE.lightened(0.3))
