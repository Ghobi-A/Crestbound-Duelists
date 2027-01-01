extends Node
## Frame-cost probe (QA tool): loads each map and a set of battles in the
## real renderer and prints one JSON line per scene: load time, CPU and GPU
## frame cost (median and 99th percentile), draw calls, nodes and memory.
##
## godot --path game --resolution 1280x720 res://scenes/tools/perf_probe.tscn -- [frames=240] [leak=1] [view=hd2d] [preset=high]
##
## leak=1 instead walks in and out of maps and battles repeatedly and prints
## object, node, resource and memory counts per lap: they must level off.

const BATTLES := ["greymere_spar_danfor", "greymaw_den", "court_gallery_pair", "court_sealed_choir", "the_rejected"]
var frames := 240
var leak := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("frames="): frames = int(argument.get_slice("=", 1))
		if argument == "leak=1": leak = true
		if argument.begins_with("view="): GraphicsSettings._view = argument.get_slice("=", 1)       # this run only
		if argument.begins_with("preset="): GraphicsSettings._preset = argument.get_slice("=", 1)
	get_tree().current_scene = null
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	GameState.start_story()
	GameState.stabilise_class("warrior")
	GameState.temporary_playtest = false
	GameState.mode = "quick"   # never writes the save
	await get_tree().process_frame
	if leak:
		await _laps()
	else:
		for id in _location_ids():
			GameState.location_id = id
			GameState.flags["seen_probe"] = true
			await _measure(str(id), str(WorldCatalog.location(id).scene))
		GameState.set_flag("battle_onboarding_seen")
		for id in BATTLES:
			GameState.pending_encounter = id
			await _measure("battle:" + id, "res://scenes/battle/party_battle.tscn")
	get_tree().quit()


func _location_ids() -> Array:
	var json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/locations.json"))
	return json.locations.keys()


func _open(path: String) -> float:
	var began := Time.get_ticks_usec()
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return (Time.get_ticks_usec() - began) / 1000.0


func _measure(label: String, path: String) -> void:
	var load_ms: float = await _open(path)
	for i in 40:
		await get_tree().process_frame
	var viewport := get_viewport().get_viewport_rid()
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var wall: Array[float] = []
	var script: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		wall.append((now - last) / 1000.0)
		last = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu())
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		script.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	print("PERF " + JSON.stringify({"scene": label, "load_ms": snappedf(load_ms, 0.1),
		"frame_ms": _stats(wall), "script_ms": _stats(script), "render_cpu_ms": _stats(cpu), "gpu_ms": _stats(gpu),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"texture_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"memory_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)}))


func _stats(values: Array[float]) -> Array:
	values.sort()
	return [snappedf(values[values.size() / 2], 0.01), snappedf(values[int(values.size() * 0.99)], 0.01)]


func _laps() -> void:
	GameState.set_flag("battle_onboarding_seen")
	for lap in 8:
		for id in ["greymere", "inn", "route_01", "court_chamber"]:
			GameState.location_id = id
			await _open(str(WorldCatalog.location(id).scene))
			for i in 20: await get_tree().process_frame
		GameState.pending_encounter = "court_sealed_choir"
		await _open("res://scenes/battle/party_battle.tscn")
		for i in 20: await get_tree().process_frame
		await _open("res://scenes/boot/boot.tscn")
		for i in 20: await get_tree().process_frame
		print("LEAK " + JSON.stringify({"lap": lap, "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
			"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
			"memory_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
			"texture_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1)}))
	# Nodes nobody owns any more: name them, so a leak has an address.
	print_orphan_nodes()
