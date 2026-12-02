extends "res://tools/qa/check_city_life.gd"

const CityCase := preload("res://world/city_case.gd")
const FACULTY_HOME := "res://world/housing/faculty_home.tscn"
const POST_FESTIVAL := {"id": "festival_cold_chain", "step": "", "available_day": 3,
	"choices": {"briefing": 0, "intake": 1, "handoff_replacement": 0, "follow_up_replacement": 0}}

func _run() -> void:
	session = root.get_node("GameSession")
	var data_path := CityCase.PARCEL_DATA_PATH
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--case-data="):
			data_path = arg.trim_prefix("--case-data=")
	var catalog := CityCase.load_catalog(data_path)
	if not expect(catalog.get("id") == "apartment_parcel", "the apartment case data loads"):
		return
	session.apartment_case_catalog = catalog
	var replies: Array[String] = []
	for route in range(2):
		replies.append(await _play_route(route, catalog))
		if failures:
			return
	if not expect(replies[0] != replies[1], "each route has a different final reply"):
		return
	if not await _check_faculty():
		return
	print("APARTMENT_PARCEL_CHECK_PASS")
	quit()

func _play_route(route: int, catalog: Dictionary) -> String:
	var path := "user://__qa_apartment_parcel_%d_%d.json" % [OS.get_process_id(), route]
	session.save_manager.set_isolated_save_path(path)
	session.start_new_chapter(false)
	if not expect(session.apartment_case_status().is_empty(), "prologue gates the apartment case"):
		return ""
	var old: Dictionary = session.save_manager.migrate_save({
		"version": 1, "scene": "city", "flags": {"day": 2}, "open_world_mode": true,
		"open_world_district": 7, "city_case": POST_FESTIVAL,
	})
	old.erase("apartment_case_progress")
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(old))
	if not expect(session.continue_from_save(path), "old save opens without a parcel field"):
		return ""
	await scene_changed
	var start: String = catalog["start_step"]
	var remote: Dictionary = session.submit_apartment_case_step(start, &"concierge", 0)
	if not expect(not remote.get("ok", false), "outdoor 07 cannot submit an indoor step"):
		return ""
	session.enter_station_residence()
	await scene_changed
	await frames(6)
	var home: Node = current_scene
	if not expect(home.scene_file_path == session.STATION_RESIDENCE, "normal 07 entrance opens the original residence"):
		return ""
	remote = session.submit_apartment_case_step(start, &"concierge", 0)
	if not expect(not remote.get("ok", false), "wrong indoor location cannot submit a step"):
		return ""
	var dialogue := await _open_step()
	if dialogue == null:
		return ""
	var before: Dictionary = session.city_calendar.snapshot()
	var position: Vector3 = home.puppet.position
	Input.action_press(&"move_forward")
	home._physics_process(0.05)
	home._process(Calendar.SECONDS_PER_MINUTE + 0.1)
	await frames(5)
	Input.action_release(&"move_forward")
	if not expect(not home.puppet.controls_enabled and home.puppet.position.distance_to(position) < 0.1
			and session.city_calendar.snapshot() == before, "dialogue locks movement and pauses city time"):
		return ""
	_send_action(&"pause")
	if not expect(await until(func() -> bool: return home.parcel_dialogue == null and home.puppet.controls_enabled, 16)
			and session.apartment_case_progress.is_empty(), "Esc closes the offer without committing"):
		return ""
	home._process(Calendar.SECONDS_PER_MINUTE + 0.1)
	if not expect(_minute() > _minute_from(before), "the city clock resumes in the 07 residence"):
		return ""
	dialogue = await _open_step()
	if dialogue == null:
		return ""
	_commit(dialogue, 0)
	if failures:
		return ""

	dialogue = await _open_step()
	if dialogue == null:
		return ""
	var fork: Dictionary = session.apartment_case_status()
	await shot("parcel-choice-%d" % route)
	_commit(dialogue, route)
	if failures:
		return ""
	var saved: Dictionary = session.apartment_case_progress.duplicate(true)
	var stale: Dictionary = session.submit_apartment_case_step(fork["id"], &"parcel", 1 - route)
	if not expect(not stale.get("ok", false) and await _place_at_marker(&"entry"), "stale counter choice rejected and exit reachable"):
		return ""
	press_interact()
	await scene_changed
	if not expect(session.continue_from_save(path), "the parcel choice survives leaving and reloading"):
		return ""
	await scene_changed
	if not expect(session.apartment_case_progress == saved and session.city_case_progress == POST_FESTIVAL,
			"the selected branch and completed festival remain independent"):
		return ""
	session.enter_station_residence()
	await scene_changed
	await frames(5)
	home = current_scene

	var status: Dictionary = session.apartment_case_status()
	var hours: Array = status["step"].get("availability", [])
	if not hours.is_empty():
		if not await _check_evening(hours, path):
			return ""
		dialogue = await _open_step()
		if dialogue == null:
			return ""
		_commit(dialogue, 0)
		if failures:
			return ""
	status = session.apartment_case_status()
	if not expect(not status["ready"] and int(status["next_day"]) > session.city_calendar.day_offset,
			"the follow-up remains gated until a later calendar day"):
		return ""
	if not await _check_overnight():
		return ""
	dialogue = await _open_step()
	if dialogue == null:
		return ""
	var finish: Dictionary = session.apartment_case_status()
	var reply := _commit(dialogue, 0)
	if failures:
		return ""
	saved = session.apartment_case_progress.duplicate(true)
	if not expect(session.continue_from_save(path), "reload the final parcel result"):
		return ""
	await scene_changed
	if not expect(session.apartment_case_progress == saved and session.apartment_case_status().is_empty()
			and session.city_case_progress == POST_FESTIVAL, "completion and the existing festival survive reload"):
		return ""
	session.enter_station_residence()
	await scene_changed
	home = current_scene
	var finish_marker := StringName(finish["step"]["marker"])
	if not await _place_at_marker(finish_marker):
		return ""
	var wallet: int = session.trade.credits
	press_interact()
	await frames(5)
	stale = session.submit_apartment_case_step(finish["id"], finish_marker, 0)
	if not expect(not stale.get("ok", false) and home.parcel_dialogue == null and wallet == session.trade.credits,
			"the completed parcel cannot be opened again or pay twice"):
		return ""
	session.save_manager.delete_save(path)
	return reply

func _check_evening(hours: Array, path: String) -> bool:
	var home: Node = current_scene
	var status: Dictionary = session.apartment_case_status()
	if not expect(not status["ready"] and status["next_minute"] == int(hours[0]) and not home._neighbor_spot.visible,
		"daytime shows the next shift and the evening neighbor is visibly away"):
		return false
	if not await _place_at_marker(&"parcel"):
		return false
	press_interact()
	await frames(5)
	if not expect(home.parcel_dialogue == null and home._message.text.contains(Calendar.clock_label(hours[0])),
			"the delivery cabinet repeats the next shift time"):
		return false
	var until_close: int = posmod(int(hours[1]) - session.city_calendar.minute, Calendar.MINUTES_PER_DAY)
	session.advance_city_time(until_close)
	var missed: Dictionary = session.apartment_case_status()
	if not expect(not missed["ready"] and missed["next_day"] == session.city_calendar.day_offset + 1,
			"at closing time the next shift moves to tomorrow"):
		return false
	if not await _place_at_marker(&"desk"):
		return false
	press_interact()
	await frames(5)
	var desk: Control = home.parcel_dialogue
	if not expect(is_instance_valid(desk) and desk.options.size() == 2, "the desk offers an optional wait"):
		return false
	var before: Dictionary = session.city_calendar.snapshot()
	var progress: Dictionary = session.apartment_case_progress.duplicate(true)
	desk.select(1)
	if not expect(home.parcel_dialogue == null and session.city_calendar.snapshot() == before,
			"doing other things closes the desk without spending time"):
		return false
	press_interact()
	await frames(5)
	desk = home.parcel_dialogue
	session.save_manager.set_isolated_save_path(path + "/missing.json")
	desk.select(0)
	session.save_manager.set_isolated_save_path(path)
	if not expect(not desk.options.is_empty() and session.city_calendar.snapshot() == before,
			"failed wait rolls back and keeps both options available"):
		return false
	desk.select(0)
	var waited: bool = session.city_calendar.day_offset == missed["next_day"] \
		and session.city_calendar.minute == int(hours[0]) and session.apartment_case_status()["ready"]
	desk.close()
	await frames(5)
	if not expect(home._neighbor_spot.visible, "the evening neighbor appears at the start of his shift"):
		return false
	await shot("parcel-evening-wait")
	return expect(waited and session.apartment_case_progress == progress,
		"confirming the wait goes to the next shift without committing the encounter")

func _check_overnight() -> bool:
	var home: Node = current_scene
	if not await _place_at_marker(&"lift_up"):
		return false
	press_interact()
	await frames(8)
	if not expect(home.puppet.position.y > 2.8, "the lift still goes upstairs"):
		return false
	if not await _place_at_marker(&"storage"):
		return false
	press_interact()
	await frames(5)
	if not expect(is_instance_valid(home.storage_ui) and not home.puppet.controls_enabled, "the storage UI still opens"):
		return false
	var snapshot: Dictionary = session.city_calendar.snapshot()
	home._process(Calendar.SECONDS_PER_MINUTE + 0.1)
	_send_action(&"pause")
	if not expect(await until(func() -> bool: return home.storage_ui == null and home.puppet.controls_enabled, 16)
			and session.city_calendar.snapshot() == snapshot, "storage pauses the clock and restores controls on close"):
		return false
	if not await _place_at_marker(&"rest"):
		return false
	press_interact()
	await frames(8)
	if not expect(is_instance_valid(home.parcel_dialogue), "the bed opens the return summary before resting"):
		return false
	home.parcel_dialogue.select(0)
	if not expect(session.apartment_case_status()["ready"], "bed rest advances to the follow-up day"):
		return false
	home.parcel_dialogue.close()
	if not await _place_at_marker(&"lift_down"):
		return false
	press_interact()
	await frames(8)
	return expect(home.puppet.position.y < 1.0, "the lift still returns to the lobby")

func _check_faculty() -> bool:
	session.apartment_case_progress.clear()
	session.current_open_district = 8
	session.change(FACULTY_HOME)
	await scene_changed
	await frames(6)
	var home: Node = current_scene
	if not await _place_at_marker(&"concierge"):
		return false
	press_interact()
	await frames(5)
	if not expect(home.parcel_dialogue == null and home._message.text.contains("门廊的邮件槽"), "08 keeps its own neighbor interaction"):
		return false
	var invalid: Dictionary = session.submit_apartment_case_step(session.apartment_case_status()["id"], &"concierge", 0)
	if not expect(not invalid.get("ok", false), "08 cannot advance the original 07 case"):
		return false
	if not await _place_at_marker(&"listing"):
		return false
	press_interact()
	await frames(5)
	return expect(is_instance_valid(home.storage_ui), "08 still opens its property listing")

func _open_step() -> Control:
	var status: Dictionary = session.apartment_case_status()
	var marker := StringName(status["step"]["marker"])
	if not await _place_at_marker(marker):
		return null
	var home: Node = current_scene
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(home.parcel_dialogue), 16),
			"E opens parcel step " + str(status["id"])):
		return null
	return home.parcel_dialogue

func _place_at_marker(id: StringName) -> bool:
	var home: Node = current_scene
	var at: Marker3D = home.get_marker(id)
	if not expect(is_instance_valid(at), "marker exists: " + str(id)):
		return false
	home.puppet.recover_platform(at.global_position + Vector3.UP * 0.075)
	await frames(6)
	var point: Array = home._nearest_interaction()
	return expect(not point.is_empty() and point[0] == id, "reached the interaction at " + str(id))

func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)

func _minute() -> int:
	return _minute_from(session.city_calendar.snapshot())

func _minute_from(snapshot: Dictionary) -> int:
	return int(snapshot["day"]) * Calendar.MINUTES_PER_DAY + int(snapshot["minute"])

func _commit(dialogue: Control, index: int) -> String:
	var status: Dictionary = session.apartment_case_status()
	var choice: Dictionary = status["step"]["choices"][index]
	var clock := _minute()
	var wallet: int = session.trade.credits
	dialogue.select(index)
	var reply: String = dialogue.reply
	expect(reply.contains(choice["reply"]) and _minute() - clock == int(choice["minutes"])
		and session.trade.credits - wallet == int(choice.get("credits", 0)),
		"submitted " + str(status["id"]) + " with expected reply, time and reward")
	dialogue.close()
	return reply
