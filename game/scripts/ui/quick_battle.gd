extends Control
## Quick Battle: pick Kai's class, a Bonded Entity and a challenge, then
## fight. A separate mode (GameState.mode "quick"): it never touches the
## story save, and every battle comes back here. Challenges are ordinary
## encounters from data/encounters.yaml.

const PARTY_SETUP_SCENE := "res://scenes/ui/party_setup.tscn"
const BOOT_SCENE := "res://scenes/boot/boot.tscn"
const SCENE := "res://scenes/ui/quick_battle.tscn"
const CLASSES := ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
const ENTITIES := ["", "storm_lion", "iron_tortoise", "glass_mantis", "grave_stag", "mirror_fox", "ash_seraph"]
# [label, encounter id ("%s" is the class), who fights]
const CHALLENGES := [
	["Duel: a same-class assessor", "civara_assessment_%s", "Kai alone, 1v1"],
	["Old Greymaw", "greymaw_den", "Kai alone against the boss of Route 01"],
	["The Sealed Choir", "court_sealed_choir", "Kai, Warden Almyra and Specialist Hale, 3v1"],
	["Hollow Court skirmish", "hollow_court_battle", "Kai, Almyra and Liora against raiders, 3v3"],
]
const SCENERY := preload("res://assets/rework/hollow_court.png")

static var class_index := 0
static var entity_index := 0
static var challenge_index := 0
var row := 0
# "Bonded Entity" is offered only while Entities are switched on.
var rows: Array = ["Class", "Bonded Entity", "Challenge", "Fight"] if GameData.bonded_entities_enabled() else ["Class", "Challenge", "Fight"]
var _hints: HintBar


func _ready() -> void:
	# The background is drawn in _draw: a child would paint over it.
	_hints = HintBar.create(self, Rect2(0, 166, 320, 12), [["move_v", "Choose"], ["move_h", "Change"], ["interact", "Fight"], ["cancel", "Title"]])
	AudioRouter.play_music("main_theme")
	queue_redraw()


func encounter_id() -> String:
	var id := str(CHALLENGES[challenge_index][1])
	return id % CLASSES[class_index] if "%s" in id else id


func start() -> void:
	## The chosen class and Entity, then the chosen challenge.
	GameState.start_quick_battle(CLASSES[class_index])
	var kai := GameState.member("kai")
	kai["entity_id"] = ENTITIES[entity_index]
	GameState.pending_encounter = encounter_id()
	SceneTransition.change_scene(PARTY_SETUP_SCENE, "spectral")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var vertical := int(event.is_action_pressed("move_down")) - int(event.is_action_pressed("move_up"))
	var horizontal := int(event.is_action_pressed("move_right")) - int(event.is_action_pressed("move_left"))
	if event.is_action_pressed("cancel"):
		AudioRouter.play_sfx("ui", "cancel")
		SceneTransition.change_scene(BOOT_SCENE)
		return
	if vertical != 0:
		row = wrapi(row + vertical, 0, rows.size())
		AudioRouter.play_sfx("ui", "move")
	elif horizontal != 0:
		match rows[row]:
			"Class": class_index = wrapi(class_index + horizontal, 0, CLASSES.size())
			"Bonded Entity": entity_index = wrapi(entity_index + horizontal, 0, ENTITIES.size())
			"Challenge": challenge_index = wrapi(challenge_index + horizontal, 0, CHALLENGES.size())
		AudioRouter.play_sfx("ui", "move")
	elif event.is_action_pressed("interact"):
		AudioRouter.play_sfx("ui", "confirm")
		start()
		return
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, PresentationLayout.CANVAS), UiStyle.OBSIDIAN)
	draw_texture_rect(SCENERY, Rect2(Vector2(0, -10), Vector2(320, 320.0 * SCENERY.get_height() / SCENERY.get_width())), false, Color(0.28, 0.33, 0.44))
	UiStyle.draw_text(self, Vector2(0, 22), "QUICK BATTLE", 12, UiStyle.GOLD_BRIGHT, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.DISPLAY, 2.0)
	UiStyle.draw_text(self, Vector2(0, 34), "Any class, any opponent. Never touches your story save.", 6, UiStyle.TEXT_DIM, 320, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.REGULAR)
	UiStyle.draw_panel(self, Rect2(30, 42, 260, 118), UiStyle.NEUTRAL, false)
	var class_record := GameData.get_class_record(CLASSES[class_index])
	var crest := GameData.get_crest(str(GameState.DEFAULT_CREST_BY_CLASS.get(CLASSES[class_index], "")))
	var entity_id: String = ENTITIES[entity_index] if GameData.bonded_entities_enabled() else ""
	var values := {
		"Class": "%s  ·  %s" % [str(class_record.get("name", CLASSES[class_index])), str(crest.get("name", ""))],
		"Bonded Entity": "None" if entity_id == "" else str(GameData.get_entity(entity_id).get("name", entity_id)),
		"Challenge": str(CHALLENGES[challenge_index][0]),
	}
	for i in rows.size():
		var band := Rect2(40, 50 + i * 22, 111, 18)
		if i == row:
			UiStyle.draw_selection_band(self, band)
		UiStyle.draw_text(self, band.position + Vector2(6, 8), str(rows[i]).to_upper(), 6, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE, 1.0)
		if values.has(rows[i]):
			UiStyle.draw_text(self, band.position + Vector2(6, 16), "‹ %s ›" % values[rows[i]], 7, UiStyle.GOLD_BRIGHT if i == row else UiStyle.TEXT, 101, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE)
	UiStyle.draw_panel(self, Rect2(158, 50, 124, 82), UiStyle.NEUTRAL, false)
	UiStyle.draw_text(self, Vector2(166, 63), "BASE STATS", 7, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.INTERFACE, 0.6)
	UiStyle.draw_stat_profile(self, Vector2(166, 72), 108, class_record.get("base_stats", {}))
	var detail := str(CHALLENGES[challenge_index][2])
	if entity_id != "":
		detail += ".  " + str(GameData.get_entity(entity_id).get("description", ""))
	draw_multiline_string(UiStyle.font(UiStyle.REGULAR), Vector2(42, 142), detail, HORIZONTAL_ALIGNMENT_LEFT, 236, 6, 2, UiStyle.TEXT_DIM)
