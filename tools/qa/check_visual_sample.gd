extends "res://tools/qa/check_city_life.gd"

const Protagonist := preload("res://protagonist_profile.gd")
const ArtLibrary := preload("res://art_library.gd")
const FireflyTransition := preload("res://art/render/firefly_roam_transition.gd")
const GUEST := "aihara"
const CAFE_STAND := Vector3(0, 0, 0.75)
const STREET_START := Vector3(7.25, 0, -14.80)
const STREET_CROSSING := Vector3(-7.9, 0, -5.12)
const CAFE_APPROACH := Vector3(-9.42, 0, -2.85)
const RUN_PROBE_SPEED := 5.5
var preview_camera: Camera3D
var video := false
var static_dialogue := false
var paper_preview := false
var firefly_preview := false
var motion_shots: Dictionary = {}
var save_path := "user://__visual_sample_%d.json" % OS.get_process_id()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	video = "--visual-route" in args
	static_dialogue = "--visual-static-dialogue" in args
	paper_preview = "--render-paper-preview" in args
	firefly_preview = "--render-firefly-preview" in args or Protagonist.uses_firefly()
	session = root.get_node("GameSession")
	session.display_settings.live_dialogue = not static_dialogue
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
	if firefly_preview:
		var figure: Node = current_scene.puppet.figure
		if not expect(figure.firefly_model_loaded and figure.pmx_material_report.get("outlines", 0) >= 3,
				"the live street uses the intact PMX model and the common material pipeline"):
			return
		if Protagonist.uses_firefly():
			if not expect(Protagonist.display_name() == "流萤" and Protagonist.portrait() != null and
					ArtLibrary.get_portrait_for_line("流萤") == Protagonist.portrait(),
					"the default player uses the new display name and portrait"):
				return
	elif "--render-cel-preview" in args:
		var face := current_scene.puppet.figure.find_child("Face", true, false) as MeshInstance3D
		var shade := face.get_surface_override_material(0) as ShaderMaterial if face != null else null
		if not expect(shade != null and shade.shader.resource_path == "res://art/render/character_cel.gdshader",
				"the cel preview uses the new character shader"):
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
	if paper_preview and not _check_paper_preview():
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
	var shift := Vector3.DOWN * 0.15 if firefly_preview else Vector3.ZERO
	var eye := p + offset + shift
	var subject := p + Vector3(0.0, 1.61 if fov < 38.0 else 1.51, 0.03) + shift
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
	var pawn: CharacterBody3D = current_scene.puppet
	var observe_walk := func() -> void: _try_motion_shot(pawn, "Walk", 1.2)
	physics_frame.connect(observe_walk)
	var reached := await walk_to(Vector3(7.20, 0, -11.0), 0.78)
	physics_frame.disconnect(observe_walk)
	if not reached:
		return false
	for point: Vector3 in [Vector3(6.50, 0, -6.60), Vector3(2.2, 0, -6.60)]:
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
	if firefly_preview and not expect(current_scene.puppet.figure.firefly_model_loaded, "the live café also uses the local Firefly asset"):
		return false
	return expect(current_scene.puppet.is_on_floor(), "entered the café through the live portal")

func _run_across_street() -> bool:
	var pawn: CharacterBody3D = current_scene.puppet
	var stride_speed := RUN_PROBE_SPEED
	if pawn.figure.firefly_run_pivots:
		stride_speed = float(FireflyTransition.CONFIG.data["run_speed"]) * FireflyTransition.MIN_FULL_STRIDE_RATIO
	var observed := {"running": false, "braking": false, "run_speed": 0.0}
	var check_stride := func() -> void:
		var speed := pawn.get_real_velocity()
		var ground_speed := Vector2(speed.x, speed.z).length()
		if pawn.figure.current == "Run" and ground_speed >= stride_speed:
			observed["running"] = true
			observed["run_speed"] = maxf(observed["run_speed"], ground_speed)
			_try_motion_shot(pawn, "Run", stride_speed)
		if observed["running"] and pawn.figure.current.begins_with("RunStop") and ground_speed > 0.0 and ground_speed < float(observed["run_speed"]):
			# 新收步同时驱动物理减速与分相位动画，旧预览模型仍保留分相位动画。
			observed["braking"] = bool(observed["braking"]) or not pawn.figure.firefly_run_pivots \
				or pawn._roam_transition.kind == FireflyTransition.Kind.BRAKE
	physics_frame.connect(check_stride)
	Input.action_press(&"dash")
	var reached := await walk_to(STREET_CROSSING, 0.78)
	Input.action_release(&"dash")
	physics_frame.disconnect(check_stride)
	if not reached:
		return false
	if firefly_preview and pawn.figure.firefly_run_transitions and not expect(observed["braking"], "sprinting enters the moving RunStop transition"):
		return false
	var stopped := func() -> bool:
		return pawn.figure.current == "Idle" and pawn.is_on_floor() \
			and Vector2(pawn.velocity.x, pawn.velocity.z).length() < 0.03 \
			and pawn._roam_transition.kind == FireflyTransition.Kind.NONE
	var settle_ticks := ceili(float(FireflyTransition.CONFIG.data["stop_duration"]) * Engine.physics_ticks_per_second) + 22
	var settled := await until(stopped, settle_ticks)
	await frames(6)
	return expect(observed["running"] and settled and stopped.call(), "ran across the street and remained stationary in Idle")

func _try_motion_shot(pawn: CharacterBody3D, clip: String, speed: float) -> void:
	if not firefly_preview or shots.is_empty() or DisplayServer.get_name() == "headless" or motion_shots.has(clip):
		return
	var velocity := pawn.get_real_velocity()
	velocity.y = 0.0
	if pawn.figure.current != clip or velocity.length() < speed or pawn.figure.animations.current_animation_position < 0.12:
		return
	motion_shots[clip] = true
	var forward := velocity.normalized()
	var side := Vector3.UP.cross(forward)
	var p := pawn.global_position
	var eye := p + side * 2.6 + forward * 1.25 + Vector3.UP * 1.38
	var subject := p + forward * 0.18 + Vector3.UP * 0.83
	var crowd: Node = current_scene.hub.street_population
	crowd.dialogue_camera = eye
	crowd.dialogue_focus = subject
	await _capture_camera("street-" + clip.to_lower(), eye, subject, 40.0)
	crowd.dialogue_camera = Vector3.INF
	crowd.dialogue_focus = Vector3.INF
	current_scene.camera.make_current()

func _shoot_interior() -> void:
	if not await place(CAFE_STAND):
		return
	var pawn: CharacterBody3D = current_scene.puppet
	pawn.aim = Vector3.BACK
	await frames(18)
	var p := pawn.global_position + (Vector3.DOWN * 0.15 if firefly_preview else Vector3.ZERO)
	await _capture_camera("kuse-cafe", p + Vector3(0.70, 1.66, 1.63), p + Vector3(0.0, 1.51, 0.03), 38.0)
	var head := p + Vector3(0.0, 1.61, 0.06)
	await _capture_camera("face-cafe-three-quarter", p + Vector3(-0.50, 1.66, 0.64), head, 34.0)
	await _capture_camera("face-cafe-profile", p + Vector3(0.76, 1.66, 0.15), head, 34.0)
	await _capture_camera("cafe-wide", Vector3(-1.85, 2.22, 3.25), Vector3(1.4, 1.25, -0.8), 65.0)
	await _capture_camera("cafe-counter", Vector3(0.0, 2.11, -0.63), Vector3(0.0, 1.33, -3.35), 59.0)
	if paper_preview:
		var target := p + Vector3.UP * 0.91
		await _capture_camera("paper-front", p + Vector3(0.0, 1.42, 2.80), target, 42.0)
		await _capture_camera("paper-profile", p + Vector3(2.80, 1.42, 0.02), target, 42.0)
		await _capture_camera("paper-back", p + Vector3(0.0, 1.42, -2.80), target, 42.0)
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
		if not expect(cafe.appointment_has_refined_motion and cafe.appointment_guest.current == "CafeAihara/Reply",
				"the built-in guest responds with the staged conversation clip"):
			return false
	await frames(26)
	if static_dialogue:
		var layer: Node = cafe.appointment_dialogue.stage.get_child(0)
		if not expect(layer is TextureRect and is_zero_approx(cafe.appointment_camera_weight), "the 2D backdrop remains available"):
			return false
	elif "--render-baseline" not in OS.get_cmdline_user_args() and not _check_live_appointment_frame(cafe):
		return false
	await shot("cafe-dialogue")
	if Protagonist.uses_firefly() and not expect(cafe.appointment_dialogue.text_label.text.contains("流萤老师"),
			"the café dialogue addresses the current protagonist"):
		return false
	if firefly_preview and not static_dialogue:
		cafe.appointment_dialogue.hide()
		await shot("cafe-dialogue-camera")
		cafe.appointment_dialogue.show()
	var still: Vector3 = cafe.puppet.global_position
	Input.action_press(&"move_right")
	await frames(68 if video else 12)
	Input.action_release(&"move_right")
	if not expect(still.distance_squared_to(cafe.puppet.global_position) < 0.0025, "movement input stays blocked during dialogue"):
		return false
	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	Input.parse_input_event(escape)
	var release := InputEventAction.new()
	release.action = escape.action
	Input.parse_input_event(release)
	if not await until(func() -> bool: return not is_instance_valid(cafe.appointment_dialogue), 30):
		return expect(false, "Escape closes the appointment")
	if not await until(func() -> bool: return cafe.appointment_camera_weight < 0.01, 80):
		return expect(false, "the appointment camera returns to exploration")
	if is_instance_valid(cafe.appointment_lens):
		if not expect(not cafe.appointment_lens.dof_blur_far_enabled, "depth of field releases after closing"):
			return false
	if cafe.appointment_guest.has_method("play_motion"):
		var expected := "CafeAihara/Stand" if cafe.appointment_has_refined_motion else "Idle"
		if not expect(cafe.appointment_guest.current == expected, "the guest returns to idle after the conversation"):
			return false
	return await walk_to(CAFE_STAND)

func _check_paper_preview() -> bool:
	var pawn: CharacterBody3D = current_scene.puppet
	var sprite := pawn.figure.get_node_or_null("PaperFigure") as Sprite3D
	if not expect(sprite != null and sprite.visible and sprite.hframes == 3, "casual roaming uses the paper figure"):
		return false
	var modes: Dictionary = pawn.get_script().get_script_constant_map()["Mode"]
	pawn.set_mode(modes["COMBAT"])
	if not expect(not sprite.visible, "combat restores the animated mesh"):
		return false
	pawn.set_mode(modes["ROAM"])
	return expect(sprite.visible, "leaving combat restores the paper figure")

func _check_live_appointment_frame(cafe: Node) -> bool:
	var cam: Camera3D = cafe.camera
	var viewport_size := root.get_visible_rect().size
	for actor: Node3D in [cafe.puppet, cafe.appointment_guest]:
		var point := actor.global_position + Vector3.UP * 1.58
		var position := cam.unproject_position(point) / viewport_size
		if not expect(not cam.is_position_behind(point) and Rect2(0.24, 0.1, 0.52, 0.54).has_point(position),
				"the camera frames both faces above the dialogue card"):
			return false
	return expect(cafe.appointment_lens.dof_blur_far_enabled, "live dialogue applies depth of field")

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
