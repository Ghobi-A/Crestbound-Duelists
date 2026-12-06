extends Node
## Footage harness: plays a real battle scene through its normal input path
## and saves every rendered frame, for before/after review of animation,
## VFX and HUD work. Nothing is skipped or forced except the command list.
##
##   godot --path game --fixed-fps 30 --resolution 1280x720 \
##     res://scenes/tools/battle_recorder.tscn -- --encounter=greymere_spar_danfor \
##     --script=brace,strike,brace --out=/abs/dir [--profile=kai_unsettled] \
##     [--class=mage] [--stage=aftermath] [--every=1] [--max-frames=900] \
##     [--enemy-hp=1] [--player-hp=1] [--resonance=100] [--quick] [--touch]
##     [--gear=iron_mace,ridge_mail]
##
## --script names menu labels (case-insensitive prefix) one per player turn,
## cycling; "auto" takes the default. Frames go to <out>/f_NNNNN.jpg.

var args := {}
var out_dir := ""
var script_steps: Array = []
var step := 0
var every := 1
var max_frames := 900
var frame_index := 0
var saved := 0
var scene: Node


func _ready() -> void:
	for raw in OS.get_cmdline_user_args():
		var parts := str(raw).trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	out_dir = str(args.get("out", ""))
	script_steps = str(args.get("script", "auto")).split(",")
	every = maxi(1, int(args.get("every", "1")))
	max_frames = int(args.get("max-frames", "900"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.has("touch"):
		# Phone capture: the layout the web shell's touch pad selects (A/B
		# prompts, roomier command rows), without the browser around it.
		InputDevice._touch_checked = true
		InputDevice._touch_pad = true
	_seed()
	scene = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	if args.has("enemy-hp"):
		for unit in scene.runtime.enemy_units: unit.hp = mini(unit.hp, int(args["enemy-hp"]))
	if args.has("resonance"):
		for unit in scene.runtime.player_units:
			if not unit.crest_record.is_empty(): unit.resonance = int(args["resonance"])
	if args.has("player-hp"):
		for unit in scene.runtime.player_units: unit.hp = mini(unit.hp, int(args["player-hp"]))
	scene.hud.refresh_rows()
	_drive()


func _seed() -> void:
	if args.has("quick"):
		GameState.start_new_game(str(args.get("class", "warrior")))
	else:
		GameState.start_story()
		GameState.advance_stage(str(args.get("stage", "morning")))
		if args.has("profile"): GameState.set_kai_profile(str(args.profile))
		if args.has("class"): GameState.stabilise_class(str(args["class"]))
		for member in str(args.get("members", "")).split(",", false):
			GameState.add_member(member, member)
	for piece in str(args.get("gear", "")).split(",", false):   # --gear=iron_mace,ridge_mail
		GameState.equipment_owned.append(piece)
		GameState.equip("kai", piece)
	GameState.set_flag("overworld_onboarding_seen")
	GameState.set_flag("battle_onboarding_seen")
	GameState.pending_encounter = str(args.get("encounter", "greymere_spar_danfor"))


func _press() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	scene._unhandled_input(event)


func _pick(label: String) -> void:
	var menu: Node = scene.hud.action_menu
	if label == "auto": return
	for i in menu.entries.size():
		var entry: Dictionary = menu.entries[i]
		if str(entry.label).to_lower().begins_with(label.to_lower()) and bool(entry.get("enabled", true)):
			menu.move_cursor(i - menu.cursor)   # the real path: details refresh too
			return


func _drive() -> void:
	var settle := 0
	while frame_index < max_frames:
		await RenderingServer.frame_post_draw
		if frame_index % every == 0:
			get_viewport().get_texture().get_image().save_jpg("%s/f_%05d.jpg" % [out_dir, saved], 0.88)
			saved += 1
		frame_index += 1
		if scene.dialogue.active:
			if frame_index % 20 == 0: scene.dialogue._advance()
			continue
		match scene.state:
			scene.State.SELECT_MENU:
				settle += 1
				if settle == 12:
					_pick(str(script_steps[step % script_steps.size()]).strip_edges())
				elif settle >= 24:
					step += 1
					settle = 0
					_press()
			scene.State.SELECT_TARGET, scene.State.PREVIEW:
				settle += 1
				if settle >= 14:
					settle = 0
					_press()
			scene.State.RESULT:
				settle += 1
				if settle >= 75: break
			_:
				settle = 0
	print("BATTLE_RECORDER: %d frames to %s" % [saved, out_dir])
	get_tree().quit()
