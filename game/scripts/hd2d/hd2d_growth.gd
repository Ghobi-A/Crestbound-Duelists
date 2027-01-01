class_name Hd2dGrowth
extends Node3D
## What grows on a painted map in the HD-2D view: tall grass that stands up
## and parts round Kai, tufts in the meadow, and woods that go on past the
## edge of the map. Placed by a fixed hash, so a map always looks the same,
## and never where it could hide somewhere Kai can walk.

const GRASS := preload("res://scripts/hd2d/hd2d_grass.gdshader")
const PATCH := 12          # tiles across one drawn patch
const TALL_TUFTS := {"high": 7, "medium": 4, "low": 2}     # per tile of tall grass
const SHORT_TUFTS := {"high": 2, "medium": 1, "low": 0}    # tries per tile of meadow
const TREE_STEP := 3       # tiles between trees in the woods
const TREE_HIDES := Vector2i(2, 6)   # tiles a tree covers to each side, and up the map

var _ground: Hd2dGround
var _props: Array = []
var _covered: Dictionary = {}   # tiles something stands on
var _around := Rect2i()         # only here, when it has a size
var _front := 9999              # nothing tall grows south of this row
var _look: ShaderMaterial
var planted: Array[Vector2i] = []   # where this view added a tree
var _tufts: Dictionary = {}     # patch -> [Transform3D, Color]


static func dress(ground: Hd2dGround, props: Array, around := Rect2i(), front := 9999) -> Hd2dGrowth:
	var growth := Hd2dGrowth.new()
	growth._ground = ground
	growth._props = props
	growth._around = around
	growth._front = front
	for item in props:
		var footprint := WorldCatalog.footprint(item)
		for y in range(footprint.position.y, footprint.end.y):
			for x in range(footprint.position.x, footprint.end.x):
				growth._covered[Vector2i(x, y)] = true
	growth._sow()
	growth._plant_woods()
	return growth


func _symbol(tile: Vector2i) -> String:
	if tile.x < 0 or tile.y < 0 or tile.x >= _ground.tiles.x or tile.y >= _ground.tiles.y:
		return "#"
	return str(_ground.rows[tile.y])[tile.x]


func _near(tile: Vector2i) -> bool:
	return not _around.has_area() or _around.has_point(tile)


static func _h(x: int, y: int, salt: int) -> float:
	return float(WorldTerrain._h(x, y, salt) % 1000) / 1000.0


func part(people: Array[Vector3]) -> void:
	## Grass gives way to these people (at most four matter at once).
	if _look == null:
		return
	var walkers := PackedVector3Array()
	for i in 4:
		walkers.append(people[i] if i < people.size() else Vector3(0, -99, 0))
	_look.set_shader_parameter("walkers", walkers)


# ── Grass ────────────────────────────────────────────────────────────

func _sow() -> void:
	var tall_tries: int = TALL_TUFTS[GraphicsSettings.preset()]
	var short_tries: int = SHORT_TUFTS[GraphicsSettings.preset()]
	_look = ShaderMaterial.new()
	_look.shader = GRASS
	_look.set_shader_parameter("tufts", load("res://assets/environment/painted/tufts.png"))
	part([] as Array[Vector3])
	for y in _ground.tiles.y:
		for x in _ground.tiles.x:
			if not _near(Vector2i(x, y)) or (_covered.has(Vector2i(x, y)) and _symbol(Vector2i(x, y)) != "#"):
				continue
			for i in maxi(tall_tries, short_tries):
				var at := (Vector2(x, y) + Vector2(_h(x, y, 700 + i), _h(x, y, 720 + i))) * Hd2d.TILE
				var here := _ground.field(at)
				if here.r > 0.38 or here.g > 0.34:
					continue
				var tall := here.a > 0.5 and y <= _front
				if i >= (tall_tries if tall else short_tries):
					continue
				var roll := _h(x, y, 740 + i)
				if not tall and roll > 0.55 - here.b * 0.3:
					continue
				_tuft(at, tall, roll, here.b)
	for patch: Vector2i in _tufts:
		var cards := MultiMesh.new()
		cards.transform_format = MultiMesh.TRANSFORM_3D
		cards.use_custom_data = true
		cards.mesh = Hd2d.quad()
		cards.instance_count = _tufts[patch].size()
		for i in cards.instance_count:
			cards.set_instance_transform(i, _tufts[patch][i][0])
			cards.set_instance_custom_data(i, _tufts[patch][i][1])
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = cards
		drawn.material_override = _look
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drawn)
	_tufts.clear()


func _tuft(at: Vector2, tall: bool, roll: float, woods: float) -> void:
	var cell := int(roll * 3.999) if tall else 4 + int(fmod(roll * 37.0, 1.0) * 3.999)
	if cell >= 6 and fmod(roll * 91.0, 1.0) > 0.4:
		cell -= 2                       # flowers are the exception
	var size := (0.95 + roll * 0.35) if tall else (0.62 + fmod(roll * 13.0, 1.0) * 0.3)
	var turn := (fmod(roll * 57.0, 1.0) - 0.5) * 0.7
	var basis := Basis(Vector3.UP, turn).scaled_local(Vector3(size, size * Hd2d.UPRIGHT * (0.70 if tall else 0.86), 1.0))
	var origin := Hd2d.place(at, _ground.lift(at)) - basis.x * 0.5 - Vector3(0, 0.03, 0)
	var tone := (0.92 + fmod(roll * 23.0, 1.0) * 0.28) * (1.0 - woods * 0.45)
	var patch := Vector2i((at / (PATCH * Hd2d.TILE)).floor())
	if not _tufts.has(patch):
		_tufts[patch] = []
	_tufts[patch].append([Transform3D(basis, origin), Color(cell / 8.0, tone, 0, 0)])


# ── Woods ────────────────────────────────────────────────────────────

func _hides_ground(tile: Vector2i) -> bool:
	for y in range(tile.y - TREE_HIDES.y, tile.y + 1):
		for x in range(tile.x - TREE_HIDES.x, tile.x + TREE_HIDES.x + 1):
			if _symbol(Vector2i(x, y)) != "#":
				return true
	return false


func _plant_woods() -> void:
	## More of whatever tree the map already has, where only woods are painted.
	var standing := {}
	var counts := {}
	for item in _props:
		if str(Hd2d.shape(str(item.asset)).get("kind", "")) == "tree":
			standing[WorldCatalog.tile(item.tile)] = true
			counts[str(item.asset)] = int(counts.get(str(item.asset), 0)) + 1
	if counts.is_empty():
		return
	var asset: String = counts.keys().reduce(func(a, b): return a if counts[a] >= counts[b] else b)
	var model := WorldProp.create({"asset": asset, "tile": [0, 0]})
	var region := Hd2d.region_of(model)
	var box: Array = Hd2d.shape(asset).box
	var unit := Vector2(model.scale.x, model.scale.y * Hd2d.UPRIGHT) / Hd2d.TILE
	var look := Hd2d.card_material(model)
	look.set_shader_parameter("sway", 0.05)
	look.set_shader_parameter("round_off", 0.9)
	model.free()
	var groups := {}
	for y in range(-Hd2dGround.BEYOND.y, _ground.tiles.y + Hd2dGround.BEYOND.w, TREE_STEP):
		for x in range(-Hd2dGround.BEYOND.x, _ground.tiles.x + Hd2dGround.BEYOND.z, TREE_STEP):
			var tile := Vector2i(x + int(_h(x, y, 760) * 2.9), y + int(_h(x, y, 761) * 2.9))
			if not _near(tile) or tile.y > _front or _hides_ground(tile):
				continue
			var crowded := false
			for near: Vector2i in standing:
				crowded = crowded or (absi(near.x - tile.x) <= 2 and absi(near.y - tile.y) <= 1)
			if crowded:
				continue
			standing[tile] = true
			planted.append(tile)
			var group := Vector2i(floori(tile.x / 24.0), floori(tile.y / 24.0))
			if not groups.has(group):
				groups[group] = []
			groups[group].append(tile)
	for group in groups:
		for layer: Array in [[0.0, 1.0, 1.0, false], [0.7, 1.04, 0.74, true]]:
			var cards := MultiMesh.new()
			cards.transform_format = MultiMesh.TRANSFORM_3D
			cards.use_colors = true
			cards.mesh = Hd2d.quad()
			cards.instance_count = groups[group].size()
			for i in cards.instance_count:
				var tile: Vector2i = groups[group][i]
				var grown: float = (0.88 + _h(tile.x, tile.y, 762) * 0.34) * float(layer[1])
				var mirrored := (_h(tile.x, tile.y, 763) > 0.5) != bool(layer[3])
				var wide := region.z * unit.x * grown
				var at := Vector2(tile) * Hd2d.TILE + Vector2(8, 12)
				var origin := Hd2d.place(at, _ground.lift(at)) + Vector3(wide * (0.5 if mirrored else -0.5), -(region.w - float(box[3])) * unit.y * grown, -float(layer[0]))
				cards.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(-wide if mirrored else wide, region.w * unit.y * grown, 1.0)), origin))
				cards.set_instance_color(i, Color(0, float(layer[2]) * (0.78 + _h(tile.x, tile.y, 764) * 0.2), 0))
			var drawn := MultiMeshInstance3D.new()
			drawn.multimesh = cards
			drawn.material_override = look
			add_child(drawn)
