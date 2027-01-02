class_name BattlePresentation
extends Node
## Explicit visual sequencer consuming already-resolved authoritative events.

## A phase change brought a new combatant onto the field; the controller
## stages its sprite and HUD before the sequence continues.
signal summoned(unit: BattleUnit)

# How each Awakened move crosses the field (DuelistSprite._animate_attack).
const AWAKENED_STYLES := {
	"crimson_cleave": "whirl", "bloodrush": "flurry", "headsmans_leap": "descend", "undercut_sweep": "sweep",
	"tidewall": "bulwark", "aegis_tide": "channel", "seawall_crash": "descend", "aegis_rebuke": "bulwark",
	"shatterstep": "blink", "mirror_flurry": "flurry", "final_glint": "glint", "siphon_edge": "descend",
	"flame_lance": "surge", "ember_rain": "ascend", "sunfall": "ascend", "fireball": "surge",
	"void_chain": "lash", "unweave": "surge", "event_horizon": "ascend", "black_lightning": "invoke",
	"kai_strike": "flurry", "shoulder_check": "rush", "crest_flare": "surge", "overflow": "ascend",
	"thornlash": "lash", "regrowth": "channel", "worldroot_verdict": "descend", "wayfarers_bow": "loose",
}
# Clips that cut several times: when the earlier cuts land, as fractions of
# the wait for the blow that carries the damage.
const LEAD_CUTS := {"kai_strike": [0.6], "bloodrush": [0.42, 0.7], "mirror_flurry": [0.36, 0.52, 0.68, 0.84], "shatterstep": [0.72]}

# A swing is heard so that it dies just before its blow lands: the moment of
# quiet is what makes the hit read as heavy. Seconds from the sound's start to
# the blow (tools/build_combat_audio.py builds the swings to these lengths).
const SWING_LEAD := 0.26
const SWING_LEAD_HEAVY := 0.46
# Where the burst sits inside the awakening_<class> sounds.
const AWAKENING_BURST := 0.7
# What a blow is made with (_arms): these use no blade, whoever throws them ...
const BARE_MOVES := ["shoulder_check", "trip", "wick_rope", "joey_stone", "crest_flare", "overflow", "tough_haymaker"]
# ... these are cut with the Neutral form's sword (its other moves are wind) ...
const SWORD_MOVES := ["hybrid_strike", "steady_palm"]
# ... and these people (by sheet) have no steel to ring: a wooden sword, a
# staff, and Joey's bare fists.
const NO_STEEL := {"route01_rowan": "wood", "garrick": "wood", "joey": "fists"}
const BLADES := ["kai", "warrior", "assassin"]
# A glint of steel this long before the ring on an enemy's blow closes.
const PRESS_CUE_LEAD := 0.32

# How high a blow lifts whoever it lands on.
const LIFTS := {"undercut_sweep": -10.0, "trip": -12.0, "husk_topple": -8.0, "husk_cavein": -10.0, "husk_grind": -6.0, "greymaw_pounce": -7.0,
	"overflow": -8.0, "wild_swing": -5.0, "tough_haymaker": -5.0, "rowan_big_swing": -5.0, "choir_collapse": -8.0, "avalanche": -7.0}

# Hit-stop: attacker and victim freeze on contact before the reaction plays.
const CONTACT_HOLD := 0.055
const CONTACT_HOLD_HEAVY := 0.12
const RECOVERY := 0.14
# How long the party's victory pose is seen before the result covers it.
const CELEBRATE_SECONDS := 1.1

var stage: Node2D
var hud: BattleHud
var sprites: Dictionary
var floats: CombatFloatLayer
var vfx: BattleVfx
# Camera shake: a damped oscillation along the blow's direction with a
# little cross-jitter, driven per frame. Never awaited.
const SHAKE_DECAY := 18.0      # amplitude falls to ~7% in 0.15 s
const SHAKE_HZ := 21.0
var _shake := 0.0
var _shake_clock := 0.0
var _shake_dir := Vector2.RIGHT
var _shot_tween: Tween
# Push-ins the pacing already waits on, versus the Art push-in added for
# presentation only (its return is not waited on, so timing is unchanged).
var _paced_shot := false
var _art_shot := false
var _framing: Node2D
var _stage_shade: ColorRect
var _press: TimedPress          # the ring on the blow being played
var _wants_press := false
var _threats: Dictionary = {}   # caster BattleUnit -> [reticle nodes] while a telegraph is pending


func configure(stage_: Node2D, hud_: BattleHud, sprites_: Dictionary) -> void:
	stage = stage_
	_framing = stage.get_parent() as Node2D
	_stage_shade = ColorRect.new()
	_stage_shade.size = PresentationLayout.CANVAS
	_stage_shade.color = Color(0.035, 0.028, 0.08, 0.0)
	_stage_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_shade.z_index = -10
	stage.add_child(_stage_shade)
	hud = hud_
	sprites = sprites_
	floats = CombatFloatLayer.new()
	add_child(floats)
	vfx = BattleVfx.new()
	vfx.z_index = 110
	stage.add_child(vfx)


func hold_health(units: Array) -> void:
	## Called before a turn is resolved: the gauges keep what the player has
	## seen until each blow, heal or burn is played.
	for unit: BattleUnit in units:
		unit.shown_hp = unit.hp


func _show_health(unit: BattleUnit, change: int) -> void:
	if unit != null and unit.shown_hp >= 0:
		unit.shown_hp = clampi(unit.shown_hp + change, 0, unit.max_hp)
		hud.refresh_rows()


func _release_health() -> void:
	for unit: BattleUnit in sprites:
		unit.shown_hp = -1
	hud.refresh_rows()


func play_events(action: Dictionary, events: Array, again := Callable()) -> Array:
	## Plays an action. With `again` the player may meet its blow as it lands
	## (TimedPress): `again.call(how well)` resolves it anew, and the rest of
	## what is shown is what that gave. Returns what was shown.
	var actor: BattleUnit = action.actor
	var move: Dictionary = action.get("move", {})
	var target: BattleUnit = action.get("target")
	var slot := str(move.get("slot", "basic"))
	var weight := "signature" if slot == "signature" else ("gambit" if slot == "gambit" else "basic")
	var move_type := str(move.get("move_type", "physical"))
	var impact_kind := "magic" if move_type == "magical" else "physical"
	var played_damage := false
	_paced_shot = false
	_art_shot = false
	_press = null
	_wants_press = again.is_valid()
	var at := -1
	while at + 1 < events.size():
		at += 1
		var event: Dictionary = events[at]
		match event.type:
			"action_start":
				if action.kind != "move":
					continue
				target = event.get("target", target)
				hud.set_message("%s  ·  %s" % [actor.display_name, event.label])
				if _opens_awakening(events, event):
					continue
				# Staggered out of a wind-up, or Broken: the blow never comes.
				if not events.any(func(entry: Dictionary) -> bool: return entry.type in ["falter", "hold"]):
					await _play_strike(actor, target, move, impact_kind, weight, events)
					if _press != null:
						var met := _press.close()
						_press = null
						if met != "":
							events = again.call(met)
							_show_met(events, met)
			"brace":
				hud.set_message("%s braces" % actor.display_name)
				if sprites.has(actor): sprites[actor].play("brace")
				if sprites.has(actor): _float(actor, "blocked", "")
				AudioRouter.play_sfx("battle", "brace")
			"blocked":
				# Hex seals the move; Petrified can turn the body to stone mid-swing.
				var stone := str(event.get("reason", "")) == "Petrified"
				if sprites.has(actor): _float(actor, "status" if stone else "hex", "STONE" if stone else "")
				AudioRouter.play_sfx("battle", "hex")
			"miss":
				if sprites.has(event.target):
					var dodger: DuelistSprite = sprites[event.target]
					dodger.play("dodge", _reaction_offset(actor, event.target, 8.0, -2.5))
					_float(event.target, "miss", "")
				AudioRouter.play_sfx("battle", "miss")
			"intercept":
				if sprites.has(event.protector): _float(event.protector, "blocked", "")
			"damage":
				if not played_damage:
					var hits := events.filter(func(entry: Dictionary) -> bool: return entry.type == "damage")
					await _play_contact(actor, hits, impact_kind, weight, move)
					played_damage = true
			"counter":
				if str(event.get("source", "")) == "thorns" and sprites.has(event.actor):
					_float(event.actor, "status", "THORNS")
				await _play_contact(event.get("actor", target), [event], "physical", "basic")
			"lifesteal":
				if sprites.has(event.actor): _float(event.actor, "heal", str(event.amount))
				_show_health(event.actor, int(event.amount))
				AudioRouter.play_sfx("battle", "heal")
			"stat_mod":
				if sprites.has(event.target): _float(event.target, "status", "%s%+d" % [str(event.stat).to_upper(), event.amount])
			"status":
				if sprites.has(event.target): _float(event.target, "hex" if event.status == "hexed" else "status", str(event.status).to_upper())
			"crest":
				var result: Dictionary = event.get("presentation_result", {})
				if int(result.get("gained", 0)) >= 10 and sprites.has(event.unit):
					_float(event.unit, "resonance", str(result.gained))
					AudioRouter.play_sfx("battle", "resonance_gain")
			_:
				await play_extra_event(event)
	_release_health()
	for sprite in sprites.values(): sprite.refresh()
	sync_threats()
	var framed := _framing.scale != Vector2.ONE or (_shot_tween != null and _shot_tween.is_running())
	if framed and (_paced_shot or not _art_shot):
		_frame_shot(PresentationLayout.CANVAS * 0.5, 1.0, 0.0, 0.25)
		await _shot_tween.finished
	else:
		if framed:
			_frame_shot(PresentationLayout.CANVAS * 0.5, 1.0, 0.0, 0.25)
		await get_tree().create_timer(RECOVERY).timeout
	return events


func _show_met(events: Array, met: String) -> void:
	var hit := events.filter(func(entry: Dictionary) -> bool: return entry.type == "damage")
	if hit.is_empty() or not sprites.has(hit[0].target):
		return
	_float(hit[0].target, met, "")
	var guarding: bool = hit[0].target.team == "player"
	if met == "perfect":
		if guarding:
			AudioRouter.play_sfx("battle", "guard_perfect")
		else:
			AudioRouter.play_sfx("battle", "strike_perfect")
		shake(1.6)
	elif not guarding:
		AudioRouter.play_sfx("battle", "resonance_gain", -9.0)
	elif not hit[0].target.is_braced():   # a braced blow already clangs, louder
		AudioRouter.play_sfx("battle", "guard_clang", -9.0)


static func _opens_awakening(events: Array, start: Dictionary) -> bool:
	## An Awaken armed alongside a move resolves first with its own
	## "Awaken" action_start (BattleResolver.execute). Only the move's own
	## action_start plays the strike, after the transformation.
	var at := events.find(start)
	return at >= 0 and at + 1 < events.size() and str(events[at + 1].get("type", "")) in ["awaken", "fizzle"]


func _play_contact(actor: BattleUnit, hits: Array, impact_kind: String, weight: String, move := {}) -> void:
	var heavy := weight == "gambit"
	var hold := CONTACT_HOLD_HEAVY if heavy else CONTACT_HOLD
	var arms := "" if move.is_empty() else _arms(actor, move)
	var move_id := str(move.get("id", ""))
	var impact_cue := "impact_" + move_id
	var has_move_cue := arms not in NO_STEEL.values() and AudioRouter.has_cue("battle", impact_cue)
	var played_move_cue := false
	if sprites.has(actor):
		sprites[actor].hit_stop(hold)
	var decisive := heavy or hits.any(func(hit: Dictionary) -> bool: return bool(hit.get("ko", false)))
	if decisive and GraphicsSettings.lighting() and hits.size() == 1 and sprites.has(hits[0].target):
		# A decisive blow gets a brief push-in on the victim; routine hits do not.
		_frame_shot((sprites[hits[0].target] as DuelistSprite).home_position + Vector2(0, -24), 1.09, 0.12, 0.06)
		_paced_shot = true
	var cascade := 0
	for hit in hits:
		var victim: BattleUnit = hit.target
		if cascade > 0:
			# Several victims (area Gambits): the hits ripple outward instead of
			# landing as one indistinct frame.
			await get_tree().create_timer(0.055).timeout
		cascade += 1
		var guarded := victim.is_braced()
		if guarded:
			# A blow that meets Brace: a sharp steel clang over the guard's thud,
			# distinct from every clean-hit cue.
			AudioRouter.play_sfx("battle", "guard_clang")
			AudioRouter.play_sfx("battle", "block", -6.0)
		elif has_move_cue:
			if not played_move_cue:
				AudioRouter.play_sfx("battle", impact_cue)
				played_move_cue = true
		elif arms in BLADES:
			AudioRouter.play_sfx("battle", "hit_blade_heavy" if heavy else "hit_blade")
		else:
			if heavy or arms != "wood":
				AudioRouter.play_sfx("battle", "hit_heavy" if heavy else "hit_" + impact_kind)
			if arms == "wood":
				AudioRouter.play_sfx("battle", "hit_wood")
		if not sprites.has(victim):
			continue
		var struck: DuelistSprite = sprites[victim]
		if guarded:
			struck.guard_contact()
			_float(victim, "blocked", "")
			# The guard catches the blow on the attacker's side of the body,
			# clear of the face, and over the silhouette rim's flash.
			var front := _reaction_offset(actor, victim, -7.0, 0.0)
			var facing := signf(front.x)
			if facing == 0.0:
				facing = 1.0 if victim.team == "player" else -1.0
			_guard_sparks(struck.effect_origin() + front, facing, struck.z_index + 2)
		else:
			struck.contact_flash(hold)
			if heavy and GraphicsSettings.lighting():
				var tint := palette_accent(actor) if actor != null else Color("e2bf78")
				_ground_ring(struck.position, tint, 0.28, 23.0, struck.z_index - 1)
		_float(victim, "damage", str(hit.amount))
		_show_health(victim, -int(hit.amount))
	var clean_hit := hits.any(func(hit: Dictionary) -> bool: return not hit.target.is_braced())
	if decisive:
		AudioRouter.dip(-8.0, 0.16)
	elif weight != "basic":
		AudioRouter.dip(-4.0, 0.08)
	var push := Vector2.RIGHT
	if not hits.is_empty():
		push = _reaction_offset(actor, hits[0].target, 1.0, 0.0)
	shake((3.1 if decisive else 1.1) if clean_hit else 0.7, push + Vector2(0, 0.25))
	if clean_hit and (decisive or weight != "basic") and not hits.is_empty() and sprites.has(hits[0].target):
		var lit: DuelistSprite = sprites[hits[0].target]
		var tint := palette_accent(actor) if actor != null else Color("e2bf78")
		_light_floor(lit.home_position, tint.lightened(0.15), 0.32 if decisive else 0.2, 0.42 if decisive else 0.3)
	await get_tree().create_timer(hold).timeout
	for hit in hits:
		var victim: BattleUnit = hit.target
		if hit.ko:
			AudioRouter.play_sfx("battle", "ko")
			_float(victim, "defeat", "")
			if sprites.has(victim):
				sprites[victim].play("defeat")
		elif sprites.has(victim):
			if victim.is_braced():
				sprites[victim].play("guard_impact", _reaction_offset(actor, victim, 2.0, 0.0))
			else:
				var distance := 9.0 if heavy else (6.5 if weight == "signature" else 4.5)
				# Some blows take the feet away; the rest rock them back.
				var lift: float = LIFTS.get(move_id, -2.0 if heavy else 0.0)
				sprites[victim].play("hit", _reaction_offset(actor, victim, distance, lift))


func _reaction_offset(actor: BattleUnit, victim: BattleUnit, distance: float, lift: float) -> Vector2:
	var side := -1.0 if victim.team == "player" else 1.0
	if actor != victim and sprites.has(actor) and sprites.has(victim):
		var source: DuelistSprite = sprites[actor]
		var target: DuelistSprite = sprites[victim]
		if not is_equal_approx(target.home_position.x, source.home_position.x):
			side = signf(target.home_position.x - source.home_position.x)
	return Vector2(side * distance, lift)


func _play_strike(actor: BattleUnit, target: BattleUnit, move: Dictionary, impact_kind: String, weight: String, events: Array) -> void:
	CrestFx.close_domains(get_tree())
	var victims: Array[BattleUnit] = []
	var missed := false
	for event in events:
		if event.type == "damage" and sprites.has(event.target) and not victims.has(event.target):
			victims.append(event.target)
		elif event.type == "miss":
			missed = true
	if victims.is_empty() and not missed and target != null and sprites.has(target):
		victims.append(target)

	var attacker: DuelistSprite = sprites.get(actor)
	var focus: BattleUnit = victims[0] if not victims.is_empty() else target
	var defender: DuelistSprite = sprites.get(focus)
	var transformed := attacker != null and attacker.is_awakened_form()
	var style := _attack_style(actor, move, impact_kind)
	var technique := str(move.get("animation_key", ""))
	var area := str(move.get("target_rule", "")) == "all_enemies"
	var motion := Vector2.ZERO
	if attacker != null:
		motion = _strike_motion(attacker, defender, style, area)
		if style == "fracture" and impact_kind == "magic":
			motion = Vector2(0, -7)
	var move_id := actor.move_id_of(move)
	var clip := attacker.attack_state_for(move_id) if transformed else ""
	var contact := _contact_timing(attacker, style, weight, move_id) + clampf((absf(motion.x) - 72.0) * 0.0012, 0.0, 0.12)
	var art := str(move.get("slot", "")) == "art"
	if attacker != null and (weight != "basic" or art or transformed) and GraphicsSettings.lighting():
		var point := attacker.home_position + Vector2(0, -22)
		if defender != null and not area:
			point = point.lerp(defender.home_position + Vector2(0, -22),
				0.69 if impact_kind == "physical" else 0.35)
		var zoom := 1.04 if area else (1.17 if weight == "gambit" else 1.08)
		var shade := 0.25 if weight == "gambit" else 0.13
		if weight == "basic" and transformed and not art:
			# An awakened basic leans the camera in, and nothing waits on it.
			zoom = 1.05
			shade = 0.12
			_art_shot = true
		elif weight == "basic":
			# A Resonance Art: a restrained push-in under its banner.
			zoom = 1.05 if area else 1.1
			shade = 0.18
			_art_shot = true
		else:
			_paced_shot = true
		_frame_shot(point, zoom, shade, minf(contact, 0.25))
	var key := str(move.get("vfx_key", ""))
	# A move with a cast of its own has its impact there, not on a stock sheet.
	var casts := attacker != null and CrestCast.covers(clip if transformed else move_id, transformed)
	var effect_delay := BattleVfx.impact_delay(key) if not victims.is_empty() and not casts else 0.0
	for event in events:
		if str(event.type) == "intercept" and sprites.has(event.protector) and sprites.has(event.original_target):
			var protector: DuelistSprite = sprites[event.protector]
			var original: DuelistSprite = sprites[event.original_target]
			var step := (original.home_position - protector.home_position).limit_length(12.0)
			protector.play("intercept", step, maxf(contact, effect_delay))
			await get_tree().create_timer(0.13).timeout
	if _wants_press and defender != null:
		# On whoever is swung at, hit or miss: the ring never gives a miss away.
		var lands := maxf(contact, effect_delay)
		var struck: Array = [defender] if victims.is_empty() else victims.map(func(unit: BattleUnit) -> DuelistSprite: return sprites[unit])
		_press = TimedPress.open(stage, struck, focus.team == "player", maxf(lands, TimedPress.LEAD))
		if focus.team == "player":
			_later(maxf(lands, TimedPress.LEAD) - TimedPress.SETTLE - PRESS_CUE_LEAD, "press_cue")
		if lands < TimedPress.LEAD:
			await get_tree().create_timer(TimedPress.LEAD - lands).timeout
	if effect_delay > contact:
		_start_impact_effects(victims, key, impact_kind, weight)
		await get_tree().create_timer(effect_delay - contact).timeout
	if attacker != null:
		attacker.play("attack", motion, contact, style, move_id, weight == "gambit")
		if transformed:
			_awakened_beats(actor, attacker, victims, contact, area)
		if casts:
			_cast(actor, attacker, defender, victims, clip if transformed else move_id, contact, transformed)
		elif style in ["channel", "surge", "invoke"] and GraphicsSettings.lighting():
			var accent := palette_accent(actor)
			var radius := 11.0 if style == "channel" and weight != "gambit" else 18.0
			_ground_ring(attacker.home_position, accent, contact, radius, attacker.z_index - 1)
			if weight == "gambit":
				_ground_ring(attacker.home_position, Color(accent.lightened(0.25)), contact, radius * 0.61, attacker.z_index - 1)
			if area:
				for victim in victims:
					var marked: DuelistSprite = sprites[victim]
					_ground_ring(marked.home_position, accent, contact, 15.0, marked.z_index - 1)
	if attacker != null and str(move.get("slot", "")) == "art":
		_art_flourish(actor, attacker, defender, victims, move, contact)
		# A boss Art keeps its own spell staging under the banner.
		if str(move.get("class_id", "")) == "enemy" and impact_kind == "magic":
			_spell_beats(actor, attacker, defender, victims, move, weight, contact, area)
	elif attacker != null and impact_kind == "magic" and not casts:
		_spell_beats(actor, attacker, defender, victims, move, weight, contact, area)
	_play_swing(actor, move, impact_kind, weight == "gambit" or transformed, contact)
	if effect_delay <= contact:
		if contact > effect_delay:
			await get_tree().create_timer(contact - effect_delay).timeout
		if not casts:
			_start_impact_effects(victims, key, impact_kind, weight)
		if effect_delay > 0.0:
			await get_tree().create_timer(effect_delay).timeout
	else:
		await get_tree().create_timer(contact).timeout
	# A move that strikes nobody (a guard, a roar, a healing) sounds here;
	# everything else sounds when it lands, in _play_contact.
	if not events.any(func(entry: Dictionary) -> bool: return entry.type in ["damage", "miss", "blocked"]):
		AudioRouter.play_sfx("battle", "impact_" + move_id)


func _arms(actor: BattleUnit, move: Dictionary) -> String:
	## What a blow is made with, named as its swing is: a Crest's own weapon,
	## "kai" for any other sword, "body" for a move with no weapon in it, what
	## someone without steel has in hand (NO_STEEL), or "" when nothing says.
	var id := str(move.get("id", ""))
	if bool(move.get("is_buff_move", false)) or id in BARE_MOVES:
		return "body"
	if NO_STEEL.has(actor.sprite_key()) and str(move.get("property", "")) != "arcane":
		return NO_STEEL[actor.sprite_key()]
	if id in SWORD_MOVES:
		return "kai"
	var school := str(move.get("class_id", ""))
	if AudioRouter.has_cue("battle", "swing_" + school):
		return school
	if str(move.get("sfx", "")) != "":
		return ""   # a creature: claws and teeth, with a voice of their own
	if str(move.get("property", "")) == "edge":
		return "kai"
	return actor.class_id if AudioRouter.has_cue("battle", "swing_" + actor.class_id) else ""


func _play_swing(actor: BattleUnit, move: Dictionary, impact_kind: String, heavy: bool, contact: float) -> void:
	## The sound of the attack on its way: the move's own (moves.yaml `sfx`),
	## else the swing of whatever it is made with, else a plain one.
	var own := str(move.get("sfx", ""))
	if own != "":
		AudioRouter.play_sfx("battle", own)
		return
	var arms := _arms(actor, move)
	if arms in NO_STEEL.values():
		arms = "body"
	if arms != "":
		_later(contact - (SWING_LEAD_HEAVY if heavy else SWING_LEAD), "swing_%s%s" % [arms, "_heavy" if heavy else ""])
		return
	AudioRouter.play_sfx("battle", "heavy_physical" if heavy else impact_kind)


func _later(seconds: float, cue: String, volume_db := 0.0) -> void:
	if seconds <= 0.0:
		AudioRouter.play_sfx("battle", cue, volume_db)
		return
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(stage):
			AudioRouter.play_sfx("battle", cue, volume_db))


func _awakened_beats(actor: BattleUnit, attacker: DuelistSprite, victims: Array[BattleUnit], contact: float, area: bool) -> void:
	## An awakened attack lights the floor under the fighter, lands its lead
	## cuts one by one, and ends in a ring of the Crest's colour. Timers only:
	## the damage still lands once, on the contact frame.
	var accent := palette_accent(actor)
	_ground_ring(attacker.home_position, accent.lightened(0.2), minf(contact, 0.4), 20.0, attacker.z_index - 1)
	_light_floor(attacker.home_position, accent, 0.2, contact + 0.15)
	for share: float in LEAD_CUTS.get(attacker._attack_state, []):
		get_tree().create_timer(contact * share).timeout.connect(func() -> void:
			if not is_instance_valid(stage) or victims.is_empty():
				return
			var struck: DuelistSprite = sprites[victims[0]]
			struck.contact_flash(0.04)
			AudioRouter.play_sfx("battle", "hit_blade", -7.0)
			shake(1.0))
	get_tree().create_timer(contact).timeout.connect(func() -> void:
		if not is_instance_valid(stage):
			return
		for victim in victims:
			var struck: DuelistSprite = sprites[victim]
			_ground_ring(struck.home_position, accent.lightened(0.25), 0.34, 27.0 if not area else 21.0, struck.z_index - 1)
			_light_floor(struck.home_position, accent, 0.3, 0.35))


func _cast(actor: BattleUnit, attacker: DuelistSprite, defender: DuelistSprite, victims: Array[BattleUnit],
		clip: String, contact: float, transformed: bool) -> void:
	## Hands the attack to CrestCast, with the sounds a spell makes on its way.
	if CrestCast.SPELLS.has(clip) or actor.class_id in ["mage", "sorcerer"]:
		var level := 0.0 if transformed else -5.0
		AudioRouter.play_sfx("battle", "spell_gather", level - 4.0)
		get_tree().create_timer(contact * 0.7).timeout.connect(func() -> void:
			AudioRouter.play_sfx("battle", "spell_release", level - 3.0))
	var marks: Array[DuelistSprite] = []
	for victim in victims:
		marks.append(sprites[victim])
	CrestCast.play(self, stage, actor, attacker, marks, defender, clip, contact, transformed)


func _attack_style(actor: BattleUnit, move: Dictionary, impact_kind: String) -> String:
	if sprites.has(actor) and (sprites[actor] as DuelistSprite).is_awakened_form():
		var clip: String = (sprites[actor] as DuelistSprite).attack_state_for(str(move.get("id", "")))
		if AWAKENED_STYLES.has(clip):
			return str(AWAKENED_STYLES[clip])
	match str(move.get("id", "")):
		"trip": return "sweep"
		"wild_swing", "follow_through", "rowan_big_swing", "tough_haymaker": return "cleave"
		"challenger_sky_cut", "squire_shield_drop": return "slam"
		"reckless_charge", "danfor_shield_rush": return "rush"
		"shield_toss", "joey_stone", "joey_point", "wick_rope": return "loose"
		"husk_slam", "husk_grind", "husk_topple", "husk_cavein": return "slam"
		"wisp_surge": return "surge"
		"anchor_pulse", "anchor_knell", "anchor_seal": return "toll"
		"counterblow": return "counter"
		"flame": return "channel"   # Maelstrom turns on the spot
		"undercut_sweep": return "sweep"
		"black_lightning": return "invoke"
		"fireball": return "surge"
		"siphon_edge": return "dash"
		"wayfarers_bow": return "loose"
		"aegis_rebuke": return "shield"
	var animation := str(move.get("animation_key", ""))
	match animation:
		"low_sweep": return "sweep"
		"dark_lightning": return "storm"
		"bow_shot": return "bow"
		"mirror_ward": return "shield"
		"ember_orb": return "surge"
	if str(move.get("target_rule", "")) == "self":
		return "shield" if actor.class_id == "guardian" else "channel"
	var boss_style := _boss_style(actor)
	if boss_style != "":
		return boss_style
	if impact_kind == "magic":
		if actor.class_id == "mage":
			return "surge" if animation in ["burst", "cast_heavy"] else "channel"
		return "invoke" if actor.class_id == "sorcerer" or animation in ["burst", "curse", "cast_heavy"] else "channel"
	if animation == "charge":
		return "shield" if str(move.get("vfx_key", "")) == "shield_impact" else "rush"
	if animation == "slam":
		return "slam"
	match actor.class_id:
		"assassin":
			return "dash"
		"guardian":
			return "shield"
		"warrior":
			return "cleave"
		"neutral":
			return "vault" if animation in ["charge", "strike", "heavy_slash", "flourish"] else "strike"
	match animation:
		"lunge", "stab":
			return "dash"
		"bash":
			return "shield"
		"heavy_slash":
			return "cleave"
		_:
			return "strike"


func _boss_style(unit: BattleUnit) -> String:
	match unit.sprite_key():
		"greymaw": return "pounce"
		"sealed_choir": return "requiem"
		"the_rejected": return "fracture"
	return ""


func _contact_timing(attacker: DuelistSprite, style: String, weight: String, move_id := "") -> float:
	var authored := attacker.contact_time(move_id) if attacker != null else 0.0
	var beats := 0.0 if weight == "basic" else (0.06 if weight == "signature" else 0.14)
	var base := {
		"strike": 0.24, "dash": 0.23, "cleave": 0.31, "shield": 0.29,
		"vault": 0.32, "channel": 0.26, "invoke": 0.38,
		"rush": 0.35, "slam": 0.37, "surge": 0.36,
		"pounce": 0.37, "requiem": 0.48, "fracture": 0.43,
		"whirl": 0.46, "flurry": 0.58, "descend": 0.62, "blink": 0.52, "glint": 0.60,
		"bulwark": 0.46, "ascend": 0.66, "lash": 0.42, "counter": 0.22,
		"sweep": 0.33, "bow": 0.39, "toll": 0.44, "storm": 0.50, "loose": 0.39,
	}
	return maxf(authored * 0.76, float(base.get(style, 0.26))) + beats


func _strike_motion(attacker: DuelistSprite, defender: DuelistSprite, style: String, area: bool) -> Vector2:
	var sign := 1.0 if attacker.unit.team == "player" else -1.0
	if style == "bow":
		return Vector2(sign * -3, -1)
	if style == "toll":
		return Vector2(sign * 2, 0)   # a standing stone does not walk
	if style == "storm":
		return Vector2(0, -9)
	if style == "channel":
		return Vector2(sign * 4, -4)
	if style == "surge":
		return Vector2(sign * 2, 0)
	if style == "invoke":
		return Vector2(sign * 3, -11)
	if style == "ascend":
		return Vector2(sign * 2, 0)
	if style == "requiem":
		return Vector2(0, -8)
	if defender == null or defender == attacker:
		return Vector2(0, 2)
	if style == "lash":
		return Vector2(sign * 16, 0)
	if area:
		return Vector2(sign * (46 if style in ["whirl", "bulwark"] else 13), 3)
	var separation := defender.home_position - attacker.home_position
	if absf(separation.x) > 1.0:
		sign = signf(separation.x)
	var standoff := 28.0 if style in ["shield", "bulwark", "descend"] else (18.0 if style in ["dash", "blink", "glint", "flurry"] else 23.0)
	var advance := maxf(0.0, absf(separation.x) - standoff)
	var lane := separation.y * (advance / maxf(absf(separation.x), 1.0))
	return Vector2(sign * advance, lane + (4.0 if style == "shield" else 0.0))


func _technique_fx(technique: String, source: DuelistSprite, target: DuelistSprite, contact: float, landed: bool) -> void:
	var facing := 1.0 if source.unit.team == "player" else -1.0
	match technique:
		"bow_shot":
			var bow := Line2D.new()
			bow.points = PackedVector2Array([Vector2(0, -8), Vector2(4 * facing, -5),
				Vector2(6 * facing, 0), Vector2(4 * facing, 5), Vector2(0, 8), Vector2(-3 * facing, 0), Vector2(0, -8)])
			bow.width = 1.25
			bow.default_color = Color("b9ed9f")
			bow.position = source.effect_origin() - source.position + Vector2(facing * 12, 3)
			bow.z_index = 8
			source.add_child(bow)
			await get_tree().create_timer(contact * 0.64).timeout
			if not is_instance_valid(source):
				return
			if is_instance_valid(target):
				var end := target.effect_origin() if landed else target.effect_origin() + Vector2(20 * facing, -14)
				SpellFx.travel(stage, source.position + bow.position, end, "lance", contact * 0.36)
			bow.queue_free()
		"dark_lightning":
			var staff := Line2D.new()
			staff.points = PackedVector2Array([Vector2(-2, 13), Vector2.ZERO, Vector2(2, -13)])
			staff.default_color = Color("a482cd")
			staff.width = 1.7
			staff.position = source.effect_origin() - source.position + Vector2(facing * 10, 3)
			staff.z_index = 8
			source.add_child(staff)
			var spin := staff.create_tween().set_trans(Tween.TRANS_CUBIC)
			spin.tween_property(staff, "rotation", facing * TAU, contact)
			spin.tween_callback(staff.queue_free)
			SpellFx.gather(stage, source.effect_origin(), "void", contact, true)
			await get_tree().create_timer(contact).timeout
			if not is_instance_valid(target) or not landed:
				return
			var impact := target.effect_origin()
			var points := PackedVector2Array([impact + Vector2(-16, -82), impact + Vector2(2, -65),
				impact + Vector2(-11, -49), impact + Vector2(8, -36), impact + Vector2(-5, -18), impact])
			_technique_trace(points, Color("241147"), 8.5, 0.34)
			_technique_trace(points, Color("b375ff"), 2.4, 0.24)
			_technique_trace(PackedVector2Array([points[2], impact + Vector2(15, -52),
				impact + Vector2(8, -44), impact + Vector2(24, -33)]), Color("7b43ca"), 1.7, 0.26)
			shake(3.3, Vector2(0.25, 1.0))
			_light_floor(target.home_position, Color("b375ff"), 0.38, 0.4)
		"low_sweep":
			await get_tree().create_timer(contact).timeout
			if not is_instance_valid(target):
				return
			var points := PackedVector2Array()
			for i in 11:
				var angle := lerpf(0.15, PI - 0.15, float(i) / 10.0)
				points.append(target.home_position + Vector2(cos(angle) * 17.0 * facing, sin(angle) * 5.0 - 4.0))
			_technique_trace(points, Color("ff9a70"), 2.3, 0.25)


func _technique_trace(points: PackedVector2Array, colour: Color, width: float, duration: float) -> void:
	var trace := Line2D.new()
	trace.points = points
	trace.default_color = colour
	trace.width = width
	trace.antialiased = true
	trace.z_index = 120
	stage.add_child(trace)
	var fade := trace.create_tween()
	fade.tween_property(trace, "modulate:a", 0.0, duration)
	fade.tween_callback(trace.queue_free)


func _frame_shot(point: Vector2, zoom: float, shade: float, duration: float) -> void:
	if _shot_tween != null and _shot_tween.is_valid():
		_shot_tween.kill()
	var canvas := PresentationLayout.CANVAS
	var offset := (canvas * 0.5 - point * zoom).clamp(canvas * (1.0 - zoom), Vector2.ZERO)
	_shot_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_shot_tween.tween_property(_framing, "scale", Vector2.ONE * zoom, duration)
	_shot_tween.tween_property(_framing, "position", offset, duration)
	_shot_tween.tween_property(_stage_shade, "color:a", shade, duration)


func _ground_ring(at: Vector2, accent: Color, duration: float, radius: float, depth: int) -> void:
	var ring := Line2D.new()
	ring.position = at
	ring.z_index = depth
	ring.width = 0.9
	ring.default_color = Color(accent, 0.7)
	for i in range(25):
		var point := Vector2.from_angle(TAU * float(i) / 24.0) * radius
		ring.add_point(point * Vector2(1.0, 0.31))
	stage.add_child(ring)
	ring.scale = Vector2.ONE * 0.45
	var tween := ring.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
	tween.tween_property(ring, "scale", Vector2.ONE * 1.27, duration)
	tween.tween_property(ring, "modulate:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)


func _guard_sparks(at: Vector2, facing: float, depth: int) -> void:
	var sparks := Node2D.new()
	sparks.position = at
	sparks.z_index = depth
	stage.add_child(sparks)
	for i in range(-2, 3):
		var ray := Line2D.new()
		var direction := Vector2(facing, float(i) * 0.45).normalized()
		ray.points = PackedVector2Array([direction * 2, direction * (7 - abs(i))])
		ray.width = 0.8
		ray.default_color = Color("f5e2a7")
		sparks.add_child(ray)
	var tween := sparks.create_tween().set_parallel()
	tween.tween_property(sparks, "scale", Vector2.ONE * 1.55, 0.13)
	tween.tween_property(sparks, "modulate:a", 0.0, 0.13)
	tween.chain().tween_callback(sparks.queue_free)


func _spell_beats(actor: BattleUnit, attacker: DuelistSprite, defender: DuelistSprite, victims: Array[BattleUnit],
		move: Dictionary, weight: String, contact: float, area: bool) -> void:
	## Magic reads in three beats around the caster's own wind-up: energy
	## gathers at the hand, leaves it (a flash, then a projectile, a forming
	## sigil or a rising ward), and lands on the contact frame with the
	## authored impact sheet. Timers only; the strike's own timing is unchanged.
	var school := SpellFx.school(actor, move)
	var strong := weight != "basic"
	var facing := 1.0 if actor.team == "player" else -1.0
	var hand := attacker.effect_origin() + Vector2(facing * 7.0, 2.0)
	var release_at := contact * (0.78 if actor.class_id == "sorcerer" else 0.62)
	SpellFx.gather(stage, hand, school, release_at, strong)
	if strong:
		AudioRouter.play_sfx("battle", "spell_gather", -4.0)
	if school == "ward":
		SpellFx.ward(stage, attacker.home_position, contact + 0.2)
		return
	if school == "hex" or area:
		for victim in victims:
			SpellFx.sigil(stage, (sprites[victim] as DuelistSprite).home_position, contact)
	get_tree().create_timer(release_at).timeout.connect(func() -> void:
		if not is_instance_valid(stage):
			return
		SpellFx.release(stage, hand, school)
		if strong:
			AudioRouter.play_sfx("battle", "spell_release", -3.0)
		if school != "hex" and not area and defender != null and defender != attacker:
			SpellFx.travel(stage, hand, defender.effect_origin(), school, contact - release_at)
		elif area:
			for victim in victims:
				var struck: DuelistSprite = sprites[victim]
				SpellFx.travel(stage, hand + Vector2(0, -6), struck.effect_origin(), school, contact - release_at))


func _art_flourish(actor: BattleUnit, attacker: DuelistSprite, defender: DuelistSprite, victims: Array[BattleUnit],
		move: Dictionary, contact: float) -> void:
	## Resonance Arts get their own staging on top of the class motion: a
	## name banner, then one signature effect each. Timers only.
	hud.play_awakening_banner(str(move.get("name", "")), palette_accent(actor))
	var facing := 1.0 if actor.team == "player" else -1.0
	var hand := attacker.effect_origin() + Vector2(facing * 7.0, 2.0)
	var art := str(move.get("id", ""))
	match art:
		"black_lightning":
			# The staff twists through the wind-up, then the sky answers.
			if attacker._sprite_pivot != null:
				var twist := attacker.create_tween()
				twist.tween_property(attacker._sprite_pivot, "rotation", deg_to_rad(-14.0 * facing), contact * 0.4)
				twist.tween_property(attacker._sprite_pivot, "rotation", deg_to_rad(10.0 * facing), contact * 0.35)
				twist.tween_property(attacker._sprite_pivot, "rotation", 0.0, 0.2)
			SpellFx.gather(stage, hand + Vector2(0, -8), "void", contact * 0.7, true)
			for victim in victims:
				var struck: DuelistSprite = sprites[victim]
				get_tree().create_timer(maxf(0.0, contact - 0.06)).timeout.connect(func() -> void:
					if is_instance_valid(stage): SpellFx.lightning(stage, struck.effect_origin(), struck.home_position))
			get_tree().create_timer(contact).timeout.connect(func() -> void:
				shake(3.2, Vector2(0.25, 1.0))
				for victim in victims:
					if sprites.has(victim): _light_floor((sprites[victim] as DuelistSprite).home_position, Color("b375ff"), 0.4, 0.45))
		"fireball":
			SpellFx.gather(stage, hand, "fire", contact * 0.65, true)
			if defender != null:
				get_tree().create_timer(contact * 0.65).timeout.connect(func() -> void:
					if is_instance_valid(stage):
						SpellFx.release(stage, hand, "fire")
						SpellFx.travel(stage, hand, defender.effect_origin(), "fire", contact * 0.35, 2.2))
				get_tree().create_timer(contact).timeout.connect(func() -> void:
					if is_instance_valid(stage):
						_ground_ring(defender.home_position, SpellFx.FIRE, 0.4, 22.0, defender.z_index - 1)
						_light_floor(defender.home_position, SpellFx.FIRE, 0.42, 0.5)
						shake(2.6, Vector2(0.25, 1.0)))
		"siphon_edge":
			for victim in victims:
				var struck: DuelistSprite = sprites[victim]
				get_tree().create_timer(contact + 0.08).timeout.connect(func() -> void:
					if is_instance_valid(stage):
						SpellFx.travel(stage, struck.effect_origin(), attacker.effect_origin(), "drain", 0.32, 1.0))
		"wayfarers_bow":
			if defender != null:
				get_tree().create_timer(contact * 0.82).timeout.connect(func() -> void:
					if is_instance_valid(stage):
						SpellFx.travel(stage, hand + Vector2(facing * 3.0, -4.0), defender.effect_origin(), "arrow", contact * 0.18 + 0.04, 1.0))
		"aegis_rebuke":
			SpellFx.ward(stage, attacker.home_position, contact + 0.35)
			get_tree().create_timer(contact * 0.5).timeout.connect(func() -> void:
				if is_instance_valid(stage): SpellFx.ward(stage, attacker.home_position + Vector2(0, -4), contact * 0.6))
			if defender != null:
				get_tree().create_timer(contact).timeout.connect(func() -> void:
					if is_instance_valid(stage): SpellFx.burst(stage, defender.effect_origin(), palette_accent(actor)))
		"undercut_sweep":
			if defender != null:
				get_tree().create_timer(contact).timeout.connect(func() -> void:
					if is_instance_valid(stage):
						_ground_ring(defender.home_position, palette_accent(actor), 0.25, 18.0, defender.z_index - 1))


func sync_threats() -> void:
	## Telegraph reticles last exactly as long as the threat: cleared once the
	## caster releases, is staggered out of it, or falls.
	for caster: BattleUnit in _threats.keys():
		if caster.pending.is_empty() or not caster.is_alive():
			for marker: Node in _threats[caster]:
				if is_instance_valid(marker):
					var fade := marker.create_tween()
					fade.tween_property(marker, "modulate:a", 0.0, 0.15)
					fade.tween_callback(marker.queue_free)
			_threats.erase(caster)


func _mark_threats(caster: BattleUnit) -> void:
	if _threats.has(caster) or caster.pending.is_empty():
		return
	var marked: Array = []
	var move: Dictionary = caster.pending.get("move", {})
	var tint := Color("ff6a4a") if str(move.get("target_rule", "")) != "all_enemies" else Color("ff7ad9")
	for unit: BattleUnit in sprites:
		var aimed: bool = caster.pending.get("target") == unit or (str(move.get("target_rule", "")) == "all_enemies" and unit.team != caster.team)
		if aimed and unit.is_alive():
			var sprite: DuelistSprite = sprites[unit]
			marked.append(SpellFx.threat_marker(stage, sprite.home_position, tint, sprite.z_index - 1))
	_threats[caster] = marked


func _start_impact_effects(victims: Array[BattleUnit], key: String, impact_kind: String, weight: String) -> void:
	for victim in victims:
		var struck: DuelistSprite = sprites[victim]
		vfx.play_effect(key, struck.effect_origin(), impact_kind, weight, "default",
			struck.position, victim.team == "player", struck.z_index)


func play_extra_event(event: Dictionary) -> void:
	## Combat System 3.0 events: telegraphs, staggers, phases, awakenings,
	## items and damage over time. Shared by actions and the round end.
	match str(event.type):
		"windup":
			var caster: BattleUnit = event.actor
			var call := str(event.get("call", ""))
			hud.set_message("%s: %s" % [caster.display_name, call] if call != ""
				else "%s is winding up %s!" % [caster.display_name, event.move_name])
			_float(caster, "status", "WIND-UP")
			if sprites.has(caster):
				var source: DuelistSprite = sprites[caster]
				source.play("charge", Vector2.ZERO, 0.0, _boss_style(caster))
				if GraphicsSettings.lighting():
					_frame_shot(source.home_position + Vector2(0, -32), 1.15, 0.23, 0.20)
					_paced_shot = true
					_light_floor(source.home_position, palette_accent(caster), 0.18, 0.5)
					_ground_ring(source.home_position, palette_accent(caster), 0.45, 24.0, source.z_index - 1)
					for unit: BattleUnit in sprites:
						if unit.team != caster.team and unit.is_alive() and str(event.get("move_name", "")) == "Requiem":
							var marked: DuelistSprite = sprites[unit]
							_ground_ring(marked.home_position, Color("d792ea"), 0.45, 14.0, marked.z_index - 1)
			_mark_threats(caster)
			if sprites.has(caster): sprites[caster].sync_status_rim()
			AudioRouter.play_sfx("battle", "telegraph")
			await get_tree().create_timer(0.35).timeout
		"hold":
			if (event.actor as BattleUnit).broken_rounds > 0:
				hud.set_message("%s is Broken and cannot act." % event.actor.display_name)
				_float(event.actor, "status", "BROKEN")
				if sprites.has(event.actor):
					sprites[event.actor].play("hit", Vector2(0, 3))
				await get_tree().create_timer(0.4).timeout
			else:
				hud.set_message("%s waits, watching." % event.actor.display_name)
		"falter":
			hud.set_message("%s's attack falters!" % event.actor.display_name)
			_float(event.actor, "status", "FALTER")
			if sprites.has(event.actor):
				sprites[event.actor].play("hit", Vector2(0, 3))
		"stagger":
			_float(event.target, "status", "STAGGER" if not bool(event.get("delayed", false)) else "STAGGER · DELAYED")
			AudioRouter.play_sfx("battle", "stagger")
			if sprites.has(event.target) and event.target.is_alive():
				sprites[event.target].play("hit", Vector2(0, 3))
		"surge":
			await _play_surge(event)
		"surge_end":
			# The Crest lets go: he is himself again, and tired.
			hud.set_message(str(event.line))
			if sprites.has(event.unit):
				var tired: DuelistSprite = sprites[event.unit]
				SpellFx.burst(stage, tired.effect_origin(), palette_accent(event.unit).darkened(0.2))
				tired.refresh()
				tired.play("hit", Vector2(0, 3))
			await get_tree().create_timer(0.7).timeout
		"awaken":
			# A Crest that is not yet his is not named.
			(event.actor as BattleUnit).surge_unseen = false
			var banner: String = CrestRuntime.awakening_banner_text(event.actor) if (event.actor as BattleUnit).surge_return.is_empty() \
				else str(BattleResolver.surge_entry(event.actor).passive)
			await play_awakening(event.actor, banner, palette_accent(event.actor))
		"survive_lethal":
			# Defy Rejection / Unnatural Persistence: a knockout that did not take.
			hud.set_message("%s refuses to fall. (%s)" % [event.unit.display_name, str(event.get("name", ""))])
			_float(event.unit, "status", "1 HP")
			if sprites.has(event.unit): sprites[event.unit].contact_flash(0.2)
			AudioRouter.play_sfx("battle", "phase")
			await get_tree().create_timer(0.45).timeout
		"resonance_spent":
			# A Resonance Art drew on the gauge.
			_float(event.unit, "resonance", "-%d" % int(event.get("amount", 0)))
		"broken":
			# The stagger gauge filled: the foe reels and loses its next action.
			_float(event.target, "status", "BREAK")
			hud.set_message("%s is Broken!" % event.target.display_name)
			if sprites.has(event.target):
				sprites[event.target].play("hit", Vector2(0, 4))
				(sprites[event.target] as DuelistSprite).contact_flash(0.25)
			AudioRouter.play_sfx("battle", "stagger")
		"resisted":
			# A status that did not take.
			_float(event.target, "miss", "RESIST")
		"riposte":
			# The guard held: the next attack strikes back harder.
			var answers: Array = (event.unit as BattleUnit).riposte_moves.values()
			_float(event.unit, "resonance", "RIPOSTE" if answers.is_empty() else str(answers[0].name).to_upper())
			if not answers.is_empty():
				hud.set_message("The guard holds. %s is ready." % str(answers[0].name))
			if sprites.has(event.unit):
				(sprites[event.unit] as DuelistSprite).guard_contact()
			AudioRouter.play_sfx("battle", "resonance_ready")
		"awakening_ready":
			_float(event.unit, "resonance", "READY")
			AudioRouter.play_sfx("battle", "resonance_ready")
		"resonance":
			# Gains from one hit arrive together; the router drops repeats within 45 ms.
			if int(event.get("amount", 0)) >= 5:
				_float(event.unit, "resonance", str(event.amount))
				AudioRouter.play_sfx("battle", "resonance_gain")
		"heal", "revive":
			_float(event.target, "heal", str(event.amount))
			_show_health(event.target, int(event.amount))
			AudioRouter.play_sfx("battle", "heal")
		"cure":
			_float(event.target, "status", "CURED")
		"item_used":
			AudioRouter.play_sfx("battle", "item")
			if sprites.has(event.actor):
				var user: DuelistSprite = sprites[event.actor]
				user.play("item")
				SpellFx.gather(stage, user.effect_origin() + Vector2(0, -4), "growth", 0.22, false)
				await get_tree().create_timer(0.24).timeout
		"dispel":
			_float(event.target, "status", "DISPELLED")
		"mirror":
			_float(event.unit, "status", "MIRROR %s+%d" % [str(event.stat).to_upper(), int(event.amount)])
		"dot", "recoil":
			_float(event.target, "damage", str(event.amount))
			_show_health(event.target, -int(event.amount))
			if sprites.has(event.target):
				sprites[event.target].contact_flash(0.08)
				if bool(event.get("ko", false)): sprites[event.target].play("defeat")
			await get_tree().create_timer(0.18).timeout
		"phase":
			var unit: BattleUnit = event.unit
			if sprites.has(unit):
				var boss: DuelistSprite = sprites[unit]
				boss.play("phase", Vector2.ZERO, 0.0, _boss_style(unit))
				_ground_ring(boss.home_position, palette_accent(unit), 0.55, 29.0, boss.z_index - 1)
			var banner := str(event.get("banner", ""))
			hud.play_awakening_banner(banner if banner != "" else str(event.name).to_upper(), Color(0.86, 0.32, 0.3))
			AudioRouter.play_sfx("battle", "phase")
			if banner != "":
				AudioRouter.play_sfx("battle", "boss_phase", -2.0)
			shake(2.5, Vector2(0.2, 1.0))
			if sprites.has(unit):
				_light_floor((sprites[unit] as DuelistSprite).home_position, Color(0.86, 0.32, 0.3), 0.3, 0.6)
			if stage.arena != null: stage.arena.rouse(palette_accent(unit))
			await get_tree().create_timer(0.6).timeout
		"summon":
			summoned.emit(event.unit)
			hud.set_message("%s takes shape!" % event.unit.display_name)
			await get_tree().create_timer(0.35).timeout
		"fizzle":
			hud.set_message("Nothing happens.")


func play_round_end(events: Array) -> void:
	for event in events:
		await play_extra_event(event)
	_release_health()
	for sprite in sprites.values(): sprite.refresh()
	sync_threats()


func celebrate(party: Array) -> void:
	## The party's victory pose, before the result screen covers the field.
	## Whoever is down stays down; art without the pose simply holds idle.
	var posed := false
	for unit: BattleUnit in party:
		if unit.is_alive() and sprites.has(unit) and (sprites[unit] as DuelistSprite).has_frames("victory"):
			(sprites[unit] as DuelistSprite).play("victory")
			posed = true
	if posed:
		await get_tree().create_timer(CELEBRATE_SECONDS).timeout


func _float(unit: BattleUnit, kind: String, value: String) -> void:
	if unit != null and sprites.has(unit):
		floats.show_float(unit, stage.global_transform * sprites[unit].effect_origin(), kind, value)


static func palette_accent(unit: BattleUnit) -> Color:
	match str(unit.crest_record.get("visual_theme", {}).get("palette", "")):
		"crimson":
			return Color("c94f4f")
		"azure":
			return Color("4a9eff")
		"ember":
			return Color("d3743f")
		"violet_black":
			return Color("7c5fd3")
		"pale_glass":
			return Color("cfe6ef")
		"verdant":
			return Color("57c26b")
		_:
			return Color(1.0, 0.85, 0.3)


func _play_surge(event: Dictionary) -> void:
	## Close to falling, the Crest answers by itself. The fight holds its
	## breath, the ground hums twice, and then the awakening plays.
	var unit: BattleUnit = event.unit
	var accent := palette_accent(unit)
	hud.set_message(str(event.line))
	AudioRouter.play_sfx("world", "tremor")
	var bearer: DuelistSprite = sprites.get(unit)
	for beat in 2:
		shake(1.4 + beat, Vector2(0.1, 1.0))
		if bearer != null:
			_ground_ring(bearer.home_position, accent, 0.45, 30.0 - beat * 12.0, bearer.z_index - 1)
			_light_floor(bearer.home_position, accent, 0.16 + 0.12 * beat, 0.45)
		await get_tree().create_timer(0.45).timeout


func play_awakening(unit: BattleUnit, banner: String, accent: Color) -> void:
	var focus: DuelistSprite = sprites.get(unit)
	if focus != null and GraphicsSettings.lighting():
		_frame_shot(focus.home_position + Vector2(0, -28), 1.20, 0.35, 0.20)
		_ground_ring(focus.home_position, accent, 0.45, 25.0, focus.z_index - 1)
		_light_floor(focus.home_position, accent, 0.22, 0.4)
		await _shot_tween.finished
	hud.play_awakening_banner(banner, accent)
	# A Crest's own awakening sounds over the shared one; before Kai has a
	# Crest there is only the shared one, at full level.
	var crest_burst := "awakening_" + unit.class_id
	var has_burst := AudioRouter.has_cue("battle", crest_burst)
	AudioRouter.play_sfx("battle", "awakening", -5.0 if has_burst else 0.0)
	AudioRouter.dip(-6.0, 1.2)
	if has_burst:
		var breaks := focus.clip_contact("awaken") if focus != null and focus.is_awakened_form() else 0.0
		_later(breaks - AWAKENING_BURST, crest_burst)
	if sprites.has(unit):
		sprites[unit].play_entity_state("awaken")
		sprites[unit].play("awaken")
		if focus.is_awakened_form():
			# The transformation gathers first; everything else waits for the
			# frame where the light breaks.
			var gather := focus.clip_contact("awaken")
			for share: float in [0.0, 0.33, 0.66]:
				get_tree().create_timer(gather * share).timeout.connect(func() -> void:
					if is_instance_valid(stage):
						_ground_ring(focus.home_position, accent.lightened(0.2), gather * 0.34, 16.0 + 22.0 * share, focus.z_index - 1))
			await get_tree().create_timer(gather).timeout
			SpellFx.burst(stage, focus.effect_origin(), accent.lightened(0.45))
			shake(3.4, Vector2(0.1, 1.0))
	if sprites.has(unit):
		var bearer: DuelistSprite = sprites[unit]
		await vfx.play_effect(unit.crest_id, bearer.effect_origin(), "magic", "signature", "awaken",
			bearer.position, false, bearer.z_index)
	else:
		await vfx.play_effect(unit.crest_id, Vector2(160, 70), "magic", "signature", "awaken")
	if sprites.has(unit):
		var bearer_fx: DuelistSprite = sprites[unit]
		SpellFx.burst(stage, bearer_fx.effect_origin(), accent.lightened(0.2))
		_ground_ring(bearer_fx.home_position, accent, 0.5, 36.0, bearer_fx.z_index - 1)
		_light_floor(bearer_fx.home_position, accent.lightened(0.2), 0.5, 0.7)
	shake(2.8, Vector2(0.2, 1.0))
	await get_tree().create_timer(0.22).timeout
	if focus != null and GraphicsSettings.lighting():
		_frame_shot(PresentationLayout.CANVAS * 0.5, 1.0, 0.0, 0.25)
		await _shot_tween.finished


func shake(strength: float, direction := Vector2.RIGHT) -> void:
	## Impact shake on the stage, first kicking along `direction` (the blow's
	## travel), then ringing out. A new blow restarts it without stacking
	## past the stronger of the two.
	var current := _shake * exp(-_shake_clock * SHAKE_DECAY)
	_shake = maxf(strength * ComfortSettings.impact(), current)
	_shake_clock = 0.0
	_shake_dir = direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT


func _process(delta: float) -> void:
	if _shake <= 0.0 or stage == null:
		return
	_shake_clock += delta
	var amplitude := _shake * exp(-_shake_clock * SHAKE_DECAY)
	if amplitude < 0.08:
		_shake = 0.0
		stage.position = Vector2.ZERO
		return
	var along := cos(_shake_clock * TAU * SHAKE_HZ) * amplitude
	var across := sin(_shake_clock * TAU * SHAKE_HZ * 1.43) * amplitude * 0.3
	stage.position = _shake_dir * along + _shake_dir.orthogonal() * across


func _light_floor(at: Vector2, colour: Color, strength: float, seconds: float) -> void:
	## Reactive environment light (Medium and High; see BattleAtmosphere).
	var atmosphere: BattleAtmosphere = stage.get("atmosphere") if stage != null else null
	if atmosphere != null:
		atmosphere.flash(at, colour, strength, seconds)
