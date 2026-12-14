extends CanvasLayer
class_name BattleHud
## Battle UI composition over a full-bleed battlefield: a turn-order rail
## of portrait diamonds (top left), the encounter title box and command
## list (top right), a resolution caption, and a bottom deck for both teams.

const CARD_AREA := Rect2(8, 0, 304, 31)
const CARD_GAP := 3.0
const TEAM_GAP := 8.0
const MENU_TOP := 25.0
const INFO_RECT := Rect2(220, -109, 94, 42)
const RAIL := Rect2(6, 3, 222, 26)

var action_menu: ActionMenu
var round_preview: RoundPreview

var _chrome: BattleChrome
var _message_label: Label
var _message_plate: ColorRect
var _info_label: Label
var _info_panel: UiPanel
var _info_reveal: Tween
var _rows: Dictionary = {}   # BattleUnit -> UnitStatusPanel
var _tokens: Dictionary = {} # BattleUnit -> TurnToken
var _turn_order: Array = []  # BattleUnit, projected initiative
var _acting: BattleUnit
var _deck: Control
var _target: BattleUnit
var _flash_rect: ColorRect
var _banner_label: Label
var _subphase := ""


func _ready() -> void:
	layer = 5
	_chrome = BattleChrome.new()
	add_child(_chrome)

	# Resolution captions float over the floor, never over the deck.
	_message_plate = ColorRect.new()
	_message_plate.color = Color(0.02, 0.03, 0.05, 0.72)
	_message_plate.position = Vector2(60, 131)
	_message_plate.size = Vector2(200, 9)
	_message_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message_plate.visible = false
	add_child(_message_plate)
	_message_label = UiStyle.make_label(self, Rect2(60, 131.5, 200, 8), "", 5, UiStyle.TEXT, UiStyle.MEDIUM)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var bottom := Control.new()
	bottom.position = Vector2(0, 140)
	bottom.size = Vector2(320, PresentationLayout.DECK_HEIGHT)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)

	_deck = Control.new()
	_deck.position = CARD_AREA.position
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_deck)

	action_menu = ActionMenu.new()
	action_menu.position.y = MENU_TOP
	action_menu.visible = false
	add_child(action_menu)

	# Target estimates stay above the party deck and clear of the footer.
	_info_panel = UiPanel.create(INFO_RECT.position, INFO_RECT.size, UiStyle.TARGET)
	_info_panel.visible = false
	bottom.add_child(_info_panel)
	_info_label = UiStyle.make_label(_info_panel, Rect2(5, 2, INFO_RECT.size.x - 10, INFO_RECT.size.y - 3), "", 7, UiStyle.TEXT, UiStyle.MEDIUM)
	_info_label.add_theme_constant_override("line_spacing", 0)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	round_preview = RoundPreview.new()
	round_preview.position = Vector2((320.0 - RoundPreview.PANEL_SIZE.x) / 2.0, 24)
	add_child(round_preview)

	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.size = Vector2(320, 180)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)

	_banner_label = UiStyle.make_label(self, Rect2(0, 46, 320, 20), "", 12, UiStyle.GOLD_BRIGHT, UiStyle.SEMIBOLD, 2)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.visible = false
	_refresh_footer()


func _layout_cards(units: Array) -> void:
	var allies := units.filter(func(unit): return unit.team == "player")
	var enemies := units.filter(func(unit): return unit.team != "player")
	var ordered := allies + enemies
	for unit in _rows.keys():
		if not ordered.has(unit):
			_rows[unit].queue_free()
			_rows.erase(unit)
	if ordered.is_empty():
		return

	var team_spacing := TEAM_GAP - CARD_GAP if not allies.is_empty() and not enemies.is_empty() else 0.0
	var spacing := CARD_GAP * (ordered.size() - 1) + team_spacing
	var width := minf(137.0, floorf((CARD_AREA.size.x - spacing) / ordered.size()))
	var x := floorf((CARD_AREA.size.x - width * ordered.size() - spacing) / 2.0)
	for i in ordered.size():
		var unit: BattleUnit = ordered[i]
		if i == allies.size():
			x += team_spacing
		var row: UnitStatusPanel = _rows.get(unit)
		if row == null:
			row = UnitStatusPanel.new()
			_deck.add_child(row)
			row.bind(unit)
			_rows[unit] = row
		row.position.x = x
		row.custom_minimum_size = Vector2.ZERO
		row.size = Vector2(width, CARD_AREA.size.y)
		row.refresh()
		x += width + CARD_GAP


func build_turn_rail(units: Array) -> void:
	for unit in _tokens.keys():
		if not units.has(unit):
			_tokens[unit].queue_free()
			_tokens.erase(unit)
	for unit in units:
		if _tokens.has(unit):
			continue
		var token := TurnToken.new()
		add_child(token)
		token.bind(unit)
		_tokens[unit] = token
	_layout_cards(units)
	set_turn_order(units)


func set_turn_order(order: Array) -> void:
	## `order` comes from BattleResolver.projected_order; fallen units keep a
	## crossed-out token at the end of the rail.
	_turn_order = order.duplicate()
	for unit in _tokens:
		if not _turn_order.has(unit):
			_turn_order.append(unit)
	_layout_rail()


func _layout_rail() -> void:
	## Allies run left from the lead diamond, enemies sit right-aligned on
	## the far side of the round marker; each side keeps projected order.
	var lead: BattleUnit = _acting if _acting != null and _tokens.has(_acting) else null
	for unit in _tokens:
		_tokens[unit].set_lead(unit == lead)
	if lead != null:
		_tokens[lead].position = RAIL.position + Vector2(0, 1)
	var allies := _turn_order.filter(func(unit): return unit != lead and unit.team == "player")
	var enemies := _turn_order.filter(func(unit): return unit.team != "player")
	var stride := TurnToken.SMALL + 5.0
	var start := RAIL.position.x + TurnToken.LEAD + 6.0
	var y := RAIL.position.y + 6.5
	for i in allies.size():
		_tokens[allies[i]].position = Vector2(roundf(start + i * stride), y)
	var enemy_start := RAIL.end.x - TurnToken.SMALL - maxf(0.0, enemies.size() - 1.0) * stride
	for i in enemies.size():
		_tokens[enemies[i]].position = Vector2(roundf(enemy_start + i * stride), y)
	var ally_end := start + maxf(0.0, allies.size() - 1.0) * stride + TurnToken.SMALL
	_chrome.rail_from = RAIL.position.x + (TurnToken.LEAD if lead != null else 0.0)
	_chrome.rail_mid = roundf((ally_end + enemy_start) / 2.0)
	_chrome.rail_to = RAIL.end.x + 3.0
	_chrome.queue_redraw()


func mark_threats(casters: Array) -> void:
	## Rail tokens of units with a coiled telegraph carry the WIND-UP rim.
	for token_unit in _tokens:
		_tokens[token_unit].threat = casters.has(token_unit)
		_tokens[token_unit].refresh()


func highlight_enemy(unit: BattleUnit) -> void:
	_target = unit
	_refresh_card_highlights()
	for token_unit in _tokens:
		_tokens[token_unit].selected = token_unit == unit
		_tokens[token_unit].refresh()


func refresh_rows() -> void:
	for row in _rows.values():
		row.refresh()
	for token in _tokens.values():
		token.refresh()


func _refresh_card_highlights() -> void:
	for unit in _rows:
		_rows[unit].targeted = unit == _target
		_rows[unit].highlighted = unit == _acting or unit == _target
		_rows[unit].refresh()


func highlight_unit(unit: BattleUnit) -> void:
	# The commanded Duelist leads the rail in a large diamond.
	_acting = unit
	_refresh_card_highlights()
	for token_unit in _tokens:
		_tokens[token_unit].acting = token_unit == unit
	if not _tokens.is_empty():
		_layout_rail()


func mark_planned(unit: BattleUnit, planned: bool) -> void:
	if _rows.has(unit):
		_rows[unit].acted_marker = planned
		_rows[unit].refresh()


func set_title(text: String) -> void:
	_chrome.title = text
	_chrome.queue_redraw()


func set_phase(text: String) -> void:
	## "ROUND 2 — choose actions" puts the round top-right and the sub-phase
	## in the footer; a bare word (VICTORY) takes the round slot.
	var parts := text.split(" — ", false, 1)
	_chrome.hints.set_items([])
	_chrome.round_text = parts[0]
	_subphase = parts[1] if parts.size() > 1 else ""
	_refresh_footer()
	_chrome.queue_redraw()


func set_commands(items: Array) -> void:
	_subphase = ""
	_chrome.hints.set_items(items)
	_refresh_footer()


func set_objective(text: String) -> void:
	_chrome.objective = text
	_chrome.queue_redraw()


func set_footer_note(text: String) -> void:
	_chrome.footer_right = text
	_chrome.queue_redraw()


func _refresh_footer() -> void:
	_chrome.footer_left = _subphase
	_chrome.queue_redraw()


func set_message(text: String) -> void:
	_message_label.text = text
	_message_plate.visible = text != ""
	if text != "":
		var width := minf(300.0, UiStyle.text_width(text, 5, UiStyle.MEDIUM) + 16.0)
		_message_plate.size.x = width
		_message_plate.position.x = (320.0 - width) / 2.0


func show_menu(unit: BattleUnit, allow_flee := false, inventory: Dictionary = {}) -> void:
	action_menu.build_for(unit, allow_flee, inventory)
	action_menu.position.x = 314.0 - action_menu.size.x
	_info_panel.visible = false
	action_menu.visible = true
	action_menu.modulate.a = 0.0
	action_menu.position.y = MENU_TOP + 2
	var reveal := create_tween().set_parallel()
	reveal.tween_property(action_menu, "position:y", MENU_TOP, 0.12).set_ease(Tween.EASE_OUT)
	reveal.tween_property(action_menu, "modulate:a", 1.0, 0.12)

func hide_menu() -> void:
	action_menu.visible = false
	_info_panel.visible = false


func show_info(text: String) -> void:
	action_menu.visible = false
	_info_panel.set_role(UiStyle.TARGET)
	_info_label.text = text
	if _info_panel.visible:
		return
	_info_panel.visible = true
	if is_instance_valid(_info_reveal):
		_info_reveal.kill()
	_info_panel.modulate.a = 0.0
	_info_panel.position.y = INFO_RECT.position.y + 2
	_info_reveal = create_tween().set_parallel()
	_info_reveal.tween_property(_info_panel, "position:y", INFO_RECT.position.y, 0.12).set_ease(Tween.EASE_OUT)
	_info_reveal.tween_property(_info_panel, "modulate:a", 1.0, 0.12)


func hide_info() -> void:
	_info_panel.visible = false


func play_awakening_banner(text: String, accent: Color) -> void:
	## Screen flash + banner used when a Crest awakens.
	_flash_rect.color = Color(accent.r, accent.g, accent.b, 0.0)
	var flash_tween := create_tween()
	flash_tween.tween_property(_flash_rect, "color:a", 0.45, 0.08)
	flash_tween.tween_property(_flash_rect, "color:a", 0.0, 0.35)

	_banner_label.text = text.to_upper()
	_banner_label.add_theme_color_override("font_color", accent.lightened(0.3))
	_banner_label.visible = true
	_banner_label.scale = Vector2(1.0, 0.2)
	_banner_label.pivot_offset = Vector2(160, 10)
	var banner_tween := create_tween()
	banner_tween.tween_property(_banner_label, "scale:y", 1.0, 0.12)
	banner_tween.tween_interval(1.0)
	banner_tween.tween_property(_banner_label, "scale:y", 0.0, 0.1)
	banner_tween.tween_callback(func(): _banner_label.visible = false)
