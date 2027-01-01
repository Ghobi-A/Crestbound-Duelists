extends Node
## Deterministic screenshot harness for visual regression baselines.
##
## Run with a fixed frame delta so every animation phase is reproducible:
##   godot --path game --fixed-fps 60 --resolution 1920x1080 \
##     res://scenes/tools/screenshot_capture.tscn -- --target=overworld --out=/abs/dir
##
## Layout stays on the 320x180 logical canvas; Godot's canvas_items stretch
## draws it at the window's integer multiple (2x 640x360, 4x 720p, 6x 1080p),
## so source art is sampled at the real output resolution. The capture is the
## root viewport texture at that size, never an OS-window or browser grab.
##
## Targets:
##   boot          — title screen with the main menu.
##   class_select / controls — the title's class choice and controls screens.
##   party_setup   — pre-battle roster and formation screen.
##   overworld     — Greymere at the default spawn tile.
##   battle        — Hollow Court, round 1, command menu open.
##   battle_target — Hollow Court, round 1, first move opened against the
##                   first target (shows the target-highlight ring/dim).
##   battle_preview — every action chosen; the round preview is open.
##   party_formation — party setup with a reordered, all-front formation.
##   dialogue_long — the longest Greymere line with a portrait.
##   dialogue_scene — a staged story scene with two speakers (post_battle).
##   victory_rewards — the result screen with a full set of reward lines.
##   marks_<bout>  — an examiner's mark sheet (garrick, road, rin).
##   victory / defeat — result screens via test-only health fixtures.
##   class_<id>    — Greymere town square as each of Kai's six classes.
##   gell_shop / joey_home / kai_house — the explorable homes and shop.
##   east_lane     — the east lane with the shop, Joey's home and Kai's house.
##
## The harness seeds a canonical GameState (warrior, onboarding flags set),
## instantiates the target scene as a sibling, advances scripted `interact`
## presses on fixed frame counts, then writes <out>/<name>.png at the window
## resolution. Exits with code 0 on success.

const ERRANDS := ["lena_herbs_asked", "gell_crates_asked", "crates_picked", "ferris_ledger_asked", "joey_training_asked"]   # side quests under way
const SCENE_PATHS := {
	"route_01": "res://scenes/overworld/route_01.tscn",
	"route_grass": "res://scenes/overworld/route_01.tscn",
	"route_clearing": "res://scenes/overworld/route_01.tscn",
	"battle_route": "res://scenes/battle/party_battle.tscn",
	"boot": "res://scenes/boot/boot.tscn",
	"title_settings": "res://scenes/boot/boot.tscn",
	"quick_battle": "res://scenes/ui/quick_battle.tscn",
	"move_preview": "res://scenes/ui/move_preview.tscn",
	"class_select": "res://scenes/boot/boot.tscn",
	"controls": "res://scenes/boot/boot.tscn",
	"party_setup": "res://scenes/ui/party_setup.tscn",
	"overworld": "res://scenes/overworld/greymere.tscn",
	"battle": "res://scenes/battle/party_battle.tscn",
	"battle_target": "res://scenes/battle/party_battle.tscn",
	"lena_house": "res://scenes/overworld/lena_house.tscn",
	"inn": "res://scenes/overworld/inn.tscn",
	"silas_study": "res://scenes/overworld/silas_study.tscn",
	"gell_shop": "res://scenes/overworld/gell_shop.tscn",
	"shop_open": "res://scenes/overworld/gell_shop.tscn",
	"shop_gear": "res://scenes/overworld/gell_shop.tscn",
	"shop_purchased": "res://scenes/overworld/gell_shop.tscn",
	"shop_insufficient": "res://scenes/overworld/gell_shop.tscn",
	"inventory_open": "res://scenes/overworld/greymere.tscn",
	"inventory_used": "res://scenes/overworld/greymere.tscn",
	"pause_menu": "res://scenes/overworld/greymere.tscn",
	# menu_<tab>: the field menu open on one tab (PauseMenu.TABS).
	"menu_party": "res://scenes/overworld/greymere.tscn",
	"menu_party_mage": "res://scenes/overworld/greymere.tscn",
	"menu_status": "res://scenes/overworld/greymere.tscn",
	"menu_abilities": "res://scenes/overworld/greymere.tscn",
	"menu_equip": "res://scenes/overworld/greymere.tscn",
	"menu_abilities_list": "res://scenes/overworld/greymere.tscn",
	"menu_equip_list": "res://scenes/overworld/greymere.tscn",
	"menu_class": "res://scenes/overworld/greymere.tscn",
	"menu_entities": "res://scenes/overworld/greymere.tscn",
	"menu_inventory": "res://scenes/overworld/greymere.tscn",
	"menu_journal": "res://scenes/overworld/greymere.tscn",
	"menu_map": "res://scenes/overworld/greymere.tscn",
	"menu_lore": "res://scenes/overworld/greymere.tscn",
	"minigame_goats": "res://scenes/overworld/greymere.tscn",
	"minigame_fountain": "res://scenes/overworld/greymere.tscn",
	"menu_settings": "res://scenes/overworld/greymere.tscn",
	"menu_debug": "res://scenes/overworld/greymere.tscn",
	"joey_home": "res://scenes/overworld/joey_home.tscn",
	"kai_house": "res://scenes/overworld/kai_house.tscn",
	"east_lane": "res://scenes/overworld/greymere.tscn",
	"town_square": "res://scenes/overworld/greymere.tscn",
	"court_gate": "res://scenes/overworld/greymere.tscn",
	"west_lane": "res://scenes/overworld/greymere.tscn",
	"dialogue_portrait": "res://scenes/overworld/greymere.tscn",
	"dialogue_notice": "res://scenes/overworld/greymere.tscn",
	"dialogue_long": "res://scenes/overworld/greymere.tscn",
	"dialogue_scene": "res://scenes/overworld/greymere.tscn",
	"battle_preview": "res://scenes/battle/party_battle.tscn",
	"party_formation": "res://scenes/ui/party_setup.tscn",
	"victory": "res://scenes/battle/party_battle.tscn",
	"defeat": "res://scenes/battle/party_battle.tscn",
	"victory_rewards": "res://scenes/battle/party_battle.tscn",
	"battle_1v1": "res://scenes/battle/party_battle.tscn",
	"battle_2v2": "res://scenes/battle/party_battle.tscn",
	"battle_3v1": "res://scenes/battle/party_battle.tscn",
}
# The story in its real state: the place, the stage and flags that put the
# right people there, and where Kai stands (arrival scenes play). `line` reads
# on that many lines first; `class` dresses Kai.
const STORY_SHOTS := {
	"talk_lena": {"location": "lena_house", "tile": [6, 11], "facing": [0, -1], "stage": "village", "dialogue": "lena_talk"},
	"talk_silas": {"location": "silas_study", "tile": [10, 10], "facing": [0, -1], "stage": "village", "dialogue": "silas_talk"},
	"talk_gell": {"location": "gell_shop", "tile": [11, 7], "facing": [0, -1], "stage": "village", "dialogue": "gell_talk"},
	"talk_senna": {"location": "inn", "tile": [12, 5], "facing": [0, -1], "stage": "village", "dialogue": "senna_talk"},
	"talk_tamsin": {"location": "greymere", "tile": [23, 25], "facing": [1, 0], "stage": "village", "dialogue": "fountain_tamsin"},
	"talk_orrin": {"location": "greymere", "tile": [20, 7], "facing": [0, -1], "stage": "village", "dialogue": "watchman_flavor"},
	"aftermath_square": {"location": "greymere", "tile": [17, 15], "facing": [0, -1], "stage": "aftermath", "flags": ["seen_aftermath", "kai_bonded"]},
	"chest_shut": {"location": "kai_house", "tile": [15, 8], "facing": [0, -1], "stage": "village", "flags": ["seen_morning_wake"]},
	"chest_opened": {"location": "kai_house", "tile": [15, 8], "facing": [0, -1], "stage": "village", "flags": ["seen_morning_wake", "kai_chest_opened"]},
	"room_registry": {"location": "civara_registry", "tile": [10, 10], "facing": [0, -1], "stage": "civara", "flags": ["arrived_civara", "seen_civara_arrive"]},
	"room_provisioner": {"location": "civara_provisioner", "tile": [10, 10], "facing": [0, -1], "stage": "civara", "flags": ["arrived_civara", "seen_civara_arrive"]},
	"talk_clerk": {"location": "civara_forecourt", "tile": [13, 11], "facing": [0, -1], "stage": "civara", "flags": ["arrived_civara", "seen_civara_arrive"], "dialogue": "civara_clerk"},
	"civara_square": {"location": "civara_forecourt", "tile": [15, 14], "facing": [0, -1], "stage": "civara", "flags": ["arrived_civara", "seen_civara_arrive"]},
	"talk_ferris": {"location": "greymere", "tile": [14, 28], "facing": [0, -1], "stage": "village", "dialogue": "ferris_talk"},
	"talk_stranger": {"location": "greymere", "tile": [6, 28], "facing": [0, -1], "stage": "village", "dialogue": "stranger_talk"},
	"talk_assessor": {"location": "civara_hall", "tile": [7, 6], "facing": [-1, 0], "stage": "aftermath", "dialogue": "assessor_hall"},
	"story_kai_house": {"location": "kai_house", "spawn": "bed"},
	"quests_followed": {"location": "greymere", "tile": [17, 18], "facing": [0, 1], "stage": "village", "follow": 2,
		"flags": ERRANDS},
	"story_spar": {"location": "greymere", "tile": [15, 21], "facing": [0, -1], "dialogue": "joey_talk"},
	"story_cordon": {"location": "greymere", "tile": [17, 11], "facing": [0, -1], "stage": "cordon", "flags": ["almyra_arrived", "cordon_up", "seen_almyra_arrives"], "dialogue": "danfor_cordon"},
	"story_greymaw_den": {"location": "route_01", "tile": [6, 28], "stage": "village", "facing": [1, 0]},
	"story_waystone": {"location": "greymere", "tile": [33, 8], "stage": "village", "facing": [-1, 0]},
	"story_court_stair": {"location": "court_stair", "spawn": "entrance", "stage": "incident"},
	"story_court_gallery": {"location": "court_gallery", "spawn": "almyra", "stage": "incident", "flags": ["seen_court_stair_arrive"]},
	"story_court_water": {"location": "court_gallery", "tile": [16, 11], "facing": [0, -1], "stage": "incident", "flags": ["seen_court_stair_arrive", "seen_court_gallery_arrive", "court_gallery_husk_won"]},
	"story_court_chamber": {"location": "court_chamber", "spawn": "entrance", "stage": "incident"},
	"story_crest_choice": {"location": "court_chamber", "stage": "incident", "tile": [14, 9], "facing": [0, -1], "flags": ["kai_bonded", "court_protect_joey_won", "court_anchor_won", "seen_chamber_joey", "seen_chamber_anchor", "seen_chamber_bond", "seen_chamber_choir"], "profile": "kai_unsettled", "dialogue": "chamber_choir", "crest": 0},
	"story_crest_sure": {"location": "court_chamber", "stage": "incident", "tile": [14, 9], "facing": [0, -1], "flags": ["kai_bonded", "court_protect_joey_won", "court_anchor_won", "seen_chamber_joey", "seen_chamber_anchor", "seen_chamber_bond", "seen_chamber_choir"], "profile": "kai_unsettled", "dialogue": "chamber_choir", "crest": 4, "sure": true},
	"story_aftermath": {"location": "greymere", "spawn": "aftermath", "stage": "incident", "flags": ["court_sealed_choir_won", "kai_bonded"], "profile": "kai_unsettled"},
	"story_civara": {"location": "civara_forecourt", "spawn": "entrance", "stage": "civara"},
	"story_rejected_grave": {"location": "route_01", "tile": [7, 29], "stage": "aftermath", "facing": [-1, 0], "profile": "kai_unsettled"},
	"story_classification": {"location": "civara_hall", "spawn": "entrance", "stage": "civara", "flags": ["arrived_civara", "seen_civara_arrive"]},
	# Chapter Two's opening.
	"two_borrowed_room": {"location": "registry_room", "spawn": "bed", "stage": "festival", "class": "warrior", "flags": ["seen_ch2_wake"]},
	"two_forecourt": {"location": "civara_forecourt", "spawn": "registry_return", "stage": "festival", "class": "warrior", "flags": ["seen_ch2_wake"]},
	"two_forum": {"location": "civara_forum", "tile": [19, 22], "facing": [0, -1], "stage": "festival", "class": "warrior", "flags": ["seen_ch2_forum"]},
	"two_accord_hall": {"location": "accord_hall", "tile": [13, 10], "facing": [0, -1], "stage": "registration", "class": "warrior", "flags": ["seen_ch2_answering"]},
	"two_rusk": {"location": "accord_hall", "tile": [18, 10], "facing": [0, -1], "stage": "registration", "class": "warrior", "flags": ["seen_ch2_answering", "registered"], "dialogue": "ch2_rusk", "line": 1},
	"two_yard": {"location": "trial_yard", "tile": [19, 15], "facing": [0, -1], "stage": "practicals", "class": "warrior", "flags": ["seen_ch2_yard", "medical_done", "garrick_met", "arena_watched"]},
	"two_arena": {"location": "trial_yard", "tile": [25, 9], "facing": [0, -1], "stage": "candidates", "class": "warrior", "flags": ["seen_ch2_yard", "medical_done", "garrick_met"], "dialogue": "ch2_arena", "line": 2},
	"two_lodge": {"location": "candidates_lodge", "tile": [9, 9], "facing": [0, -1], "stage": "lodge_night", "class": "warrior", "flags": ["seen_ch2_night"]},
	"two_gate": {"location": "crossing_gate", "tile": [15, 15], "facing": [0, -1], "stage": "crossing", "class": "warrior", "flags": ["seen_ch2_gate"]},
	"two_lower_civara": {"location": "lower_civara", "tile": [24, 13], "facing": [1, 0], "stage": "candidates", "class": "warrior", "flags": ["medical_done", "seep_heard"]},
}
# Chapter One battles as the story fights them (round-1 command menu).
const STORY_BATTLES := {
	"battle_spar": {"encounter": "greymere_spar_danfor"},
	"battle_greymaw": {"encounter": "greymaw_den"},
	"battle_protect_joey": {"encounter": "court_protect_joey"},
	"battle_choir": {"encounter": "court_sealed_choir", "profile": "kai_unsettled"},
	"battle_assessment": {"encounter": "civara_assessment_mage", "class": "mage"},
	"battle_kai_warrior": {"encounter": "civara_assessment_warrior", "class": "warrior"},
	"battle_kai_guardian": {"encounter": "civara_assessment_guardian", "class": "guardian"},
	"battle_kai_mage": {"encounter": "civara_assessment_mage", "class": "mage"},
	"battle_kai_sorcerer": {"encounter": "civara_assessment_sorcerer", "class": "sorcerer"},
	"battle_kai_assassin": {"encounter": "civara_assessment_assassin", "class": "assassin"},
	"battle_kai_neutral": {"encounter": "civara_assessment_neutral", "class": "neutral"},
	"battle_rejected": {"encounter": "the_rejected", "profile": "kai_unsettled", "stage": "aftermath"},
	"battle_practical_garrick": {"encounter": "trial_practical_garrick", "class": "warrior", "stage": "practicals"},
	"battle_practical_road": {"encounter": "trial_practical_road", "class": "warrior", "stage": "practicals"},
	"battle_duel_rin": {"encounter": "trial_duel_rin_warrior", "class": "warrior", "stage": "duel"},
	"marks_garrick": {"encounter": "trial_practical_garrick", "class": "warrior", "stage": "practicals"},
	"marks_road": {"encounter": "trial_practical_road", "class": "warrior", "stage": "practicals"},
	"marks_rin": {"encounter": "trial_duel_rin_warrior", "class": "warrior", "stage": "duel"},
	"battle_seep": {"encounter": "lower_civara_seep_open", "class": "warrior", "stage": "candidates"},
}
const LOGICAL := Vector2i(320, 180)

const SETTLE_FRAMES := 30
const PRESS_GAP_FRAMES := 6
const REVIEW_CLASSES := ["neutral", "warrior", "guardian", "mage", "sorcerer", "assassin"]

var target := "overworld"
var out_dir := ""


func _ready() -> void:
	_parse_args()
	if not SCENE_PATHS.has(target) and not (target.begins_with("class_") and target.trim_prefix("class_") in REVIEW_CLASSES) \
			and _story_shot().is_empty() and _battle_shot().is_empty() or out_dir == "":
		push_error("Usage: -- --target=<%s> --out=<dir>" % "|".join(SCENE_PATHS.keys()))
		get_tree().quit(2)
		return
	seed(41)
	_seed_state()
	await get_tree().process_frame
	var scene_path: String = str(SCENE_PATHS.get(target, SCENE_PATHS.town_square))
	if not _story_shot().is_empty():
		scene_path = str(WorldCatalog.location(str(_story_shot().location)).scene)
	elif not _battle_shot().is_empty():
		scene_path = SCENE_PATHS.battle
	var scene: Node = load(scene_path).instantiate()
	get_tree().root.add_child(scene)
	await _frames(SETTLE_FRAMES)
	if target in ["battle", "battle_target", "battle_1v1", "battle_2v2", "battle_3v1", "battle_route"] or not _battle_shot().is_empty():
		# battle_intro is 3 entries totalling 6 lines; one press per line
		# leaves the round-1 command menu open.
		for _page in 100:
			if not scene.dialogue.active:
				break
			await _press_times(1)
		await _frames(SETTLE_FRAMES)
		if target.begins_with("marks_"):
			# The examiner's sheet, as the bout stands after its first line.
			scene.hud.visible = false
			var sheet := MarkSheet.new()
			scene.add_child(sheet)
			sheet.show_sheet(scene.marks.evaluate(scene.runtime, target != "marks_rin"), ["Party fully restored"])
			sheet._finish_writing()
			await _frames(60)
		if target == "battle_target":
			# Open the first move to leave target selection active, so
			# the baseline shows the highlight ring and dimming.
			await _press_times(1)
	elif target in ["battle_preview", "victory", "defeat"]:
		await _drive_battle(scene)
	elif target == "title_settings":
		scene._screen = scene.Screen.SETTINGS
		scene._settings.active = true
		scene._refresh()
	elif target in ["class_select", "controls"]:
		scene._screen = scene.Screen.CLASS_SELECT if target == "class_select" else scene.Screen.CONTROLS
		scene._refresh()
	elif target in ["dialogue_portrait", "dialogue_notice", "dialogue_long", "dialogue_scene"]:
		var dialogue: DialogueBox = scene.get("_dialogue") as DialogueBox
		dialogue.play({"dialogue_portrait": "elara_intro", "dialogue_notice": "notice_board",
			"dialogue_long": "toby_flavor", "dialogue_scene": "post_battle"}[target])
		# Baselines show the whole line, not a frame of the text reveal.
		await _frames(SETTLE_FRAMES)
		dialogue.complete_reveal()
	elif target in ["shop_open", "shop_gear", "shop_purchased", "shop_insufficient"]:
		if target == "shop_insufficient": GameState.crowns = 0
		scene._trade.open(true)
		if target == "shop_gear":
			scene._trade.cursor = scene._trade._items.find_custom(func(i): return str(i.id) == "round_shield")
			scene._trade._refresh()
		elif target != "shop_open":
			_press_trade(scene._trade)
	elif target in ["inventory_open", "inventory_used"]:
		GameState.purchase_item("potion")
		if target == "inventory_used": GameState.party[0]["current_hp"] = 30
		scene._trade.open(false)
		if target == "inventory_used": _press_trade(scene._trade)
	elif target == "victory_rewards":
		scene.hud.visible = false
		var result := ResultPresentation.new()
		scene.add_child(result)
		result.show_result(true, ["Party fully restored", "10 crowns", "12 XP", "Level up: Kai reached level 3", "Clearwater × 1"])
	elif target == "pause_menu":
		scene.open_menu()
	elif target.begins_with("minigame_"):
		# Mid-game: the herd a few seconds in; the ripple partway along.
		scene._minigame.open("goat_roundup" if target == "minigame_goats" else "fountain_ripple", 5)
		if target == "minigame_goats":
			for i in 60: scene._minigame.step(1.0 / 30.0, Vector2(1, -0.4))
		else:
			scene._minigame.tick_ripple(0.4)
		scene._minigame._refresh()
		scene._minigame.set_process(false)
	elif target.begins_with("menu_"):
		for argument in OS.get_cmdline_user_args():
			# --member=hale: the page as it stands for him, travelling with Kai.
			if argument.begins_with("--member="):
				GameState.party = [GameState.party[0]]
				GameState.add_member("guest", argument.trim_prefix("--member="))
				scene._pause.member_index = 1
		if target in ["menu_map", "menu_journal"]:
			for flag: String in ERRANDS: GameState.set_flag(flag)
			scene._hud.follow_next(1)
		if target == "menu_lore":
			for lore_id in ["shard_waystone", "shard_pond_stone", "shard_rings"]:
				GameState.read_lore(lore_id)
		if target.begins_with("menu_equip"):
			# A geared Warrior: weapon, shield, armour and a charm.
			for piece in ["emberbrand", "round_shield", "ridge_mail", "road_charm"]:
				GameState.equipment_owned.append(piece)
				GameState.equip("kai", piece)
			GameState.equipment_owned.append_array(["iron_longsword", "iron_mace", "travellers_coat"])
		if target == "menu_inventory":
			# A stocked bag, so the item icons show.
			for item_id in ["potion", "hi_potion", "clearwater", "resonance_tonic"]:
				GameState.inventory[item_id] = int(GameState.inventory.get(item_id, 0)) + 2
		scene.open_menu()
		# menu_<tab>_list: with the list for one slot open (--slot=, --pick=).
		var unrolled := target.ends_with("_list")
		target = target.trim_suffix("_list")
		if target == "menu_party_mage":
			scene._pause.member_index = 2
			target = "menu_party"
		scene._pause.select_tab("Journal" if target == "menu_lore" else target.trim_prefix("menu_").capitalize())
		if unrolled:
			var page: LoadoutPage = scene._pause._loadout
			scene._pause.in_content = true
			for argument in OS.get_cmdline_user_args():
				if argument.begins_with("--slot="): page.slot = int(argument.trim_prefix("--slot="))
			page.handle(0, 0, true, false)
			for argument in OS.get_cmdline_user_args():
				if argument.begins_with("--pick="): page.handle(int(argument.trim_prefix("--pick=")) - page.pick, 0, false, false)
			scene._pause._refresh()
		if target == "menu_lore":
			scene._pause.in_content = true
			scene._pause.journal_filter = scene._pause.LORE_FILTER
			scene._pause._refresh()
	if _story_shot().has("follow"):
		# Several quests under way, with the HUD just turned to one of them.
		InputDevice._touch_checked = true
		InputDevice._touch_pad = "--touch" in OS.get_cmdline_user_args()
		scene._hud.follow_next(int(_story_shot().follow))
	if _story_shot().has("dialogue"):
		scene._play_dialogue(str(_story_shot().dialogue))
	await _frames(SETTLE_FRAMES)
	# A story scene is shown with its line fully revealed.
	if not _story_shot().is_empty() and scene._dialogue.active:
		for _line in int(_story_shot().get("line", 0)):
			scene._dialogue.complete_reveal()
			scene._dialogue.confirm()
			await _frames(2)
		if _story_shot().has("crest"):
			await _look_at_crest(scene._dialogue, int(_story_shot().crest), bool(_story_shot().get("sure", false)))
		await _frames(SETTLE_FRAMES)
		scene._dialogue.complete_reveal()
		await _frames(4)
	await _capture("baseline_%s" % target)
	get_tree().quit(0)


func _look_at_crest(box: DialogueBox, index: int, sure: bool) -> void:
	## On to the Crest question, the cursor on one of the six; `sure` picks it
	## and stops where Almyra asks again.
	while box.active and not box.is_choosing():
		box.confirm()
		await get_tree().process_frame
	for _row in index:
		var press := InputEventAction.new()
		press.action = "move_down"
		press.pressed = true
		box._unhandled_input(press)
		await _frames(2)
	if sure:
		box.choose(index)
		while box.active and not box.is_choosing():
			box.confirm()
			await get_tree().process_frame


func _drive_battle(scene: Node) -> void:
	while scene.dialogue.active:
		scene.dialogue._advance()
	if target != "battle_preview":
		# Same test-only health fixtures as presentation_smoke: the real
		# runtime still resolves every attack, target and AI choice.
		var losers: Array = scene.runtime.player_units if target == "defeat" else scene.runtime.enemy_units
		for unit in losers:
			unit.hp = 1
		Engine.time_scale = 50
	var stop_state: int = scene.State.PREVIEW if target == "battle_preview" else scene.State.RESULT
	for _step in 20000:
		if scene.state == stop_state:
			break
		if scene.state == scene.State.SELECT_MENU and target == "defeat":
			scene.hud.action_menu.cursor = scene.hud.action_menu.entries.size() - 1
		if scene.state in [scene.State.SELECT_MENU, scene.State.SELECT_TARGET, scene.State.PREVIEW]:
			var event := InputEventAction.new()
			event.action = "interact"
			event.pressed = true
			scene._unhandled_input(event)
		await get_tree().process_frame
	Engine.time_scale = 1
	if scene.state != stop_state:
		push_error("Battle capture did not reach %s" % target)
		get_tree().quit(5)


var sweep_shot: Dictionary = {}
var written_shot: Dictionary = {}   # --shot=<a STORY_SHOTS record as JSON>


func _story_shot() -> Dictionary:
	if written_shot.has("encounter"):
		return {}   # a battle: see _battle_shot
	return written_shot if not written_shot.is_empty() else STORY_SHOTS.get(target, {})


func _battle_shot() -> Dictionary:
	if target == "battle_sweep":
		return sweep_shot
	if written_shot.has("encounter"):
		return written_shot
	return STORY_BATTLES.get(target, {})


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--target="):
			target = arg.trim_prefix("--target=")
		elif arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		# The HD-2D picture instead of the painted one: --view=hd2d
		elif arg.begins_with("--view="):
			GraphicsSettings._view = arg.trim_prefix("--view=")
		elif arg.begins_with("--preset="):
			GraphicsSettings._preset = arg.trim_prefix("--preset=")
		# Any place in the story: --target=<name> --shot='{"location": ..., "tile": ..., "stage": ...}'
		elif arg.begins_with("--shot="):
			written_shot = JSON.parse_string(arg.trim_prefix("--shot="))
		# Sweep any encounter: --target=battle_sweep --encounter=<id> [--class=<id>] [--profile=<id>] [--stage=<id>]
		elif arg.begins_with("--encounter="):
			sweep_shot["encounter"] = arg.trim_prefix("--encounter=")
		elif arg.begins_with("--class="):
			sweep_shot["class"] = arg.trim_prefix("--class=")
		elif arg.begins_with("--profile="):
			sweep_shot["profile"] = arg.trim_prefix("--profile=")
		elif arg.begins_with("--stage="):
			sweep_shot["stage"] = arg.trim_prefix("--stage=")


func _press_trade(panel: TradePanel) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	panel._unhandled_input(event)


func _seed_story(shot: Dictionary) -> void:
	GameState.start_story()
	var stage := str(shot.get("stage", "morning"))
	if GameState.stage_index(stage) >= GameState.stage_index("festival"):
		for past in GameState.STORY_STAGES.slice(0, GameState.stage_index(stage)):
			GameState.advance_stage(past)
	GameState.advance_stage(stage)
	for flag in shot.get("flags", []):
		GameState.set_flag(str(flag))
	if shot.has("profile"):
		GameState.set_kai_profile(str(shot.profile))
	if shot.has("class"):
		GameState.stabilise_class(str(shot["class"]))
	if shot.has("location"):
		GameState.location_id = str(shot.location)
		GameState.current_scene = str(WorldCatalog.location(GameState.location_id).scene)
		GameState.location_spawn = str(shot.get("spawn", ""))
		if shot.has("tile"):
			GameState.player_tile = Vector2i(int(shot.tile[0]), int(shot.tile[1]))
		if shot.has("facing"):
			GameState.player_facing = Vector2i(int(shot.facing[0]), int(shot.facing[1]))
	if shot.has("encounter"):
		GameState.pending_encounter = str(shot.encounter)


func _seed_state() -> void:
	if not _story_shot().is_empty() or not _battle_shot().is_empty():
		_seed_story(_story_shot() if not _story_shot().is_empty() else _battle_shot())
		GameState.set_flag("overworld_onboarding_seen")
		GameState.set_flag("battle_onboarding_seen")
		return
	GameState.start_new_game(target.trim_prefix("class_") if target.begins_with("class_") else "warrior")
	if target.begins_with("battle_") and target in ["battle_1v1", "battle_2v2", "battle_3v1"]:
		var sides := target.trim_prefix("battle_").split("v")
		var fixture: Dictionary = GameData.datasets.encounters.hollow_court_battle.duplicate(true)
		fixture["player_slots"] = int(sides[0])
		fixture["enemy_party"] = fixture.enemy_party.slice(0, int(sides[1]))
		fixture["intro_dialogue"] = ""
		GameData.datasets.encounters[target] = fixture
		GameState.pending_encounter = target
	if target in ["lena_house","inn","silas_study","gell_shop","shop_open","shop_gear","shop_purchased","shop_insufficient","joey_home","kai_house"]:
		GameState.location_id = "gell_shop" if target.begins_with("shop_") else target
		GameState.location_spawn = "entrance"
	elif target in ["town_square","court_gate","west_lane","east_lane","dialogue_portrait","dialogue_notice","dialogue_long"] or target.begins_with("class_"):
		GameState.location_spawn = ""
		GameState.player_tile = {"town_square":Vector2i(17,20),"court_gate":Vector2i(17,7),"west_lane":Vector2i(10,23),"east_lane":Vector2i(36,17)}.get(target, Vector2i(17,20))
	if target.begins_with("route_"):
		GameState.location_id = "route_01"
		GameState.location_spawn = ""
		GameState.player_tile = {"route_01":Vector2i(6,18),"route_grass":Vector2i(19,12),"route_clearing":Vector2i(25,25)}.get(target,Vector2i(6,18))
	if target == "battle_route":
		GameState.location_id = "route_01"
		GameState.current_scene = "res://scenes/overworld/route_01.tscn"
		GameState.begin_world_battle("route01_rowan", "route01_rowan_defeated")
	if target == "party_formation":
		# Alternative formation: reversed order, everyone in the front row.
		GameState.party.reverse()
		for build in GameState.party:
			build["position"] = "front"
	GameState.set_flag("overworld_onboarding_seen")
	GameState.set_flag("battle_onboarding_seen")


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _press_times(count: int) -> void:
	for _i in count:
		_send_action("interact", true)
		await _frames(1)
		_send_action("interact", false)
		await _frames(PRESS_GAP_FRAMES)


func _send_action(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var dir := DirAccess.open(out_dir)
	if dir == null:
		DirAccess.make_dir_recursive_absolute(out_dir)
	var scale := image.get_width() / LOGICAL.x
	if scale < 1 or image.get_size() != LOGICAL * scale:
		push_error("Expected an integer multiple of 320x180, got %dx%d." % [image.get_width(), image.get_height()])
		get_tree().quit(4)
		return
	var canonical_path := "%s/%s.png" % [out_dir, name]
	if image.save_png(canonical_path) != OK:
		push_error("Failed to write %s" % canonical_path)
		get_tree().quit(3)
		return
	print("Captured %s (%dx%d, %dx logical)" % [canonical_path, image.get_width(), image.get_height(), scale])
