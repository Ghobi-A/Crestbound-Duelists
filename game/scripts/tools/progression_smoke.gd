extends Node
## Progression, rewards and saves through the real autoloads: the story
## roster, cast builds, loadouts, charms, move unlocks, quests derived
## from flags, one-time rewards, saves v4 (round trip, v2 and v3 migration),
## levels and class mastery,
## Quick Battle never saving, retry snapshots, battle results by member
## id, encounter parties from data, and the Item command in battle.

const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")

var failures: Array[String] = []


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _ready() -> void:
	await get_tree().process_frame
	check_story_roster()
	check_loadouts_and_charms()
	check_quests_and_rewards()
	check_saves()
	check_battle_bookkeeping()
	check_item_command()
	check_debug_tools()
	check_levels_and_mastery()
	check_gear()
	await get_tree().process_frame
	print("PROGRESSION_SMOKE: %d failures" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)


func check_story_roster() -> void:
	GameState.start_story()
	check(GameState.mode == "story" and GameState.story_stage == "morning", "story starts in the morning")
	check(GameState.party.size() == 1 and GameState.party[0].id == "kai", "story starts with Kai alone")
	check(GameState.inventory.keys() == GameData.starting_inventory().keys() and int(GameState.inventory.get("potion", 0)) == 3,
		"a new story starts with the data's supplies (3 Potions)")
	var build := GameState.member_build(GameState.member("kai"))
	check(build.get("move_ids", []) == ["kai_strike", "shoulder_check", "wild_swing"], "Kai starts Unbonded")
	# HP comes from data/cast.yaml (kai_unbonded's explicit stats), never a copy here.
	var unbonded_hp := int(GameState.cast_build("kai_unbonded").get("stats", {}).get("hp", 0))
	check(str(build.get("crest_id", "")) == "" and unbonded_hp > 0 and GameState.member_max_hp(GameState.member("kai")) == unbonded_hp, "Unbonded Kai has no Crest; HP from his cast build")
	GameState.set_kai_profile("kai_unsettled")
	build = GameState.member_build(GameState.member("kai"))
	check(str(build.crest_id) == "unsettled_crest" and build.move_ids.has("crest_flare"), "the bond gives Kai the Unsettled kit")
	GameState.stabilise_class("guardian")
	build = GameState.member_build(GameState.member("kai"))
	check(str(build.class_id) == "guardian" and str(build.crest_id) == "azure_crest" and GameState.has_flag("class_stabilised"), "Civara stabilises the class")
	check(build.move_ids == GameData.get_class_record("guardian").move_ids, "the stabilised class equips its default kit")
	var almyra := GameState.add_member("almyra", "almyra")
	var companion := GameState.member_build(almyra)
	check(str(companion.crest_id) == "azure_crest" and companion.move_ids.has("avalanche"), "companions come from cast builds")
	check(str(companion.get("entity_id", "")) == ("storm_lion" if GameData.bonded_entities_enabled() else ""), "an Entity comes along only while they are switched on")
	GameState.remove_member("almyra")
	check(GameState.member("almyra").is_empty(), "companions can leave")


func check_loadouts_and_charms() -> void:
	GameState.start_story()
	check(not GameState.set_loadout("kai", ["steady_footing"]), "locked moves cannot be equipped")
	var lines := GameState.apply_rewards({"unlocks": ["steady_footing"], "equipment": ["greymaw_fang"], "crowns": 5, "items": {"potion": 2}})
	check(lines.size() == 4, "reward lines for each kind: %s" % str(lines))
	var start_potions := int(GameData.starting_inventory().get("potion", 0))
	check(GameState.crowns == GameState.STARTING_CROWNS + 5 and int(GameState.inventory.potion) == start_potions + 2, "crowns and items granted")
	check(GameState.set_loadout("kai", ["kai_strike", "shoulder_check", "wild_swing", "steady_footing"]), "four-move loadout with the Flex slot")
	check(not GameState.set_loadout("kai", ["kai_strike", "shoulder_check", "wild_swing", "steady_footing", "kai_strike"]), "no more than four moves")
	check(GameState.equip("kai", "greymaw_fang"), "owned charm equips")
	check(not GameState.equip("kai", "road_charm"), "unowned charm refused")
	var unit := BattleUnit.create(GameState.member_build(GameState.member("kai")), "player", GameData)
	check(unit.moves.size() == 4 and unit.brace_pierce_left == 1 and unit.member_id == "kai", "loadout and charm reach the battle unit")


func check_quests_and_rewards() -> void:
	GameState.start_story()
	var quest: Dictionary = GameData.datasets.quests.side_lena_herbs
	check(GameState.quest_state(quest) == "hidden", "side quest hidden until offered")
	GameState.set_flag("lena_herbs_asked")
	check(GameState.quest_state(quest) == "active" and GameState.quest_steps_done(quest) == 0, "quest active once offered")
	var before := GameState.crowns
	GameState.set_flag("herbs_gathered")
	GameState.set_flag("herbs_delivered")
	check(GameState.quest_state(quest) == "complete", "quest completes from its flags")
	check(GameState.crowns == before + 15 and int(GameState.inventory.get("clearwater", 0)) == 2, "quest reward granted")
	GameState.set_flag("herbs_delivered", false)
	GameState.set_flag("herbs_delivered")
	check(GameState.crowns == before + 15, "quest reward granted once")
	var encounter := {"id": "test_fight", "rewards": {"crowns": 10}}
	check(GameState.grant_encounter_rewards(encounter) == ["10 crowns"], "encounter reward lines")
	check(GameState.grant_encounter_rewards(encounter).is_empty(), "one-time encounter reward")
	var repeat := {"id": "test_grass", "rewards": {"crowns": 4, "once": false}}
	GameState.grant_encounter_rewards(repeat)
	check(not GameState.grant_encounter_rewards(repeat).is_empty(), "repeatable encounter reward")


func check_saves() -> void:
	GameState.start_story()
	GameState.apply_rewards({"equipment": ["drowned_bell"], "unlocks": ["steady_footing"]})
	GameState.equip("kai", "drowned_bell")
	GameState.set_flag("goats_rounded")
	GameState.set_checkpoint("kai_house", "bed")
	check(SaveManager.save_game(), "story saves")
	GameState.start_story()
	check(SaveManager.load_game(), "save v3 loads")
	var kai := GameState.member("kai")
	check(str(kai.equipment) == "drowned_bell" and kai.unlocked_moves.has("steady_footing"), "charm and unlocks persist")
	check(GameState.has_flag("goats_rounded") and GameState.checkpoint.get("spawn", "") == "bed", "flags and checkpoint persist")
	check(GameState.story_stage == "morning" and GameState.equipment_owned == ["drowned_bell"], "stage and owned charms persist")
	# Quick Battle never writes the story save.
	var file_before := FileAccess.get_file_as_string(SaveManager.SAVE_PATH)
	GameState.start_quick_battle("warrior")
	check(not SaveManager.save_game(), "Quick Battle does not save")
	check(FileAccess.get_file_as_string(SaveManager.SAVE_PATH) == file_before, "story save untouched by Quick Battle")
	GameState.start_story()
	GameState.crowns = 333
	check(SaveManager.save_game(), "second save rotates the backup")
	var corrupt := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	corrupt.store_string("{incomplete")
	corrupt.close()
	check(SaveManager.backup_needed() and SaveManager.load_game(), "corrupt primary recovers the backup")
	check(GameState.has_flag("goats_rounded") and GameState.crowns != 333, "backup restores the prior snapshot")
	check(SaveManager.save_game() and not SaveManager.backup_needed(), "recovered run can save again")
	# A v2 save from the class-first prototype restarts the chapter, keeping coin.
	var legacy := {"save_version": 2, "state": {"player_class_id": "mage", "crowns": 140, "inventory": {"potion": 3},
		"party": [{"name": "Kai", "class_id": "mage"}], "flags": {"hollow_court_cleared": true}}}
	var file := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	check(SaveManager.load_game(), "v2 save migrates")
	check(GameState.crowns == 140 and int(GameState.inventory.get("potion", 0)) == 3, "migration keeps crowns and items")
	check(GameState.has_flag("legacy_save_migrated") and not GameState.has_flag("hollow_court_cleared"), "migration restarts the story")
	check(GameState.member("kai").get("cast", "") == "kai_unbonded" and GameState.mode == "story", "migrated save starts Unbonded in story mode")


func check_battle_bookkeeping() -> void:
	GameState.start_story()
	GameState.inventory = {"potion": 2}
	GameState.member("kai")["current_hp"] = 50
	GameState.snapshot_for_retry()
	var encounter := {"id": "test", "objective": "defeat_all", "player_party": ["kai", "joey"], "enemy_party": [GameState.cast_build("riven_wisp")]}
	var builds := GameState.encounter_party(encounter)
	check(builds.size() == 2 and builds[0].id == "kai" and builds[1].get("tags", []).has("protected"), "authored player_party resolves roster and cast ids")
	var runtime := EncounterRuntime.from_data(encounter, builds, GameData, GameState.inventory)
	runtime.player_units[0].hp = 30
	runtime.inventory["potion"] = 1
	GameState.store_battle_results(runtime.player_units, runtime.inventory)
	check(int(GameState.member("kai").current_hp) == 30 and int(GameState.inventory.potion) == 1, "battle results stored by member id")
	check(GameState.member("joey").is_empty(), "guests do not join the roster")
	GameState.restore_retry_snapshot()
	check(int(GameState.member("kai").current_hp) == 50 and int(GameState.inventory.potion) == 2, "retry restores HP and items")
	GameState.recover_party()
	check(not GameState.member("kai").has("current_hp"), "recovery point restores full HP")


func check_item_command() -> void:
	var encounter := {"id": "test", "objective": "defeat_all", "enemy_party": [GameState.cast_build("riven_wisp")]}
	var kai := GameState.cast_build("kai_unbonded")
	kai["current_hp"] = 40
	var runtime := EncounterRuntime.from_data(encounter, [kai], GameData, {"potion": 1, "smelling_salts": 1})
	var resolver := BattleResolver.new(runtime, GameData, BattleDice.seeded(3))
	var unit: BattleUnit = runtime.player_units[0]
	var events := resolver.execute({"actor": unit, "kind": "item", "move": {}, "target": unit, "item_id": "potion"})
	check(unit.hp == 65 and int(runtime.inventory.potion) == 0, "Potion heals 25 in battle and is spent")
	check(events.any(func(e): return e.type == "heal"), "heal event")
	events = resolver.execute({"actor": unit, "kind": "item", "move": {}, "target": unit, "item_id": "potion"})
	check(events.any(func(e): return e.type == "fizzle"), "no Potion left: the action fizzles")
	check(ActionMenu.usable_items({"potion": 0, "resonance_tonic": 1, "smelling_salts": 1}).map(func(i): return i.id) == ["resonance_tonic", "smelling_salts"], "the bag lists battle-usable items in stock")


func check_debug_tools() -> void:
	GameState.start_story()
	check(SaveManager.save_game(), "normal story saves before testing")
	var normal := FileAccess.get_file_as_string(SaveManager.SAVE_PATH)
	var menu := PauseMenu.new()
	add_child(menu)
	for option in ["encounter", "seed", "hp", "gauge", "awakening", "speed", "item", "quantity", "scene"]:
		check(not menu._debug_values(option).is_empty(), "debug choices for " + option)
	for debug_row: Array in PauseMenu.DEBUG_ROWS:
		var parts := str(debug_row[0]).split(":")
		match parts[0]:
			"warp": check(WorldCatalog.location(parts[1]).get("spawn_points", {}).has(parts[2]), "debug warp leads somewhere: " + str(debug_row[0]))
			"fight": check(parts[1] == "rin" or GameData.datasets.encounters.has(parts[1]), "debug fight exists: " + str(debug_row[0]))
	check_story_points()
	check_callings()
	GameState.start_story()
	menu._debug_action("stock")
	GameState.debug_set_class("assassin")
	check(GameState.temporary_playtest and GameState.player_class_id == "assassin", "debug changes only the temporary party")
	check(not SaveManager.save_game(), "autosave refused during testing")
	check(FileAccess.get_file_as_string(SaveManager.SAVE_PATH) == normal, "story bytes protected")
	check(SaveManager.load_game() and not GameState.temporary_playtest, "loading actual story exits testing")
	check(GameState.player_class_id.is_empty(), "original unbonded Kai restored")
	menu.queue_free()
	GameState.start_quick_battle("mage")
	check(int(GameState.inventory.get("potion", 0)) == 5 and int(GameState.inventory.get("hi_potion", 0)) == 1, "Quick Battle hands out 5 Potions and a Hi-Potion")


func check_callings() -> void:
	## Crest and class read as one name, and every class has its own Crest.
	var seen := {}
	for class_id: String in GameState.DEFAULT_CREST_BY_CLASS:
		var name_ := GameState.calling({"class_id": class_id, "crest_id": GameState.DEFAULT_CREST_BY_CLASS[class_id]})
		check(name_.get_slice_count(" ") == 2 and not name_.contains("Crest") and not seen.has(name_), "%s reads as one name: %s" % [class_id, name_])
		seen[name_] = true
	check(GameState.calling({"class_id": "guardian"}) == "Guardian", "A class with no Crest is just the class")
	check(GameState.calling({"crest_id": "unsettled_crest"}) == "Unsettled Crest", "A Crest with no class is just the Crest")
	check(GameState.calling({}) == "Unbonded", "Neither is Unbonded")


func check_story_points() -> void:
	## The debug menu's way into each part of both chapters.
	for chapter: String in StoryPoints.POINTS:
		for i in StoryPoints.POINTS[chapter].size():
			var point: Dictionary = StoryPoints.POINTS[chapter][i]
			var door := StoryPoints.jump(chapter, i)
			check(WorldCatalog.location(str(door.destination_location)).get("spawn_points", {}).has(door.destination_spawn), "a jump leads somewhere: " + str(point.name))
			check(GameState.temporary_playtest and GameState.story_stage == str(point.stage), "a jump is a playtest at its stage: " + str(point.name))
			check(GameState.level_for_xp(GameState.xp) == GameState.level, "level and XP agree: " + str(point.name))
			var goal: Array = QuestMap.destination(QuestMap.followed_quest())
			check(not goal.is_empty() or point.has("scene"), "the journal has somewhere to go: " + str(point.name))
			if str(point.until) != "":
				check(not GameState.has_flag(str(point.until)), "its objective is still open: " + str(point.name))


func check_levels_and_mastery() -> void:
	GameState.start_story()
	var kai := GameState.member("kai")
	var hp_1 := GameState.member_max_hp(kai)
	var curve: Array = GameState.progression().get("xp_to_level", [])
	var lines := GameState.apply_rewards({"xp": int(curve[0])})
	check(GameState.level == 2 and lines.any(func(l): return str(l).begins_with("Level up")), "XP rewards raise Kai's level")
	var growth: Dictionary = GameState.progression().growth.unbonded
	check(GameState.member_max_hp(kai) == hp_1 + int(growth.hp), "an Unbonded level adds the unbonded growth")
	check(int(GameState.member_build(kai).get("level", 0)) == 2, "Kai's battle build carries his level")
	var encounter := GameData.get_encounter("court_protect_joey")
	var builds := GameState.encounter_party(encounter)
	var joey: Dictionary = builds.filter(func(b): return str(b.get("id", "")) == "joey")[0]
	check(int(joey.get("level", 0)) == int(encounter.get("level", 1)), "companions fight at the encounter level")
	# Mastery: taking a class teaches rank 1; class XP teaches the rest.
	GameState.stabilise_class("warrior")
	var moves := GameState.mastery_moves("warrior")
	check(kai.unlocked_moves.has(moves[0]) and not kai.unlocked_moves.has(moves[1]), "a new class starts at mastery rank 1")
	var ranks: Array = GameState.progression().mastery.rank_xp
	lines = GameState.gain_xp(int(ranks[1]))
	check(GameState.mastery_rank("warrior") == 2 and kai.unlocked_moves.has(moves[1]), "class XP raises mastery and teaches its move")
	check(lines.any(func(l): return str(l).begins_with("Mastery rank 2")), "mastery rank-ups are announced")
	GameState.debug_max_mastery()
	check(moves.all(func(m): return kai.unlocked_moves.has(m)), "debug max mastery teaches every move")
	var level_before := GameState.level
	GameState.debug_level_up()
	check(GameState.level == level_before + 1, "debug +1 level")
	# Round trip, then a v3 save (no levels) earns the XP of fights it won.
	GameState.class_xp["warrior"] = 77
	check(SaveManager.save_game() and SaveManager.load_game(), "v4 save round trip")
	check(GameState.level == level_before + 1 and int(GameState.class_xp.get("warrior", 0)) == 77, "level and mastery survive a save")
	var v3 := GameState.to_save_dict()
	for key in ["level", "xp", "class_xp"]:
		v3.erase(key)
	v3["flags"] = {"greymaw_den_rewarded": true, "route01_rowan_rewarded": true}
	var file := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"save_version": 3, "state": v3}))
	file.close()
	var earned := int(GameData.get_encounter("greymaw_den").rewards.xp) + int(GameData.get_encounter("route01_rowan").rewards.xp)
	check(SaveManager.load_game() and GameState.xp == earned and GameState.level == GameState.level_for_xp(earned), "v3 saves earn the XP of fights already won")
	SaveManager.delete_save()


func check_gear() -> void:
	GameState.start_story()
	GameState.crowns = 500
	check(GameState.purchase_charm("travellers_coat").begins_with("Purchased") and GameState.purchase_charm("iron_longsword").begins_with("Purchased"), "gear can be bought")
	check(GameState.purchase_charm("iron_longsword") == "Already owned.", "each piece is bought once")
	check(not GameState.equip("kai", "iron_longsword"), "classless Kai can't wield a longsword")
	check(GameState.equip("kai", "travellers_coat") and GameState.worn_in(GameState.member("kai"), "armour") == "travellers_coat", "anyone can wear the coat")
	GameState.stabilise_class("warrior")
	check(GameState.equip("kai", "iron_longsword"), "a Warrior wields the longsword")
	var build := GameState.member_build(GameState.member("kai"))
	check(build.get("equipment", []) == ["iron_longsword", "travellers_coat"], "the build wears every slot")
	var unit := BattleUnit.create(build, "player", GameData)
	var bare := BattleUnit.create(GameState.member_build(GameState.new_member("kai", "")).merged({"class_id": "warrior", "level": GameState.level}, true), "player", GameData)
	check(unit.stat("atk") == bare.stat("atk") + 5 and unit.stat("def") == bare.stat("def") + 2, "every worn slot adds to battle stats")
	check(SaveManager.save_game() and SaveManager.load_game() and GameState.worn_in(GameState.member("kai"), "main_hand") == "iron_longsword", "gear survives a save")
	GameState.debug_set_class("mage")
	check(GameState.worn_in(GameState.member("kai"), "main_hand") == "" and GameState.worn_in(GameState.member("kai"), "armour") == "travellers_coat", "a class change drops gear it can't use")
	SaveManager.delete_save()
