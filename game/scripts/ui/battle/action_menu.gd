extends Control
class_name ActionMenu
## The per-Duelist action list: Basic / Signature / Gambit / Brace.
## A heading names the commanded Duelist; rows show cooldowns and
## Hex blocks. The focused entry's details sit directly below the choices. The
## controller drives cursor movement.

var _refuse_shake: Tween
var _rest_x := 0.0

const WIDTH := 92.0      # docked right, clear of a back-row enemy
const BANNER_HEIGHT := 11.0
const ROW_PITCH := 10.0
const TOUCH_WIDTH := 100.0
const TOUCH_ROW_PITCH := 11.0
const DETAIL_TOP := 6.0      # divider to the selected command's title
const STAT_ROW := 8.0

var awaken_armed := false   # Awaken rides on this unit's chosen action
var entries: Array = []   # {label, kind, move, enabled, note, description}
var cursor := 0
var _heading := ""
var _width := WIDTH
var _tag_lines := PackedStringArray()
var _pitch := ROW_PITCH
var _body_size := 6
var _details := PackedStringArray()
var _meta: Dictionary = {}   # the focused move's subtitle and stat row


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func build_for(unit: BattleUnit, allow_flee := false, inventory: Dictionary = {}) -> void:
	entries = []
	for move in unit.command_moves():
		var entry := {
			"label": move.get("name", "?"),
			"kind": "move",
			"move": move,
			"move_id": unit.move_id_of(move),
			"enabled": true,
			"note": "",
			"description": _describe_move(unit, move),
			"meta": _move_meta(move),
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
		elif int(move.get("resonance_cost", 0)) > 0:
			# Resonance Art: bought from the gauge, free while Awakened.
			var cost := unit.resonance_cost_of(move)
			entry.note = "FREE" if cost == 0 else "%d RS" % cost
			if unit.resonance < cost:
				entry.enabled = false
				entry.description = "Resonance Art: needs %d Resonance (you have %d).\n%s" % [cost, unit.resonance, entry.description]
		entries.append(entry)
	# Awaken: listed for every Crest-bearer until used, so the meter's goal
	# is always visible; enabled only when the Crest is ready.
	if not unit.crest_record.is_empty() and not unit.awakened:
		var ready := unit.awakening_ready()
		var rejected := unit.has_status("rejected")
		entries.append({
			"label": "Awaken", "kind": "awaken", "move": {}, "enabled": ready,
			"note": "REJECTED" if rejected else ("ON" if awaken_armed and ready else ("READY" if ready else "%d%%" % unit.resonance)),
			"description": "Rejected blocks Awakening until it wears off." if rejected else (
				"Awakening with this turn's action: now choose a move. Press again to cancel." if awaken_armed and ready else (
				"Free action at a full gauge: for 3 rounds your moves become your Awakened set, and every hit is stronger. Then choose this turn's move." if ready else CrestRuntime.progress_text(unit))),
		})
	entries.append({
		"label": "Brace", "kind": "brace", "move": {}, "enabled": true, "note": "",
		"description": _describe_brace(unit),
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
		entries.append({"label": "Flee", "kind": "flee", "move": {}, "enabled": true, "note": "", "description": "Withdraw safely.\nRestore pre-battle HP and items."})
	cursor = 0
	_ensure_valid_cursor(1)
	_heading = unit.display_name
	_refresh_layout()


static func _describe_brace(unit: BattleUnit) -> String:
	var text := "Halves hits this round; a telegraph lands at a quarter. "
	if unit.covers():
		text = "Halves hits this round, and takes the ones meant for an ally. "
	if unit.riposte_moves.is_empty():
		return text + "A blocked hit readies Riposte: next attack +25%, +10 Resonance. Back-to-back Braces guard less."
	# Before he has a Crest, Kai's guard earns him another move.
	var swap: String = unit.riposte_moves.keys()[0]
	var from := str(unit.moves.filter(func(m): return unit.move_id_of(m) == swap).map(func(m): return m.get("name", swap)).front()) if unit.moves.any(func(m): return unit.move_id_of(m) == swap) else swap.capitalize()
	return text + "Block a hit and your next %s is a %s: harder, and it staggers. Not from back-to-back Braces." % [from, str(unit.riposte_moves[swap].get("name", ""))]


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
	if move.has("description"):
		effects.append(str(move.description))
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


static func glyph_for(entry: Dictionary) -> String:
	## One icon per kind of command, so rows read at a glance.
	match str(entry.get("kind", "move")):
		"brace": return "slot_brace"
		"items", "item": return "item"
		"awaken": return "awaken"
		"flee": return "flee"
		"back": return "back"
	var move: Dictionary = entry.get("move", {})
	match str(move.get("slot", "basic")):
		"art": return "awaken"
		"signature": return "slot_signature"
		"gambit": return "objective"
	return "spell" if str(move.get("move_type", "")) == "magical" else "slot_basic"


static func _move_meta(move: Dictionary) -> Dictionary:
	## The details block: slot, type and property on one line; power and
	## accuracy as an icon row (speed when the move changes it); then effects.
	var subtitle := [str(move.get("slot", "")).capitalize(), str(move.get("move_type", "")).capitalize()]
	if str(move.get("property", "")) != "":
		subtitle.append(str(move.get("property", "")).capitalize())
	if str(move.get("element", "")) != "":
		subtitle.append(str(move.get("element", "")).capitalize())
	# Reach (combat audit: rows and ranged stance) and the move's own tags.
	var melee_range := int(GameData.config_value("melee_range"))
	subtitle.append("Melee" if int(move.get("range", 1)) <= melee_range else "Ranged")
	for tag in move.get("tags", []):
		if not ["awakened", "ranged", "buff", "debuff", "heal"].has(str(tag)):
			subtitle.append(str(tag).replace("_", " ").capitalize())
	var stats := [["slot_signature", "Power %d" % int(move.get("power", 0))],
		["accuracy", "%d%%" % roundi(float(move.get("accuracy", 1.0)) * 100)]]
	if int(move.get("speed", 0)) != 0:
		stats.append(["speed", "%+d" % int(move.get("speed", 0))])
	if int(move.get("resonance_cost", 0)) > 0:
		stats.append(["skill", "%d RS" % int(move.get("resonance_cost", 0))])
	var effects: Array[String] = []
	if move.has("description"):
		effects.append(str(move.description))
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
	if float(move.get("lifesteal", 0.0)) > 0.0:
		if bool(move.get("lifesteal_requires_opening", false)):
			effects.append("Drain %d%% if target is Exposed or stat-debuffed" % roundi(float(move.lifesteal) * 100))
		else:
			effects.append("Heals you for %d%% of the damage" % roundi(float(move.lifesteal) * 100))
	if float(move.get("execute_bonus", 0.0)) > 0.0:
		effects.append("Hits harder the more HP the target has lost (up to +%d%%)" % roundi(float(move.execute_bonus) * 100))
	if move.get("low_hp_bonus", null) is Dictionary:
		effects.append("+%d%% below %d%% HP" % [roundi(float(move.low_hp_bonus.amount) * 100), roundi(float(move.low_hp_bonus.threshold) * 100)])
	if float(move.get("per_debuff_bonus", 0.0)) > 0.0:
		effects.append("+%d%% per status or debuff on the target" % roundi(float(move.per_debuff_bonus) * 100))
	if float(move.get("distinct_move_bonus", 0.0)) > 0.0:
		effects.append("+%d%% per different move you've used" % roundi(float(move.distinct_move_bonus) * 100))
	if bool(move.get("ignore_resist", false)):
		effects.append("Ignores resistance")
	if bool(move.get("staggers", false)):
		effects.append("Staggers")
	if int(move.get("resonance_drain", 0)) > 0:
		effects.append("Drains %d Resonance" % int(move.resonance_drain))
	if float(move.get("heal_party", 0.0)) > 0.0:
		effects.append("Heals the party %d%% max HP" % roundi(float(move.heal_party) * 100))
	if move.has("awakened"):
		effects.append("Awaken with it: free and transformed")
	return {"tags": subtitle, "stats": stats, "effects": "  ·  ".join(effects)}


static func _wrap_tags(tags: Array, width: float) -> PackedStringArray:
	## Whole tags only: a line breaks between them, never inside a word.
	var lines := PackedStringArray()
	for tag in tags:
		var joined := str(tag) if lines.is_empty() else lines[-1] + "  ·  " + str(tag)
		if lines.is_empty() or UiStyle.text_width(joined, 5) > width:
			lines.append(str(tag))
		else:
			lines[-1] = joined
	return lines


func move_cursor(delta: int) -> void:
	# Unavailable commands can be focused, so the player can read why; only
	# the opening position skips them (see build_for).
	cursor = wrapi(cursor + delta, 0, entries.size())
	_refresh_layout()


func recall(move_id: String) -> void:
	## Opens on the move used last, when it can be used again.
	for i in entries.size():
		if entries[i].kind == "move" and entries[i].enabled and str(entries[i].get("move_id", "")) == move_id:
			cursor = i
			_refresh_layout()
			return


func _refresh_layout() -> void:
	var touch := InputDevice.touch_pad()
	_width = TOUCH_WIDTH if touch else WIDTH
	_pitch = TOUCH_ROW_PITCH if touch else ROW_PITCH
	_body_size = 7 if touch else 6
	var detail_pitch := 6.0
	var entry := current_entry()
	_meta = entry.get("meta", {}) if entry.enabled else {}
	# A usable move shows its stat row; anything else (or a move that can't be
	# used right now) explains itself in words instead.
	var text := str(_meta.get("effects", "")) if not _meta.is_empty() else str(entry.description)
	_details = UiStyle.wrap(text, _width - 14.0, 5) if text != "" else PackedStringArray()
	_tag_lines = _wrap_tags(_meta.get("tags", []), _width - 14.0)
	var fixed := DETAIL_TOP + 9.0 + (7.0 + 6.0 * (_tag_lines.size() - 1) + STAT_ROW if not _meta.is_empty() else 0.0)
	var available := 138.0 - position.y
	if not entries.is_empty():
		var max_pitch := (available - BANNER_HEIGHT - 7.0 - fixed - detail_pitch) / entries.size()
		_pitch = minf(_pitch, maxf(8.0, max_pitch))
	var footer_y := BANNER_HEIGHT + _pitch * entries.size() + 4.0
	var line_budget := maxi(0, floori((available - footer_y - fixed - 3.0) / detail_pitch))
	if _details.size() > line_budget:
		_details.resize(line_budget)
		if line_budget > 0:
			_details[line_budget - 1] += "…"
	size = Vector2(_width, footer_y + fixed + detail_pitch * _details.size() + 3.0)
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
	# Framed column (the battle mockup): the commanded Duelist's name in the
	# display face, one icon per command, a gilded band on the focus, then
	# the focused command's details directly beneath the list.
	var frame := Rect2(Vector2.ZERO, size)
	UiStyle.draw_panel(self, frame, UiStyle.COMMAND, true)
	UiStyle.draw_text(self, Vector2(6, 8.4), _heading.to_upper(), 6, UiStyle.GOLD_BRIGHT, _width - 12, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 0.9)
	UiStyle.draw_fade(self, Vector2(6, BANNER_HEIGHT), _width - 12, Color(UiStyle.GOLD, 0.6))
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var row := Rect2(4, BANNER_HEIGHT + 1.5 + i * _pitch, _width - 8, _pitch - 1.2)
		if i == cursor and entry.enabled:
			UiStyle.draw_selection_band(self, row)
		elif i == cursor:
			# Focused but unavailable: a muted frame, never the gold band.
			UiStyle.draw_gradient(self, row, Color(1, 1, 1, 0.09), Color(1, 1, 1, 0.02), true, 2.0)
			UiStyle.draw_edge(self, row, UiStyle.TEXT_FAINT, Color(UiStyle.TEXT_FAINT, 0.35), true, 2.0)
		var colour := UiStyle.TEXT if entry.enabled else UiStyle.TEXT_FAINT
		if i == cursor and entry.enabled:
			colour = UiStyle.GOLD_BRIGHT
		var icon_colour := (UiStyle.GOLD_BRIGHT if i == cursor else UiStyle.GOLD) if entry.enabled else UiStyle.TEXT_FAINT
		if str(entry.get("kind", "")) == "item" and UiIcons.has_item(str(entry.get("item_id", ""))):
			var side := minf(row.size.y - 1.0, 9.0)
			UiIcons.draw_item(self, str(entry.item_id), Rect2(row.position.x + 5.5 - side / 2.0, row.position.y + (row.size.y - side) / 2.0, side, side),
				Color.WHITE if entry.enabled else Color(1, 1, 1, 0.5))
		else:
			UiStyle.draw_glyph(self, glyph_for(entry), Vector2(row.position.x + 5.5, row.position.y + row.size.y / 2.0), 2.4, icon_colour)
		var text_x := row.position.x + 12.0
		var note_width := 0.0
		if entry.note != "":
			note_width = UiStyle.text_width(entry.note, 5) + 2.0
			UiStyle.draw_text(self, Vector2(text_x, row.position.y + row.size.y / 2.0 + 1.8), entry.note, 5,
				UiStyle.GOLD_BRIGHT if entry.note == "READY" else UiStyle.TEXT_DIM,
				row.end.x - text_x - 2.0, HORIZONTAL_ALIGNMENT_RIGHT)
		UiStyle.draw_text(self, Vector2(text_x, row.position.y + row.size.y / 2.0 + 2.2), str(entry.label), _body_size, colour,
			row.end.x - text_x - 2.0 - note_width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	var footer_y := BANNER_HEIGHT + _pitch * entries.size() + 4.0
	UiStyle.draw_fade(self, Vector2(6, footer_y), _width - 12, Color(UiStyle.GOLD, 0.6))
	var y := footer_y + DETAIL_TOP + 3.0
	UiStyle.draw_text(self, Vector2(7, y), str(current_entry().label), 7, UiStyle.TEXT, _width - 14,
		HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	if not _meta.is_empty():
		y += 7.0
		for i in _tag_lines.size():
			y += 6.0 if i > 0 else 0.0
			UiStyle.draw_text(self, Vector2(7, y), _tag_lines[i], 5, UiStyle.TEXT_DIM, _width - 14)
		y += STAT_ROW
		var x := 7.0
		for stat in _meta.stats:
			UiStyle.draw_glyph(self, str(stat[0]), Vector2(x + 2.2, y - 1.8), 2.1, UiStyle.GOLD)
			UiStyle.draw_text(self, Vector2(x + 6.0, y), str(stat[1]), 6, UiStyle.TEXT, 40, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
			x += 6.0 + UiStyle.text_width(str(stat[1]), 6, UiStyle.INTERFACE) + 6.0
	for i in _details.size():
		UiStyle.draw_text(self, Vector2(7, y + 6.0 * (i + 1)), _details[i], 5, UiStyle.TEXT_DIM, _width - 14)
