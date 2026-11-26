extends SceneTree

# Benchmark comparing 3D physics interpolation vs 120 Hz physics under 144 Hz rendering:
#   Plan A: 60 Hz physics + no interpolation (baseline)
#   Plan B: 60 Hz physics + physics_interpolation = true + get_global_transform_interpolated()
#   Plan C: 120 Hz physics + no interpolation
# Also evaluates 60 Hz tuning_tools.gd deterministic replay & frame-dependent QA impact,
# plus district.gd third-person roaming smoothness under 144 Hz rendering.
# Usage:
#   Godot --headless --path . --fixed-fps 144 --script res://tools/qa/bench_interp.gd
#   Godot --path . --fixed-fps 144 --script res://tools/qa/bench_interp.gd -- --mode=B

const ORBIT_SPEED := 0.55
const START_POS := Vector3(-13.5, 0.045, 2.0)
const START_YAW := -0.45
const WARMUP_FRAMES := 72
const SAMPLE_FRAMES := 180

class OrbitUpdater extends Node:
	var arena: Node3D
	var fighter: CharacterBody3D
	var orbit_speed := ORBIT_SPEED

	func _ready() -> void:
		process_priority = -10

	func _physics_process(_delta: float) -> void:
		if is_instance_valid(fighter) and is_instance_valid(arena):
			fighter.desire = Vector3.RIGHT.rotated(Vector3.UP, arena.camera_yaw)

	func _process(delta: float) -> void:
		if is_instance_valid(arena):
			arena.camera_yaw = wrapf(arena.camera_yaw + orbit_speed * delta, -PI, PI)

class OrbitSampler extends Node:
	var fighter: CharacterBody3D
	var camera: Camera3D
	var sampling := false
	var world_samples: Array[Vector3] = []
	var screen_samples: Array[Vector2] = []
	var dt_samples: Array[float] = []

	func _ready() -> void:
		process_priority = 100

	func _process(delta: float) -> void:
		if sampling and is_instance_valid(fighter) and is_instance_valid(camera):
			var world_pos := fighter.get_global_transform_interpolated().origin
			var screen_pos := camera.unproject_position(world_pos + Vector3.UP * 1.0)
			world_samples.append(world_pos)
			screen_samples.append(screen_pos)
			dt_samples.append(delta * 1000.0)

var replay_result := {}
var replay_done := false

func _initialize() -> void:
	call_deferred("_run")

func _on_playback_finished(summary: Dictionary) -> void:
	replay_result = summary
	replay_done = true

func _parse_mode() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			return arg.trim_prefix("--mode=").to_upper()
	return "ALL"

func _parse_int_arg(prefix: String, fallback: int) -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return maxi(10, int(arg.trim_prefix(prefix)))
	return fallback

func _compute_stats(values: Array[float], zero_eps: float) -> Dictionary:
	var n := values.size()
	if n == 0:
		return {"count": 0}
	var total := 0.0
	var zero_count := 0
	var v_min := INF
	var v_max := -INF
	for v in values:
		total += v
		if v <= zero_eps:
			zero_count += 1
		v_min = minf(v_min, v)
		v_max = maxf(v_max, v)
	var mean := total / float(n)
	var sq_sum := 0.0
	for v in values:
		var d := v - mean
		sq_sum += d * d
	var stddev := sqrt(sq_sum / float(n))
	return {
		"count": n,
		"zero_count": zero_count,
		"zero_pct": snappedf(100.0 * float(zero_count) / float(n), 0.01),
		"mean": snappedf(mean, 0.00001),
		"stddev": snappedf(stddev, 0.00001),
		"cv": snappedf(stddev / mean if mean > 1e-9 else 0.0, 0.0001),
		"min": snappedf(v_min, 0.00001),
		"max": snappedf(v_max, 0.00001),
		"range": snappedf(v_max - v_min, 0.00001),
	}

func _measure_plan(plan: String, physics_hz: int, use_interp: bool, warmup: int, samples: int) -> Dictionary:
	physics_interpolation = use_interp
	Engine.physics_ticks_per_second = physics_hz
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	var arena: Node3D = current_scene
	var fighter: CharacterBody3D = arena.fighter
	var camera: Camera3D = arena.camera
	arena.override_control = true
	arena.use_interpolated_camera = use_interp
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if use_interp else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	for guard in arena.opponents:
		guard.set_physics_process(false)
	fighter.position = START_POS
	fighter.velocity = Vector3.ZERO
	fighter.desire = Vector3.RIGHT.rotated(Vector3.UP, START_YAW)
	fighter.reset_physics_interpolation()
	arena.camera_yaw = START_YAW
	arena.camera_pitch = 0.37
	camera.initialized = false
	arena.update_camera(1.0, true)

	var updater := OrbitUpdater.new()
	updater.arena = arena
	updater.fighter = fighter
	arena.add_child(updater)

	var sampler := OrbitSampler.new()
	sampler.fighter = fighter
	sampler.camera = camera
	arena.add_child(sampler)

	# Run arena._process AFTER updater (-10) and BEFORE sampler (100).
	arena.process_priority = 0

	for i in range(warmup):
		await process_frame

	sampler.sampling = true
	var start_usec := Time.get_ticks_usec()
	var min_sweep := 1.0
	for i in range(samples):
		await process_frame
		min_sweep = minf(min_sweep, camera.sweep_result)
	var elapsed_ms := float(Time.get_ticks_usec() - start_usec) / 1000.0
	sampler.sampling = false

	var world_deltas: Array[float] = []
	var screen_deltas: Array[float] = []
	var screen_jitter: Array[float] = []
	for i in range(1, sampler.world_samples.size()):
		world_deltas.append(sampler.world_samples[i].distance_to(sampler.world_samples[i - 1]))
		screen_deltas.append(sampler.screen_samples[i].distance_to(sampler.screen_samples[i - 1]))
		if i >= 2:
			var v_cur := sampler.screen_samples[i] - sampler.screen_samples[i - 1]
			var v_prev := sampler.screen_samples[i - 1] - sampler.screen_samples[i - 2]
			screen_jitter.append(v_cur.distance_to(v_prev))

	var result := {
		"plan": plan,
		"physics_hz": physics_hz,
		"physics_interpolation": use_interp,
		"min_sweep": snappedf(min_sweep, 0.001),
		"elapsed_ms": snappedf(elapsed_ms, 0.1),
		"render_dt_ms": _compute_stats(sampler.dt_samples, 0.0),
		"world_delta_m": _compute_stats(world_deltas, 1e-6),
		"screen_delta_px": _compute_stats(screen_deltas, 1e-3),
		"screen_jitter_2nd_diff_px": _compute_stats(screen_jitter, 1e-3),
	}
	updater.queue_free()
	sampler.queue_free()
	return result

func _record_60hz_reference() -> Dictionary:
	physics_interpolation = false
	Engine.physics_ticks_per_second = 60
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	var arena: Node3D = current_scene
	var fighter: CharacterBody3D = arena.fighter
	var foe: CharacterBody3D = arena.opponents[0]
	var tuning: Node3D = arena.tuning
	arena.override_control = true
	for guard in arena.opponents:
		guard.can_start = false
		if guard != foe:
			guard.set_physics_process(false)
		guard.maximum = 500
		guard.health = 500
	fighter.position = Vector3(-9.0, 0.045, 2.1)
	fighter.velocity = Vector3.ZERO
	fighter.desire = Vector3.ZERO
	foe.position = Vector3(-9.0, 0.045, 0.7)
	foe.velocity = Vector3.ZERO
	foe.momentum = Vector3.ZERO
	arena.camera_yaw = 0.0
	arena.set_lock(null)
	for i in range(6):
		await physics_frame

	tuning.start_recording()
	arena.perform_action("lock")
	for i in range(2):
		await physics_frame
	arena.perform_action("heavy")
	for i in range(60):
		if fighter.jump_cancel:
			break
		await physics_frame
	arena.perform_action("jump")
	for i in range(8):
		await physics_frame
	arena.perform_action("light")
	for i in range(14):
		await physics_frame
	arena.perform_action("heavy")
	for i in range(90):
		if fighter.is_on_floor() and fighter.attack.is_empty():
			break
		await physics_frame
	for i in range(4):
		await physics_frame
	arena.perform_action("style_1")
	fighter.desire = Vector3.RIGHT
	arena.perform_action("dash")
	for i in range(4):
		await physics_frame
	arena.perform_action("light")
	for i in range(30):
		await physics_frame

	var recording: Dictionary = tuning.stop_recording("")
	return recording

func _run_replay_under(recording: Dictionary, physics_hz: int, use_interp: bool) -> Dictionary:
	physics_interpolation = use_interp
	Engine.physics_ticks_per_second = physics_hz
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	var arena: Node3D = current_scene
	arena.override_control = true
	arena.use_interpolated_camera = use_interp
	arena.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if use_interp else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	var tuning: Node3D = arena.tuning
	tuning.playback_finished.connect(_on_playback_finished)
	replay_done = false
	var start_frames := Engine.get_process_frames()
	tuning.start_playback(recording)
	while not replay_done:
		await physics_frame
	var render_frames := Engine.get_process_frames() - start_frames
	return {
		"summary": replay_result.duplicate(true),
		"render_frames": render_frames,
	}

func _check_tick_dependency_120hz() -> Dictionary:
	physics_interpolation = false
	Engine.physics_ticks_per_second = 120
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	var arena: Node3D = current_scene
	arena.override_control = true
	for guard in arena.opponents:
		guard.set_physics_process(false)
	var player: CharacterBody3D = arena.fighter
	var heavy: CharacterBody3D = arena.opponents[1]
	player.position = Vector3(-10.6, 0.04, -2.2)
	heavy.position = Vector3(-9.35, 0.04, -2.2)
	heavy.heading = Vector3.LEFT
	for i in range(6):
		await physics_frame
	arena.enemy_strike(heavy, 14)
	for i in range(15):
		await physics_frame
	player.desire = Vector3.LEFT
	var dash_ok: bool = player.request_dash()
	for i in range(18):
		await physics_frame
	var evading_after_18_ticks: bool = player.is_evading()
	var invuln_after_18_ticks: float = player.invulnerable
	for i in range(12):
		await physics_frame
	var invuln_after_30_ticks: float = player.invulnerable
	return {
		"check_feel_dash_ok_after_15_ticks_at_120hz": dash_ok,
		"check_feel_18_tick_still_evading_at_120hz": evading_after_18_ticks,
		"invuln_after_18_ticks": snappedf(invuln_after_18_ticks, 0.001),
		"check_feel_30_tick_invuln_at_120hz": snappedf(invuln_after_30_ticks, 0.001),
		"check_feel_breaks_at_120hz": (not dash_ok) or evading_after_18_ticks or invuln_after_30_ticks > 0.0,
	}

func _measure_district_roaming(warmup: int, samples: int) -> Dictionary:
	physics_interpolation = true
	Engine.physics_ticks_per_second = 60
	change_scene_to_file("res://district.tscn")
	await scene_changed
	var district: Node3D = current_scene
	district.motion = Vector3.FORWARD
	district.puppet.position = Vector3(5.58, 0.0, 3.3)
	district.pivot.position = district.puppet.position + Vector3(0.0, 1.07, 0.0)
	district.puppet.reset_physics_interpolation()
	district.pivot.reset_physics_interpolation()
	for i in range(warmup):
		await process_frame
	var world_samples: Array[Vector3] = []
	var screen_samples: Array[Vector2] = []
	for i in range(samples):
		await process_frame
		district.yaw = wrapf(district.yaw + 0.005, -PI, PI)
		var wp: Vector3 = district.puppet.get_global_transform_interpolated().origin
		var sp: Vector2 = district.camera.unproject_position(wp + Vector3.UP * 1.0)
		world_samples.append(wp)
		screen_samples.append(sp)
	district.motion = Vector3.ZERO
	var world_deltas: Array[float] = []
	var screen_deltas: Array[float] = []
	for i in range(1, world_samples.size()):
		world_deltas.append(world_samples[i].distance_to(world_samples[i - 1]))
		screen_deltas.append(screen_samples[i].distance_to(screen_samples[i - 1]))
	return {
		"physics_interpolation_mode": district.physics_interpolation_mode,
		"world_delta_m": _compute_stats(world_deltas, 1e-6),
		"screen_delta_px": _compute_stats(screen_deltas, 1e-3),
	}

func _run() -> void:
	var mode := _parse_mode()
	var warmup := _parse_int_arg("--warmup=", WARMUP_FRAMES)
	var samples := _parse_int_arg("--frames=", SAMPLE_FRAMES)
	var prev_interp := physics_interpolation
	var prev_hz := Engine.physics_ticks_per_second
	var output := {
		"cmdline_user_args": OS.get_cmdline_user_args(),
		"display": DisplayServer.get_name(),
		"warmup_frames": warmup,
		"sample_frames": samples,
	}

	if mode == "ALL" or mode == "A":
		output["plan_A"] = await _measure_plan("A_60hz_no_interp", 60, false, warmup, samples)
	if mode == "ALL" or mode == "B":
		output["plan_B"] = await _measure_plan("B_60hz_interp", 60, true, warmup, samples)
	if mode == "ALL" or mode == "C":
		output["plan_C"] = await _measure_plan("C_120hz_no_interp", 120, false, warmup, samples)

	if mode == "ALL":
		var rec := await _record_60hz_reference()
		var rep_a := await _run_replay_under(rec, 60, false)
		var rep_b := await _run_replay_under(rec, 60, true)
		var rep_c := await _run_replay_under(rec, 120, false)
		var ref_json := JSON.stringify(rep_a["summary"])
		output["replay_60hz_check"] = {
			"recorded_ticks": rec.get("frames", []).size(),
			"plan_A_render_frames": rep_a["render_frames"],
			"plan_B_matches_A": JSON.stringify(rep_b["summary"]) == ref_json,
			"plan_B_render_frames": rep_b["render_frames"],
			"plan_C_matches_A": JSON.stringify(rep_c["summary"]) == ref_json,
			"plan_C_render_frames": rep_c["render_frames"],
			"plan_A_summary": rep_a["summary"],
			"plan_B_summary": rep_b["summary"],
			"plan_C_summary": rep_c["summary"],
			"plan_C_check_feel_tick_test": await _check_tick_dependency_120hz(),
		}
		output["district_roaming_plan_B"] = await _measure_district_roaming(warmup, samples)

	physics_interpolation = prev_interp
	Engine.physics_ticks_per_second = prev_hz
	print("INTERP_BENCHMARK " + JSON.stringify(output))
	quit()
