extends "res://tools/qa/check_city_life.gd"

const Case := preload("res://world/city_case.gd")
const SLOT := 2
const RECEIPTS_PATH := "res://data/world/festival_receipt_display.json"

var using_production_case := false

func _run() -> void:
	var catalog_path := Case.DATA_PATH
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--case-data="):
			catalog_path = arg.trim_prefix("--case-data=")
	session = root.get_node("GameSession")
	if not expect(not FileAccess.file_exists(session.save_manager.slot_path(SLOT)),
			"manual QA slot is empty; use an isolated APPDATA directory"):
		return
	using_production_case = catalog_path == Case.DATA_PATH
	var catalog := Case.load_catalog(catalog_path)
	if not expect(not catalog.is_empty(), "festival data loads at " + catalog_path):
		return
	session.city_case_catalog = catalog
	var endings: Array[String] = []
	for route in range(2):
		var reply: String = await _play_route(catalog, route)
		if failures:
			return
		endings.append(reply)
	expect(endings[0] != endings[1], "the two routes lead to distinct next-day replies")
	if not failures:
		print("FESTIVAL_RUNTIME_CHECK_PASS")
		quit()

func _play_route(catalog: Dictionary, route: int) -> String:
	var checkpoint: String = "user://__qa_festival_runtime_%d_%d.json" % [OS.get_process_id(), route]
	session.save_manager.set_isolated_save_path(checkpoint)
	session.start_new_chapter(false)
	var status: Dictionary = session.city_case_status()
	if not expect(status.is_empty(), "prologue hides the case"):
		return ""
	var old: Dictionary = session.save_manager.migrate_save(
		{"version": 1, "scene": "city", "flags": {"day": 2}, "open_world_mode": true, "open_world_district": 7})
	old.erase("city_case")
	FileAccess.open(checkpoint, FileAccess.WRITE).store_string(JSON.stringify(old))
	if not expect(session.continue_from_save(checkpoint), "a post-prologue save without case progress loads"):
		return ""
	await scene_changed
	await frames(5)
	var start: String = catalog["start_step"]
	if not expect(_trace_case_pin(start), "M can track the initial 07 district pin"):
		return ""

	var dialogue: Control = await _open_current()
	if dialogue == null:
		return ""
	var before: Dictionary = session.city_calendar.snapshot()
	dialogue.close()
	if not expect(session.city_case_progress.is_empty() and before == session.city_calendar.snapshot(),
			"closing the offer spends no time and leaves the case untouched"):
		return ""
	dialogue = await _open_current()
	if dialogue == null:
		return ""
	var cash_before: int = session.trade.credits
	var invalid_path := checkpoint + "/missing.json"
	session.save_manager.set_isolated_save_path(invalid_path)
	dialogue.select(0)
	session.save_manager.set_isolated_save_path(checkpoint)
	if not expect(not dialogue.options.is_empty() and before == session.city_calendar.snapshot()
			and session.city_case_progress.is_empty() and session.trade.credits == cash_before,
			"failed save rolls back and leaves the same choice available"):
		return ""
	_commit(dialogue, 0)
	if failures:
		return ""
	if not expect(current_scene.hub.tracked_pin_id.is_empty() and not _has_case_pin(start),
			"submitting removes the previous pin and tracking"):
		return ""
	if not await _travel_to_target():
		return ""

	dialogue = await _open_current()
	if dialogue == null:
		return ""
	var fork: String = session.city_case_status()["id"]
	_commit(dialogue, route)
	if failures:
		return ""
	var saved_state: Dictionary = session.city_case_progress.duplicate(true)
	var duplicate: Dictionary = session.submit_city_case_step(fork, 1 - route)
	if not expect(not duplicate.get("ok", false) and session.city_case_progress == saved_state,
			"stale branch submission cannot change the selected route"):
		return ""
	var saved: bool = session.save_to_slot(SLOT, true, 4, current_scene.puppet.global_position) == OK
	if not expect(saved and session.load_from_slot(SLOT), "the chosen route can reload from a manual slot"):
		return ""
	await scene_changed
	await frames(5)
	if not expect(session.city_case_progress == saved_state, "manual reload preserves the branch choice"):
		return ""
	if not await _travel_to_target():
		return ""

	dialogue = await _open_current()
	if dialogue == null:
		return ""
	# 在午夜前提交，确保等到的是结算后的次日。
	session.city_calendar.wait_minutes(Calendar.MINUTES_PER_DAY - session.city_calendar.minute - 1)
	var starting_day: int = session.city_calendar.day_offset
	var handoff_status: Dictionary = session.city_case_status()
	var handoff_id: String = handoff_status["id"]
	var handoff_minutes: int = handoff_status["step"]["choices"][0]["minutes"]
	_commit(dialogue, 0)
	if failures:
		return ""
	if using_production_case:
		if not await _verify_receipt(handoff_id, route):
			return ""
		var receipt_title: String = current_scene._receipt_title.text
		if not expect(session.continue_from_save(checkpoint), "the completed handoff can reload in District 15"):
			return ""
		await scene_changed
		await frames(5)
		if not expect(current_scene._receipt_title.text == receipt_title, "returning to the district restores the visible route receipt"):
			return ""
	status = session.city_case_status()
	var expected_day := starting_day + 1 + int(handoff_minutes > 0)
	if not expect(not status["ready"] and status["available_day"] == expected_day and not _has_case_pin(status["id"]),
			"the next-day gate uses the day after the handoff settles"):
		return ""
	if not await ride(int(status["district"]), true):
		return ""
	var early: Dictionary = session.submit_city_case_step(status["id"], 0)
	if not expect(not early.get("ok", false) and not _has_case_pin(status["id"]),
			"visiting the follow-up district early gives no case pin and no reward"):
		return ""
	var hub: Node = current_scene.hub
	hub.open_map(current_scene.puppet)
	var wait: Button = button_at(hub.map_layer, "等到回访日")
	if not expect(is_instance_valid(wait), "M shows a wait action for the follow-up date"):
		return ""
	wait.pressed.emit()
	hub = current_scene.hub
	hub.close_map()
	if not expect(session.city_calendar.day_offset == expected_day, "map waiting uses the existing calendar"):
		return ""
	if not expect(_trace_case_pin(status["id"]), "the follow-up becomes trackable when its day begins"):
		return ""
	dialogue = await _open_current()
	if dialogue == null:
		return ""
	var finish: String = session.city_case_status()["id"]
	var finish_choice: Dictionary = session.city_case_status()["step"]["choices"][0]
	var wallet: int = session.trade.credits
	var contact: String = finish_choice.get("bond_id", "")
	var bond: int = session.bonds.points.get(contact, 0)
	saved_state = session.city_case_progress.duplicate(true)
	before = session.city_calendar.snapshot()
	session.save_manager.set_isolated_save_path(invalid_path)
	dialogue.select(0)
	session.save_manager.set_isolated_save_path(checkpoint)
	if not expect(not dialogue.options.is_empty() and session.city_case_progress == saved_state
			and session.city_calendar.snapshot() == before and session.trade.credits == wallet
			and int(session.bonds.points.get(contact, 0)) == bond,
			"failed final save preserves time, progress, credits and bond"):
		return ""
	var reply := _commit(dialogue, 0)
	if failures:
		return ""
	saved_state = session.city_case_progress.duplicate(true)
	if not expect(session.continue_from_save(checkpoint), "the completed case reloads from autosave"):
		return ""
	await scene_changed
	await frames(5)
	duplicate = session.submit_city_case_step(finish, 0)
	if not expect(session.city_case_progress == saved_state and session.city_case_status().is_empty()
			and not duplicate.get("ok", false) and not _has_case_pin(finish),
			"autosave keeps the case finished without a repeat reward or marker"):
		return ""
	session.delete_slot(SLOT)
	session.save_manager.delete_save(checkpoint)
	return reply

func _verify_receipt(step_id: String, route: int) -> bool:
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECEIPTS_PATH))
	if not expect(catalog is Dictionary and catalog["routes"].has(step_id), "the local receipt has a record for the chosen route"):
		return false
	var expected: Dictionary = catalog["routes"][step_id]
	var scene := current_scene
	var old_wallet: int = session.trade.credits
	if not expect(scene._receipt_title.text == expected["title"]
		and scene._receipt_paper.albedo_color.is_equal_approx(Color.html(expected["color"])),
		"submitting the handoff changes the actual receipt stand in the scene"):
		return false
	if not expect(await place(scene.RECEIPT_POINT), "the receipt stand can be reached on foot"):
		return false
	await shot("festival-stand-%d" % route)
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(scene.hub.street_dialogue), 32)
		and scene.hub.street_dialogue.text_label.text == expected["line"], "E opens the correct route record at the stand"):
		return false
	await shot("festival-receipt-%d" % route)
	scene.hub.street_dialogue.close()
	return expect(session.trade.credits == old_wallet, "reading the receipt does not grant another reward")

func _has_case_pin(step_id: String) -> bool:
	for pin: Dictionary in current_scene.hub._build_map_pins():
		if pin.get("id", "") == Case.PIN_PREFIX + step_id:
			return true
	return false

func _trace_case_pin(step_id: String) -> bool:
	if not _has_case_pin(step_id):
		return false
	var hub: Node = current_scene.hub
	hub.open_map(current_scene.puppet)
	var trace: Button = button_at(hub.map_layer, "追踪补给交接")
	if not is_instance_valid(trace):
		return false
	trace.pressed.emit()
	return hub.tracked_pin_id == Case.PIN_PREFIX + step_id and not hub.is_map_open()

func _open_current() -> Control:
	var status: Dictionary = session.city_case_status()
	if "--walk" in OS.get_cmdline_user_args():
		if not await _walk_to_case(status["position"], int(status["district"])):
			return null
	elif not expect(await place(status["position"]), "stood on " + str(status["id"])):
		return null
	press_interact()
	var hub: Node = current_scene.hub
	if not expect(await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 32), "E opens " + str(status["id"])):
		return null
	var dialogue: Control = hub.street_dialogue
	if not expect(dialogue.speaker_label.text == status["step"]["speaker"]
			and dialogue.options.size() == status["step"]["choices"].size(), "the current step shows its own speaker and choices"):
		return null
	return dialogue

func _walk_to_case(target: Vector3, district_id: int) -> bool:
	var pawn: CharacterBody3D = current_scene.puppet
	if pawn.global_position.distance_to(target) < 0.75:
		return true
	var route: Array[Vector3] = []
	if district_id == 7:
		route.assign([Vector3(4.8, 0, 45.8), Vector3(-18, 0, 46.5), Vector3(-33, 0, 53.5)])
	elif district_id == 4:
		route.assign([Vector3(0.3, 0, 12.8), Vector3(-5, 0, -9.0)])
	elif district_id == 15:
		route.assign([Vector3(5.5, 0, 28.4), Vector3(16.3, 0, 35.4)])
	route.append(target)
	for point in route:
		if not await walk_to(point):
			return false
	return true

func _travel_to_target() -> bool:
	var status: Dictionary = session.city_case_status()
	var destination: int = status["district"]
	var hub: Node = current_scene.hub
	hub.open_map(current_scene.puppet)
	var rail: Button = button_at(hub.map_layer, "乘车去 %02d 区" % destination)
	if not expect(is_instance_valid(rail), "M shows the next destination %02d" % destination):
		return false
	var before := _minute()
	rail.pressed.emit()
	await scene_changed
	await frames(5)
	return expect(current_scene.hub.district_id == destination and _minute() - before == CityLife.RAIL_MINUTES
		and _has_case_pin(status["id"]), "travel charges rail time and reveals the current step in the destination")

func _minute() -> int:
	return session.city_calendar.day_offset * Calendar.MINUTES_PER_DAY + session.city_calendar.minute

func _commit(dialogue: Control, index: int) -> String:
	var status: Dictionary = session.city_case_status()
	var choice: Dictionary = status["step"]["choices"][index]
	var before := _minute()
	var wallet: int = session.trade.credits
	var person: String = choice.get("bond_id", "")
	var favor: int = session.bonds.points.get(person, 0)
	dialogue.select(index)
	var reply: String = dialogue.reply
	expect(reply.contains(choice["reply"]) and _minute() - before == int(choice["minutes"])
		and session.trade.credits - wallet == int(choice.get("credits", 0))
		and int(session.bonds.points.get(person, 0)) - favor == int(choice.get("bond", 0)),
		"submitting %s saves the expected reply, time, credits and bond" % status["id"])
	dialogue.close()
	return reply
