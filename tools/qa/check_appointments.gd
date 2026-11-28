extends "res://tools/qa/check_city_life.gd"

const Visits := preload("res://world/appointments.gd")
const CAFE_GUEST := "aihara"
const SCHOOL_GUEST := "shiramine_shiori"
const SEAT_HOST := "shokuhou_misaki"
const SEAT_FOLLOWUP := "wannai_kinuho"
const Topics := preload("res://world/conversation_topics.gd")
const Bonds := preload("res://world/bond_manager.gd")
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
	await frames(3)
	if not await check_public_seat():
		return
	session.save_manager.delete_save(save_path)
	print("APPOINTMENTS_CHECK_OK")
	quit()

func check_public_seat() -> bool:
	var available_times := Visits.choices({}, SEAT_HOST, 2, 950)
	if not expect(not available_times.is_empty() and not available_times.any(func(entry: Dictionary) -> bool:
			return entry["day"] in [3, 4]), "the public appointment respects the canon schedule"):
		return false
	if not expect(not session.can_book_appointment(SEAT_HOST), "the offer is hidden before familiarity"):
		return false
	session.bonds.add_points(SEAT_HOST, 12)
	var host_spot := Visits.position(Visits.contact(SEAT_HOST))
	var hub: Node = current_scene.hub
	if not await place(host_spot + Vector3.LEFT):
		return false
	press_interact()
	if not await until(func() -> bool: return is_instance_valid(hub.rpg.contact_dialogue), 60):
		return expect(false, "the host is reachable on the public street")
	var contact: Control = hub.rpg.contact_dialogue
	var invite := button_at(contact, "约个时间")
	if not expect(contact.char_id == SEAT_HOST and is_instance_valid(invite), "familiarity unlocks the actual booking button"):
		return false
	invite.pressed.emit()
	var slot: Dictionary = session.appointment_options(SEAT_HOST)[0]
	var slot_button := button_at(contact, slot["label"])
	if not expect(is_instance_valid(slot_button), "the public meeting has a genuine selectable slot"):
		return false
	slot_button.pressed.emit()
	contact.close()
	await advance_to(slot["day"], slot["minute"])
	if not await place(host_spot + Vector3.LEFT):
		return false
	press_interact()
	if not expect(await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 60)
			and hub.street_dialogue.speaker_label.text == "食蜂操祈", "the scheduled meeting opens on the existing walkway"):
		return false
	var panel: Control = hub.street_dialogue
	panel.select(0)
	if not expect(panel.text_label.text.contains("帆风") and session.appointment_phase(SEAT_HOST) == "due"
			and Visits.summary(session.appointments, SEAT_HOST).is_empty(), "previewing a plan leaves the booking and memory untouched"):
		return false
	panel.select(1)
	if not expect(panel.text_label.text.contains("有位观众"), "the other proposal can be previewed before confirming"):
		return false
	panel.select(1)
	panel.select(0)
	if not expect(panel.reply.contains("湾内") and Visits.summary(session.appointments, SEAT_HOST).contains("座位的朝向")
			and not session.can_book_appointment(SEAT_HOST), "confirmation records the chosen solution once"):
		return false
	panel.close()
	await frames(3)
	if not expect(session.continue_from_save(save_path), "reload the completed public appointment"):
		return false
	await scene_changed
	await frames(6)
	var ctx := {"appointments": session.appointments["memories"]}
	var other := Topics.library("hokaze_junko", 18, slot["day"], "clear", "day", ctx)
	if not expect(not other.any(func(entry: Dictionary) -> bool: return entry["label"] == "第一位看完新告示的人"),
			"the other outcome remains locked after reload"):
		return false
	if not await ride(18, true):
		return false
	if not await check_rest_corner("座位任选\n通道请留空", 74.0, "靠东一组长椅", "rest-corner-seats"):
		return false
	if not await check_seated_wait():
		return false
	var profile := Bonds.person(SEAT_FOLLOWUP)
	var raw_position: Array = profile["position"]
	var target := Vector3(raw_position[0], raw_position[1], raw_position[2])
	if not await place(target + Vector3.LEFT):
		return false
	press_interact()
	hub = current_scene.hub
	if not expect(await until(func() -> bool: return is_instance_valid(hub.rpg.contact_dialogue), 60),
			"the outcome contact is reachable after the rail ride"):
		return false
	contact = hub.rpg.contact_dialogue
	var followup := button_at(contact, "接续 · 换过朝向的第一排座位")
	if not expect(contact.char_id == SEAT_FOLLOWUP and followup != null, "the saved choice unlocks the matching real contact topic"):
		return false
	followup.pressed.emit()
	if not expect(contact.topic_reply.text.contains("斜角"), "the chosen continuation shows the result on-site"):
		return false
	contact._follow_topic(contact.topic["follows"][0])
	contact._step_topic_extra(0)
	contact._finish_topic()
	var quick: Array[Dictionary] = contact._local_topics()
	var finished := expect(not quick.any(func(entry: Dictionary) -> bool: return entry["label"] == "换过朝向的第一排座位"),
		"finishing the outcome frees the shortcut for other topics")
	contact.close()
	if not finished:
		return false
	if not await check_other_rest_layouts():
		return false
	return await check_overnight_wait()

func check_seated_wait() -> bool:
	var district: Node = current_scene
	var hub: Node = district.hub
	var before: Dictionary = session.city_calendar.snapshot()
	var money: int = session.trade.credits
	var points: int = session.exploration_points
	var stand: Vector3 = district.puppet.global_position
	press_interact()
	if not await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 40):
		return expect(false, "E opens the rest seat selector")
	var panel: Control = hub.street_dialogue
	panel.select(1)
	var east_view: Camera3D = district.rest_camera
	if not expect(east_view != null and east_view.current and not district.puppet.visible
			and (-east_view.global_basis.z).dot(Vector3.RIGHT) > 0.9
			and panel.text_label.text.contains("挡风窗") and session.city_calendar.snapshot() == before,
			"choosing the east seat uses its turned view and does not advance the clock"):
		return false
	await shot("rest-corner-seated")
	panel.select(3)
	await frames(3)
	if not expect(district.camera.current and district.puppet.visible and not is_instance_valid(hub.street_dialogue)
			and district.puppet.global_position.distance_to(stand) < 0.15 and session.city_calendar.snapshot() == before,
			"leaving a seat restores the exploration view and position"):
		return false
	press_interact()
	if not await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 40):
		return expect(false, "the seat can be used again")
	panel = hub.street_dialogue
	panel.select(2)
	panel.select(0)
	var after: Dictionary = session.city_calendar.snapshot()
	var saved: Dictionary = session.save_manager.load_from()
	if not expect(after["minute"] == before["minute"] + 15
			and saved["city_life"]["clock"] == after and session.trade.credits == money and session.exploration_points == points
			and panel.reply.contains("小憩结束"), "fifteen minutes are committed once as a saved, resource-free rest"):
		return false
	panel.close()
	await frames(3)
	return true

func check_overnight_wait() -> bool:
	var district: Node = current_scene
	var hub: Node = district.hub
	var day: int = session.city_calendar.day_offset
	await advance_to(day, 1335)
	press_interact()
	if not await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 40):
		return expect(false, "the rest corner remains available at night")
	var panel: Control = hub.street_dialogue
	panel.select(0)
	if not expect(panel.options[2]["label"].ends_with("06:00"), "the next slot choice shows the actual following morning"):
		return false
	panel.select(2)
	panel.close()
	await frames(3)
	return expect(session.city_calendar.day_offset == day + 1 and session.city_calendar.minute == 360
		and hub.current_time_slot == "day" and district.camera.current,
		"waiting overnight updates the calendar, lighting and exploration camera")

func check_other_rest_layouts() -> bool:
	var saved: Dictionary = session.appointments.duplicate(true)
	session.appointments["memories"].erase(SEAT_HOST)
	session.open_district(18)
	await scene_changed
	await frames(6)
	if not await check_rest_corner("停留请向值班员说明", 0.0, "长时间停留", "rest-corner-original"):
		return false
	session.appointments = saved.duplicate(true)
	session.appointments["memories"][SEAT_HOST]["option"] = 0
	session.open_district(18)
	await scene_changed
	await frames(6)
	var ok := await check_rest_corner("可以坐一会儿\n离开不用登记", 0.0, "新告示只留两行", "rest-corner-sign")
	session.appointments = saved
	return ok

func check_rest_corner(notice: String, yaw: float, line: String, capture_name: String) -> bool:
	var district: Node = current_scene
	var hub: Node = district.hub
	var props: Node3D = district.art.get_node_or_null("EastRestCorner")
	var solids: Node3D = district.colliders.get_node_or_null("EastRestSolids")
	var board := props.get_node_or_null("RestNotice") as Label3D if props != null else null
	var east_bench: StaticBody3D = solids.get_child(1) if solids != null and solids.get_child_count() > 1 else null
	if not expect(board != null and board.text == notice and east_bench != null
			and is_equal_approx(east_bench.rotation_degrees.y, yaw), "the district loads the selected sign and matching collision angle"):
		return false
	var center := Visits.position(Visits.contact(SEAT_HOST)["public_rest"])
	var entry := center + Vector3(0, 0, 2.12)
	var walk := PhysicsRayQueryParameters3D.create(entry + Vector3.UP * 0.55, center + Vector3(0, 0.55, -1.75), 1)
	if not expect(district.get_world_3d().direct_space_state.intersect_ray(walk).is_empty()
			and hub.static_pois.any(func(pin: Dictionary) -> bool: return pin["label"] == "东侧休息角"),
			"the central aisle is clear and the rest corner has a map marker"):
		return false
	if not await place(entry):
		return false
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		var shot_camera := Camera3D.new()
		district.add_child(shot_camera)
		shot_camera.global_position = center + Vector3(-1.6, 2.7, 6.6)
		shot_camera.look_at(center + Vector3(0, 0.65, -0.9))
		shot_camera.fov = 54.0
		shot_camera.make_current()
		await shot(capture_name)
		district.camera.make_current()
		shot_camera.queue_free()
	press_interact()
	var seen := expect(await until(func() -> bool: return is_instance_valid(hub.street_dialogue), 40)
		and hub.street_dialogue.text_label.text.contains(line), "E reads the actual notice with the expected branch description")
	if seen:
		hub.street_dialogue.close()
		await frames(3)
	return seen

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
