class_name LoadoutPage
extends Control
## Abilities and Equip: what a Duelist takes into battle. The Duelist stands
## at the left, the slots in the middle; choosing a slot slides it to the top
## and unrolls everything that can go in it, each one weighed at the right
## against what the slot holds now.
##
## PauseMenu owns the input and says whose page it is; the choices go
## through GameState (set_loadout, equip), which decides what is allowed.

const MOVES := "moves"
const GEAR := "gear"
const STAND := Rect2(2, 20, 100, 142)
const SLOTS := Rect2(102, 20, 106, 142)
const DETAIL := Rect2(212, 20, 102, 142)
const CARD := Vector2(98, 25)
const FIRST_CARD := Vector2(106, 33)      # top left of the first slot
const PITCH := 28.0
const ROW := 12.5
const ROWS := 7                           # of the list, in view at once
const MOVE_SLOTS := 4
const GEAR_SLOTS := [["main_hand", "Main hand"], ["off_hand", "Off hand"], ["armour", "Armour"], ["accessory", "Charm"]]
const KIND_ORDER := ["basic", "signature", "gambit", "art"]
const BETTER := Color("8fcf8a")
const WORSE := Color("e0943a")
const KIND_NOTES := {
	"basic": "A dependable blow. It never needs to rest.",
	"signature": "The move that sets up the others.",
	"gambit": "Hits hardest, and leaves the most to chance.",
}

var mode := MOVES
var slot := 0
var pick := 0                 # in the open list
var picking := false
var note := ""                # what the last choice did
var _entry: Dictionary = {}
var _open := 0.0              # 0 slots, 1 the list fully unrolled
var _first := 0.0             # the list's scroll, in rows (glides)
var _glide: Tween
var _scroll: Tween
var _painting := TextureRect.new()
var _words := Control.new()
var _others := Control.new()
var _chosen := Control.new()
var _list := Control.new()


func _init() -> void:
	size = PresentationLayout.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stand := Control.new()
	stand.position = STAND.position
	stand.size = STAND.size
	stand.clip_contents = true
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.add_child(_painting)
	add_child(stand)
	for part: Array in [[_words, _draw_words], [_others, _draw_others], [_list, _draw_list], [_chosen, _draw_chosen]]:
		part[0].mouse_filter = Control.MOUSE_FILTER_IGNORE
		part[0].size = PresentationLayout.CANVAS
		part[0].draw.connect(part[1])
		add_child(part[0])
	_list.clip_contents = true


# ── What PauseMenu calls ─────────────────────────────────────────────

func show_for(entry: Dictionary, page_mode: String) -> void:
	if page_mode != mode or str(entry.get("id", "")) != str(_entry.get("id", "")):
		_shut()
		note = ""
		if page_mode != mode: slot = 0
	mode = page_mode
	_entry = entry
	slot = clampi(slot, 0, slots().size() - 1)
	visible = not entry.is_empty()
	if visible:
		UiArt.apply_painting(_painting, STAND.size, str(GameState.member_build(entry).get("sprite_key", "")), 2.0)
		_painting.modulate = Color(0.92, 0.94, 1.0)
	_redraw()


func handle(vertical: int, horizontal: int, confirm: bool, cancel: bool) -> bool:
	## One press. False when it was not for this page (Back, with no list open).
	if cancel:
		if not picking: return false
		_shut()
		AudioRouter.play_sfx("ui", "cancel", -6.0)
	elif picking:
		var choices := options()
		if vertical != 0:
			pick = wrapi(pick + vertical, 0, choices.size())
			_follow()
			AudioRouter.play_sfx("ui", "move", -6.0)
		elif confirm:
			_choose(choices[pick])
		elif horizontal < 0:
			_shut()
			AudioRouter.play_sfx("ui", "cancel", -6.0)
	elif vertical != 0:
		slot = wrapi(slot + vertical, 0, slots().size())
		note = ""
		AudioRouter.play_sfx("ui", "move", -6.0)
	elif confirm or horizontal > 0:
		_unroll()
	_redraw()
	return true


func hints() -> Array:
	if picking:
		return [["move_v", "Move" if mode == MOVES else "Gear"], ["interact", "Equip"], ["cancel", "Close list"]]
	return [["move_v", "Slot"], ["interact", "Change"], ["cancel", "Back"]]


# ── The choices ──────────────────────────────────────────────────────

func slots() -> Array:
	## What each slot holds, "" for an empty one.
	if mode == GEAR:
		return GEAR_SLOTS.map(func(s): return GameState.worn_in(_entry, s[0]))
	var held: Array = GameState.equipped_moves(_entry).duplicate()
	if not _entry.get("unlocked_moves", []).is_empty():
		while held.size() < MOVE_SLOTS: held.append("")
	return held


func options() -> Array:
	## Everything for the chosen slot: {id, slot: where it is now (-1 nowhere),
	## locked: why it cannot be chosen yet}. "" leaves the slot empty.
	return _gear_options() if mode == GEAR else _move_options()


func _move_options() -> Array:
	var held := slots()
	var known: Array = _entry.get("unlocked_moves", []).duplicate()
	for id in held:
		if str(id) != "" and not known.has(id): known.append(id)
	known.sort_custom(func(a, b) -> bool:
		var one := GameData.get_move(str(a))
		var two := GameData.get_move(str(b))
		var kinds := [KIND_ORDER.find(str(one.get("slot", "basic"))), KIND_ORDER.find(str(two.get("slot", "basic")))]
		return kinds[0] < kinds[1] if kinds[0] != kinds[1] else str(one.get("name", a)) < str(two.get("name", b)))
	var found := known.map(func(id): return {"id": str(id), "slot": held.find(id), "locked": ""})
	# What the class will still teach, so there is something to look forward to.
	var class_id := GameState.player_class_id
	if str(_entry.get("id", "")) == "kai" and class_id != "":
		var ranks: Array = GameState.progression().get("mastery", {}).get("rank_xp", [])
		var taught := GameState.mastery_moves(class_id)
		for i in range(GameState.mastery_rank(class_id), mini(taught.size(), ranks.size())):
			if not known.has(taught[i]):
				found.append({"id": str(taught[i]), "slot": -1, "locked": "%d class XP" % int(ranks[i])})
	if str(held[slot]) != "" and held.count("") < held.size() - 1:
		found.append({"id": "", "slot": -1, "locked": ""})
	return found


func _gear_options() -> Array:
	var kind := str(GEAR_SLOTS[slot][0])
	var found: Array = []
	for id in GameState.equipment_owned:
		if str(GameData.get_equipment(str(id)).get("slot", "accessory")) == kind and GameState.can_wear(_entry, str(id)):
			found.append({"id": str(id), "slot": slot if GameState.worn_in(_entry, kind) == str(id) else -1, "locked": ""})
	if GameState.worn_in(_entry, kind) != "":
		found.append({"id": "", "slot": -1, "locked": ""})
	return found


func _choose(choice: Dictionary) -> void:
	if str(choice.locked) != "":
		note = "Learned at %s." % choice.locked
		AudioRouter.play_sfx("ui", "denied", -6.0)
		return
	var id := str(choice.id)
	if mode == GEAR:
		GameState.equip(str(_entry.id), id, str(GEAR_SLOTS[slot][0]))
	elif id != "" or slots()[slot] != "":
		var held := slots()
		if int(choice.slot) >= 0: held[int(choice.slot)] = held[slot]      # the two change places
		held[slot] = id
		GameState.set_loadout(str(_entry.id), held.filter(func(m): return str(m) != ""))
		slot = maxi(0, slots().find(id)) if id != "" else slot             # an empty slot closes up
	note = "%s equipped." % _name(id) if id != "" else "Slot cleared."
	AudioRouter.play_sfx("ui", "unlock", -10.0)
	_shut()


func _can_change() -> bool:
	var held := str(slots()[slot])
	return options().any(func(c): return str(c.id) != "" and str(c.id) != held)


func _unroll() -> void:
	var choices := options()
	if not _can_change():
		note = "No gear for this slot yet." if mode == GEAR else "No other move to choose from yet."
		AudioRouter.play_sfx("ui", "denied", -6.0)
		return
	note = ""
	picking = true
	pick = 0
	for i in choices.size():
		if int(choices[i].slot) == slot: pick = i
	_first = float(_top_row())
	AudioRouter.play_sfx("ui", "confirm", -6.0)
	_slide(1.0, 0.16)


func _shut() -> void:
	if picking or _open > 0.0:
		picking = false
		_slide(0.0, 0.1)


func _slide(to: float, seconds: float) -> void:
	if _glide != null and _glide.is_valid(): _glide.kill()
	if not is_inside_tree() or ComfortSettings.impact() <= 0.0 and to == 0.0:
		_set_open(to)
		return
	_glide = create_tween()
	_glide.tween_method(_set_open, _open, to, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_open(value: float) -> void:
	_open = value
	_redraw()


func _top_row() -> int:
	return clampi(pick - ROWS / 2, 0, maxi(0, options().size() - ROWS))


func _follow() -> void:
	if _scroll != null and _scroll.is_valid(): _scroll.kill()
	_scroll = create_tween()
	_scroll.tween_method(func(value: float) -> void:
		_first = value
		_list.queue_redraw(), _first, float(_top_row()), 0.09)


# ── Drawing ──────────────────────────────────────────────────────────

func _redraw() -> void:
	_others.modulate.a = 1.0 - _open
	var home := FIRST_CARD + Vector2(0, slot * PITCH)
	_chosen.position = home.lerp(FIRST_CARD, _open)
	_list.position = FIRST_CARD + Vector2(0, CARD.y + 2)
	_list.size = Vector2(CARD.x, (minf(ROWS, options().size()) * ROW + 4.0) * _open) if picking or _open > 0.0 else Vector2(CARD.x, 0)
	queue_redraw()
	for part in [_words, _others, _chosen, _list]: part.queue_redraw()


func _name(id: String) -> String:
	var record := GameData.get_equipment(id) if mode == GEAR else GameData.get_move(id)
	return str(record.get("name", id.capitalize()))


func _draw() -> void:
	UiStyle.draw_crest(self, Vector2(46, 62), 32.0, Color(UiStyle.GOLD, 0.12))
	UiStyle.draw_panel(self, SLOTS, UiStyle.COMMAND)
	UiStyle.draw_panel(self, DETAIL, UiStyle.TARGET if picking else UiStyle.NEUTRAL, picking)
	var held := slots()
	var head := "Choose a move" if picking else "Battle moves"
	var tally := "%d / %d" % [held.size() - held.count(""), held.size()]
	if mode == GEAR:
		head = str(GEAR_SLOTS[slot][1]) if picking else "Worn"
	UiStyle.draw_text(self, Vector2(107, 29.5), head.to_upper(), 5, UiStyle.GOLD_BRIGHT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 0.8)
	if not picking:
		UiStyle.draw_text(self, Vector2(107, 29.5), tally, 6, UiStyle.TEXT_DIM, CARD.x - 3, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	var foot := note
	if foot == "" and not picking:
		foot = "Brace is always ready." if mode == MOVES else "Gear comes from traders."
	if foot != "" and not (picking and options().size() >= ROWS):
		UiStyle.draw_text(self, Vector2(107, 156), foot, 6, UiStyle.GOLD_BRIGHT if note != "" else UiStyle.TEXT_DIM, CARD.x, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	_draw_detail(held)


func _draw_words() -> void:
	## Who it is, over the foot of the painting.
	var build := GameState.member_build(_entry)
	UiStyle.draw_shade(_words, Rect2(STAND.position.x, 112, STAND.size.x, 50), Color(UiStyle.OBSIDIAN, 0.0), Color(UiStyle.OBSIDIAN, 0.95))
	var who := str(build.get("name", "")).trim_prefix("Warden ").get_slice(" ", 0).to_upper()
	UiStyle.draw_text(_words, Vector2(9, 137), who, 12, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 0.5)
	UiStyle.draw_fade(_words, Vector2(9, 140.5), 78, UiStyle.GOLD)
	UiStyle.draw_text(_words, Vector2(9, 148), GameState.calling(build), 6, UiStyle.GOLD_BRIGHT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	if str(_entry.get("id", "")) != "kai":
		return
	var class_id := GameState.player_class_id
	if mode == GEAR or class_id == "":
		UiStyle.draw_text(_words, Vector2(9, 157), "Level %d" % GameState.level, 6, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		return
	# Mastery: a gem for each move the class teaches, and the way to the next.
	var ranks: Array = GameState.progression().get("mastery", {}).get("rank_xp", [])
	var taught := GameState.mastery_moves(class_id).size()
	var rank := GameState.mastery_rank(class_id)
	UiStyle.draw_text(_words, Vector2(9, 157), "Mastery", 6, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	for i in taught:
		var at := Vector2(37 + i * 7.0, 155)
		var r := 2.3
		var gem := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
		_words.draw_colored_polygon(gem, UiStyle.GOLD_BRIGHT if i < rank else Color(1, 1, 1, 0.14))
	if rank < ranks.size() and rank < taught:
		UiStyle.draw_text(_words, Vector2(9, 157), "%d / %d" % [int(GameState.class_xp.get(class_id, 0)), int(ranks[rank])], 5, UiStyle.TEXT_DIM, 86, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)


func _draw_others() -> void:
	var held := slots()
	for i in held.size():
		if i != slot:
			_draw_card(_others, FIRST_CARD + Vector2(0, i * PITCH), i, str(held[i]), false)


func _draw_chosen() -> void:
	_draw_card(_chosen, Vector2.ZERO, slot, str(slots()[slot]), true)


func _draw_card(canvas: Control, at: Vector2, index: int, id: String, focused: bool) -> void:
	var card := Rect2(at, CARD)
	UiStyle.draw_button(canvas, card, focused)
	var tile := Rect2(at + Vector2(4, 4.5), Vector2(16, 16))
	var ink := UiStyle.GOLD_BRIGHT if focused else UiStyle.TEXT
	if id == "":
		UiStyle.draw_edge(canvas, tile, Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.1), false, 2.0)
		for arm in [Vector2(3, 0), Vector2(0, 3)]:
			canvas.draw_line(tile.get_center() - arm, tile.get_center() + arm, Color(UiStyle.GOLD, 0.9 if focused else 0.5), 0.7)
		UiStyle.draw_text(canvas, at + Vector2(25, 11), "Add a move" if mode == MOVES else str(GEAR_SLOTS[index][1]), 7, UiStyle.GOLD_BRIGHT if focused else UiStyle.TEXT_DIM, 66, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		UiStyle.draw_text(canvas, at + Vector2(25, 19), "Empty slot" if mode == MOVES else "Nothing worn", 5, UiStyle.TEXT_FAINT)
	elif mode == GEAR:
		UiIcons.draw_item(canvas, id, tile)
		UiStyle.draw_text(canvas, at + Vector2(25, 9), str(GEAR_SLOTS[index][1]).to_upper(), 5, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
		UiStyle.draw_text(canvas, at + Vector2(25, 18.5), UnitStatusPanel.fit_text(_name(id), 7, UiStyle.INTERFACE, 64), 7, ink, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	else:
		var move := GameData.get_move(id)
		var hue: Color = ActionMenu.KINDS.get(str(move.get("slot", "basic")), UiStyle.TEXT)
		UiStyle.draw_gradient(canvas, tile, Color(hue, 0.30), Color(hue, 0.06), false, 2.0)
		UiStyle.draw_edge(canvas, tile, Color(hue, 0.85), Color(hue, 0.3), false, 2.0)
		UiStyle.draw_glyph(canvas, ActionMenu.glyph_for({"kind": "move", "move": move}), tile.get_center(), 4.2, hue.lightened(0.35))
		UiStyle.draw_text(canvas, at + Vector2(25, 11), UnitStatusPanel.fit_text(_name(id), 7, UiStyle.INTERFACE, 54), 7, ink, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		UiStyle.draw_text(canvas, at + Vector2(25, 19), str(move.get("slot", "")).capitalize(), 5, hue, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
		if int(move.get("power", 0)) > 0:
			UiStyle.draw_text(canvas, at + Vector2(0, 15.5), str(int(move.power)), 9, ink, CARD.x - 13, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	if focused and _can_change():
		var mark := at + Vector2(CARD.x - 7, 12.5)
		canvas.draw_colored_polygon(PackedVector2Array([mark + Vector2(-2.4, -1.3), mark + Vector2(2.4, -1.3), mark + Vector2(0, 1.7)]), UiStyle.GOLD_BRIGHT)


func _draw_list() -> void:
	if _open <= 0.0 or _list.size.y < 2.0:
		return
	var choices := options()
	var full := Rect2(Vector2.ZERO, Vector2(CARD.x, minf(ROWS, choices.size()) * ROW + 4.0))
	UiStyle.draw_gradient(_list, full, Color(0.035, 0.05, 0.08, 0.98), Color(0.05, 0.07, 0.11, 0.98), false, 2.0)
	for i in range(maxi(0, floori(_first)), mini(choices.size(), ceili(_first) + ROWS)):
		var choice: Dictionary = choices[i]
		var at := Vector2(2, 2 + (i - _first) * ROW)
		var here := i == pick
		if here:
			UiStyle.draw_selection_band(_list, Rect2(at, Vector2(CARD.x - 6, ROW - 1)), UiStyle.COMMAND)
		var id := str(choice.id)
		var shut := str(choice.locked) != ""
		var ink := UiStyle.GOLD_BRIGHT if here else (UiStyle.TEXT_FAINT if shut else UiStyle.TEXT)
		var middle := at + Vector2(9, ROW / 2.0 - 0.5)
		var right := ""
		if id == "":
			_list.draw_line(middle + Vector2(-2.4, 0), middle + Vector2(2.4, 0), Color(ink, 0.8), 0.6)
		elif mode == GEAR:
			UiIcons.draw_item(_list, id, Rect2(middle - Vector2(5, 5), Vector2(10, 10)))
		else:
			var move := GameData.get_move(id)
			var hue: Color = ActionMenu.KINDS.get(str(move.get("slot", "basic")), UiStyle.TEXT)
			UiStyle.draw_glyph(_list, ActionMenu.glyph_for({"kind": "move", "move": move}), middle, 2.9, Color(hue, 0.4) if shut else hue)
			right = str(int(move.power)) if int(move.get("power", 0)) > 0 and not shut else ""
		var room := CARD.x - 42.0
		UiStyle.draw_text(_list, at + Vector2(18, 8.4), UnitStatusPanel.fit_text(_name(id) if id != "" else "Leave empty", 7, UiStyle.INTERFACE, room), 7, ink, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		if int(choice.slot) >= 0:
			# Where it is now: a gilt stud on this slot's own, a number on another's.
			var stud := at + Vector2(CARD.x - 24, ROW / 2.0 - 0.5)
			_list.draw_circle(stud, 3.0, UiStyle.GOLD if int(choice.slot) == slot else Color(UiStyle.GOLD, 0.28))
			UiStyle.draw_text(_list, stud + Vector2(-4, 1.9), str(int(choice.slot) + 1) if mode == MOVES else "E", 5, UiStyle.OBSIDIAN if int(choice.slot) == slot else UiStyle.GOLD_BRIGHT, 8, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.SEMIBOLD)
		if shut:
			_draw_lock(_list, at + Vector2(CARD.x - 13, ROW / 2.0 - 0.5), ink)
		elif right != "":
			UiStyle.draw_text(_list, at + Vector2(0, 8.4), right, 7, UiStyle.TEXT if here else UiStyle.TEXT_DIM, CARD.x - 10, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	if choices.size() > ROWS:
		var track := Rect2(CARD.x - 2.6, 3, 1.0, ROWS * ROW - 2.0)
		_list.draw_rect(track, Color(1, 1, 1, 0.1))
		_list.draw_rect(Rect2(track.position + Vector2(0, track.size.y * _first / choices.size()), Vector2(1.0, track.size.y * ROWS / choices.size())), UiStyle.GOLD)
	UiStyle.draw_edge(_list, full, Color(UiStyle.GOLD, 0.25), Color(UiStyle.GOLD, 0.7), false, 2.0)


static func _draw_lock(canvas: CanvasItem, at: Vector2, colour: Color) -> void:
	canvas.draw_rect(Rect2(at + Vector2(-2.0, -0.4), Vector2(4.0, 3.0)), colour)
	canvas.draw_arc(at + Vector2(0, -0.5), 1.4, PI, TAU, 8, colour, 0.6)


# ── The details, at the right ────────────────────────────────────────

func _draw_detail(held: Array) -> void:
	var now := str(held[slot])
	var choice: Dictionary = options()[pick] if picking else {"id": now, "slot": slot, "locked": ""}
	var id := str(choice.id)
	var x := DETAIL.position.x + 7
	var width := DETAIL.size.x - 14
	if id == "":
		var empty := "Leave this slot empty." if picking else ("Choose a move to carry in this slot." if mode == MOVES else "Nothing is worn here.")
		var said := UiStyle.wrap(empty, width, 6)
		for i in said.size():
			UiStyle.draw_text(self, Vector2(x, 33 + i * 8), said[i], 6, UiStyle.TEXT_DIM)
		return
	if mode == GEAR:
		_draw_gear(id, x, width)
	else:
		_draw_move(id, now if picking and now != id else "", x, width)
	if picking:
		var what := "Worn now" if mode == GEAR else "In this slot now"
		var tone := UiStyle.TEXT_DIM
		if str(choice.locked) != "":
			what = "Learned at %s" % choice.locked
			tone = WORSE
		elif int(choice.slot) != slot:
			what = "Takes this slot"
			tone = UiStyle.GOLD_BRIGHT
			if int(choice.slot) >= 0 and now != "": what = "Changes places with slot %d" % (int(choice.slot) + 1)
			elif int(choice.slot) >= 0: what = "Already in slot %d" % (int(choice.slot) + 1)
			elif now != "": what = "Replaces %s" % UnitStatusPanel.fit_text(_name(now), 6, UiStyle.INTERFACE, width - 30)
		UiStyle.draw_fade(self, Vector2(x, 149), width, Color(UiStyle.GOLD, 0.5))
		UiStyle.draw_text(self, Vector2(x, 157), what, 6, tone, width, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)


func _title(text: String, x: float, width: float) -> float:
	## The name, on two lines when it needs them; returns the next baseline.
	var lines := UiStyle.wrap(text, width, 9, UiStyle.INTERFACE)
	for i in lines.size():
		UiStyle.draw_text(self, Vector2(x, 32 + i * 10), lines[i], 9, UiStyle.TEXT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	return 32.0 + lines.size() * 10.0


func _draw_move(id: String, against: String, x: float, width: float) -> void:
	var move := GameData.get_move(id)
	var other := GameData.get_move(against) if against != "" else {}
	var y := _title(_name(id), x, width) + 0.5
	var hue: Color = ActionMenu.KINDS.get(str(move.get("slot", "basic")), UiStyle.TEXT)
	var across := x
	for tag: Array in ActionMenu.move_tags(move):
		across += UiStyle.draw_tag(self, Vector2(across, y), tag[0], tag[1]) + 2.5
	y += 12
	var power := int(move.get("power", 0))
	var sure := roundi(float(move.get("accuracy", 1.0)) * 100)
	_measure(x, y, width, "Power", str(power) if power > 0 else "None", power / 40.0, hue, power - int(other.get("power", 0)) if against != "" else 0, "")
	_measure(x, y + 12, width, "Accuracy", "%d%%" % sure, sure / 100.0, UiStyle.GOLD, sure - roundi(float(other.get("accuracy", 1.0)) * 100) if against != "" else 0, "%")
	var rest := int(move.get("cooldown_turns", move.get("cooldown", 0)))
	UiStyle.draw_text(self, Vector2(x, y + 24), "Rest", 6, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	UiStyle.draw_text(self, Vector2(x, y + 24), "None" if rest == 0 else "%d round%s" % [rest, "" if rest == 1 else "s"], 6, UiStyle.TEXT, width, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	y += 30
	UiStyle.draw_fade(self, Vector2(x, y), width, Color(UiStyle.GOLD, 0.4))
	y += 9
	for does in str(ActionMenu._move_meta(move).effects).split("  ·  ", false):
		y = _paragraph(does + ("" if does.ends_with(".") else "."), x, y, width) + 1.5
	y = _paragraph(str(KIND_NOTES.get(str(move.get("slot", "")), "")), x, y, width, UiStyle.TEXT_DIM) + 2.0
	if _feeds_crest(move) and y < (147.0 if picking else 158.0):
		UiStyle.draw_glyph(self, "awaken", Vector2(x + 3, y - 2.0), 2.8, UiStyle.RS_FILL_LIGHT)
		UiStyle.draw_text(self, Vector2(x + 9, y), "Feeds the %s" % str(GameData.get_crest(_crest_id()).get("name", "Crest")), 6, UiStyle.RS_FILL_LIGHT, width - 9, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)


func _crest_id() -> String:
	return str(GameState.member_build(_entry).get("crest_id", ""))


func _feeds_crest(move: Dictionary) -> bool:
	## Whether using this move is one of the things that fill the gauge.
	if _crest_id() == "":
		return false
	var gain: Dictionary = GameData.get_crest(_crest_id()).get("resonance_gain", {})
	return (gain.has("gambit_used") or gain.has("gambit_hit")) and str(move.get("slot", "")) == "gambit" \
		or gain.has("magical_hit") and str(move.get("move_type", "")) == "magical" and int(move.get("power", 0)) > 0 \
		or gain.has("status_applied") and not move.get("status_effects", []).is_empty()


func _draw_gear(id: String, x: float, width: float) -> void:
	var piece := GameData.get_equipment(id)
	var y := _title(_name(id), x, width - 26)
	var picture := UiArt.picture("items", id)
	var box := Rect2(x + width - 24, 23, 24, 24)
	if picture != null: draw_texture_rect(picture, box, false)
	else: UiIcons.draw_item(self, id, box)
	UiStyle.draw_text(self, Vector2(x, y), str(piece.get("kind", GEAR_SLOTS[slot][1])).capitalize(), 6, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	y = maxf(y + 11, 61)
	var worn := GameState.worn_in(_entry, str(GEAR_SLOTS[slot][0])) == id
	var change := GameState.gear_change(_entry, id) if not worn else {}
	if worn:
		for effect in piece.get("effects", []):
			if str(effect.get("type", "")) == "stat_bonus": change[str(effect.stat)] = [0, int(effect.amount)]
	for stat in change:
		var by := int(change[stat][1]) - int(change[stat][0])
		UiStyle.draw_text(self, Vector2(x, y), str(ActionMenu.STATS.get(stat, stat)), 6, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
		if not worn:
			UiStyle.draw_text(self, Vector2(x, y), str(int(change[stat][1])), 6, UiStyle.TEXT, width - 20, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
		_difference(Vector2(x + width, y), by, "")
		y += 9
	UiStyle.draw_fade(self, Vector2(x, y - 4), width, Color(UiStyle.GOLD, 0.4))
	_paragraph(str(piece.get("description", "")), x, y + 5, width)


func _paragraph(text: String, x: float, y: float, width: float, colour := UiStyle.TEXT) -> float:
	## Wrapped words from `y`, as far as there is room; returns the next line.
	var lines := UiStyle.wrap(text, width, 6)
	var fits := maxi(0, floori(((146.0 if picking else 158.0) - y) / 7.6) + 1)
	for i in mini(lines.size(), fits):
		UiStyle.draw_text(self, Vector2(x, y + i * 7.6), lines[i] + ("…" if i == fits - 1 and lines.size() > fits else ""), 6, colour)
	return y + mini(lines.size(), fits) * 7.6


func _measure(x: float, y: float, width: float, label: String, value: String, share: float, hue: Color, by: int, unit: String) -> void:
	UiStyle.draw_text(self, Vector2(x, y), label, 6, UiStyle.TEXT_DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	UiStyle.draw_text(self, Vector2(x, y), value, 7, UiStyle.TEXT, width - (22 if by != 0 else 0), HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	if by != 0: _difference(Vector2(x + width, y), by, unit)
	UiStyle.draw_bar(self, Rect2(x, y + 2.5, width, 1.8), share, hue.darkened(0.25), hue.lightened(0.15))


func _difference(at: Vector2, by: int, unit: String) -> void:
	## "▲ 8" or "▼ 25%", ending at `at`.
	var tone := BETTER if by > 0 else WORSE
	var words := "%d%s" % [absi(by), unit]
	var long := UiStyle.text_width(words, 6, UiStyle.INTERFACE)
	UiStyle.draw_text(self, at - Vector2(long, 0), words, 6, tone, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	var tip := at - Vector2(long + 3.2, 2.1)
	var up := -1.0 if by > 0 else 1.0
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-1.7, -up * 1.3), tip + Vector2(1.7, -up * 1.3), tip + Vector2(0, up * 1.5)]), tone)
