extends SceneTree

var arena: Node3D
var player: CharacterBody3D
var foe: CharacterBody3D
var replay_result := {}
var replay_done := false

func _initialize() -> void:
	call_deferred("exercise")

func tick(count: int) -> void:
	for i in range(count):
		await physics_frame

func until(predicate: Callable, count: int = 120) -> bool:
	for i in range(count):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("TUNING_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func _on_playback_finished(summary: Dictionary) -> void:
	replay_result = summary
	replay_done = true

func exercise() -> void:
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	arena = current_scene
	player = arena.fighter
	foe = arena.opponents[0]
	var tuning: Node3D = arena.tuning
	if not expect(is_instance_valid(tuning) and not tuning.enabled and is_equal_approx(Engine.time_scale, 1.0), "tuning starts disabled at 1.0x speed"):
		return

	tuning.set_debug_enabled(true)
	await tick(3)
	if not expect(tuning.enabled and tuning.ui_root.visible and tuning.frame_label.text.contains("Style:"), "debug overlay toggles on"):
		return
	tuning.set_debug_enabled(false)
	if not expect(not tuning.enabled and not tuning.ui_root.visible, "debug overlay toggles off"):
		return

	tuning.cycle_time_scale()
	if not expect(is_equal_approx(Engine.time_scale, 0.5), "first F4 selects 0.5x"):
		return
	tuning.cycle_time_scale()
	if not expect(is_equal_approx(Engine.time_scale, 0.25), "second F4 selects 0.25x"):
		return
	tuning.cycle_time_scale()
	if not expect(is_equal_approx(Engine.time_scale, 1.0), "third F4 restores 1.0x"):
		return

	arena.override_control = true
	for guard in arena.opponents:
		guard.can_start = false
		if guard != foe:
			guard.set_physics_process(false)
		guard.maximum = 500
		guard.health = 500
	player.position = Vector3(-9.0, 0.045, 2.1)
	player.velocity = Vector3.ZERO
	player.desire = Vector3.ZERO
	foe.position = Vector3(-9.0, 0.045, 0.7)
	foe.velocity = Vector3.ZERO
	foe.momentum = Vector3.ZERO
	arena.camera_yaw = 0.0
	arena.set_lock(null)
	await tick(6)

	tuning.start_recording()
	arena.perform_action("lock")
	await tick(2)
	arena.perform_action("heavy")
	if not expect(await until(func() -> bool: return player.jump_cancel, 60), "launcher grants jump cancel during recording"):
		return
	arena.perform_action("jump")
	await tick(8)
	arena.perform_action("light")
	await tick(14)
	arena.perform_action("heavy")
	if not expect(await until(func() -> bool: return player.is_on_floor() and player.attack.is_empty(), 90), "dive lands during recording"):
		return
	await tick(4)
	arena.perform_action("style_1")
	player.desire = Vector3.RIGHT
	arena.perform_action("dash")
	await tick(4)
	arena.perform_action("light")
	await tick(30)
	arena.perform_action("cycle_lock")
	await tick(6)

	var path := "user://check_tuning_replay.json"
	var recorded: Dictionary = tuning.stop_recording(path)
	if not expect(recorded.get("frames", []).size() >= 60, "recorded frame sequence is non-trivial"):
		return
	var loaded: Dictionary = tuning.load_recording(path)
	if not expect(not loaded.is_empty() and loaded["frames"].size() == recorded["frames"].size(), "JSON save/load round-trip preserves frames"):
		return

	tuning.playback_finished.connect(_on_playback_finished)

	# Run 1: disturb state before playback to verify snapshot restore
	player.position = Vector3(6.0, 0.045, -2.0)
	player.health = 20
	player.switch_style(0)
	replay_done = false
	tuning.start_playback(loaded)
	if not expect(await until(func() -> bool: return replay_done, 300), "first replay finishes"):
		return
	var run_1 := replay_result.duplicate(true)

	# Run 2: disturb state differently before second playback
	player.position = Vector3(-13.0, 2.0, 4.0)
	player.health = 5
	player.switch_style(0)
	foe.health = 10
	replay_done = false
	tuning.start_playback(loaded)
	if not expect(await until(func() -> bool: return replay_done, 300), "second replay finishes"):
		return
	var run_2 := replay_result.duplicate(true)

	if not expect(run_1.get("hit_events", []).size() >= 3, "replay reproduces at least 3 real combat hits"):
		return
	if not expect(JSON.stringify(run_1) == JSON.stringify(run_2), "two independent replays match field-for-field\nRUN1=" + JSON.stringify(run_1) + "\nRUN2=" + JSON.stringify(run_2)):
		return

	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("TUNING_CHECK_OK: debug overlay, 0.5x/0.25x slow-mo, JSON round-trip and deterministic replay (%d frames, %d hits)" % [run_1["frames"], run_1["hit_events"].size()])
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(2)
	quit()
