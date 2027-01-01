extends Node
## The six side quests, start to reward, through the real autoloads, the
## authored dialogue and world objects (locations.json), and the mini-game
## rules (MiniGameOverlay.step/press on a fixed seed). Conversations are
## walked the way DialogueBox plays them: every entry whose show_if holds
## when the talk starts, its effects, then the chosen answer's effects.

var failures: Array[String] = []
var dialogue: Dictionary = {}


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	await get_tree().process_frame
	for path in ["res://data/dialogue/greymere.json", "res://data/dialogue/chapter_one.json", "res://data/dialogue/side_quests.json"]:
		dialogue.merge(JSON.parse_string(FileAccess.get_file_as_string(path)), true)
	GameState.start_story()
	GameState.advance_stage("village")
	check_ferris_ledger()
	check_eidros_shards()
	check_goat_pen()
	check_fountain()
	check_other_end()
	GameState.advance_stage("aftermath")
	check_wick_after()
	check_lapses()
	check_joey_training()
	GameState.advance_stage("civara")
	check_almyra_report()
	check_herd_is_winnable()
	print("SIDE_QUEST_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


# ── Helpers ──────────────────────────────────────────────────────────

func talk(key: String, choice := "") -> Dictionary:
	## Plays a conversation as DialogueBox does; returns its deferred effects.
	check(dialogue.has(key), "dialogue key exists: " + key)
	var entries: Array = dialogue.get(key, []).filter(func(e): return WorldCatalog.present(e))
	StoryDirector.take_pending()
	for entry in entries:
		if entry.has("effects"):
			StoryDirector.apply(entry.effects)
		for option in entry.get("choices", []):
			if str(option.label) == choice and option.has("effects"):
				StoryDirector.apply(option.effects)
	return StoryDirector.take_pending()


func interact(location_id: String, tile: Array) -> Dictionary:
	## Uses the world object present on a tile now; returns it.
	for item in WorldCatalog.location(location_id).get("interactions", []):
		if WorldCatalog.tile(item.tile) == Vector2i(tile[0], tile[1]) and WorldCatalog.present(item):
			if str(item.get("kind", "")) == "lore":
				GameState.read_lore(str(item.lore))
			elif item.has("dialogue"):
				return item
			elif str(item.get("flag", "")) != "":
				GameState.set_flag(str(item.flag))
			return item
	check(false, "an interaction is present at %s %s" % [location_id, tile])
	return {}


func quest(id: String) -> Dictionary:
	return GameData.datasets.quests.get(id, {})


func complete(id: String) -> bool:
	return GameState.quest_state(quest(id)) == "complete" and GameState.quests_rewarded.has(id)


# ── Quests ───────────────────────────────────────────────────────────

func check_ferris_ledger() -> void:
	var crowns := GameState.crowns
	check(GameState.quest_state(quest("side_ferris_ledger")) == "hidden", "Ferris's ledger starts hidden")
	talk("ferris_talk")
	check(GameState.quest_state(quest("side_ferris_ledger")) == "active", "Ferris asks about his ledger")
	check(not interact("route_01", [7, 15]).is_empty(), "the ledger lies by the Route 01 sign")
	check(GameState.has_flag("ferris_ledger_found"), "picking up the ledger marks the step")
	talk("ferris_talk")
	check(complete("side_ferris_ledger"), "returning the ledger completes the quest")
	check(GameState.crowns == crowns + 25 and GameState.equipment_owned.has("road_charm"), "Ferris pays 25 crowns and a Road Charm")


func check_eidros_shards() -> void:
	var tonics := int(GameState.inventory.get("resonance_tonic", 0))
	var spots := [["greymere", [31, 8]], ["greymere", [6, 31]], ["court_stair", [11, 6]],
		["court_gallery", [9, 5]], ["court_gallery", [12, 13]]]
	for spot in spots:
		check(not interact(spot[0], spot[1]).is_empty(), "an Eidros carving at %s" % [spot])
	check(GameState.lore_found().size() == spots.size(), "every carving is in the journal's Lore page")
	check(str(GameState.lore_found()[0].id) == "shard_waystone", "Lore entries keep their authored order")
	check(complete("side_eidros_shards"), "reading all five completes What the Stones Remember")
	check(int(GameState.inventory.get("resonance_tonic", 0)) == tonics + 1, "the carvings reward a Resonance Tonic")
	# What Civara prints about itself joins the same page, after the stones.
	for spot in [["accord_hall", [18, 4]], ["accord_hall", [21, 4]], ["civara_forum", [28, 12]], ["lower_civara", [22, 9]]]:
		check(not interact(spot[0], spot[1]).is_empty(), "something to read at %s" % [spot])
	check(GameState.lore_found().size() == GameData.datasets.lore.size(), "every lore entry can be read")


func check_goat_pen() -> void:
	var next := talk("goat_pen", "Round them up.")
	check(str(next.get("minigame", "")) == "goat_roundup", "the pen dialogue starts the round-up")
	check(GameState.quest_state(quest("side_goat_pen")) == "active", "the loose goats start the quest")
	var overlay := MiniGameOverlay.new()
	add_child(overlay)
	check(overlay.open("goat_roundup", 7), "the round-up opens")
	check(overlay.goats.size() == int(GameData.datasets.minigames.goat_roundup.goats), "the yard holds the data's goats")
	_herd(overlay)
	check(overlay.done and overlay.won, "a steady herder pens every goat in time")
	overlay.close()
	check(complete("side_goat_pen"), "penning the goats completes Goats, Again")
	overlay.queue_free()


func check_fountain() -> void:
	var crowns := GameState.crowns
	talk("fountain_tamsin")
	var next := talk("fountain_tamsin", "Play the ripple game.")
	check(str(next.get("minigame", "")) == "fountain_ripple", "Tamsin offers the ripple game")
	var overlay := MiniGameOverlay.new()
	add_child(overlay)
	# A miss on the first round ends the run with nothing.
	overlay.open("fountain_ripple", 3)
	overlay.ripple = overlay.band_center + 0.5 if overlay.band_center < 0.5 else overlay.band_center - 0.5
	check(not overlay.press() and overlay.done and not overlay.won, "a miss ends the run")
	check(not GameState.has_flag("fountain_round_1"), "a miss sets no round")
	overlay.open("fountain_ripple", 3)
	for i in GameData.datasets.minigames.fountain_ripple.rounds.size():
		var band := float(GameData.datasets.minigames.fountain_ripple.rounds[i].band)
		var guard := 0
		while absf(overlay.ripple - overlay.band_center) > band / 4.0 and guard < 2000:
			overlay.tick_ripple(1.0 / 120.0)
			guard += 1
		check(overlay.press(), "round %d stops on the gold line" % (i + 1))
	check(overlay.done and overlay.won, "three rounds clear the ladder")
	check(GameState.crowns >= crowns + 10 and GameState.has_flag("fountain_ladder_cleared"), "the ladder pays its prizes")
	var lines_again := GameState.minigame_round_cleared("fountain_ripple", 0)
	check(lines_again.is_empty(), "a round's prize is granted once")
	check(complete("side_fountain_ripple"), "the ladder completes The Spring's Ripple")
	overlay.close()
	overlay.queue_free()


func check_joey_training() -> void:
	talk("joey_aftermath")
	check(GameState.quest_state(quest("side_joey_training")) == "active", "Joey asks for help after the Court")
	interact("greymere", [28, 11])
	check(GameState.has_flag("joey_crates_restacked"), "the crates restack")
	talk("danfor_aftermath")
	check(GameState.has_flag("joey_blade_returned"), "Danfor takes his blade back")
	var next := talk("joey_aftermath", "Spar with Joey.")
	check(str(next.get("battle", "")) == "joey_spar" and not GameData.get_encounter("joey_spar").is_empty(), "Joey's rematch starts")
	var level_xp := GameState.xp
	GameState.set_flag("joey_spar_won")   # the victory flag the world sets after the battle
	check(complete("side_joey_training") and GameState.xp > level_xp, "the rematch completes Joey's Training")


func present_npc(location_id: String, who: String) -> Dictionary:
	for resident in WorldCatalog.location(location_id).npcs:
		if str(resident.name) == who and WorldCatalog.present(resident):
			return resident
	return {}


func check_other_end() -> void:
	GameState.set_flag("route01_rustlers_won")
	GameState.advance_stage("cordon")
	check(str(present_npc("greymere", "Wick").get("dialogue", "")) == "wick_asks", "Wick is in the square while the fence goes up")
	talk("wick_asks", "Not now, Wick.")
	check(GameState.quest_state(quest("side_other_end")) == "hidden", "he can be put off")
	var next := talk("wick_asks", "Show me.")
	check(str(next.get("travel", {}).get("spawn", "")) == "ridge_track", "he knows a shorter way")
	check(GameState.quest_state(quest("side_other_end")) == "active", "the other end is in the journal")
	check(GameState.tracked_quest_id == "side_other_end", "the HUD follows it at once")
	check(WorldCatalog.location("route_01").followers.any(func(f): return f.name == "Wick" and WorldCatalog.present(f)), "Wick walks with Kai")
	# Nobody comes: dusk falls, and the journal lets go of it.
	var before := GameState.to_save_dict()
	GameState.advance_stage("incident")
	check(GameState.quest_state(quest("side_other_end")) == "hidden", "left too long, it is over")
	GameState.advance_stage("aftermath")
	check(str(present_npc("greymere", "Wick").get("dialogue", "")) == "wick_alone", "and Wick is by the pond with his arm in a sling")
	GameState.from_save_dict(before)
	# Somebody comes.
	check(str(talk("buyers_hollow", "Get away from the rock.").get("battle", "")) == "route01_buyers", "the hollow is a fight")
	GameState.set_flag("route01_buyers_won")
	talk("hobb_ledge")
	talk("ledge_down")
	talk("hobb_fate")
	next = talk("hobb_tells")
	check(GameState.has_flag("wick_helped") and str(next.get("travel", {}).get("location", "")) == "greymere", "Hobb is off the ledge, and they all go home")
	check(GameState.tracked_quest_id == "", "and the HUD goes back to the story")
	check(present_npc("greymere", "Hobb").get("dialogue", "") == "hobb_town" and present_npc("greymere", "Wick").get("dialogue", "") == "wick_town", "both of them are in town")
	# The breach, and what comes down the rope. An errand being followed
	# gives way to the story, both when it moves on and at each step of it.
	GameState.set_flag("gell_crates_asked")
	GameState.tracked_quest_id = "side_gell_crates"
	GameState.advance_stage("incident")
	check(GameState.tracked_quest_id == "", "the story moving on takes the tracker back")
	GameState.tracked_quest_id = "side_gell_crates"
	GameState.set_flag("crates_picked")
	check(GameState.tracked_quest_id == "side_gell_crates", "an errand's own steps leave it followed")
	GameState.set_flag(str(quest("main_hollow_court").steps[0].flag))
	check(GameState.tracked_quest_id == "", "a step of the main quest takes the tracker back")
	GameState.flags.erase(str(quest("main_hollow_court").steps[0].flag))
	next = talk("the_rope")
	check(str(next.get("travel", {}).get("location", "")) == "court_stair" and GameState.member("kai").get("passives", []).has("other_end"), "Wick holds the rope, and Kai feels it")
	var tonics := int(GameState.inventory.get("resonance_tonic", 0))
	check(str(interact("court_stair", [5, 3]).get("dialogue", "")) == "rope_basket", "a basket hangs in the breach")
	talk("rope_basket")
	check(int(GameState.inventory.get("resonance_tonic", 0)) == tonics + 1, "Ferris was helped, so Ferris sends something")
	check(interact("court_stair", [5, 3]).get("dialogue", "") == "", "the basket is emptied once")


func check_lapses() -> void:
	# What can only be done before the Court opens does not wait in the journal after it.
	GameState.start_story()
	GameState.advance_stage("village")
	var quests: Dictionary = GameData.datasets.quests
	for flag in ["ferris_rumour_heard", "joey_wager_offered", "gell_crates_asked"]:
		GameState.set_flag(flag)
	check(GameState.quest_state(quests.side_grey_wolf) == "active" and GameState.quest_state(quests.side_joey_wager) == "active", "the wolf and the wager are on")
	GameState.advance_stage("incident")
	check(GameState.quest_state(quests.side_grey_wolf) == "hidden" and GameState.quest_state(quests.side_joey_wager) == "hidden", "the wolf and the wager lapse with the day")
	check(GameState.quest_state(quests.side_gell_crates) == "active", "an errand that can wait does")


func check_wick_after() -> void:
	talk("wick_town")
	check(complete("side_other_end"), "Wick is in the town book")
	check(present_npc("civara_forum", "Hobb").is_empty(), "Hobb has roofs to mend")


func check_almyra_report() -> void:
	var crowns := GameState.crowns
	talk("almyra_civara")
	check(GameState.quest_state(quest("side_almyra_report")) == "active", "Almyra hands over her report")
	talk("civara_registry_clerk")
	check(complete("side_almyra_report") and GameState.crowns == crowns + 40, "the Registry Clerk files it")


func check_herd_is_winnable() -> void:
	## The round-up is a side job, not a wall: a plain herder wins most seeds.
	var wins := 0
	var overlay := MiniGameOverlay.new()
	add_child(overlay)
	for seed_value in 20:
		overlay.start(GameData.datasets.minigames.goat_roundup, seed_value)
		_herd(overlay)
		wins += 1 if overlay.won else 0
	print("SIDE_QUEST_SMOKE: herd wins %d/20" % wins)
	check(wins >= 14, "the round-up is winnable by a plain herder (%d/20)" % wins)
	overlay.queue_free()


func _herd(overlay: MiniGameOverlay) -> void:
	## Walks behind the nearest loose goat, on the far side from the pen.
	var pen_center := overlay.pen_rect().get_center()
	var guard := 0
	while not overlay.done and guard < 10000:
		guard += 1
		var target := Vector2.ZERO
		var best := INF
		for goat in overlay.goats:
			if goat.penned: continue
			var d: float = goat.pos.distance_to(overlay.kai)
			if d < best:
				best = d
				target = goat.pos
		var arena := Vector2(float(overlay.game.arena.width), float(overlay.game.arena.height))
		var behind := (target + (target - pen_center).normalized() * 1.0).clamp(Vector2(0.5, 0.5), arena - Vector2(0.5, 0.5))
		var aim := behind if overlay.kai.distance_to(behind) > 0.5 else pen_center
		overlay.step(1.0 / 30.0, (aim - overlay.kai).normalized())
