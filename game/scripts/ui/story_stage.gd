class_name StoryStage
extends Control
## The staging behind an authored story conversation (DialogueBox with
## "staging": "scene"): the live location softened into a backdrop, and the
## cast drawn large: the detailed painting of a character when there is one
## (UiArt "characters"), else their battle sheet. Kai stands on the left facing
## right; the other speakers stand on the right facing him, so every line
## has an eyeline. The active speaker steps forward in full light and the
## listeners sink back into shadow. There is room for two beside Kai: when a
## third has something to say, whoever has been quiet longest walks off and the
## newcomer walks on. A scene in a place Kai never walks through
## (the arena's stands) gives its first entry a "picture" to stand in front of
## and a "place" to name. Presentation only: it reads the conversation and the
## character manifest and never changes game state.

const FEET_Y := 182.0          # the panel covers everything below the waist
const CAST_BOTTOM := 175.0      # inside the panel's lower edge: no boots showing below it
const BODY_DISPLAY := 140.0    # head-to-foot height on the 320x180 canvas
const PLAYER_X := 70.0
const RIGHT_SLOTS := {1: [240.0], 2: [166.0, 266.0]}
const ENSEMBLE_HEIGHT := 103.0
const LISTENER := Color(0.4, 0.43, 0.55)
const NARRATION := Color(0.62, 0.65, 0.74)
const SINK := 5.0              # listeners drop this far
const EASE := 0.18
const WALK_ON := 0.46          # seconds to cross from the wings to a place
const WINGS := 368.0           # where somebody off stage is, out of the picture
const BUST := 0.64              # a painting shows this much of the body, hair to mid-thigh
const PICTURES := "res://assets/story/%s.png"

var _backdrop: ColorRect
var _picture: TextureRect
var _place_name := ""
var _cast: Control             # clips the figures at the panel's foot
var _figures: Dictionary = {}  # record id -> Node2D (holder) with meta
var _order: Array[String] = []
var _ensemble := false
var _heard: Dictionary = {}    # record id -> when they last spoke
var _turn := 0


func _ready() -> void:
	position = Vector2.ZERO
	size = PresentationLayout.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop = ColorRect.new()
	_backdrop.size = PresentationLayout.CANVAS
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://scripts/ui/story_backdrop.gdshader")
	_backdrop.material = material
	add_child(_backdrop)
	_picture = TextureRect.new()
	_picture.size = PresentationLayout.CANVAS
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	var place := Control.new()
	place.size = PresentationLayout.CANVAS
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place.draw.connect(func() -> void:
		var name_ := _place_name.to_upper()
		if name_ == "":
			return
		var width := UiStyle.text_width(name_, 6, UiStyle.DISPLAY, 1.0)
		UiStyle.draw_text(place, Vector2(310 - width, 11), name_, 6, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 1.0)
		UiStyle.draw_ornament(place, Vector2(304 - width, 9), 1.8, UiStyle.GOLD_BRIGHT)
		UiStyle.draw_fade(place, Vector2(310, 15), -width - 30.0, UiStyle.GOLD))
	add_child(place)
	visibility_changed.connect(place.queue_redraw)
	_picture.visibility_changed.connect(place.queue_redraw)
	_cast = Control.new()
	_cast.size = Vector2(PresentationLayout.CANVAS.x, CAST_BOTTOM)
	_cast.clip_contents = true
	_cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cast)
	visible = false


const PLAYER := "player"  # Kai's lines: his figure as he is now (class or Unbonded)


static func resolve(portrait_key: String) -> String:
	return player_key() if portrait_key == PLAYER else portrait_key


static func painted(portrait_key: String) -> bool:
	## Whether a speaker has a detailed painting (UiArt "characters").
	var key := resolve(portrait_key)
	return UiArt.picture("characters", str(CharacterPresentation.record_for(key).get("canonical_id", key))) != null


static func figure_record(portrait_key: String) -> Dictionary:
	## Who can stand in a conversation: anyone painted, or with a battle
	## sheet. {} when the speaker has no large art (they keep their portrait).
	var key := resolve(portrait_key)
	var record := CharacterPresentation.record_for(key)
	if painted(portrait_key):
		# Townsfolk are painted without ever fighting, so without a record.
		return record if not record.is_empty() else {"canonical_id": key}
	var path := str(record.get("battle_sheet", ""))
	if path == "" or not ResourceLoader.exists(path) or VisualAsset.sidecar_for(path).is_empty():
		return {}
	return record


static func player_key() -> String:
	## Kai in his village clothes until Civara stabilises a class.
	var class_id := str(GameState.player_class_id)
	return "aren/%s" % class_id if class_id != "" else "kai_unbonded"


static func cast_for(entries: Array) -> Array[String]:
	## Who is on stage as the scene opens: the first two to speak.
	return everyone_for(entries).slice(0, 2)


static func everyone_for(entries: Array) -> Array[String]:
	## Canonical ids of the speakers with large art, in order of first line,
	## and of the people the narration shows. Kai is added by begin().
	var cast: Array[String] = []
	# Kai always stands on the left; his own lines never add him again.
	var player := str(figure_record(player_key()).get("canonical_id", ""))
	for entry in entries:
		for key in [str(entry.get("portrait", ""))] + entry.get("shows", []):
			var id := str(figure_record(str(key)).get("canonical_id", ""))
			if id != "" and id != player and not cast.has(id):
				cast.append(id)
	return cast


func begin(entries: Array) -> void:
	clear()
	var first: Dictionary = entries[0] if not entries.is_empty() else {}
	_place_name = str(first.get("place", WorldCatalog.location(str(GameState.location_id)).get("name", "")))
	visible = true
	_show_picture(str(first.get("picture", "")))
	var cast := cast_for(entries)
	var ensemble := cast.size() == 2
	_ensemble = ensemble
	var height := ENSEMBLE_HEIGHT if ensemble else BODY_DISPLAY
	var player := figure_record(player_key())
	if not player.is_empty():
		_add_figure(player, 59.0 if ensemble else PLAYER_X, false, height, ensemble)
	var slots: Array = RIGHT_SLOTS.get(cast.size(), [])
	for i in cast.size():
		# "arrives" and "shows": these walk into the scene with that line.
		if not _comes_later(cast[i], entries):
			_add_figure(figure_record(cast[i]), float(slots[i]), true, height, ensemble)
	var material := _backdrop.material as ShaderMaterial
	material.set_shader_parameter("fade", 0.0)
	create_tween().tween_method(func(v: float) -> void: material.set_shader_parameter("fade", v), 0.0, 1.0, 0.25)


static func _comes_later(id: String, entries: Array) -> bool:
	for i in entries.size():
		var entry: Dictionary = entries[i]
		if str(figure_record(str(entry.get("portrait", ""))).get("canonical_id", "")) == id:
			return bool(entry.get("arrives", false))
		if i > 0 and entry.get("shows", []).any(func(key) -> bool: return str(figure_record(str(key)).get("canonical_id", "")) == id):
			return true
	return false


func carry_on(entries: Array) -> void:
	## An answer leads into more talk: whoever is on stage stays there, unless
	## a scene for two becomes one for three and everybody has to move up.
	var everyone := everyone_for(entries)
	for id in _order:
		if _stands_right(id) and not everyone.has(id):
			everyone.append(id)
	if everyone.size() >= 2 and not _ensemble:
		begin(entries)


func _stands_right(id: String) -> bool:
	return _figures[id].get_meta("home").x > PresentationLayout.CANVAS.x / 2.0


func enter(speaker: String, shown: Array = []) -> void:
	## A new entry: its speaker, and the people it describes, are on stage.
	_turn += 1
	for key in [speaker] + shown:
		var record := figure_record(str(key))
		var id := str(record.get("canonical_id", ""))
		if id == "" or id == str(figure_record(player_key()).get("canonical_id", "")):
			continue
		if not _figures.has(id):
			_walk_on(record)
		_heard[id] = _turn


func _walk_on(record: Dictionary) -> void:
	var free: Array = RIGHT_SLOTS[2 if _ensemble else 1].duplicate()
	var quietest := ""
	for id in _order:
		if not _stands_right(id):
			continue
		free.erase(_figures[id].get_meta("home").x)
		if quietest == "" or int(_heard.get(id, 0)) < int(_heard.get(quietest, 0)):
			quietest = id
	if free.is_empty():
		free = [_figures[quietest].get_meta("home").x]
		_walk_off(quietest)
	_add_figure(record, float(free[0]), true, ENSEMBLE_HEIGHT if _ensemble else BODY_DISPLAY, _ensemble, true)


func _walk_off(id: String) -> void:
	var holder: Node2D = _figures[id]
	_figures.erase(id)
	_order.erase(id)
	_stop(holder)
	var tween := holder.create_tween().set_parallel()
	_stride(tween, holder, holder.position, Vector2(WINGS, holder.position.y), Tween.EASE_IN)
	tween.tween_property(holder, "modulate:a", 0.0, WALK_ON * 0.5).set_delay(WALK_ON * 0.5)
	tween.chain().tween_callback(holder.queue_free)


static func _stride(tween: Tween, holder: Node2D, from: Vector2, to: Vector2, easing: Tween.EaseType) -> void:
	## Two paces across the stage, with the rise and fall of a walk.
	tween.tween_method(func(along: float) -> void:
		holder.position = from.lerp(to, along) - Vector2(0, absf(sin(along * TAU)) * 2.2)
		, 0.0, 1.0, WALK_ON).set_trans(Tween.TRANS_SINE).set_ease(easing)


static func _stop(holder: Node2D) -> void:
	if holder.has_meta("walk"):
		(holder.get_meta("walk") as Tween).kill()
		holder.remove_meta("walk")


func _show_picture(id: String) -> void:
	_picture.visible = id != ""
	if id == "":
		return
	_picture.texture = load(PICTURES % id)
	_picture.modulate = Color(NARRATION, 0.0)
	create_tween().tween_property(_picture, "modulate", Color(0.86, 0.87, 0.92), 0.5)


func clear() -> void:
	for id in _figures:
		(_figures[id] as Node2D).queue_free()
	for child in _cast.get_children():
		child.queue_free()   # and whoever was still walking off
	_figures.clear()
	_order.clear()
	_heard.clear()
	_turn = 0
	visible = false


func has_figure(portrait_key: String) -> bool:
	return _figures.has(str(figure_record(portrait_key).get("canonical_id", "_")))


func figure_x(portrait_key: String) -> float:
	## Screen x of a speaker's figure, or -1 when they are not on stage.
	var id := str(figure_record(portrait_key).get("canonical_id", "_"))
	return float(_figures[id].get_meta("home").x) if _figures.has(id) else -1.0


func open_side() -> float:
	## Where nobody stands: the left, else the right, else the middle.
	var middle := PresentationLayout.CANVAS.x / 2.0
	var left := false
	var right := false
	for id in _order:
		var x: float = _figures[id].get_meta("home").x
		left = left or x < middle
		right = right or x >= middle
	return 0.0 if not left else (PresentationLayout.CANVAS.x if not right else middle)


func focus(portrait_key: String) -> void:
	## Light the speaker and sink everyone else; narration ("" or a speaker
	## without large art) leaves the whole cast half-lit.
	var speaker := str(figure_record(portrait_key).get("canonical_id", ""))
	for id in _order:
		var holder: Node2D = _figures[id]
		var home: Vector2 = holder.get_meta("home")
		var active := id == speaker
		var colour := Color.WHITE if active else (LISTENER if _figures.has(speaker) else NARRATION)
		var tween := holder.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(holder, "modulate", Color(colour, 1.0), EASE)
		if holder.has_meta("walk") and (holder.get_meta("walk") as Tween).is_running() and int(_heard.get(id, 0)) == _turn:
			continue   # on their way in with this line
		_stop(holder)
		tween.tween_property(holder, "position", home + Vector2(0, 0.0 if active else SINK), EASE)
	# The speaker stands in front. Tree order, not z_index: the figures must
	# stay under the dialogue panel, which shares this canvas layer.
	if _figures.has(speaker):
		_cast.move_child(_figures[speaker], -1)


func _add_figure(record: Dictionary, x: float, faces_left: bool, height: float, ensemble: bool, walks := false) -> void:
	var sprite := Sprite2D.new()
	var painting := UiArt.picture("characters", str(record.canonical_id))
	if painting != null:
		# Painted facing right, head in the middle of the picture.
		sprite.texture = painting
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.flip_h = faces_left
		sprite.centered = false
		sprite.scale = Vector2.ONE * (height * BUST / painting.get_height())
		sprite.position = Vector2(-painting.get_width() / 2.0 * sprite.scale.x, -height)
		_place(sprite, record, x, faces_left, ensemble, walks, {"painting": sprite.scale.y, "sprite": sprite, "foot": -height * (1.0 - BUST)})
		return
	var path := str(record.battle_sheet)
	var sidecar: Dictionary = VisualAsset.sidecar_for(path)
	sprite.texture = load(path)
	if str(record.canonical_id) == "almyra":
		var matte := ShaderMaterial.new()
		matte.shader = preload("res://scripts/ui/portrait_despill.gdshader")
		sprite.material = matte
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.centered = false
	var frame := Vector2(float(sidecar.frame_width), float(sidecar.frame_height))
	var flip := PresentationLayout.needs_flip(str(sidecar.get("native_facing", "right")), "enemy" if faces_left else "player")
	sprite.flip_h = flip
	var scale_factor := height / maxf(1.0, float(sidecar.body_height))
	sprite.scale = Vector2.ONE * scale_factor
	var anchor := Vector2(float(sidecar.anchor[0]), float(sidecar.anchor[1]))
	sprite.position = -PresentationLayout.mirrored_anchor(anchor, frame.x, flip) * scale_factor
	_place(sprite, record, x, faces_left, ensemble, walks, {"sprite": sprite, "frame": frame, "columns": int(sidecar.get("columns", 0)),
		"idle": sidecar.get("states", {}).get("idle", {"start": 0, "count": 1, "fps": 1})})


func _place(sprite: Sprite2D, record: Dictionary, x: float, faces_left: bool, ensemble: bool, walks: bool, sheet: Dictionary) -> void:
	var holder := Node2D.new()
	holder.add_child(sprite)
	var home := Vector2(x, 167.0 if ensemble else FEET_Y)
	holder.set_meta("home", home)
	sheet.time = 0.55 * _order.size()
	holder.set_meta("sheet", sheet)
	holder.modulate = Color(NARRATION, 0.0)
	var entry_x := 0.0 if ensemble else (16.0 if faces_left else -16.0)
	holder.position = home + Vector2(entry_x, SINK + 4.0)
	_cast.add_child(holder)
	if not sheet.has("painting"):
		_set_frame(holder, 0)
	var id := str(record.canonical_id)
	_figures[id] = holder
	_order.append(id)
	if walks:
		var walk := holder.create_tween()
		holder.set_meta("walk", walk)
		holder.position = Vector2(WINGS, home.y)
		_stride(walk, holder, holder.position, home, Tween.EASE_OUT)
		return
	var tween := holder.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "position", home + Vector2(0, SINK), 0.32)
	tween.tween_property(holder, "modulate:a", 1.0, 0.24)


func _set_frame(holder: Node2D, index: int) -> void:
	var sheet: Dictionary = holder.get_meta("sheet")
	var frame: Vector2 = sheet.frame
	var columns: int = maxi(1, int(sheet.columns))
	var cell := int(sheet.idle.get("start", 0)) + index
	(sheet.sprite as Sprite2D).region_rect = Rect2(Vector2(cell % columns, cell / columns) * frame, frame)


func _process(delta: float) -> void:
	if not visible:
		return
	# The authored idle loop keeps the cast breathing while they talk.
	for id in _order:
		var holder: Node2D = _figures[id]
		var sheet: Dictionary = holder.get_meta("sheet")
		sheet.time += delta
		if sheet.has("painting"):
			# A slow breath, rising from the waist.
			var breath := 1.0 + 0.006 * sin(float(sheet.time) * 1.9)
			(sheet.sprite as Sprite2D).scale.y = float(sheet.painting) * breath
			(sheet.sprite as Sprite2D).position.y = float(sheet.foot) - (sheet.sprite as Sprite2D).texture.get_height() * float(sheet.painting) * breath
			continue
		var count := maxi(1, int(sheet.idle.get("count", 1)))
		_set_frame(holder, int(sheet.time * float(sheet.idle.get("fps", 5))) % count)
