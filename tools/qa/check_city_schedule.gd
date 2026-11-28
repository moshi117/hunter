extends "res://tools/qa/check_city_life.gd"

const Events := preload("res://world/street_catalog.gd")
const AI := preload("res://world/ai_chat_client.gd")
const MISAKA_PIN := "bond_misaka_mikoto"
const DIAMOND_PIN := "trial_d15_diamond_run"
var save_path := "user://__qa_city_schedule_%d.json" % OS.get_process_id()

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}}, "schedule_test", "City schedule QA")
	session.open_district(7)
	await scene_changed
	await frames(6)
	var scene := current_scene
	var hub: Node = scene.hub
	var cast: Node = hub.rpg
	var at := Vector3(7.6, 0, -11.6)
	var figure: Node3D = cast.contact_figure("misaka_mikoto")
	if not expect(has_pin(hub, MISAKA_PIN) and cast.nearby_contact(at) == "misaka_mikoto"
			and is_instance_valid(figure) and figure.visible, "the prep-day contact is available at the same street corner"):
		return
	hub.set_waypoint(MISAKA_PIN, "御坂美琴", at)
	await advance_to(3, 810)
	if not expect(hub.current_time_slot == "day" and not has_pin(hub, MISAKA_PIN)
			and cast.nearby_contact(at).is_empty() and not figure.visible and hub.tracked_pin_id.is_empty(),
			"opening-day roster refreshes without a district or time-slot change"):
		return
	cast.open_contact_dialogue(scene.puppet, "misaka_mikoto")
	if not expect(not cast.is_open() and is_instance_valid(cast.contact_figure("shiramine_shiori")),
			"the unavailable contact stays closed while the public workbench contact remains active"):
		return
	if not expect(CityLife.bulletin(session.city_calendar).contains("开幕日"), "opening-day notice is live"):
		return
	await advance_to(3, 1109)
	if not expect(CityLife.bulletin(session.city_calendar).contains("开幕日"), "18:29 retains the opening-day notice"):
		return
	await advance_to(3, 1110)
	if not expect(CityLife.bulletin(session.city_calendar).contains("夜游行") and hub.current_time_slot == "evening", "18:30 switches to the evening parade in the live district"):
		return
	hub.open_map(scene.puppet)
	var notice := button_at(hub.map_layer, "大霸星祭 · 夜游行")
	if not expect(is_instance_valid(notice), "the navigation exposes the matching city bulletin"):
		return
	await clean_shot("festival-evening-notice")
	notice.pressed.emit()
	var dialogue: Control = hub.street_dialogue
	if not expect(is_instance_valid(dialogue) and dialogue.text_label.text.contains("公共步道"), "the public bulletin can be read in-game"):
		return
	dialogue.close()

	if not expect(event_valid("route_poster", 15, 2, "day") and not event_valid("route_poster", 15, 3, "day")
			and event_valid("festival_public_map", 15, 3, "day") and not event_valid("festival_public_map", 15, 2, "day"),
			"preparation and competition rotate the event pool"):
		return
	session.open_district(15)
	await scene_changed
	await frames(6)
	hub = current_scene.hub
	var trial: Node3D = hub.trials[0]
	trial.start_trial()
	if not expect(trial.active and has_pin(hub, DIAMOND_PIN), "commercial trial is playable before the second-day pause"):
		return
	await advance_to(4, 810)
	if not expect(not trial.active and not has_pin(hub, DIAMOND_PIN) and hub.nearby_trial_start(trial.start_pos) == null
			and session.city_activity_status("research")["code"] == "closed", "second day closes the commercial trial and ordinary research shift"):
		return
	trial.start_trial()
	if not expect(not trial.active and not has_pin(hub, "bond_saten_ruiko") and not has_pin(hub, "bond_uiharu_kazari"),
			"paused trial rejects a second start and occupied contacts leave the street roster"):
		return
	await advance_to(5, 810)
	if not expect(has_pin(hub, DIAMOND_PIN) and has_pin(hub, "bond_saten_ruiko")
			and CityLife.bulletin(session.city_calendar).contains("赛程进行中"), "the next date restores the venue and eligible contacts"):
		return

	await advance_to(9, 1110)
	if not expect(CityLife.bulletin(session.city_calendar).contains("闭幕日")
			and event_valid("festival_closing_program", 15, 9, "evening")
			and not event_valid("festival_closing_program", 15, 9, "day"), "closing program uses the date and evening together"):
		return
	await advance_to(10, 810)
	if not expect(CityLife.bulletin(session.city_calendar).contains("撤场")
			and not event_valid("festival_closing_program", 15, 10, "evening")
			and event_valid("festival_sign_return", 15, 10, "day"), "the following date opens the teardown event"):
		return
	if not await exercise_teardown(hub):
		return
	var prompt := AI._build_system_prompt("shiramine_shiori", {}, {
		"time_label": session.city_calendar.label(), "city_notice": CityLife.bulletin(session.city_calendar),
	})
	if not expect(prompt.contains("09-26") and prompt.contains("会场撤场"), "AI dialogue uses the public calendar context"):
		return
	if not expect(session.continue_from_save(save_path), "load the post-festival district"):
		return
	await scene_changed
	await frames(6)
	if not expect(CityLife.bulletin(session.city_calendar).contains("撤场") and has_pin(current_scene.hub, DIAMOND_PIN),
			"calendar notices and district availability are reconstructed after reload"):
		return
	session.save_manager.delete_save(save_path)
	print("CITY_SCHEDULE_CHECK_OK")
	quit()

func has_pin(hub: Node, id: String) -> bool:
	return hub._build_map_pins().any(func(pin: Dictionary) -> bool: return pin.get("id") == id)

func advance_to(day: int, minute: int) -> void:
	var delay: int = (day - session.city_calendar.day_offset) * Calendar.MINUTES_PER_DAY + minute - session.city_calendar.minute
	while delay > 0:
		var step := mini(delay, CityLife.MAX_WAIT_MINUTES)
		session.advance_city_time(step)
		delay -= step
	await frames(6)

func event_valid(id: String, district: int, day: int, slot: String) -> bool:
	for event: Dictionary in Events.data()["events"]:
		if event["id"] == id:
			return Events.available(event, district, slot, "clear", 2, day)
	return false

func exercise_teardown(hub: Node) -> bool:
	var street: Node = hub.street_events
	for site: Vector3 in street.sites:
		if street.spawn_near(site + Vector3.FORWARD * 50.0, "festival_sign_return"):
			break
	if not expect(not street.current.is_empty(), "a real teardown event opens at a district 15 street site"):
		return false
	var origin: Vector3 = street.map_pin()["pos"]
	if not await place(origin):
		return false
	if not expect(street.interact(current_scene.puppet) and is_instance_valid(hub.street_dialogue), "the teardown actor opens its live conversation"):
		return false
	var points: int = session.exploration_points
	var dialogue: Node = hub.street_dialogue
	dialogue.select(0)
	var settled := expect(street.current.is_empty() and session.exploration_points == points + 2, "teardown aid resolves and awards exploration points")
	dialogue.close()
	return settled

func clean_shot(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 180:
		await RenderingServer.frame_post_draw
	await shot(name)
