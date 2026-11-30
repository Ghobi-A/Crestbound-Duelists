extends Node
class_name AnomalyGlitch
## Intentional "wrongness" for hidden encounters (encounter `hidden`):
## the foe's sprite skips and drops frames, and the HUD briefly shudders.
## Presentation only: it reads nothing from and writes nothing to battle
## state, saves or data, and draws its own randomness (never the Dice).

var _targets: Array = []   # CanvasItems that skip
var _hud: Node   # a CanvasLayer (offset) or a CanvasItem (position)
var _rng := RandomNumberGenerator.new()
var _wait := 2.0


static func attach(parent: Node, targets: Array, hud: Node) -> AnomalyGlitch:
	var glitch := AnomalyGlitch.new()
	glitch._targets = targets
	glitch._hud = hud
	glitch._rng.randomize()
	parent.add_child(glitch)
	return glitch


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _rng.randf_range(2.5, 6.0)
	for target in _targets:
		if is_instance_valid(target) and target.modulate.a > 0.5:
			_skip(target)
	if is_instance_valid(_hud) and _rng.randf() < 0.35:
		_shudder(_hud)


func _skip(target: CanvasItem) -> void:
	# A displaced frame, then a missing one, then back as if nothing happened.
	var home: Vector2 = target.position
	var tween := create_tween()
	tween.tween_callback(func() -> void: target.position = home + Vector2(_rng.randi_range(-3, 3), _rng.randi_range(-1, 1)))
	tween.tween_interval(0.05)
	tween.tween_callback(func() -> void: target.visible = false)
	tween.tween_interval(0.04)
	tween.tween_callback(func() -> void:
		target.visible = true
		target.position = home)


func _shudder(item: Node) -> void:
	var key := "offset" if item is CanvasLayer else "position"
	var home: Vector2 = item.get(key)
	var tween := create_tween()
	for i in 3:
		tween.tween_callback(func() -> void: item.set(key, home + Vector2(_rng.randi_range(-2, 2), 0)))
		tween.tween_interval(0.03)
	tween.tween_callback(func() -> void: item.set(key, home))
