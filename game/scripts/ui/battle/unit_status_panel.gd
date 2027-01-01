extends Control
class_name UnitStatusPanel
## Combatant card: portrait, name, HP and Resonance with values and gauges,
## and a status tag. All values are read from the authoritative unit.
const ROW_SIZE := Vector2(60, 31)
const ENEMY_ACCENT := Color("da8a77")
var unit: BattleUnit
var highlighted := false
var acted_marker := false
var _portrait: TextureRect


var targeted := false
var _hp := -1.0       # the gauge as drawn, easing toward the unit's HP
var _hp_trail := -1.0 # where it was before the last hit
var _rs := -1.0


func _init() -> void:
	custom_minimum_size = ROW_SIZE
	size = ROW_SIZE
	clip_contents = false  # the active card glows past its frame
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(unit_: BattleUnit) -> void:
	unit = unit_
	_portrait = TextureRect.new()
	PresentationLayout.texture_box(_portrait, _portrait_frame().grow(-0.75))
	add_child(_portrait)
	CharacterPresentation.apply_portrait(_portrait, unit.sprite_key())
	refresh()


func _portrait_frame() -> Rect2:
	# Duel-width cards carry a near-square portrait, as in the battle mockup.
	return Rect2(2, 2, 26, 27) if size.x >= 90 else Rect2(2, 2, 16, 22)


func refresh() -> void:
	if _portrait != null:
		var frame := _portrait_frame().grow(-0.75)
		_portrait.position = frame.position
		_portrait.size = frame.size
		_portrait.visible = size.x >= 44
		_portrait.modulate = Color.WHITE if unit.seen_hp() > 0 else Color(0.45, 0.45, 0.5)
	if _hp < 0.0:   # a new card opens on the true values
		_hp = unit.seen_ratio()
		_hp_trail = _hp
		_rs = unit.resonance / 100.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	## Gauges move to their new value instead of jumping; numbers never lag.
	var hp := unit.seen_ratio()
	var resonance := unit.resonance / 100.0
	if is_equal_approx(_hp, hp) and is_equal_approx(_hp_trail, hp) and is_equal_approx(_rs, resonance):
		set_process(false)
		return
	_hp = move_toward(_hp, hp, delta * 3.2)
	_hp_trail = maxf(_hp, move_toward(_hp_trail, hp, delta * 0.55))
	_rs = move_toward(_rs, resonance, delta * 1.6)
	queue_redraw()


func status_tag() -> String:
	## The single most important state, so it always fits under the portrait.
	if unit.seen_hp() <= 0: return "DOWN"
	if unit.broken_rounds > 0: return "BREAK"
	if unit.awakening_active() and not unit.surge_unseen: return "AWAKE"
	if not unit.pending.is_empty(): return "WIND-UP"  # a telegraph lands next round: Brace
	if unit.has_status("hexed"): return "HEX"
	if unit.has_status("petrified"): return "STONE"
	if unit.has_status("poison"): return "POISON"
	if unit.has_status("frostbound"): return "FROST"
	if unit.has_status("scorched"): return "BURN"
	if unit.has_status("bleed"): return "BLEED"
	if unit.has_status("wounded"): return "WOUND"
	if unit.is_braced(): return "BRACE"
	if unit.riposte_rounds > 0: return "RIPOSTE"   # the next attack hits harder
	if unit.has_status("deflecting"): return "DEFLECT"
	if unit.has_status("evasive"): return "EVADE"
	if acted_marker: return "READY"
	return ""


static func card_name(display_name: String) -> String:
	## Ranks and articles stay in dialogue; a card shows the name itself
	## ("Specialist Hale" -> HALE, "The Sealed Choir" -> SEALED CHOIR).
	var name := display_name
	for prefix in ["Warden ", "Specialist ", "Elder ", "The "]:
		name = name.trim_prefix(prefix)
	return name.to_upper()


static func fit_text(text: String, size: int, weight: String, width: float) -> String:
	## Shortens with an ellipsis only when even the smallest size overflows.
	if UiStyle.text_width(text, size, weight) <= width:
		return text
	var cut := text
	while cut.length() > 1 and UiStyle.text_width(cut + "…", size, weight) > width:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + "…"


static func tag_colour_for(tag: String) -> Color:
	## Each state keeps one colour everywhere it appears (tag, rim, reticle).
	match tag:
		"WIND-UP": return Color("ff7a5a")
		"BRACE", "DEFLECT": return Color("9fd0ff")
		"EVADE": return Color("8cffad")
		"HEX": return Color("c68cff")
		"STONE": return Color("b9ae9c")
		"POISON": return Color("9bdc5a")
		"FROST": return Color("8fe3ff")
		"BURN": return Color("ff9a4a")
		"BLEED", "WOUND": return Color("e0566a")
		"AWAKE", "RIPOSTE", "BREAK": return UiStyle.GOLD_BRIGHT
	return UiStyle.GOLD


func _draw() -> void:
	if unit == null:
		return
	var card := Rect2(Vector2.ZERO, size)
	var enemy := unit.team != "player"
	var accent := ENEMY_ACCENT if enemy else UiStyle.GOLD_BRIGHT
	UiStyle.draw_gradient(self, card, Color(UiStyle.SLATE, 0.82), Color(UiStyle.OBSIDIAN, 0.86))
	UiStyle.draw_edge(self, card, Color(accent, 0.3), Color(accent, 0.12))
	if highlighted:
		var outline := PlaceholderPalette.SPECTRAL_VIOLET.lightened(0.2) if targeted else accent
		UiStyle.draw_gradient(self, card, Color(outline, 0.02), Color(outline, 0.16))
		for i in 3:
			UiStyle.draw_edge(self, card.grow(0.5 + i * 0.6), Color(outline, 0.3 - i * 0.09), Color(outline, 0.3 - i * 0.09))
		UiStyle.draw_edge(self, card, outline, Color(outline, 0.7))
	var portrait := _portrait_frame()
	var show_portrait := size.x >= 44
	if show_portrait:
		UiStyle.draw_portrait_frame(self, portrait, highlighted and not enemy)

	var alive := unit.is_alive()
	var ink := UiStyle.TEXT if alive else UiStyle.TEXT_FAINT
	var x := portrait.end.x + 3.0 if show_portrait else 3.0
	var column := size.x - x - 3.0
	var wide := size.x >= 90
	var name := card_name(unit.display_name)
	if not wide:
		name = {
			"LIORA SEN": "LIORA", "RIVEN-TOUCHED RAIDER": "RAIDER",
			"HEXBOUND ADEPT": "ADEPT", "UNBOUND MERCENARY": "MERC",
			"SEALED CHOIR": "CHOIR", "AVELAN ASSESSOR": "ASSESSOR",
			"RIVEN WISP": "WISP", "RIVEN HUSK": "HUSK", "RIVEN ANCHOR": "ANCHOR",
		}.get(name, name)
	var tag := status_tag()
	var name_width := column
	if wide and tag != "":
		# Wide cards: the state sits on the name row, clear of the portrait.
		var tag_w := UiStyle.text_width(tag, 5, UiStyle.MEDIUM)
		name_width = column - tag_w - 4.0
		UiStyle.draw_text(self, Vector2(x, 8.5), tag, 5, UiStyle.TEXT_FAINT if not alive else tag_colour_for(tag),
			column, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)
	var name_size := 8 if wide else 6
	while name_size > 5 and UiStyle.text_width(name, name_size, UiStyle.SEMIBOLD) > name_width:
		name_size -= 1
	UiStyle.draw_text(self, Vector2(x, 9), fit_text(name, name_size, UiStyle.SEMIBOLD, name_width), name_size,
		accent if alive else ink, name_width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.SEMIBOLD)

	# Wide cards sit a little higher so the Resonance row clears the HP bar
	# above it and the frame below it.
	var hp_line := 18.0 if wide else 19.0
	var rs_line := 26.5 if wide else 28.0
	var health := unit.hp_text(" / ") if wide else unit.hp_text()
	var value_size := 8 if wide else 6
	while value_size > 4 and UiStyle.text_width(health, value_size) > column:
		value_size -= 1   # narrow cards (3v3) shrink the value rather than cut it
	if UiStyle.text_width(health, value_size) + 10 <= column:
		UiStyle.draw_text(self, Vector2(x, hp_line), "HP", 6, UiStyle.TEXT_DIM, column, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
	UiStyle.draw_text(self, Vector2(x, hp_line), health, value_size, ink, column, HORIZONTAL_ALIGNMENT_RIGHT)
	var borrowed := unit.surge_unseen and not unit.surge_return.is_empty()
	var has_resonance := (not unit.crest_record.is_empty() and not borrowed) or not unit.resonance_gain.is_empty()
	var bar := Rect2(x, hp_line + 1.3 if wide else 20.5, column, 2.5)
	if unit.hp_hidden:
		draw_rect(bar, Color("313144"))
	else:
		var low := unit.seen_ratio() <= 0.25
		UiStyle.draw_bar(self, bar, _hp, UiStyle.HP_LOW if low else UiStyle.HP_FILL,
			UiStyle.HP_LOW.lightened(0.2) if low else UiStyle.HP_FILL_LIGHT, _hp_trail)
		var answer := BattleResolver.surge_entry(unit)
		if not answer.is_empty() and (not unit.awakened or unit.surge_unseen):
			# A gold notch: below it the Crest answers by itself.
			draw_rect(Rect2(roundf(bar.position.x + bar.size.x * float(answer.effect.below)) - 0.4, bar.position.y - 0.9, 0.8, bar.size.y + 1.8), UiStyle.GOLD_BRIGHT)
	if unit.team == "enemy" and alive:
		# Stagger gauge: a hairline under HP; it flares gold while Broken.
		var gauge := Rect2(x, bar.end.y + 0.5, column, 1.0)
		var broken := unit.broken_rounds > 0
		UiStyle.draw_bar(self, gauge, 1.0 if broken else unit.stagger / 100.0,
			UiStyle.GOLD_BRIGHT if broken else Color("e8a24a"), Color("ffd08a"))

	if has_resonance:
		var resonance := "%d%%" % unit.resonance
		if column >= 32:
			UiStyle.draw_text(self, Vector2(x, rs_line), "Resonance" if wide else "RS", 5, UiStyle.TEXT_DIM, column)
		UiStyle.draw_text(self, Vector2(x, rs_line), resonance, 5, ink, column, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_bar(self, Rect2(x, 27.2 if wide else 29.0, column, 1.5), _rs, UiStyle.RS_FILL, UiStyle.RS_FILL_LIGHT)
	if tag != "" and not wide:
		var tag_colour := UiStyle.TEXT_FAINT if not alive else tag_colour_for(tag)
		var tag_x := portrait.position.x if has_resonance and show_portrait else x
		var tag_width := portrait.size.x if has_resonance and show_portrait else column
		var compact_tag := "AWK" if tag == "AWAKE" and UiStyle.text_width(tag, 5, UiStyle.MEDIUM) > tag_width else tag
		UiStyle.draw_text(self, Vector2(tag_x, 29), compact_tag, 5, tag_colour, tag_width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)

	var details: Array[String] = [unit.display_name, "HP " + unit.hp_text(" / "), "Resonance %d" % unit.resonance]
	if unit.team == "enemy": details.append("Stagger %d%%" % unit.stagger)
	for status in unit.statuses: details.append(str(status.name))
	for modifier in unit.stat_mods: details.append("%s %+d" % [modifier.stat, modifier.amount])
	tooltip_text = "\n".join(details)
