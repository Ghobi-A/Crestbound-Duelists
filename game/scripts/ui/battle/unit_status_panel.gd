extends Control
class_name UnitStatusPanel
## Party card: portrait well, name, HP and Resonance with values and gauges,
## and a status tag. All values are read from the authoritative unit.
const ROW_SIZE := Vector2(60, 31)
const PORTRAIT := Rect2(2.5, 2.5, 18, 22)
var unit: BattleUnit
var highlighted := false
var acted_marker := false
var _portrait: TextureRect


func _init() -> void:
	custom_minimum_size = ROW_SIZE
	size = ROW_SIZE
	clip_contents = false  # the active card glows past its frame
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(unit_: BattleUnit) -> void:
	unit = unit_
	_portrait = TextureRect.new()
	PresentationLayout.texture_box(_portrait, PORTRAIT.grow(-0.75))
	add_child(_portrait)
	CharacterPresentation.apply_portrait(_portrait, unit.sprite_key())
	refresh()


func refresh() -> void:
	if _portrait != null:
		_portrait.modulate = Color.WHITE if unit.is_alive() else Color(0.45, 0.45, 0.5)
	queue_redraw()


func status_tag() -> String:
	## The single most important state, so it always fits under the portrait.
	if not unit.is_alive(): return "DOWN"
	if unit.awakened and unit.awakening_rounds_left > 0: return "AWAKE"
	if not unit.pending.is_empty(): return "WIND-UP"  # a telegraph lands next round: Brace
	if unit.has_status("hexed"): return "HEX"
	if unit.is_braced(): return "BRACE"
	if acted_marker: return "READY"
	return ""


func _draw() -> void:
	if unit == null:
		return
	var card := Rect2(Vector2.ZERO, size)
	UiStyle.draw_panel(self, card, UiStyle.COMMAND if highlighted else UiStyle.NEUTRAL, highlighted)
	if highlighted:
		UiStyle.draw_glow_frame(self, card.grow(-0.5), UiStyle.GOLD_BRIGHT, 2.0, 0.5)
		UiStyle.draw_frame(self, card, UiStyle.GOLD_BRIGHT)
	UiStyle.draw_portrait_frame(self, PORTRAIT, highlighted)
	var alive := unit.is_alive()
	var ink := UiStyle.TEXT if alive else UiStyle.TEXT_FAINT
	var x := PORTRAIT.end.x + 3.0
	var column := size.x - x - 2.5
	var name := unit.display_name.trim_prefix("Warden ").to_upper()
	# Spaced capitals when they fit; long names close the tracking instead
	# of being cut.
	var name_size := 6 if UiStyle.text_width(name, 6, UiStyle.MEDIUM) <= column else 5
	var tracking := 0.6 if UiStyle.text_width(name, name_size, UiStyle.MEDIUM, 0.6) <= column else 0.0
	UiStyle.draw_text(self, Vector2(x, 8), name, name_size, UiStyle.GOLD_BRIGHT if highlighted else ink, column, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM, tracking)

	# HP: label left, value right, gauge beneath.
	UiStyle.draw_text(self, Vector2(x, 16), "HP", 6, UiStyle.TEXT_DIM, column, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
	var health := "%d/%d" % [unit.hp, unit.max_hp]
	var value_x := x + UiStyle.text_width("HP", 6, UiStyle.MEDIUM) + 2.0
	var value_width := size.x - value_x - 2.5
	var value_size := 6 if UiStyle.text_width(health, 6) <= value_width else 5
	UiStyle.draw_text(self, Vector2(value_x, 16), health, value_size, ink, value_width, HORIZONTAL_ALIGNMENT_RIGHT)
	var low := unit.hp_ratio() <= 0.25
	UiStyle.draw_bar(self, Rect2(x, 17.5, column, 2.2), unit.hp_ratio(),
		UiStyle.HP_LOW if low else UiStyle.HP_FILL, UiStyle.HP_LOW.lightened(0.2) if low else UiStyle.HP_FILL_LIGHT)
	if not unit.crest_record.is_empty():
		UiStyle.draw_text(self, Vector2(x, 25), "Resonance" if column >= 52 else "Res.", 6, UiStyle.TEXT_DIM, column, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
		UiStyle.draw_text(self, Vector2(x, 25), "%d%%" % unit.resonance, 6, ink, column, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_bar(self, Rect2(x, 26.5, column, 2.2), unit.resonance / 100.0, UiStyle.RS_FILL, UiStyle.RS_FILL_LIGHT)

	var tag := status_tag()
	if tag != "":
		var tag_colour := UiStyle.TEXT_FAINT if not alive else (UiStyle.RS_FILL_LIGHT if tag in ["AWAKE", "HEX"] else UiStyle.GOLD)
		UiStyle.draw_text(self, Vector2(PORTRAIT.position.x, 29.6), tag, 5, tag_colour, PORTRAIT.size.x, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.MEDIUM)
	var details: Array[String] = [unit.display_name, "HP %d / %d" % [unit.hp, unit.max_hp], "Resonance %d" % unit.resonance]
	for status in unit.statuses: details.append(str(status.name))
	for modifier in unit.stat_mods: details.append("%s %+d" % [modifier.stat, modifier.amount])
	tooltip_text = "\n".join(details)
