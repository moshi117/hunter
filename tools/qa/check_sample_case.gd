extends "res://tools/qa/check_city_life.gd"

const Sample := preload("res://world/sample_case.gd")
var save_path := "user://__qa_sample_case_%d.json" % OS.get_process_id()

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}}, "sample_test", "Sample case QA")
	await visit(7)
	if not expect(session.city_life_unlocked() and session.sample_case_targets().is_empty(), "prologue ends at 13:30, before the one-off class"):
		return
	session.enter_station_residence()
	await scene_changed
	await frames(6)
	if not await neighbor("hint"):
		return
	session.exit_station_residence()
	await scene_changed
	await frames(6)
	advance_to(870)
	if not await step("lesson", 1):
		return
	if not expect(session.sample_case_targets().size() == 3, "three independent investigation sites"):
		return
	current_scene.hub.open_map(current_scene.puppet)
	var field := current_scene.hub.map_layer.find_child("SampleCaseDestinations", true, false) as OptionButton
	if not expect(field != null and field.item_count == 3, "map lists all three open clues across districts"):
		return
	await capture_case("sample-case-navigation")
	current_scene.hub.close_map()

	if not await step("evidence_07") or not await step("evidence_04"):
		return
	if not expect(session.sample_case_targets().is_empty() and session.sample_case_progress["evidence"].size() == 2,
			"two clues suffice and the 18:30 lock remains in place"):
		return
	advance_to(1110)
	if not expect(session.city_calendar.minute == 1110 and session.sample_case_targets().size() == 4, "18:30 opens all handoff sites"):
		return
	var before: Dictionary = session.sample_case_progress.duplicate(true)
	session.sample_case_progress["evidence"] = ["evidence_04"]
	if not await step("evidence_11"):
		return
	if not expect(session.sample_case_targets().has("route_b"), "the public classroom evidence is optional"):
		return
	for route: String in ["route_a_15", "route_a_11", "route_b", "route_c", "fallback"]:
		var flags: Dictionary = session.chapter_state["flags"].duplicate(true)
		var encounters: Array = session.cleared_encounters.duplicate()
		var stats: Dictionary = session.last_mission_stats.duplicate(true)
		session.sample_case_progress = before.duplicate(true)
		session.city_calendar.restore({"day": 2 if route != "fallback" else 3, "minute": 1110 if route != "fallback" else 420})
		if not await step(route):
			return
		if route == "route_c":
			if not await combat():
				return
		var ending: String = route.trim_prefix("route_").left(1) if route != "fallback" else "late"
		if not expect(session.sample_case_progress["result"] == ending and session.chapter_state["flags"] == flags
				and session.cleared_encounters == encounters and session.last_mission_stats == stats, "resolved %s without changing prologue state or stats" % route):
			return
		if session.city_calendar.day_offset < 3:
			session.advance_city_time(1440 + 450 - session.city_calendar.minute)
		if not expect(not session.submit_sample_step(route)["ok"] and session.sample_case_targets() == ["followup"],
				"settlement is final and festival opening exposes the callback"):
			return
		if not await step("followup"):
			return
		if not expect(not session.sample_public_summary("shiramine_shiori").is_empty()
				and session.sample_public_summary("misaka_mikoto").is_empty()
				and (not session.sample_public_summary("aihara").is_empty()) == (ending == "a"),
				"the AI summary reaches only witnesses"):
			return
		var entries: int = session.bonds.get_events("shiramine_shiori").size()
		if not expect(not session.submit_sample_step("followup")["ok"] and session.bonds.get_events("shiramine_shiori").size() == entries, "repeat settlement cannot grant favor"):
			return
		if not expect(session.continue_from_save(save_path), "reload after the callback"):
			return
		await scene_changed
		await frames(6)
		if not expect(session.sample_case_progress["followup"] and session.sample_case_progress["method"] == 1
				and session.sample_case_progress["result"] == ending, "route, method and callback persist"):
			return
		if route == "fallback":
			session.enter_station_residence()
			await scene_changed
			await frames(6)
			if not await neighbor("neighbor"):
				return
	if not expect(Sample.targets({}, 3, 480) == ["fallback"] and Sample.targets({}, 4, 480).is_empty(),
		"skipping the whole night offers opening-day recovery"):
		return
	session.save_manager.delete_save(save_path)
	print("SAMPLE_CASE_CHECK_OK")
	quit()

func capture_case(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 190:
		await RenderingServer.frame_post_draw
	await shot(name)

func visit(district: int) -> void:
	session.open_district(district)
	await scene_changed
	await frames(6)

func advance_to(minute: int) -> void:
	session.advance_city_time(minute - session.city_calendar.minute)

func neighbor(phase: String) -> bool:
	var residence := current_scene
	var point: Marker3D = residence.get_marker(&"neighbor_day")
	if not expect(await place(point.global_position), "neighbor interaction is reachable"):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(residence.parcel_dialogue), 40)
			and session.sample_neighbor_phase() == phase, "E opens the correct apartment conversation"):
		return false
	var dialogue: Node = residence.parcel_dialogue
	dialogue.select(0)
	var ok := expect(session.sample_case_progress.get(phase, false), "recorded apartment conversation")
	dialogue.close()
	return ok

func step(id: String, index: int = 0) -> bool:
	var point := Sample.point(id)
	if int(point["district"]) != session.current_open_district:
		await visit(point["district"])
	var scene := current_scene
	var spot: Vector3 = point["pos"]
	if not expect(await place(spot), "grounded at " + id):
		return false
	scene.hub._sync_city_clock()
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(scene.hub.street_dialogue), 40),
			"E opens the live " + id + " interaction"):
		return false
	var dialogue: Node = scene.hub.street_dialogue
	var options: Array = dialogue.options
	if not expect(index < options.size() and options[index]["label"] == point["options"][index], "correct choice for " + id):
		return false
	if id == "lesson":
		await capture_case("sample-case-lesson")
	dialogue.select(index)
	if id == "route_c":
		await scene_changed
		await frames(6)
		return true
	var ok := expect(not dialogue.reply.is_empty(), "transaction succeeded for " + id)
	dialogue.close()
	return ok

func combat() -> bool:
	var warehouse := current_scene
	if not expect(session.sample_encounter_active and warehouse.checkpoint_zone_index == 3 and not session.mission,
			"C reuses only the last warehouse arena"):
		return false
	warehouse.leave()
	await scene_changed
	await frames(6)
	if not expect(session.continue_from_save(save_path), "reload pending warehouse route"):
		return false
	await scene_changed
	await frames(6)
	if not expect(session.sample_case_targets() == ["route_c"], "reload keeps the chosen route"):
		return false
	if not await step("route_c"):
		return false
	warehouse = current_scene
	if not expect(warehouse.trigger_zone(3), "warehouse short fight spawns its real opponents"):
		return false
	for guard: Node in warehouse.opponents.duplicate():
		guard.apply_takedown(10000, Vector3.RIGHT)
	if not expect(warehouse.phase == 1, "warehouse opponents unlock extraction"):
		return false
	warehouse.fighter.recover_platform(warehouse.exit_point)
	warehouse.finish()
	if not expect(warehouse.phase == 2, "warehouse extraction settles the route"):
		return false
	warehouse.leave()
	await scene_changed
	await frames(6)
	return expect(current_scene.hub.district_id == 11, "return from the short fight to the logistics port")
