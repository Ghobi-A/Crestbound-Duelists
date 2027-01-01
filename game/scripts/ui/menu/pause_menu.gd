extends CanvasLayer
class_name PauseMenu
## The field menu. It opens on PauseLanding, over the live world: Up/Down
## picks an entry and Confirm opens its page, stepping straight in where there
## is something to change (Abilities, Inventory, Settings, Save, Title).
## Back always returns to the landing, then closes. On a page with nothing to
## change, Up/Down turns to the neighbouring pages.
## Presentation and intent only: every change goes through GameState,
## AudioSettings or GraphicsSettings, and the owner saves (save_requested).

signal closed
signal save_requested
signal title_requested

const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")
const FILTERS := ["Main", "Side", "Completed", "Lore"]
const LORE_FILTER := 3
const TABS := ["Party", "Status", "Abilities", "Equip", "Class", "Entities", "Inventory", "Journal", "Map", "Settings", "Save", "Title"]
const ENTERABLE := ["Party", "Abilities", "Equip", "Inventory", "Journal", "Map", "Settings", "Save", "Title", "Debug"]
const CLASSES := ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
## The playtest debug tab (GameState.debug_enabled: ?debug=1 on the web).
## Every row goes through GameState or the normal travel and battle paths.
const DEBUG_ROWS := [
	["preview", "Move preview (every fighter, every move)"],
	["scene", "Watch a cutscene"],
	["chapter_one", "Chapter One, from"],
	["chapter_two", "Chapter Two, from"],
	["encounter", "Encounter"],
	["seed", "Battle seed"],
	["hp", "Kai starting HP (%)"],
	["gauge", "Kai starting Resonance"],
	["awakening", "Awakening"],
	["speed", "Battle speed"],
	["crest", "Compatible Crest"],
	["stock", "Inventory preset"],
	["item", "Edit item"],
	["quantity", "Set selected item count"],
	["loadout", "Available move loadout"],
	["heal", "Full heal (party)"],
	["potions", "+3 Potions"],
	["hi_potion", "+1 Hi-Potion"],
	["clearwater", "+1 Clearwater"],
	["class", "Kai's class"],
	["resonance", "Full Resonance next battle"],
	["crowns", "+100 Crowns"],
	["xp", "+50 XP"],
	["level", "Kai: +1 level"],
	["mastery", "Kai: max class mastery"],
	["warp:greymere:approach", "Warp: Greymere"],
	["warp:kai_house:bed", "Warp: Kai's house"],
	["warp:court_stair:entrance", "Warp: Collapsed Stair"],
	["warp:court_chamber:entrance", "Warp: Choir chamber"],
	["warp:court_gallery:entrance", "Warp: Drowned Gallery"],
	["warp:route_01:rejected_grave", "Warp: the unmarked grave"],
	["warp:civara_forecourt:entrance", "Warp: Civara forecourt"],
	["warp:civara_forum:entrance", "Warp: Civara Forum"],
	["warp:lower_civara:entrance", "Warp: Lower Civara"],
	["fight:greymaw_den", "Fight: Old Greymaw"],
	["fight:court_sealed_choir", "Fight: The Sealed Choir"],
	["fight:the_rejected", "Fight: The Rejected"],
	["fight:trial_practical_garrick", "Fight: Garrick, the Second Practical"],
	["fight:trial_practical_road", "Fight: the Road"],
	["fight:rin", "Fight: Rin, the duel"],
	["fight:lower_civara_seep", "Fight: the seep in Lower Civara"],
]
const CONTENT := Rect2(86, 20, 226, 136)
const ART := Rect2(120, 12, 118, 128)      # inside CONTENT; bleeds off the right edge
const TEXT_COLUMN := 146.0                 # what a page may use beside the illustration
const MEMBER_TABS := ["Party", "Status", "Abilities", "Equip", "Class", "Entities"]   # pages about one Duelist
const ART_TABS := ["Status", "Abilities", "Equip"]
const PARTY_CARDS := 4
## The Party page is one full-width spread: who, their painting, their numbers,
## and their Crest and loadout along the foot.
const WHO := Rect2(6, 21, 66, 106)
const PAINTING := Rect2(73, 20, 148, 107)   # head at its middle; feet run behind the foot panel
const NUMBERS := Rect2(222, 21, 92, 106)
const FOOT := Rect2(6, 129, 308, 32)
const WHO_PITCH := 25.0
const TAB_TOP := 22.0
const TAB_PITCH := 12.5

var tab := 0
var tabs: Array = TABS.duplicate()
var debug_class := 0
var debug_choices := {}
var paged := false             # a page is open; else the landing shows
var in_content := false
var row := 0
var member_index := 0
var status_text := ""
var journal_filter := 0
var show_destination := false
var _landing: PauseLanding
var _backdrop: UiBackdrop
var _page: Control
var _frame: Control             # panels, under the illustration
var _art: TextureRect           # the page's Duelist, large, at the right
var _painting: TextureRect      # the Party page's Duelist
var _portraits: Array[TextureRect] = []
var _hints: HintBar
var _settings: SettingsPanel


func _ready() -> void:
	layer = 12
	if not GameData.bonded_entities_enabled():
		tabs.erase("Entities")
	if GameState.debug_enabled():
		tabs.append("Debug")
	_backdrop = UiBackdrop.create(self, 0.74)
	_landing = PauseLanding.create(self)
	_frame = Control.new()
	_frame.size = PresentationLayout.CANVAS
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	var window := Control.new()
	window.position = CONTENT.position + Vector2.ONE
	window.size = CONTENT.size - Vector2.ONE * 2.0
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)
	_art = TextureRect.new()
	PresentationLayout.texture_box(_art, ART)
	window.add_child(_art)
	var stand := Control.new()
	stand.position = PAINTING.position
	stand.size = PAINTING.size
	stand.clip_contents = true
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stand)
	_painting = TextureRect.new()
	stand.add_child(_painting)
	_page = Control.new()
	_page.size = PresentationLayout.CANVAS
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_page)
	add_child(_page)
	for i in PARTY_CARDS:
		var portrait := TextureRect.new()
		PresentationLayout.texture_box(portrait, Rect2(_who_card(i).position + Vector2(1.5, 1.5), Vector2(18, 20)))
		add_child(portrait)
		_portraits.append(portrait)
	_hints = HintBar.create(self, Rect2(0, 166, 320, 12), [])
	_settings = SettingsPanel.new()
	_settings.position = CONTENT.position + Vector2(5, 19)
	_settings.size = Vector2(CONTENT.size.x - 10, 110)
	_settings.visible = false
	add_child(_settings)
	visible = false


func open() -> void:
	visible = true
	show_destination = false
	paged = false
	in_content = false
	row = 0
	status_text = ""
	_landing.modulate.a = 0.0
	create_tween().tween_property(_landing, "modulate:a", 1.0, 0.12)
	AudioRouter.play_sfx("ui", "confirm", -4.0)
	_refresh()


func close() -> void:
	visible = false
	AudioRouter.play_sfx("ui", "cancel", -4.0)
	closed.emit()


func current_tab() -> String:
	return tabs[tab]


func select_tab(name: String) -> void:
	## Jump to a tab (tools and screenshots).
	tab = maxi(0, tabs.find(name))
	paged = true
	in_content = false
	row = 0
	_refresh()


# ── Input ────────────────────────────────────────────────────────────

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	var vertical := int(event.is_action_pressed("move_down")) - int(event.is_action_pressed("move_up"))
	var horizontal := int(event.is_action_pressed("move_right")) - int(event.is_action_pressed("move_left"))
	var shoulder := int(event.is_action_pressed("member_next")) - int(event.is_action_pressed("member_prev"))
	if shoulder != 0:
		# Change Duelist without leaving the row: compare gear or moves across the party.
		if current_tab() in MEMBER_TABS and GameState.party.size() > 1:
			member_index = wrapi(member_index + shoulder, 0, GameState.party.size())
			if current_tab() == "Abilities":
				row = clampi(row, 0, maxi(0, _loadout().size() - 1))
			status_text = ""
			AudioRouter.play_sfx("ui", "move", -6.0)
	elif event.is_action_pressed("cancel"):
		if paged:
			paged = false
			in_content = false
			status_text = ""
			AudioRouter.play_sfx("ui", "cancel", -6.0)
		else:
			close()
			return
	elif not in_content:
		if vertical != 0:
			tab = wrapi(tab + vertical, 0, tabs.size())
			status_text = ""
			AudioRouter.play_sfx("ui", "move", -6.0)
		elif event.is_action_pressed("interact") and not paged:
			paged = true
			in_content = current_tab() in ENTERABLE
			row = 0
			AudioRouter.play_sfx("ui", "confirm", -6.0)
		elif horizontal != 0 and paged and current_tab() in MEMBER_TABS:
			member_index = wrapi(member_index + horizontal, 0, maxi(1, GameState.party.size()))
			AudioRouter.play_sfx("ui", "move", -6.0)
		elif event.is_action_pressed("interact") and current_tab() in ENTERABLE:
			in_content = true
			row = 0
			AudioRouter.play_sfx("ui", "confirm", -6.0)
	elif current_tab() == "Settings":
		_settings.handle(event)
	else:
		_content_input(vertical, horizontal, event.is_action_pressed("interact"))
	_refresh()


func _content_input(vertical: int, horizontal: int, confirm: bool) -> void:
	match current_tab():
		"Party":
			if vertical + horizontal != 0:
				member_index = wrapi(member_index + signi(vertical + horizontal), 0, maxi(1, GameState.party.size()))
				AudioRouter.play_sfx("ui", "move", -6.0)
		"Abilities":
			var slots := _loadout().size()
			if vertical != 0:
				row = wrapi(row + vertical, 0, maxi(1, slots))
				AudioRouter.play_sfx("ui", "move", -6.0)
			elif horizontal != 0 or confirm:
				_cycle_move(1 if horizontal >= 0 else -1)
		"Equip":
			if vertical != 0:
				row = wrapi(row + vertical, 0, EQUIP_SLOTS.size())
				AudioRouter.play_sfx("ui", "move", -6.0)
			elif horizontal != 0 or confirm:
				_cycle_gear(1 if horizontal >= 0 else -1)
		"Inventory":
			var items := _items()
			if vertical != 0:
				row = wrapi(row + vertical, 0, maxi(1, items.size()))
				AudioRouter.play_sfx("ui", "move", -6.0)
			elif horizontal != 0:
				member_index = wrapi(member_index + horizontal, 0, maxi(1, GameState.party.size()))
				status_text = ""
				AudioRouter.play_sfx("ui", "move", -6.0)
			elif confirm and not items.is_empty():
				status_text = GameState.use_item(str(items[clampi(row, 0, items.size() - 1)].id), clampi(member_index, 0, GameState.party.size() - 1))
				AudioRouter.play_sfx("battle", "item", -6.0)
		"Map":
			if horizontal != 0 or confirm:
				show_destination = not show_destination
		"Journal":
			if horizontal != 0:
				journal_filter = wrapi(journal_filter + horizontal, 0, FILTERS.size())
				row = 0
			elif confirm:
				var quests := _journal_entries()
				if not quests.is_empty() and journal_filter < 2:
					var id := str(quests[clampi(row, 0, quests.size() - 1)].id)
					GameState.tracked_quest_id = "" if GameState.tracked_quest_id == id else id
			elif vertical != 0:
				row = clampi(row + vertical, 0, maxi(0, _journal_entries().size() - 1))
				AudioRouter.play_sfx("ui", "move", -6.0)
		"Settings":
			pass  # SettingsPanel takes the input (_unhandled_input)
		"Save":
			if confirm:
				if GameState.temporary_playtest:
					status_text = "Temporary playtest. Load your story to resume saving."
				elif GameState.mode != "story":
					status_text = "Quick Battle never writes the story save."
				else:
					save_requested.emit()
		"Title":
			if confirm:
				title_requested.emit()
		"Debug":
			if vertical != 0:
				row = wrapi(row + vertical, 0, DEBUG_ROWS.size())
				AudioRouter.play_sfx("ui", "move", -6.0)
			elif horizontal != 0 and str(DEBUG_ROWS[row][0]) == "class":
				debug_class = wrapi(_class_index() + horizontal, 0, CLASSES.size())
				status_text = "Confirm to become a %s." % CLASSES[debug_class].capitalize()
			elif horizontal != 0 and not _debug_values(DEBUG_ROWS[row][0]).is_empty():
				var key := str(DEBUG_ROWS[row][0])
				debug_choices[key] = wrapi(int(debug_choices.get(key, 0)) + horizontal, 0, _debug_values(key).size())
			elif confirm:
				_debug_action(str(DEBUG_ROWS[row][0]))


func _class_index() -> int:
	var current := CLASSES.find(GameState.player_class_id)
	return debug_class if status_text.begins_with("Confirm to become") else maxi(0, current)


func _debug_values(key: String) -> Array:
	match key:
		"encounter": return GameData.datasets.encounters.keys()
		"seed": return range(100)
		"hp": return [100, 75, 50, 25, 10, 1]
		"gauge": return range(0, 101, 5)
		"awakening": return ["available", "spent"]
		"speed": return [1, 2, 4]
		"item": return GameData.datasets["items"].keys()
		"quantity": return range(100)
		"loadout": return ["Open Abilities"]
		"scene":
			var scenes := []
			for file in ResourceLoader.list_directory("res://data/cinematics"):
				if file.ends_with(".json"): scenes.append(file.get_basename())
			return scenes
		"chapter_one": return StoryPoints.names("one")
		"chapter_two": return StoryPoints.names("two")
		"stock": return ["empty", "story start", "Quick Battle"]
		"crest":
			var compatible := []
			for id in GameData.datasets.crests:
				if GameData.get_crest(id).compatible_classes.has(GameState.player_class_id):
					compatible.append(id)
			return compatible
	return []


func _debug_action(action: String) -> void:
	if not GameState.debug_enabled():
		return
	GameState.temporary_playtest = true
	var values := _debug_values(action)
	if not values.is_empty():
		var value: Variant = values[int(debug_choices.get(action, 0)) % values.size()]
		match action:
			"encounter":
				if GameState.begin_world_battle(str(value), ""):
					close()
					SceneTransition.change_scene("res://scenes/ui/party_setup.tscn", "spectral")
			"scene":
				close()
				CinematicPlayer.play_next(str(value))
				SceneTransition.change_scene("res://scenes/cinematics/opening.tscn")
				return
			"chapter_one", "chapter_two":
				var door := StoryPoints.jump(action.trim_prefix("chapter_"), values.find(value))
				close()
				WorldCatalog.travel(door)
				return
			"item":
				GameState.playtest_options["item"] = value
			"quantity":
				var item := str(GameState.playtest_options.get("item", _debug_values("item")[0]))
				GameState.inventory[item] = int(value)
			"loadout":
				select_tab("Abilities")
				member_index = 0
				in_content = true
				return
			"stock":
				GameState.inventory = {} if value == "empty" else (GameData.quick_battle_inventory() if value == "Quick Battle" else GameData.starting_inventory()).duplicate()
			"crest":
				GameState.player_crest_id = str(value)
				GameState.member("kai")["crest_id"] = value
			_:
				GameState.playtest_options[action] = value
		status_text = "%s set to %s." % [action.capitalize(), value]
		return
	var parts := action.split(":")
	match parts[0]:
		"heal":
			GameState.recover_party()
			status_text = "Party fully healed."
		"potions", "hi_potion", "clearwater":
			var item_id := "potion" if parts[0] == "potions" else parts[0]
			var count := 3 if parts[0] == "potions" else 1
			GameState.inventory[item_id] = int(GameState.inventory.get(item_id, 0)) + count
			status_text = "+%d %s." % [count, str(ItemCatalog.get_item(item_id).get("name", item_id))]
		"class":
			var class_id: String = CLASSES[_class_index()]
			GameState.debug_set_class(class_id)
			status_text = "Kai is now a %s." % class_id.capitalize()
		"resonance":
			GameState.debug_full_resonance = true
			status_text = "Next battle opens with a full gauge."
		"crowns":
			GameState.crowns += 100
			status_text = "%d Crowns." % GameState.crowns
		"xp":
			GameState.gain_xp(50)
			status_text = "Kai: level %d, %d XP." % [GameState.level, GameState.xp]
		"level":
			GameState.debug_level_up()
			status_text = "Kai is level %d." % GameState.level
		"mastery":
			if GameState.player_class_id == "":
				status_text = "Kai has no class yet."
			else:
				GameState.debug_max_mastery()
				status_text = "%s mastery maxed: every move learned." % GameState.player_class_id.capitalize()
		"warp":
			close()
			WorldCatalog.travel({"destination_location": parts[1], "destination_spawn": parts[2], "transition_type": "fade"})
			return
		"preview":
			close()
			SceneTransition.change_scene("res://scenes/ui/move_preview.tscn")
			return
		"fight":
			close()
			if parts[1] == "rin":
				parts[1] = "trial_duel_rin_" + (GameState.player_class_id if GameState.player_class_id != "" else "warrior")
			if GameState.begin_world_battle(parts[1], ""):
				SceneTransition.change_scene("res://scenes/ui/party_setup.tscn", "spectral")
			return
	AudioRouter.play_sfx("ui", "confirm", -6.0)


func set_status(text: String) -> void:
	status_text = text
	_refresh()


# ── Data ─────────────────────────────────────────────────────────────

func _member() -> Dictionary:
	if GameState.party.is_empty():
		return {}
	return GameState.party[clampi(member_index, 0, GameState.party.size() - 1)]


func _loadout() -> Array:
	var entry := _member()
	return [] if entry.is_empty() else GameState.equipped_moves(entry)


## What fills the gauge, in the player's words (crests.yaml resonance_gain keys).
const RESONANCE_EVENTS := {
	"damage_taken": "Taking damage", "braced": "Bracing", "gambit_used": "Using a Gambit",
	"gambit_hit": "Landing a Gambit", "status_applied": "Applying a status", "hit_landed": "Landing a hit",
	"varied_move": "Changing moves", "ally_protected": "Protecting an ally", "low_hp_action": "Acting at low HP",
	"hit_hexed_target": "Hitting a Hexed foe", "hit_debuffed_target": "Hitting a weakened foe",
	"magical_hit": "Landing a spell",
}
const CREST_HUES := {
	"crimson": Color("c8394a"), "azure": Color("3f82d8"), "verdant": Color("3f9e63"), "ember": Color("e0762f"),
	"glass": Color("9fd6e6"), "eclipse": Color("7a55c4"), "unsettled": Color("a99cc9"),
}
const EQUIP_SLOTS := [["main_hand", "Main hand"], ["off_hand", "Off hand"], ["armour", "Armour"], ["accessory", "Charm"]]


func _gear_options(slot: String) -> Array:
	## Nothing, then every owned piece for the slot the member can wear.
	var entry := _member()
	var options: Array = [""]
	for piece_id in GameState.equipment_owned:
		var piece := GameData.get_equipment(str(piece_id))
		if str(piece.get("slot", "accessory")) == slot and GameState.can_wear(entry, str(piece_id)):
			options.append(str(piece_id))
	return options


func _cycle_gear(direction: int) -> void:
	var entry := _member()
	if entry.is_empty():
		return
	var slot := str(EQUIP_SLOTS[row][0])
	var options := _gear_options(slot)
	if options.size() <= 1:
		status_text = "Nothing owned for this slot that %s can use." % str(GameState.member_build(entry).get("name", ""))
		AudioRouter.play_sfx("ui", "denied", -6.0)
		return
	var at := options.find(GameState.worn_in(entry, slot))
	var choice := str(options[wrapi(at + direction, 0, options.size())])
	if GameState.equip(str(entry.id), choice, slot):
		status_text = "%s equipped." % str(GameData.get_equipment(choice).get("name", choice)) if choice != "" else "Slot cleared."
		AudioRouter.play_sfx("ui", "unlock", -10.0)


func _cycle_move(direction: int) -> void:
	## Swap the selected slot for the next unlocked move not already equipped.
	var entry := _member()
	var loadout := _loadout().duplicate()
	if entry.is_empty() or loadout.is_empty():
		return
	var pool: Array = entry.get("unlocked_moves", []).filter(func(m): return not loadout.has(m) or m == loadout[row])
	if pool.size() <= 1:
		status_text = "No other move for this slot yet."
		return
	var at := pool.find(loadout[row])
	loadout[row] = pool[wrapi(at + direction, 0, pool.size())]
	if GameState.set_loadout(str(entry.id), loadout):
		status_text = "%s equipped." % str(GameData.get_move(str(loadout[row])).get("name", loadout[row]))
		AudioRouter.play_sfx("ui", "unlock", -10.0)


func _items() -> Array:
	var list: Array = []
	for id in GameState.inventory:
		if int(GameState.inventory[id]) > 0:
			var record := ItemCatalog.get_item(str(id))
			if not record.is_empty():
				list.append({"id": str(id), "name": str(record.get("name", id)), "count": int(GameState.inventory[id]),
					"text": str(record.get("description", ""))})
	return list


func _affinity(build: Dictionary) -> Dictionary:
	if build.get("affinity", {}) is Dictionary and not build.get("affinity", {}).is_empty():
		return build.affinity
	var crest := GameData.get_crest(str(build.get("crest_id", ""))) if str(build.get("crest_id", "")) != "" else {}
	return crest.get("affinity_profile", {"weak": [], "resist": []})


# ── Drawing ──────────────────────────────────────────────────────────

func _refresh() -> void:
	_landing.visible = not paged
	for part in [_backdrop, _frame, _art, _painting, _page]:
		part.visible = paged
	_hints.align = HORIZONTAL_ALIGNMENT_CENTER if paged else HORIZONTAL_ALIGNMENT_LEFT
	_hints.position.x = 0.0 if paged else 9.0
	if not paged:
		_hints.set_items([["move_v", "Choose"], ["interact", "Open"], ["cancel", "Close"]])
		_landing.refresh(tabs, tab)
		_settings.visible = false
		_settings.active = false
		for portrait in _portraits:
			portrait.visible = false
		return
	var hints: Array = [["move_v", "Tab"], ["cancel", "Back"]]
	if in_content and current_tab() == "Journal":
		hints = [["move_h", "Filter"], ["move_v", "Quest"], ["interact", "Track"], ["cancel", "Back"]]
		if journal_filter == LORE_FILTER:
			hints = [["move_h", "Filter"], ["move_v", "Entry"], ["cancel", "Back"]]
		elif journal_filter == 2:
			hints.remove_at(2)
	elif in_content and current_tab() == "Map":
		hints = [["move_h", "Area / Objective"], ["cancel", "Back"]]
	elif in_content and current_tab() == "Inventory":
		hints = [["move_v", "Item"], ["interact", "Use"], ["cancel", "Back"]]
		if GameState.party.size() > 1:
			hints.insert(1, ["move_h", "On whom"])
	elif in_content and current_tab() == "Party":
		hints = [["move_v", "Duelist"], ["cancel", "Back"]]
	elif in_content:
		hints = [["move_v", "Choose"], ["move_h", "Change"], ["interact", "Confirm"], ["cancel", "Back"]]
	elif current_tab() in ENTERABLE:
		hints = [["move_v", "Tab"], ["interact", "Choose" if current_tab() == "Party" else "Open"], ["cancel", "Back"]]
	elif current_tab() in MEMBER_TABS and GameState.party.size() > 1:
		hints = [["move_v", "Tab"], ["cancel", "Back"]]
	if current_tab() in MEMBER_TABS and GameState.party.size() > 1 and not (in_content and current_tab() == "Party"):
		hints.insert(hints.size() - 1, ["member", "Duelist"])
	_hints.set_items(hints)
	_settings.visible = current_tab() == "Settings"
	_settings.active = in_content and current_tab() == "Settings"
	_settings.queue_redraw()
	_refresh_art()
	_frame.queue_redraw()
	_page.queue_redraw()


func _refresh_art() -> void:
	## The Duelist this page is about stands beside it, half in shadow.
	_art.visible = false
	_painting.visible = false
	if current_tab() == "Party" and not _member().is_empty():
		_show_painting(str(GameState.member_build(_member()).get("sprite_key", "")))
	if current_tab() in ART_TABS and not _member().is_empty():
		UiArt.apply_figure(_art, str(GameState.member_build(_member()).get("sprite_key", "")))
		_art.modulate = Color(0.72, 0.76, 0.88, 0.85)
	for i in _portraits.size():
		_portraits[i].visible = false
		if current_tab() == "Party" and i < GameState.party.size():
			CharacterPresentation.apply_portrait(_portraits[i], str(GameState.member_build(GameState.party[i]).get("sprite_key", "")))


func _text(at: Vector2, text: String, size := 7, colour := UiStyle.TEXT, width := -1.0, weight := UiStyle.REGULAR) -> void:
	UiStyle.draw_text(_page, at, text, size, colour, width, HORIZONTAL_ALIGNMENT_LEFT, weight)


func _show_painting(sprite_key: String) -> void:
	## Head in the middle of the stand, whatever the figure holds out to the
	## side; a Duelist without a painting stands there as in battle.
	var picture := UiArt.picture("characters", str(CharacterPresentation.record_for(sprite_key).get("canonical_id", "")))
	if picture == null:
		PresentationLayout.texture_box(_painting, Rect2(Vector2(8, 2), PAINTING.size - Vector2(16, 4)))
		UiArt.apply_figure(_painting, sprite_key)
		return
	_painting.texture = picture
	_painting.material = null
	_painting.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var width := picture.get_width() * PAINTING.size.y / picture.get_height()
	PresentationLayout.texture_box(_painting, Rect2((PAINTING.size.x - width) / 2.0 - 14.0, 1, width, PAINTING.size.y))
	_painting.visible = true


func _who_card(index: int) -> Rect2:
	return Rect2(WHO.position + Vector2(3, 3 + index * WHO_PITCH), Vector2(WHO.size.x - 6, 23))


func _draw_frame() -> void:
	if current_tab() == "Party":
		UiStyle.draw_panel(_frame, WHO, UiStyle.NEUTRAL, false)
		UiStyle.draw_panel(_frame, NUMBERS, UiStyle.COMMAND)
		# The great Crest behind the Duelist.
		UiStyle.draw_crest(_frame, Vector2(104, 58), 30.0, Color(UiStyle.GOLD, 0.13))
		return
	UiStyle.draw_panel(_frame, Rect2(6, 20, 76, 138), UiStyle.NEUTRAL, false)
	UiStyle.draw_panel(_frame, CONTENT, UiStyle.COMMAND)


func _draw_page() -> void:
	UiStyle.draw_heading(_page, Vector2(9, 13), "Party" if current_tab() == "Party" else "Field Menu", 100, 8)
	var purse := "%d Crowns" % GameState.crowns
	UiStyle.draw_text(_page, Vector2(0, 13), purse, 6, UiStyle.TEXT, 310, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	UiStyle.draw_glyph(_page, "coin", Vector2(310 - UiStyle.text_width(purse, 6, UiStyle.INTERFACE) - 6, 11), 3.0, UiStyle.GOLD)
	if current_tab() == "Party":
		_draw_party()
		return
	var pitch := minf(TAB_PITCH, 132.0 / tabs.size())
	for i in tabs.size():
		var band := Rect2(10, TAB_TOP + 1 + i * pitch, 68, pitch - 1.0)
		if i == tab:
			UiStyle.draw_selection_band(_page, band, UiStyle.COMMAND)
		_text(Vector2(band.position.x + 7, band.position.y + band.size.y / 2.0 + 2.6), tabs[i], 7, UiStyle.GOLD_BRIGHT if i == tab else (UiStyle.TEXT_DIM if in_content else UiStyle.TEXT), -1, UiStyle.INTERFACE)
	if _art.visible:
		# The page's words sit on a shade that thins out toward the figure.
		var deep := Color(UiStyle.OBSIDIAN, 0.92)
		var clear := Color(UiStyle.OBSIDIAN, 0.0)
		for span in [[40.0, 122.0, clear, deep], [122.0, 192.0, deep, clear]]:
			var shade := Rect2(CONTENT.position + Vector2(span[0], 1), Vector2(span[1] - span[0], CONTENT.size.y - 2))
			_page.draw_polygon(PackedVector2Array([shade.position, Vector2(shade.end.x, shade.position.y), shade.end, Vector2(shade.position.x, shade.end.y)]),
				PackedColorArray([span[2], span[3], span[3], span[2]]))
		var foot := Rect2(CONTENT.position.x + 1, CONTENT.end.y - 44, CONTENT.size.x - 2, 43)
		_page.draw_polygon(PackedVector2Array([foot.position, Vector2(foot.end.x, foot.position.y), foot.end, Vector2(foot.position.x, foot.end.y)]),
			PackedColorArray([clear, clear, deep, deep]))
	call("_draw_" + current_tab().to_lower())
	if status_text != "":
		_text(Vector2(CONTENT.position.x + 8, CONTENT.end.y - 4), status_text, 6, UiStyle.GOLD_BRIGHT, CONTENT.size.x - 14, UiStyle.MEDIUM)


func _heading(text: String) -> void:
	UiStyle.draw_text(_page, CONTENT.position + Vector2(8, 11.5), text.to_upper(), 6, UiStyle.GOLD_BRIGHT, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.DISPLAY, 1.0)
	UiStyle.draw_fade(_page, CONTENT.position + Vector2(8, 15), CONTENT.size.x - 16, Color(UiStyle.GOLD, 0.6))


func _member_heading(label: String) -> Dictionary:
	var entry := _member()
	var build := GameState.member_build(entry) if not entry.is_empty() else {}
	_heading("%s  ·  %s" % [label, str(build.get("name", ""))] if not build.is_empty() else label)
	return build


func _draw_party() -> void:
	for i in mini(PARTY_CARDS, GameState.party.size()):
		var card := _who_card(i)
		var here := i == clampi(member_index, 0, GameState.party.size() - 1)
		UiStyle.draw_button(_page, card, here)
		UiStyle.draw_portrait_frame(_page, Rect2(card.position + Vector2(1.5, 1.5), Vector2(18, 20)))
		var at := GameState.member_build(GameState.party[i])
		var first := str(at.get("name", "")).trim_prefix("Warden ").get_slice(" ", 0)
		_text(card.position + Vector2(23, 10), first, 7, UiStyle.GOLD_BRIGHT if here else UiStyle.TEXT, -1, UiStyle.INTERFACE)
		_text(card.position + Vector2(23, 18), "Front row" if str(at.get("position", "front")) == "front" else "Back row", 5, UiStyle.TEXT_DIM)
	var entry := _member()
	if entry.is_empty():
		return
	var build := GameState.member_build(entry)
	var right := 217.0
	var name_ := str(build.get("name", "")).trim_prefix("Warden ").get_slice(" ", 0).to_upper()
	var line := func(y: float, text: String, size: int, ink: Color, face: String, spacing := 0.0) -> void:
		UiStyle.draw_text(_page, Vector2(right - UiStyle.text_width(text, size, face, spacing), y), text, size, ink, -1, HORIZONTAL_ALIGNMENT_LEFT, face, spacing)
	line.call(31.0, GameState.calling(build).to_upper(), 5, UiStyle.TEXT_DIM, UiStyle.DISPLAY, 1.0)
	line.call(45.0, name_, 13, UiStyle.TEXT, UiStyle.DISPLAY, 0.5)
	UiStyle.draw_fade(_page, Vector2(right, 50), -66, UiStyle.GOLD)
	var tag := "Front row" if str(build.get("position", "front")) == "front" else "Back row"
	if str(entry.get("id", "")) == "kai":
		tag = "Lv %d  ·  %s" % [GameState.level, tag]
	line.call(59.0, tag, 6, UiStyle.GOLD_BRIGHT, UiStyle.INTERFACE)
	_draw_numbers(entry, build)
	_draw_foot(build)


func _draw_numbers(entry: Dictionary, build: Dictionary) -> void:
	var x := NUMBERS.position.x + 7
	var width := NUMBERS.size.x - 14
	var y := NUMBERS.position.y + 10
	var hp := GameState.member_hp(entry)
	var hp_max := GameState.member_max_hp(entry)
	var low := GameState.badly_hurt(entry, hp)
	UiStyle.draw_glyph(_page, "health", Vector2(x + 3, y - 2.2), 2.6, UiStyle.HP_FILL_LIGHT)
	_text(Vector2(x + 10, y), "HP", 6, UiStyle.TEXT, -1, UiStyle.INTERFACE)
	UiStyle.draw_text(_page, Vector2(x, y), "%d / %d" % [hp, hp_max], 7, UiStyle.HP_LOW if low else UiStyle.TEXT, width, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	UiStyle.draw_bar(_page, Rect2(x, y + 3, width, 2.5), float(hp) / maxf(1.0, hp_max),
		UiStyle.HP_LOW if low else UiStyle.HP_FILL, UiStyle.HP_LOW.lightened(0.2) if low else UiStyle.HP_FILL_LIGHT)
	var stats := GameState.member_stats(entry)
	var shown := 0
	for stat in UiStyle.STAT_COLUMNS:
		if str(stat[0]) == "hp":
			continue
		var at := Vector2(x + (shown % 2) * (width / 2.0 + 2.0), y + 18 + floorf(shown / 2.0) * 11)
		UiStyle.draw_glyph(_page, stat[2], at + Vector2(3, -2.2), 2.6, stat[3])
		_text(at + Vector2(9, 0), str(stat[0]).to_upper(), 6, UiStyle.TEXT_DIM, -1, UiStyle.INTERFACE)
		UiStyle.draw_text(_page, at, str(int(stats.get(stat[0], 0))), 7, UiStyle.TEXT, width / 2.0 - 3.0, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
		shown += 1
	y += 57
	UiStyle.draw_fade(_page, Vector2(x, y - 5), width, Color(UiStyle.GOLD, 0.4))
	var affinity := _affinity(build)
	var worn: Array = []
	for slot in EQUIP_SLOTS:
		var piece := GameState.worn_in(entry, slot[0])
		if piece != "":
			worn.append(str(GameData.get_equipment(piece).get("name", piece)))
	var rows := [["Weak to", ", ".join(affinity.get("weak", [])).capitalize()], ["Resists", ", ".join(affinity.get("resist", [])).capitalize()],
		["Wearing", worn[0] if worn.size() == 1 else ("%d pieces" % worn.size() if not worn.is_empty() else "")]]
	for i in rows.size():
		_text(Vector2(x, y + 4 + i * 10), rows[i][0], 6, UiStyle.GOLD, -1, UiStyle.INTERFACE)
		_text(Vector2(x + 32, y + 4 + i * 10), rows[i][1] if rows[i][1] != "" else "Nothing", 6, UiStyle.TEXT, width - 32, UiStyle.INTERFACE)


func _draw_foot(build: Dictionary) -> void:
	UiStyle.draw_panel(_page, FOOT, UiStyle.COMMAND)
	var y := FOOT.position.y
	var crest := GameData.get_crest(str(build.get("crest_id", ""))) if str(build.get("crest_id", "")) != "" else {}
	UiStyle.draw_crest(_page, Vector2(20, y + 16), 9.0, UiStyle.GOLD_BRIGHT if not crest.is_empty() else UiStyle.TEXT_DIM)
	_text(Vector2(34, y + 10), GameState.calling(build), 7, UiStyle.GOLD_BRIGHT, 80, UiStyle.INTERFACE)
	var about := UiStyle.wrap(str(crest.get("description", "")).get_slice(".", 0) + ("." if not crest.is_empty() else ""), 80, 5)
	for i in mini(2, about.size()):
		_text(Vector2(34, y + 18 + i * 7), about[i], 5, UiStyle.TEXT_DIM)
	UiStyle.draw_shade(_page, Rect2(119, y + 5, 0.5, FOOT.size.y - 10), Color(UiStyle.GOLD, 0.5), Color(UiStyle.GOLD, 0.15))
	var moves := _loadout()
	for i in moves.size():
		var move := GameData.get_move(str(moves[i]))
		var cell := Rect2(Vector2(124 + (i % 2) * 94, y + 3.5 + floorf(i / 2.0) * 13), Vector2(91, 12))
		UiStyle.draw_button(_page, cell, false)
		UiStyle.draw_glyph(_page, ActionMenu.glyph_for({"kind": "move", "move": move}), cell.position + Vector2(8, 6), 3.2, UiStyle.GOLD)
		_text(cell.position + Vector2(16, 8.4), str(move.get("name", moves[i])), 6, UiStyle.TEXT, 58, UiStyle.INTERFACE)
		if int(move.get("power", 0)) > 0:
			UiStyle.draw_text(_page, cell.position + Vector2(0, 8.4), str(int(move.power)), 6, UiStyle.TEXT_DIM, cell.size.x - 5, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)


func _draw_status() -> void:
	var build := _member_heading("Status")
	if build.is_empty():
		return
	var entry := _member()
	var stats := GameState.member_stats(entry)
	var x := CONTENT.position.x + 8
	var width := TEXT_COLUMN
	var y := CONTENT.position.y + 26
	var level_tag := ""
	if str(entry.get("id", "")) == "kai":
		var next := GameState.xp_for_next_level()
		level_tag = "Lv %d (%s)  ·  " % [GameState.level, "%d/%d XP" % [GameState.xp, next] if next > 0 else "max"]
	_text(Vector2(x, y), level_tag + GameState.calling(build), 6, UiStyle.TEXT, CONTENT.size.x - 16)
	UiStyle.draw_stat_profile(_page, Vector2(x, y + 7), width, stats)
	# Affinities and the charm: one label column, one value column.
	var rows_y := y + 54
	UiStyle.draw_fade(_page, Vector2(x, rows_y - 6), width, Color(UiStyle.GOLD, 0.4))
	var affinity := _affinity(build)
	var weak: Array = affinity.get("weak", [])
	var resist: Array = affinity.get("resist", [])
	var charm := str(entry.get("equipment", ""))
	var lines := [
		["Weak to", ", ".join(weak).capitalize() if not weak.is_empty() else "Nothing"],
		["Resists", ", ".join(resist).capitalize() if not resist.is_empty() else "Nothing"],
		["Charm", str(GameData.get_equipment(charm).get("name", charm)) if charm != "" else "None equipped"],
	]
	for i in lines.size():
		var at := Vector2(x, rows_y + 4 + i * 11)
		UiStyle.draw_text(_page, at, str(lines[i][0]), 6, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.MEDIUM)
		UiStyle.draw_text(_page, at + Vector2(48, 0), str(lines[i][1]), 6, UiStyle.TEXT, width - 48, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.REGULAR)


func _draw_abilities() -> void:
	_member_heading("Abilities")
	var loadout := _loadout()
	var x := CONTENT.position.x + 8
	for i in loadout.size():
		var move := GameData.get_move(str(loadout[i]))
		var focused_row := in_content and i == row
		var band := Rect2(x - 1, CONTENT.position.y + 19 + i * 20, TEXT_COLUMN + 4, 18.5)
		if focused_row:
			UiStyle.draw_selection_band(_page, band)
		var tile := Rect2(band.position + Vector2(3.5, 2.25), Vector2(14, 14))
		UiStyle.draw_button(_page, tile, false)
		UiStyle.draw_glyph(_page, ActionMenu.glyph_for({"kind": "move", "move": move}), tile.get_center(), 4.0, UiStyle.GOLD_BRIGHT if focused_row else UiStyle.GOLD)
		_text(band.position + Vector2(22, 8.6), str(move.get("name", loadout[i])), 7, UiStyle.GOLD_BRIGHT if focused_row else UiStyle.TEXT, 86, UiStyle.INTERFACE)
		_text(band.position + Vector2(22, 15.8), "%s  ·  %s" % [str(move.get("slot", "")).capitalize(), str(move.get("property", "")).capitalize()], 5, UiStyle.TEXT_DIM)
		UiStyle.draw_text(_page, band.position + Vector2(0, 8.6), "Power %d" % int(move.get("power", 0)), 6, UiStyle.TEXT, band.size.x - 5, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	if in_content and not loadout.is_empty():
		# What the focused move does, in the same words the battle menu uses.
		var focused := GameData.get_move(str(loadout[clampi(row, 0, loadout.size() - 1)]))
		var lines := UiStyle.wrap(str(ActionMenu._move_meta(focused).effects), TEXT_COLUMN + 14, 6)
		var top := CONTENT.position.y + 26 + loadout.size() * 20
		for i in mini(maxi(0, floori((CONTENT.end.y - 28 - top) / 8.0)), lines.size()):
			_text(Vector2(x, top + 8 * i), lines[i], 6, UiStyle.TEXT)
	var unlocked: Array = _member().get("unlocked_moves", [])
	_text(Vector2(x, CONTENT.end.y - 22), "Brace is always ready.  %d moves learned." % unlocked.size(), 6, UiStyle.TEXT_DIM)
	_text(Vector2(x, CONTENT.end.y - 13), _mastery_line(), 6, UiStyle.GOLD, CONTENT.size.x - 16, UiStyle.MEDIUM)


func _mastery_line() -> String:
	## Kai's class mastery: rank, and the next move it teaches.
	var class_id := GameState.player_class_id
	if str(_member().get("id", "")) != "kai" or class_id == "":
		return ""
	var rank := GameState.mastery_rank(class_id)
	var moves := GameState.mastery_moves(class_id)
	var ranks: Array = GameState.progression().get("mastery", {}).get("rank_xp", [])
	var line := "%s mastery %d/%d" % [class_id.capitalize(), rank, moves.size()]
	if rank < moves.size() and rank < ranks.size():
		line += "  ·  %s at %d class XP (%d)" % [str(GameData.get_move(str(moves[rank])).get("name", moves[rank])), int(ranks[rank]), int(GameState.class_xp.get(class_id, 0))]
	return line


func _draw_equip() -> void:
	var build := _member_heading("Equip")
	if build.is_empty():
		return
	var entry := _member()
	var x := CONTENT.position.x + 8
	for i in EQUIP_SLOTS.size():
		var slot := str(EQUIP_SLOTS[i][0])
		var piece_id := GameState.worn_in(entry, slot)
		var piece := GameData.get_equipment(piece_id) if piece_id != "" else {}
		var band := Rect2(x - 3, CONTENT.position.y + 19 + i * 17, TEXT_COLUMN + 8, 15.5)
		var selected := in_content and i == row
		if selected:
			UiStyle.draw_selection_band(_page, band)
		UiIcons.draw_item(_page, piece_id, Rect2(band.position + Vector2(2, 1), Vector2(13, 13)))
		_text(band.position + Vector2(18, 7), str(EQUIP_SLOTS[i][1]).to_upper(), 5, UiStyle.GOLD, -1, UiStyle.MEDIUM)
		_text(band.position + Vector2(18, 13.5), str(piece.get("name", "—")), 7, UiStyle.GOLD_BRIGHT if selected else UiStyle.TEXT, 100, UiStyle.INTERFACE)
		var kind := str(piece.get("kind", ""))
		if kind != "":
			_text(band.position + Vector2(123, 13.5), kind.capitalize(), 6, UiStyle.TEXT_DIM, -1, UiStyle.MEDIUM)
	var focus_id := GameState.worn_in(entry, str(EQUIP_SLOTS[clampi(row, 0, EQUIP_SLOTS.size() - 1)][0])) if in_content else ""
	var note := str(GameData.get_equipment(focus_id).get("description", "")) if focus_id != "" else "Gear is bought from traders; each piece suits certain classes."
	var lines := UiStyle.wrap(note, TEXT_COLUMN, 6)
	for i in mini(2, lines.size()):
		_text(Vector2(x, CONTENT.position.y + 99 + 8 * i), lines[i], 6, UiStyle.TEXT_DIM)
	var stats := GameState.member_stats(entry)
	var bonus := {}
	for piece_id in GameState.worn_pieces(entry):
		for effect in GameData.get_equipment(str(piece_id)).get("effects", []):
			if str(effect.get("type", "")) == "stat_bonus":
				bonus[str(effect.stat)] = int(bonus.get(str(effect.stat), 0)) + int(effect.amount)
	var parts: Array = []
	for stat in ["atk", "mag", "def", "res", "spd"]:
		var total := int(stats.get(stat, 0)) + int(bonus.get(stat, 0))
		parts.append("%s %d%s" % [stat.to_upper(), total, "" if int(bonus.get(stat, 0)) == 0 else " (%+d)" % int(bonus[stat])])
	_text(Vector2(x, CONTENT.end.y - 13), "  ".join(parts), 6, UiStyle.GOLD, CONTENT.size.x - 16, UiStyle.MEDIUM)


func _draw_class() -> void:
	## Crest and class on one page: what he is, how the gauge fills, when it
	## can be let go and what that does.
	var build := _member_heading("Class")
	if build.is_empty():
		return
	var x := CONTENT.position.x + 8
	var crest_id := str(build.get("crest_id", ""))
	var class_id := str(build.get("class_id", ""))
	if crest_id == "":
		var plain := "No Crest. Greymere has never had much use for them." if class_id == "" else "%s. No Crest, so nothing to awaken." % GameState.calling(build)
		_text(Vector2(x, CONTENT.position.y + 28), plain, 7, UiStyle.TEXT_DIM, CONTENT.size.x - 16)
		if class_id == "":
			_text(Vector2(x, CONTENT.position.y + 41), "A Crest decides what class a Duelist fights as.", 7, UiStyle.TEXT_DIM, CONTENT.size.x - 16)
		return
	var crest := GameData.get_crest(crest_id)
	var hue: Color = CREST_HUES.get(str(crest.get("visual_theme", {}).get("palette", "")), CREST_HUES.get(crest_id.trim_suffix("_crest"), UiStyle.GOLD))
	var picture := UiArt.picture("crests", crest_id)
	if picture != null:
		var room := Vector2(74, 106)
		var fitted := picture.get_size() * minf(room.x / picture.get_width(), room.y / picture.get_height())
		_page.draw_texture_rect(picture, Rect2(CONTENT.position + Vector2(CONTENT.size.x - 41, 74) - fitted / 2.0, fitted), false)
	else:
		UiStyle.draw_gem(_page, CONTENT.position + Vector2(CONTENT.size.x - 41, 74), 38.0, hue)
	var tile := Rect2(Vector2(x, CONTENT.position.y + 18), Vector2(15, 15))
	UiStyle.draw_gradient(_page, tile, Color(hue, 0.4), Color(hue, 0.12), false, 4.0)
	UiStyle.draw_edge(_page, tile, UiStyle.GOLD_BRIGHT, Color(UiStyle.GOLD, 0.6), false, 4.0)
	UiStyle.draw_crest(_page, tile.get_center(), 4.6, UiStyle.GOLD_BRIGHT)
	_text(Vector2(x + 20, CONTENT.position.y + 25.5), GameState.calling(build), 9, UiStyle.TEXT, -1, UiStyle.INTERFACE)
	var role := str(GameData.get_class_record(class_id).get("role", "")).replace("_", " ").capitalize() if class_id != "" else "No class until it settles"
	_text(Vector2(x + 20, CONTENT.position.y + 32.5), role, 5, UiStyle.TEXT_DIM, -1, UiStyle.MEDIUM)
	var column := TEXT_COLUMN - 8
	var y := CONTENT.position.y + 42.0
	for line in UiStyle.wrap(str(crest.get("description", "")), column, 6):
		_text(Vector2(x, y), line, 6, UiStyle.TEXT)
		y += 7.5
	y += 2.0
	_text(Vector2(x, y), "Resonance from", 6, UiStyle.GOLD, -1, UiStyle.MEDIUM)
	var gains: Dictionary = crest.get("resonance_gain", {})
	for event in gains:
		y += 7.5
		_text(Vector2(x, y), str(RESONANCE_EVENTS.get(str(event), str(event).replace("_", " ").capitalize())), 6, UiStyle.TEXT_DIM, 100)
		UiStyle.draw_text(_page, Vector2(x, y), "+%d" % int(gains[event]), 6, UiStyle.TEXT, 112, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	y += 10.0
	_text(Vector2(x, y), "Awakens at", 6, UiStyle.GOLD, -1, UiStyle.MEDIUM)
	_text(Vector2(x + 36, y), CrestRuntime.condition_text(crest), 6, UiStyle.TEXT, column - 36)
	for line in UiStyle.wrap(CrestRuntime.effect_text(crest.get("awakening_effect", {})), column, 6):
		y += 7.5
		_text(Vector2(x, y), line, 6, UiStyle.TEXT_DIM)
	_text(Vector2(x, CONTENT.end.y - 5), _mastery_line(), 5, UiStyle.GOLD, CONTENT.size.x - 16, UiStyle.MEDIUM)


func _draw_entities() -> void:
	var build := _member_heading("Bonded Entities")
	if build.is_empty():
		return
	var x := CONTENT.position.x + 8
	var entity_id := str(build.get("entity_id", ""))
	if entity_id == "":
		_text(Vector2(x, CONTENT.position.y + 28), "No Bonded Entity.", 7, UiStyle.TEXT_DIM)
		_text(Vector2(x, CONTENT.position.y + 41), "A bonded Entity can grant an additional move.", 7, UiStyle.TEXT_DIM)
		return
	var entity := GameData.get_entity(entity_id)
	UiStyle.draw_selection_band(_page, Rect2(x - 3, CONTENT.position.y + 19, CONTENT.size.x - 10, 14))
	UiStyle.draw_glyph(_page, "skill", Vector2(x + 4, CONTENT.position.y + 26), 3.0, UiStyle.GOLD)
	_text(Vector2(x + 13, CONTENT.position.y + 29), str(entity.get("name", entity_id)), 8, UiStyle.GOLD_BRIGHT, -1, UiStyle.INTERFACE)
	_page.draw_multiline_string(UiStyle.font(UiStyle.REGULAR), Vector2(x, CONTENT.position.y + 40), str(entity.get("description", "")), HORIZONTAL_ALIGNMENT_LEFT, CONTENT.size.x - 16, 6, 4, UiStyle.TEXT)
	var granted := str(entity.get("granted_move", ""))
	if granted != "" and GameData.has_move(granted):
		_text(Vector2(x, CONTENT.end.y - 24), "Grants", 6, UiStyle.GOLD, -1, UiStyle.MEDIUM)
		_text(Vector2(x + 34, CONTENT.end.y - 24), str(GameData.get_move(granted).get("name", granted)), 7)


const LIST_WIDTH := 122.0
const LIST_ROWS := 7

func _draw_inventory() -> void:
	_heading("Inventory")
	var items := _items()
	var x := CONTENT.position.x + 8
	var top := CONTENT.position.y + 19
	if items.is_empty():
		_text(Vector2(x, top + 9), "Nothing in the bag.", 7, UiStyle.TEXT_DIM)
	var selected := clampi(row if in_content else 0, 0, maxi(0, items.size() - 1))
	var first := clampi(selected - LIST_ROWS + 2, 0, maxi(0, items.size() - LIST_ROWS))
	for i in range(first, mini(first + LIST_ROWS, items.size())):
		var band := Rect2(x - 1, top + (i - first) * 13.5, LIST_WIDTH, 12.5)
		if i == selected:
			UiStyle.draw_selection_band(_page, band)
		UiIcons.draw_item(_page, str(items[i].id), Rect2(band.position + Vector2(4, 0.75), Vector2(11, 11)))
		var ink := UiStyle.GOLD_BRIGHT if i == selected else UiStyle.TEXT
		_text(band.position + Vector2(19, 8.8), items[i].name, 7, ink, LIST_WIDTH - 40, UiStyle.INTERFACE)
		UiStyle.draw_text(_page, band.position + Vector2(0, 8.8), "×%d" % items[i].count, 7, ink, LIST_WIDTH - 5, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.INTERFACE)
	if not items.is_empty():
		# The focused item, large, with what it does and who receives it:
		# never a guess, and always with their HP in view.
		var column := Rect2(x + LIST_WIDTH + 8, top, CONTENT.end.x - x - LIST_WIDTH - 15, 0)
		_page.draw_rect(Rect2(column.position.x - 5, top, UiStyle.HAIR, 108), Color(UiStyle.GOLD, 0.22))
		var middle := Vector2(column.position.x + column.size.x / 2.0, top + 21)
		for i in 6:
			_page.draw_circle(middle, 23.0 - i * 3.2, Color(UiStyle.GOLD, 0.025))
		var picture := UiArt.picture("items", str(items[selected].id))
		var box := Rect2(middle - Vector2(20, 20), Vector2(40, 40))
		if picture != null:
			_page.draw_texture_rect(picture, box, false)
		else:
			UiIcons.draw_item(_page, str(items[selected].id), box)
		var y := top + 50.0
		_text(Vector2(column.position.x, y), str(items[selected].name), 8, UiStyle.TEXT, column.size.x, UiStyle.INTERFACE)
		UiStyle.draw_fade(_page, Vector2(column.position.x, y + 3.5), column.size.x, Color(UiStyle.GOLD, 0.6))
		var lines := UiStyle.wrap(str(items[selected].text), column.size.x, 6)
		for i in mini(4, lines.size()):
			_text(Vector2(column.position.x, y + 12 + 7.5 * i), lines[i], 6, UiStyle.TEXT_DIM)
		var entry := _member()
		var hp := GameState.member_hp(entry)
		var hp_max := GameState.member_max_hp(entry)
		var target := Rect2(column.position.x, top + 88, column.size.x, 20)
		UiStyle.draw_button(_page, target, false)
		_text(target.position + Vector2(5, 8), "Use on", 5, UiStyle.GOLD, -1, UiStyle.MEDIUM)
		UiStyle.draw_text(_page, target.position + Vector2(0, 8), "%d / %d" % [hp, hp_max], 5,
			UiStyle.HP_LOW if hp * 2 <= hp_max else UiStyle.TEXT_DIM, target.size.x - 5, HORIZONTAL_ALIGNMENT_RIGHT, UiStyle.MEDIUM)
		UiStyle.draw_text(_page, target.position + Vector2(5, 16.5), ("‹ %s ›" if GameState.party.size() > 1 else "%s") % UnitStatusPanel.fit_text(str(entry.get("name", "")), 7, UiStyle.INTERFACE, target.size.x - 18), 7,
			UiStyle.TEXT, target.size.x - 10, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	var charms: Array = GameState.equipment_owned
	if not charms.is_empty() and status_text == "":
		var names: Array = charms.map(func(c): return str(GameData.get_equipment(str(c)).get("name", c)))
		_text(Vector2(x, CONTENT.end.y - 4), "Gear: " + ", ".join(names), 5, UiStyle.TEXT_DIM, CONTENT.size.x - 16)


func _journal_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if journal_filter == LORE_FILTER:
		# What Kai has read of Eidros (lore.yaml), in authored order.
		for entry: Dictionary in GameState.lore_found():
			entries.append(entry)
		return entries
	for quest: Dictionary in GameData.datasets.get("quests", {}).values():
		var state := GameState.quest_state(quest)
		if journal_filter == 2 and state == "complete":
			entries.append(quest)
		elif state == "active" and ((journal_filter == 0 and quest.kind == "main") or (journal_filter == 1 and quest.kind == "side")):
			entries.append(quest)
	return entries


func _draw_lore(entries: Array[Dictionary], x: float) -> void:
	var selected := clampi(row, 0, entries.size() - 1)
	var start := clampi(selected - 2, 0, maxi(0, entries.size() - 6))
	for i in range(start, mini(start + 6, entries.size())):
		var y := CONTENT.position.y + 37 + (i - start) * 14
		if i == selected:
			UiStyle.draw_selection_band(_page, Rect2(x, y, 92, 13))
		_text(Vector2(x + 5, y + 9), str(entries[i].title), 6, UiStyle.GOLD_BRIGHT if i == selected else UiStyle.TEXT, 88, UiStyle.MEDIUM)
	var entry := entries[selected]
	var detail_x := x + 100.0
	var y := CONTENT.position.y + 42
	_text(Vector2(detail_x, y), str(entry.found), 6, UiStyle.GOLD, 116, UiStyle.MEDIUM)
	y += 10
	for line in UiStyle.wrap(str(entry.text), 114, 6, UiStyle.MEDIUM):
		_text(Vector2(detail_x, y), line, 6, UiStyle.TEXT, 116, UiStyle.MEDIUM)
		y += 8


func _map_quest() -> Dictionary:
	return QuestMap.followed_quest()


func _draw_journal() -> void:
	_heading("Quest Journal")
	var x := CONTENT.position.x + 7
	for i in FILTERS.size():
		var chip := Rect2(x + i * 54, CONTENT.position.y + 18, 51, 14)
		if i == journal_filter:
			UiStyle.draw_selection_band(_page, chip)
		UiStyle.draw_text(_page, chip.position + Vector2(0, 10), FILTERS[i], 8,
			UiStyle.GOLD_BRIGHT if i == journal_filter else UiStyle.TEXT_DIM, chip.size.x,
			HORIZONTAL_ALIGNMENT_CENTER, UiStyle.INTERFACE)
	var entries := _journal_entries()
	if entries.is_empty():
		_text(Vector2(x + 3, CONTENT.position.y + 49),
			["No active main quests.", "No active side quests.", "No completed quests yet.",
			 "Nothing read yet. Old stones remember things."][journal_filter], 8, UiStyle.TEXT_DIM)
		return
	if journal_filter == LORE_FILTER:
		_draw_lore(entries, x)
		return
	var selected := clampi(row, 0, entries.size() - 1)
	var start := clampi(selected - 2, 0, maxi(0, entries.size() - 6))
	for i in range(start, mini(start + 6, entries.size())):
		var quest := entries[i]
		var y := CONTENT.position.y + 37 + (i - start) * 14
		if i == selected:
			UiStyle.draw_selection_band(_page, Rect2(x, y, 92, 13))
		var title := str(quest.name)
		if quest.id == GameState.tracked_quest_id:
			UiIcons.draw_icon(_page, "objective", Vector2(x + 4, y + 2.5), UiStyle.GOLD_BRIGHT)
			title = "     " + title
		_text(Vector2(x + 5, y + 9), title, 7, UiStyle.GOLD_BRIGHT if i == selected else UiStyle.TEXT, 88, UiStyle.MEDIUM)
	var quest := entries[selected]
	var detail_x := x + 100.0
	var y := CONTENT.position.y + 46
	var steps: Array = quest.steps
	_text(Vector2(detail_x, y), "%d / %d objectives" % [GameState.quest_steps_done(quest), steps.size()], 8, UiStyle.GOLD_BRIGHT, 110, UiStyle.INTERFACE)
	UiStyle.draw_bar(_page, Rect2(detail_x, y + 4, 108, 3),
		float(GameState.quest_steps_done(quest)) / maxf(1.0, steps.size()), UiStyle.RS_FILL, UiStyle.RS_FILL_LIGHT)
	y += 20
	var detail := str(QuestMap.objective(quest).get("text", quest.get("summary", "")))
	for line in UiStyle.wrap(detail, 107, 8, UiStyle.MEDIUM):
		_text(Vector2(detail_x, y), line, 8, UiStyle.TEXT, 110, UiStyle.MEDIUM)
		y += 10
	var goal := QuestMap.destination(quest)
	if not goal.is_empty():
		_text(Vector2(detail_x, y + 3), str(WorldCatalog.location(goal[0]).get("name", "")),
			6, UiStyle.GOLD, 109, UiStyle.MEDIUM)


func _draw_map() -> void:
	var quest := _map_quest()
	var goal := QuestMap.destination(quest)
	var id := GameState.location_id
	if show_destination and not goal.is_empty():
		id = str(goal[0])
	var location := WorldCatalog.location(id)
	_heading("Map  ·  %s" % str(location.get("name", id)))
	var local := id == GameState.location_id
	var target := QuestMap.local_waypoint(goal) if local else Vector2i(goal[1], goal[2])
	var chart := Rect2(CONTENT.position + Vector2(6, 18), Vector2(CONTENT.size.x - 12, 89))
	QuestMap.draw_map(_page, chart, location, GameState.player_tile if local else Vector2i(-1, -1), target, true)
	var caption := "Blue arrow: you  ·  Pale marks: ways out" if local else "Objective area"
	if target.x >= 0:
		caption += "  ·  Gold marker: %s" % ("Next exit" if local and goal[0] != id else "Objective")
	_text(CONTENT.position + Vector2(7, 118), caption, 6, UiStyle.TEXT_DIM)
	var detail := str(QuestMap.objective(quest).get("text", "No active objective"))
	_text(CONTENT.position + Vector2(7, 129), detail, 7, UiStyle.TEXT, CONTENT.size.x - 14, UiStyle.MEDIUM)


func _draw_settings() -> void:
	_heading("Settings")
	# The rows themselves are SettingsPanel, shared with the title screen.


func _draw_save() -> void:
	_heading("Save")
	var x := CONTENT.position.x + 8
	if GameState.temporary_playtest:
		_text(Vector2(x, CONTENT.position.y + 30), "Temporary playtest. Story saving is paused.", 7, UiStyle.TEXT)
		return
	var where := str(WorldCatalog.location(GameState.location_id).get("name", GameState.location_id))
	_text(Vector2(x, CONTENT.position.y + 30), "Save your progress at %s." % where.capitalize(), 7, UiStyle.TEXT, CONTENT.size.x - 16)
	_text(Vector2(x, CONTENT.position.y + 44), "The game also saves itself at rest points and between areas.", 6, UiStyle.TEXT_DIM, CONTENT.size.x - 16)
	if in_content and status_text == "":
		_text(Vector2(x, CONTENT.position.y + 62), "Confirm to save.", 7, UiStyle.GOLD_BRIGHT)


func _draw_title() -> void:
	_heading("Title")
	var x := CONTENT.position.x + 8
	_text(Vector2(x, CONTENT.position.y + 30), "Return to the title screen.", 7)
	_text(Vector2(x, CONTENT.position.y + 44), "Anything since your last save is lost.", 6, UiStyle.TEXT_DIM)
	if in_content:
		_text(Vector2(x, CONTENT.position.y + 62), "Confirm to leave.", 7, UiStyle.GOLD_BRIGHT)


func _draw_debug() -> void:
	_heading("Debug (temporary, saving disabled on use)")
	var x := CONTENT.position.x + 8
	var first := clampi(row - 7, 0, maxi(DEBUG_ROWS.size() - 14, 0))
	for i in range(first, mini(first + 14, DEBUG_ROWS.size())):
		var y := CONTENT.position.y + 22 + (i - first) * 7.5
		var label := str(DEBUG_ROWS[i][1])
		var values := _debug_values(DEBUG_ROWS[i][0])
		if not values.is_empty():
			label += ": < %s >" % values[int(debug_choices.get(DEBUG_ROWS[i][0], 0)) % values.size()]
		if str(DEBUG_ROWS[i][0]) == "class":
			label += ":  < %s >" % CLASSES[_class_index()].capitalize()
		var selected := in_content and i == row
		if selected:
			UiStyle.draw_selection_band(_page, Rect2(x - 3, y - 5.6, CONTENT.size.x - 10, 6.8), UiStyle.COMMAND)
		_text(Vector2(x, y), label, 6, UiStyle.GOLD_BRIGHT if selected else UiStyle.TEXT, CONTENT.size.x - 16, UiStyle.MEDIUM)
