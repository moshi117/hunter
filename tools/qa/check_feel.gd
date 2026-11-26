extends SceneTree

const Moves = preload("res://act/moves.gd")
var arena: Node3D
var player: CharacterBody3D
var target: CharacterBody3D

func _initialize() -> void:
	call_deferred("exercise")

func tick(count: int) -> void:
	for i in range(count):
		await physics_frame

func until(predicate: Callable, count: int = 72) -> bool:
	for i in range(count):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("FEEL_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func press(action_name: String) -> void:
	if not expect(InputMap.has_action(action_name), "InputMap registers " + action_name):
		return
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	arena._unhandled_input(event)

func exercise() -> void:
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	arena = current_scene
	player = arena.fighter
	target = arena.opponents[0]
	arena.override_control = true
	for guard in arena.opponents:
		guard.set_physics_process(false)
	var camera: Camera3D = arena.camera
	player.position = Vector3(-13.0, 0.03, -4.46)
	arena.camera_yaw = PI
	await tick(12)
	var clipped: float = camera.boom_length
	if not expect(camera.sweep_result < 0.5 and clipped < 2.25 and camera.fov > 70.0, "camera sweeps against crate and opens the lens"):
		return
	arena.camera_yaw = 0.0
	await tick(2)
	if not expect(camera.boom_length < 3.7, "camera extends gradually after clearance"):
		return
	await tick(45)
	if not expect(camera.boom_length > 4.8 and is_equal_approx(camera.fov, 64.0), "camera recovers normal distance and composition"):
		return
	player.position = Vector3(-9.0, 0.04, 2.4)
	player.velocity = Vector3.ZERO
	target.position = Vector3(-8.64, 0.04, 2.4)
	arena.set_lock(target)
	await tick(6)
	var bearing: float = arena.camera_yaw
	target.position = Vector3(-9.36, 0.04, 2.4)
	await tick(8)
	if not expect(arena.lock_distance_hold and absf(wrapf(arena.camera_yaw - bearing, -PI, PI)) < 0.05, "target passing through close range keeps bearing"):
		return
	var old := target
	press("cycle_lock")
	if not expect(is_instance_valid(arena.locked) and arena.locked != old and not old.lock_indicator.visible and arena.locked.lock_indicator.visible, "Tab/cycle_lock changes lock and indicator"):
		return
	press("lock_on")
	if not expect(not is_instance_valid(arena.locked), "Q/lock_on releases lock"):
		return
	target.position = Vector3(-9.0, 0.04, 1.05)
	arena.opponents[1].position = Vector3(-9.0, 0.04, 3.0)
	arena.opponents[2].position = Vector3(-10.6, 0.04, -2.0)
	arena.camera_yaw = 0.0
	await tick(38)
	press("lock_on")
	if not expect(arena.locked == target, "Q/lock_on prioritizes target inside the camera view"):
		return
	press("style_staff")
	press("attack_light")
	if not expect(await until(func() -> bool: return not player.attack.is_empty() and not player.resolved), "staff light starts up"):
		return
	press("attack_heavy")
	if not expect(player.attack_buffer > 0.26, "early heavy persists through slow staff animation"):
		return
	if not expect(await until(func() -> bool: return player.figure.current == "StaffLift"), "early heavy selects the staff light-to-heavy branch"):
		return
	if not expect(await until(func() -> bool: return player.jump_cancel), "branch hit opens a pursuit window"):
		return
	await tick(3)
	if not expect(arena.hud.follow_label.text.contains("空格"), "HUD shows jump pursuit when available"):
		return
	await tick(44)
	if not expect(not player.jump_cancel and not arena.hud.follow_label.text.contains("追击"), "pursuit expires and HUD closes stale cue"):
		return
	if not await check_contact():
		return
	if not await check_interpolation():
		return
	print("FEEL_CHECK_OK: obstruction retreat, eased return, close hold, manual and visible lock, early heavy, pursuit hint expiry, aligned warning edge, terrain blocks, separate protection timers, physics interpolation and teleport reset")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	quit()

func check_contact() -> bool:
	var heavy: CharacterBody3D = arena.opponents[1]
	for guard in [target, heavy]:
		guard.heading = Vector3.FORWARD
		var boundary := acos(float(guard.pattern["arc"]))
		var distance: float = guard.range_of_attack() - 0.08
		var inside: Vector3 = guard.global_position + guard.heading.rotated(Vector3.UP, boundary - 0.035) * distance
		var outside: Vector3 = guard.global_position + guard.heading.rotated(Vector3.UP, boundary + 0.035) * distance
		if not expect(guard.warns_at(inside) and not guard.warns_at(outside), "each warning sector uses its attack angle"):
			return false
	player.position = Vector3(-14.17, 0.04, -6.3)
	player.velocity = Vector3.ZERO
	player.desire = Vector3.ZERO
	heavy.position = Vector3(-12.01, 0.04, -6.3)
	heavy.heading = Vector3.LEFT
	arena.set_lock(heavy)
	await tick(7)
	var hp: int = player.health
	var enemy_hp: int = heavy.health
	arena.resolve_swing(Moves.SPECIAL[1]["heavy"], Vector3.RIGHT)
	if not expect(heavy.health == enemy_hp and arena.hud.flash_label.text == "障碍挡住了攻击", "crate intercepts the player's staff"):
		return false
	arena.enemy_strike(heavy, 14)
	if not expect(player.health == hp, "crate intercepts the foe inside a valid warning sector"):
		return false
	player.position = Vector3(-10.6, 0.04, -2.2)
	heavy.position = Vector3(-9.35, 0.04, -2.2)
	await tick(6)
	arena.enemy_strike(heavy, 14)
	arena.enemy_strike(heavy, 14)
	if not expect(player.health == hp - 14 and arena.hud.flash_label.text != "闪避成功", "damage protection is not reported as a dodge"):
		return false
	await tick(15)
	var remaining: float = player.invulnerable
	player.desire = Vector3.LEFT
	if not expect(player.request_dash() and player.invulnerable == remaining and player.is_evading(), "dodge preserves existing damage protection duration"):
		return false
	player.position = Vector3(-10.6, 0.04, -2.2)
	arena.enemy_strike(heavy, 14)
	if not expect(player.health == hp - 14 and arena.hud.flash_label.text == "闪避成功", "actual dodge raises the dodge cue"):
		return false
	await tick(18)
	if not expect(not player.is_evading() and player.invulnerable > 0.0, "dodge expires while remaining damage protection stays active"):
		return false
	await tick(12)
	return expect(not player.is_evading() and player.invulnerable <= 0.0, "the second protection expires independently")

func check_interpolation() -> bool:
	var prev_hz := Engine.physics_ticks_per_second
	if not expect(ProjectSettings.get_setting("physics/common/physics_interpolation") == true and physics_interpolation, "physics_interpolation is enabled in project settings and SceneTree"):
		return false
	if not expect(player.is_physics_interpolated_and_enabled() and arena.camera.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "fighter is physics-interpolated while ChaseCamera updates in _process without physics lag"):
		return false

	# Sub-tick interpolation check: 20 Hz physics under >=60 Hz rendering yields >=3 render frames per physics tick.
	Engine.physics_ticks_per_second = 20
	arena.set_lock(null)
	arena.camera_yaw = 0.0
	player.position = Vector3(-13.0, 0.045, 2.0)
	player.velocity = Vector3.ZERO
	player.desire = Vector3.RIGHT
	player.reset_physics_interpolation()
	arena.camera.initialized = false
	arena.update_camera(1.0, true)
	await tick(2)
	await process_frame

	var raw_stalls := 0
	var interp_advances := 0
	var cam_advances := 0
	var cam: Camera3D = arena.camera
	var prev_raw_x: float = player.global_position.x
	var prev_interp_x: float = player.get_global_transform_interpolated().origin.x
	var prev_cam_x: float = cam.global_position.x
	for i in range(11):
		await process_frame
		var raw_x: float = player.global_position.x
		var interp_x: float = player.get_global_transform_interpolated().origin.x
		var cam_x: float = cam.global_position.x
		if absf(raw_x - prev_raw_x) < 1e-6:
			raw_stalls += 1
		if interp_x > prev_interp_x + 1e-5:
			interp_advances += 1
		if cam_x > prev_cam_x + 1e-5:
			cam_advances += 1
		prev_raw_x = raw_x
		prev_interp_x = interp_x
		prev_cam_x = cam_x

	if not expect(raw_stalls >= 4 and interp_advances == 11 and cam_advances == 11, "interpolated origin and camera advance continuously across non-physics render frames (raw_stalls=%d interp=%d cam=%d)" % [raw_stalls, interp_advances, cam_advances]):
		Engine.physics_ticks_per_second = prev_hz
		return false

	# Platform fall recover_platform() reset check: ensure zero old-coordinate interpolation smear.
	player.desire = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.position = Vector3(0.0, -3.5, 0.0)
	await process_frame
	var spawn := Vector3(-8.45, 0.045, 4.7)
	for i in range(4):
		await process_frame
		var interp_pos := player.get_global_transform_interpolated().origin
		var raw_pos := player.global_position
		if not expect(raw_pos.distance_to(spawn) < 0.08 and interp_pos.distance_to(spawn) < 0.08, "recover_platform resets physics interpolation with no old coordinate residue (frame=%d raw=%s interp=%s)" % [i, raw_pos, interp_pos]):
			Engine.physics_ticks_per_second = prev_hz
			return false
		if not expect(arena.camera.reference_point.distance_to(spawn + Vector3.UP * 1.25) < 0.25, "camera snaps cleanly to recovered platform position"):
			Engine.physics_ticks_per_second = prev_hz
			return false

	Engine.physics_ticks_per_second = prev_hz
	return true
