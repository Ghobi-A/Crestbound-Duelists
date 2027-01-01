class_name StoryPoints
extends RefCounted
## Debug only: the points of the story the playtest menu can jump to. Each is
## a fresh story save with everything before it done: `until` names the first
## objective still to do (data/quests.yaml), `level` is the level an ordinary
## run has by then, `kit` is Kai as the story has him there, and `scene` says
## a conversation that sets the next objective opens as he arrives.

const POINTS := {
	"one": [
		{"name": "The morning", "stage": "morning", "until": "goats_rounded", "level": 1, "at": ["kai_house", "bed"]},
		{"name": "Danfor's lesson", "stage": "morning", "until": "greymere_spar_danfor_won", "level": 1, "at": ["greymere", "kai_return"]},
		{"name": "The village", "stage": "village", "until": "talked_gell_story", "level": 1, "at": ["greymere", "fountain"]},
		{"name": "Route 01", "stage": "village", "until": "duchess_found", "level": 1, "at": ["route_01", "greymere"], "flags": ["duchess_asked"]},
		{"name": "The Ridge Foot", "stage": "village", "until": "duchess_found", "level": 2, "at": ["route_01", "ridge_track"], "flags": ["duchess_asked", "duchess_seen_bend", "duchess_seen_pond", "duchess_seen_road", "route01_rowan_defeated"]},
		{"name": "The inspection arrives", "stage": "abnormal", "until": "almyra_arrived", "level": 2, "at": ["greymere", "route_return"]},
		{"name": "The cordon", "stage": "cordon", "until": "court_stair_wisp_won", "level": 2, "at": ["greymere", "kai_return"]},
		{"name": "The Collapsed Stair", "stage": "incident", "until": "court_stair_wisp_won", "level": 2, "at": ["court_stair", "entrance"]},
		{"name": "The Drowned Gallery", "stage": "incident", "until": "court_gallery_husk_won", "level": 3, "at": ["court_gallery", "entrance"]},
		{"name": "Reaching Joey", "stage": "incident", "until": "court_protect_joey_won", "level": 3, "at": ["court_chamber", "entrance"]},
		{"name": "The Riven Anchor", "stage": "incident", "until": "court_anchor_won", "level": 3, "at": ["court_chamber", "entrance"]},
		{"name": "The bond, then the Choir", "stage": "incident", "until": "court_sealed_choir_won", "level": 4, "at": ["court_chamber", "entrance"]},
		{"name": "The Sealed Choir", "stage": "incident", "until": "court_sealed_choir_won", "level": 4, "at": ["court_chamber", "entrance"], "kit": "kai_unsettled", "flags": ["kai_bonded", "seen_chamber_bond"]},
		{"name": "The aftermath", "scene": true, "stage": "incident", "until": "arrived_civara", "level": 5, "at": ["greymere", "aftermath"], "kit": "kai_unsettled", "flags": ["kai_bonded"]},
		{"name": "Arriving in Civara", "stage": "civara", "until": "arrived_civara", "level": 5, "at": ["civara_forecourt", "entrance"], "kit": "kai_unsettled", "flags": ["kai_bonded", "custody_choice_made"]},
		{"name": "Choosing a Crest", "stage": "civara", "until": "civara_classified", "level": 5, "at": ["civara_hall", "entrance"], "kit": "kai_unsettled", "flags": ["kai_bonded", "custody_choice_made"]},
		{"name": "The ending", "scene": true, "stage": "civara", "until": "stage_candidates", "level": 5, "at": ["civara_hall", "entrance"], "kit": "class", "flags": ["kai_bonded", "custody_choice_made", "civara_classified"]},
	],
	"two": [
		{"name": "The festival morning", "stage": "festival", "until": "seen_ch2_forecourt", "level": 5, "at": ["registry_room", "bed"], "kit": "class"},
		{"name": "Registration", "stage": "registration", "until": "registered", "level": 5, "at": ["accord_hall", "entrance"], "kit": "class"},
		{"name": "The practicals", "stage": "practicals", "until": "practical_one_done", "level": 5, "at": ["trial_yard", "entrance"], "kit": "class"},
		{"name": "Lodge night", "stage": "lodge_night", "until": "seen_ch2_night", "level": 6, "at": ["candidates_lodge", "entrance"], "kit": "class"},
		{"name": "The Crossing gate", "stage": "crossing", "until": "chapter_two_opening_complete", "level": 6, "at": ["crossing_gate", "road"], "kit": "class"},
	],
}
const QUESTS := ["main_greymere_day", "main_inspection", "main_hollow_court", "main_classification",
	"main_registration", "main_practicals", "main_first_bell"]
## The certification quest runs on past the chapter that starts it: these
## steps are not behind Kai just because a later quest has begun.
const AHEAD := ["stage_candidates", "duelist_licensed"]
## The sixth goat, from Joey's news to the crack in the hollow.
const DUCHESS := ["duchess_asked", "duchess_seen_bend", "duchess_seen_pond", "duchess_seen_road", "duchess_seen_camp",
	"route01_rustlers_won", "duchess_loose", "seen_duchess_loose"]
## What a point past the Gallery, or past Chapter One, has also behind it.
const FREED := ["seen_gallery_almyra_freed", "seen_gallery_almyra_rest"]
const CHAPTER_ONE := ["chapter_one_complete", "court_sealed_choir_won", "kai_bonded", "custody_choice_made", "civara_classified"]


static func names(chapter: String) -> Array:
	return POINTS[chapter].map(func(point: Dictionary) -> String: return str(point.name))


static func flags_for(point: Dictionary) -> Array:
	## Every flag an ordinary run has set by this point.
	var flags: Array = ["overworld_onboarding_seen", "battle_onboarding_seen", "seen_morning_wake"]
	var until := str(point.until)
	var quests: Dictionary = GameData.datasets.get("quests", {})
	for id: String in QUESTS:
		var reached := false
		for step: Dictionary in quests.get(id, {}).get("steps", []):
			if str(step.flag) == until:
				reached = true
				break
			if not AHEAD.has(str(step.flag)):
				flags.append(str(step.flag))
		if reached:
			break
	for stage: String in GameState.STORY_STAGES.slice(0, GameState.stage_index(str(point.stage)) + 1):
		flags.append("stage_" + stage)
	if GameState.stage_index(str(point.stage)) >= GameState.stage_index("abnormal"):
		flags.append_array(["seen_after_spar", "seen_abnormal_signs", "route01_rowan_defeated", "route01_squire_defeated"])
		flags.append_array(DUCHESS)
	elif str(point.stage) == "village":
		flags.append("seen_after_spar")
	if GameState.stage_index(str(point.stage)) >= GameState.stage_index("incident"):
		flags.append("incident_started")
	if flags.has("court_stair_wisp_won"):
		flags.append("seen_court_stair_arrive")
	if GameState.stage_index(str(point.stage)) >= GameState.stage_index("complete"):
		flags.append_array(CHAPTER_ONE)
	if flags.has("court_gallery_husk_won"):
		flags.append_array(FREED)
	return flags + point.get("flags", [])


static func jump(chapter: String, index: int) -> Dictionary:
	## Starts a throwaway story at the point and returns where Kai stands.
	## The class last tried in the menu is kept for the points that have one.
	if not GameState.debug_enabled():
		return {}
	var point: Dictionary = POINTS[chapter][index]
	var class_id := GameState.player_class_id if GameState.player_class_id != "" else "warrior"
	GameState.start_story()
	GameState.temporary_playtest = true
	GameState.level = int(point.level)
	if GameState.level > 1:
		GameState.xp = int(GameState.progression().xp_to_level[GameState.level - 2])
	for flag: String in flags_for(point):
		GameState.flags[flag] = true
	if str(point.stage) != "morning":
		GameState.flags.erase("south_road_closed")
	GameState.story_stage = str(point.stage)
	match str(point.get("kit", "")):
		"class":
			GameState.debug_set_class(class_id)
			GameState.flags["class_" + class_id] = true
		"": pass
		_: GameState.set_kai_profile(str(point.kit))
	if GameState.has_flag("court_gallery_husk_won"):
		GameState.add_member("almyra", "almyra")   # freed in the Gallery, and with him since
	GameState.recover_party()
	return {"destination_location": point.at[0], "destination_spawn": point.at[1], "transition_type": "fade"}
