class_name TimedPress
extends Node2D
## A ring that closes on whoever is about to be struck. Confirm as it closes
## meets the blow: "perfect", "good", or "" for a press that was early or
## never came. It only times the press; what that is worth is the resolver's
## business (BattleResolver.timing_factor).

const LEAD := 0.58          # the ring is never on screen for less than this, at normal speed
const PERFECT := 0.065      # seconds either side, in real time at any battle speed
const GOOD := 0.15
const SETTLE := 0.06        # it closes this long before the blow, so a late press still counts
const DEAF := 0.1           # the press that chose the action is not an answer to it
const RIM := 10.0
const START := 31.0
const STRIKE := Color("ffd983")
const GUARD := Color("8fd0ff")

## Tools only: answers every ring with one of these, no press needed
## (chapter_playthrough, battle_recorder).
static var autopilot: Array = []

var quality := ""
var _length := LEAD
var _clock := 0.0
var _pressed := false
var _tint := STRIKE
var _struck: Array = []      # DuelistSprites; the ring keeps to them as they move
var _ended := -1.0


static func open(stage: Node2D, struck: Array, guarding: bool, seconds: float) -> TimedPress:
	var press := TimedPress.new()
	press._struck = struck
	press._tint = GUARD if guarding else STRIKE
	press._length = maxf(0.1, seconds - SETTLE)
	press.z_index = 130
	stage.add_child(press)
	return press


func _process(delta: float) -> void:
	_clock += delta
	if _ended >= 0.0:
		_ended += delta
		if _ended > 0.24:
			queue_free()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _pressed or _ended >= 0.0 or not event.is_action_pressed("interact") or event.is_echo():
		return
	if _clock / Engine.time_scale < DEAF:
		return
	_pressed = true
	quality = judge((_clock - _length) / Engine.time_scale)
	queue_redraw()


static func judge(offset: float) -> String:
	## How good a press `offset` real seconds from the ring's closing is.
	return "perfect" if absf(offset) <= PERFECT else ("good" if absf(offset) <= GOOD else "")


func close() -> String:
	## The blow lands: the answer, and the ring bursts or fades.
	if not autopilot.is_empty():
		quality = str(autopilot[randi() % autopilot.size()])
	_ended = 0.0
	return quality


func _draw() -> void:
	for sprite: DuelistSprite in _struck:
		if not is_instance_valid(sprite):
			continue
		var at := sprite.effect_origin()
		if _ended >= 0.0:
			var gone := clampf(_ended / 0.24, 0.0, 1.0)
			if quality != "":
				var burst := RIM + (20.0 if quality == "perfect" else 9.0) * (1.0 - pow(1.0 - gone, 2.0))
				_ring(at, burst, _tint.lightened(0.35), 1.0 - gone, 2.2 - gone * 1.4)
			continue
		var toward := clampf(_clock / _length, 0.0, 1.0)
		var shown := clampf(_clock / 0.12, 0.0, 1.0)
		var near := absf(_clock - _length) / Engine.time_scale <= PERFECT
		_ring(at, RIM, Color.WHITE if near else _tint, 0.9 * shown, 1.6 if near else 1.0)
		if _pressed and quality == "":
			continue                 # too early: the ring is spent
		_ring(at, lerpf(START, RIM, toward), _tint.lightened(0.2), (0.35 + 0.65 * toward) * shown, 1.4)


func _ring(at: Vector2, radius: float, colour: Color, strength: float, width: float) -> void:
	draw_arc(at, radius, 0.0, TAU, 40, Color(0.03, 0.02, 0.06, 0.55 * strength), width + 1.6)
	draw_arc(at, radius, 0.0, TAU, 40, Color(colour, strength), width)
