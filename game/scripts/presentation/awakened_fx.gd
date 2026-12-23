extends Node2D
## Staging for awakened moves that act across the field: a beam that reaches
## its target, a chain that catches, a sun that falls, embers raining down, a
## collapsing void, roots running along the ground, a single glint of steel.
## Each is drawn in code on the stage, timed so it lands on the contact frame,
## and frees itself. Presentation only.

const Z := 149
const AFTER := 0.34            # how long an effect lives past the contact

var kind := ""
var from := Vector2.ZERO
var to := Vector2.ZERO
var tint := Color.WHITE
var contact := 0.4
var _t := 0.0                  # seconds since the cast
var _seeds := PackedFloat32Array()


static func stage(parent: Node2D, kind_: String, from_: Vector2, to_: Vector2, tint_: Color, contact_: float) -> void:
	var fx := new()
	fx.kind = kind_
	fx.from = from_
	fx.to = to_
	fx.tint = tint_
	fx.contact = maxf(contact_, 0.05)
	fx.z_index = 1 if kind_ == "roots" else Z
	for i in 16:
		fx._seeds.append(randf())
	# Light adds up only for what is light: the rest keeps its Crest colour
	# over pale ground.
	if GraphicsSettings.lighting() and (kind_ in ["sun", "rain", "glint"] or (kind_ == "beam" and tint_.r > tint_.b + 0.2)):
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		fx.material = material
	parent.add_child(fx)
	var run := fx.create_tween()
	run.tween_method(fx._advance, 0.0, fx.contact + AFTER, fx.contact + AFTER)
	run.tween_callback(fx.queue_free)


func _advance(value: float) -> void:
	_t = value
	queue_redraw()


func _before() -> float:
	return clampf(_t / contact, 0.0, 1.0)


func _after() -> float:
	return clampf((_t - contact) / AFTER, 0.0, 1.0)


func _draw() -> void:
	match kind:
		"beam": _beam()
		"chain": _chain()
		"vine": _vine()
		"sun": _sun()
		"rain": _rain()
		"well": _well()
		"roots": _roots()
		"glint": _glint()


func _soft(at: Vector2, radius: float, colour: Color) -> void:
	for step in 4:
		draw_circle(at, radius * (1.0 - step * 0.2), Color(colour, colour.a * 0.24), true, -1.0, true)


func _beam() -> void:
	# A thread of aim, then the whole line at once, thinning as it dies.
	var facing := signf(to.x - from.x)
	var end := to + Vector2(facing * 7.0, 0)
	if _t < contact:
		var aim := smoothstep(0.55, 1.0, _before())
		if aim > 0.0:
			draw_line(from, from.lerp(end, aim), Color(tint, 0.45 * aim), 0.7, true)
			_soft(from, 5.0 * aim, Color(tint, 0.9))
		return
	var fade := 1.0 - _after()
	var width := 8.5 * fade * fade + 0.6
	draw_line(from, end, Color(tint, 0.30 * fade), width * 2.0, true)
	draw_line(from, end, Color(tint.lightened(0.2), 0.75 * fade), width, true)
	draw_line(from, end, Color(1, 1, 1, fade), width * 0.4, true)
	for i in 6:
		var along := fposmod(_seeds[i] + _t * 3.2, 1.0)
		var point := from.lerp(end, along) + Vector2(0, (_seeds[i + 6] - 0.5) * 11.0)
		draw_line(point, point + Vector2(facing * 7.0, 0), Color(tint.lightened(0.5), 0.8 * fade), 0.7, true)
	_soft(from, 6.0 * fade, Color(tint.lightened(0.3), fade))
	_soft(to, 13.0 * fade + 3.0, Color(tint.lightened(0.2), fade))


func _chain() -> void:
	# Thrown in the last third, bites on contact, then hauls taut and breaks.
	var reach := smoothstep(0.62, 1.0, _before())
	if reach <= 0.0:
		return
	var fade := 1.0 - _after()
	var slack := (1.0 - reach) * 14.0 if _t < contact else sin(_after() * 26.0) * 2.2 * fade
	var tip := from.lerp(to, reach)
	var links := int(from.distance_to(to) / 6.5)
	var shown := int(links * reach)
	for i in shown:
		var a := float(i) / links
		var b := float(i + 1) / links
		var p := from.lerp(to, a) + Vector2(0, sin(a * PI) * slack - sin(a * 9.0) * slack * 0.3)
		var q := from.lerp(to, b) + Vector2(0, sin(b * PI) * slack - sin(b * 9.0) * slack * 0.3)
		if _after() > 0.45:
			var fall := (_after() - 0.45) * 22.0 * (0.4 + _seeds[i % 16])
			p.y += fall
			q.y += fall
		var middle := (p + q) * 0.5
		var along := (q - p).normalized()
		var across := along.orthogonal()
		var half := 2.0 if i % 2 == 0 else 0.7
		var ring := PackedVector2Array()
		for k in 11:
			var angle := TAU * k / 10.0
			ring.append(middle + along * cos(angle) * 4.1 + across * sin(angle) * half)
		draw_polyline(ring, Color(tint, 0.55 * fade), 2.0, true)
		draw_polyline(ring, Color(tint.lightened(0.6), fade), 0.8, true)
	_soft(tip, 5.0 if _t < contact else 9.0 * fade, Color(tint.lightened(0.3), fade))


func _vine() -> void:
	# A whip: it unrolls from the hand, cracks on the contact, and drops slack.
	var reach := smoothstep(0.5, 1.0, _before())
	if reach <= 0.0:
		return
	var fade := 1.0 - smoothstep(0.35, 1.0, _after())
	var curl := (1.0 - reach) * 34.0 + _after() * 12.0
	var points := PackedVector2Array()
	for i in 25:
		var along := float(i) / 24.0
		var p := from.lerp(to, along * reach)
		p.y += -sin(along * PI) * curl * (1.0 if _t < contact else -0.6) + sin(along * 15.0 - _t * 30.0) * 1.5 * (1.0 - _after())
		points.append(p)
	draw_polyline(points, Color(tint.darkened(0.45), fade), 3.4, true)
	draw_polyline(points, Color(tint, fade), 1.9, true)
	draw_polyline(points, Color(tint.lightened(0.6), 0.8 * fade), 0.6, true)
	for i in range(2, 24, 3):
		var out := (points[i + 1] - points[i - 1]).normalized().orthogonal() * (3.6 if i % 2 == 0 else -3.6)
		draw_line(points[i], points[i] + out, Color(tint.lightened(0.2), fade), 1.0, true)
	if _t >= contact:
		for i in 7:
			var fly := Vector2.from_angle(TAU * _seeds[i]) * (5.0 + 16.0 * _after())
			draw_line(to + fly * 0.6, to + fly, Color(tint.lightened(0.5), fade), 1.2, true)


func _sun() -> void:
	# It kindles high over the target, hangs, and comes down on the contact.
	var high := to + Vector2(-signf(to.x - from.x) * 16.0, -78.0)
	var drop := smoothstep(0.78, 1.0, _before())
	var at := high.lerp(to, drop * drop)
	var radius := 3.0 + 9.5 * smoothstep(0.1, 0.75, _before())
	if _t < contact:
		if _before() < 0.1:
			return
		for i in 10:
			var angle := TAU * i / 10.0 + _t * 1.4
			var ray := radius * (1.45 + 0.25 * sin(_t * 17.0 + i))
			draw_line(at + Vector2.from_angle(angle) * radius, at + Vector2.from_angle(angle) * ray, Color(tint.lightened(0.2), 0.7), 0.9, true)
		if drop > 0.0:
			draw_line(high.lerp(at, 0.3), at, Color(tint, 0.35), radius * 1.1, true)
		_soft(at, radius * 1.8, Color(tint, 0.6))
		draw_circle(at, radius, Color(tint, 0.9), true, -1.0, true)
		draw_circle(at, radius * 0.68, Color(1.0, 0.95, 0.78, 0.95), true, -1.0, true)
		return
	var fade := 1.0 - _after()
	_soft(to, 34.0 * (0.5 + _after()), Color(tint, fade))
	draw_circle(to, 15.0 * fade, Color(1.0, 0.95, 0.8, fade), true, -1.0, true)
	for i in 12:
		var angle := -PI * (i + 0.5) / 12.0
		var out := Vector2(cos(angle) * 1.2, sin(angle)) * (14.0 + 34.0 * sqrt(_after()) * (0.6 + _seeds[i % 16] * 0.6))
		draw_line(to + out * 0.72, to + out, Color(tint.lightened(0.35), fade), 1.1, true)


func _rain() -> void:
	# Embers slant in: the first few find their range, the rest arrive together.
	var lean := signf(to.x - from.x) * 30.0
	for i in 12:
		var lands := contact * (0.72 + 0.28 * float(i) / 7.0) if i < 7 else contact + 0.03 * (i - 6)
		var phase := (_t - (lands - 0.20)) / 0.20
		var foot := to + Vector2((_seeds[i] - 0.5) * 40.0, 10.0 + (_seeds[15 - i] - 0.5) * 12.0)
		var sky := foot + Vector2(-lean, -96.0)
		if phase > 0.0 and phase < 1.0:
			var head := sky.lerp(foot, phase)
			var tail := sky.lerp(foot, maxf(0.0, phase - 0.28))
			draw_line(tail, head, Color(tint, 0.5), 2.6, true)
			draw_line(tail.lerp(head, 0.45), head, Color(tint.lightened(0.55), 0.95), 1.2, true)
			_soft(head, 3.4, Color(tint.lightened(0.3), 1.0))
		elif phase >= 1.0 and phase < 2.0:
			var fade := 2.0 - phase
			_soft(foot, 4.0 + 5.0 * (1.0 - fade), Color(tint, fade))
			for k in 3:
				var out := Vector2.from_angle(-PI * (0.2 + 0.3 * k)) * (4.0 + 7.0 * (1.0 - fade))
				draw_line(foot + out * 0.5, foot + out, Color(tint.lightened(0.4), fade), 0.8, true)


func _well() -> void:
	# Drawn dark on purpose: everything leans in, then it closes.
	var grow := smoothstep(0.45, 1.0, _before())
	var radius := 17.0 * grow
	if _t >= contact:
		radius = 17.0 * (1.0 - smoothstep(0.12, 0.62, _after()))
	if radius <= 0.2:
		return
	for i in 14:
		var pull := fposmod(_t * 2.4 + _seeds[i], 1.0)
		var angle := TAU * i / 14.0 + pull * 1.1
		var outer := radius + 22.0 * (1.0 - pull) * grow
		var a := to + Vector2(cos(angle), sin(angle) * 0.82) * outer
		var b := to + Vector2(cos(angle + 0.24), sin(angle + 0.24) * 0.82) * maxf(radius, outer - 6.0)
		draw_line(a, b, Color(tint.lightened(0.35), pull * 0.85), 0.9, true)
	draw_circle(to, radius * 1.22, Color(tint, 0.30), true, -1.0, true)
	draw_circle(to, radius * 1.08, Color(tint.lightened(0.25), 0.85), true, -1.0, true)
	draw_circle(to, radius, Color(0.03, 0.0, 0.07, 0.97), true, -1.0, true)
	draw_arc(to, radius * 0.82, _t * 9.0, _t * 9.0 + PI * 1.2, 24, Color(tint, 0.5), 0.8, true)
	if _t >= contact:
		var ring := 10.0 + 38.0 * _after()
		draw_arc(to, ring, 0, TAU, 44, Color(tint.lightened(0.4), 1.0 - _after()), 1.4, true)


func _roots() -> void:
	# A line of thorns runs along the ground and breaks out under the target.
	var reach := smoothstep(0.35, 1.0, _before())
	var fade := 1.0 - smoothstep(0.5, 1.0, _after())
	var count := 11
	for i in count:
		var along := float(i + 1) / count
		if along > reach:
			break
		var last := i >= count - 3
		var foot := from.lerp(to, along) + Vector2((_seeds[i] - 0.5) * 5.0, (_seeds[i + 4] - 0.5) * 5.0)
		var rise := smoothstep(0.0, 0.14, reach - along + 0.02) if not last else 1.0
		var height := (6.0 + _seeds[i] * 5.0 if not last else 24.0 + _seeds[i] * 12.0) * rise
		var lean := (_seeds[i + 2] - 0.35) * height * 0.55
		var tip := foot + Vector2(lean, -height)
		var half := 1.6 if not last else 3.0
		draw_colored_polygon(PackedVector2Array([foot + Vector2(-half, 0), tip, foot + Vector2(half, 0)]), Color(tint.darkened(0.35), fade))
		draw_line(foot + Vector2(-half * 0.4, 0), tip, Color(tint.lightened(0.35), fade), 0.8, true)
		draw_arc(foot, 3.0 + half, PI, TAU, 8, Color(tint, 0.5 * fade), 0.8, true)


func _glint() -> void:
	# One line of light, a beat of nothing, then it opens.
	if _t < contact:
		return
	var open := _after()
	var facing := signf(to.x - from.x)
	var half := Vector2(46.0 * facing, -15.0) * minf(1.0, 0.25 + open * 6.0)
	var fade := 1.0 - open
	var width := 3.4 * fade * fade + 0.4
	draw_colored_polygon(PackedVector2Array([to - half, to + Vector2(0, -width), to + half, to + Vector2(0, width)]), Color(tint, 0.85 * fade))
	draw_line(to - half * 0.9, to + half * 0.9, Color(1, 1, 1, fade), maxf(0.5, width * 0.4), true)
	for i in 8:
		var angle := TAU * _seeds[i]
		var out := Vector2.from_angle(angle) * (5.0 + 20.0 * open * (0.5 + _seeds[i + 8]))
		var shard := Vector2.from_angle(angle + 0.7) * 2.4 * fade
		draw_colored_polygon(PackedVector2Array([to + out - shard, to + out + shard.orthogonal() * 0.4, to + out + shard]), Color(tint.lightened(0.45), fade))
