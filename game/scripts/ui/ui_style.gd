class_name UiStyle
extends RefCounted
## The game-wide interface vocabulary: panels, frames, type, bars, selection.
##
## Every player-facing screen draws its chrome through here so the title,
## exploration HUD, dialogue, party setup, battle HUD and results read as
## one designed system. The look is "obsidian and gilt": dark glass with
## cut corners, lit from above, thin gold edges that fade away, a
## sans-serif face (IBM Plex Sans, OFL) for values and body
## copy, and serif display faces (Cinzel, EB Garamond; OFL) for titles and
## commands. All are vector faces, crisp at every integer output scale.
##
## Accent roles carry meaning rather than being decoration:
##   command — gold, the player's own agency (menus, the acting unit)
##   target  — violet, what an action affects (target info, round review)
##   neutral — slate, passive framing that should recede
##
## Geometry is in 320x180 logical pixels. Hairlines are fractions of a
## logical pixel so they land on ~2 physical pixels at 720p/1080p.

const COMMAND := "command"
const TARGET := "target"
const NEUTRAL := "neutral"

const HAIR := 0.5
const CORNER_LENGTH := 4

# Body copy size. Plex Sans is a vector face, so the old bitmap-font
# floor of 8px no longer applies; 5px is 10 physical px at 640x360 and
# 20-30px at 720p-1080p. Nothing smaller than MIN_FONT_SIZE is allowed.
const FONT_SIZE := 5
const MIN_FONT_SIZE := 5
const LABEL_SIZE := 5
const TITLE_SIZE := 7

const REGULAR := "Regular"
const MEDIUM := "Medium"
const SEMIBOLD := "SemiBold"
const FONT_PATH := "res://assets/ui/fonts/IBMPlexSans-%s.ttf"
# Display faces (OFL, variable weight): Cinzel's inscriptional capitals for
# titles and place names, EB Garamond for command lists. They pass through
# the same `weight` argument as Plex so every draw helper can use them.
const DISPLAY := "Display"
const INTERFACE := "Interface"
const INTERFACE_FACE := "res://assets/ui/fonts/display/BarlowSemiCondensed-SemiBold.ttf"
const SERIF := "Serif"
const SERIF_BOLD := "SerifBold"
const DISPLAY_FACES := {
	DISPLAY: ["res://assets/ui/fonts/display/Cinzel.ttf", 600],
	SERIF: ["res://assets/ui/fonts/display/EBGaramond.ttf", 500],
	SERIF_BOLD: ["res://assets/ui/fonts/display/EBGaramond.ttf", 650],
}

# Surfaces: layered navy glass, lighter as it rises toward the player.
const OBSIDIAN := Color("0b1019")
const SLATE := Color("17212e")
const CRIMSON := Color("a93d49")
const CHAMFER := 3.0   # the cut corner every framed surface shares
const SURFACE_OUTER := Color(0.027, 0.039, 0.067, 0.94)
const SURFACE_INNER := Color(0.043, 0.063, 0.098, 0.92)
const SURFACE_RAISED := Color(0.086, 0.106, 0.157, 0.95)
const SURFACE_LINE := Color("3b4459")
const GOLD := Color("c8a66b")
const GOLD_BRIGHT := Color("f3dca4")
const GOLD_DIM := Color("7d6a44")
const TEXT := Color("e8e5dd")
const TEXT_DIM := Color("9a9aa6")
const TEXT_FAINT := Color("646a7a")
const HP_FILL := Color("a93d49")
const HP_FILL_LIGHT := Color("e8707a")
const HP_LOW := Color("e0943a")
const RS_FILL := Color("6f53c9")
const RS_FILL_LIGHT := Color("9c84ec")

static var _fonts: Dictionary = {}


static func accent_color(role: String) -> Color:
	match role:
		COMMAND:
			return GOLD
		TARGET:
			return PlaceholderPalette.SPECTRAL_VIOLET
		_:
			return Color("59627a")


static func font(weight := REGULAR, spacing := 0) -> Font:
	## Plex Sans in a weight. `spacing` (whole font px) is only for Labels;
	## drawn text uses fractional tracking in draw_text instead.
	var key := "%s/%d" % [weight, spacing]
	if _fonts.has(key):
		return _fonts[key]
	var face: Array = DISPLAY_FACES.get(weight, [])
	var path: String = face[0] if not face.is_empty() else FONT_PATH % weight
	if weight == INTERFACE:
		path = INTERFACE_FACE
	var base: Font = load(path)
	if base == null:
		base = ThemeDB.fallback_font
	var result: Font = base
	if not face.is_empty():
		var weighted := FontVariation.new()
		weighted.base_font = base
		weighted.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): face[1]}
		base = weighted
		result = weighted
	if spacing != 0:
		var variation := FontVariation.new()
		variation.base_font = base
		variation.spacing_glyph = spacing
		result = variation
	_fonts[key] = result
	return result


static func style_label(label: Label, size := FONT_SIZE, colour := TEXT, weight := REGULAR, spacing := 0) -> Label:
	label.add_theme_font_override("font", font(weight, spacing))
	label.add_theme_font_size_override("font_size", maxi(size, MIN_FONT_SIZE))
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func make_label(parent: Node, rect: Rect2, text := "", size := FONT_SIZE, colour := TEXT, weight := REGULAR, spacing := 0) -> Label:
	var label := Label.new()
	style_label(label, size, colour, weight, spacing)
	label.text = text
	parent.add_child(label)
	# Geometry after the theme overrides so the label keeps this box.
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	return label


static func draw_text(canvas: CanvasItem, at: Vector2, text: String, size := FONT_SIZE, colour := TEXT,
		width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, weight := REGULAR, tracking := 0.0) -> void:
	## `at` is the baseline start, matching CanvasItem.draw_string. Tracking
	## (extra space between letters, in logical px) may be fractional; spaced
	## capitals are drawn glyph by glyph so the spacing lands exactly.
	var face := font(weight)
	var px := maxi(size, MIN_FONT_SIZE)
	if tracking <= 0.0:
		canvas.draw_string(face, at, text, align, width, px, colour)
		return
	var total := text_width(text, px, weight, tracking)
	var x := at.x
	if width > 0.0:
		if total > width:
			while text.length() > 1 and text_width(text, px, weight, tracking) > width:
				text = text.left(text.length() - 1)
			total = text_width(text, px, weight, tracking)
		if align == HORIZONTAL_ALIGNMENT_RIGHT:
			x += width - total
		elif align == HORIZONTAL_ALIGNMENT_CENTER:
			x += (width - total) / 2.0
	for character in text:
		canvas.draw_string(face, Vector2(x, at.y), character, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)
		x += face.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + tracking


static func text_width(text: String, size := FONT_SIZE, weight := REGULAR, tracking := 0.0) -> float:
	var px := maxi(size, MIN_FONT_SIZE)
	var face := font(weight)
	if tracking <= 0.0:
		return face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# Tracked text is drawn glyph by glyph (no kerning), so measure it the
	# same way or wide serif capitals overrun the space they were fitted to.
	var total := 0.0
	for character in text:
		total += face.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return total + tracking * maxf(0.0, text.length() - 1)


static func draw_frame(canvas: CanvasItem, rect: Rect2, colour: Color, width := HAIR) -> void:
	## A hairline rectangle built from filled rects so it keeps its weight.
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, width)), colour)
	canvas.draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - width), Vector2(rect.size.x, width)), colour)
	canvas.draw_rect(Rect2(rect.position, Vector2(width, rect.size.y)), colour)
	canvas.draw_rect(Rect2(rect.position + Vector2(rect.size.x - width, 0), Vector2(width, rect.size.y)), colour)


static func chamfered(rect: Rect2, corner := CHAMFER) -> PackedVector2Array:
	## An eight-sided outline: the rectangle with its corners cut.
	var c := clampf(corner, 0.05, minf(rect.size.x, rect.size.y) / 2.0 - 0.05)
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([
		Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c),
		Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])


static func draw_gradient(canvas: CanvasItem, rect: Rect2, from: Color, to: Color, horizontal := false, corner := CHAMFER) -> void:
	## A cut-corner surface shaded from one colour to another.
	var points := chamfered(rect, corner)
	var colours := PackedColorArray()
	for p in points:
		var t := (p.x - rect.position.x) / rect.size.x if horizontal else (p.y - rect.position.y) / rect.size.y
		colours.append(from.lerp(to, t))
	canvas.draw_polygon(points, colours)


static func draw_edge(canvas: CanvasItem, rect: Rect2, from: Color, to: Color, horizontal := false, corner := CHAMFER, width := HAIR) -> void:
	## The hairline around a cut-corner surface, fading along one axis.
	var points := chamfered(rect.grow(-width / 2.0), corner)
	points.append(points[0])
	var colours := PackedColorArray()
	for p in points:
		var t := (p.x - rect.position.x) / rect.size.x if horizontal else (p.y - rect.position.y) / rect.size.y
		colours.append(from.lerp(to, clampf(t, 0.0, 1.0)))
	canvas.draw_polyline_colors(points, colours, width, true)


static func draw_panel(canvas: CanvasItem, rect: Rect2, role := NEUTRAL, ornate := true) -> void:
	## Obsidian glass, lit from above. The accent edge fades downward, so a
	## panel has a head and a foot; ornate panels add a gilt cap.
	var accent := accent_color(role)
	for i in 3:
		draw_gradient(canvas, Rect2(rect.position + Vector2(0, 0.8), rect.size).grow(1.6 - i * 0.6), Color(0, 0, 0, 0.07), Color(0, 0, 0, 0.16), false, CHAMFER + 1.0)
	draw_gradient(canvas, rect, Color(SLATE, 0.9), Color(OBSIDIAN, 0.94))
	draw_edge(canvas, rect, Color(accent, 0.8 if ornate else 0.42), Color(accent, 0.3 if ornate else 0.16))
	if ornate:
		var reach := minf(rect.size.x * 0.32, 46.0)
		var middle := rect.position.x + rect.size.x / 2.0
		draw_fade(canvas, Vector2(middle, rect.position.y + HAIR), reach, accent.lightened(0.25))
		draw_fade(canvas, Vector2(middle, rect.position.y + HAIR), -reach, accent.lightened(0.25))


static func draw_fade(canvas: CanvasItem, from: Vector2, length: float, colour: Color, width := HAIR) -> void:
	## A rule that starts solid and dissolves; a negative length runs left.
	var h := width / 2.0
	var clear := Color(colour, 0.0)
	canvas.draw_polygon(PackedVector2Array([from + Vector2(0, -h), from + Vector2(length, -h), from + Vector2(length, h), from + Vector2(0, h)]),
		PackedColorArray([colour, clear, clear, colour]))


static func draw_crest(canvas: CanvasItem, centre: Vector2, radius := 5.0, colour := GOLD) -> void:
	## The Crestbound mark: an upright blade held between two crescents.
	var place := func(points: Array, mirror := 1.0) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(centre + Vector2(p[0] * mirror, p[1]) * radius)
		return out
	canvas.draw_colored_polygon(place.call([[0.0, -1.0], [0.15, -0.3], [0.1, 0.5], [0.0, 0.95], [-0.1, 0.5], [-0.15, -0.3]]), colour)
	for side in [-1.0, 1.0]:
		canvas.draw_colored_polygon(place.call([[0.62, -0.78], [0.78, -0.2], [0.66, 0.25], [0.2, 0.68], [0.22, 0.44], [0.48, 0.1], [0.55, -0.25]], side), colour)
		canvas.draw_colored_polygon(place.call([[0.3, -0.46], [0.42, -0.12], [0.24, 0.22], [0.25, -0.1]], side), Color(colour, colour.a * 0.75))


static func draw_gem(canvas: CanvasItem, centre: Vector2, radius: float, colour: Color) -> void:
	## A cut Crest stone: lit facets around a bright spine, with a soft halo.
	for i in 7:
		canvas.draw_circle(centre, radius * (1.25 - i * 0.12), Color(colour, 0.028))
	var top := centre + Vector2(0.06, -1.0) * radius
	var foot := centre + Vector2(-0.04, 1.05) * radius
	var left := [centre + Vector2(-0.46, -0.5) * radius, centre + Vector2(-0.52, 0.3) * radius]
	var right := [centre + Vector2(0.5, -0.42) * radius, centre + Vector2(0.44, 0.38) * radius]
	var spine := [centre + Vector2(-0.08, -0.34) * radius, centre + Vector2(0.06, 0.42) * radius]
	var dark := colour.darkened(0.62)
	for facet in [
		[[top, left[0], spine[0]], colour.lightened(0.18)], [[top, spine[0], right[0]], colour.darkened(0.12)],
		[[left[0], left[1], spine[1], spine[0]], colour.darkened(0.3)], [[spine[0], spine[1], right[1], right[0]], colour.darkened(0.45)],
		[[left[1], foot, spine[1]], dark], [[spine[1], foot, right[1]], colour.darkened(0.52)],
	]:
		canvas.draw_colored_polygon(PackedVector2Array(facet[0]), facet[1])
	var lit := Color(colour.lightened(0.62), 0.75)
	for line in [[top, spine[0]], [spine[0], spine[1]], [spine[1], foot], [spine[0], left[0]], [spine[0], right[0]], [spine[1], left[1]], [spine[1], right[1]]]:
		canvas.draw_line(line[0], line[1], lit, HAIR * 0.7, true)
	canvas.draw_polyline(PackedVector2Array([top, right[0], right[1], foot, left[1], left[0], top]), Color(colour.lightened(0.35), 0.9), HAIR, true)
	for shard in [[Vector2(-0.95, -0.35), 0.13], [Vector2(0.92, 0.1), 0.17], [Vector2(-0.8, 0.72), 0.1], [Vector2(0.72, -0.85), 0.09]]:
		var at: Vector2 = centre + shard[0] * radius
		var r: float = shard[1] * radius
		canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.5, 0), at + Vector2(0, r), at + Vector2(-r * 0.5, 0)]), Color(colour, 0.75))


static func draw_heading(canvas: CanvasItem, at: Vector2, text: String, width: float, size := 7) -> void:
	## A page title: the crest mark, spaced capitals and a dissolving rule.
	draw_crest(canvas, at + Vector2(3.5, -2.4), 4.4, GOLD)
	draw_text(canvas, at + Vector2(11, 0), text.to_upper(), size, GOLD_BRIGHT, width - 11, HORIZONTAL_ALIGNMENT_LEFT, DISPLAY, 1.2)
	draw_fade(canvas, at + Vector2(0, 4.0), width, Color(GOLD, 0.7))


static func draw_slider(canvas: CanvasItem, rect: Rect2, ratio: float, focused := false) -> void:
	## A setting's level: a thin gilt track with a diamond handle.
	var y := rect.position.y + rect.size.y / 2.0
	var knob := Vector2(rect.position.x + rect.size.x * clampf(ratio, 0.0, 1.0), y)
	canvas.draw_rect(Rect2(rect.position.x, y - 0.5, rect.size.x, 1.0), Color(1, 1, 1, 0.12))
	var fill := Rect2(rect.position.x, y - 0.7, knob.x - rect.position.x, 1.4)
	if fill.size.x > 0.2:
		canvas.draw_polygon(PackedVector2Array([fill.position, Vector2(fill.end.x, fill.position.y), fill.end, Vector2(fill.position.x, fill.end.y)]),
			PackedColorArray([GOLD_DIM, GOLD, GOLD, GOLD_DIM]))
	var r := 2.9 if focused else 2.3
	for ring in [[r, GOLD_BRIGHT if focused else GOLD], [r - 1.0, OBSIDIAN]]:
		canvas.draw_colored_polygon(PackedVector2Array([knob + Vector2(0, -ring[0]), knob + Vector2(ring[0], 0), knob + Vector2(0, ring[0]), knob + Vector2(-ring[0], 0)]), ring[1])


static func draw_button(canvas: CanvasItem, rect: Rect2, focused: bool) -> void:
	## A pressable plate; the focused one is lit gold.
	if focused:
		draw_selection_band(canvas, rect)
		return
	draw_gradient(canvas, rect, Color(SLATE, 0.75), Color(OBSIDIAN, 0.75), false, 2.0)
	draw_edge(canvas, rect, Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.08), false, 2.0)


static func draw_tag(canvas: CanvasItem, at: Vector2, text: String, colour: Color, align_right := false) -> float:
	## A small outlined label (FRONT, BACK). `at` is its left (or right)
	## edge on the text baseline; returns the width used.
	var width := text_width(text, 5, MEDIUM) + 6.0
	var rect := Rect2(at.x - (width if align_right else 0.0), at.y - 5.6, width, 7.4)
	draw_gradient(canvas, rect, Color(colour, 0.2), Color(colour, 0.08), false, 1.4)
	draw_edge(canvas, rect, Color(colour, 0.8), Color(colour, 0.45), false, 1.4)
	draw_text(canvas, Vector2(rect.position.x + 3.0, at.y), text, 5, colour.lightened(0.25), -1, HORIZONTAL_ALIGNMENT_LEFT, MEDIUM)
	return width


static func draw_corner_marks(canvas: CanvasItem, rect: Rect2, colour: Color) -> void:
	## Short brackets at each corner, drawn just inside the frame.
	var length := float(CORNER_LENGTH)
	var w := HAIR * 2.0
	for corner in [
		[rect.position, Vector2(1, 1)],
		[Vector2(rect.end.x, rect.position.y), Vector2(-1, 1)],
		[Vector2(rect.position.x, rect.end.y), Vector2(1, -1)],
		[rect.end, Vector2(-1, -1)],
	]:
		var p: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		canvas.draw_rect(Rect2(Vector2(minf(p.x, p.x + d.x * length), p.y if d.y > 0 else p.y - w), Vector2(length, w)), colour)
		canvas.draw_rect(Rect2(Vector2(p.x if d.x > 0 else p.x - w, minf(p.y, p.y + d.y * length)), Vector2(w, length)), colour)


static func draw_ornament(canvas: CanvasItem, centre: Vector2, radius := 2.5, colour := GOLD) -> void:
	## The star-cross flourish: a small diamond with fine spokes.
	var r := radius
	canvas.draw_colored_polygon(PackedVector2Array([
		centre + Vector2(0, -r * 0.55), centre + Vector2(r * 0.55, 0),
		centre + Vector2(0, r * 0.55), centre + Vector2(-r * 0.55, 0)]), colour)
	canvas.draw_rect(Rect2(centre + Vector2(-r, -HAIR / 2), Vector2(r * 2, HAIR)), colour)
	canvas.draw_rect(Rect2(centre + Vector2(-HAIR / 2, -r), Vector2(HAIR, r * 2)), colour)


static func draw_divider(canvas: CanvasItem, from: Vector2, width: float, colour: Color, diamond := true) -> void:
	## A hairline rule, optionally pinched by a small diamond at centre.
	canvas.draw_rect(Rect2(from - Vector2(0, HAIR / 2), Vector2(width, HAIR)), Color(colour, 0.55))
	if diamond:
		draw_ornament(canvas, from + Vector2(width * 0.5, 0.0), 1.6, colour)


static func draw_header_underline(canvas: CanvasItem, rect: Rect2, role := COMMAND) -> void:
	## The accent rule beneath a screen or panel title.
	canvas.draw_rect(Rect2(Vector2(rect.position.x, rect.end.y - HAIR), Vector2(rect.size.x, HAIR)), accent_color(role))


static func draw_glow_frame(canvas: CanvasItem, rect: Rect2, colour: Color, reach := 3.0, strength := 0.35) -> void:
	## Soft light around a frame: concentric hairline frames fading outward,
	## so lit HUD elements read as gilded glass rather than flat boxes.
	var steps := maxi(2, int(reach / HAIR))
	for i in steps:
		var t := float(i + 1) / float(steps)
		draw_frame(canvas, rect.grow(i * HAIR + HAIR), Color(colour, strength * (1.0 - t) * (1.0 - t)), HAIR)


static func draw_gilded_band(canvas: CanvasItem, rect: Rect2, colour := GOLD_BRIGHT) -> void:
	## The focused command row: a warm vertical gradient, a bright double
	## frame, a light sweep along the top edge and an outer glow.
	var steps := 8
	for i in steps:
		var t := float(i) / float(steps - 1)
		canvas.draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * i / steps), Vector2(rect.size.x, rect.size.y / steps + 0.05)),
			Color(colour.darkened(0.55), lerpf(0.42, 0.16, t)))
	canvas.draw_rect(Rect2(rect.position + Vector2(1, 0.6), Vector2(rect.size.x - 2, 0.6)), Color(1, 0.95, 0.8, 0.22))
	draw_glow_frame(canvas, rect, colour, 2.5, 0.45)
	draw_frame(canvas, rect, colour)
	draw_frame(canvas, rect.grow(-1.0), Color(colour, 0.25))
	draw_pointer(canvas, Vector2(rect.position.x - 1.2, rect.position.y + rect.size.y / 2.0), colour)


static func draw_key_cap(canvas: CanvasItem, at: Vector2, key: String, label: String, colour := TEXT_DIM) -> float:
	## A button prompt: a rounded key cap with its letter, then the action in
	## the interface face (functional text is never ornate). `at` is the cap's left/vertical centre; returns the width used.
	var cap := Rect2(at + Vector2(0, -3.2), Vector2(6.4, 6.4))
	canvas.draw_circle(cap.get_center(), 3.2, Color(0.92, 0.9, 0.84, 0.92))
	draw_text(canvas, Vector2(cap.position.x + 1.7, at.y + 1.8), key, 5, Color(0.05, 0.06, 0.09), -1, HORIZONTAL_ALIGNMENT_LEFT, SEMIBOLD)
	draw_text(canvas, Vector2(cap.end.x + 2.5, at.y + 2.0), label, 6, colour, -1, HORIZONTAL_ALIGNMENT_LEFT, INTERFACE)
	return cap.size.x + 2.5 + text_width(label, 6, INTERFACE) + 7.0


static func draw_selection_band(canvas: CanvasItem, rect: Rect2, role := COMMAND) -> void:
	## Focus, everywhere: a surface lit from the left edge, a gilt outline
	## that fades with it and a small diamond where the eye should land.
	var accent := accent_color(role)
	var corner := minf(2.0, rect.size.y * 0.3)
	draw_gradient(canvas, rect, Color(accent, 0.36), Color(accent, 0.05), true, corner)
	draw_edge(canvas, rect, accent.lightened(0.3), Color(accent, 0.28), true, corner)
	var r := 1.7
	var at := Vector2(rect.position.x + HAIR / 2.0, rect.position.y + rect.size.y / 2.0)
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), accent.lightened(0.45))


static func draw_pointer(canvas: CanvasItem, tip: Vector2, colour := GOLD_BRIGHT, size := 2.4) -> void:
	## Right-pointing triangle whose tip sits at `tip`.
	canvas.draw_colored_polygon(PackedVector2Array([
		tip, tip + Vector2(-size, -size * 0.8), tip + Vector2(-size, size * 0.8)]), colour)


static func draw_bar(canvas: CanvasItem, rect: Rect2, ratio: float, fill: Color, fill_light: Color, trail := 0.0) -> void:
	## A gauge that brightens toward its tip. `trail` marks where the value
	## was a moment ago, so a hit shows how much it took.
	canvas.draw_rect(rect, Color(0.0, 0.01, 0.03, 0.62))
	canvas.draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - 0.25), Vector2(rect.size.x, 0.25)), Color(1, 1, 1, 0.14))
	var width := rect.size.x * clampf(ratio, 0.0, 1.0)
	if trail > ratio:
		canvas.draw_rect(Rect2(rect.position + Vector2(width, 0), Vector2(rect.size.x * clampf(trail, 0.0, 1.0) - width, rect.size.y)), Color(1.0, 0.93, 0.8, 0.75))
	if width <= 0.0:
		return
	var a := rect.position
	var b := a + Vector2(width, rect.size.y)
	canvas.draw_polygon(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), PackedColorArray([fill, fill_light, fill_light, fill]))
	canvas.draw_rect(Rect2(a, Vector2(width, rect.size.y * 0.3)), Color(1, 1, 1, 0.16))
	canvas.draw_rect(Rect2(b.x - minf(0.6, width), a.y, minf(0.6, width), rect.size.y), Color(1, 1, 1, 0.55))


static func draw_portrait_frame(canvas: CanvasItem, rect: Rect2, active := false) -> void:
	## Recessed well behind a portrait; gilt for the acting unit.
	canvas.draw_rect(rect, Color(0.02, 0.025, 0.04, 1.0))
	draw_frame(canvas, rect, (GOLD if active else Color("3a4458")))


static func draw_vignette_band(canvas: CanvasItem, rect: Rect2, top_alpha: float, bottom_alpha: float, steps := 12) -> void:
	## Vertical gradient of the outer surface colour, used to fade the
	## battlefield into the HUD and the title bar into the sky.
	var h := rect.size.y / float(steps)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		canvas.draw_rect(Rect2(rect.position + Vector2(0, i * h), Vector2(rect.size.x, h + 0.05)),
			Color(0.02, 0.03, 0.05, lerpf(top_alpha, bottom_alpha, t)))


static func draw_glyph(canvas: CanvasItem, glyph: String, centre: Vector2, radius := 2.4, colour := GOLD) -> void:
	## Line-art command glyphs drawn as vectors, so they stay crisp at HD
	## (the 7px icon atlas is kept for legacy callers).
	var r := radius
	var w := HAIR * 1.2
	match glyph:
		"slot_basic", "attack":
			# Sword: blade on the diagonal, crossguard, pommel.
			canvas.draw_line(centre + Vector2(-r * 0.8, r * 0.8), centre + Vector2(r, -r), colour, w)
			canvas.draw_line(centre + Vector2(-r * 0.75, r * 0.05), centre + Vector2(-r * 0.05, r * 0.75), colour, w)
			canvas.draw_circle(centre + Vector2(-r * 0.95, r * 0.95), w * 0.9, colour)
		"slot_signature", "skill":
			# Star-burst: eight spokes around a bright core.
			for i in 8:
				var a := TAU * i / 8.0
				var reach := r if i % 2 == 0 else r * 0.55
				canvas.draw_line(centre + Vector2.from_angle(a) * r * 0.25, centre + Vector2.from_angle(a) * reach, colour, w)
			canvas.draw_circle(centre, r * 0.2, colour)
		"slot_gambit":
			# Diamond with a notch: a risky, double-edged play.
			var d := PackedVector2Array([centre + Vector2(0, -r), centre + Vector2(r, 0), centre + Vector2(0, r), centre + Vector2(-r, 0), centre + Vector2(0, -r)])
			canvas.draw_polyline(d, colour, w)
			canvas.draw_line(centre + Vector2(-r * 0.45, 0), centre + Vector2(r * 0.45, 0), colour, w)
		"slot_brace", "brace":
			# Heater shield.
			var s := PackedVector2Array([
				centre + Vector2(-r * 0.85, -r * 0.85), centre + Vector2(r * 0.85, -r * 0.85),
				centre + Vector2(r * 0.8, r * 0.1), centre + Vector2(0, r), centre + Vector2(-r * 0.8, r * 0.1),
				centre + Vector2(-r * 0.85, -r * 0.85)])
			canvas.draw_polyline(s, colour, w)
			canvas.draw_line(centre + Vector2(0, -r * 0.6), centre + Vector2(0, r * 0.6), colour, w * 0.8)
		"health":
			canvas.draw_polyline(PackedVector2Array([
				centre + Vector2(0, r), centre + Vector2(-r, 0), centre + Vector2(-r, -r * 0.6),
				centre + Vector2(-r * 0.45, -r), centre + Vector2(0, -r * 0.45), centre + Vector2(r * 0.45, -r),
				centre + Vector2(r, -r * 0.6), centre + Vector2(r, 0), centre + Vector2(0, r)
			]), colour, w)
		"retry":
			# A turning arrow.
			canvas.draw_arc(centre, r * 0.8, -0.9, PI * 1.35, 16, colour, w, true)
			var tip := centre + Vector2.from_angle(-0.9) * r * 0.8
			canvas.draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.55, -r * 0.1), tip + Vector2(r * 0.35, -r * 0.5), tip + Vector2(r * 0.25, r * 0.45)]), colour)
		"home":
			canvas.draw_polyline(PackedVector2Array([centre + Vector2(-r, 0), centre + Vector2(0, -r), centre + Vector2(r, 0)]), colour, w, true)
			canvas.draw_polyline(PackedVector2Array([centre + Vector2(-r * 0.68, -r * 0.1), centre + Vector2(-r * 0.68, r * 0.85),
				centre + Vector2(r * 0.68, r * 0.85), centre + Vector2(r * 0.68, -r * 0.1)]), colour, w, true)
		"coin":
			canvas.draw_circle(centre, r, Color(colour, 0.28))
			canvas.draw_arc(centre, r, 0.0, TAU, 20, colour, w, true)
			draw_crest(canvas, centre, r * 0.6, colour)
		"speed":
			canvas.draw_polyline(PackedVector2Array([
				centre + Vector2(r * 0.3, -r), centre + Vector2(-r * 0.8, 0.2),
				centre + Vector2(r * 0.65, 0.2), centre + Vector2(-r * 0.3, r)
			]), colour, w)
		"accuracy":
			# Crosshair: a ring with four ticks.
			canvas.draw_arc(centre, r * 0.72, 0.0, TAU, 14, colour, w)
			for i in 4:
				var d := Vector2.from_angle(TAU * i / 4.0)
				canvas.draw_line(centre + d * r * 0.35, centre + d * r * 1.05, colour, w)
		"item":
			# Flask: a narrow neck over a round body.
			canvas.draw_arc(centre + Vector2(0, r * 0.3), r * 0.62, 0.0, TAU, 12, colour, w)
			canvas.draw_line(centre + Vector2(-r * 0.22, -r * 0.3), centre + Vector2(-r * 0.22, -r), colour, w)
			canvas.draw_line(centre + Vector2(r * 0.22, -r * 0.3), centre + Vector2(r * 0.22, -r), colour, w)
			canvas.draw_line(centre + Vector2(-r * 0.4, -r), centre + Vector2(r * 0.4, -r), colour, w)
		"awaken":
			# A flame rising from a crest diamond.
			canvas.draw_polyline(PackedVector2Array([
				centre + Vector2(0, -r), centre + Vector2(r * 0.55, -r * 0.05), centre + Vector2(r * 0.35, r * 0.6),
				centre + Vector2(0, r), centre + Vector2(-r * 0.35, r * 0.6), centre + Vector2(-r * 0.55, -r * 0.05),
				centre + Vector2(0, -r)]), colour, w)
			canvas.draw_line(centre + Vector2(0, r * 0.55), centre + Vector2(0, -r * 0.25), colour, w)
		"flee":
			# Running stride: two chevrons pointing away.
			for k in 2:
				var x := (float(k) - 0.5) * r * 0.9
				canvas.draw_polyline(PackedVector2Array([centre + Vector2(x - r * 0.35, -r * 0.7),
					centre + Vector2(x + r * 0.35, 0), centre + Vector2(x - r * 0.35, r * 0.7)]), colour, w)
		"spell":
			# Spell: a four-point spark with a small core.
			for i in 4:
				var d := Vector2.from_angle(TAU * i / 4.0)
				canvas.draw_line(centre + d * r * 0.2, centre + d * r, colour, w)
			canvas.draw_arc(centre, r * 0.4, 0.0, TAU, 10, colour, w)
		"back":
			canvas.draw_polyline(PackedVector2Array([centre + Vector2(r * 0.2, -r * 0.7), centre + Vector2(-r * 0.5, 0),
				centre + Vector2(r * 0.2, r * 0.7)]), colour, w)
			canvas.draw_line(centre + Vector2(-r * 0.5, 0), centre + Vector2(r * 0.9, 0), colour, w)
		"objective":
			# Crossed blades.
			canvas.draw_line(centre + Vector2(-r, r), centre + Vector2(r, -r), colour, w)
			canvas.draw_line(centre + Vector2(-r, -r), centre + Vector2(r, r), colour, w)
		_:
			draw_ornament(canvas, centre, r, colour)


const STAT_COLUMNS := [
	["hp", "Health", "health", Color("db838c")],
	["def", "Defense", "brace", Color("82a9d7")],
	["atk", "Attack", "attack", Color("e2aa70")],
	["res", "Resistance", "slot_gambit", Color("b7a0eb")],
	["mag", "Magic", "skill", Color("78c8c6")],
	["spd", "Speed", "speed", Color("abd084")],
]


static func draw_stat_profile(canvas: CanvasItem, at: Vector2, width: float, stats: Dictionary) -> void:
	## Each stat uses the same scale across all classes. Exact values
	## remain visible beside the bars.
	var maxima := {}
	for class_id in GameData.class_ids():
		var base_stats: Dictionary = GameData.get_class_record(class_id).get("base_stats", {})
		for stat in STAT_COLUMNS:
			var key: String = stat[0]
			maxima[key] = maxi(int(maxima.get(key, 1)), int(base_stats.get(key, 0)))

	var cell_width := (width - 8.0) / 2.0
	for i in STAT_COLUMNS.size():
		var stat: Array = STAT_COLUMNS[i]
		var key: String = stat[0]
		var value := int(stats.get(key, 0))
		var tone: Color = stat[3]
		var label: String = stat[1] if width >= 130 else key.to_upper()
		var origin := at + Vector2((i % 2) * (cell_width + 8.0), floorf(i / 2.0) * 13.0)
		draw_glyph(canvas, stat[2], origin + Vector2(3, 4), 2.7, tone)
		draw_text(canvas, origin + Vector2(10, 6), label, 7, TEXT, cell_width - 25, HORIZONTAL_ALIGNMENT_LEFT, INTERFACE)
		draw_text(canvas, origin + Vector2(cell_width - 18, 6), str(value), 7, tone, 18, HORIZONTAL_ALIGNMENT_RIGHT, INTERFACE)
		draw_bar(canvas, Rect2(origin + Vector2(10, 8), Vector2(cell_width - 10, 2.5)),
			clampf(float(value) / float(maxima.get(key, 1)), 0.0, 1.0), tone, tone.lightened(0.24))


static func wrap(text: String, width: float, size := FONT_SIZE, weight := REGULAR) -> PackedStringArray:
	## Greedy word wrap against the real font metrics; honours "\n".
	var lines := PackedStringArray()
	for paragraph in text.split("\n"):
		var line := ""
		for word in paragraph.split(" ", false):
			var candidate := word if line == "" else line + " " + word
			if line != "" and text_width(candidate, size, weight) > width:
				lines.append(line)
				line = word
			else:
				line = candidate
		lines.append(line)
	return lines
