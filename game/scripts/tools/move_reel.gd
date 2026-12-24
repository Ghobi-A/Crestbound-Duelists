extends Node
## Films the move preview: every move of one fighter, in one form, each into
## its own folder. For reviewing combat animation; saves nothing else.
##   godot --path game --fixed-fps 60 res://scenes/tools/move_reel.tscn -- \
##     --fighter=3 --awakened --out=/abs/dir [--only=tidewall,(awaken)] [--moves] [--every=4] [--enemy] [--low]

func _ready() -> void:
	var args := {}
	for raw in OS.get_cmdline_user_args():
		var parts := str(raw).trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	seed(4)
	var out := str(args.get("out", ""))
	var every := maxi(1, int(args.get("every", "4")))
	var only := str(args.get("only", "")).split(",", false)
	GameState.start_new_game("warrior")
	GameState.temporary_playtest = true
	var preview: Node = load("res://scenes/ui/move_preview.tscn").instantiate()
	preview.fighter = int(args.get("fighter", "2"))
	if args.has("enemy"): preview.side = "enemy"
	if args.has("low"): GraphicsSettings._preset = "low"
	add_child(preview)
	preview.fighter = int(args.get("fighter", "2"))
	preview.build()
	preview._list.visible = false
	for i in 20: await get_tree().process_frame
	preview.set_awakened(args.has("awakened"))
	var wanted: Array = preview.rows.duplicate()
	for entry: Variant in wanted:
		var key: String = str(entry.id) if entry is Dictionary else str(entry)
		if key == preview.SWITCH or (not only.is_empty() and not only.has(key)) or (args.has("moves") and entry is String):
			continue
		preview.row = preview.rows.find(entry)
		if preview.row < 0: continue
		var folder := "%s/%s" % [out, key.replace("(", "_").replace(")", "").replace(" ", "_")]
		DirAccess.make_dir_recursive_absolute(folder)
		preview.play_row()
		var n := 0
		while preview.busy and n < 600:
			await RenderingServer.frame_post_draw
			if n % every == 0:
				get_viewport().get_texture().get_image().save_jpg("%s/%04d.jpg" % [folder, n], 0.9)
			n += 1
		print("MOVE_REEL: %s %s %d frames, clip %s" % [preview.fighter_name(), key, n, preview.sprites[preview.unit]._attack_state])
		if args.has("awakened") and not preview.awakened: preview.set_awakened(true)
		for i in 10: await get_tree().process_frame
	get_tree().quit()
