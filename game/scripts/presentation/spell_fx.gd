class_name SpellFx
extends RefCounted
## Procedural spell beats layered around the authored impact sheets:
##   1. gather  - energy converges on the caster's hand (the source),
##   2. travel  - a shaped projectile, a forming sigil or a rising ward,
##   3. release - a tight flash at the hand as the spell leaves it.
## Shape and motion carry the school as much as colour does: Ember is a
## flickering orb on a high arc, Eclipse a straight void spear wrapped in a
## spiral, Azure a fast lance, Glass a fan of shards, Verdant drifting motes,
## Riven and the Choir violet-gold rings, Hex a sigil that closes on its
## target, protection a hexagonal ward around the caster.
##
## Presentation only. Every node is bounded (a dozen at most per beat),
## parented to the battle stage and freed by its own tween.

const FIRE := Color("ff8a3d")
const VOID := Color("9b6bff")
const LANCE := Color("6fb6ff")
const SHARD := Color("bfe9f5")
const GROWTH := Color("6fd682")
const RIVEN := Color("b27cff")
const SPARK := Color("ffd36b")
const HEX := Color("c46bff")
const WARD := Color("9fd4ff")
const DRAIN := Color("ff5468")
const ARROW := Color("f1e4c4")
const STONE := Color("d8b98a")


static func school(actor: BattleUnit, move: Dictionary) -> String:
	if move.get("animation_key") == "ember_orb":
		return "fire"
	var tags: Array = move.get("tags", [])
	for effect in move.get("status_effects", []):
		if str(effect.get("status", "")) == "hexed":
			return "hex"
	if tags.has("hex") or tags.has("curse"):
		return "hex"
	if str(move.get("target_rule", "")) == "self" or (bool(move.get("is_buff_move", false)) and int(move.get("power", 0)) == 0):
		return "ward"
	if tags.has("riven"):
		return "riven"
	if actor.class_id == "mage":
		# A mage throws what the spell is made of: frost and stone are not fire.
		match str(move.get("element", "")):
			"ice": return "shard"
			"earth": return "stone"
	match str(actor.crest_record.get("visual_theme", {}).get("palette", "")):
		"crimson", "ember": return "fire"
		"violet_black": return "void"
		"azure": return "lance"
		"pale_glass": return "shard"
		"verdant": return "growth"
	return "spark"


static func colour(school_: String) -> Color:
	match school_:
		"fire": return FIRE
		"void": return VOID
		"lance": return LANCE
		"shard": return SHARD
		"growth": return GROWTH
		"riven": return RIVEN
		"hex": return HEX
		"ward": return WARD
		"drain": return DRAIN
		"arrow": return ARROW
		"stone": return STONE
	return SPARK


static func budget() -> int:
	## Particle count by graphics preset: mobile Low keeps the beat, not the swarm.
	return 6 if not GraphicsSettings.lighting() else (12 if GraphicsSettings.bloom() else 9)


static func _additive(node: CanvasItem) -> void:
	if GraphicsSettings.lighting():
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		node.material = material


static func _mote(parent: Node, at: Vector2, tint: Color, size: float, z: int) -> Polygon2D:
	var mote := Polygon2D.new()
	mote.polygon = PackedVector2Array([Vector2(0, -size), Vector2(size * 0.6, 0), Vector2(0, size), Vector2(-size * 0.6, 0)])
	mote.color = tint
	mote.position = at
	mote.z_index = z
	_additive(mote)
	parent.add_child(mote)
	return mote


static func _glow(parent: Node, at: Vector2, tint: Color, radius: float, z: int) -> Sprite2D:
	## A soft round light, never a square: the gradient fades to zero alpha
	## well inside the texture's edge.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(tint, 0.9))
	gradient.set_color(1, Color(tint, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.95, 0.5)
	texture.width = 32
	texture.height = 32
	var glow := Sprite2D.new()
	glow.texture = texture
	glow.position = at
	glow.scale = Vector2.ONE * (radius / 16.0)
	glow.z_index = z
	_additive(glow)
	parent.add_child(glow)
	return glow


static func gather(parent: Node, at: Vector2, school_: String, duration: float, strong: bool) -> void:
	## Beat 1: motes spiral in from a ring around the hand while a core swells.
	var tint := colour(school_)
	var count := budget() if strong else maxi(4, budget() / 2)
	var radius := 15.0 if strong else 11.0
	var spin := 1.0 if school_ != "void" else 2.2   # Eclipse coils, others converge
	for i in count:
		var angle := TAU * float(i) / float(count)
		var start := at + Vector2(cos(angle), sin(angle) * 0.7) * radius
		var mote := _mote(parent, start, Color(tint, 0.0), 1.4 if school_ != "shard" else 2.0, 146)
		var delay := duration * 0.5 * float(i) / float(count)
		var tween := mote.create_tween()
		tween.tween_interval(delay)
		tween.tween_property(mote, "color:a", 0.95, 0.05)
		tween.parallel().tween_method(func(t: float) -> void:
			var a := angle + t * spin * PI
			mote.position = at + Vector2(cos(a), sin(a) * 0.7) * radius * (1.0 - t)
			mote.rotation = a
		, 0.0, 1.0, maxf(0.06, duration - delay)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(mote.queue_free)
	var core := _glow(parent, at, tint, 2.0, 147)
	var swell := core.create_tween()
	swell.tween_property(core, "scale", Vector2.ONE * ((7.0 if strong else 5.0) / 16.0), duration).set_ease(Tween.EASE_IN)
	swell.tween_property(core, "modulate:a", 0.0, 0.08)
	swell.tween_callback(core.queue_free)


static func release(parent: Node, at: Vector2, school_: String) -> void:
	## Beat 2a: a tight flash where the spell leaves the hand (bloom kept small).
	var flash := _glow(parent, at, colour(school_).lightened(0.3), 4.0, 148)
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector2.ONE * (11.0 / 16.0), 0.07).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(flash, "modulate:a", 0.0, 0.12)
	tween.tween_callback(flash.queue_free)


static func travel(parent: Node, from: Vector2, to: Vector2, school_: String, flight: float, size := 1.0) -> void:
	## Beat 2b: the projectile. Arc height, speed and silhouette carry the school.
	var tint := colour(school_)
	var arc: float = {"fire": 16.0, "growth": 10.0, "spark": 8.0, "stone": 5.0, "riven": 6.0, "drain": 6.0}.get(school_, 0.0)
	var head := Polygon2D.new()
	match school_:
		"void", "lance":
			head.polygon = PackedVector2Array([Vector2(7, 0), Vector2(0, 2), Vector2(-5, 0), Vector2(0, -2)])
		"arrow":
			head.polygon = PackedVector2Array([Vector2(6, 0), Vector2(1, 1.6), Vector2(-7, 0.4), Vector2(-7, -0.4), Vector2(1, -1.6)])
		"shard", "stone":
			head.polygon = PackedVector2Array([Vector2(5, 0), Vector2(-2, 2.5), Vector2(-1, 0), Vector2(-2, -2.5)])
		_:
			var ring := PackedVector2Array()
			for i in 8:
				ring.append(Vector2(cos(TAU * i / 8.0), sin(TAU * i / 8.0)) * (4.0 if school_ == "fire" else 2.6))
			head.polygon = ring
	head.color = tint.lightened(0.35)
	head.scale = Vector2.ONE * size
	head.z_index = 147
	_additive(head)
	parent.add_child(head)
	var trail := Line2D.new()
	trail.width = (2.6 if school_ in ["fire", "void"] else (1.0 if school_ == "arrow" else 1.8)) * size
	trail.width_curve = Curve.new()
	trail.width_curve.add_point(Vector2(0, 0))
	trail.width_curve.add_point(Vector2(1, 1))
	trail.default_color = Color(tint, 0.8)
	trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	trail.z_index = 146
	_additive(trail)
	parent.add_child(trail)
	var points: Array[Vector2] = []
	# The trail owns the timeline: the head is freed on arrival, and a tween
	# bound to it would die with it and leave the trail on screen.
	var tween := trail.create_tween()
	tween.tween_method(func(t: float) -> void:
		var wobble := 0.0
		if school_ == "void":
			wobble = sin(t * TAU * 3.0) * 2.0
		elif school_ == "growth":
			wobble = sin(t * TAU * 2.0) * 3.0
		var p := from.lerp(to, t) + Vector2(0, -arc * sin(t * PI) + wobble)
		head.position = p
		var ahead := from.lerp(to, minf(1.0, t + 0.02)) + Vector2(0, -arc * sin(minf(1.0, t + 0.02) * PI))
		head.rotation = (ahead - p).angle()
		points.append(p)
		if points.size() > 7:
			points.pop_front()
		trail.points = PackedVector2Array(points)
	, 0.0, 1.0, maxf(0.06, flight)).set_trans(Tween.TRANS_SINE if school_ == "fire" else Tween.TRANS_LINEAR)
	tween.tween_callback(head.queue_free)
	tween.tween_property(trail, "modulate:a", 0.0, 0.06)
	tween.tween_callback(trail.queue_free)


static func sigil(parent: Node, at: Vector2, duration: float) -> void:
	## Hex: a six-point sigil closes and turns around the target's feet.
	var tint := colour("hex")
	var ring := Line2D.new()
	var points := PackedVector2Array()
	for i in 7:
		points.append(Vector2(cos(TAU * i / 6.0), sin(TAU * i / 6.0) * 0.42) * 14.0)
	for i in 3:
		points.append(Vector2(cos(TAU * (i * 2) / 6.0), sin(TAU * (i * 2) / 6.0) * 0.42) * 14.0)
	ring.points = points
	ring.width = 1.2
	ring.default_color = Color(tint, 0.0)
	ring.position = at
	ring.scale = Vector2(1.8, 1.8)
	ring.z_index = 140
	_additive(ring)
	parent.add_child(ring)
	var tween := ring.create_tween()
	tween.tween_property(ring, "default_color:a", 0.95, duration * 0.4)
	tween.parallel().tween_property(ring, "scale", Vector2.ONE, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(ring, "rotation", PI / 3.0, duration)
	tween.tween_property(ring, "default_color:a", 0.0, 0.22)
	tween.tween_callback(ring.queue_free)


static func ward(parent: Node, feet: Vector2, duration: float) -> void:
	## Protection: a hexagonal ward rises from the caster's feet to the chest.
	var tint := colour("ward")
	for layer in 2:
		var hexagon := Line2D.new()
		var points := PackedVector2Array()
		for i in 7:
			points.append(Vector2(cos(TAU * i / 6.0), sin(TAU * i / 6.0) * 0.4) * 13.0)
		hexagon.points = points
		hexagon.width = 1.3
		hexagon.default_color = Color(tint, 0.0)
		hexagon.position = feet
		hexagon.z_index = 141
		_additive(hexagon)
		parent.add_child(hexagon)
		var tween := hexagon.create_tween()
		tween.tween_interval(layer * duration * 0.25)
		tween.tween_property(hexagon, "default_color:a", 0.9, 0.06)
		tween.tween_property(hexagon, "position", feet + Vector2(0, -22.0 - layer * 6.0), duration).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(hexagon, "default_color:a", 0.0, duration).set_ease(Tween.EASE_IN)
		tween.tween_callback(hexagon.queue_free)


static func threat_marker(parent: Node, feet: Vector2, tint: Color, z: int) -> Node2D:
	## A telegraphed attack's target: a pulsing reticle under the feet that
	## stays until the blow lands or the threat is broken.
	var marker := Node2D.new()
	marker.position = feet
	marker.z_index = z
	parent.add_child(marker)
	for i in 2:
		var ring := Line2D.new()
		var points := PackedVector2Array()
		for k in 25:
			points.append(Vector2(cos(TAU * k / 24.0), sin(TAU * k / 24.0) * 0.38) * (15.0 - i * 5.0))
		ring.points = points
		ring.width = 1.1 if i == 0 else 0.8
		ring.default_color = Color(tint, 0.85 if i == 0 else 0.6)
		marker.add_child(ring)
	for k in 4:
		var tick := Line2D.new()
		var dir := Vector2(cos(TAU * k / 4.0 + PI / 4.0), sin(TAU * k / 4.0 + PI / 4.0) * 0.38)
		tick.points = PackedVector2Array([dir * 15.0, dir * 19.0])
		tick.width = 1.2
		tick.default_color = Color(tint, 0.9)
		marker.add_child(tick)
	var pulse := marker.create_tween().set_loops()
	pulse.tween_property(marker, "scale", Vector2(1.12, 1.12), 0.45).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(marker, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
	return marker


static func lightning(parent: Node, at: Vector2, feet: Vector2) -> void:
	## Black Lightning: a jagged dark bolt from above the frame onto the
	## target, a white core, a brief floor flash. Bounded: three nodes.
	var points := PackedVector2Array()
	var top := Vector2(at.x + randf_range(-10.0, 10.0), -12.0)
	var steps := 7
	for i in steps + 1:
		var t := float(i) / float(steps)
		var p := top.lerp(at, t)
		if i > 0 and i < steps:
			p.x += randf_range(-6.0, 6.0)
		points.append(p)
	for layer in 2:
		var bolt := Line2D.new()
		bolt.points = points
		bolt.width = 4.0 if layer == 0 else 1.4
		bolt.default_color = Color(VOID, 0.9) if layer == 0 else Color(1, 1, 1, 0.95)
		bolt.z_index = 149 + layer
		_additive(bolt)
		parent.add_child(bolt)
		var tween := bolt.create_tween()
		tween.tween_interval(0.06)
		tween.tween_property(bolt, "modulate:a", 0.0, 0.22)
		tween.tween_callback(bolt.queue_free)
	var flash := _glow(parent, feet + Vector2(0, -2), VOID.lightened(0.2), 14.0, 139)
	var fade := flash.create_tween()
	fade.tween_property(flash, "modulate:a", 0.0, 0.3)
	fade.tween_callback(flash.queue_free)


static func burst(parent: Node, at: Vector2, tint: Color) -> void:
	## Awaken: a ring of motes thrown outward from the bearer. Bounded by budget().
	var count := budget() + 4
	for i in count:
		var angle := TAU * float(i) / float(count)
		var mote := _mote(parent, at, Color(tint, 0.95), 1.8, 150)
		var tween := mote.create_tween()
		tween.tween_property(mote, "position", at + Vector2(cos(angle), sin(angle) * 0.6) * 30.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.parallel().tween_property(mote, "color:a", 0.0, 0.42)
		tween.tween_callback(mote.queue_free)

