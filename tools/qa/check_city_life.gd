extends SceneTree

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
	if not expect(await until(func() -> bool: return port.hub.toast_label.text.contains("首日外聘课"), 32)
			and current_scene == port and not session.mission, "warehouse gate enforces the first-day lesson"):
		return
	if not await ride(7, false):
		return
	var dlg: Node = await at_activity("research")
	if dlg == null:
		return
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
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == session.WAREHOUSE_MISSION), "E enters the original warehouse mission"):
		return
	var warehouse: Node = current_scene
	# 现有仓库回归负责战斗四区。这里从撤离条件满足后的交付动作继续。
	warehouse.cleared_zones.assign([true, true, true, true])
	warehouse.phase = 1
	warehouse.fighter.recover_platform(warehouse.exit_point)
	if not expect(await until(func() -> bool: return warehouse.fighter.is_on_floor() and warehouse.hud.objective.text.contains("接应测定技师并撤离")), "settle at the real extraction prompt"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return warehouse.outcome) and session.city_life_unlocked()
			and session.city_calendar.label() == "09-18  13:30", "original extraction unlocks city life on 09-18"):
		return
	var hint_text := "自由生活已开放 · 按 %s 查看学区日程" % session.input.get_action_hint("open_map", "", true)
	if not expect(warehouse.hud.modal.find_children("*", "Label", true, false).any(
		func(node: Node) -> bool: return node.text == hint_text), "prologue result directs the player to the current map binding"):
		return
	warehouse.leave()
	await scene_changed
	await frames(5)

	if not await ride(7, true):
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
	session.delete_slot(1)
	session.save_manager.delete_save(checkpoint)
	print("CITY_LIFE_CHECK_PASS")
	quit(1 if failures else 0)
