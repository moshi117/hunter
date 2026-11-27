extends SceneTree

var target_scene := "all"
var weather_id := "clear"
var duration_sec := 60.0
var min_fps := 120.0
var max_p99 := 8.33
var enforce_1440p := true

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bench-scene="):
			target_scene = arg.trim_prefix("--bench-scene=")
		elif arg.begins_with("--bench-weather="):
			weather_id = arg.trim_prefix("--bench-weather=")
		elif arg.begins_with("--bench-duration="):
			duration_sec = maxf(2.0, float(arg.trim_prefix("--bench-duration=")))
		elif arg.begins_with("--min-fps="):
			min_fps = float(arg.trim_prefix("--min-fps="))
		elif arg.begins_with("--max-p99="):
			max_p99 = float(arg.trim_prefix("--max-p99="))
		elif arg == "--no-enforce-1440p":
			enforce_1440p = false
	call_deferred("_run")

func _summarize(scene_name: String, frames: Array[float], elapsed_us: int, res: Vector2i) -> Dictionary:
	var sorted := frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var p95_idx := clampi(ceili(n * 0.95) - 1, 0, maxi(0, n - 1))
	var p99_idx := clampi(ceili(n * 0.99) - 1, 0, maxi(0, n - 1))
	var fps := snappedf(float(n) * 1000000.0 / maxf(1.0, float(elapsed_us)), 0.01)
	return {
		"scene": scene_name,
		"gpu": RenderingServer.get_video_adapter_name(),
		"width": res.x,
		"height": res.y,
		"duration_sec": snappedf(float(elapsed_us) / 1000000.0, 0.01),
		"frames": n,
		"fps": fps,
		"p95_ms": snappedf(sorted[p95_idx], 0.001) if n > 0 else 0.0,
		"p99_ms": snappedf(sorted[p99_idx], 0.001) if n > 0 else 0.0,
		"max_ms": snappedf(sorted[n - 1], 0.001) if n > 0 else 0.0,
	}

func _prepare_window() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

func _bench_district() -> Dictionary:
	change_scene_to_file("res://district.tscn")
	await scene_changed
	_prepare_window()
	var dist := current_scene
	dist.hub.set_weather(weather_id, false)
	await create_timer(1.2).timeout
	dist.override_control = true
	dist.puppet.position = Vector3(5.5, 0.0, 2.0)
	dist.puppet.reset_physics_interpolation()
	await RenderingServer.frame_post_draw
	var res := root.get_texture().get_image().get_size()

	var frames: Array[float] = []
	var start := Time.get_ticks_usec()
	var prev := start
	var limit_us := int(duration_sec * 1000000.0)
	var outer := false
	while prev - start < limit_us:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - prev) / 1000.0)
		prev = now
		var t := (now - start) / 1000000.0
		if not outer and now - start >= limit_us / 2:
			dist.puppet.recover_platform(Vector3(122.5, 0.05, 59.0))
			outer = true
		dist.puppet.desire = Vector3(sin(t * 0.7) * 0.4, 0.0, -cos(t * 0.45))
		dist.yaw = sin(t * 0.35) * 0.45
	dist.puppet.desire = Vector3.ZERO
	return _summarize("district", frames, prev - start, res)

func _bench_open_district(scene_path: String, label_name: String) -> Dictionary:
	change_scene_to_file(scene_path)
	await scene_changed
	_prepare_window()
	var dist := current_scene
	dist.hub.set_weather(weather_id, false)
	dist.override_control = true
	if label_name == "district03":
		dist.hub.street_events.rng.seed = 303
		dist.hub.street_events.seconds_until_event = 0.0
	elif label_name == "district18":
		dist.puppet.recover_platform(Vector3(13.0, 3.66, 23.0))
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var res := root.get_texture().get_image().get_size()

	var frames: Array[float] = []
	var start := Time.get_ticks_usec()
	var prev := start
	var limit_us := int(duration_sec * 1000000.0)
	var outer := false
	var viewpoint: Vector3 = {
		"district15": Vector3(28.0, 2.70, 96.0),
		"district11": Vector3(-65.0, 2.77, -103.0),
		"district03": Vector3(-94.0, 1.09, -1.0),
		"district18": Vector3(-6.0, 7.60, -41.5),
	}[label_name]
	while prev - start < limit_us:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - prev) / 1000.0)
		prev = now
		var t := (now - start) / 1000000.0
		if not outer and now - start >= limit_us / 2:
			dist.puppet.recover_platform(viewpoint)
			outer = true
		dist.puppet.desire = Vector3(sin(t * 0.65) * 0.5, 0.0, -cos(t * 0.45))
		dist.yaw = sin(t * 0.35) * 0.55
	dist.puppet.desire = Vector3.ZERO
	return _summarize(label_name, frames, prev - start, res)

func _bench_cafe() -> Dictionary:
	var gs: Node = root.get_node("GameSession")
	gs.start_new_chapter(false)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	_prepare_window()
	await process_frame
	var game := current_scene
	game.go_scene("cafe")
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var res := root.get_texture().get_image().get_size()

	var frames: Array[float] = []
	var start := Time.get_ticks_usec()
	var prev := start
	var limit_us := int(duration_sec * 1000000.0)
	while prev - start < limit_us:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - prev) / 1000.0)
		prev = now
		var t := (now - start) / 1000000.0
		game.movement_target = Vector2(360.0 + sin(t * 0.8) * 140.0, 390.0 + cos(t * 0.6) * 45.0)
	return _summarize("cafe", frames, prev - start, res)

func _bench_warehouse_elite() -> Dictionary:
	var gs: Node = root.get_node("GameSession")
	gs.start_new_chapter(false)
	gs.mission = false
	gs.cleared_encounters.assign(["warehouse_a_yard", "warehouse_b_aisle", "warehouse_c_bridge"])
	gs.pending_warehouse_zone = "warehouse_d_elite"
	change_scene_to_file("res://act/warehouse_mission.tscn")
	await scene_changed
	_prepare_window()
	await process_frame
	var wh := current_scene
	wh.override_control = true
	wh.trigger_zone(3)
	wh.fighter.recover_platform(Vector3(34.5, 0.045, 0.0))
	wh.set_lock(wh.closest())
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var res := root.get_texture().get_image().get_size()

	var frames: Array[float] = []
	var start := Time.get_ticks_usec()
	var prev := start
	var last_act := start
	var iterations := 0
	var limit_us := int(duration_sec * 1000000.0)
	while prev - start < limit_us:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - prev) / 1000.0)
		prev = now
		var t := (now - start) / 1000000.0
		wh.fighter.health = wh.fighter.MAX_HEALTH
		wh.fighter.desire = Vector3(cos(t * 1.4) * 0.6, 0.0, sin(t * 1.1) * 0.6)
		if now - last_act > 360000:
			iterations += 1
			if not wh.combat_active or wh.active_count() == 0:
				wh.cleared_zones[3] = false
				wh.trigger_zone(3)
			if not is_instance_valid(wh.locked):
				wh.set_lock(wh.closest())
			if iterations % 10 == 0:
				wh.fighter.switch_style((wh.fighter.style + 1) % 2)
			wh.fighter.request_attack(iterations % 4 == 0)
			last_act = now
	wh.fighter.desire = Vector3.ZERO
	return _summarize("warehouse_elite", frames, prev - start, res)

func _run() -> void:
	var list: Array[String] = []
	if target_scene == "all":
		list = ["district", "district15", "district11", "district03", "district18", "cafe", "warehouse_elite"]
	else:
		list = [target_scene]

	var all_ok := true
	for s in list:
		var result: Dictionary = {}
		match s:
			"district":
				result = await _bench_district()
			"district15":
				result = await _bench_open_district("res://world/district_15.tscn", "district15")
			"district11":
				result = await _bench_open_district("res://world/district_11.tscn", "district11")
			"district03":
				result = await _bench_open_district("res://world/district_03.tscn", "district03")
			"district18":
				result = await _bench_open_district("res://world/district_18.tscn", "district18")
			"cafe":
				result = await _bench_cafe()
			"warehouse_elite":
				result = await _bench_warehouse_elite()
			_:
				printerr("SCENE_BENCHMARK_FAILED: unknown scene " + s)
				quit(1)
				return
		print("SCENE_BENCHMARK " + JSON.stringify(result))
		var size_ok := (not enforce_1440p) or (int(result["width"]) == 2560 and int(result["height"]) == 1440)
		var perf_ok := float(result["fps"]) >= min_fps and float(result["p99_ms"]) <= max_p99
		if not (size_ok and perf_ok):
			all_ok = false
			printerr("SCENE_BENCHMARK_FAILED: %s (%dx%d avg %.2f fps P99 %.3f ms)" % [
				s, int(result["width"]), int(result["height"]), float(result["fps"]), float(result["p99_ms"])
			])
	if all_ok:
		print("SCENE_BENCHMARK_OK")
		quit(0)
	else:
		quit(1)
