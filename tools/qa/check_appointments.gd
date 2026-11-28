extends "res://tools/qa/check_city_life.gd"

const Visits := preload("res://world/appointments.gd")
const CAFE_GUEST := "aihara"
const SCHOOL_GUEST := "shiramine_shiori"
var save_path := "user://__qa_appointments_%d.json" % OS.get_process_id()

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}}, "appointment_test", "Appointment QA")
	await advance_to(5, 810)
	session.open_district(7)
	await scene_changed
	await frames(6)
	if not await check_neighbor():
		return
	if not await arrange(CAFE_GUEST, "09-22 10:30"):
		return
	if not expect(not session.appointment_options(SCHOOL_GUEST).any(func(slot: Dictionary) -> bool:
			return slot["day"] == 6 and slot["minute"] == 630), "two simultaneous appointments cannot be booked"):
		return
	if not await arrange(SCHOOL_GUEST, "09-22 13:15"):
		return
	var scheduled: Dictionary = session.appointments.duplicate(true)
	if not await ride(15, true):
		return
	var hub: Node = current_scene.hub
	if not open_agenda(hub):
		return
	var selector := hub.map_layer.find_child("AppointmentContacts", true, false) as OptionButton
	if not expect(selector != null and selector.item_count == 2, "the map preserves both appointments across districts"):
		return
	await capture_scene("appointment-agenda")
	if not expect(is_instance_valid(button_at(hub.map_layer, "去 07 区")), "the same map can travel toward a meeting"):
		return
	hub.close_map()
	if not await ride(7, true):
		return
	session.enter_station_residence()
	await scene_changed
	await frames(6)
	var home := current_scene
	var bed: Marker3D = home.get_marker(&"rest")
	if not expect(await place(bed.global_position), "the existing home rest interaction is reachable"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return session.city_calendar.day_offset == 6, 60)
			and session.appointments == scheduled, "rest advances the calendar and keeps both reservations"):
		return
	if not expect(session.continue_from_save(save_path), "read the saved appointment schedule"):
		return
	await scene_changed
	await frames(6)
	if not expect(session.appointments == scheduled and session.appointment_phase(CAFE_GUEST) == "upcoming", "reload restores the original booking and times"):
		return
	await advance_to(6, 630)
	if not expect(session.appointment_phase(CAFE_GUEST) == "due" and current_scene.hub.rpg.nearby_contact(Vector3(8.8, 0.0, -3.0)).is_empty()
			and not session.complete_appointment(0, CAFE_GUEST)["ok"], "the cafe guest leaves the street and completion requires the proper venue"):
		return
	if not await visit_cafe():
		return
	await advance_to(6, 925)
	if not expect(session.appointment_phase(SCHOOL_GUEST) == "missed", "an expired meeting remains visible for rescheduling"):
		return
	if not await reschedule_school():
		return
	await advance_to(7, 630)
	if not await visit_school():
		return
	if not expect(session.continue_from_save(save_path), "reload after both meetings"):
		return
	await scene_changed
	await frames(6)
	if not expect(Visits.summary(session.appointments, CAFE_GUEST).contains("喝着茶")
			and Visits.summary(session.appointments, SCHOOL_GUEST).contains("原始读数")
			and Visits.summary(session.appointments, "misaka_mikoto").is_empty(), "each contact keeps only their own selected meeting memory"):
		return
	if not expect(session.bonds.build_ai_social_context(CAFE_GUEST).contains("喝着茶"), "the persisted memory is visible in the contact's AI social context"):
		return
	var contact := await open_contact(SCHOOL_GUEST)
	if not expect(contact != null and contact._greeting_text().contains("原始读数"),
			"the next street conversation remembers the completed meeting"):
		return
	contact.close()
	session.save_manager.delete_save(save_path)
	print("APPOINTMENTS_CHECK_OK")
	quit()

func advance_to(day: int, minute: int) -> void:
	var delay: int = (day - session.city_calendar.day_offset) * Calendar.MINUTES_PER_DAY + minute - session.city_calendar.minute
	while delay > 0:
		var step := mini(delay, CityLife.MAX_WAIT_MINUTES)
		session.advance_city_time(step)
		delay -= step
	await frames(6)

func check_neighbor() -> bool:
	session.enter_station_residence()
	await scene_changed
	await frames(6)
	var home := current_scene
	var marker: Marker3D = home.get_marker(&"neighbor_day")
	if not await place(marker.global_position):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(home.parcel_dialogue), 48)
			and home.parcel_dialogue.text_label.text.contains("地图上的约定"), "Fujiwara introduces the routine from the existing apartment encounter"):
		return false
	home.parcel_dialogue.close()
	session.exit_station_residence()
	await scene_changed
	await frames(6)
	return true

func open_contact(id: String) -> Control:
	var position := Vector3(8.8, 0.0, -3.0) if id == CAFE_GUEST else Vector3(-41.0, 0.0, 61.5)
	if not await place(position):
		return null
	var hub: Node = current_scene.hub
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(hub.rpg.contact_dialogue), 60)
			and hub.rpg.contact_dialogue.char_id == id, "E opens the actual street contact " + id):
		return null
	return hub.rpg.contact_dialogue

func arrange(id: String, time_prefix: String) -> bool:
	var contact := await open_contact(id)
	if contact == null:
		return false
	var invite := button_at(contact, "约个时间")

	if not expect(is_instance_valid(invite), "the street contact can arrange a meeting"):
		return false
	invite.pressed.emit()
	var slot := button_at(contact.content_box, time_prefix)
	if not expect(is_instance_valid(slot), "the picker includes the next day's free time"):
		return false
	slot.pressed.emit()
	var booked: bool = not Visits.booking(session.appointments, id).is_empty()
	contact.close()
	return expect(booked, "booking persists immediately")

func open_agenda(hub: Node) -> bool:
	hub.open_map(current_scene.puppet)
	var button := button_at(hub.map_layer, "约定")
	if not expect(is_instance_valid(button), "the existing navigation offers appointments"):
		return false
	button.pressed.emit()
	return true

func visit_cafe() -> bool:
	var outside := current_scene
	if not await place(outside.CAFE_PORTAL):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == session.CAFE_INTERIOR, 160), "the real exterior portal enters the cafe"):
		return false
	await frames(6)
	var cafe := current_scene
	var spot := Visits.position(Visits.contact(CAFE_GUEST)) + Vector3.LEFT
	if not expect(cafe.appointment_guest.visible and await place(spot), "Aihara is present and reachable inside the cafe"):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(cafe.appointment_dialogue), 60), "E opens the scheduled cafe conversation"):
		return false
	await capture_scene("appointment-cafe")
	var points: int = session.bonds.points.get(CAFE_GUEST, 0)
	cafe.appointment_dialogue.select(1)
	if not expect(session.bonds.points.get(CAFE_GUEST, 0) == points + 2 and Visits.summary(session.appointments, CAFE_GUEST).contains("喝着茶")
			and not session.complete_appointment(1, CAFE_GUEST)["ok"], "the chosen cafe topic records memory and rewards once"):
		return false
	cafe.appointment_dialogue.close()
	if not await place(cafe.EXIT_POINT):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == session.DISTRICT, 160), "the normal portal returns to district 07"):
		return false
	await frames(6)
	return true

func reschedule_school() -> bool:
	var hub: Node = current_scene.hub
	if not open_agenda(hub):
		return false
	var track: Button
	for button: Button in hub.map_layer.find_children("*", "Button", true, false):
		if button.text == "追踪":
			track = button
			break
	var change := button_at(hub.map_layer, "改期")
	if not expect(track != null and track.disabled and change != null, "missed meetings allow rescheduling from the map"):
		return false
	change.pressed.emit()
	var dialog: Control = hub.street_dialogue
	if not expect(is_instance_valid(dialog) and dialog.options.size() > 1, "remote rescheduling shows new times"):
		return false
	var slot := button_at(dialog, "09-23 10:30")
	if not expect(is_instance_valid(slot), "the same meeting can be moved to tomorrow"):
		return false
	slot.pressed.emit()
	dialog.close()
	return expect(Visits.booking(session.appointments, SCHOOL_GUEST)["day"] == 7, "the replacement booking overrides the missed time")

func visit_school() -> bool:
	var spot := Visits.position(Visits.contact(SCHOOL_GUEST))
	var hub: Node = current_scene.hub
	var figure: Node3D = hub.rpg.contact_figure(SCHOOL_GUEST)
	if not expect(is_instance_valid(figure) and figure.global_position.is_equal_approx(spot) and await place(spot + Vector3.LEFT),
			"Shiori is present at the scheduled exterior walkway"):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 60) and hub.street_dialogue.speaker_label.text == "白峰栞",
			"the scheduled walkthrough opens at the actual school perimeter"):
		return false
	hub.street_dialogue.select(0)
	var completed := expect(Visits.summary(session.appointments, SCHOOL_GUEST).contains("原始读数")
		and Visits.booking(session.appointments, SCHOOL_GUEST).is_empty(), "the rebooked meeting resolves and remembers the lesson topic")
	hub.street_dialogue.close()
	return completed

func capture_scene(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 180:
		await RenderingServer.frame_post_draw
	await shot(name)
