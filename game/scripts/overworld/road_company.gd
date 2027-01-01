extends Node
class_name RoadCompany
## Who walks with Kai, who runs from him, and what gets said on the way.
## Everything is authored on the map (tools/*_world.py) and nothing here ever
## takes the controls away from the player:
##
##   followers  [{name, sprite_key, show_if?}]          a step behind him
##   runaways   [{id, name, sprite_key, show_if?, reach, spots}]
##              spots: [{tile, facing, flag, flee: [[x, y], ...], reach?, show_if?, speaker?, line?}]
##              It stands on the first spot whose flag is not set; when Kai
##              comes within `reach` tiles it bolts along `flee`, and the flag
##              moves it on to the next. Coming on a later spot first (off the
##              road, say) counts as having missed the ones before it.
##   barks      [{id, speaker, lines, area?, show_if?}]  one or more captions,
##              spoken once each (flag heard_<id>), on arriving or on
##              stepping into `area`

const TILE := 16
const BOLT_SPEED := 9.5    # tiles per second
const START := 0.22        # the look it gives him first
const IN_VIEW := 9         # tiles either way that the screen shows

var _map: WorldLocation
var _hud: WorldHud
var _followers: Array = []       # {name, node: Node2D, sprite: OverworldSprite}
var _trail: Array[Vector2i] = [] # where Kai has just been, newest first
var _runaway: Dictionary = {}    # {record, spot, node, sprite}


func setup(map: WorldLocation, hud: WorldHud) -> void:
	_map = map
	_hud = hud
	process_priority = 11   # after Kai and the map have moved
	refresh()


func refresh() -> void:
	## A flag changed: somebody joins, leaves, or is now somewhere else.
	_refresh_followers()
	_refresh_runaway()


func stepped(tile: Vector2i) -> void:
	_startle(tile)
	speak(tile, false)


# ── Followers ────────────────────────────────────────────────────────

func _refresh_followers() -> void:
	var wanted: Array = _map.definition.get("followers", []).filter(WorldCatalog.present)
	if wanted.map(func(f): return str(f.name)) == _followers.map(func(f): return str(f.name)):
		return
	for follower in _followers:
		follower.node.queue_free()
	_followers.clear()
	for record in wanted:
		var node := Node2D.new()
		var sprite := OverworldSprite.new()
		_map.add_child(node)
		sprite.attach(node, str(record.sprite_key))
		_followers.append({"name": str(record.name), "node": node, "sprite": sprite})
	_gather()


func _gather() -> void:
	## Everyone steps in behind Kai: on arriving, or after a line moves him.
	var player := _map._player
	_trail = [player.tile]
	var at := player.tile
	for i in _followers.size() + 1:
		var behind := at - player.facing
		if _map.is_walkable(behind):
			at = behind
		_trail.append(at)
	for i in _followers.size():
		_followers[i].sprite.set_facing(player.facing)
		_followers[i].sprite.rest()


func _process(_delta: float) -> void:
	if _followers.is_empty() or _map._player == null:
		return
	var player := _map._player
	if player.tile != _trail[0]:
		if (player.tile - _trail[0]).length_squared() != 1:
			_gather()
		else:
			_trail.push_front(player.tile)
			_trail.resize(_followers.size() + 2)
			for i in _followers.size():
				var along: Vector2i = _trail[i + 1] - _trail[i + 2]
				if along != Vector2i.ZERO:
					_followers[i].sprite.set_facing(along)
	var progress := clampf(player._step_progress, 0.0, 1.0)
	for i in _followers.size():
		var from := _centre(_trail[i + 2])
		var to := _centre(_trail[i + 1])
		_followers[i].node.position = from.lerp(to, progress).round()
		if progress < 1.0 and from != to:
			_followers[i].sprite.set_walk_phase(player.gait().x, int(player.gait().y))
		else:
			_followers[i].sprite.rest()


static func _centre(tile: Vector2i) -> Vector2:
	return Vector2(tile * TILE) + Vector2.ONE * (TILE / 2.0)


# ── Runaways ─────────────────────────────────────────────────────────

func _refresh_runaway() -> void:
	var record := {}
	var spot := {}
	for candidate in _map.definition.get("runaways", []):
		if WorldCatalog.present(candidate):
			record = candidate
			break
	for candidate in record.get("spots", []):
		if not GameState.has_flag(str(candidate.flag)):
			spot = candidate if WorldCatalog.present(candidate) else {}
			break
	if spot == _runaway.get("spot", {}):
		return
	if not _runaway.is_empty() and not _runaway.get("bolting", false):
		_runaway.node.queue_free()
	_runaway = {}
	if spot.is_empty():
		return
	var node := Node2D.new()
	_map.add_child(node)
	node.position = _centre(WorldCatalog.tile(spot.tile))
	var sprite := OverworldSprite.new()
	sprite.attach(node, str(record.sprite_key))
	sprite.set_facing(WorldCatalog.tile(spot.facing))
	_runaway = {"record": record, "spot": spot, "node": node, "sprite": sprite}


func _miss_earlier_spots(tile: Vector2i) -> void:
	for record in _map.definition.get("runaways", []):
		if not WorldCatalog.present(record):
			continue
		var missed: Array = []
		for spot in record.spots:
			if GameState.has_flag(str(spot.flag)):
				continue
			var away := (WorldCatalog.tile(spot.tile) - tile).abs()
			if not missed.is_empty() and maxi(away.x, away.y) <= IN_VIEW:
				for flag in missed:
					GameState.set_flag(str(flag))
				_refresh_runaway()
				_hud.refresh_objective()
				return
			missed.append(spot.flag)


func _startle(tile: Vector2i) -> void:
	_miss_earlier_spots(tile)
	if _runaway.is_empty():
		return
	var away := (WorldCatalog.tile(_runaway.spot.tile) - tile).abs()
	if maxi(away.x, away.y) > int(_runaway.spot.get("reach", _runaway.record.get("reach", 4))):
		return
	var spot: Dictionary = _runaway.spot
	_runaway["bolting"] = true
	_bolt(_runaway.node, _runaway.sprite, spot, tile)
	GameState.set_flag(str(spot.flag))
	if str(spot.get("line", "")) != "":
		_hud.say(str(spot.get("speaker", "Kai")), [str(spot.line)])
	_refresh_runaway()
	_map._refresh_people()
	_hud.refresh_objective()


func _bolt(node: Node2D, sprite: OverworldSprite, spot: Dictionary, from: Vector2i) -> void:
	## Looks at Kai, hops, and goes: a leg for each corner of its way out.
	sprite.set_facing(_quarter(from - WorldCatalog.tile(spot.tile)))
	var run := node.create_tween()
	run.tween_property(node, "position:y", node.position.y - 5.0, START * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(START * 0.4)
	run.tween_property(node, "position:y", node.position.y, START * 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var at := WorldCatalog.tile(spot.tile)
	for corner in spot.flee:
		var next := WorldCatalog.tile(corner)
		var tiles := Vector2(next - at).length()
		run.tween_callback(sprite.set_facing.bind(_quarter(next - at)))
		run.tween_method(func(amount: float) -> void:
			node.position = _centre(at).lerp(_centre(next), amount).round()
			var paces := amount * tiles
			sprite.set_walk_phase(fposmod(paces, 1.0), int(paces) % 2)
			, 0.0, 1.0, tiles / BOLT_SPEED)
		at = next
	run.tween_property(node, "modulate:a", 0.0, 0.18)
	run.tween_callback(node.queue_free)


static func _quarter(direction: Vector2i) -> Vector2i:
	## The nearest of the four ways a sprite can face.
	if absi(direction.x) >= absi(direction.y):
		return Vector2i(signi(direction.x), 0) if direction.x != 0 else Vector2i.DOWN
	return Vector2i(0, signi(direction.y))


# ── What is said on the way ──────────────────────────────────────────

func speak(tile: Vector2i, arriving: bool) -> void:
	for bark in _map.definition.get("barks", []):
		var flag := "heard_" + str(bark.id)
		if GameState.has_flag(flag) or not WorldCatalog.present(bark):
			continue
		var area: Array = bark.get("area", [])
		if area.is_empty() != arriving:
			continue
		if not area.is_empty() and not Rect2i(int(area[0]), int(area[1]), int(area[2]), int(area[3])).has_point(tile):
			continue
		GameState.set_flag(flag)
		_hud.say(str(bark.get("speaker", "")), bark.lines)
		return
