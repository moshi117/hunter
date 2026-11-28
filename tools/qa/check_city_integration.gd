extends "res://tools/qa/check_city_life.gd"

func _run() -> void:
	if play_only:
		await super()
		return

	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	var checkpoint := "user://__qa_city_integration_%d.json" % OS.get_process_id()
	session.save_manager.set_isolated_save_path(checkpoint)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
		"city_life_demo", "学园都市的一天")
	session.open_district(7)
	await scene_changed
	await frames(5)
	if not await ride(8, true):
		return
	var hub: Node = current_scene.hub
	if not expect(await until(func() -> bool: return current_scene.puppet.is_on_floor(), 38) and session.is_anchor_unlocked("d08_station"), "District 08 arrives at a walkable station"):
		return
	await shot("08-station")
	if not expect(await place(Vector3(-5.1, 0.08, 10.0)), "District 08 old street has walkable ground at the shop"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(hub.rpg.panel), 32), "E opens the old-street shop"):
		return
	var change: Dictionary = session.exchange_goods(8, "taiyaki", "day", "clear", true)
	if not expect(change["ok"] and session.trade.quantity("taiyaki") == 1, "street trade purchases a delivery to take home"):
		return
	await shot("08-trade")
	hub.rpg.close()
	var stored_state: Dictionary = session.save_manager.load_from()
	if not expect(int(stored_state["open_world_district"]) == 8, "District 08 survives save migration"):
		return
	if not await ride(7, true):
		return
	if not expect(await place(session.HOME_ENTRANCE), "apartment entrance sits on a walkable District 07 sidewalk"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return current_scene != null and current_scene.scene_file_path == session.STATION_RESIDENCE),
			"E opens the furnished residence"):
		return
	var residence := current_scene
	if not expect(await place(residence.get_marker(&"concierge").global_position), "the apartment has a walkable concierge lobby"):
		return
	press_interact()
	await frames(4)
	if not expect(residence._message.text.contains("久世先生"), "E opens the concierge greeting"):
		return
	await shot("07-lobby")
	if not expect(await place(residence.get_marker(&"lift_up").global_position), "grounded at the lift"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return residence.puppet.global_position.y > 2.8), "the lift reaches the upper floor"):
		return
	if not expect(await place(residence.get_marker(&"storage").global_position), "grounded at the upstairs cabinet"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(residence.storage_ui), 32), "E opens indoor storage"):
		return
	residence.storage_list.select(0)
	residence.storage_list.item_selected.emit(0)
	residence.stow_button.pressed.emit()
	if not expect(session.trade.quantity("taiyaki") == 0
		and session.housing.stored_items(session.STATION_HOME)["taiyaki"]["qty"] == 1, "deposit transfers the bought item to persistent cabinet"):
		return
	await shot("07-cabinet")
	residence.take_button.pressed.emit()
	if not expect(session.trade.quantity("taiyaki") == 1 and session.housing.stored_items(session.STATION_HOME).is_empty(),
			"withdrawal delivers the item back to the wallet inventory"):
		return
	residence._close_storage()
	if not expect(await place(residence.get_marker(&"rest").global_position), "grounded at the bed"):
		return
	press_interact()
	await frames(5)
	if not expect(session.city_calendar.minute == 420, "sleep advances the city clock to the next morning"):
		return
	if not expect(await place(residence.get_marker(&"lift_down").global_position), "grounded at the upstairs lift"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return residence.puppet.global_position.y < 2.0), "lift returns to ground level"):
		return
	if not expect(await place(residence.get_marker(&"entry").global_position), "grounded at the lobby exit"):
		return
	press_interact()
	await scene_changed
	await frames(5)
	if not expect(current_scene.hub.district_id == 7 and current_scene.puppet.global_position.distance_to(session.HOME_ENTRANCE) < 2.0,
			"return to a safe point beside the District 07 home entrance"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(checkpoint))
	print("CITY_INTEGRATION_OK")
	quit()
