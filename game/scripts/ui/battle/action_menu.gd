extends Control
class_name ActionMenu
## The per-Duelist action list: Basic / Signature / Gambit / Brace.
## A heading names the commanded Duelist; rows show cooldowns and
## Hex blocks. The focused entry's details sit directly below the choices. The
## controller drives cursor movement.

var _refuse_shake: Tween
var _rest_x := 0.0

const WIDTH := 105.0
const BANNER_HEIGHT := 9.0
const ROW_PITCH := 9.0
const TOUCH_WIDTH := 112.0
const TOUCH_ROW_PITCH := 10.0

var entries: Array = []   # {label, kind, move, enabled, note, description}
var cursor := 0
var _heading := ""
var _width := WIDTH
var _pitch := ROW_PITCH
var _body_size := 6
var _details := PackedStringArray()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func build_for(unit: BattleUnit, allow_flee := false, inventory: Dictionary = {}) -> void:
	entries = []
	for move in unit.moves:
		var entry := {
			"label": move.get("name", "?"),
			"kind": "move",
			"move": move,
			"enabled": true,
			"note": "",
			"description": _describe_move(unit, move),
		}
		var cooldown := unit.cooldown_of(move)
		if cooldown > 0:
			entry.enabled = false
			entry.note = "CD %d" % cooldown
			entry.description = "Recovering: ready in %d round%s.\n%s" % [cooldown, "" if cooldown == 1 else "s", entry.description]
		elif unit.is_move_blocked_by_hex(move):
			entry.enabled = false
			entry.note = "HEXED"
			entry.description = "Blocked by Hex.\nUsable again once the Hex fades."
		entries.append(entry)
	# Awaken: listed for every Crest-bearer until used, so the meter's goal
	# is always visible; enabled only when the Crest is ready.
	if not unit.crest_record.is_empty() and not unit.awakened:
		var ready := unit.awakening_ready()
		entries.append({
			"label": "Awaken", "kind": "awaken", "move": {}, "enabled": ready,
			"note": "READY" if ready else "%d%%" % unit.resonance,
			"description": CrestRuntime.ready_hint(unit) if ready else CrestRuntime.progress_text(unit),
		})
	entries.append({
		"label": "Brace", "kind": "brace", "move": {}, "enabled": true, "note": "",
		"description": "Defensive stance\nGuards this round and feeds some Crests.",
	})
	# Items: one entry that opens the bag (see build_items).
	var usable := usable_items(inventory)
	if not usable.is_empty():
		entries.append({
			"label": "Items", "kind": "items", "move": {}, "enabled": true,
			"note": "%d" % usable.size(),
			"description": "Use a consumable.\nActs early in the round, like Brace.",
		})
	if allow_flee:
		entries.append({"label": "Flee", "kind": "flee", "move": {}, "enabled": true, "note": "", "description": "Withdraw safely.\nKeep damage. No victory or rewards."})
	cursor = 0
	_ensure_valid_cursor(1)
	_heading = unit.display_name
	_refresh_layout()


static func usable_items(inventory: Dictionary) -> Array:
	## Items in the bag that do something in battle, cheapest first.
	var items: Array = []
	for item in ItemCatalog.all():
		if int(inventory.get(str(item.id), 0)) > 0 and item.get("battle_effect", {}) is Dictionary and not item.get("battle_effect", {}).is_empty():
			items.append(item)
	return items


func build_items(_unit: BattleUnit, inventory: Dictionary) -> void:
	## The bag: each battle-usable item, then Back.
	entries = []
	for item in usable_items(inventory):
		entries.append({
			"label": str(item.name), "kind": "item", "move": {}, "item_id": str(item.id), "enabled": true,
			"note": "x%d" % int(inventory.get(str(item.id), 0)),
			"description": str(item.description),
		})
	entries.append({"label": "Back", "kind": "back", "move": {}, "enabled": true, "note": "", "description": "Return to commands."})
	_heading = "Items"
	cursor = 0
	_refresh_layout()


func _describe_move(unit: BattleUnit, move: Dictionary) -> String:
	## First line is the move's slot and type (drawn gold); the rest wraps
	## into the description panel, which shows at most four lines.
	var parts: Array[String] = []
	var heading := [str(move.get("slot", "")).capitalize(), str(move.get("move_type", "")).capitalize()]
	if str(move.get("property", "")) != "":
		heading.append(str(move.get("property", "")).capitalize())
	parts.append("  ·  ".join(heading))
	var stat_line := "Power %d  ·  Accuracy %d%%" % [
		int(move.get("power", 0)), roundi(float(move.get("accuracy", 1.0)) * 100)
	]
	if int(move.get("speed", 0)) != 0:
		stat_line += "  ·  Speed %+d" % int(move.get("speed", 0))
	var effects: Array[String] = []
	for mod in move.get("target_stat_mods", []):
		effects.append("Target %s %+d" % [str(mod.stat).to_upper(), int(mod.amount)])
	for mod in move.get("self_stat_mods", []):
		effects.append("Self %s %+d" % [str(mod.stat).to_upper(), int(mod.amount)])
	for effect in move.get("status_effects", []):
		effects.append(str(effect.get("status", "")).capitalize())
	if bool(move.get("telegraph", false)):
		effects.append("Winds up for a round")
	if str(move.get("target_rule", "enemy")) == "all_enemies":
		effects.append("Hits every enemy")
	parts.append(stat_line)
	if not effects.is_empty():
		parts.append("  ·  ".join(effects))
	return "\n".join(parts)


func move_cursor(delta: int) -> void:
	# Unavailable commands can be focused, so the player can read why; only
	# the opening position skips them (see build_for).
	cursor = wrapi(cursor + delta, 0, entries.size())
	_refresh_layout()


func _refresh_layout() -> void:
	var touch := InputDevice.touch_pad()
	_width = TOUCH_WIDTH if touch else WIDTH
	_pitch = TOUCH_ROW_PITCH if touch else ROW_PITCH
	_body_size = 7 if touch else 6
	var footer_y := BANNER_HEIGHT + _pitch * entries.size() + 5.0
	var detail_pitch := _body_size + 1
	_details = UiStyle.wrap(str(current_entry().description), _width - 14.0, _body_size)
	var line_budget := maxi(1, floori((140.0 - position.y - footer_y - 13.0) / detail_pitch))
	if _details.size() > line_budget:
		_details.resize(line_budget)
		_details[line_budget - 1] += "…"
	size = Vector2(_width, footer_y + 13.0 + detail_pitch * _details.size())
	queue_redraw()


func _ensure_valid_cursor(direction: int) -> void:
	# Skip disabled entries (all-disabled cannot happen: Brace is always available).
	var guard := 0
	while not entries[cursor].enabled and guard < entries.size():
		cursor = wrapi(cursor + signi(direction), 0, entries.size())
		guard += 1


func refuse() -> void:
	## Shake the menu sideways once: this command can't be used. A repeat
	## press restarts from the resting place, so the menu never drifts.
	if _refuse_shake != null and _refuse_shake.is_valid():
		_refuse_shake.kill()
		position.x = _rest_x
	_rest_x = position.x
	_refuse_shake = create_tween()
	for offset in [2.0, -2.0, 1.0, 0.0]:
		_refuse_shake.tween_property(self, "position:x", _rest_x + offset, 0.035)


func current_entry() -> Dictionary:
	return entries[cursor]


func _draw() -> void:
	if entries.is_empty():
		return
	# Framed column: a heading followed by commands; the focused row is lit
	# gold with a pointer.
	var frame := Rect2(Vector2.ZERO, size)
	UiStyle.draw_panel(self, frame, UiStyle.NEUTRAL, false)
	draw_rect(Rect2(1, 1, _width - 2, BANNER_HEIGHT - 1), Color(0.05, 0.06, 0.1, 0.95))
	draw_rect(Rect2(1, BANNER_HEIGHT, _width - 2, UiStyle.HAIR), Color(UiStyle.GOLD, 0.5))
	UiStyle.draw_text(self, Vector2(5, 7), _heading, 6, UiStyle.TEXT, _width - 10, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var row := Rect2(4, BANNER_HEIGHT + 1.5 + i * _pitch, _width - 7, _pitch - 1)
		if i == cursor and entry.enabled:
			UiStyle.draw_selection_band(self, row)
		elif i == cursor:
			# Focused but unavailable: a muted frame, never the gold band.
			draw_rect(row, Color(1, 1, 1, 0.04))
			UiStyle.draw_frame(self, row, Color(UiStyle.TEXT_FAINT, 0.9))
			UiStyle.draw_pointer(self, Vector2(row.position.x - 1.2, row.position.y + row.size.y / 2.0), UiStyle.TEXT_FAINT)
		else:
			draw_rect(Rect2(row.position.x, row.end.y + 0.4, row.size.x, UiStyle.HAIR), Color(1, 1, 1, 0.05))
		var colour := UiStyle.TEXT if entry.enabled else UiStyle.TEXT_FAINT
		if i == cursor and entry.enabled:
			colour = UiStyle.GOLD_BRIGHT
		var glyph := "slot_" + str(entry.move.get("slot", "basic"))
		if entry.kind in ["brace", "flee"]:
			glyph = "slot_brace" if entry.kind == "brace" else "objective"
		UiStyle.draw_glyph(self, glyph, Vector2(row.position.x + 4.5, row.position.y + row.size.y / 2.0), 2.1,
			UiStyle.GOLD if entry.enabled else UiStyle.TEXT_FAINT)
		var text_x := row.position.x + 10.0
		var note_width := 0.0
		if entry.note != "":
			note_width = UiStyle.text_width(entry.note, 5) + 2.0
			UiStyle.draw_text(self, Vector2(text_x, row.position.y + 5.4), entry.note, 5, UiStyle.TEXT_DIM,
				row.end.x - text_x - 1.5, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_text(self, Vector2(text_x, row.position.y + 5.9), str(entry.label), _body_size, colour,
			row.end.x - text_x - 1.5 - note_width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	var footer_y := BANNER_HEIGHT + _pitch * entries.size() + 5.0
	UiStyle.draw_divider(self, Vector2(5, footer_y), _width - 10, UiStyle.GOLD, false)
	UiStyle.draw_text(self, Vector2(7, footer_y + 9), str(current_entry().label), _body_size, UiStyle.TEXT, _width - 14, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	for i in _details.size():
		UiStyle.draw_text(self, Vector2(7, footer_y + 10 + (i + 1) * (_body_size + 1)), _details[i], _body_size, UiStyle.TEXT_DIM, _width - 14)
