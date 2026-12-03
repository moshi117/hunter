extends SceneTree

const BattleDriver := preload("res://tools/qa/turn_battle_driver.gd")
const ProtagonistIdentity := preload("res://protagonist_profile.gd")
const CityLife := preload("res://world/city_life.gd")
const Calendar := preload("res://world/city_calendar.gd")
const DEMO_SAVE := "user://city_life_demo.json"
const PORTAL := Vector3(46.0, 0.05, -26.5)
const SHIORI := Vector3(-41, 0.05, 61.5)

var session: Node
var shots: String
var play_only: bool
var fast_rail: bool
var failures: bool

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	play_only = "--play" in args
	fast_rail = "--fast-rail" in args
	for arg in args:
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	call_deferred("_run")

func expect(condition: bool, detail: String) -> bool:
	if condition:
		print("CITY_LIFE_OK: " + detail)
	else:
		failures = true
		printerr("CITY_LIFE_FAILED: " + detail)
		quit(1)
	return condition

func frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func until(check: Callable, count: int = 240) -> bool:
	for _frame in count:
		if check.call():
			return true
		await physics_frame
	return check.call()

func button_at(parent: Node, prefix: String) -> Button:
	if not is_instance_valid(parent):
		return null
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text.begins_with(prefix):
			return button
	return null

func press_interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = event.action
	Input.parse_input_event(release)

func place(at: Vector3) -> bool:
	var pawn: CharacterBody3D = current_scene.puppet
	pawn.recover_platform(at + Vector3.UP * 0.075)
	return await until(func() -> bool: return pawn.is_on_floor(), 38)

# 走路验证使用正常输入，让碰撞和镜头仍由实际场景处理。
func walk_to(at: Vector3, stop: float = 0.65) -> bool:
	var pawn: CharacterBody3D = current_scene.puppet
	var keys: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]
	var hit_point := false
	# 路线原本按旧主角速度计时，流萤慢走也需要有足够时间走完这段街。
	var pace: float = pawn.FIREFLY_WALK_SPEED if pawn.figure.firefly_model_loaded else pawn.ROAM_WALK_SPEED
	var travel_ticks := ceili((pawn.global_position.distance_to(at) / pace + 4.0) * Engine.physics_ticks_per_second)
	for _frame in range(maxi(1100, travel_ticks)):
		var offset := at - pawn.global_position
		offset.y = 0.0
		if offset.length() <= stop:
			hit_point = pawn.is_on_floor()
			break
		var yaw: float = current_scene.get("yaw") if current_scene.get("yaw") != null else current_scene.get("_yaw")
		var local := offset.rotated(Vector3.UP, -yaw)
		for i in keys.size():
			var heading: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][i]
			var value := clampf(local.dot(heading) / maxf(offset.length(), 0.001), 0.0, 1.0)
			if value > 0.08:
				Input.action_press(keys[i], value)
			else:
				Input.action_release(keys[i])
		await physics_frame
	for key in keys:
		Input.action_release(key)
	await frames(4)
	return expect(hit_point, "walked from live spawn to %s (position %s)" % [at, pawn.global_position])

func at_activity(id: String) -> Node:
	if not expect(await place(CityLife.position(CityLife.activity(id))), "grounded at the %s service point" % id):
		return null
	var hub: Node = current_scene.hub
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 32),
			"E opens the %s service interaction" % id):
		return null
	return hub.street_dialogue

func ride(district_id: int, charged: bool) -> bool:
	var clock: Dictionary = session.city_calendar.snapshot()
	var hub: Node = current_scene.hub
	hub.open_map(current_scene.puppet)
	var destination: Button = button_at(hub.map_layer, "%02d区" % district_id)
	if not expect(is_instance_valid(destination) and not destination.disabled, "rail destination %02d is selectable" % district_id):
		return false
	if fast_rail:
		hub.travel_to_district(district_id, true)
	else:
		destination.pressed.emit()
	await scene_changed
	await frames(5)
	var expected_minute: int = int(clock["minute"]) + (CityLife.RAIL_MINUTES if charged else 0)
	var time_ok: bool = session.city_calendar.day_offset == int(clock["day"]) + floori(float(expected_minute) / Calendar.MINUTES_PER_DAY)
	if charged:
		time_ok = time_ok and session.city_calendar.minute == expected_minute % Calendar.MINUTES_PER_DAY
	return expect(current_scene.hub.district_id == district_id and time_ok, "arrived in %02d at %s" % [district_id, session.city_calendar.label()])

func shot(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 7:
		await RenderingServer.frame_post_draw
	expect(root.get_texture().get_image().save_png(shots.path_join(name + ".png")) == OK, "captured " + name)

func walk_home() -> bool:
	var district: Node = current_scene
	district.hub.open_map(district.puppet)
	var track: Button = button_at(district.hub.map_layer, "追踪住所")
	if not expect(is_instance_valid(track), "the first free-roam visit can find home on the map"):
		return false
	track.pressed.emit()
	if not expect(district.hub.tracked_pin_id == "home_07", "home points to the same physical entrance"):
		return false
	if not await walk_to(Vector3(8.65, 0.0, 1.8)):
		return false
	for corner: Vector3 in [Vector3(9.82, 0.0, -18.6), Vector3(9.82, 0.0, -22.2)]:
		if not await walk_to(corner, 0.13):
			return false
	if not await walk_to(session.HOME_ENTRANCE):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return current_scene != null and current_scene.scene_file_path == session.STATION_RESIDENCE, 180),
		"the normal E input enters home after walking from the station arrival"):
		return false
	if not await walk_to(Vector3(0.1, 0.04, 4.3)):
		return false
	if not await walk_to(Vector3(3.8, 0.04, 2.1)):
		return false
	if not await walk_to(current_scene.get_marker(&"concierge").position):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(current_scene.parcel_dialogue), 32),
		"the first home visit discovers the parcel from the lobby on foot"):
		return false
	current_scene.parcel_dialogue.close()
	if not await walk_to(Vector3(3.8, 0.04, 2.1)):
		return false
	if not await walk_to(Vector3(0.1, 0.04, 4.3)):
		return false
	if not await walk_to(current_scene.get_marker(&"entry").position):
		return false
	press_interact()
	return expect(await until(func() -> bool: return current_scene != null and current_scene.scene_file_path == session.DISTRICT, 180),
		"walking out of the lobby returns to the street")

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	if play_only:
		session.save_manager.set_isolated_save_path(DEMO_SAVE)
		if not session.continue_from_save(DEMO_SAVE):
			session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
				"city_life_demo", "学园都市的一天")
			session.open_district(7)
		return

	var checkpoint: String = "user://__qa_city_life_%d.json" % OS.get_process_id()
	session.save_manager.set_isolated_save_path(checkpoint)
	var old: Dictionary = session.save_manager.migrate_save({
		"version": 1, "scene": "city", "flags": {"day": 2}, "open_world_time_slot": "evening",
	})
	var legacy: Dictionary = session.save_manager.migrate_save({"version": 0, "day": 1, "time_slot": "night"})
	if not expect(old["city_life"]["clock"] == {"day": 2, "minute": 1065} and old["city_life"]["completed"].is_empty()
			and legacy["city_life"]["clock"] == {"day": 0, "minute": 1335}, "legacy chapter and time slot migration"):
		return
	session.open_district(7)
	await scene_changed
	await frames(5)
	if not expect(not session.city_life_unlocked() and session.city_calendar.label() == "09-16  13:30",
			"new game starts on locked 09-16"):
		return
	var locked_clock: Dictionary = session.city_calendar.snapshot()
	session.advance_city_time(1440)
	session.tick_city_clock(50.0)
	if not expect(session.city_calendar.snapshot() == locked_clock and not session.complete_city_activity("research", 0)["ok"],
			"first day cannot wait across dates or claim a daily activity"):
		return
	if not await ride(11, false):
		return
	if not expect(await place(PORTAL), "grounded at warehouse gate"):
		return
	press_interact()
	var port: Node = current_scene
	if not expect(await until(func() -> bool: return port.hub.toast_label.text.contains("首日理科课"), 32)
			and current_scene == port and not session.mission, "warehouse gate enforces the first-day lesson"):
		return
	if not await ride(7, false):
		return
	var dlg: Node = await at_activity("research")
	if dlg == null:
		return
	if ProtagonistIdentity.uses_firefly():
		var figure: Node3D = current_scene.puppet.figure
		if not expect(figure.firefly_model_loaded and figure.find_child("ResearchCoat_*", true, false) == null and
				dlg.stage.portraits[0].texture == ProtagonistIdentity.portrait(),
				"the lesson uses the original 3D outfit and the Firefly dialogue portrait"):
			return
		await frames(16)
		await shot("firefly-research-lesson")
	dlg.select(0)
	if not expect(not session.prologue_lesson_done() and not dlg.options.is_empty(), "incorrect lever answer keeps the gate closed"):
		return
	dlg.select(1)
	if not expect(session.prologue_lesson_done() and not session.city_life_unlocked(), "30 cm signs off the existing lever exercise"):
		return
	dlg.close()
	if not await ride(11, false):
		return
	if not expect(await place(PORTAL), "grounded at the unlocked warehouse gate"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == session.TURN_BATTLE), "E opens the warehouse story battle"):
		return
	var battle := current_scene
	if not expect(await BattleDriver.win(battle) and not session.city_life_unlocked(), "turn commands defeat the warehouse guards before settlement"):
		return
	battle._leave()
	await scene_changed
	await frames(5)
	if not expect(session.city_life_unlocked() and session.city_calendar.label() == "09-18  13:30", "warehouse victory opens city life on 09-18"):
		return

	if not await ride(7, true):
		return
	if not await walk_home():
		return
	current_scene.hub.open_map(current_scene.puppet)
	var schedule: Node = current_scene.hub.map_layer
	if not expect(is_instance_valid(button_at(schedule, "追踪日程")), "map shows its research schedule and tracking"):
		return
	var paused: Dictionary = session.city_calendar.snapshot()
	await frames(260)
	if not expect(session.city_calendar.snapshot() == paused, "map pauses the roaming clock"):
		return
	await shot("city-life-map-0918")
	button_at(schedule, "追踪日程").pressed.emit()
	if not expect(current_scene.hub.tracked_pin_id == "city_life_research", "same map tracks the outdoor research point"):
		return

	dlg = await at_activity("research")
	if dlg == null:
		return
	var money: int = session.trade.credits
	var points: int = session.exploration_points
	var favor: int = int(session.bonds.points.get("shiramine_shiori", 0))
	var tried_minute: int = session.city_calendar.minute
	await frames(260)
	if not expect(session.city_calendar.minute == tried_minute, "service conversation pauses the clock"):
		return
	dlg.select(0)
	if not expect(dlg.reply.contains("+¥95") and session.trade.credits == money + 95 and session.exploration_points == points + 1
			and int(session.bonds.points["shiramine_shiori"]) == favor + 4 and session.city_calendar.minute == tried_minute + 40,
			"research choice spends 40 minutes and grants credits, exploration and Shiori bond"):
		return
	await shot("city-life-research")
	dlg.close()
	if not expect(not session.complete_city_activity("research", 1)["ok"] and session.trade.credits == money + 95,
			"second claim rejects before changing time or rewards"):
		return
	if not expect(await place(SHIORI), "Shiori is reachable outside the school"):
		return
	press_interact()
	var d7: Node = current_scene
	if not expect(await until(func() -> bool: return is_instance_valid(d7.hub.rpg.contact_dialogue), 30)
			and d7.hub.rpg.contact_dialogue._greeting_text().contains("已经签收"), "existing Shiori contact remembers today's public research"):
		return
	d7.hub.rpg.close()

	if not await ride(15, true):
		return
	dlg = await at_activity("supply")
	if dlg == null:
		return
	if not expect(dlg.options[1]["disabled"] and not session.complete_city_activity("supply", 1)["ok"],
			"parts option requires existing inventory"):
		return
	dlg.select(0)
	if not expect(dlg.reply.contains("+¥90"), "market signs off the regular receipt"):
		return
	dlg.close()
	if not await ride(11, true):
		return
	var unavailable: Dictionary = session.city_activity_status("harbor")
	if not expect(unavailable["code"] == "closed" and str(unavailable["label"]).contains("09-18 19:00")
			and not session.complete_city_activity("harbor", 0)["ok"],
			"port shows today's next shift and rejects early completion"):
		return
	current_scene.hub.open_map(current_scene.puppet)
	var wait: Button = button_at(current_scene.hub.map_layer, "等候 +")
	if not expect(is_instance_valid(wait), "schedule provides a timed wait to the next shift"):
		return
	wait.pressed.emit()
	if not expect(session.city_activity_status("harbor")["code"] == "available" and session.city_calendar.minute == 1140
			and current_scene.hub.current_time_slot == "night", "waiting reaches 19:00 and switches waterfront lighting"):
		return
	await shot("city-life-harbor")
	current_scene.hub.close_map()
	dlg = await at_activity("harbor")
	if dlg == null:
		return
	dlg.select(0)
	if not expect(dlg.reply.contains("港区精密零件包") and session.trade.quantity("precision_parts") == 1
			and session.city_calendar.minute == 1185, "night handover grants one stock item after 45 minutes"):
		return
	dlg.close()
	if not await ride(7, true):
		return

	if not expect(await place(current_scene.CAFE_PORTAL), "restaurant door is grounded"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == session.CAFE_INTERIOR), "E enters the existing restaurant"):
		return
	var cafe: Node = current_scene
	if not expect(await place(cafe.WINDOW_SEAT_POINT), "window seat is reachable"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(cafe.rest_panel), 35), "E opens window rest"):
		return
	var tomorrow: Button = button_at(cafe.rest_panel, "等到明日 08:30")
	if not expect(is_instance_valid(tomorrow), "restaurant offers explicit overnight rest"):
		return
	paused = session.city_calendar.snapshot()
	await frames(260)
	if not expect(session.city_calendar.snapshot() == paused, "restaurant rest menu pauses the roaming clock"):
		return
	tomorrow.pressed.emit()
	if not expect(session.city_calendar.label() == "09-19  08:30" and CityLife.bulletin(session.city_calendar).contains("开幕日")
			and session.city_activity_status("research")["code"] == "available", "overnight opens festival day and resets daily eligibility"):
		return
	if not expect(await place(cafe.EXIT_POINT), "restaurant exit is reachable"):
		return
	press_interact()
	await scene_changed
	await frames(5)

	if not await ride(15, true):
		return
	current_scene.hub.open_map(current_scene.puppet)
	wait = button_at(current_scene.hub.map_layer, "等候 +")
	if not expect(is_instance_valid(wait), "market offers next shift at 11:00"):
		return
	wait.pressed.emit()
	current_scene.hub.close_map()
	dlg = await at_activity("supply")
	if dlg == null:
		return
	money = session.trade.credits
	dlg.select(1)
	if not expect(session.trade.quantity("precision_parts") == 0 and session.trade.credits == money + 465
			and session.city_calendar.minute == 685 and dlg.reply.contains("补齐"), "yesterday's port stock pays for next-day market restocking"):
		return
	await shot("city-life-restock")
	dlg.close()

	var saved_clock: Dictionary = session.city_calendar.snapshot()
	var saved_done: Dictionary = session.city_completed.duplicate()
	var saved_money: int = session.trade.credits
	if not expect(session.save_to_slot(1, true, 15, current_scene.puppet.position) == OK, "write a normal manual slot"):
		return
	session.advance_city_time(200, false)
	session.trade.credits = 1
	session.city_completed.clear()
	if not expect(session.load_from_slot(1), "load through the normal manual-slot API"):
		return
	await scene_changed
	await frames(5)
	if not expect(current_scene.hub.district_id == 15 and session.city_calendar.snapshot() == saved_clock
			and session.city_completed == saved_done and session.trade.credits == saved_money
			and session.trade.quantity("precision_parts") == 0
			and int(session.bonds.points["shiramine_shiori"]) == favor + 4
			and not session.complete_city_activity("supply", 0)["ok"], "manual reload preserves exact date, clock, rewards and today's completion"):
		return
	if not expect(session.continue_from_save(checkpoint), "load the automatic city-life save"):
		return
	await scene_changed
	await frames(5)
	if not expect(session.city_calendar.snapshot() == saved_clock and session.city_completed == saved_done
			and current_scene.hub.district_id == 15, "autosave also preserves the city loop"):
		return
	if not expect(await until(func() -> bool: return session.city_calendar.minute > int(saved_clock["minute"]), 330),
			"world clock resumes after closing menus and dialogue"):
		return
	var roaming_save: Dictionary = session.save_manager.load_from(checkpoint)
	if not expect(int(roaming_save["city_life"]["clock"]["minute"]) == session.city_calendar.minute,
			"roaming clock progress is saved on the next tick"):
		return
	if not await check_teaching_week(checkpoint):
		return
	session.delete_slot(1)
	session.save_manager.delete_save(checkpoint)
	print("CITY_LIFE_CHECK_PASS")
	quit(1 if failures else 0)

func check_teaching_week(checkpoint: String) -> bool:
	if not await ride(7, true):
		return false
	var district := current_scene
	district.hub.open_map(district.puppet)
	var labels: Array[Node] = district.hub.map_layer.find_children("*", "Label", true, false)
	if not expect(labels.any(func(label: Label) -> bool: return label.text.contains("周二、周五") and label.text.contains("09-22 14:30")), "map shows regular weekdays and the teaching schedule after opening day"):
		return false
	await shot("city-life-teaching-schedule")
	district.hub.close_map()
	var opening_day: Dictionary = session.city_activity_status("teaching")
	if not expect(opening_day["code"] == "closed" and int(opening_day["wait"]) > 2 * Calendar.MINUTES_PER_DAY,
		"festival opening suspends the normal Tuesday lesson"):
		return false
	var until_friday := int(opening_day["wait"])
	session.advance_city_time(2 * Calendar.MINUTES_PER_DAY)
	session.advance_city_time(until_friday - 2 * Calendar.MINUTES_PER_DAY)
	var lab: Control = await at_activity("research")
	if lab == null:
		return false
	if not expect(lab.options.size() == 3 and lab.options[2]["label"] == "去上理科实验课",
		"the real lab offers teaching alongside daily research"):
		return false
	var lab_id := lab.get_instance_id()
	lab.select(2)
	if not expect(await until(func() -> bool: return is_instance_valid(district.hub.street_dialogue) and district.hub.street_dialogue.get_instance_id() != lab_id, 32), "the same workbench opens the class"):
		return false
	var lesson: Control = district.hub.street_dialogue
	await shot("city-life-teaching-method")
	var money: int = session.trade.credits
	lesson.select(0)
	if not expect(lesson.reply.contains("零点卡扣") and session.city_calendar.minute == 905
		and session.trade.credits == money + 120 and session.city_activity_status("research")["code"] == "available",
		"teaching method produces a classroom result, and daily research remains available"):
		return false
	lesson.close()
	if not expect(session.continue_from_save(checkpoint), "reload after the classroom result"):
		return false
	await scene_changed
	await frames(5)
	var completed_shift: Dictionary = session.city_activity_status("teaching")
	if not expect(completed_shift["code"] == "done" and str(completed_shift["label"]).contains("09-26 14:30")
		and not session.complete_city_activity("teaching", 1)["ok"], "reload prevents repeat teaching and shows the Tuesday shift"):
		return false
	session.advance_city_time(Calendar.MINUTES_PER_DAY)
	if not expect(session.city_activity_status("teaching")["code"] == "closed"
		and str(session.city_activity_status("teaching")["label"]).contains("09-26 14:30"), "Saturday remains a normal research day"):
		return false
	session.advance_city_time(2 * Calendar.MINUTES_PER_DAY)
	session.advance_city_time(Calendar.MINUTES_PER_DAY - (session.city_calendar.minute - 870))
	var result: Dictionary = session.complete_city_activity("teaching", 1)
	return expect(result["ok"] and str(result["reply"]).contains("角度")
		and str(session.city_activity_status("teaching")["label"]).contains("09-29 14:30"),
		"Tuesday lets players choose a different teaching method and advances the weekly schedule")
