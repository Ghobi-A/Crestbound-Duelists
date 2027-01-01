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
##     [--preset=high|medium|low] [--perf] [--shots=12,40,...] [--entity=storm_lion]
##
## --view=hd2d films the HD-2D picture.
## --preset applies a graphics preset for this run only (never saved).
## --every=0 saves no frames; --shots saves just the listed frame indices.
## --perf samples frame, render and memory monitors into <out>/perf.json.
## --entity bonds Kai to an Entity for this battle, as Quick Battle does.
## --rng-seed=N seeds the battle's dice (BattleDice) and the global RNG, so
## two takes that differ only in presentation resolve identically.
## --study=normal_basic|awakened_basic|normal_art|awakened_art|transform|awakened_idle
## records one controlled take through the real battle resolver and presentation.
## --member=kai selects the participant within an encounter's player party.
##
## --timing=perfect|good meets every closing ring.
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
var shots: Array = []
var perf := false
var _samples: Array = []
var _last_usec := 0


func _ready() -> void:
	for raw in OS.get_cmdline_user_args():
		var parts := str(raw).trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	out_dir = str(args.get("out", ""))
	script_steps = str(args.get("script", "auto")).split(",")
	every = maxi(0, int(args.get("every", "1")))
	for shot in str(args.get("shots", "")).split(",", false): shots.append(int(shot))
	perf = args.has("perf")
	if args.has("preset") and GraphicsSettings.PRESETS.has(str(args.preset)):
		GraphicsSettings._preset = str(args.preset)   # this run only; not persisted
	if args.has("view"):
		GraphicsSettings._view = str(args.view)       # painted or hd2d; not persisted either
	max_frames = int(args.get("max-frames", "900"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.has("touch"):
		# Phone capture: the layout the web shell's touch pad selects (A/B
		# prompts, roomier command rows), without the browser around it.
		InputDevice._touch_checked = true
		InputDevice._touch_pad = true
	if args.has("timing"):
		TimedPress.autopilot = [str(args.timing)]   # good or perfect: meets every ring
	_seed()
	if args.has("rng-seed"):
		seed(int(args["rng-seed"]))
	scene = load("res://scenes/battle/party_battle.tscn").instantiate()
	add_child(scene)
	if args.has("rng-seed"):
		# Combat draws from the resolver's own dice, not the global RNG.
		# Nothing has rolled yet: enemy plans and hits come after selection.
		scene.resolver.dice = BattleDice.seeded(int(args["rng-seed"]))
	await get_tree().process_frame
	if args.has("enemy-hp"):
		for unit in scene.runtime.enemy_units: unit.hp = mini(unit.hp, int(args["enemy-hp"]))
	if args.has("resonance"):
		for unit in scene.runtime.player_units:
			if not unit.crest_record.is_empty(): unit.resonance = int(args["resonance"])
	if args.has("player-hp"):
		for unit in scene.runtime.player_units: unit.hp = mini(unit.hp, int(args["player-hp"]))
	scene.hud.refresh_rows()
	if perf:
		# Uncapped frames: wall-clock frame time is then the real cost.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if args.has("study"):
		while scene.dialogue.active:
			scene.dialogue._advance()
		scene.hud.action_menu.hide()
		_study(str(args.study))
	_drive()


func _study(take: String) -> void:
	var actor: BattleUnit
	for unit: BattleUnit in scene.runtime.player_units:
		if unit.member_id == str(args.get("member", "kai")):
			actor = unit
			break
	if actor == null or take not in ["normal_basic", "awakened_basic", "normal_art", "awakened_art", "transform", "awakened_idle"]:
		push_error("BATTLE_STUDY: unknown participant or take")
		get_tree().quit(2)
		return
	var awaken := {"kind": "awaken", "actor": actor, "move": {}}
	var starts_awake := take in ["awakened_basic", "awakened_idle"]
	if take in ["normal_art", "awakened_art", "transform"] or starts_awake:
		actor.resonance = actor.awakening_requirement()
	if starts_awake:
		scene.resolver.execute(awaken)
		scene.sprites[actor].refresh()
	scene.hud.refresh_rows()
	await get_tree().create_timer(0.18).timeout
	if take == "awakened_idle":
		print("BATTLE_STUDY: %s %s %s" % [actor.member_id, take, actor.awakening_active()])
		return
	if take == "transform":
		await scene.presentation.play_events(awaken, scene.resolver.execute(awaken))
		print("BATTLE_STUDY: %s %s" % [actor.member_id, take])
		return
	var slot := "art" if take.ends_with("_art") else "basic"
	var move: Dictionary
	for command: Dictionary in actor.command_moves():
		if command.get("slot") == slot:
			move = command
			break
	if move.is_empty():
		push_error("BATTLE_STUDY: participant has no " + slot)
		get_tree().quit(2)
		return
	var target: BattleUnit = scene.runtime.living("enemy")[0]
	var action := {"kind": "move", "actor": actor, "move": move, "target": target, "awaken": take == "awakened_art"}
	var events: Array = scene.resolver.execute(action)
	var sprite: DuelistSprite = scene.sprites[actor]
	var route := sprite.attack_state_for(move.id)
	print("BATTLE_STUDY: %s %s %s %s" % [actor.member_id, take, move.id, route])
	await scene.presentation.play_events(action, events)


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
	if args.has("entity"):
		GameState.member("kai")["entity_id"] = str(args.entity)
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
		if (every > 0 and frame_index % every == 0) or shots.has(frame_index):
			get_viewport().get_texture().get_image().save_jpg("%s/f_%05d.jpg" % [out_dir, frame_index if shots.size() > 0 else saved], 0.88)
			saved += 1
		if perf:
			_sample()
		frame_index += 1
		if args.has("study"):
			continue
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
	if perf:
		_write_perf()
	print("BATTLE_RECORDER: %d frames to %s" % [saved, out_dir])
	get_tree().quit()


func _sample() -> void:
	var rid := get_viewport().get_viewport_rid()
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	_samples.append({
		"frame_ms": frame_ms,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
		"render_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	})


func _write_perf() -> void:
	## Summaries skip the first second, while textures and shaders warm up.
	var steady := _samples.slice(mini(30, _samples.size() - 1))
	var summary := {"frames": steady.size(), "preset": GraphicsSettings.preset(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"adapter": RenderingServer.get_video_adapter_name()}
	for key in steady[0].keys():
		var values: Array = steady.map(func(sample: Dictionary) -> float: return float(sample[key]))
		values.sort()
		var total := 0.0
		for value in values: total += value
		summary[key] = {"mean": total / values.size(), "p95": values[int(values.size() * 0.95)], "max": values[-1]}
	var file := FileAccess.open(out_dir + "/perf.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "  "))
