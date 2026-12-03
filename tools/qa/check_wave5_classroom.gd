extends SceneTree

const Lint := preload("res://tools/qa/lint_story.gd")
const TEST_DATE := 10
const TEST_MINUTE := 845
const HP := 67
const SHOT_SIZE := Vector2i(1600, 900)

var session: Node
var Lab: GDScript
var Player: GDScript
var save_path := "user://__qa_classroom_%d.json" % OS.get_process_id()
var shots := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wave5-classroom-shots="):
			shots = arg.trim_prefix("--wave5-classroom-shots=")
	call_deferred("_run")

func _run() -> void:
	session = root.get_node("GameSession")
	Lab = load("res://world/tokiwadai_lab/tokiwadai_lab.gd")
	Player = load("res://act/fighter.gd")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	if not shots.is_empty():
		if not _expect(DisplayServer.get_name() != "headless", "windowed renderer required for captures"):
			return
		root.mode = Window.MODE_WINDOWED
		root.size = SHOT_SIZE
		if not _expect(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots)) == OK, "capture directory"):
			return
	if not _expect(_check_text(), "classroom public dialogue passes vocabulary and speaker checks"):
		return
	if not _expect(session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
			"wave5_classroom", "常盘台理科实验教室") == OK, "isolated Save v1"):
		return
	session.city_calendar.restore({"day": TEST_DATE, "minute": TEST_MINUTE})
	session.open_world_time_slot = "day"
	session.open_district(7)
	await scene_changed
	await _frames(6)
	if not await _enter_lab():
		return
	var lab: Node = current_scene
	if not await _day_class(lab):
		return
	if not await _after_class(lab):
		return
	if not await _exit_and_return(lab):
		return
	session.save_manager.delete_save(save_path)
	print("WAVE5_CLASSROOM_OK")
	quit()

func _check_text() -> bool:
	var errors: Array[String] = []
	for path in ["res://world/tokiwadai_lab/lab_room.gd", "res://world/tokiwadai_lab/tokiwadai_lab.gd"]:
		var copy := FileAccess.get_file_as_string(path)
		Lint._scan_rpg_text(copy, path, errors)
		if copy.contains("久世") or copy.contains("外聘") or copy.contains("夜间立领"):
			return false
	return errors.is_empty()

func _enter_lab() -> bool:
	var district := current_scene
	var gate: Vector3 = district.TOKIWADAI_LAB_PORTAL
	var desk := Vector3(-43.8, 0, 61.5)
	await _place(desk)
	if not _expect(not district.near_tokiwadai_lab() and district.hub._city_point_near(desk),
			"existing exterior test station remains a distinct interaction"):
		return false
	district.puppet.health = HP
	await _place(gate)
	if not _expect(district.near_tokiwadai_lab() and district.puppet.is_on_floor(), "school gate is accessible on the live plaza"):
		return false
	_press()
	await scene_changed
	await _frames(9)
	return _expect(current_scene.scene_file_path == session.TOKIWADAI_LAB and current_scene.puppet.health == HP
		and current_scene.puppet.current_mode == Player.Mode.ROAM and session.city_calendar.day_offset == TEST_DATE
		and session.city_calendar.minute >= TEST_MINUTE and current_scene.puppet.is_on_floor(),
		"D7 entrance transfers the grounded player, health, mode and time")

func _day_class(lab: Node) -> bool:
	if not _expect(lab.pupil_nodes.size() == 3 and _visible_students(lab) == 3
			and lab.room.find_children("StudentBench*", "Node3D", false, false).size() == 6
			and lab.room.get_node_or_null("EastWindows") != null, "day class has three live actors, six benches and glazing"):
		return false
	Input.action_press("move_forward")
	await _frames(120)
	Input.action_release("move_forward")
	if not _expect(lab.puppet.position.z < Lab.SPAWN.z - 0.9 and lab.puppet.is_on_floor(), "walks down the main aisle using the normal controls"):
		return false
	for anchor in [Lab.SPAWN, Lab.POINTS["demo"]["position"], Lab.POINTS["cabinet"]["position"], Lab.POINTS["board"]["position"]]:
		await _place(anchor)
		if not _expect(lab.puppet.is_on_floor() and lab.puppet.position.distance_to(anchor) < 0.15, "walkable classroom spot: %s" % anchor):
			return false
	if not shots.is_empty():
		if not _expect(lab.puppet.figure.firefly_model_loaded, "capture uses the installed Firefly model"):
			return false
		await _place(Vector3(1.47, 0, -3.74))
		lab.puppet.aim = Vector3(-0.56, 0, 0.83).normalized()
		lab.puppet.figure.rotation.y = atan2(lab.puppet.aim.x, lab.puppet.aim.z)
		if not await _shot("classroom-day-wide", Vector3(-4.23, 2.44, 4.16), Vector3(0.97, 1.29, -3.44), 64.0):
			return false
	await _place(Lab.POINTS["demo"]["position"])
	_press()
	await _frames(2)
	if not _expect(is_instance_valid(lab.dialogue) and lab.dialogue.options.size() == 2 and not lab.puppet.controls_enabled,
			"live demo table offers two teaching choices and blocks roaming controls"):
		return false
	var old_minutes: int = session.city_calendar.minute
	var student := "wannai_kinuho"
	var original: int = session.bonds.points.get(student, 0)
	lab.dialogue.select(0)
	if not _expect(lab.dialogue.reply.contains("教研记录已登记") and session.bonds.points[student] == original + 2
			and session.city_calendar.minute == old_minutes + 24 and "常盘台理科教研" in session.recent_city_events,
			"lesson advances time once and records day and bond"):
		return false
	var disk: Dictionary = session.save_manager.load_from(save_path)
	if not _expect(disk.get("version") == 1 and Lab.LESSON_KEY in disk.get("terminal_threads", {}).get("today", {}).get("events", []),
			"daily marker is present in the existing Save v1"):
		return false
	lab.dialogue.close()
	_press()
	await _frames(2)
	if not _expect(lab.dialogue.options.is_empty() and session.bonds.points[student] == original + 2,
			"repeating the lesson on the same date cannot grant affinity again"):
		return false
	lab.dialogue.close()
	await _place(Lab.POINTS["cabinet"]["position"])
	_press()
	await _frames(2)
	if not _expect(is_instance_valid(lab.dialogue) and lab.dialogue.text_label.text.contains("棱镜"), "glass cabinet opens the equipment list"):
		return false
	lab.dialogue.select(1)
	if not _expect(lab.dialogue.reply.contains("今日教研记录已登记"), "equipment menu can open today's lesson record"):
		return false
	lab.dialogue.close()
	print("WAVE5_CLASSROOM_DAY_OK")
	return true

func _after_class(lab: Node) -> bool:
	var before_rotation: Vector3 = lab.dressing.sun.rotation
	var before_lamp: float = lab.dressing.work_lights[0].light_energy
	session.advance_city_time(1440 + 1060 - session.city_calendar.minute)
	lab.refresh_time()
	if not _expect(lab.current_slot == "evening" and _visible_students(lab) == 2
			and before_rotation != lab.dressing.sun.rotation and lab.dressing.work_lights[0].light_energy > before_lamp,
			"evening shifts sun angle, warm fills and the on-site students"):
		return false
	if not await _shot("classroom-evening-lesson", Vector3(-3.80, 1.55, 2.14), Vector3(2.75, 1.00, -0.75), 58.0):
		return false
	await _place(Lab.POINTS["demo"]["position"])
	_press()
	await _frames(2)
	if not _expect(is_instance_valid(lab.dialogue) and lab.dialogue.options[0]["label"].contains("批注"),
			"after-class lesson records become available the next day"):
		return false
	lab.dialogue.select(0)
	if not _expect(lab.dialogue.reply.contains("报告批完") and lab._completed(Lab.LESSON_KEY), "grades reports and records the second day"):
		return false
	lab.dialogue.close()
	var junko: Node3D = lab.pupil_nodes["hokaze_junko"]
	await _place(junko.position + Vector3(0.18, 0, 0.22))
	_press()
	await _frames(2)
	if not _expect(is_instance_valid(lab.dialogue) and lab.dialogue.speaker_label.text == "帆风润子"
			and lab.dialogue.options.size() == 2 and lab.dialogue.text_label.text.contains("流萤老师"), "Junko's after-class conversation opens"):
		return false
	lab.dialogue.select(1)
	if not _expect(lab.dialogue.reply.contains("扣好窗锁") and lab._completed(Lab.WINDOW_KEY)
			and is_zero_approx(lab.dressing.window_latches[0].rotation.x) and is_zero_approx(lab.dressing.window_leaves[0].rotation.y), "closing the windows updates the latches and day record"):
		return false
	lab.dialogue.close()
	session.advance_city_time(1170 - session.city_calendar.minute)
	lab.refresh_time()
	if not _expect(lab.current_slot == "night" and _visible_students(lab) == 0 and lab.dressing.sun.light_energy < 0.4,
			"night keeps the lab accessible after the students leave"):
		return false
	print("WAVE5_CLASSROOM_EVENING_OK")
	return true

func _exit_and_return(lab: Node) -> bool:
	await _place(Lab.POINTS["door"]["position"])
	var day: int = session.city_calendar.day_offset
	var minute: int = session.city_calendar.minute
	_press()
	await scene_changed
	await _frames(8)
	var district := current_scene
	if not _expect(district.scene_file_path == session.DISTRICT and district.puppet.health == HP
			and district.puppet.position.distance_to(district.TOKIWADAI_LAB_RETURN) < 0.18
			and district.puppet.is_on_floor() and session.city_calendar.day_offset == day and session.city_calendar.minute >= minute,
			"door restores health, position and clock at the D7 school entrance"):
		return false
	await _place(district.TOKIWADAI_LAB_PORTAL)
	_press()
	await scene_changed
	await _frames(4)
	return _expect(current_scene._completed(Lab.LESSON_KEY) and current_scene._completed(Lab.WINDOW_KEY),
		"reopening the room restores the daily lesson and windows state")

func _visible_students(lab: Node) -> int:
	var count := 0
	for actor: Node3D in lab.pupil_nodes.values():
		if actor.visible:
			count += 1
	return count

func _place(anchor: Vector3) -> void:
	current_scene.puppet.recover_platform(anchor + Vector3.UP * 0.065)
	await _frames(8)

func _frames(count: int) -> void:
	for index in count:
		await physics_frame

func _press() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	root.push_input(event)

func _shot(name: String, eye: Vector3, focus: Vector3, fov: float) -> bool:
	if shots.is_empty():
		return true
	var lab := current_scene
	var camera := Camera3D.new()
	lab.add_child(camera)
	camera.position = eye
	camera.look_at(focus)
	camera.fov = fov
	camera.make_current()
	lab.hud.hide()
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var written := image.get_size() == SHOT_SIZE and image.save_png(shots.path_join(name + ".png")) == OK
	lab.hud.show()
	lab.camera.make_current()
	camera.queue_free()
	return _expect(written, "1600x900 capture: " + name)

func _expect(condition: bool, message: String) -> bool:
	if not condition:
		printerr("WAVE5_CLASSROOM_FAILED: " + message)
		session.save_manager.delete_save(save_path)
		quit(1)
	return condition
