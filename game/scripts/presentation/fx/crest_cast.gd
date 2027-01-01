class_name CrestCast
extends Node2D
## What each attack throws across the field, composed from CrestFx. One node
## per attack, timed so the blow lands on `contact`, and gone when it ends.
## The damage, the hit-stop and the reaction stay with BattlePresentation.

const VISIONS := "res://assets/cinematics/visions/"
const LINGER := 1.7

## Attacks an Awakened fighter makes.
const AWAKENED := ["crimson_cleave", "bloodrush", "headsmans_leap", "tidewall", "aegis_tide", "seawall_crash",
	"flame_lance", "ember_rain", "sunfall", "void_chain", "unweave", "event_horizon",
	"shatterstep", "mirror_flurry", "final_glint", "thornlash", "regrowth", "worldroot_verdict",
	"kai_strike", "shoulder_check", "crest_flare", "overflow"]
## Everyday attacks: the same effects at a working size.
const EVERYDAY := {
	"kai_strike": "cut", "counterblow": "counter", "power_slash": "cut", "hilt_strike": "knock", "quick_strike": "pair",
	"feint_cut": "pair", "shield_bash": "knock", "guard_strike": "knock", "arcane_bolt": "comet", "flame": "maelstrom",
	"shadow_lash": "lash", "hybrid_strike": "leaf_cut", "steady_palm": "palm",
	# Kai before the Crest, and the first night it is his.
	"shoulder_check": "ram", "wild_swing": "wild", "trip": "trip", "follow_through": "follow", "steady_footing": "plant",
	"second_wind": "breath", "crest_flare": "flare", "overflow": "spill",
	# The people he meets on the road.
	"rowan_big_swing": "wild", "tough_haymaker": "wild", "squire_shield_drop": "drop", "challenger_sky_cut": "sky_cut",
	"reckless_charge": "ram", "danfor_shield_rush": "ram", "armor_break": "cut", "fortify": "plant", "focus_shift": "focus",
	"joey_stone": "stone", "joey_point": "point", "wick_rope": "rope",
	# Almyra and Hale.
	"avalanche": "quake", "shield_toss": "toss", "hex": "curse", "withering_curse": "curse", "voidfire": "voidfire",
	# Greymaw.
	"greymaw_frenzy": "claws", "greymaw_rend": "rend", "greymaw_feint": "claws", "greymaw_lunge": "bite", "greymaw_pounce": "maul",
	# The Riven, and what they were kept for.
	"wisp_flicker": "comet", "wisp_chill": "chill", "wisp_surge": "beam", "husk_slam": "fist", "husk_grind": "grind",
	"husk_topple": "topple", "husk_cavein": "topple", "anchor_pulse": "pulse", "anchor_knell": "knell", "anchor_seal": "seal",
	"choir_toll": "toll", "choir_dirge": "dirge", "choir_collapse": "topple", "choir_requiem": "requiem",
}
## Attacks that gather and let go, whoever throws them (the sounds of it).
const SPELLS := ["crest_flare", "overflow", "wisp_surge", "wisp_chill", "voidfire", "hex", "withering_curse", "anchor_knell",
	"choir_dirge", "choir_requiem"]

var show: Node                     # BattlePresentation: shake and floor light
var caster: DuelistSprite
var marks: Array[DuelistSprite] = []
var landed := true
var facing := 1.0
var contact := 0.5
var colours: Array = CrestFx.PALETTES.plain
var home := Vector2.ZERO           # the caster's feet
var hand := Vector2.ZERO
var foot := Vector2.ZERO           # the first target's feet
var body := Vector2.ZERO           # and middle
var over := 150                    # drawn above everyone
var under := 0                     # on the floor, under everyone


static func covers(move_id: String, awakened: bool) -> bool:
	return AWAKENED.has(move_id) if awakened else EVERYDAY.has(move_id)


static func play(show_: Node, stage: Node2D, actor: BattleUnit, caster_: DuelistSprite, marks_: Array[DuelistSprite],
		aim: DuelistSprite, move_id: String, contact_: float, awakened: bool) -> void:
	var cast := CrestCast.new()
	cast.show = show_
	cast.caster = caster_
	cast.marks = marks_
	cast.landed = not marks_.is_empty()
	cast.contact = maxf(contact_, 0.08)
	cast.facing = 1.0 if actor.team == "player" else -1.0
	cast.colours = CrestFx.palette(actor)
	cast.home = caster_.home_position
	cast.hand = caster_.effect_origin() + Vector2(cast.facing * 13.0, -4.0)
	var target := marks_[0] if cast.landed else aim
	if target != null:
		# A miss goes wide of the target, not through it.
		var wide := Vector2.ZERO if cast.landed else Vector2(cast.facing * 14.0, -10.0)
		cast.foot = target.home_position + wide * Vector2(1, 0)
		cast.body = target.home_position + Vector2(0, -19) + wide
	else:
		cast.foot = cast.home
		cast.body = cast.home + Vector2(0, -19)
	stage.add_child(cast)
	cast.call("_" + (move_id if awakened else str(EVERYDAY[move_id])))
	cast._at(cast.contact + LINGER, cast.queue_free)


func _at(seconds: float, what: Callable) -> void:
	create_tween().tween_callback(what).set_delay(maxf(seconds, 0.0))


func _hit(what: Callable) -> void:
	_at(contact, func() -> void:
		if landed: what.call())


func _shake(strength: float, way := Vector2.RIGHT) -> void:
	if show != null:
		show.shake(strength, way)


func _light(where: Vector2, strength: float, seconds: float) -> void:
	if show != null:
		show._light_floor(where, colours[1], strength, seconds)


func _world(picture: String, wash := Color.WHITE, duotone := 0.0) -> void:
	## The finishing blow happens somewhere else.
	CrestFx.domain(self, picture, home + Vector2(0, -20), colours[1], wash, duotone, contact * 0.55, contact * 0.45 + 0.50, 0.30)


# -- Crimson ------------------------------------------------------------

func _crimson_cleave() -> void:
	var middle := home.lerp(foot, 0.62) + Vector2(0, -15)
	for ring: Array in [[0.40, 74.0, 0.7], [0.62, 108.0, 2.4]]:
		_at(contact * ring[0], func() -> void:
			var turn := CrestFx.slash(self, home.lerp(middle, ring[0]) , ring[1], ring[2], colours, over, contact * 0.55, 5.6, 0.30, 1.0)
			turn.scale = Vector2(facing, 0.40)
			var spin := turn.create_tween()
			spin.tween_property(turn, "rotation", 0.0, contact * 0.5).from(0.16 * facing))
	_at(contact - 0.03, func() -> void:
		# The last turn lets go of a cut that runs the width of the field.
		var cut := CrestFx.slash(self, middle, 104.0, 0.0 if facing > 0 else PI, colours, over, 0.46, 2.5, 0.36)
		cut.glide(middle, middle + Vector2(facing * 118.0, 0), 0.46, 0.0, Tween.TRANS_QUART, Tween.EASE_OUT)
		CrestFx.shock(self, middle + Vector2(0, 17), 170.0, colours, under + 1, 0.5)
		_shake(3.4))
	_hit(func() -> void:
		for mark in marks:
			var at := mark.home_position + Vector2(0, -18)
			CrestFx.blast(self, at, 50.0, colours, over + 1, 0.34)
			CrestFx.spray(self, at, "spark", colours, over + 2, {"count": 22, "speed": 170.0, "way": Vector2(facing, -0.25), "spread": 34.0, "size": 5.0, "life": 0.45, "pull": 160.0}))


func _bloodrush() -> void:
	var turns := [-0.62, 0.70, -0.15]
	var shares := [0.42, 0.70, 1.0]
	for i in 3:
		_at(contact * shares[i] - 0.03, func() -> void:
			var way: float = turns[i] if facing > 0 else PI - turns[i]
			CrestFx.slash(self, body - Vector2.from_angle(way) * (27.0 + 5.0 * i), 74.0 + 14.0 * i, way, colours, over, 0.30, 2.6, 0.40)
			CrestFx.spray(self, body, "spark", colours, over + 1, {"count": 14, "speed": 150.0, "way": Vector2.from_angle(way), "spread": 24.0, "size": 5.0, "life": 0.4, "pull": 200.0})
			for k in 3:
				# The air he came through.
				var from := body + Vector2(-facing * randf_range(70, 96), randf_range(-17, 17))
				CrestFx.jet(self, from, from + Vector2(facing * 62.0, 0), 2.6, colours, over - 1, 0.07, 0.02, 0.16, {"ragged": 0.2}))
	_hit(func() -> void:
		for way: float in [-0.8, 0.8]:
			CrestFx.slash(self, body - Vector2.from_angle(way if facing > 0 else PI - way) * 40.0, 122.0, way if facing > 0 else PI - way, colours, over + 1, 0.36, 2.1, 0.30)
		CrestFx.blast(self, body, 62.0, colours, over, 0.36)
		CrestFx.shock(self, foot, 96.0, colours, under + 1)
		CrestFx.spray(self, body, "ember", colours, over + 2, {"count": 24, "speed": 120.0, "size": 4.0, "life": 0.7, "pull": 60.0})
		_shake(3.6))


func _headsmans_leap() -> void:
	_world("res://assets/cinematics/opening/s1_battlefield.png", Color(1.0, 0.13, 0.12), 0.88)
	CrestFx.fissure(self, home, 56.0, colours, under + 1, 0.9)
	CrestFx.spray(self, home, "dust", CrestFx.DUST, over, {"count": 14, "speed": 60.0, "spread": 80.0, "size": 7.0, "pull": 60.0})
	_at(contact - 0.07, func() -> void:
		# The whole height of the picture, over his head and down.
		var fall := 0.95 if facing > 0 else PI - 0.95
		CrestFx.slash(self, body + Vector2(-facing * 46.0, -44.0), 176.0, fall, colours, over, 0.42, 2.7 , 0.34))
	_hit(func() -> void:
		CrestFx.pillar(self, foot, 128.0, 46.0, colours, over - 1, 0.20)
		CrestFx.blast(self, body + Vector2(0, 8), 104.0, colours, over + 1, 0.46, 0.8)
		CrestFx.shock(self, foot, 210.0, colours, under + 1, 0.6)
		CrestFx.fissure(self, foot, 128.0, colours, under + 1, 1.3)
		for i in range(1, 4):
			# The ground keeps splitting past him.
			_at(0.05 * i, func() -> void:
				var next := foot + Vector2(facing * 27.0 * i, 0)
				CrestFx.fissure(self, next, 62.0 - 8.0 * i, colours, under + 1, 1.0)
				CrestFx.pillar(self, next, 62.0 - 13.0 * i, 20.0 - 3.0 * i, colours, over - 1, 0.06))
		CrestFx.spray(self, foot, "ember", colours, over + 2, {"count": 46, "speed": 190.0, "spread": 62.0, "size": 4.5, "life": 1.0, "pull": 170.0})
		CrestFx.spray(self, foot, "shard", CrestFx.RUBBLE, over + 1, {"count": 16, "speed": 170.0, "spread": 46.0, "size": 5.0, "life": 0.9, "pull": 330.0})
		_light(foot, 0.7, 0.8)
		_shake(6.5, Vector2(0.15, 1.0)))


# -- Azure --------------------------------------------------------------

func _surf(from: Vector2, to: Vector2, size: Vector2, start: float, arrive: float, z: int, spill := 0.42) -> void:
	## One wave from here to there: up out of the floor, across, and down.
	_at(start, func() -> void:
		var water := CrestFx.wave(self, from, size, facing, colours, z)
		var travel := arrive - start
		water.drive("swell", 0.12, 1.0, travel * 0.75, 0.0, Tween.EASE_OUT)
		water.glide(from - Vector2(0, size.y * 0.5), to - Vector2(0, size.y * 0.5), travel + spill, 0.0, Tween.TRANS_SINE, Tween.EASE_OUT)
		water.drive("fade", 0.0, 1.0, spill, travel, Tween.EASE_IN)
		water.gone(travel + spill))


func _splash(at: Vector2, count: int, speed: float) -> void:
	CrestFx.spray(self, at, "drop", colours, over + 2, {"count": count, "speed": speed, "way": Vector2(facing * 0.35, -1.0), "spread": 52.0, "size": 3.6, "life": 0.9, "pull": 300.0, "drag": 10.0})
	CrestFx.spray(self, at, "dust", [colours[3], colours[3], colours[2], colours[2]], over + 1, {"count": count / 2, "speed": speed * 0.5, "spread": 90.0, "size": 9.0, "life": 0.6, "pull": 20.0})


func _tidewall() -> void:
	var far := foot
	for mark in marks:
		if absf(mark.home_position.x - home.x) > absf(far.x - home.x):
			far = mark.home_position
	var start := home + Vector2(facing * 12.0, 9.0)
	_surf(start - Vector2(facing * 14.0, 4), Vector2(far.x, home.y + 3.0), Vector2(128, 66), contact * 0.30, contact, over - 1)
	_surf(start, Vector2(far.x + facing * 8.0, home.y + 12.0), Vector2(122, 46), contact * 0.42, contact + 0.06, over + 1)
	_at(contact * 0.35, func() -> void:
		CrestFx.shock(self, home, 90.0, colours, under + 1, 0.5)
		_splash(home + Vector2(facing * 14.0, 0), 14, 90.0))
	_hit(func() -> void:
		for mark in marks:
			CrestFx.geyser(self, mark.home_position, Vector2(46, 66), colours, over - 1, 0.10, 0.06, 0.36)
			_splash(mark.home_position + Vector2(0, -10), 24, 170.0)
			CrestFx.shock(self, mark.home_position, 84.0, colours, under + 1, 0.5)
		_shake(4.0))


func _aegis_tide() -> void:
	var pool := CrestFx.vortex(self, home, 116.0, colours, under + 1, {"power": 0.0, "spin": 4.0, "twist": 2.2})
	pool.scale = Vector2(1.0, 0.34)
	pool.drive("power", 0.0, 1.0, contact * 0.6)
	pool.gone(contact + 1.25)
	_at(contact + 0.8, func() -> void: pool.drive("power", 1.0, 0.0, 0.42))
	for i in 8:
		# The tide stands up out of the floor in a ring, with him inside it.
		var way := TAU * (i + 0.5) / 8.0
		var spot := home + Vector2(cos(way) * 36.0, sin(way) * 11.0)
		_at(contact * (0.30 + 0.07 * i), func() -> void:
			CrestFx.geyser(self, spot, Vector2(34, randf_range(56, 74)), colours, caster.z_index + (3 if sin(way) > 0.0 else -1), 0.20, 0.56)
			CrestFx.spray(self, spot, "drop", colours, over, {"count": 8, "speed": 120.0, "spread": 30.0, "size": 3.2, "life": 0.8, "pull": 260.0}))
	_at(contact, func() -> void:
		CrestFx.geyser(self, home + Vector2(0, -6), Vector2(78, 112), colours, caster.z_index - 2, 0.18, 0.44)
		var dome := CrestFx.shock(self, home + Vector2(0, -18), 92.0, colours, over, 0.55, 1.0, 0.12)
		dome.scale = Vector2.ONE
		CrestFx.shock(self, home, 130.0, colours, under + 1, 0.6)
		CrestFx.spray(self, home, "drop", colours, over, {"count": 34, "speed": 120.0, "spread": 24.0, "size": 3.4, "life": 1.1, "pull": 120.0, "reach": Vector2(26, 3), "over": 0.3})
		_light(home, 0.5, 0.8))


func _seawall_crash() -> void:
	_world(VISIONS + "azure.png", Color(0.35, 0.62, 1.0), 0.35)
	# A wave taller than the picture is wide of him, and it follows him down.
	_surf(Vector2(home.x - facing * 110.0, foot.y + 5.0), foot + Vector2(-facing * 34.0, 5), Vector2(300, 164), contact * 0.18, contact, caster.z_index - 3, 0.55)
	_surf(Vector2(home.x - facing * 80.0, foot.y + 18.0), foot + Vector2(-facing * 6.0, 18), Vector2(230, 88), contact * 0.42, contact + 0.05, over + 1, 0.50)
	CrestFx.shock(self, home, 100.0, colours, under + 1, 0.5)
	_splash(home, 18, 110.0)
	_hit(func() -> void:
		CrestFx.geyser(self, foot, Vector2(92, 146), colours, over - 1, 0.12, 0.30, 0.50)
		CrestFx.shock(self, foot, 230.0, colours, under + 1, 0.7)
		CrestFx.shock(self, foot, 140.0, colours, under + 1, 0.5, 0.32, 0.4)
		CrestFx.fissure(self, foot, 126.0, colours, under + 1, 1.3)
		_splash(foot + Vector2(0, -12), 60, 260.0)
		_at(0.22, func() -> void:
			# What went up comes back down as rain.
			CrestFx.spray(self, Vector2(foot.x, -6), "drop", colours, over + 2, {"count": 44, "speed": 210.0, "way": Vector2(0.1, 1), "spread": 5.0, "size": 2.8, "life": 0.7, "pull": 260.0, "reach": Vector2(84, 4), "over": 0.35, "drag": 0.0}))
		_light(foot, 0.6, 0.8)
		_shake(6.5, Vector2(0.15, 1.0)))


# -- Ember --------------------------------------------------------------

func _gathering(size: float, start: float, stop: float) -> void:
	var knot := CrestFx.vortex(self, hand, size, colours, over, {"power": 0.0, "spin": 11.0})
	knot.drive("power", 0.0, 1.0, (stop - start) * 0.7, start)
	knot.swell(Vector2.ONE * 0.3, Vector2.ONE, stop - start, start)
	_at(stop, func() -> void:
		knot.drive("power", 1.0, 0.0, 0.16)
		knot.swell(knot.scale, Vector2.ONE * 1.6, 0.16)
		knot.gone(0.18))
	_at(start, func() -> void:
		CrestFx.spray(self, hand, "ember", colours, over + 1, {"count": 22, "speed": 8.0, "size": 3.0, "life": stop - start, "pull": 0.0, "reach": Vector2(26, 22), "inward": 190.0, "swirl": 90.0, "drag": 0.0}))


func _flame_lance() -> void:
	_gathering(54.0, 0.0, contact * 0.84)
	_at(contact - 0.07, func() -> void:
		var end := Vector2(body.x + facing * 76.0, body.y)
		CrestFx.jet(self, hand, end, 46.0, colours, over, 0.08, 0.24, 0.30, {"speed": 13.0, "ragged": 0.62, "flare": 0.7})
		CrestFx.jet(self, hand, end, 17.0, [colours[1], colours[3], colours[2], colours[2]], over + 1, 0.07, 0.22, 0.24, {"speed": 18.0, "ragged": 0.35})
		for i in 4:
			# Hoops of heat stand along the line it burned.
			_at(0.02 + 0.03 * i, func() -> void:
				var hoop := CrestFx.shock(self, hand.lerp(body, 0.18 + 0.24 * i), 46.0 + 5.0 * i, colours, over + 1, 0.34, 1.0, 0.16)
				hoop.scale = Vector2(0.34, 1.0))
		_shake(3.2))
	_hit(func() -> void:
		CrestFx.blast(self, body, 92.0, colours, over + 2, 0.55, 0.7)
		CrestFx.shock(self, foot, 110.0, colours, under + 1)
		CrestFx.spray(self, body, "ember", colours, over + 3, {"count": 34, "speed": 190.0, "way": Vector2(facing, -0.4), "spread": 48.0, "size": 4.0, "life": 0.8, "pull": 110.0})
		_light(foot, 0.5, 0.6))


func _meteor(at: Vector2, size: float, lands: float) -> void:
	var fall := Vector2(facing * 46.0, 132.0)
	_at(lands - 0.24, func() -> void:
		var back := fall.normalized() * size * 2.4
		var rock := CrestFx.jet(self, at - fall - back, at - fall + back, size * 1.7, colours, over, 0.01, 0.24, 0.02, {"speed": 7.0, "ragged": 0.75, "comet": 1.0})
		rock.glide(at - fall - back * 0.6, at - back * 0.6, 0.24, 0.0, Tween.TRANS_QUAD, Tween.EASE_IN))
	_at(lands, func() -> void:
		CrestFx.blast(self, at + Vector2(0, -size * 0.45), size * 4.0, colours, over + 1, 0.48, 0.4)
		CrestFx.shock(self, at, size * 5.4, colours, under + 1, 0.4)
		CrestFx.fissure(self, at, size * 3.8, colours, under + 1, 1.0)
		CrestFx.spray(self, at, "ember", colours, over + 2, {"count": int(size), "speed": 90.0 + size * 3.0, "spread": 62.0, "size": 3.4, "life": 0.7, "pull": 190.0})
		_shake(1.0 + size * 0.09, Vector2(0.2, 1.0)))


func _ember_rain() -> void:
	_gathering(46.0, 0.0, contact * 0.55)
	var targets: Array[Vector2] = []
	for mark in marks:
		targets.append(mark.home_position)
	if targets.is_empty():
		targets.append(foot)
	for i in 9:
		var spot := targets[i % targets.size()] + Vector2(randf_range(-32, 32), randf_range(-9, 9))
		_meteor(spot, randf_range(9.0, 14.0), contact * (0.62 + 0.36 * randf()) if i < 5 else contact + 0.06 * (i - 4))
	for spot in targets:
		_meteor(spot, 21.0, contact)
	_light(foot, 0.4, contact + 0.5)


func _sunfall() -> void:
	_world(VISIONS + "ember.png")
	_gathering(48.0, 0.0, contact * 0.4)
	var high := Vector2(foot.x - facing * 26.0, 30.0)
	var size := 156.0
	var star := CrestFx.quad(self, "sun", high, Vector2.ONE * size, colours, over)
	star.swell(Vector2.ONE * 0.05, Vector2.ONE, contact * 0.72, contact * 0.12)
	star.glide(high, body + Vector2(0, 4), contact * 0.24, contact * 0.76, Tween.TRANS_CUBIC, Tween.EASE_IN)
	star.gone(contact + 0.03)
	CrestFx.spray(self, high, "ember", colours, over + 1, {"count": 40, "speed": 10.0, "size": 3.6, "life": contact * 0.8, "pull": 0.0, "reach": Vector2(80, 44), "inward": 230.0, "swirl": 120.0, "drag": 0.0})
	_light(foot, 0.6, contact)
	_at(contact, func() -> void:
		CrestFx.blast(self, body, 214.0, colours, over + 1, 0.75, 1.3)
		CrestFx.pillar(self, foot, 150.0, 78.0, colours, over, 0.26)
		CrestFx.shock(self, foot, 270.0, colours, under + 1, 0.7)
		CrestFx.shock(self, foot, 150.0, colours, under + 1, 0.5, 0.32, 0.45)
		CrestFx.fissure(self, foot, 150.0, colours, under + 1, 1.5)
		CrestFx.spray(self, foot, "ember", colours, over + 2, {"count": 70, "speed": 240.0, "spread": 78.0, "size": 4.6, "life": 1.2, "pull": 130.0})
		_light(foot, 0.9, 1.0)
		_shake(7.5, Vector2(0.2, 1.0)))


# -- Eclipse ------------------------------------------------------------

func _pull_in(at: Vector2, seconds: float, reach: float) -> void:
	CrestFx.spray(self, at, "ember", colours, over + 2, {"count": 34, "speed": 10.0, "size": 3.0, "life": seconds, "pull": 0.0, "reach": Vector2(reach, reach * 0.8), "inward": 260.0, "swirl": 170.0, "drag": 0.0})


func _maelstrom_at(at: Vector2, size: float, hold: float) -> void:
	## The swirl bites, turns on the spot, and closes on itself.
	var storm := CrestFx.vortex(self, at, size, colours, over, {"spin": 9.0})
	var run := storm.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	run.tween_property(storm, "scale", Vector2.ONE, 0.16).from(Vector2.ONE * 0.45)
	run.tween_interval(hold)
	run.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	run.tween_property(storm, "scale", Vector2.ONE * 0.05, 0.20)
	storm.gone(0.36 + hold)
	_pull_in(at, 0.3 + hold, size * 0.6)
	_at(0.34 + hold, func() -> void:
		CrestFx.shock(self, at, size * 1.3, colours, over + 1, 0.3, 1.0, 0.14)
		CrestFx.spray(self, at, "spark", colours, over + 2, {"count": 16, "speed": 130.0, "size": 4.0, "life": 0.35, "pull": 0.0}))


func _void_chain() -> void:
	var storm := CrestFx.vortex(self, hand, 58.0, colours, over + 1, {"power": 0.0, "spin": 9.0})
	storm.drive("power", 0.0, 1.0, contact * 0.35)
	storm.swell(Vector2.ONE * 0.2, Vector2.ONE, contact * 0.60)
	storm.glide(hand, body, contact * 0.34, contact * 0.66, Tween.TRANS_QUAD, Tween.EASE_IN)
	storm.gone(contact)
	_pull_in(hand, contact * 0.6, 30.0)
	_hit(func() -> void:
		_maelstrom_at(body, 98.0, 0.22)
		CrestFx.shock(self, foot, 100.0, colours, under + 1)
		_shake(3.2))


func _unweave() -> void:
	_gathering(52.0, 0.0, contact * 0.80)
	_at(contact - 0.07, func() -> void:
		var end := Vector2(body.x + facing * 66.0, body.y)
		CrestFx.jet(self, hand, end, 42.0, colours, over, 0.08, 0.26, 0.30, {"speed": 15.0, "hollow": 1.0, "ragged": 0.6, "flare": 0.5}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 74.0, colours, over + 1, 0.42, 0.5)
		CrestFx.shock(self, body, 84.0, colours, over + 1, 0.36, 1.0, 0.14)
		_shake(3.0)
		for i in 6:
			# What held him together comes back along the line in threads.
			_at(0.10 + 0.035 * i, func() -> void:
				var from := body + Vector2(randf_range(-8, 8), randf_range(-16, 14))
				var middle := from.lerp(hand, 0.55) + Vector2(0, randf_range(-26, 20))
				CrestFx.jet(self, from, middle, 4.5, colours, over + 1, 0.10, 0.02, 0.18, {"ragged": 0.3, "speed": 9.0})
				_at(0.07, func() -> void:
					CrestFx.jet(self, middle, hand, 4.0, colours, over + 1, 0.10, 0.02, 0.18, {"ragged": 0.3, "speed": 9.0})))
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 30, "speed": 210.0, "way": Vector2(-facing, -0.15), "spread": 22.0, "size": 4.4, "life": 0.5, "pull": 0.0}))


func _event_horizon() -> void:
	_world(VISIONS + "eclipse.png")
	var at := body + Vector2(0, -10)
	var disc := CrestFx.vortex(self, at, 196.0, colours, over, {"spin": 6.0, "twist": 2.0, "power": 0.0})
	disc.rotation = -0.22 * facing
	disc.scale = Vector2(1.0, 0.30)
	disc.drive("power", 0.0, 1.1, contact * 0.45, contact * 0.22)
	var hole := CrestFx.vortex(self, at, 124.0, colours, over + 1, {"hole": 0.44, "spin": 8.0})
	hole.swell(Vector2.ONE * 0.02, Vector2.ONE, contact * 0.62, contact * 0.20)
	_at(contact * 0.2, func() -> void: _pull_in(at, contact * 0.75, 92.0))
	_at(contact * 0.5, func() -> void: _pull_in(at, contact * 0.45, 70.0))
	_at(contact * 0.86, func() -> void:
		# It closes, with everything it took still inside.
		for piece: CrestFx.Quad in [disc, hole]:
			var shut := piece.create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			shut.tween_property(piece, "scale", Vector2(0.02, 0.02), contact * 0.13)
			piece.gone(contact * 0.14))
	_light(foot, 0.6, contact)
	_at(contact, func() -> void:
		CrestFx.blast(self, at, 200.0, colours, over + 1, 0.70, 1.4)
		CrestFx.pillar(self, foot, 150.0, 60.0, colours, over, 0.24, {"hollow": 0.9})
		CrestFx.shock(self, at, 230.0, colours, over + 2, 0.55, 1.0, 0.10)
		CrestFx.shock(self, foot, 250.0, colours, under + 1, 0.7)
		CrestFx.fissure(self, foot, 132.0, colours, under + 1, 1.4)
		CrestFx.spray(self, at, "spark", colours, over + 3, {"count": 56, "speed": 280.0, "size": 5.0, "life": 0.7, "pull": 0.0, "drag": 160.0})
		_light(foot, 0.8, 0.9)
		_shake(7.0))


# -- Glass --------------------------------------------------------------

func _shatter(at: Vector2, count: int, speed: float) -> void:
	CrestFx.spray(self, at, "shard", colours, over + 2, {"count": count, "speed": speed, "size": 5.4, "life": 0.85, "pull": 210.0, "drag": 60.0})
	CrestFx.spray(self, at, "spark", colours, over + 3, {"count": count / 2, "speed": speed * 1.5, "size": 4.0, "life": 0.32, "pull": 0.0})


func _phantom(at: Vector2, flip: bool, seconds: float) -> void:
	## A reflection of the attacker, standing somewhere they are not.
	var sprite := caster._sprite
	if sprite == null:
		return
	var ghost := sprite.duplicate(0) as Sprite2D
	add_child(ghost)
	ghost.global_transform = sprite.global_transform
	ghost.global_position += (get_parent() as Node2D).global_transform.basis_xform(at - caster.position)
	if flip:
		ghost.flip_h = not ghost.flip_h
		ghost.global_position.x += (caster.global_position.x - sprite.global_position.x) * 2.0 - sprite.region_rect.size.x * sprite.global_scale.x
	ghost.z_index = over - 2
	ghost.modulate = Color(colours[1].lightened(0.45), 0.0)
	var run := ghost.create_tween()
	run.tween_property(ghost, "modulate:a", 0.85, 0.05)
	run.tween_property(ghost, "modulate:a", 0.0, seconds)
	run.tween_callback(ghost.queue_free)


func _shatterstep() -> void:
	_at(contact * 0.44, func() -> void:
		# He breaks like a pane where he stood.
		_phantom(home, false, 0.22)
		_shatter(home + Vector2(0, -20), 22, 90.0)
		CrestFx.shock(self, home, 70.0, colours, under + 1, 0.4))
	_at(contact - 0.03, func() -> void:
		for i in 2:
			_at(0.06 * i, func() -> void:
				var way := (-0.35 if i == 0 else 0.55)
				CrestFx.slash(self, body - Vector2(facing * 38.0, 0), 104.0 + 14.0 * i, way if facing > 0 else PI - way, colours, over + i, 0.32, 2.2, 0.26)))
	_hit(func() -> void:
		_shatter(body, 26, 170.0)
		CrestFx.shock(self, body, 86.0, colours, over + 1, 0.32, 1.0, 0.10)
		_shake(3.0))


func _mirror_flurry() -> void:
	var shares := [0.30, 0.46, 0.62, 0.80]
	for i in 4:
		_at(contact * shares[i], func() -> void:
			var side := facing * (1.0 if i % 2 == 0 else -1.0)
			_phantom(foot + Vector2(side * 27.0, -7.0 + 5.0 * i), (i % 2 == 0), 0.34)
			var way := [2.6, -0.5, 3.7, 0.6][i] as float
			_at(0.05, func() -> void:
				CrestFx.slash(self, body - Vector2.from_angle(way if facing > 0 else PI - way) * 28.0, 78.0 + 6.0 * i, way if facing > 0 else PI - way, colours, over + i % 2, 0.26, 2.4, 0.30)
				_shatter(body + Vector2(randf_range(-7, 7), randf_range(-10, 8)), 9, 130.0)))
	_hit(func() -> void:
		for way: float in [-0.7, 0.7, PI]:
			CrestFx.slash(self, body - Vector2.from_angle(way) * 48.0, 132.0, way, colours, over + 2, 0.40, 1.9, 0.20)
		CrestFx.blast(self, body, 84.0, colours, over + 1, 0.36, 1.0)
		CrestFx.shock(self, foot, 120.0, colours, under + 1)
		_shatter(body, 40, 230.0)
		_shake(4.2))


func _final_glint() -> void:
	_world(VISIONS + "glass.png")
	# Nothing moves but the dust, and then the picture is in two pieces.
	CrestFx.spray(self, Vector2(160, 60), "ember", colours, over, {"count": 26, "speed": 5.0, "size": 2.0, "life": contact + 0.3, "pull": 4.0, "reach": Vector2(150, 56), "drag": 0.0})
	_at(contact - 0.10, func() -> void:
		var glint := CrestFx.blast(self, hand + Vector2(0, -6), 40.0, colours, over + 2, 0.22, 2.2)
		glint.rotation = 0.4)
	_at(contact - 0.02, func() -> void:
		var way := Vector2(facing, -0.24)
		CrestFx.sever(self, body, way, colours[1], 0.30)
		_shake(2.0, way))
	_hit(func() -> void:
		_at(0.36, func() -> void:
			# The cut is felt a moment after it is seen.
			for i in 5:
				var way := -0.24 + (i - 2) * 0.42
				CrestFx.slash(self, body - Vector2.from_angle(way if facing > 0 else PI - way) * 56.0, 150.0 - 12.0 * absf(i - 2), way if facing > 0 else PI - way, colours, over + 1, 0.34, 1.5, 0.16)
			CrestFx.blast(self, body, 130.0, colours, over + 1, 0.42, 1.6)
			CrestFx.shock(self, foot, 200.0, colours, under + 1, 0.6)
			_shatter(body, 64, 280.0)
			_light(foot, 0.8, 0.7)
			_shake(6.0, Vector2(facing, -0.24))))


# -- Verdant ------------------------------------------------------------

func _leaves(at: Vector2, count: int, speed: float, reach := Vector2(4, 4)) -> void:
	CrestFx.spray(self, at, "leaf", [Color("1d5a26"), Color("4fb648"), Color("d3ee7c"), Color.WHITE], over + 2, {"count": count, "speed": speed, "spread": 90.0, "size": 4.6, "life": 1.2, "pull": 46.0, "drag": 70.0, "swirl": 50.0, "reach": reach})


func _thicket(at: Vector2, count: int, height: float, z: int, hold := 0.5) -> void:
	for i in count:
		var side := (float(i) + 0.5) / count * 2.0 - 1.0 + randf_range(-0.12, 0.12)
		var tall := height * randf_range(0.72, 1.08) * (1.0 - absf(side) * 0.35)
		CrestFx.root(self, at + Vector2(side * minf(height * 0.42, 26.0), randf_range(-3, 5)), tall, -side * randf_range(0.45, 0.85), colours,
			z + (1 if i % 2 == 0 else -2), randf_range(0.14, 0.24), hold, height * 0.062 + 2.0)


func _thornlash() -> void:
	_at(contact * 0.52, func() -> void:
		var arc := CrestFx.slash(self, home + Vector2(facing * 26.0, -16), 128.0, -0.1 if facing > 0 else PI + 0.1, colours, over, 0.42, 3.0, 0.30)
		arc.glide(home + Vector2(facing * 20.0, -16), foot + Vector2(-facing * 16.0, -16), 0.30, 0.0, Tween.TRANS_QUAD, Tween.EASE_OUT)
		_leaves(home + Vector2(facing * 24.0, -18), 10, 80.0))
	_hit(func() -> void:
		for mark in marks:
			var at := mark.home_position
			_thicket(at + Vector2(0, 2), 7, 58.0, mark.z_index, 0.42)
			CrestFx.blast(self, at + Vector2(0, -16), 58.0, colours, over, 0.36)
			CrestFx.shock(self, at, 84.0, colours, under + 1)
			_leaves(at + Vector2(0, -14), 14, 120.0)
		_shake(3.2))


func _regrowth() -> void:
	var ring := CrestFx.vortex(self, home, 124.0, colours, under + 1, {"power": 0.0, "spin": 2.4, "twist": 1.6})
	ring.scale = Vector2(1.0, 0.34)
	ring.drive("power", 0.0, 1.0, contact * 0.7)
	_at(contact + 0.75, func() -> void:
		ring.drive("power", 1.0, 0.0, 0.42)
		ring.gone(0.44))
	_at(contact * 0.4, func() -> void: _thicket(home + Vector2(0, 5), 7, 46.0, caster.z_index, contact * 0.6 + 0.5))
	_at(contact, func() -> void:
		CrestFx.pillar(self, home, 112.0, 58.0, colours, caster.z_index - 3, 0.50, {"ragged": 0.75, "speed": 2.4})
		CrestFx.shock(self, home, 150.0, colours, under + 1, 0.7)
		_leaves(home, 26, 90.0, Vector2(28, 4))
		CrestFx.spray(self, home, "ember", colours, over + 1, {"count": 34, "speed": 52.0, "spread": 16.0, "size": 3.4, "life": 1.3, "pull": -34.0, "reach": Vector2(30, 5), "over": 0.4})
		_light(home, 0.5, 0.9))


func _worldroot_verdict() -> void:
	_world(VISIONS + "verdant.png")
	for i in 7:
		# It comes along under the floor first.
		var along := (i + 1) / 8.0
		_at(contact * (0.42 + 0.5 * along), func() -> void:
			var at := home.lerp(foot, along) + Vector2(0, randf_range(-2, 6))
			CrestFx.fissure(self, at, 38.0, colours, under + 1, 0.8)
			CrestFx.root(self, at, 16.0 + 26.0 * along, facing * randf_range(0.2, 0.8), colours, caster.z_index + 2, 0.12, 0.30, 5.0 + 2.0 * along)
			CrestFx.spray(self, at, "dust", CrestFx.DUST, over, {"count": 6, "speed": 60.0, "spread": 50.0, "size": 6.0, "life": 0.5}))
	_at(contact - 0.05, func() -> void:
		var depth := marks[0].z_index if landed else int(foot.y)
		_thicket(foot + Vector2(0, 3), 9, 98.0, depth, 0.62)
		_thicket(foot + Vector2(0, 8), 5, 52.0, depth + 2, 0.58))
	_at(contact, func() -> void:
		CrestFx.pillar(self, foot, 150.0, 74.0, colours, int(foot.y) - 4, 0.40, {"ragged": 0.6, "speed": 4.0})
		CrestFx.shock(self, foot, 240.0, colours, under + 1, 0.7)
		CrestFx.fissure(self, foot, 148.0, colours, under + 1, 1.5)
		CrestFx.blast(self, body, 96.0, colours, over + 1, 0.42, 0.7)
		_leaves(body, 40, 210.0)
		CrestFx.spray(self, foot, "shard", CrestFx.RUBBLE, over + 1, {"count": 20, "speed": 190.0, "spread": 50.0, "size": 5.0, "life": 0.9, "pull": 330.0})
		_light(foot, 0.7, 0.9)
		_shake(6.5, Vector2(0.15, 1.0)))


# -- The Unsettled Crest ------------------------------------------------

func _kai_strike() -> void:
	for i in 2:
		_at(contact * (0.6 if i == 0 else 1.0) - 0.03, func() -> void:
			var way := (-0.6 if i == 0 else 0.5)
			CrestFx.slash(self, body - Vector2(facing * 32.0, 0), 84.0 + 20.0 * i, way if facing > 0 else PI - way, colours, over, 0.32, 2.5, 0.38))
	_hit(func() -> void:
		CrestFx.blast(self, body, 60.0, colours, over + 1, 0.34, 0.8)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 22, "speed": 170.0, "size": 4.6, "life": 0.4, "pull": 60.0})
		_shake(2.8))


func _shoulder_check() -> void:
	_at(contact * 0.62, func() -> void:
		CrestFx.jet(self, home + Vector2(0, -16), body, 34.0, colours, over - 3, contact * 0.36, 0.0, 0.24, {"ragged": 0.7, "flare": 0.4}))
	_hit(func() -> void:
		var wall := CrestFx.shock(self, body, 104.0, colours, over + 1, 0.42, 1.0, 0.24)
		wall.scale = Vector2(0.42, 1.0)
		CrestFx.blast(self, body, 72.0, colours, over, 0.36, 0.6)
		CrestFx.shock(self, foot, 110.0, colours, under + 1)
		CrestFx.spray(self, body, "ember", colours, over + 2, {"count": 24, "speed": 180.0, "way": Vector2(facing, -0.2), "spread": 36.0, "size": 4.0, "life": 0.6})
		_shake(4.0))


func _crest_flare() -> void:
	_gathering(60.0, 0.0, contact * 0.82)
	_at(contact - 0.06, func() -> void:
		CrestFx.jet(self, hand, body + Vector2(facing * 34.0, 0), 34.0, colours, over, 0.07, 0.14, 0.26, {"speed": 13.0, "flare": 0.8}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 98.0, colours, over + 1, 0.50, 1.4)
		CrestFx.shock(self, foot, 120.0, colours, under + 1)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 30, "speed": 220.0, "size": 4.8, "life": 0.5, "pull": 0.0, "drag": 120.0})
		_shake(3.6))


func _overflow() -> void:
	_world(VISIONS + "choir.png", Color(0.95, 0.72, 1.0), 0.35)
	# The Crest is not his yet, and it gets out of him on all sides.
	var core := home + Vector2(0, -20)
	var storm := CrestFx.vortex(self, core, 128.0, colours, caster.z_index - 1, {"power": 0.0, "spin": 8.0})
	storm.drive("power", 0.0, 1.0, contact * 0.6)
	storm.swell(Vector2.ONE * 0.3, Vector2.ONE, contact * 0.9)
	_pull_in(core, contact * 0.8, 74.0)
	_at(contact, func() -> void:
		storm.drive("power", 1.0, 0.0, 0.4)
		storm.gone(0.42)
		CrestFx.jet(self, core + Vector2(facing * 8.0, 0), body + Vector2(facing * 70.0, 0), 58.0, colours, over, 0.06, 0.24, 0.32, {"speed": 14.0, "flare": 0.9, "ragged": 0.7})
		CrestFx.blast(self, body, 168.0, colours, over + 1, 0.65, 1.5)
		CrestFx.pillar(self, foot, 140.0, 54.0, colours, over - 1, 0.22)
		CrestFx.shock(self, foot, 230.0, colours, under + 1, 0.7)
		CrestFx.fissure(self, foot, 126.0, colours, under + 1, 1.3)
		CrestFx.fissure(self, home, 92.0, colours, under + 1, 1.2)
		CrestFx.spray(self, body, "ember", colours, over + 2, {"count": 56, "speed": 240.0, "size": 4.4, "life": 1.0, "pull": 60.0})
		_light(foot, 0.8, 0.9)
		_shake(6.5))


# -- Everyday attacks ---------------------------------------------------

func _swing(size: float, way: float, delay := 0.0, girth := 0.36, carry := 0.0) -> void:
	_at(contact - 0.04 + delay, func() -> void:
		var turned := way if facing > 0 else PI - way
		var from := body - Vector2.from_angle(turned) * size * 0.36
		var cut := CrestFx.slash(self, from, size, turned, colours, over, 0.34, 2.5, girth)
		if carry > 0.0:
			cut.glide(from, from + Vector2.from_angle(turned) * carry, 0.34, 0.0, Tween.TRANS_QUART, Tween.EASE_OUT))


func _through(width: float, reach: float, tilt := 0.0) -> void:
	## The line a quick blade leaves in the air behind it.
	_at(contact - 0.02, func() -> void:
		var along := Vector2(facing, tilt) * reach
		CrestFx.jet(self, body - along, body + along, width, colours, over + 1, 0.05, 0.05, 0.22, {"ragged": 0.25, "speed": 12.0}))


func _cut() -> void:
	_swing(88.0, -0.25, 0.0, 0.38, 26.0)
	_hit(func() -> void:
		CrestFx.blast(self, body, 48.0, colours, over, 0.32, 0.4)
		CrestFx.shock(self, foot, 76.0, colours, under + 1, 0.38)
		CrestFx.spray(self, body, "spark", colours, over + 1, {"count": 18, "speed": 160.0, "way": Vector2(facing, -0.3), "spread": 38.0, "size": 4.6, "life": 0.42, "pull": 170.0})
		CrestFx.spray(self, foot, "dust", CrestFx.DUST, over - 1, {"count": 8, "speed": 46.0, "way": Vector2(facing, -0.3), "spread": 60.0, "size": 7.0, "life": 0.6, "pull": 10.0}))


func _counter() -> void:
	_swing(104.0, 0.45, 0.0, 0.40, 20.0)
	_through(5.0, 52.0, -0.5)
	_hit(func() -> void:
		CrestFx.blast(self, body, 60.0, colours, over, 0.34, 1.0)
		CrestFx.shock(self, foot, 92.0, colours, under + 1, 0.42)
		CrestFx.spray(self, body, "spark", colours, over + 1, {"count": 22, "speed": 180.0, "way": Vector2(facing, -0.7), "spread": 34.0, "size": 4.8, "life": 0.45, "pull": 170.0}))


func _knock() -> void:
	var water: bool = colours == CrestFx.PALETTES.azure
	if water:
		# A shoulder of the tide comes through behind the shield.
		_surf(home.lerp(foot, 0.45) + Vector2(0, 9), foot + Vector2(facing * 2.0, 9), Vector2(74, 42), contact * 0.45, contact, over, 0.34)
	_hit(func() -> void:
		var wall := CrestFx.shock(self, body + Vector2(-facing * 5.0, 0), 78.0, colours, over + 1, 0.36, 1.0, 0.26)
		wall.scale = Vector2(0.44, 1.0)
		CrestFx.blast(self, body, 46.0, colours, over, 0.32, 0.4)
		CrestFx.shock(self, foot, 80.0, colours, under + 1, 0.40)
		if water:
			_splash(body, 16, 130.0)
		else:
			CrestFx.spray(self, body, "spark", colours, over + 1, {"count": 16, "speed": 140.0, "way": Vector2(facing, -0.6), "spread": 44.0, "size": 4.0, "life": 0.45, "pull": 220.0}))


func _pair() -> void:
	_swing(78.0, -0.55, -0.05, 0.28, 12.0)
	_swing(86.0, 0.60, 0.05, 0.28, 16.0)
	_through(4.0, 50.0, -0.16)
	_hit(func() -> void:
		CrestFx.blast(self, body, 36.0, colours, over + 1, 0.24, 0.9)
		CrestFx.spray(self, body, "shard", colours, over + 1, {"count": 13, "speed": 130.0, "size": 4.0, "life": 0.6, "pull": 220.0})
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 10, "speed": 170.0, "size": 3.8, "life": 0.28, "pull": 0.0}))


func _comet() -> void:
	var start := contact * 0.55
	_gathering(30.0, 0.0, start)
	_at(start, func() -> void:
		var flight := contact - start
		var lead := Vector2(facing * 13.0, 0)
		var bolt := CrestFx.jet(self, hand - Vector2(facing * 46.0, 0), hand + Vector2(facing * 6.0, 0), 20.0, colours, over, 0.02, flight, 0.03, {"speed": 8.0, "ragged": 0.7, "comet": 1.0})
		bolt.glide(hand - lead, body - lead, flight, 0.0, Tween.TRANS_QUAD, Tween.EASE_IN))
	_hit(func() -> void:
		CrestFx.blast(self, body, 56.0, colours, over + 1, 0.42, 0.4)
		CrestFx.shock(self, foot, 62.0, colours, under + 1, 0.36)
		CrestFx.spray(self, body, "ember", colours, over + 2, {"count": 16, "speed": 120.0, "way": Vector2(facing, -0.5), "spread": 60.0, "size": 3.2, "life": 0.6, "pull": 130.0}))


func _maelstrom() -> void:
	## The Sorcerer's own clip spins the swirl up in his palm; this is it
	## arriving on the other side.
	_hit(func() -> void:
		_maelstrom_at(body, 66.0, 0.10)
		CrestFx.shock(self, foot, 62.0, colours, under + 1, 0.36))


func _lash() -> void:
	_at(contact - 0.08, func() -> void:
		CrestFx.jet(self, hand, body + Vector2(facing * 14.0, 0), 17.0, colours, over, 0.08, 0.05, 0.20, {"hollow": 0.8, "speed": 12.0}))
	_hit(func() -> void:
		CrestFx.slash(self, body - Vector2(facing * 27.0, 0), 78.0, -0.4 if facing > 0 else PI + 0.4, colours, over + 1, 0.30, 2.6, 0.32)
		CrestFx.blast(self, body, 34.0, colours, over, 0.30))


func _leaf_cut() -> void:
	_swing(88.0, 0.30, 0.0, 0.36, 24.0)
	_hit(func() -> void:
		CrestFx.blast(self, body, 44.0, colours, over, 0.32, 0.3)
		CrestFx.shock(self, foot, 76.0, colours, under + 1, 0.38)
		_thicket(foot + Vector2(0, 3), 3, 21.0, int(foot.y), 0.16)
		_leaves(body, 14, 120.0))


func _palm() -> void:
	_hit(func() -> void:
		CrestFx.shock(self, body, 84.0, colours, over + 1, 0.40, 1.0, 0.24)
		CrestFx.blast(self, body, 52.0, colours, over, 0.34, 0.8)
		CrestFx.shock(self, foot, 76.0, colours, under + 1, 0.38)
		_leaves(body, 10, 110.0))


# -- The road: weight and dust, no Crest --------------------------------

func _kick_up(at: Vector2, count: int, speed: float, way := Vector2.ZERO) -> void:
	CrestFx.spray(self, at, "dust", CrestFx.DUST, over - 1, {"count": count, "speed": speed, "way": way if way != Vector2.ZERO else Vector2(facing * 0.4, -0.5), "spread": 70.0, "size": 8.0, "life": 0.7, "pull": 14.0})


func _rubble(at: Vector2, count: int, speed: float) -> void:
	CrestFx.spray(self, at, "shard", CrestFx.RUBBLE, over + 1, {"count": count, "speed": speed, "way": Vector2(facing * 0.3, -1.0), "spread": 48.0, "size": 4.6, "life": 0.8, "pull": 330.0})


func _stage_left(share: float) -> Vector2:
	## Somewhere on the line between the two of them.
	return home.lerp(foot, share)


func _ram() -> void:
	# Three footfalls, then all of the weight at once.
	for i in 3:
		_at(contact * (0.42 + 0.18 * i), func() -> void:
			_kick_up(_stage_left(0.18 + 0.26 * i), 5, 42.0, Vector2(-facing, -0.5)))
	_at(contact * 0.70, func() -> void:
		for k in 3:
			var from := body + Vector2(-facing * (58.0 + 9.0 * k), -9.0 + 9.0 * k)
			CrestFx.jet(self, from, from + Vector2(facing * 44.0, 0), 2.4, colours, over - 2, 0.05, 0.02, 0.18, {"ragged": 0.2}))
	_hit(func() -> void:
		var wall := CrestFx.shock(self, body + Vector2(-facing * 3.0, 0), 94.0, colours, over + 1, 0.40, 1.0, 0.24)
		wall.scale = Vector2(0.42, 1.0)
		CrestFx.blast(self, body, 58.0, colours, over, 0.34, 0.4)
		CrestFx.shock(self, foot, 96.0, colours, under + 1, 0.42)
		CrestFx.spray(self, body, "spark", colours, over + 1, {"count": 16, "speed": 170.0, "way": Vector2(facing, -0.25), "spread": 34.0, "size": 4.4, "life": 0.4, "pull": 180.0})
		_kick_up(foot, 14, 84.0, Vector2(facing, -0.35))
		_shake(2.4))


func _wild() -> void:
	# Far too much swing, and the ground pays for some of it.
	_at(contact * 0.55, func() -> void: _kick_up(home, 7, 48.0, Vector2(-facing, -0.4)))
	_swing(118.0, 0.38, 0.0, 0.46, 34.0)
	_through(4.0, 62.0, 0.30)
	_hit(func() -> void:
		CrestFx.blast(self, body, 70.0, colours, over, 0.38, 0.9)
		CrestFx.shock(self, foot, 118.0, colours, under + 1, 0.46)
		CrestFx.fissure(self, foot + Vector2(facing * 8.0, 2), 54.0, CrestFx.RUBBLE, under + 1, 0.8)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 24, "speed": 200.0, "way": Vector2(facing, -0.5), "spread": 40.0, "size": 5.0, "life": 0.45, "pull": 200.0})
		_rubble(foot, 9, 130.0)
		_kick_up(foot, 16, 78.0)
		_shake(3.4, Vector2(facing, 0.6)))


func _trip() -> void:
	# All of it below the knee.
	_at(contact - 0.05, func() -> void:
		var hook := CrestFx.slash(self, foot + Vector2(0, -3), 84.0, 0.0 if facing > 0 else PI, colours, over, 0.32, 3.0, 0.34)
		hook.scale = Vector2(1.0, 0.36)
		CrestFx.jet(self, foot + Vector2(-facing * 34.0, -3), foot + Vector2(facing * 30.0, -3), 4.0, colours, over + 1, 0.05, 0.03, 0.2, {"ragged": 0.3}))
	_hit(func() -> void:
		CrestFx.shock(self, foot, 66.0, colours, under + 1, 0.34)
		_kick_up(foot, 16, 74.0, Vector2(facing, -0.4))
		CrestFx.spray(self, foot, "spark", colours, over + 1, {"count": 9, "speed": 120.0, "way": Vector2(facing, -0.9), "spread": 40.0, "size": 3.6, "life": 0.35, "pull": 220.0})
		# And then he lands.
		_at(0.24, func() -> void:
			CrestFx.shock(self, foot, 84.0, CrestFx.DUST, under + 1, 0.4)
			_kick_up(foot, 10, 52.0)
			_shake(1.6, Vector2(0, 1.0))))


func _follow() -> void:
	_swing(92.0, -0.70, -0.09, 0.32, 14.0)
	_swing(112.0, 0.52, 0.0, 0.40, 28.0)
	_through(5.5, 70.0, -0.10)
	_hit(func() -> void:
		CrestFx.blast(self, body, 66.0, colours, over + 1, 0.36, 1.1)
		CrestFx.shock(self, foot, 104.0, colours, under + 1, 0.44)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 28, "speed": 210.0, "way": Vector2(facing, -0.15), "spread": 26.0, "size": 5.0, "life": 0.45, "pull": 120.0})
		_kick_up(foot + Vector2(facing * 14.0, 0), 10, 60.0, Vector2(facing, -0.3))
		_shake(3.2))


func _drop() -> void:
	# The whole shield, from the top.
	_at(contact - 0.06, func() -> void:
		CrestFx.jet(self, body + Vector2(-facing * 6.0, -58.0), foot, 22.0, colours, over, 0.05, 0.02, 0.18, {"ragged": 0.35, "speed": 14.0}))
	_hit(func() -> void:
		CrestFx.shock(self, foot, 148.0, colours, under + 1, 0.52)
		CrestFx.shock(self, foot, 84.0, colours, under + 2, 0.34)
		CrestFx.blast(self, body + Vector2(0, 8), 62.0, colours, over, 0.36, 0.3)
		CrestFx.fissure(self, foot, 66.0, CrestFx.RUBBLE, under + 1, 0.9)
		_rubble(foot, 14, 150.0)
		_kick_up(foot, 18, 88.0, Vector2(0, -0.6))
		_shake(3.6, Vector2(0.1, 1.0)))


func _sky_cut() -> void:
	_at(contact * 0.5, func() -> void: _kick_up(home, 8, 56.0, Vector2(0, -0.5)))
	_at(contact - 0.05, func() -> void:
		var fall := 1.05 if facing > 0 else PI - 1.05
		CrestFx.slash(self, body + Vector2(-facing * 24.0, -28.0), 128.0, fall, colours, over, 0.36, 2.6, 0.34)
		CrestFx.jet(self, body + Vector2(-facing * 30.0, -62.0), foot + Vector2(facing * 6.0, 0), 5.0, colours, over + 1, 0.05, 0.04, 0.22, {"ragged": 0.2}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 62.0, colours, over, 0.36, 1.0)
		CrestFx.shock(self, foot, 112.0, colours, under + 1, 0.46)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 22, "speed": 190.0, "way": Vector2(facing * 0.4, -1.0), "spread": 44.0, "size": 4.8, "life": 0.5, "pull": 260.0})
		_kick_up(foot, 14, 76.0)
		_shake(3.2, Vector2(0.2, 1.0)))


func _set_feet(strong := 1.0) -> void:
	## Dust off both heels and a ring that closes in: nobody is moving this one.
	var ring := CrestFx.shock(self, home, 92.0 * strong, colours, under + 1, 0.5)
	ring.modulate.a = 0.85
	for side: float in [-1.0, 1.0]:
		_kick_up(home + Vector2(side * 8.0, 0), 6, 50.0, Vector2(side, -0.35))
	CrestFx.spray(self, home + Vector2(0, -6), "spark", colours, over, {"count": 10, "speed": 46.0, "way": Vector2.UP, "spread": 36.0, "size": 3.4, "life": 0.6, "pull": -40.0})


func _plant() -> void:
	_at(contact * 0.45, _set_feet)
	_at(contact * 0.45, func() -> void: _shake(1.0, Vector2(0, 1.0)))
	if foot.distance_to(home) > 4.0:
		_knock()


func _breath() -> void:
	# In for four, out for six.
	CrestFx.spray(self, home + Vector2(0, -20), "ember", CrestFx.PALETTES.verdant, over, {"count": 14, "speed": 26.0, "way": Vector2.UP, "spread": 60.0, "size": 3.2, "life": 0.9, "pull": -26.0})
	var ring := CrestFx.shock(self, home, 74.0, CrestFx.PALETTES.verdant, under + 1, contact + 0.35)
	ring.modulate.a = 0.8
	_at(contact, func() -> void:
		CrestFx.pillar(self, home, 58.0, 26.0, CrestFx.PALETTES.verdant, caster.z_index - 1, 0.08, {}, 0.24)
		CrestFx.shock(self, home, 104.0, CrestFx.PALETTES.verdant, under + 1, 0.55)
		_light(home, 0.25, 0.6))


func _focus() -> void:
	_pull_in(home + Vector2(0, -20), contact * 0.8, 44.0)
	_at(contact * 0.8, func() -> void: CrestFx.blast(self, home + Vector2(0, -20), 44.0, colours, caster.z_index - 1, 0.3, 0.6))
	if foot.distance_to(home) > 4.0:
		_leaf_cut()


func _stone() -> void:
	# A pocketful of helpful stones, one at a time.
	var rock := Polygon2D.new()
	rock.polygon = PackedVector2Array([Vector2(-2.6, -0.6), Vector2(-1.0, -2.4), Vector2(1.7, -2.0), Vector2(2.8, 0.4), Vector2(1.0, 2.2), Vector2(-1.8, 1.7)])
	rock.color = Color("8d8273")
	rock.z_index = over
	rock.scale = Vector2.ONE * 1.7
	rock.visible = false
	add_child(rock)
	var start := contact * 0.52
	var from := hand + Vector2(0, -7)
	_at(start, func() -> void:
		rock.visible = true
		CrestFx.jet(self, from, body + Vector2(0, -9), 3.0, CrestFx.DUST, over - 1, contact - start, 0.0, 0.16, {"ragged": 0.5})
		var flight := rock.create_tween()
		flight.tween_method(func(t: float) -> void:
			rock.position = from.lerp(body, t) + Vector2(0, -20.0 * sin(PI * t))
			rock.rotation = t * 9.0 * facing, 0.0, 1.0, contact - start)
		# It goes on its way afterwards, up and off.
		flight.tween_method(func(t: float) -> void:
			rock.position = body + Vector2(-facing * 26.0 * t if landed else facing * 60.0 * t, -22.0 * sin(PI * minf(t * 1.1, 1.0)) + 17.0 * t * t)
			rock.modulate.a = 1.0 - maxf(0.0, t - 0.7) / 0.3, 0.0, 1.0, 0.42)
		flight.tween_callback(rock.queue_free))
	_hit(func() -> void:
		CrestFx.blast(self, body, 34.0, colours, over + 1, 0.26, 1.0)
		CrestFx.spray(self, body, "shard", CrestFx.RUBBLE, over + 1, {"count": 8, "speed": 110.0, "size": 3.0, "life": 0.5, "pull": 260.0})
		_shake(1.0))


func _point() -> void:
	# "There! THERE!" A line of light to the place that will hurt.
	_at(contact * 0.5, func() -> void:
		CrestFx.jet(self, hand, body, 2.6, colours, over, contact * 0.4, 0.10, 0.25, {"speed": 14.0}))
	_at(contact, func() -> void:
		var ring := CrestFx.shock(self, body, 58.0, CrestFx.PALETTES.ember, over + 1, 0.42, 1.0, 0.20)
		ring.swell(Vector2.ONE * 1.5, Vector2.ONE * 0.6, 0.34)
		CrestFx.blast(self, body, 26.0, CrestFx.PALETTES.ember, over + 2, 0.30, 1.4))


func _rope() -> void:
	# It has held a goat. Out in a loop, over his shoulders, and pulled tight.
	var line := Line2D.new()
	line.width = 1.8
	line.default_color = Color("b98f58")
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.z_index = over
	add_child(line)
	var from := hand + Vector2(0, -8)
	var throw := contact * 0.55
	var draw_to := func(reach: float, noose: float, sag: float) -> void:
		var points := PackedVector2Array()
		var end := from.lerp(body + Vector2(0, -3), reach)
		for i in 9:
			var t := i / 8.0
			points.append(from.lerp(end, t) + Vector2(0, sag * sin(PI * t) - 16.0 * sin(PI * reach) * t))
		var last := points[points.size() - 1]
		for i in 15:
			points.append(last + Vector2(cos(PI + TAU * i / 14.0) * noose + noose * facing, sin(TAU * i / 14.0) * noose * 0.42))
		line.points = points
	draw_to.call(0.0, 5.0, 0.0)
	line.visible = false
	_at(throw, func() -> void:
		line.visible = true
		var flight := line.create_tween()
		flight.tween_method(func(t: float) -> void: draw_to.call(t, 5.0 + 7.0 * t, 7.0 * (1.0 - t)), 0.0, 1.0, contact - throw)
		if landed:
			flight.tween_method(func(t: float) -> void: draw_to.call(1.0, lerpf(12.0, 7.0, t), -2.0 * sin(t * TAU * 2.0)), 0.0, 1.0, 0.14).set_ease(Tween.EASE_OUT)
			flight.tween_interval(0.30)
		else:
			flight.tween_method(func(t: float) -> void: draw_to.call(1.0 + 0.12 * t, 12.0, 26.0 * t), 0.0, 1.0, 0.24)
		flight.tween_property(line, "modulate:a", 0.0, 0.16)
		flight.tween_callback(line.queue_free))
	_hit(func() -> void:
		CrestFx.blast(self, body, 30.0, colours, over + 1, 0.24, 0.8)
		CrestFx.shock(self, foot, 58.0, CrestFx.DUST, under + 1, 0.36)
		_kick_up(foot, 9, 56.0, Vector2(-facing, -0.4))
		_shake(1.6, Vector2(-1.0, 0.1)))


# -- Almyra and Hale ----------------------------------------------------

func _quake() -> void:
	# The shield goes into the floor, and the floor goes to him.
	_at(contact * 0.62, func() -> void:
		_kick_up(home + Vector2(facing * 12.0, 0), 10, 60.0)
		CrestFx.shock(self, home + Vector2(facing * 12.0, 0), 84.0, colours, under + 1, 0.4))
	for i in 3:
		_at(contact * 0.70 + contact * 0.10 * i, func() -> void:
			var step := _stage_left(0.42 + 0.22 * i)
			CrestFx.fissure(self, step, 48.0 + 8.0 * i, CrestFx.RUBBLE, under + 1, 0.9)
			_rubble(step, 6, 110.0 + 20.0 * i))
	_hit(func() -> void:
		CrestFx.geyser(self, foot, Vector2(54, 62), colours, over - 1, 0.08, 0.06, 0.34)
		CrestFx.blast(self, body, 72.0, colours, over, 0.40, 0.4)
		CrestFx.shock(self, foot, 136.0, colours, under + 1, 0.5)
		CrestFx.fissure(self, foot, 82.0, colours, under + 1, 1.1)
		_rubble(foot, 20, 190.0)
		_kick_up(foot, 14, 80.0)
		_shake(4.4, Vector2(0.15, 1.0)))


func _toss() -> void:
	# Out, off his chin, and back to her arm.
	var disc := Node2D.new()
	disc.z_index = over + 1
	disc.visible = false
	add_child(disc)
	for ring: Array in [[8.0, colours[0]], [6.6, colours[1]], [2.6, colours[2]]]:
		var plate := Polygon2D.new()
		var points := PackedVector2Array()
		for i in 14:
			points.append(Vector2.from_angle(TAU * i / 14.0) * float(ring[0]))
		plate.polygon = points
		plate.color = ring[1]
		disc.add_child(plate)
	disc.scale = Vector2(1.0, 0.5)
	var start := contact * 0.55
	_at(start, func() -> void:
		disc.visible = true
		CrestFx.jet(self, hand - Vector2(facing * 10.0, 0), body, 6.0, colours, over - 1, contact - start, 0.02, 0.20, {"ragged": 0.4, "speed": 12.0})
		var flight := disc.create_tween()
		flight.tween_property(disc, "position", body, contact - start).from(hand).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		flight.tween_method(func(t: float) -> void:
			disc.position = body.lerp(hand, t) + Vector2(0, -34.0 * sin(PI * t)), 0.0, 1.0, 0.34)
		flight.tween_callback(disc.queue_free))
	_hit(func() -> void:
		CrestFx.blast(self, body, 50.0, colours, over + 2, 0.32, 0.9)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 14, "speed": 160.0, "way": Vector2(-facing * 0.3, -1.0), "spread": 50.0, "size": 4.2, "life": 0.4, "pull": 220.0})
		_shake(1.8))


func _curse() -> void:
	# It closes on him from outside, and then it is on him.
	CrestFx.spray(self, hand, "ember", colours, over, {"count": 8, "speed": 30.0, "size": 3.0, "life": 0.5, "pull": 0.0})
	_at(contact * 0.35, func() -> void:
		_pull_in(body, contact * 0.6, 52.0)
		var ring := CrestFx.vortex(self, foot, 92.0, colours, under + 1, {"power": 0.0, "spin": 5.0, "twist": 2.4})
		ring.scale = Vector2(1.0, 0.34)
		ring.drive("power", 0.0, 1.0, contact * 0.55)
		ring.drive("power", 1.0, 0.0, 0.4, contact * 0.65 + 0.25)
		ring.gone(contact * 0.65 + 0.7))
	_hit(func() -> void:
		CrestFx.blast(self, body, 48.0, colours, over + 1, 0.42, 0.3)
		for k in 3:
			var from := body + Vector2(-15.0 + 15.0 * k, 22.0)
			CrestFx.jet(self, from, from + Vector2(0, -52.0), 4.0, colours, over, 0.16, 0.08, 0.30, {"hollow": 0.6, "speed": 7.0})
		_shake(1.6))


func _voidfire() -> void:
	_gathering(34.0, 0.0, contact * 0.7)
	_at(contact * 0.5, func() -> void: CrestFx.shock(self, foot, 78.0, colours, under + 1, contact * 0.5))
	_hit(func() -> void:
		CrestFx.pillar(self, foot, 122.0, 44.0, colours, over - 1, 0.10, {}, 0.24)
		CrestFx.blast(self, body, 84.0, colours, over + 1, 0.48, 0.8)
		CrestFx.shock(self, foot, 150.0, colours, under + 1, 0.55)
		CrestFx.fissure(self, foot, 78.0, colours, under + 1, 1.1)
		CrestFx.spray(self, foot, "ember", colours, over + 2, {"count": 38, "speed": 150.0, "way": Vector2.UP, "spread": 44.0, "size": 4.2, "life": 1.0, "pull": -30.0})
		_light(foot, 0.5, 0.7)
		_shake(4.2, Vector2(0.1, 1.0)))


# -- Greymaw ------------------------------------------------------------

func _rake(at: Vector2, way: float, size: float, gap := 9.0) -> void:
	## Three claws, never quite together.
	var turned := way if facing > 0 else PI - way
	var across := Vector2.from_angle(turned + PI / 2.0)
	for i in 3:
		_at(0.014 * i, func() -> void:
			var from := at + across * gap * (i - 1) - Vector2.from_angle(turned) * size * 0.40
			CrestFx.slash(self, from, size, turned, colours, over + i, 0.32, 2.2, 0.22))


func _claws() -> void:
	_at(contact - 0.05, func() -> void: _rake(body, 0.75, 70.0))
	_hit(func() -> void:
		CrestFx.blast(self, body, 40.0, colours, over + 3, 0.28, 0.6)
		CrestFx.spray(self, body, "spark", colours, over + 3, {"count": 14, "speed": 150.0, "way": Vector2(facing, 0.4), "spread": 34.0, "size": 4.0, "life": 0.38, "pull": 200.0})
		_shake(1.8))


func _rend() -> void:
	_at(contact - 0.12, func() -> void: _rake(body, -0.70, 74.0))
	_at(contact - 0.03, func() -> void: _rake(body, 0.80, 92.0, 11.0))
	_hit(func() -> void:
		CrestFx.blast(self, body, 58.0, colours, over + 3, 0.34, 0.8)
		CrestFx.shock(self, foot, 88.0, colours, under + 1, 0.40)
		CrestFx.spray(self, body, "spark", colours, over + 3, {"count": 24, "speed": 190.0, "way": Vector2(facing, 0.2), "spread": 44.0, "size": 4.6, "life": 0.45, "pull": 200.0})
		_shake(2.8))


func _bite() -> void:
	# Two jaws, closing on the same place.
	_at(contact - 0.06, func() -> void:
		for row: float in [-1.0, 1.0]:
			var way := (0.95 if facing > 0 else PI - 0.95) * -row
			var jaw := CrestFx.slash(self, body + Vector2(-facing * 12.0, row * 24.0), 72.0, way, colours, over + 1, 0.30, 2.0, 0.44)
			jaw.glide(body + Vector2(-facing * 12.0, row * 24.0), body + Vector2(0, row * 7.0), 0.09)
			CrestFx.spray(self, body + Vector2(0, row * 15.0), "shard", colours, over + 2, {"count": 5, "speed": 60.0, "way": Vector2(0, -row), "spread": 20.0, "size": 4.0, "life": 0.22, "pull": 0.0}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 52.0, colours, over, 0.32, 0.5)
		CrestFx.shock(self, foot, 72.0, colours, under + 1, 0.36)
		_kick_up(foot, 8, 54.0)
		_shake(2.2))


func _maul() -> void:
	_at(contact * 0.45, func() -> void: _kick_up(home, 14, 76.0, Vector2(-facing, -0.4)))
	_at(contact - 0.04, func() -> void: _rake(body, 1.05, 104.0, 13.0))
	_hit(func() -> void:
		CrestFx.blast(self, body, 74.0, colours, over + 3, 0.40, 0.7)
		CrestFx.shock(self, foot, 142.0, colours, under + 1, 0.5)
		CrestFx.fissure(self, foot, 62.0, CrestFx.RUBBLE, under + 1, 0.9)
		_rubble(foot, 12, 150.0)
		_kick_up(foot, 20, 92.0, Vector2(facing * 0.3, -0.5))
		_shake(4.4, Vector2(0.2, 1.0)))


# -- The Riven ----------------------------------------------------------

func _chill() -> void:
	# The warmth goes out of the air round him, and comes back as splinters.
	_pull_in(body, contact * 0.85, 60.0)
	_hit(func() -> void:
		_shatter(body, 14, 110.0)
		CrestFx.blast(self, body, 44.0, colours, over + 1, 0.34, 0.9)
		var ring := CrestFx.shock(self, body, 72.0, colours, over + 1, 0.44, 1.0, 0.20)
		ring.scale = Vector2(0.8, 1.0)
		CrestFx.shock(self, foot, 68.0, colours, under + 1, 0.4)
		_shake(1.6))


func _beam() -> void:
	# Everything it has been holding, in one line.
	_gathering(48.0, 0.0, contact * 0.80)
	_at(contact - 0.07, func() -> void:
		CrestFx.jet(self, hand, body + Vector2(facing * 40.0, 0), 28.0, colours, over, 0.07, 0.16, 0.26, {"speed": 14.0, "flare": 0.7, "ragged": 0.5}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 82.0, colours, over + 1, 0.46, 1.2)
		CrestFx.shock(self, foot, 118.0, colours, under + 1, 0.48)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 30, "speed": 220.0, "way": Vector2(facing, -0.1), "spread": 40.0, "size": 4.6, "life": 0.5, "pull": 40.0})
		_light(foot, 0.4, 0.5)
		_shake(3.8))


func _fist() -> void:
	_at(contact - 0.06, func() -> void:
		CrestFx.jet(self, body + Vector2(-facing * 16.0, -46.0), body + Vector2(0, 8), 20.0, colours, over, 0.05, 0.02, 0.18, {"ragged": 0.5, "flare": 0.4}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 54.0, colours, over + 1, 0.34, 0.5)
		CrestFx.shock(self, foot, 104.0, colours, under + 1, 0.44)
		_rubble(foot, 9, 130.0)
		_kick_up(foot, 10, 64.0)
		_shake(2.4, Vector2(0.15, 1.0)))


func _grind() -> void:
	for i in 4:
		_at(contact * (0.58 + 0.10 * i), func() -> void:
			var step := _stage_left(0.35 + 0.17 * i)
			CrestFx.fissure(self, step, 44.0 + 6.0 * i, colours, under + 1, 1.0)
			CrestFx.pillar(self, step, 26.0 + 7.0 * i, 12.0, colours, over - 1, 0.02, {}, 0.24)
			_rubble(step, 5, 100.0))
	_hit(func() -> void:
		CrestFx.blast(self, body, 70.0, colours, over + 1, 0.40, 0.7)
		CrestFx.pillar(self, foot, 86.0, 32.0, colours, over - 1, 0.06, {}, 0.24)
		CrestFx.shock(self, foot, 128.0, colours, under + 1, 0.5)
		_rubble(foot, 16, 180.0)
		_shake(4.0, Vector2(0.2, 1.0)))


func _topple() -> void:
	# It simply lets itself come down on you.
	_at(contact - 0.08, func() -> void:
		var fall := 1.15 if facing > 0 else PI - 1.15
		CrestFx.slash(self, body + Vector2(-facing * 26.0, -30.0), 136.0, fall, colours, over, 0.36, 2.4, 0.42))
	_hit(func() -> void:
		CrestFx.blast(self, body + Vector2(0, 8), 90.0, colours, over + 1, 0.46, 0.5)
		CrestFx.shock(self, foot, 176.0, colours, under + 1, 0.58)
		CrestFx.shock(self, foot, 92.0, colours, under + 2, 0.36)
		CrestFx.fissure(self, foot, 104.0, colours, under + 1, 1.2)
		_rubble(foot, 24, 210.0)
		_kick_up(foot, 24, 104.0, Vector2(0, -0.6))
		_light(foot, 0.4, 0.5)
		_shake(5.4, Vector2(0.1, 1.0)))


func _ring_out(size: float, seconds: float) -> void:
	## One stroke of something very large and a long way down.
	CrestFx.shock(self, home, size, colours, under + 1, seconds)
	var halo := CrestFx.shock(self, home + Vector2(0, -26), size * 0.62, colours, caster.z_index - 1, seconds, 1.0, 0.12)
	halo.modulate.a = 0.7


func _pulse() -> void:
	_at(contact * 0.30, func() -> void: _ring_out(150.0, 0.55))
	_hit(func() -> void:
		CrestFx.pillar(self, foot, 62.0, 22.0, colours, over - 1, 0.04, {}, 0.24)
		CrestFx.blast(self, body, 46.0, colours, over + 1, 0.34, 0.6)
		CrestFx.shock(self, foot, 74.0, colours, under + 1, 0.40)
		_shake(1.8, Vector2(0, 1.0)))


func _knell() -> void:
	# Three strokes. The third is for him.
	for i in 3:
		_at(contact * (0.16 + 0.30 * i), func() -> void:
			_ring_out(120.0 + 60.0 * i, 0.62)
			_shake(1.2 + 0.6 * i, Vector2(0, 1.0)))
	_hit(func() -> void:
		CrestFx.pillar(self, foot, 118.0, 42.0, colours, over - 1, 0.09, {}, 0.24)
		CrestFx.blast(self, body, 86.0, colours, over + 1, 0.46, 1.0)
		CrestFx.shock(self, foot, 160.0, colours, under + 1, 0.56)
		CrestFx.fissure(self, foot, 86.0, colours, under + 1, 1.1)
		CrestFx.spray(self, foot, "ember", colours, over + 2, {"count": 30, "speed": 150.0, "way": Vector2.UP, "spread": 46.0, "size": 4.0, "life": 0.9, "pull": -20.0})
		_light(foot, 0.45, 0.6)
		_shake(4.6, Vector2(0, 1.0)))


func _seal() -> void:
	# The bronze closes round it.
	_pull_in(home + Vector2(0, -24), contact * 0.8, 54.0)
	for i in 3:
		_at(contact * 0.35 + 0.09 * i, func() -> void:
			var band := CrestFx.shock(self, home + Vector2(0, -6.0 - 15.0 * i), 64.0, colours, caster.z_index + 1, 0.55, 0.34, 0.16)
			band.swell(Vector2.ONE * 1.5, Vector2.ONE * 0.9, 0.42))


# -- The Sealed Choir ---------------------------------------------------

func _toll() -> void:
	for i in 2:
		_at(contact * (0.30 + 0.26 * i), func() -> void: _ring_out(130.0 + 46.0 * i, 0.60))
	_hit(func() -> void:
		var wall := CrestFx.shock(self, body, 88.0, colours, over + 1, 0.42, 1.0, 0.18)
		wall.scale = Vector2(0.5, 1.0)
		CrestFx.blast(self, body, 50.0, colours, over, 0.34, 0.4)
		CrestFx.shock(self, foot, 84.0, colours, under + 1, 0.42)
		_shake(2.0, Vector2(facing, 0.4)))


func _dirge() -> void:
	# Four voices, one after another, and none of them kind.
	var mouth := home + Vector2(facing * 14.0, -30)
	for i in 4:
		_at(contact * (0.40 + 0.12 * i), func() -> void:
			var from := mouth + Vector2(0, -13.0 + 9.0 * i)
			CrestFx.jet(self, from, body + Vector2(0, -8.0 + 5.0 * i), 4.5, colours, over, contact * 0.14, 0.10, 0.26, {"hollow": 0.7, "speed": 9.0, "ragged": 0.3}))
	_curse()


func _requiem() -> void:
	_at(0.0, func() -> void: _gathering(86.0, 0.0, contact * 0.85))
	for i in 3:
		_at(contact * (0.20 + 0.25 * i), func() -> void:
			_ring_out(150.0 + 70.0 * i, 0.7)
			_shake(1.4 + 0.6 * i, Vector2(0, 1.0)))
	_at(contact, func() -> void:
		CrestFx.shock(self, home, 330.0, colours, under + 1, 0.7)
		for mark in marks:
			var at := mark.home_position
			CrestFx.pillar(self, at, 132.0, 38.0, colours, over - 1, 0.10, {}, 0.24)
			CrestFx.blast(self, at + Vector2(0, -19), 74.0, colours, over + 1, 0.46, 1.0)
			CrestFx.fissure(self, at, 74.0, colours, under + 1, 1.1)
			CrestFx.spray(self, at, "ember", colours, over + 2, {"count": 22, "speed": 140.0, "way": Vector2.UP, "spread": 40.0, "size": 4.0, "life": 1.0, "pull": -24.0})
		_light(foot, 0.6, 0.8)
		_shake(5.6, Vector2(0, 1.0)))


# -- The first night it is his ------------------------------------------

func _flare() -> void:
	_gathering(38.0, 0.0, contact * 0.82)
	_at(contact - 0.06, func() -> void:
		CrestFx.jet(self, hand, body + Vector2(facing * 16.0, 0), 21.0, colours, over, 0.06, 0.09, 0.24, {"speed": 13.0, "flare": 0.7}))
	_hit(func() -> void:
		CrestFx.blast(self, body, 66.0, colours, over + 1, 0.42, 1.2)
		CrestFx.shock(self, foot, 88.0, colours, under + 1, 0.44)
		CrestFx.spray(self, body, "spark", colours, over + 2, {"count": 20, "speed": 190.0, "size": 4.2, "life": 0.45, "pull": 0.0, "drag": 110.0})
		_shake(2.4))


func _spill() -> void:
	var core := home + Vector2(0, -20)
	_pull_in(core, contact * 0.8, 60.0)
	var storm := CrestFx.vortex(self, core, 84.0, colours, caster.z_index - 1, {"power": 0.0, "spin": 7.0})
	storm.drive("power", 0.0, 1.0, contact * 0.6)
	storm.drive("power", 1.0, 0.0, 0.3, contact)
	storm.gone(contact + 0.35)
	_hit(func() -> void:
		CrestFx.jet(self, core, body + Vector2(facing * 40.0, 0), 36.0, colours, over, 0.06, 0.14, 0.28, {"speed": 14.0, "flare": 0.8, "ragged": 0.6})
		CrestFx.blast(self, body, 104.0, colours, over + 1, 0.52, 1.3)
		CrestFx.pillar(self, foot, 92.0, 34.0, colours, over - 1, 0.06, {}, 0.24)
		CrestFx.shock(self, foot, 156.0, colours, under + 1, 0.58)
		CrestFx.fissure(self, foot, 84.0, colours, under + 1, 1.1)
		CrestFx.spray(self, body, "ember", colours, over + 2, {"count": 34, "speed": 210.0, "size": 4.2, "life": 0.9, "pull": 60.0})
		_light(foot, 0.5, 0.6)
		_shake(4.6))
