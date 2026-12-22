extends CanvasLayer
class_name MiniGameOverlay
## The overworld mini-games (data/minigames.yaml, exported as minigames.json):
##
##   herd    Goat Round-Up: walk Kai round the yard; goats bolt away from
##           him, and one that steps into the pen stays there.
##   timing  The Spring's Ripple: stop the sweeping ripple inside the gold
##           band; each round is faster and narrower, and a miss ends the run.
##
## Everything tunable comes from the data. The rules run in step() and
## press() on a seeded RNG, so the smoke test can play a game without input.
## Results go through GameState (flags, prizes); the overlay only draws.

signal finished(won: bool, lines: Array)

const ARENA_RECT := Rect2(52, 34, 216, 112)   # canvas space; 320x180 base
const RESULT_HOLD := 1.4
const FENCE_SHY := 1.2   # tiles from the fence at which a loose goat veers back in
const ART := "res://assets/minigames/"
const GOAT_FRAME := 64          # goat.png: 4x4 frames; rows down, up, left, right; cols idle, walk 1-3
const FENCE_CELL := 64          # pen_fence.png: rail, post, corner, gate
const ART_SCALE := 0.25         # sheets are packed at 4x their canvas size
const BASIN_SCALE := 0.36       # spring_basin.png fitted to the panel
const BASIN_WATER := Rect2(222, 57, 425, 37)   # the basin's open water, in sheet pixels
const GROUND := preload("res://assets/environment/painted/grass.png")
const GROUND_SIZE := 128.0      # logical px one painted tile covers
const WORLD_TILE := 16.0        # an overworld tile; Kai is drawn at the arena's tile scale

var active := false
var game: Dictionary = {}
var kind := ""
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var done := false
var won := false
var lines: Array = []

# herd
var kai := Vector2.ZERO
var goats: Array = []   # {pos: Vector2, dir: Vector2, turn: float, penned: bool}
# timing
var round_index := 0
var ripple := 0.0
var ripple_dir := 1.0
var band_center := 0.5

var _scrim: ColorRect
var _panel: UiPanel
var _title: Label
var _status: Label
var _tip: Label
var _canvas: Control
var _hints: HintBar
var _hold := 0.0
var _art: Dictionary = {}       # name -> Texture2D, loaded once
var _kai_node: Node2D
var _kai_sprite: OverworldSprite
var _kai_walk := 0.0            # tiles walked, drives Kai's stride
var _kai_facing := Vector2i.DOWN


func _ready() -> void:
	layer = 9
	_scrim = ColorRect.new()
	_scrim.color = Color(0.01, 0.02, 0.04, 0.78)
	_scrim.size = PresentationLayout.CANVAS
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
	_panel = UiPanel.create(Vector2(40, 12), Vector2(240, 156), UiStyle.COMMAND).with_divider(19)
	add_child(_panel)
	_title = UiStyle.make_label(_panel, Rect2(9, 5, 150, 10), "", 7, UiStyle.GOLD_BRIGHT, UiStyle.SEMIBOLD, 1)
	_status = UiStyle.make_label(_panel, Rect2(130, 6, 101, 9), "", 5, UiStyle.TEXT_DIM, UiStyle.MEDIUM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.size = PresentationLayout.CANVAS
	_canvas.draw.connect(_draw_game)
	add_child(_canvas)
	_tip = UiStyle.make_label(_panel, Rect2(8, 134, 224, 8), "", 5, UiStyle.TEXT, UiStyle.MEDIUM)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hints = HintBar.create(_panel, Rect2(8, 143, 224, 10), [])
	visible = false


func open(game_id: String, seed_value: int = -1) -> bool:
	game = GameData.datasets.get("minigames", {}).get(game_id, {})
	if game.is_empty():
		push_error("MiniGameOverlay: unknown mini-game " + game_id)
		return false
	start(game, seed_value if seed_value >= 0 else randi())
	_attach_kai()
	_title.text = str(game.name).to_upper()
	_tip.text = str(game.get("instructions", ""))
	_hints.set_items([["move", "Walk"], ["cancel", "Give up"]] if kind == "herd"
		else [["interact", "Stop"], ["cancel", "Leave"]])
	active = true
	visible = true
	_hold = 0.0
	_refresh()
	return true


func start(record: Dictionary, seed_value: int) -> void:
	## Resets the rules for a fresh game (no UI; used by open() and tests).
	game = record
	kind = str(record.kind)
	rng.seed = seed_value
	elapsed = 0.0
	done = false
	won = false
	lines = []
	if kind == "herd":
		var arena := _arena_size()
		kai = Vector2(1.5, arena.y - 1.5)
		goats = []
		var pen := pen_rect()
		while goats.size() < int(record.goats):
			var at := Vector2(rng.randf_range(1.0, arena.x - 1.0), rng.randf_range(1.0, arena.y - 1.0))
			if pen.grow(1.5).has_point(at) or at.distance_to(kai) < 3.0:
				continue
			goats.append({"pos": at, "dir": Vector2.RIGHT.rotated(rng.randf() * TAU), "turn": rng.randf_range(0.5, 1.5), "penned": false})
	else:
		round_index = 0
		_begin_round()


# ── Rules ────────────────────────────────────────────────────────────

func _arena_size() -> Vector2:
	return Vector2(float(game.arena.width), float(game.arena.height))


func pen_rect() -> Rect2:
	return Rect2(float(game.pen.x), float(game.pen.y), float(game.pen.width), float(game.pen.height))


func penned_count() -> int:
	return goats.filter(func(g): return g.penned).size()


func time_left() -> float:
	return maxf(0.0, float(game.get("time_limit", 0)) - elapsed)


func step(delta: float, move: Vector2) -> void:
	## One tick of the herd game: Kai walks, goats flee or amble.
	if done or kind != "herd":
		return
	elapsed += delta
	var arena := _arena_size()
	var pen := pen_rect()
	kai = (kai + move.limit_length(1.0) * float(game.walk_speed) * delta).clamp(Vector2(0.5, 0.5), arena - Vector2(0.5, 0.5))
	for goat in goats:
		var away: Vector2 = goat.pos - kai
		var speed := float(game.wander_speed)
		if goat.penned:
			goat.turn -= delta
			if goat.turn <= 0.0:
				goat.dir = Vector2.RIGHT.rotated(rng.randf() * TAU)
				goat.turn = rng.randf_range(0.8, 2.0)
		elif away.length() < float(game.flee_radius):
			goat.dir = (away.normalized() + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))).normalized()
			speed = float(game.flee_speed)
		else:
			goat.turn -= delta
			if goat.turn <= 0.0:
				goat.dir = Vector2.RIGHT.rotated(rng.randf() * TAU)
				goat.turn = rng.randf_range(0.8, 2.0)
		if not goat.penned:
			# Goats shy off the fence, so none is pinned in a corner where
			# Kai cannot get behind it.
			var shy := Vector2.ZERO
			shy.x = (1.0 if goat.pos.x < FENCE_SHY else 0.0) - (1.0 if goat.pos.x > arena.x - FENCE_SHY else 0.0)
			shy.y = (1.0 if goat.pos.y < FENCE_SHY else 0.0) - (1.0 if goat.pos.y > arena.y - FENCE_SHY else 0.0)
			if shy != Vector2.ZERO:
				goat.dir = (goat.dir + shy * 0.9).normalized()
		var bounds := Rect2(Vector2(0.4, 0.4), arena - Vector2(0.8, 0.8))
		if goat.penned:
			bounds = pen.grow(-0.3)
		var next: Vector2 = goat.pos + goat.dir * speed * delta
		goat.pos = next.clamp(bounds.position, bounds.end)
		if not goat.penned and pen.grow(-0.2).has_point(goat.pos):
			goat.penned = true
			AudioRouter.play_sfx("ui", "confirm")
	if penned_count() >= goats.size():
		_finish(true)
	elif time_left() <= 0.0:
		_finish(false)


func _begin_round() -> void:
	var band := float(game.rounds[round_index].band)
	ripple = 0.0
	ripple_dir = 1.0
	band_center = rng.randf_range(band / 2.0 + 0.15, 1.0 - band / 2.0 - 0.05)


func tick_ripple(delta: float) -> void:
	if done or kind != "timing":
		return
	elapsed += delta
	ripple += ripple_dir * float(game.rounds[round_index].speed) * delta
	if ripple >= 1.0:
		ripple = 2.0 - ripple
		ripple_dir = -1.0
	elif ripple <= 0.0:
		ripple = -ripple
		ripple_dir = 1.0


func press() -> bool:
	## Stops the ripple. True when it stopped inside the gold band.
	if done or kind != "timing":
		return false
	var band := float(game.rounds[round_index].band)
	if absf(ripple - band_center) > band / 2.0:
		AudioRouter.play_sfx("ui", "denied")
		_finish(round_index > 0)
		return false
	AudioRouter.play_sfx("ui", "confirm")
	lines.append_array(GameState.minigame_round_cleared(str(game.id), round_index))
	round_index += 1
	if round_index >= game.rounds.size():
		_finish(true)
	else:
		_begin_round()
	return true


func _finish(success: bool) -> void:
	done = true
	won = success
	if kind == "herd" and success or kind == "timing" and round_index >= game.get("rounds", []).size():
		GameState.minigame_won(str(game.id))


func result_text() -> String:
	if kind == "herd":
		return "All five penned. The string latch holds." if won \
			else "Out of time. The goats look smug."
	var cleared := round_index
	if cleared >= game.rounds.size():
		return "Three on the gold line!"
	if cleared == 0:
		return "The ripple slipped past the gold."
	return "%d on the gold line. Not bad." % cleared


func close() -> void:
	active = false
	visible = false
	finished.emit(won, lines)


# ── Input and drawing ────────────────────────────────────────────────

func _process(delta: float) -> void:
	if not active:
		return
	if done:
		_hold += delta
		if _hold >= RESULT_HOLD:
			close()
		_refresh()
		return
	if kind == "herd":
		var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var before := kai
		step(delta, move)
		_track_kai(kai - before)
	else:
		tick_ripple(delta)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not active or not event.is_pressed() or event.is_echo():
		return
	if done:
		if event.is_action_pressed("interact") or event.is_action_pressed("cancel"):
			close()
	elif event.is_action_pressed("cancel"):
		_finish(false)
		close()
	elif kind == "timing" and event.is_action_pressed("interact"):
		press()
	else:
		return
	get_viewport().set_input_as_handled()


func _refresh() -> void:
	if kind == "herd":
		_status.text = "%d/%d PENNED  ·  %ds" % [penned_count(), goats.size(), ceili(time_left())]
	else:
		_status.text = "ROUND %d/%d" % [mini(round_index + 1, game.rounds.size()), game.rounds.size()]
	_canvas.queue_redraw()


func _to_screen(at: Vector2) -> Vector2:
	var arena := _arena_size()
	var scale := minf(ARENA_RECT.size.x / arena.x, ARENA_RECT.size.y / arena.y)
	var origin := ARENA_RECT.position + (ARENA_RECT.size - arena * scale) / 2.0
	return origin + at * scale


func _texture(name: String) -> Texture2D:
	if not _art.has(name):
		var path := ART + name + ".png"
		_art[name] = load(path) if ResourceLoader.exists(path) else null
	return _art[name]


func _tile_px() -> float:
	return (_to_screen(Vector2.ONE) - _to_screen(Vector2.ZERO)).x


func _attach_kai() -> void:
	## Kai walks the yard in his own overworld sprite, at the arena's tile scale.
	if _kai_node != null:
		_kai_node.queue_free()
		_kai_node = null
		_kai_sprite = null
	if kind != "herd":
		return
	_kai_node = Node2D.new()
	_canvas.add_child(_kai_node)
	_kai_sprite = OverworldSprite.new()
	if _kai_sprite.attach(_kai_node, OverworldPlayer.sprite_key()):
		_kai_node.scale = Vector2.ONE * (_tile_px() / WORLD_TILE)
		_kai_sprite.set_facing(_kai_facing)
	else:
		_kai_sprite = null
	_kai_walk = 0.0
	_place_kai()


func _track_kai(moved: Vector2) -> void:
	if moved.length() > 0.001:
		_kai_facing = Vector2i(int(signf(moved.x)), 0) if absf(moved.x) > absf(moved.y) else Vector2i(0, int(signf(moved.y)))
		_kai_walk += moved.length()
	elif _kai_sprite != null:
		_kai_walk = 0.0
		_kai_sprite.rest()
	_place_kai()


func _place_kai() -> void:
	if _kai_node == null:
		return
	_kai_node.position = _to_screen(kai)
	if _kai_sprite != null:
		_kai_sprite.set_facing(_kai_facing)
		if _kai_walk > 0.0:
			_kai_sprite.set_walk_phase(fposmod(_kai_walk, 1.0), int(_kai_walk) % 2)


func _goat_row(dir: Vector2) -> int:
	if absf(dir.x) > absf(dir.y):
		return 2 if dir.x < 0.0 else 3
	return 1 if dir.y < 0.0 else 0


func _draw_herd() -> void:
	var arena := _arena_size()
	var top_left := _to_screen(Vector2.ZERO)
	var field := Rect2(top_left, _to_screen(arena) - top_left)
	var yard: Texture2D = GROUND
	if yard != null:
		# The town's own painted grass, clipped at the arena's edge.
		var step := GROUND_SIZE
		var y := 0.0
		while y < field.size.y:
			var x := 0.0
			while x < field.size.x:
				var size := Vector2(minf(step, field.size.x - x), minf(step, field.size.y - y))
				_canvas.draw_texture_rect_region(yard, Rect2(field.position + Vector2(x, y), size),
					Rect2(Vector2.ZERO, size * yard.get_width() / step), Color(0.82, 0.86, 0.8))
				x += step
			y += step
	else:
		_canvas.draw_rect(field, Color("33452c"))
	var pen := pen_rect()
	var pen_screen := Rect2(_to_screen(pen.position), _to_screen(pen.end) - _to_screen(pen.position))
	_canvas.draw_rect(pen_screen, Color(0.24, 0.18, 0.1, 0.35))
	_draw_fence(pen_screen)
	# Back to front, so a goat lower in the yard overlaps one behind it.
	var order := range(goats.size())
	order.sort_custom(func(a, b): return goats[a].pos.y < goats[b].pos.y)
	var sheet := _texture("goat")
	var goat_px := GOAT_FRAME * ART_SCALE * _tile_px() / WORLD_TILE
	for index in order:
		var goat: Dictionary = goats[index]
		var at := _to_screen(goat.pos)
		if sheet == null:
			_canvas.draw_circle(at, 3.0, Color("e9e4d6"))
			continue
		var rate := 4.0 if goat.penned else 9.0
		var phase := int(elapsed * rate + index * 1.7) % 3
		var src := Rect2(Vector2((1 + phase) * GOAT_FRAME, _goat_row(goat.dir) * GOAT_FRAME), Vector2(GOAT_FRAME, GOAT_FRAME))
		_canvas.draw_texture_rect_region(sheet, Rect2(at - Vector2(goat_px / 2.0, goat_px * 0.8), Vector2(goat_px, goat_px)), src)
	if _kai_sprite == null:
		var kai_at := _to_screen(kai)
		_canvas.draw_circle(kai_at, 3.5, UiStyle.GOLD_BRIGHT)
		_canvas.draw_circle(kai_at, 3.5, Color("2a2a33"), false, 1.0)


func _draw_fence(pen: Rect2) -> void:
	## A rail fence round the pen, open on the yard side (left) where goats are driven in.
	var fence := _texture("pen_fence")
	if fence == null:
		_canvas.draw_rect(pen, UiStyle.GOLD, false, 1.0)
		return
	var cell := FENCE_CELL * ART_SCALE * _tile_px() / WORLD_TILE
	var rail := Rect2(0, 0, FENCE_CELL, FENCE_CELL)
	var post := Rect2(FENCE_CELL, 0, FENCE_CELL, FENCE_CELL)
	var lift := Vector2(0, cell * 0.6)   # fence sprites stand on their bottom edge
	# Top and bottom rails.
	for edge_y in [pen.position.y, pen.end.y]:
		var x := pen.position.x
		while x < pen.end.x - 0.5:
			var w := minf(cell, pen.end.x - x)
			_canvas.draw_texture_rect_region(fence, Rect2(Vector2(x, edge_y) - lift, Vector2(w, cell)), Rect2(rail.position, Vector2(w / cell * FENCE_CELL, FENCE_CELL)))
			x += cell
	# Sides: posts down both, with a gap in the middle of the left.
	var mid := pen.position.y + pen.size.y / 2.0
	for side_x in [pen.position.x, pen.end.x]:
		var y := pen.position.y + cell * 0.5
		while y < pen.end.y:
			var is_gate: bool = side_x == pen.position.x and absf(y - mid) < cell * 0.5
			if not is_gate:
				_canvas.draw_texture_rect_region(fence, Rect2(Vector2(side_x - cell / 2.0, y) - lift, Vector2(cell, cell)), post)
			y += cell * 0.5
	for corner in [pen.position, Vector2(pen.end.x, pen.position.y), Vector2(pen.position.x, pen.end.y), pen.end]:
		_canvas.draw_texture_rect_region(fence, Rect2(corner - Vector2(cell / 2.0, 0) - lift, Vector2(cell, cell)), post)


func _draw_timing() -> void:
	var basin := _texture("spring_basin")
	var shimmer := _texture("gold_band")
	var marker := _texture("ripple_marker")
	var band := float(game.rounds[mini(round_index, game.rounds.size() - 1)].band)
	if basin == null or shimmer == null or marker == null:
		var bar := Rect2(ARENA_RECT.position.x, ARENA_RECT.get_center().y - 6, ARENA_RECT.size.x, 12)
		var x := bar.position.x + ripple * bar.size.x
		_canvas.draw_rect(bar, Color("1d3442"))
		_canvas.draw_rect(Rect2(bar.position.x + (band_center - band / 2.0) * bar.size.x, bar.position.y, band * bar.size.x, bar.size.y), Color(UiStyle.GOLD, 0.75))
		_canvas.draw_line(Vector2(x, bar.position.y - 5), Vector2(x, bar.end.y + 5), UiStyle.TEXT, 2.0)
		_canvas.draw_rect(bar, UiStyle.GOLD_DIM, false, 1.0)
		return
	# The ripple runs along the basin's water; the stone lip frames it.
	var basin_rect := Rect2(ARENA_RECT.get_center() - basin.get_size() * BASIN_SCALE / 2.0, basin.get_size() * BASIN_SCALE)
	_canvas.draw_texture_rect(basin, basin_rect, false)
	var water := Rect2(basin_rect.position + BASIN_WATER.position * BASIN_SCALE, BASIN_WATER.size * BASIN_SCALE)
	_canvas.draw_texture_rect(shimmer, Rect2(water.position.x + (band_center - band / 2.0) * water.size.x, water.position.y, band * water.size.x, water.size.y), false)
	var marker_size := marker.get_size() * BASIN_SCALE
	var x := water.position.x + ripple * water.size.x
	_canvas.draw_texture_rect(marker, Rect2(Vector2(x - marker_size.x / 2.0, water.get_center().y - marker_size.y / 2.0), marker_size), false)


func _draw_game() -> void:
	if game.is_empty():
		return
	if _kai_node != null:
		_kai_node.visible = kind == "herd"
		_place_kai()
	if kind == "herd":
		_draw_herd()
	else:
		_draw_timing()
	if done:
		UiStyle.draw_text(_canvas, Vector2(ARENA_RECT.position.x, ARENA_RECT.end.y + 4), result_text(), 6, UiStyle.TEXT)
