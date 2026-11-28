extends "res://tools/qa/check_city_life.gd"

const Journal := preload("res://world/city_journal.gd")
const JOURNAL_THRESHOLD := 3
var save_path := "user://__qa_city_demo_%d.json" % OS.get_process_id()

func _run() -> void:
	session = root.get_node("GameSession")
	session.save_manager.set_isolated_save_path(save_path)
	session.start_new_chapter()
	await scene_changed
	await frames(6)
	if not await complete_prologue():
		return
	var alerts: Array[String] = Journal.completed_entries(session)
	if not expect(alerts.is_empty() and not session.archive_city_journal(0)["ok"], "clean free-roam begins with a genuinely empty journal"):
		return

	if not await ride(7, true):
		return
	var plaza := current_scene
	if not open_journal(plaza):
		return
	if not expect(find_label(plaza.hub.map_layer, "0/6") and is_instance_valid(button_at(plaza.hub.map_layer, "去 04 区")),
			"the world map exposes flexible routes immediately"):
		return
	plaza.hub.close_map()
	var buy: Dictionary = session.exchange_goods(7, "metric_kit", "day", "clear", true)
	if not expect(buy["ok"], "buy one portable kit from the public shop"):
		return
	if not await ride(18, true):
		return
	if not await complete_activity("workshop", 1):
		return
	if not expect(session.trade.quantity("ceramic_lens") == 1 and session.trade.quantity("metric_kit") == 0,
			"the workshop makes its kit-for-lens exchange"):
		return
	if not await ride(3, true):
		return
	if not await complete_activity("observatory", 1):
		return
	if not expect(session.city_receipts.has("lens_delivery") and session.trade.quantity("ceramic_lens") == 0
		and Journal.completed_entries(session) == ["work", "delivery"], "research and cross-district freight settle from real receipts"):
		return

	if not await ride(4, true):
		return
	if not await complete_activity("cold_intake", 1):
		return
	if not await ride(15, true):
		return
	if not await complete_activity("supply", 2):
		return
	if not expect(session.city_receipts.has("fruit_delivery") and session.trade.quantity("chilled_fruit_box") == 0,
			"the existing cold-chain district still supplies and settles real stock"):
		return
	if not await ride(8, true):
		return
	var town := current_scene
	town.hub.open_map(town.puppet)
	var wait := button_at(town.hub.map_layer, "等候")
	if not expect(wait != null, "the closed old-town desk offers its next shift"):
		return
	wait.pressed.emit()
	town.hub.close_map()
	if not await complete_activity("old_town", 0):
		return
	if not expect(Journal.completed_entries(session).size() == JOURNAL_THRESHOLD, "the three selected journal categories are ready for the desk"):
		return
	if not open_journal(current_scene):
		return
	await capture_demo("city-journal")
	if not expect(find_label(current_scene.hub.map_layer, "工作台"), "the journal points the player home when ready"):
		return
	current_scene.hub.close_map()

	if not await ride(7, true):
		return
	var food: Dictionary = session.exchange_goods(7, "milk_roll", "day", "clear", true)
	if not expect(food["ok"] and not session.complete_city_activity("home_breakfast", 1)["ok"], "the food must be prepared at the kitchen"):
		return
	session.enter_station_residence()
	await scene_changed
	await frames(6)
	var home := current_scene
	if not await use_home_point(home, &"cook"):
		return
	home.parcel_dialogue.select(1)
	if not expect(session.trade.quantity("milk_roll") == 0 and home.parcel_dialogue.reply.contains("奶香")
		and not session.complete_city_activity("home_breakfast", 0)["ok"], "breakfast uses actual inventory and allows one preparation per day"):
		return
	home.parcel_dialogue.close()
	if not await use_home_point(home, &"desk"):
		return
	var clock: Dictionary = session.city_calendar.snapshot()
	home.parcel_dialogue.select(1)
	if not expect(session.journal_archive == 1 and home.parcel_dialogue.reply.contains("试玩篇章已完成")
			and session.city_calendar.snapshot() == clock and not session.archive_city_journal(0)["ok"], "the chosen closure can be archived once"):
		return
	await capture_demo("city-demo-ending")
	home.parcel_dialogue.close()
	if not expect(session.continue_from_save(save_path), "archive auto-save can be loaded"):
		return
	await scene_changed
	await frames(6)
	if not expect(session.journal_archive == 1 and session.city_receipts.has("lens_delivery")
			and session.city_completed.has("home_breakfast") and session.city_life_unlocked(), "the closure and activity history survive reload with free roam enabled"):
		return
	if not await ride(18, true):
		return
	session.start_new_chapter()
	await scene_changed
	await frames(6)
	if not expect(session.journal_archive == -1 and session.city_receipts.is_empty() and session.completed_trials.is_empty()
			and Journal.completed_entries(session).is_empty() and not session.city_life_unlocked(), "new-game reset creates a clean story and city state"):
		return
	session.save_manager.delete_save(save_path)
	print("CITY_DEMO_CHECK_OK")
	quit()

func complete_prologue() -> bool:
	var lesson: Control = await at_activity("research")
	if lesson == null:
		return false
	lesson.select(1)
	if not expect(session.prologue_lesson_done() and not session.city_life_unlocked(), "public lever lesson preserves the prologue gate"):
		return false
	lesson.close()
	if not await ride(11, false):
		return false
	if not await place(PORTAL):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == session.WAREHOUSE_MISSION, 160), "port opens the actual four-zone mission"):
		return false
	await frames(6)
	var mission := current_scene
	if not expect(mission.fighter.figure.warehouse_armor_model_loaded and mission.fighter.warehouse_armor,
			"the new-story mission loads the armored player"):
		return false
	for zone in range(4):
		if not expect(mission.trigger_zone(zone), "opens warehouse zone %d" % (zone + 1)):
			return false
		for enemy: Node in mission.opponents.duplicate():
			enemy.apply_takedown(10000, Vector3.RIGHT)
		await frames(3)
	mission.fighter.recover_platform(mission.exit_point)
	await frames(7)
	press_interact()
	if not expect(await until(func() -> bool: return mission.outcome, 90) and session.city_life_unlocked(),
			"extraction unlocks free-roam through the actual mission state machine"):
		return false
	mission.leave()
	await scene_changed
	await frames(6)
	return expect(not current_scene.puppet.warehouse_armor, "the public city restores civilian play")

func open_journal(scene: Node) -> bool:
	scene.hub.open_map(scene.puppet)
	var button := button_at(scene.hub.map_layer, "城市手记")
	if not expect(is_instance_valid(button), "the city map has a journal tab"):
		return false
	button.pressed.emit()
	return true

func complete_activity(id: String, index: int) -> bool:
	var dialogue: Control = await at_activity(id)
	if dialogue == null:
		return false
	var options: Array = dialogue.options
	if not expect(index < options.size() and not options[index].get("disabled", false), "the correct service option is reachable for " + id):
		return false
	dialogue.select(index)
	var ok := expect(not dialogue.reply.is_empty() and session.city_completed.has(id), "completed " + id)
	dialogue.close()
	return ok

func use_home_point(home: Node, id: StringName) -> bool:
	var marker: Marker3D = home.get_marker(id)
	if not expect(await place(marker.global_position), "reached the real home point " + str(id)):
		return false
	press_interact()
	return expect(await until(func() -> bool: return is_instance_valid(home.parcel_dialogue), 50), "opened home interaction " + str(id))

func find_label(parent: Node, words: String) -> bool:
	return parent.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text.contains(words))

func capture_demo(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 170:
		await RenderingServer.frame_post_draw
	await shot(name)
