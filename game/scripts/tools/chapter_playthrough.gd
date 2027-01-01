extends Node
## A simulated first-time player for the story (QA tool, not shipped logic).
##
## Boots the real title scene and plays to the end of Chapter One, or with
## chapters=2 on to the end of Chapter Two's opening, with input events only: it never sets a flag, skips a line or resolves a battle for
## itself. It walks on real collision, follows only the objective marker the
## HUD shows (QuestMap), reads at human speed and picks moves the way a
## player reading the menu would. Where the game gives it nothing to follow
## it says so, then asks around, which is what the "no_guidance" and "stall"
## records in the log mean.
##
## godot --headless --fixed-fps 30 --path game res://scenes/tools/chapter_playthrough.tscn --
##     reload=1 quits to the title and continues at random moments; mash=1 never
##     reads; monkey=<seconds> presses anything at all for that long, then plays on.
##     class=warrior seed=1 skill=novice|steady side=0|1 pin=0|1 chapters=1|2 out=<file.jsonl> [shots=<dir>] [until=<stage>]
##
## Times in the log are game seconds, so they hold at any run speed.

const BootScreenClass := preload("res://scripts/ui/boot_screen.gd")
const QuestMap := preload("res://scripts/ui/menu/quest_map.gd")
const CLASS_WORD := {"warrior": "Crimson", "guardian": "Azure", "mage": "Ember", "sorcerer": "Eclipse",
	"assassin": "Glass", "neutral": "Verdant"}
const REFUSALS := ["Not yet.", "Wait.", "Give me a minute.", "Not right now.", "Leave it alone.", "Stay in Greymere.", "A moment first.", "Let me choose again.",
	"A little longer.", "Not now.", "Just looking.", "Still no."]
const WORDS_PER_SECOND := 4.2
const STALL_SECONDS := 240.0
const MAX_SECONDS := 3.0 * 3600.0

var options := {"class": "warrior", "seed": "1", "skill": "novice", "side": "0", "out": "", "shots": "", "until": "", "pin": "0", "reload": "0", "mash": "0", "monkey": "0", "chapters": "1"}
var rng := RandomNumberGenerator.new()
var clock := 0.0
var out_file: FileAccess
var shot_count := 0
var held := ""
var chosen := {}               # choice label -> times picked
var talked := {}               # "location/npc/stage" -> true
var last_progress := 0.0
var progress_key := ""
var losses := {}               # encounter -> defeats
var battle := {}
var spent := {"reading": 0.0, "walking": 0.0, "battle_choice": 0.0, "battle_playback": 0.0, "cinematic": 0.0, "transition": 0.0, "other": 0.0}
var guidance_gap := ""
var quit_at := 30.0
var ended := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2:
			options[pair[0]] = pair[1]
	rng.seed = int(options.seed)
	seed(int(options.seed))
	process_priority = -100
	# How often a player catches the ring: a novice about half the time.
	TimedPress.autopilot = ["perfect", "good", "good", "", ""] if str(options.skill) == "novice" else ["perfect", "perfect", "good", "good", ""]
	if str(options.mash) == "1":
		TimedPress.autopilot = [""]
	_play.call_deferred()


func _play() -> void:
	get_tree().current_scene = null   # stay alive while the game changes scenes
	get_tree().change_scene_to_file("res://scenes/boot/boot.tscn")
	await _wait(1.5)
	await _shot("title")
	while not ended:
		await _turn()
	_release()
	note("summary", {"minutes": snappedf(clock / 60.0, 0.1), "spent": spent, "losses": losses,
		"level": GameState.level, "crowns": GameState.crowns, "flags": GameState.flags.size(), "stage": GameState.story_stage})
	print("PLAYTHROUGH %s seed %s %s: stage=%s %.1f min, losses %s" % [options["class"], options.seed, options.skill,
		GameState.story_stage, clock / 60.0, JSON.stringify(losses)])
	var goal := "chapter_two_opening_complete" if str(options.chapters) == "2" else "chapter_one_complete"
	get_tree().quit(0 if GameState.has_flag(goal) or str(options.until) != "" else 1)


# ── Time, input, notes ───────────────────────────────────────────────

func _frame(bucket := "other") -> void:
	await get_tree().process_frame
	var delta := get_process_delta_time()
	clock += delta
	spent[bucket] += delta


func _wait(seconds: float, bucket := "other") -> void:
	var until := clock + seconds
	while clock < until:
		await _frame(bucket)


func _press(action: String, bucket := "other") -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await _frame(bucket)
	await _frame(bucket)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await _frame(bucket)


func _hold(action: String) -> void:
	if held == action:
		return
	_release()
	held = action
	Input.action_press(action)
	Input.action_press("run")   # the corner of the screen says how; everyone does


func _release() -> void:
	if held != "":
		Input.action_release(held)
		Input.action_release("run")
		held = ""


func note(kind: String, data := {}) -> void:
	var record := {"t": snappedf(clock, 0.1), "kind": kind, "where": GameState.location_id, "stage": GameState.story_stage}
	record.merge(data)
	if str(options.out) != "":
		# Written as it goes, so an interrupted run still leaves its record.
		if out_file == null:
			out_file = FileAccess.open(str(options.out), FileAccess.WRITE)
		out_file.store_line(JSON.stringify(record))
		out_file.flush()


func _shot(label: String) -> void:
	if str(options.shots) == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	shot_count += 1
	get_viewport().get_texture().get_image().save_png("%s/%03d_%s.png" % [options.shots, shot_count, label.validate_filename()])


# ── What is on screen ────────────────────────────────────────────────

func _turn() -> void:
	if clock > MAX_SECONDS:
		note("timeout")
		ended = true
		return
	if str(options.until) != "" and GameState.stage_index(GameState.story_stage) >= GameState.stage_index(str(options.until)):
		ended = true
		return
	var scene := get_tree().current_scene
	if scene == null or SceneTransition._busy:
		_release()
		await _frame("transition")
		return
	if GameState.temporary_playtest:
		# The monkey found the debug menu's fixed-seed test mode: leave it.
		SceneTransition.change_scene("res://scenes/boot/boot.tscn")
		while SceneTransition._busy:
			await _frame("transition")
		await _title(get_tree().current_scene)
		return
	if clock < float(options.monkey) and clock > 4.0:
		await _monkey()
		return
	if str(options.reload) == "1" and clock > quit_at and not scene is BootScreenClass and not scene.has_method("skip") and GameState.mode == "story":
		await _quit_and_continue(scene)
		return
	if scene is BootScreenClass:
		await _title(scene)
	elif scene is WorldLocation:
		await _world(scene)
	elif scene is EndOfDemoScreen:
		note("chapter_end", {"minutes": snappedf(clock / 60.0, 0.1), "level": GameState.level, "crowns": GameState.crowns})
		await _wait(2.0)
		await _shot("credits")
		if str(options.chapters) != "2" or GameState.has_flag("chapter_two_opening_complete"):
			ended = true
			return
		# The card's first option goes on into Chapter Two.
		while not scene._card:
			await _press("interact")
		await _wait(1.0)
		await _shot("card")
		await _press("interact")
		while get_tree().current_scene == scene or SceneTransition._busy:
			await _frame("transition")
	elif scene.has_method("skip") and "finished" in scene:
		await _watch(scene)
	elif "action_menu" in scene or "round_preview" in scene or "target_selector" in scene:
		await _battle(scene)
	elif "_slots" in scene and "_encounter" in scene:
		await _setup(scene)
	else:
		await _wait(1.0)
		await _press("cancel")   # Quick Battle and the like: back out
		await _wait(0.5)


func _title(scene: Node) -> void:
	await _wait(0.8)
	if scene._screen != 0:   # some page of the title is open
		await _press("cancel")
		return
	var wanted := "Continue" if scene._menu_options.has("Continue") else ("Recover Save" if scene._menu_options.has("Recover Save") else "New Game")
	while is_instance_valid(scene) and get_tree().current_scene == scene and scene._menu_options[scene._menu_index] != wanted:
		await _press("move_down")
	await _press("interact")
	while get_tree().current_scene == scene or SceneTransition._busy:
		await _frame("transition")


func _quit_and_continue(scene: Node) -> void:
	## Closes the game wherever it is (mid-line, mid-fight) and continues from
	## the title. What comes back must be the last save, whole.
	quit_at = clock + rng.randf_range(20.0, 70.0)
	_release()
	var where := str(scene.name)
	var talking: bool = "_dialogue" in scene and scene._dialogue != null and scene._dialogue.active
	var saved: Dictionary = SaveManager._read_payload().get("state", {})
	SceneTransition.change_scene("res://scenes/boot/boot.tscn")
	while SceneTransition._busy:
		await _frame("transition")
	await _title(get_tree().current_scene)
	var lost := []
	for key in ["flags", "story_stage", "crowns", "inventory", "xp", "quests_rewarded", "player_class_id"]:
		if JSON.stringify(saved.get(key)) != JSON.stringify(JSON.parse_string(JSON.stringify(GameState.to_save_dict()[key]))) and key != "flags":
			lost.append(key)
	for flag in saved.get("flags", {}):
		if saved.flags[flag] and not GameState.has_flag(flag): lost.append("flag " + flag)
	note("quit_continue", {"scene": where, "talking": talking, "lost": lost})


func _monkey() -> void:
	if rng.randf() < 0.2:
		_hold(["move_up", "move_down", "move_left", "move_right"][rng.randi() % 4])
		await _wait(rng.randf_range(0.1, 1.5))
		_release()
	await _press(["interact", "interact", "interact", "cancel", "move_up", "move_down", "move_left", "move_right"][rng.randi() % 8])
	last_progress = clock


func _watch(scene: Node) -> void:
	var name_ := str(scene.timeline.get("id", scene.timeline.get("title", "cinematic")))
	note("cinematic", {"id": name_, "seconds": scene._duration})
	while is_instance_valid(scene) and get_tree().current_scene == scene and not scene.finished:
		await _frame("cinematic")
	while SceneTransition._busy or get_tree().current_scene == scene:
		await _frame("transition")


func _setup(scene: Node) -> void:
	await _wait(rng.randf_range(1.5, 3.0), "battle_choice")
	await _shot("setup_" + GameState.pending_encounter)
	while is_instance_valid(scene) and get_tree().current_scene == scene and scene._cursor != GameState.party.size():
		await _press("move_down", "battle_choice")
	await _press("interact", "battle_choice")
	while get_tree().current_scene == scene:
		await _frame("transition")


# ── The world ────────────────────────────────────────────────────────

func _world(map: WorldLocation) -> void:
	if map._player == null:
		await _frame()
		return
	_track_progress()
	if map._dialogue.active:
		_release()
		await _read(map._dialogue)
		return
	if map._minigame.active:
		await _herd(map._minigame)
		return
	if map._menu_open:
		await _wait(0.3)
		await _press("cancel")
		return
	if map._trade.active:
		await _wait(1.0)
		await _press("cancel")
		return
	if map.movement_blocked():
		_release()
		await _frame()
		return
	var errand := _errand(map)
	if errand.is_empty():
		_release()
		await _frame()
		return
	await _go(map, errand)


func _track_progress() -> void:
	var key := "%s/%d/%s" % [GameState.story_stage, GameState.flags.size(), GameState.location_id]
	if key != progress_key:
		progress_key = key
		last_progress = clock
	elif clock - last_progress > STALL_SECONDS:
		note("stall", {"tile": str(GameState.player_tile), "objective": _guidance().text})
		ended = true


func _guidance() -> Dictionary:
	## Exactly what the HUD line and the journal map would tell the player.
	if str(options.pin) == "1":
		# A player who opens the journal and pins the story quest.
		for id in GameData.datasets.get("quests", {}):
			if str(id).begins_with("main_") and GameState.quest_state(GameData.datasets.quests[id]) == "active":
				GameState.tracked_quest_id = str(id)
	var quest := QuestMap.followed_quest()
	return {"text": str(QuestMap.objective(quest).get("text", "")), "goal": QuestMap.destination(quest)}


func _errand(map: WorldLocation) -> Dictionary:
	var rest := _rest_spot(map)
	if not rest.is_empty():
		return rest
	# Curious players talk to people once per chapter beat.
	if str(options.side) == "1":
		var nearest := _someone_new(map)
		if not nearest.is_empty():
			return nearest
		for id in GameData.datasets.get("quests", {}):
			var side: Dictionary = GameData.datasets.quests[id]
			if str(id).begins_with("side_") and GameState.quest_state(side) == "active" and not _gives_up(id):
				var at := QuestMap.destination(side)
				var way := QuestMap.local_waypoint(at)
				if way.x >= 0:
					return {"tile": way, "why": id}
	var guide := _guidance()
	var goal: Array = guide.goal
	if not goal.is_empty():
		var waypoint := QuestMap.local_waypoint(goal)
		if waypoint.x >= 0 and int(talked.get("dud/%s/%d" % [str(waypoint), GameState.flags.size()], 0)) < 2:
			guidance_gap = ""
			return {"tile": waypoint, "why": "marker"}
	var gap := "%s|%s|%s" % [GameState.story_stage, map.location_id, guide.text]
	if gap != guidance_gap:
		guidance_gap = gap
		note("no_guidance", {"objective": guide.text, "goal": goal, "tile": str(map._player.tile)})
		await_shot = "no_guidance_" + map.location_id
	# Nothing to follow: ask whoever is here, then try the ways out.
	var someone := _someone_new(map)
	if not someone.is_empty():
		return someone
	return _way_out(map)

var await_shot := ""


func _gives_up(id: String) -> bool:
	# Optional fights that beat this player three times are left alone.
	if id == "side_grey_wolf": return int(losses.get("greymaw_den", 0)) >= 3
	if id == "side_joey_wager": return int(losses.get("route01_challenger", 0)) + int(losses.get("joey_wager", 0)) >= 3
	if id == "side_joey_training": return int(losses.get("joey_spar", 0)) >= 3
	return false


func _someone_new(map: WorldLocation) -> Dictionary:
	var best := {}
	var shortest := 9999
	for tile in map._npc_tiles:
		if map._trainers.has(tile):
			continue
		var key := "%s/%s/%s" % [map.location_id, map._npc_tiles[tile].npc_name, GameState.story_stage]
		if talked.has(key):
			continue
		var path := _path(map, map._player.tile, tile)
		if not path.is_empty() and path.size() < shortest:
			shortest = path.size()
			best = {"tile": tile, "why": "talk", "key": key}
	return best


func _rest_spot(map: WorldLocation) -> Dictionary:
	## Hurt, and there is somewhere to rest in sight: use it. A novice only
	## thinks of it once badly hurt.
	var worst := 1.0
	for entry: Dictionary in GameState.party:
		worst = minf(worst, float(GameState.member_hp(entry)) / maxf(1.0, GameState.member_max_hp(entry)))
	if worst > (0.45 if str(options.skill) == "novice" else 0.75):
		return {}
	for tile in map._interactions:
		if str(map._interactions[tile].get("kind", "")) == "recovery" and not _path(map, map._player.tile, tile).is_empty() \
				and int(talked.get("dud/%s/%d" % [str(tile), GameState.flags.size()], 0)) < 2:
			return {"tile": tile, "why": "rest"}
	return {}


func _way_out(map: WorldLocation) -> Dictionary:
	var ways: Array = []
	for tile in map._doors:
		if not map._doors[tile].locked:
			ways.append(tile)
	for tile in map._exits:
		if WorldCatalog.present(map._exits[tile]):
			ways.append(tile)
	for tile in map._interactions:
		if str(map._interactions[tile].get("verb", "")) in ["Descend", "Travel"]:
			ways.append(tile)
	ways.sort_custom(func(a, b): return int(talked.get("way/%s%s" % [map.location_id, a], 0)) < int(talked.get("way/%s%s" % [map.location_id, b], 0)))
	if ways.is_empty():
		return {}
	var key := "way/%s%s" % [map.location_id, ways[0]]
	return {"tile": ways[0], "why": "wander", "count": key}


func _go(map: WorldLocation, errand: Dictionary) -> void:
	var target: Vector2i = errand.tile
	if await_shot != "":
		await _shot(await_shot)
		await_shot = ""
	var player := map._player
	var stuck := 0
	var known := GameState.flags.size()
	while is_instance_valid(map) and get_tree().current_scene == map and not map.movement_blocked():
		_track_progress()
		if ended:
			_release()
			return
		if errand.why == "marker" and GameState.flags.size() != known:
			return   # what the marker showed has moved on (a goat, say): look again
		var path := _path(map, player.tile, target)
		if path.is_empty():
			_release()
			note("unreachable", {"tile": str(target), "from": str(player.tile), "why": errand.why})
			_dud(map, target)
			await _wait(1.0, "walking")
			return
		var next: Vector2i = path[1] if path.size() > 1 else target
		if path.size() <= 1 or (path.size() == 2 and (not map.is_walkable(target) or map._interactions.has(target))):
			break
		_hold(_action(next - player.tile))
		await _frame("walking")
		stuck = 0 if player.is_moving() else stuck + 1
		if stuck > 90:
			_release()
			note("stuck", {"tile": str(player.tile), "target": str(target)})
			_dud(map, target)
			return
	_release()
	if not is_instance_valid(map) or get_tree().current_scene != map or map.movement_blocked():
		return
	while player.is_moving():
		await _frame("walking")
	# Leaving by a road mouth: keep walking outward.
	if map._exits.has(target) and player.tile == target:
		if errand.has("count"):
			talked[errand.count] = int(talked.get(errand.count, 0)) + 1
		_hold(_action(WorldCatalog.tile(map._exits[target].direction)))
		await _wait(0.4, "walking")
		_release()
		return
	var toward := target - player.tile
	if toward == Vector2i.ZERO:
		# Standing on the marker with nothing to press.
		_dud(map, target)
		note("marker_empty", {"tile": str(target), "why": errand.why})
		await _wait(1.0, "walking")
		return
	var turning := 0
	while player.facing != toward and turning < 30:
		_hold(_action(toward))
		await _frame("walking")
		turning += 1
	_release()
	await _wait(0.15, "walking")
	if errand.has("key"):
		talked[errand.key] = true
	if errand.has("count"):
		talked[errand.count] = int(talked.get(errand.count, 0)) + 1
	var before := GameState.flags.size()
	await _press("interact", "walking")
	await _wait(0.2, "walking")
	if is_instance_valid(map) and get_tree().current_scene == map and not map.movement_blocked() and GameState.flags.size() == before:
		note("nothing_there", {"tile": str(target), "why": errand.why})
		_dud(map, target)
	elif is_instance_valid(map) and map._dialogue.active:
		var flags_before := GameState.flags.size()
		var key := map._dialogue._current_key
		while is_instance_valid(map) and get_tree().current_scene == map and map._dialogue.active:
			await _read(map._dialogue)
		if GameState.flags.size() == flags_before and errand.why != "talk" and not SceneTransition._busy:
			_dud(map, target)
			note("marker_talk_no_progress", {"dialogue": key, "why": errand.why})


func _dud(_map: WorldLocation, target: Vector2i) -> void:
	var key := "dud/%s/%d" % [str(target), GameState.flags.size()]
	talked[key] = int(talked.get(key, 0)) + 1


func _action(direction: Vector2i) -> String:
	for action in OverworldPlayer.DIRECTIONS:
		if OverworldPlayer.DIRECTIONS[action] == direction:
			return action
	return "move_down"


func _path(map: WorldLocation, from: Vector2i, to: Vector2i) -> Array:
	## Tiles from `from` to `to`; `to` may be solid (a person, a door).
	if from == to:
		return [from]
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for direction: Vector2i in OverworldPlayer.DIRECTIONS.values():
			var next: Vector2i = at + direction
			if came.has(next):
				continue
			if next == to:
				var path: Array = [to, at]
				while at != from:
					at = came[at]
					path.append(at)
				path.reverse()
				return path
			if map.is_walkable(next):
				came[next] = at
				queue.append(next)
	return []


func _herd(game: MiniGameOverlay) -> void:
	## Goat Round-Up: get behind the nearest loose goat and push it penward.
	note("minigame", {"id": str(game.game.get("id", ""))})
	while is_instance_valid(game) and game.active:
		if game.done:
			_steer(Vector2.ZERO)
			await _wait(0.5)
			continue
		if game.kind == "timing":
			if absf(game.ripple - game.band_center) < 0.05:
				await _press("interact")
			await _frame()
			continue
		var pen := game.pen_rect().get_center()
		var loose := game.goats.filter(func(g): return not g.penned)
		if loose.is_empty():
			await _frame()
			continue
		loose.sort_custom(func(a, b): return a.pos.distance_to(pen) < b.pos.distance_to(pen))
		var goat: Dictionary = loose[0]
		var behind: Vector2 = goat.pos + (goat.pos - pen).normalized() * 1.6
		_steer(behind - game.kai)
		await _frame()
	_steer(Vector2.ZERO)
	if is_instance_valid(game):
		note("minigame_end", {"won": game.won})


func _steer(to: Vector2) -> void:
	for action in OverworldPlayer.DIRECTIONS:
		var along := Vector2(OverworldPlayer.DIRECTIONS[action]).dot(to)
		if along > 0.25: Input.action_press(action)
		else: Input.action_release(action)


# ── Reading ──────────────────────────────────────────────────────────

func _read(box: DialogueBox) -> void:
	if box.is_choosing():
		var labels: Array = box._choices.map(func(c): return str(c.get("label", "")))
		await _wait(0.8 + " ".join(labels).split(" ").size() / WORDS_PER_SECOND, "reading")
		await _shot("choice_" + box._current_key)
		var pick := _choose(labels)
		note("choice", {"dialogue": box._current_key, "options": labels, "picked": labels[pick]})
		while box.is_choosing() and box._choice_index != pick:
			await _press("move_down", "reading")
			await _wait(0.12, "reading")
		chosen[labels[pick]] = int(chosen.get(labels[pick], 0)) + 1
		await _press("interact", "reading")
		return
	if str(options.mash) == "1":
		await _press("interact", "reading")
		return
	var began := clock
	var words := box._text_label.text.split(" ").size()
	if box._entry_index == 0 and box._line_index == 0 and box._page_index == 0:
		note("dialogue", {"key": box._current_key, "speaker": box._speaker_label.text, "staged": box.staged})
	while is_instance_valid(box) and box.active and box.revealing:
		await _frame("reading")
	if str(options.shots) != "" and box.active and (box._entry_index == 0 or box.staged):
		await _shot("say_%s_%d" % [box._current_key, box._entry_index])
	while clock < began + 0.5 + words / WORDS_PER_SECOND:
		await _frame("reading")
	if is_instance_valid(box) and box.active and not box.is_choosing():
		await _press("interact", "reading")


func _choose(labels: Array) -> int:
	for i in labels.size():
		if str(labels[i]).begins_with(CLASS_WORD[str(options["class"])]):
			return i
	var best := 0
	var fewest := 9999
	for i in labels.size():
		var count := int(chosen.get(labels[i], 0)) + (1000 if labels[i] in REFUSALS else 0)
		if labels.has("And the other road?") and count == 0 and i < labels.size():
			return i     # hear every question out before deciding
		if count < fewest and not labels.has("And the other road?"):
			fewest = count
			best = i
		if labels.size() == 2 and i == 0 and count < 1000:
			return 0
	if labels.has("And the other road?"):
		return labels.find("And the other road?")
	return best


# ── Battle ───────────────────────────────────────────────────────────

func _battle(scene: Node) -> void:
	var id := GameState.pending_encounter
	battle = {"encounter": id, "began": clock, "choice": spent.battle_choice, "playback": spent.battle_playback, "braces": 0, "items": 0, "awakens": 0, "moves": {}}
	await _wait(0.6, "battle_choice")
	await _shot("battle_" + id)
	var round_shot := 0
	var moment := ""
	var still_since := clock
	while not ended and is_instance_valid(scene) and get_tree().current_scene == scene:
		var now := "%d/%d" % [int(scene.state), scene.runtime.round_number if scene.runtime != null else 0]
		if now != moment:
			moment = now
			still_since = clock
		elif clock - still_since > STALL_SECONDS:
			note("battle_stall", {"encounter": id, "at": now})
			ended = true
			return
		if scene.onboarding != null and scene.onboarding.active:
			await _wait(6.0, "reading")
			await _shot("onboarding")
			await _press("interact", "reading")
			continue
		if scene.dialogue != null and scene.dialogue.active:
			await _read(scene.dialogue)
			continue
		if scene.result_presentation != null and is_instance_valid(scene.result_presentation) and scene.result_presentation._active:
			await _result(scene, id)
			continue
		if scene.mark_sheet != null and is_instance_valid(scene.mark_sheet):
			await _marks(scene, id)
			continue
		if str(options.reload) == "1" and clock > quit_at:
			return
		match int(scene.state):
			1:
				if scene.runtime.round_number > 60:
					note("endless_battle", {"encounter": id})
					ended = true
					return
				await _command(scene)
			2:
				await _target(scene)
			3:
				await _wait(0.6, "battle_choice")
				if scene.hud.round_preview.confirmed():
					await _press("interact", "battle_choice")
				else:
					await _press("move_right", "battle_choice")
			4:
				if round_shot != scene.runtime.round_number and round_shot < 4:
					round_shot = scene.runtime.round_number
					await _wait(0.75, "battle_playback")
					await _shot("round_%s_%d" % [id, round_shot])
				await _frame("battle_playback")
			_:
				await _frame("battle_playback")


func _marks(scene: Node, id: String) -> void:
	## A practical is marked, not won or lost: read the sheet, then go on.
	var sheet: MarkSheet = scene.mark_sheet
	while is_instance_valid(sheet) and not sheet._done:
		await _frame("reading")
	if not is_instance_valid(sheet):
		return
	var marks := {}
	var words := 0
	for row in sheet._sheet.rows:
		marks[row.id] = row.grade
		words += str(row.line).split(" ").size()
	_note_battle(scene, id, {"marks": marks, "commended": bool(sheet._sheet.get("commended", false))})
	await _wait(1.0 + words / WORDS_PER_SECOND, "reading")
	await _shot("marks_" + id)
	last_progress = clock
	while get_tree().current_scene == scene and is_instance_valid(sheet) and not sheet.is_queued_for_deletion():
		await _press("interact", "reading")
	await _wait(0.4, "transition")


func _note_battle(scene: Node, id: String, extra := {}) -> void:
	var party := []
	for unit in scene.runtime.player_units:
		party.append("%s %d/%d" % [unit.display_name, unit.hp, unit.max_hp])
	var foes := []
	for unit in scene.runtime.enemy_units:
		foes.append("%s %d/%d" % [unit.display_name, unit.hp, unit.max_hp])
	var record := {"encounter": id, "won": scene.runtime.victory(), "rounds": scene.runtime.round_number, "seconds": snappedf(clock - battle.began, 0.1),
		"choosing": snappedf(spent.battle_choice - battle.choice, 0.1), "playback": snappedf(spent.battle_playback - battle.playback, 0.1),
		"party": party, "foes": foes, "braces": battle.braces, "items": battle.items, "awakens": battle.awakens, "moves": battle.moves,
		"level": GameState.level, "class": GameState.player_class_id}
	record.merge(extra)
	note("battle", record)


func _result(scene: Node, id: String) -> void:
	var won: bool = scene.runtime.victory()
	_note_battle(scene, id)
	await _wait(1.6, "reading")
	await _shot(("won_" if won else "lost_") + id)
	last_progress = clock   # a hard fight is not a stall; twelve losses to it still end the run
	if not won:
		losses[id] = int(losses.get(id, 0)) + 1
		if int(losses[id]) >= 12:
			note("hopeless_battle", {"encounter": id})
			ended = true
			return
		# Otherwise take whichever choice the screen opens on.
		if int(losses[id]) % 4 == 0 and scene.result_presentation._choices.size() > 1 and scene.result_presentation._cursor == 0:
			await _press("move_down", "reading")   # give up this time and recover
	await _press("interact", "reading")
	await _wait(0.4, "transition")


var _plan := {}

func _command(scene: Node) -> void:
	var menu: ActionMenu = scene.hud.action_menu
	var unit: BattleUnit = scene._current_unit()
	await _wait(rng.randf_range(0.9, 2.2), "battle_choice")
	_plan = _decide(scene, unit, menu)
	var index: int = _plan.index
	var guard := 0
	while menu.cursor != index and guard < 24:
		await _press("move_down", "battle_choice")
		await _wait(0.1, "battle_choice")
		guard += 1
	if menu.cursor != index:
		note("menu_unreachable", {"wanted": index, "cursor": menu.cursor})
	var kind := str(menu.current_entry().kind)
	if kind == "brace": battle.braces += 1
	elif kind == "awaken": battle.awakens += 1
	elif kind == "item": battle.items += 1
	elif kind == "move":
		var label := str(menu.current_entry().label)
		battle.moves[label] = int(battle.moves.get(label, 0)) + 1
	await _press("interact", "battle_choice")


func _decide(scene: Node, unit: BattleUnit, menu: ActionMenu) -> Dictionary:
	var novice := str(options.skill) == "novice"
	var moves: Array = []
	var brace := -1
	for i in menu.entries.size():
		var entry: Dictionary = menu.entries[i]
		if not entry.enabled:
			continue
		match str(entry.kind):
			"awaken":
				if not scene.awaken_armed and not (novice and rng.randf() < 0.3):
					return {"index": i}
			"item":
				if str(entry.item_id) == str(_plan.get("item", "")):
					return {"index": i, "ally": unit}
			"items":
				var heal := _healing(scene.available_inventory())
				if heal != "" and unit.hp < unit.max_hp * (0.3 if novice else 0.4):
					return {"index": i, "item": heal}
			"brace": brace = i
			"move": moves.append(i)
	if scene.menu_mode == "items":
		return {"index": 0, "ally": unit}
	if scene._incoming_telegraph_hint(unit) != "" and brace >= 0 and rng.randf() < (0.6 if novice else 0.95):
		return {"index": brace}
	if moves.is_empty():
		return {"index": maxi(brace, 0)}
	# Otherwise the move that reads as strongest; a novice also tries things.
	if novice and rng.randf() < 0.3:
		return {"index": moves[rng.randi() % moves.size()], "foe": _weakest(scene)}
	var best := {"index": moves[0], "foe": _weakest(scene)}
	var top := -1.0
	for i in moves:
		var move: Dictionary = menu.entries[i].move
		if str(move.get("target_rule", "enemy")) == "self":
			continue
		for foe in scene.runtime.living("enemy"):
			var hurt: Vector2i = scene.resolver.damage_range(unit, foe, move, unit.last_move_id)
			var worth: float = minf((hurt.x + hurt.y) / 2.0, foe.hp) * scene.resolver.accuracy_of(unit, move, foe)
			if (hurt.x + hurt.y) / 2.0 >= foe.hp: worth *= 1.4
			if move.get("telegraph", false): worth *= 0.6
			if str(move.get("target_rule", "")) == "all_enemies": worth *= scene.runtime.living("enemy").size()
			if worth > top:
				top = worth
				best = {"index": i, "foe": foe}
	return best


func _weakest(scene: Node) -> BattleUnit:
	var foes: Array = scene.runtime.living("enemy").duplicate()
	foes.sort_custom(func(a, b): return a.hp < b.hp)
	return foes[0] if not foes.is_empty() else null


func _healing(bag: Dictionary) -> String:
	for item in ActionMenu.usable_items(bag):
		if str(item.battle_effect.get("type", "")).contains("heal"):
			return str(item.id)
	return ""


func _target(scene: Node) -> void:
	await _wait(rng.randf_range(0.4, 0.9), "battle_choice")
	var wanted = _plan.get("ally", _plan.get("foe"))
	var guard := 0
	while wanted != null and scene.target_selector.targets.has(wanted) and scene.target_selector.current() != wanted and guard < 8:
		await _press("move_right", "battle_choice")
		await _wait(0.1, "battle_choice")
		guard += 1
	await _press("interact", "battle_choice")
