extends "res://tools/qa/check_city_life.gd"

const GUIDE := "festival_guide"
const EXHIBIT := "festival_exhibit"
const RECEIPT := "festival_receipt"
var save_path := "user://__qa_festival_itinerary_%d.json" % OS.get_process_id()

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}}, "itinerary_test", "Itinerary QA")
	session.open_district(7)
	await scene_changed
	await frames(6)
	if not expect(session.city_activity_status(GUIDE)["code"] == "closed" and session.city_activity_status(EXHIBIT)["code"] == "incomplete",
			"the itinerary awaits opening day and the exhibit requires a guide page"):
		return
	session.advance_city_time(int(session.city_activity_status(GUIDE)["wait"]))
	if not expect(session.city_calendar.label() == "09-19  08:30", "opening day registration starts at 08:30"):
		return
	var hub: Node = current_scene.hub
	hub.open_map(current_scene.puppet)
	var toggle := button_at(hub.map_layer, "观展")
	if not expect(is_instance_valid(toggle), "navigation offers the festival itinerary"):
		return
	toggle.pressed.emit()
	var track := button_at(hub.map_layer, "追踪观展点")
	if not expect(is_instance_valid(track), "the first step can be tracked from the map"):
		return
	track.pressed.emit()
	if not expect(hub.tracked_pin_id == "city_life_research", "the map points to the actual district 07 venue"):
		return

	var guide := await shared_dialogue("research", GUIDE)
	if guide == null:
		return
	guide.select(0)
	if not expect(guide.reply.contains("导览页") and CityLife.itinerary_step(session.city_completed) == EXHIBIT
			and session.city_activity_status("research")["code"] == "available", "registering preserves ordinary research and advances the itinerary"):
		return
	guide.close()
	if not await ride_itinerary(3):
		return
	if not expect(session.city_calendar.label() == "09-19  09:00", "the journey advances the same city clock by 25 minutes"):
		return
	var exhibit: Control = await at_activity(EXHIBIT)
	if exhibit == null:
		return
	if not expect(current_scene.hub._city_readout.visible and exhibit.text_label.text.contains(current_scene.hub._city_readout.text),
			"the in-world ruler and accessible dialogue share the same readings"):
		return
	await sample_shot("festival-exhibit")
	var clock_before: Dictionary = session.city_calendar.snapshot()
	var points: int = session.exploration_points
	exhibit.select(1)
	if not expect(exhibit.text_label.text.contains("位置") and exhibit.reply.is_empty() and session.city_calendar.snapshot() == clock_before
		and session.exploration_points == points and CityLife.itinerary_step(session.city_completed) == EXHIBIT, "a wrong reading gives a hint and permits a retry"):
		return
	exhibit.select(0)
	if not expect(exhibit.reply.contains("7 毫米") and session.exploration_points == points + 1
			and CityLife.itinerary_step(session.city_completed) == RECEIPT, "the correct reading records a stamp and grants one point"):
		return
	exhibit.close()
	if not expect(session.continue_from_save(save_path), "itinerary reloads from an isolated save"):
		return
	await scene_changed
	await frames(6)
	if not expect(CityLife.itinerary_step(session.city_completed) == RECEIPT and not session.complete_city_activity(EXHIBIT, 0)["ok"],
			"reload resumes the next leg and blocks a second exhibit reward"):
		return
	if not await ride_itinerary(15):
		return
	if not expect(session.city_activity_status(RECEIPT)["code"] == "closed", "the city plaza honors the receipt desk hours"):
		return
	session.advance_city_time(Calendar.MINUTES_PER_DAY + int(session.city_activity_status(RECEIPT)["wait"]))
	if not expect(session.city_calendar.label() == "09-20  11:00"
			and session.city_activity_status(RECEIPT)["code"] == "available", "the stamped guide can be redeemed after opening day"):
		return
	current_scene.hub.set_weather("rain")
	var receipt := await shared_dialogue("supply", RECEIPT)
	if receipt == null:
		return
	await sample_shot("festival-rain")
	var badges: int = session.trade.quantity("relay_badge")
	var focus := root.gui_get_focus_owner() as Button
	if not expect(receipt.options[0]["disabled"] and not receipt.options[1]["disabled"]
			and focus != null and focus.text.contains("在连廊")
			and receipt.text_label.text.contains("连廊") and not session.complete_city_activity(RECEIPT, 0, "rain")["ok"],
			"rain closes the terrace while the covered counter remains open"):
		return
	receipt.select(1)
	if not expect(receipt.reply.contains("试跑应援徽章") and session.trade.quantity("relay_badge") == badges + 1
			and CityLife.itinerary_step(session.city_completed).is_empty(), "covered redemption grants the existing souvenir exactly once"):
		return
	receipt.close()
	if not expect(session.continue_from_save(save_path), "reload after redeeming the badge"):
		return
	await scene_changed
	await frames(6)
	if not expect(session.trade.quantity("relay_badge") == badges + 1 and not session.complete_city_activity(RECEIPT, 1)["ok"],
			"the souvenir and claimed state persist together"):
		return
	var late_clock := Calendar.new()
	late_clock.restore({"day": 4, "minute": 700})
	if not expect(CityLife.status(GUIDE, late_clock, {})["code"] == "expired"
			and session.city_case_progress.is_empty() and session.sample_case_progress.is_empty(), "the new activities preserve both previous quest states"):
		return
	session.save_manager.delete_save(save_path)
	print("FESTIVAL_ITINERARY_CHECK_OK")
	quit()

func ride_itinerary(district: int) -> bool:
	var hub: Node = current_scene.hub
	hub.open_map(current_scene.puppet)
	if not hub._show_itinerary:
		var toggle := button_at(hub.map_layer, "观展")
		if not expect(is_instance_valid(toggle), "map shows the itinerary at the current stage"):
			return false
		toggle.pressed.emit()
	var destination := button_at(hub.map_layer, "乘车去 %02d 区" % district)
	if not expect(is_instance_valid(destination), "itinerary points to district %02d" % district):
		return false
	destination.pressed.emit()
	await scene_changed
	await frames(6)
	return expect(current_scene.hub.district_id == district, "itinerary boards the public rail route")

func shared_dialogue(desk: String, id: String) -> Control:
	var parent := await at_activity(desk) as Control
	if parent == null:
		return null
	var button := button_at(parent, CityLife.activity(id)["title"])
	if not expect(is_instance_valid(button), "the active service counter offers " + id):
		return null
	var parent_id := parent.get_instance_id()
	button.pressed.emit()
	var hub: Node = current_scene.hub
	if not expect(await until(func() -> bool: return is_instance_valid(hub.street_dialogue) and hub.street_dialogue.get_instance_id() != parent_id, 48),
			"the counter opens the requested itinerary dialogue"):
		return null
	return hub.street_dialogue

func sample_shot(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 180:
		await RenderingServer.frame_post_draw
	await shot(name)
