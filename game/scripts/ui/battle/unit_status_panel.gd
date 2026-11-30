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
	return Rect2(2, 2, 23 if size.x >= 90 else 16, 22)


func refresh() -> void:
	if _portrait != null:
		var frame := _portrait_frame().grow(-0.75)
		_portrait.position = frame.position
		_portrait.size = frame.size
		_portrait.visible = size.x >= 44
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
	var enemy := unit.team != "player"
	var accent := ENEMY_ACCENT if enemy else UiStyle.GOLD_BRIGHT
	UiStyle.draw_panel(self, card, UiStyle.NEUTRAL, true)
	if highlighted:
		UiStyle.draw_glow_frame(self, card.grow(-0.5), accent, 2.0, 0.5)
		UiStyle.draw_frame(self, card, accent)
	var portrait := _portrait_frame()
	var show_portrait := size.x >= 44
	if show_portrait:
		UiStyle.draw_portrait_frame(self, portrait, highlighted and not enemy)

	var alive := unit.is_alive()
	var ink := UiStyle.TEXT if alive else UiStyle.TEXT_FAINT
	var x := portrait.end.x + 3.0 if show_portrait else 3.0
	var column := size.x - x - 3.0
	var wide := size.x >= 90
	var name := unit.display_name.trim_prefix("Warden ").to_upper()
	UiStyle.draw_text(self, Vector2(x, 9), name, 8 if wide else 6,
		accent if alive else ink, column, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.SEMIBOLD)
	draw_line(Vector2(x, 11), Vector2(size.x - 3, 11), Color(accent, 0.3), 0.5)

	var health := "%d / %d" % [unit.hp, unit.max_hp] if wide else "%d/%d" % [unit.hp, unit.max_hp]
	var value_size := 8 if wide else 6
	if UiStyle.text_width(health, value_size) + 10 <= column:
		UiStyle.draw_text(self, Vector2(x, 19), "HP", 6, UiStyle.TEXT_DIM, column, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
	UiStyle.draw_text(self, Vector2(x, 19), health, value_size, ink, column, HORIZONTAL_ALIGNMENT_RIGHT)
	var has_resonance := not unit.crest_record.is_empty()
	var low := unit.hp_ratio() <= 0.25
	UiStyle.draw_bar(self, Rect2(x, 20.5, column, 3.5 if wide else 2.5), unit.hp_ratio(),
		UiStyle.HP_LOW if low else UiStyle.HP_FILL, UiStyle.HP_LOW.lightened(0.2) if low else UiStyle.HP_FILL_LIGHT)

	var tag := status_tag()
	if has_resonance:
		var resonance := "%d%%" % unit.resonance
		if column >= 32:
			UiStyle.draw_text(self, Vector2(x, 28), "Resonance" if wide else "RS", 5, UiStyle.TEXT_DIM, column)
		UiStyle.draw_text(self, Vector2(x, 28), resonance, 5, ink, column, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_bar(self, Rect2(x, 29, column, 1.5), unit.resonance / 100.0, UiStyle.RS_FILL, UiStyle.RS_FILL_LIGHT)
	if tag != "":
		var tag_colour := UiStyle.TEXT_FAINT if not alive else (UiStyle.RS_FILL_LIGHT if tag in ["AWAKE", "HEX"] else UiStyle.GOLD)
		var tag_x := portrait.position.x if has_resonance and show_portrait else x
		var tag_width := portrait.size.x if has_resonance and show_portrait else column
		UiStyle.draw_text(self, Vector2(tag_x, 29), tag, 5, tag_colour, tag_width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)

	var details: Array[String] = [unit.display_name, "HP %d / %d" % [unit.hp, unit.max_hp], "Resonance %d" % unit.resonance]
	for status in unit.statuses: details.append(str(status.name))
	for modifier in unit.stat_mods: details.append("%s %+d" % [modifier.stat, modifier.amount])
	tooltip_text = "\n".join(details)
