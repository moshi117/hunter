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
	if not await inspect_faculty_home():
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
	if not expect(is_instance_valid(residence.parcel_dialogue) and residence.parcel_dialogue.speaker_label.text.contains("岩濑"),
			"E opens the current concierge conversation in the furnished lobby"):
		return
	await shot("07-lobby")
	residence.parcel_dialogue.close()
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
	if not await check_cold_chain_route():
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(checkpoint))
	print("CITY_INTEGRATION_OK")
	quit()

func inspect_faculty_home() -> bool:
	var home_id := "d08_faculty_home"
	var door: Vector3 = current_scene.Layout.RESIDENCE_DOOR
	var original_bank: int = session.housing.bank
	var original_wallet: int = session.trade.credits
	if not expect(await place(door), "District 08 residence door is reachable"):
		return false
	press_interact()
	await scene_changed
	await frames(5)
	var home := current_scene
	if not expect(home.property_id == home_id and not session.housing.owns(home_id), "E opens a separate 3D faculty flat for viewing"):
		return false
	await shot("08-faculty-porch")
	if not expect(await place(home.get_marker(&"storage").global_position), "faculty flat has a walkable wardrobe area"):
		return false
	press_interact()
	await frames(4)
	if not expect(not is_instance_valid(home.storage_ui) and session.housing.bank == original_bank,
			"showing the room does not let visitors use storage or spend money"):
		return false
	if not expect(await place(home.get_marker(&"desk").global_position), "faculty flat has a walkable window study"):
		return false
	await shot("08-faculty-study")
	if not expect(await place(home.get_marker(&"listing").global_position), "grounded at the house listing"):
		return false
	press_interact()
	await frames(5)
	if not expect(is_instance_valid(home.purchase_button) and not home.purchase_button.disabled,
			"the listing exposes a separate purchase confirmation"):
		return false
	await shot("08-faculty-sale")
	home.purchase_button.pressed.emit()
	await frames(4)
	var saved: Dictionary = session.save_manager.load_from()
	if not expect(session.housing.owns(home_id) and session.housing.bank == original_bank - 2600000
			and session.trade.credits == original_wallet and home_id in saved["rpg"]["housing"]["owned"],
			"purchase takes the listing price from the bank, keeps cash untouched and saves title"):
		return false
	if not expect(await place(home.get_marker(&"storage").global_position), "return to the same wardrobe after purchase"):
		return false
	press_interact()
	await frames(4)
	if not expect(is_instance_valid(home.storage_list) and is_instance_valid(home.storage_ui), "owners can open faculty storage"):
		return false
	home.storage_list.select(0)
	home.storage_list.item_selected.emit(0)
	home.stow_button.pressed.emit()
	if not expect(session.housing.stored_items(home_id)["taiyaki"]["qty"] == 1
			and session.housing.stored_items(session.STATION_HOME).is_empty(),
			"the two homes have independent cabinets"):
		return false
	home.take_button.pressed.emit()
	home._close_storage()
	if not expect(await place(home.get_marker(&"entry").global_position), "grounded at the faculty exit"):
		return false
	press_interact()
	await scene_changed
	await frames(5)
	return expect(current_scene.hub.district_id == 8 and current_scene.puppet.global_position.distance_to(door) < 2.0,
		"exit returns to the same District 08 doorway")

func check_cold_chain_route() -> bool:
	if not await ride(4, true):
		return false
	if not expect(await until(func() -> bool: return current_scene.puppet.is_on_floor(), 38),
		"District 04 arrives on a walkable station forecourt"):
		return false
	await shot("04-station")
	if not expect(await place(Vector3(-15.7, 0.04, -13.0)), "the receiving hall's apron is walkable"):
		return false
	await shot("04-cold-chain")
	var dialogue: Node = await at_activity("cold_intake")
	if dialogue == null:
		return false
	var before: int = session.trade.quantity("chilled_fruit_box")
	dialogue.select(1)
	if not expect(session.trade.quantity("chilled_fruit_box") == before + 1
		and session.city_activity_status("cold_intake")["code"] == "done", "cold-chain intake grants one box and records daily checkout"):
		return false
	await shot("04-intake")
	dialogue.close()
	# 上午办完验收，按摊位时间搭车前往十五区签收。
	var opening: int = CityLife.activity("supply")["opens"]
	session.advance_city_time(maxi(0, opening - session.city_calendar.minute))
	if not await ride(15, true):
		return false
	dialogue = await at_activity("supply")
	if dialogue == null:
		return false
	var wallet: int = session.trade.credits
	dialogue.select(2)
	var completed := expect(session.trade.quantity("chilled_fruit_box") == before and session.trade.credits == wallet + 220,
		"fresh cargo delivered in District 15 advances the supply job and pays the wallet")
	dialogue.close()
	return completed
