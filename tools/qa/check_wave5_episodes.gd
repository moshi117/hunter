extends SceneTree

const Bonds := preload("res://world/bond_manager.gd")
const Appointments := preload("res://world/appointments.gd")
const Reactions := preload("res://world/tavern_reactions.gd")
const CAST := ["kakine_teitoku", "measure_heart", "iizumi_rita", "seike_taroumaru", "mugino_shizuri",
	"frenda_seivelun", "hokaze_junko", "shirai_kuroko", "shokuhou_misaki"]
const GUESTS := ["hokaze_junko", "measure_heart", "iizumi_rita", "shirai_kuroko"]
const JUNKO := "hokaze_junko"
const KUROKO := "shirai_kuroko"
const TEST_DAY := 10
const SOUP := "hot_corn_soup"
const WINDOW_SIZE := Vector2i(1600, 900)

var session: Node
var save_path := "user://__qa_wave5_episodes_%d.json" % OS.get_process_id()
var shots := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wave5-shots="):
			shots = arg.trim_prefix("--wave5-shots=")
	call_deferred("_run")

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	session.display_settings.live_dialogue = true
	if not shots.is_empty():
		if not _expect(DisplayServer.get_name() != "headless", "capture uses the window renderer"):
			return
		root.mode = Window.MODE_WINDOWED
		root.size = WINDOW_SIZE
		if not _expect(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots)) == OK, "capture directory"):
			return
	if not _expect(session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
			"wave5_episodes", "两日闲谈") == OK, "isolated Save v1 checkpoint"):
		return
	_set_clock(TEST_DAY, 840)
	if not _reactions():
		return
	if not await _appointment():
		return
	if not await _tea():
		return
	if not await _round_trip():
		return
	session.save_manager.delete_save(save_path)
	print("WAVE5_EPISODES_OK")
	quit()

func _reactions() -> bool:
	session.trade.gift_item(SOUP)
	for id: String in CAST:
		var first_actions := _actions(id)
		var first: Dictionary = first_actions["pause"]
		session.dual_identity_memory.record_event(id, 0, 18, 0, "qa_trust", "茶座前的交谈")
		var familiar_actions := _actions(id)
		var familiar: Dictionary = familiar_actions["pause"]
		session.dual_identity_memory.record_event(id, 0, 0, 30, "qa_suspicion", "站台传言")
		var rumor: Dictionary = session.tavern.prepare_action(id, "pause")
		session.dual_identity_memory.record_event(id, 30, 0, 0, "qa_armor", "站台亲见")
		var awe_actions := _actions(id)
		var awe: Dictionary = awe_actions["pause"]
		if not _expect(first.get("stage") == "first" and familiar.get("stage") == "familiar"
			and rumor.get("stage") == "discrepancy" and awe.get("stage") == "discrepancy"
			and _unique_replies([first, familiar, rumor, awe]) == 4
			and str(awe["reply"]).contains("甲"), id + " phases and rumor versus witness"):
			return false
		var textual_pause: Dictionary = session.tavern.prepare_action(id, "talk", "嗯……")
		var next: Dictionary = session.tavern.prepare_action(id, "talk", awe["choices"][0])
		if not _expect(textual_pause["reply"] == awe["reply"] and textual_pause["choices"][0] == awe["choices"][0]
				and next["reply"] == Reactions.catalog()["episodes"][id]["discrepancy"]["answer"],
				id + " short answer offers an authored pursuit and response"):
			return false
		var last := awe
		for index in 10:
			var resolved: Dictionary = session.tavern.settle_action(id, last, last["reply"])
			var fresh: Dictionary = session.tavern.prepare_action(id, "pause")
			if not _expect(resolved["ok"] and fresh["reply"] != last["reply"] and (index == 0 or resolved["delta"] == 0),
					id + " alternates even after chat truncation without farming"):
				return false
			last = fresh
		for action: String in Reactions.action_ids(id):
			if not _expect(_unique_replies([first_actions[action], familiar_actions[action], awe_actions[action]]) == 3,
					id + " live stage switch for " + action):
				return false
	print("WAVE5_EPISODE_REACTIONS_OK")
	return true

func _actions(id: String) -> Dictionary:
	var result := {}
	for action: String in Reactions.action_ids(id):
		result[action] = session.tavern.prepare_action(id, action, "", SOUP if action == "drink" else "")
	return result

func _unique_replies(turns: Array) -> int:
	var seen := {}
	for turn: Dictionary in turns:
		seen[turn["reply"]] = true
	return seen.size()

func _appointment() -> bool:
	await _district(18)
	var hub: Node = current_scene.hub
	if not _expect(not session.can_book_appointment(JUNKO), "familiarity gate"):
		return false
	session.bonds.add_points(JUNKO, 20)
	var origin: Array = Bonds.person(JUNKO)["position"]
	await _place(Vector3(origin[0], origin[1], origin[2]) + Vector3.BACK * 0.9)
	_interact()
	await _frames(3)
	var contact: Control = hub.rpg.contact_dialogue
	if not _expect(is_instance_valid(contact) and contact.char_id == JUNKO, "talk to Junko in D18"):
		return false
	var invite := _button(contact, "约个时间")
	if not _expect(invite != null, "contact has actual appointment button"):
		return false
	invite.pressed.emit()
	var candidates: Array[Dictionary] = session.appointment_options(JUNKO)
	if not _expect(not candidates.is_empty() and candidates[0]["day"] == TEST_DAY, "offers an afternoon time"):
		return false
	var slot: Dictionary = candidates[0]
	var slot_button := _button(contact, slot["label"])
	if not _expect(slot_button != null, "book from the dialogue options"):
		return false
	slot_button.pressed.emit()
	if not _expect(session.appointment_phase(JUNKO) == "upcoming"
			and Appointments.booking(session.appointments, JUNKO) == {"day": slot["day"], "minute": slot["minute"]}
			and hub._build_map_pins().any(func(pin: Dictionary) -> bool: return pin.get("id") == "appointment_" + JUNKO),
			"booking saves and creates an appointment pin"):
		return false
	contact.close()
	await _frames(2)
	session.advance_city_time(int(slot["minute"]) - session.city_calendar.minute)
	await _district(18)
	hub = current_scene.hub
	var location := Appointments.position(Appointments.contact(JUNKO))
	await _place(location + Vector3.RIGHT * 0.9)
	var actor: Node3D = hub.rpg.contact_figure(JUNKO)
	if not _expect(is_instance_valid(actor) and actor.global_position.distance_to(location) < 0.25, "Junko arrives at the meeting spot"):
		return false
	_interact()
	await _frames(4)
	var dialogue: Control = hub.street_dialogue
	if not _expect(is_instance_valid(dialogue) and dialogue.options.size() == 2 and dialogue.text_label.text.contains("茶匙"),
			"real arrival starts the tea and train episode"):
		return false
	if not await _shot("junko-appointment"):
		return false
	dialogue.select(0)
	if not _expect(dialogue.text_label.text.contains("茶会礼仪") and session.appointment_phase(JUNKO) == "due",
			"preview continues the dialogue without settling"):
		return false
	dialogue.select(1)
	if not _expect(dialogue.options.size() == 2 and dialogue.text_label.text.contains("茶匙"), "can reconsider the choice"):
		return false
	dialogue.select(1)
	dialogue.select(0)
	if not _expect(dialogue.reply.contains("上了车") and Appointments.summary(session.appointments, JUNKO).contains("水面")
			and session.appointment_phase(JUNKO).is_empty() and not session.can_book_appointment(JUNKO),
			"both travel on the train in the finale, persist choice, and settle once"):
		return false
	dialogue.close()
	await _frames(2)
	var next_mail := "%s:appointment_next:%d" % [JUNKO, TEST_DAY + 1]
	if not _expect(session.terminal_threads.message(next_mail).is_empty(), "follow-up waits for the next day"):
		return false
	session.advance_city_time(1440 - session.city_calendar.minute + 420)
	var mail: Dictionary = session.terminal_threads.message(next_mail)
	if not _expect(str(mail.get("line", "")).contains("水面") and not session.tavern.rollover()
			and session.terminal_threads.message("%s:next:%d" % [JUNKO, TEST_DAY + 1]).is_empty(),
			"next morning delivers the selected branch exactly once"):
		return false
	print("WAVE5_JUNKO_APPOINTMENT_OK")
	return true

func _tea() -> bool:
	for id: String in GUESTS:
		session.bonds.add_points(id, 20)
	_set_clock(9, 1060)
	if not _expect(KUROKO not in session.tavern.guests(), "Kuroko remains in recovery through September 25"):
		return false
	await _district(7)
	for index in GUESTS.size():
		var id: String = GUESTS[index]
		_set_clock(TEST_DAY + index + 1, 1060)
		session.enter_station_residence()
		await scene_changed
		await _frames(5)
		session.tavern.contact_arrived(id)
		session.terminal_threads.invitations[id] = session.city_calendar.day_offset
		var home := current_scene
		var marker: Marker3D = home.get_marker(&"guest")
		await _place(marker.global_position)
		_interact()
		await _frames(3)
		var dialogue: Control = home.parcel_dialogue
		if not _expect(is_instance_valid(dialogue) and dialogue.options[0]["label"].contains(Bonds.person(id)["name"]),
				id + " invited guest appears in the tea menu"):
			return false
		var episode := Reactions.tea_episode(id)
		var tag: String = episode["tag"]
		var choice := index % 2
		var branch: Dictionary = episode["branches"][choice]
		home.puppet.health = 60
		var before: int = session.city_calendar.minute
		dialogue.select(0)
		if not _expect(dialogue.speaker_label.text == Bonds.person(id)["name"] and dialogue.text_label.text == episode["open"]
				and dialogue.options.size() == 2 and id in session.tavern.guests(),
				id + " unique portrait and branching opening"):
			return false
		if id == JUNKO and not await _shot("residence-tea-guest"):
			return false
		dialogue.select(choice)
		if not _expect(dialogue.text_label.text == branch["answer"]
				and dialogue.options[0]["label"] == branch["continue"] and home.puppet.health == 60,
				id + " second round has its own answer, with no healing yet"):
			return false
		dialogue.select(0)
		if not _expect(dialogue.text_label.text == branch["last"] and session.city_calendar.minute == before
				and tag not in session.dual_identity_memory.impression(id)["tags"], id + " final beat is still uncommitted"):
			return false
		dialogue.select(0)
		var memory: Dictionary = session.dual_identity_memory.impression(id)
		if not _expect(dialogue.reply.begins_with(branch["close"]) and tag in memory["tags"]
				and memory["summary"] == branch["memory"] and session.tavern.guests().is_empty()
				and session.city_calendar.minute == before + 15 and home.puppet.health > 60,
				id + " confirmed tea saves its memory, heals and spends time just once"):
			return false
		dialogue.close()
		await _frames(3)
	print("WAVE5_TEA_GUESTS_OK")
	return true

func _round_trip() -> bool:
	var disk: Dictionary = session.save_manager.load_from(save_path)
	var memory: Dictionary = session.dual_identity_memory.snapshot()
	var terminal: Dictionary = session.terminal_threads.snapshot()
	var appointments: Dictionary = session.appointments.duplicate(true)
	if not _expect(disk.get("version") == 1 and disk.get("dual_identity_memory") == memory
			and disk.get("terminal_threads") == terminal and disk.get("appointments") == appointments,
			"Save v1 includes all authored memories, choices and follow-up mail"):
		return false
	session.start_new_chapter(false)
	if not _expect(session.continue_from_save(save_path), "reload the test save"):
		return false
	await scene_changed
	await _frames(4)
	return _expect(session.dual_identity_memory.snapshot() == memory and session.appointments == appointments
		and session.terminal_threads.snapshot() == terminal and session.tavern.guests().is_empty(),
		"loaded day restores all four tea memories, appointment choice, and delivered follow-up")

func _set_clock(day: int, minute: int) -> void:
	session.city_calendar.restore({"day": day, "minute": minute})
	session.open_world_time_slot = session.city_calendar.time_slot()

func _district(id: int) -> void:
	session.open_district(id)
	await scene_changed
	await _frames(6)

func _place(position: Vector3) -> void:
	current_scene.puppet.recover_platform(position + Vector3.UP * 0.075)
	await _frames(6)

func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func _interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	root.push_input(event)

func _button(parent: Node, prefix: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text.begins_with(prefix):
			return button
	return null

func _shot(name: String) -> bool:
	if shots.is_empty():
		return true
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	return _expect(frame.get_size() == WINDOW_SIZE and frame.save_png(shots.path_join(name + ".png")) == OK, name + " 1600x900 capture")

func _expect(condition: bool, detail: String) -> bool:
	if not condition:
		printerr("WAVE5_EPISODES_FAILED: " + detail)
		session.save_manager.delete_save(save_path)
		quit(1)
	return condition
