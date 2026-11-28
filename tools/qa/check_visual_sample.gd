extends "res://tools/qa/check_city_life.gd"

const GUEST := "aihara"
const CAFE_STAND := Vector3(0, 0, 0.75)
const STREET_START := Vector3(7.25, 0, -14.80)
const STREET_CROSSING := Vector3(-7.9, 0, -5.12)
const CAFE_APPROACH := Vector3(-9.42, 0, -2.85)
const RUN_PROBE_SPEED := 5.5
var preview_camera: Camera3D
var video := false
var save_path := "user://__visual_sample_%d.json" % OS.get_process_id()

func _run() -> void:
	video = "--visual-route" in OS.get_cmdline_user_args()
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}}, "visual_preview", "Visual sample")
	session.city_calendar.restore({"day": 6, "minute": 842})
	session.open_world_time_slot = "day"
	session.appointments = {"bookings": {GUEST: {"day": 6, "minute": 840}}, "memories": {}}
	session.pending_open_world_pos = STREET_START + Vector3.UP * 0.075
	session.open_district(7)
	await scene_changed
	await frames(22)
	if not expect(current_scene.puppet.is_on_floor(), "sample spawns on the real station sidewalk"):
		return
	if not video:
		await _shoot_exterior()
		if not await _check_foliage_weather():
			return
	if not await _walk_route():
		return
	if not video:
		await _shoot_interior()
	if not await _open_cafe_conversation():
		return
	session.save_manager.delete_save(save_path)
	print("VISUAL_SAMPLE_OK")
	quit(0)

func _shoot_exterior() -> void:
	var pawn: CharacterBody3D = current_scene.puppet
	pawn.aim = Vector3.BACK
	current_scene.hub.set_weather("clear", false)
	await frames(20)
	var p := pawn.global_position
	await _capture_camera("street-day", p + Vector3(1.40, 2.35, 3.40), p + Vector3(-2.20, 1.20, 12.0), 60.0)
	await _capture_camera("futsuka-station", Vector3(7.40, 2.20, -13.2), Vector3(6.45, 1.68, -19.41), 63.0)
	await _capture_street_portrait("kuse-day", p)
	await _capture_street_portrait("face-day", p, Vector3(0.13, 1.66, 0.65), 34.0)
	var clock: Dictionary = session.city_calendar.snapshot()
	session.city_calendar.preview_slot("night")
	session.open_world_time_slot = "night"
	current_scene.hub.set_time_of_day("night", false, false)
	await frames(26)
	await _capture_street_portrait("kuse-night", p)
	await _capture_street_portrait("face-night", p, Vector3(0.13, 1.66, 0.65), 34.0)
	session.city_calendar.restore(clock)
	session.open_world_time_slot = "day"
	current_scene.hub.set_time_of_day("day", false, false)
	current_scene.camera.make_current()

func _check_foliage_weather() -> bool:
	if "--render-baseline" in OS.get_cmdline_user_args():
		return true
	var leaves := get_first_node_in_group("district_weather_foliage") as MeshInstance3D
	if not expect(leaves != null, "the sample registers the refined foliage"):
		return false
	var shade := leaves.material_override as ShaderMaterial
	var hub: Node = current_scene.hub
	hub.set_weather("rain", false)
	if not await until(func() -> bool: return is_equal_approx(float(shade.get_shader_parameter(&"wetness")), 1.0), 100):
		return expect(false, "rain weather reaches the foliage material")
	await _capture_camera("street-tree-rain", Vector3(7.05, 2.60, -15.10), Vector3(3.15, 3.0, -9.5), 57.0)
	hub.set_weather("clear", false)
	current_scene.camera.make_current()
	return expect(await until(func() -> bool: return is_zero_approx(float(shade.get_shader_parameter(&"wetness"))), 100),
		"foliage returns to the dry profile")

func _capture_street_portrait(name: String, p: Vector3,
		offset: Vector3 = Vector3(0.70, 1.66, 1.63), fov: float = 38.0) -> void:
	var eye := p + offset
	var subject := p + Vector3(0.0, 1.61 if fov < 38.0 else 1.51, 0.03)
	var crowd: Node = current_scene.hub.street_population
	# 复用实景对话的退让逻辑，以免夜间换班路人遮住特写。
	crowd.dialogue_focus = subject
	crowd.dialogue_camera = eye
	await frames(12)
	await _capture_camera(name, eye, subject, fov)
	crowd.dialogue_camera = Vector3.INF
	crowd.dialogue_focus = Vector3.INF

func _walk_route() -> bool:
	current_scene.camera.make_current()
	await frames(20)
	for point: Vector3 in [Vector3(7.20, 0, -11.0), Vector3(6.50, 0, -6.60), Vector3(2.2, 0, -6.60)]:
		if not await walk_to(point, 0.78):
			return false
	if not await _run_across_street():
		return false
	if not await walk_to(CAFE_APPROACH, 0.78):
		return false
	await frames(8)
	if not video:
		await _capture_camera("cafe-exterior", Vector3(-6.5, 2.0, -5.5), Vector3(-11.45, 1.95, -2.85), 50.0)
		await _capture_camera("cafe-block", Vector3(1.50, 3.18, -9.8), Vector3(-11.45, 4.2, -2.85), 55.0)
		current_scene.camera.make_current()
	press_interact()
	if not await until(func() -> bool: return current_scene != null and current_scene.scene_file_path == session.CAFE_INTERIOR, 120):
		return expect(false, "the sample must use the café's real entrance")
	await frames(30)
	return expect(current_scene.puppet.is_on_floor(), "entered the café through the live portal")

func _run_across_street() -> bool:
	var pawn: CharacterBody3D = current_scene.puppet
	var observed := {"running": false}
	var check_stride := func() -> void:
		var speed := pawn.get_real_velocity()
		if pawn.figure.current == "Run" and Vector2(speed.x, speed.z).length() >= RUN_PROBE_SPEED:
			observed["running"] = true
	physics_frame.connect(check_stride)
	Input.action_press(&"dash")
	var reached := await walk_to(STREET_CROSSING, 0.78)
	Input.action_release(&"dash")
	physics_frame.disconnect(check_stride)
	if not reached:
		return false
	return expect(observed["running"] and pawn.figure.current == "Idle", "ran across the street and settled to idle")

func _shoot_interior() -> void:
	if not await place(CAFE_STAND):
		return
	var pawn: CharacterBody3D = current_scene.puppet
	pawn.aim = Vector3.BACK
	await frames(18)
	var p := pawn.global_position
	await _capture_camera("kuse-cafe", p + Vector3(0.70, 1.66, 1.63), p + Vector3(0.0, 1.51, 0.03), 38.0)
	var head := p + Vector3(0.0, 1.61, 0.06)
	await _capture_camera("face-cafe-three-quarter", p + Vector3(-0.50, 1.66, 0.64), head, 34.0)
	await _capture_camera("face-cafe-profile", p + Vector3(0.76, 1.66, 0.15), head, 34.0)
	await _capture_camera("cafe-wide", Vector3(-1.85, 2.22, 3.25), Vector3(1.4, 1.25, -0.8), 65.0)
	if pawn.figure.play_show_way():
		await frames(29)
		await _capture_camera("kuse-gesture", p + Vector3(-1.20, 1.69, 1.80), p + Vector3(-0.05, 1.38, 0.13), 43.0)
		await frames(65)
	current_scene.camera.make_current()

func _open_cafe_conversation() -> bool:
	var cafe: Node = current_scene
	var at: Vector3 = cafe.appointment_position + Vector3.LEFT * 0.78
	if not await walk_to(at, 0.65):
		return false
	await frames(10)
	press_interact()
	if not await until(func() -> bool: return is_instance_valid(cafe.appointment_dialogue), 60):
		return expect(false, "the player must reach and open live café dialogue")
	if "--render-baseline" not in OS.get_cmdline_user_args():
		if not await until(func() -> bool: return cafe.puppet.figure.current == "ShowWay", 24):
			return expect(false, "the sample plays the new gesture at the normal dialogue entry")
		if cafe.appointment_guest.has_method("play_motion"):
			if not expect(cafe.appointment_guest.current == "Talk", "the guest responds with the existing talk clip"):
				return false
	await frames(19)
	await shot("cafe-dialogue")
	await frames(68 if video else 8)
	cafe.appointment_dialogue.close()
	await frames(10)
	if cafe.appointment_guest.has_method("play_motion"):
		return expect(cafe.appointment_guest.current == "Idle", "the guest returns to idle after the conversation")
	return true

func _capture_camera(name: String, position: Vector3, look: Vector3, fov: float) -> void:
	if not is_instance_valid(preview_camera) or preview_camera.get_parent() != current_scene:
		preview_camera = Camera3D.new()
		preview_camera.near = 0.05
		current_scene.add_child(preview_camera)
	preview_camera.global_position = position
	preview_camera.look_at(look)
	preview_camera.fov = fov
	preview_camera.make_current()
	await shot(name)
