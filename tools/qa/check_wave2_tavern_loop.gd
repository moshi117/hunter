extends SceneTree

const Bonds := preload("res://world/bond_manager.gd")
const BattleDriver := preload("res://tools/qa/turn_battle_driver.gd")
const CONTACT := "shokuhou_misaki"
const RITA := "iizumi_rita"
const SEIKE := "seike_taroumaru"
const SOUP := "hot_corn_soup"
const EVENING := 1065
const TEST_DAY := 6
const WINDOW_SIZE := Vector2i(1600, 900)

class OnlineProbe extends Node:
	var request: Dictionary = {}
	func send_message(id: String, line: String, context: Dictionary, history: Array) -> Error:
		request = {"id": id, "line": line, "context": context, "history": history}
		return OK
	func cancel() -> void:
		pass

var session: Node
var save_path := "user://__qa_wave2_%d.json" % OS.get_process_id()
var shots := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wave2-shots="):
			shots = arg.trim_prefix("--wave2-shots=")
	call_deferred("_run")

func _run() -> void:
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	if not shots.is_empty():
		root.size = WINDOW_SIZE
		if not expect(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots)) == OK, "capture folder is writable"):
			return
	if not expect(session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
			"wave2_qa", "二日站 · 归途") == OK, "isolated Save v1 checkpoint"):
		return
	session.city_calendar.restore({"day": TEST_DAY, "minute": 920})
	session.open_world_time_slot = "day"
	session.exploration_points = 3
	session.open_district(7)
	await scene_changed
	await _frames(8)
	if not await _vending():
		return
	if not await _contact():
		return
	if not await _terminal():
		return
	if not await _street_battle():
		return
	if not await _home():
		return
	if not await _round_trip():
		return
	session.save_manager.delete_save(save_path)
	print("WAVE2_TAVERN_OK")
	quit(0)

func _vending() -> bool:
	var hub: Node = current_scene.hub
	var point: Vector3 = hub.vending_points[1]
	# 保留站在机器前的实际交互位置，截图和测试共用同一条路径。
	await _place(point)
	var credits: int = session.trade.credits
	var points: int = session.exploration_points
	_press(&"interact")
	await _frames(2)
	var dialogue: Control = hub.street_dialogue
	if not expect(is_instance_valid(dialogue) and dialogue.options.size() == 4, "E opens all three drinks and immediate recovery"):
		return false
	if not shots.is_empty():
		var camera := Camera3D.new()
		current_scene.add_child(camera)
		camera.position = point + Vector3(1.4, 1.8, 3.5)
		camera.look_at(point + Vector3(0.32, 1.12, -0.7))
		camera.fov = 48
		camera.make_current()
		await _shot("vending-menu")
		current_scene.camera.make_current()
		camera.queue_free()
	dialogue.select(0)
	if not expect(session.trade.quantity(SOUP) == 1 and session.trade.credits == credits - 120 and session.exploration_points == points,
			"corn soup goes in the bag for ¥120"):
		return false
	dialogue.close()
	await _frames(2)
	return true

func _contact() -> bool:
	var hub: Node = current_scene.hub
	var pos: Array = Bonds.person(CONTACT)["position"]
	await _place(Vector3(pos[0], pos[1], pos[2]) + Vector3(0, 0, 1.24))
	_press(&"interact")
	await _frames(2)
	var dialogue: Control = hub.rpg.contact_dialogue
	if not expect(is_instance_valid(dialogue) and dialogue.char_id == CONTACT and dialogue.action_buttons.size() == 5,
			"E opens the live contact with five hub shortcuts"):
		return false
	dialogue.online_available = func() -> bool: return false
	dialogue.action_buttons[4].pressed.emit()
	var impression: Dictionary = session.dual_identity_memory.impression(CONTACT)
	if not expect(dialogue.mode == "ai_chat" and dialogue.chat_status.text.contains("本地演出") and dialogue.chat_emotion == "surprise"
			and impression["suspicion"] > 0 and "mind_blindspot_triggered" in impression["tags"]
			and session.bonds.get_chat(CONTACT).size() == 2 and dialogue.reply_strip.get_child_count() == 3,
			"the offline probe plays a character reaction, raises suspicion and saves both turns"):
		return false
	_press_t()
	if not expect(not is_instance_valid(hub.terminal), "T leaves the terminal closed during contact dialogue"):
		return false
	# 输入焦点保留普通字符，便于在筹码与自由输入之间切换。
	dialogue.chat_input.clear()
	await _shot("contact-micro-actions")
	dialogue.reply_strip.get_child(0).pressed.emit()
	if not expect(session.bonds.get_chat(CONTACT).back()["content"].contains("下次先由我说一件"), "the suggested continuation plays its own character beat"):
		return false
	var previous: int = session.bonds.points.get(CONTACT, 0)
	dialogue.action_buttons[3].pressed.emit()
	impression = session.dual_identity_memory.impression(CONTACT)
	if not expect(session.trade.quantity(SOUP) == 0 and int(session.bonds.points[CONTACT]) >= previous + 8
			and impression["teacher_trust"] >= 9 and "treated_corn_soup" in impression["tags"]
			and session.bonds.get_chat(CONTACT).size() == 6, "sharing the drink consumes it and records a warm reaction"):
		return false
	dialogue.action_buttons[3].pressed.emit()
	if not expect(dialogue.chat_status.text.contains("街角贩卖机"), "an empty bag gives a friendly vending hint"):
		return false
	dialogue.chat_client.queue_free()
	var probe := OnlineProbe.new()
	dialogue.add_child(probe)
	dialogue.chat_client = probe
	dialogue.online_available = func() -> bool: return true
	dialogue.action_buttons[1].pressed.emit()
	if not expect(probe.request.get("id") == CONTACT and str(probe.request["line"]).contains("抬眼")
			and str(probe.request["context"]["social_context"]).contains("mind_blindspot_triggered")
			and str(probe.request["context"]["social_context"]).contains("treated_corn_soup"),
			"the online request includes the action and both saved identity memories"):
		return false
	dialogue._on_ai_replied({"reply": "这半拍，我也听见了。", "emotion": "think", "affection_delta": 1})
	if not expect(session.bonds.get_chat(CONTACT).back()["content"] == "这半拍，我也听见了。", "the returned online turn settles through the same history"):
		return false
	dialogue.close()
	await _frames(2)
	return expect(hub.terminal_badge.text == "●", "HUD displays an unread dot")

func _terminal() -> bool:
	var hub: Node = current_scene.hub
	_press_t()
	var panel: Control = hub.terminal
	var message_id := "%s:drink:%d" % [CONTACT, TEST_DAY]
	if not expect(is_instance_valid(panel) and panel.selected_id == message_id, "T opens the inbox with the delivered drink message"):
		return false
	var reply_button := _button(panel, "晚上贩卖机见")
	if not expect(is_instance_valid(reply_button), "the inbox shows a real three-choice reply"):
		return false
	var old_trust: int = session.dual_identity_memory.impression(CONTACT)["teacher_trust"]
	reply_button.pressed.emit()
	var entry: Dictionary = session.terminal_threads.message(message_id)
	if not expect(entry["read"] and entry["choice"] == 1 and session.terminal_threads.invitations[CONTACT] == TEST_DAY
			and session.terminal_threads.messages.back()["receipt"] and CONTACT in session.tavern.guests()
			and session.dual_identity_memory.impression(CONTACT)["teacher_trust"] > old_trust,
			"reply marks the message read, updates impressions and creates a tea appointment and receipt"):
		return false
	_button(panel, "后台人情调度").pressed.emit()
	_button(panel, "执行").pressed.emit()
	if not expect(session.terminal_threads.operation_used("restore_clearance", TEST_DAY)
			and session.dual_identity_memory.impression(RITA)["armor_awe"] > 0
			and session.dual_identity_memory.impression(SEIKE)["teacher_trust"] > 0
			and not session.terminal_threads.message("%s:restore_clearance:%d" % [RITA, TEST_DAY]).is_empty(),
			"clearance updates both crew members and delivers Rita's response"):
		return false
	var snapshot: Dictionary = session.terminal_threads.snapshot()
	var duplicate: Dictionary = session.tavern.run_operation("restore_clearance")
	if not expect(not duplicate["ok"] and session.terminal_threads.snapshot() == snapshot, "single-use clearance cannot be replayed"):
		return false
	panel._operate("screen_taunt")
	panel._operate("blindspot_archive")
	if not expect(not session.terminal_threads.opening_line("kakine_teitoku").is_empty()
			and not session.terminal_threads.contact_topic("shirai_kuroko").is_empty(), "broadcast and archive create live conversation gates"):
		return false
	await _shot("terminal-inbox")
	_press_t()
	await _frames(2)
	return expect(not is_instance_valid(hub.terminal), "T closes the terminal")

func _street_battle() -> bool:
	var hub: Node = current_scene.hub
	var enemy := {"name": Bonds.person(CONTACT)["name"], "hp": 1, "shield": 0, "cast_id": CONTACT}
	if not expect(hub.open_turn_battle("街头切磋", enemy, func(_outcome: String) -> void: pass), "open a real street turn battle"):
		return false
	if not expect(await BattleDriver.win(hub.turn_battle), "win the street encounter"):
		return false
	hub.turn_battle.return_button.pressed.emit()
	await _frames(2)
	return expect(not session.terminal_threads.message("%s:spar:%d" % [CONTACT, TEST_DAY]).is_empty()
		and session.dual_identity_memory.impression(CONTACT)["armor_awe"] > 0, "street settlement delivers a note and carries the impression")

func _home() -> bool:
	session.advance_city_time(EVENING - session.city_calendar.minute)
	current_scene.hub.set_weather("rain", false)
	session.enter_station_residence(current_scene.hub.weather.current)
	await scene_changed
	await _frames(6)
	var home := current_scene
	if not expect(home.scene_file_path == session.STATION_RESIDENCE, "enter the live Futsuka residence"):
		return false
	# 首次包裹交接优先。完成这一轮后，走回物业进入当晚寒暄。
	var dialogue := await _home_at(&"concierge")
	if not expect(is_instance_valid(dialogue) and session.apartment_case_status()["ready"], "the original parcel case still opens first"):
		return false
	dialogue.select(0)
	dialogue.close()
	await _frames(2)
	dialogue = await _home_at(&"concierge")
	if not expect(is_instance_valid(dialogue) and dialogue.speaker_label.text == "岩濑" and dialogue.text_label.text.contains("未读")
			and dialogue.text_label.text.contains("食蜂") and dialogue.text_label.text.contains("湿伞") and dialogue.text_label.text.contains("大霸星祭"),
			"concierge remembers today's contacts, unread notes and rain"):
		return false
	await _shot("apartment-evening-return")
	dialogue.select(0)
	if not expect(dialogue.reply.contains("连廊"), "take the next-day street tip"):
		return false
	dialogue.close()
	await _frames(2)
	home.puppet.health = 60
	dialogue = await _home_at(&"guest")
	if not expect(is_instance_valid(dialogue) and dialogue.options[0]["label"].contains("食蜂"), "the terminal appointment appears in the live tea seat list"):
		return false
	dialogue.select(0)
	if not expect(dialogue.speaker_label.text == Bonds.person(CONTACT)["name"] and dialogue.reply.contains("猜谜")
			and home.puppet.health > 60 and session.tavern.guests().is_empty(), "host a distinct tea scene with healing and a daily limit"):
		return false
	dialogue.close()
	await _frames(2)
	dialogue = await _home_at(&"rest")
	if not expect(is_instance_valid(dialogue) and dialogue.text_label.text.contains("人情调度 3 次") and dialogue.text_label.text.contains("送出饮料 1 份")
			and session.city_calendar.day_offset == TEST_DAY, "the bed summarizes the day's activity before any time advances"):
		return false
	dialogue.select(0)
	return expect(session.city_calendar.day_offset == TEST_DAY + 1 and session.city_calendar.minute == 420
		and home.puppet.health == home.puppet.maximum_health()
		and not session.terminal_threads.message("%s:next:%d" % [CONTACT, TEST_DAY + 1]).is_empty(), "confirm rest to 07:00 with full health and next-day mail")

func _round_trip() -> bool:
	var memory: Dictionary = session.dual_identity_memory.snapshot()
	var mail: Dictionary = session.terminal_threads.snapshot()
	var history: Array = session.bonds.get_chat(CONTACT).duplicate(true)
	var disk: Dictionary = session.save_manager.load_from(save_path)
	if not expect(disk.get("version") == 1 and disk.get("dual_identity_memory") == memory and disk.get("terminal_threads") == mail,
			"autosave contains both complete v1 payloads"):
		return false
	var checkpoint: Dictionary = session._build_save_payload("wave2_qa", "归途检查", false)
	if not expect(checkpoint.get("dual_identity_memory") == memory and checkpoint.get("terminal_threads") == mail,
			"manual checkpoint construction includes every Wave 2 field"):
		return false
	session.start_new_chapter(false)
	if not expect(session.dual_identity_memory.snapshot().is_empty() and session.terminal_threads.messages.is_empty(), "new chapter clears Wave 2 state"):
		return false
	if not expect(session.continue_from_save(save_path), "reload the Wave 2 autosave"):
		return false
	await scene_changed
	return expect(session.dual_identity_memory.snapshot() == memory and session.terminal_threads.snapshot() == mail
		and session.bonds.get_chat(CONTACT) == history and session.city_calendar.day_offset == TEST_DAY + 1,
		"impressions, chat, inbox, choices and operation state all round-trip")

func _home_at(id: StringName) -> Control:
	var marker: Marker3D = current_scene.get_marker(id)
	await _place(marker.global_position)
	_press(&"interact")
	await _frames(2)
	return current_scene.parcel_dialogue

func _place(at: Vector3) -> void:
	current_scene.puppet.recover_platform(at + Vector3.UP * 0.075)
	await _frames(8)

func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func _button(parent: Node, prefix: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text.begins_with(prefix):
			return button
	return null

func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)

func _press_t() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_T
	event.keycode = KEY_T
	event.unicode = 116
	event.pressed = true
	root.push_input(event)

func _shot(name: String) -> void:
	if shots.is_empty():
		return
	await create_timer(0.25).timeout
	for _frame in 8:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	expect(image.get_size() == WINDOW_SIZE and image.save_png(shots.path_join(name + ".png")) == OK, "captured 1600×900 " + name)

func expect(condition: bool, detail: String) -> bool:
	if condition:
		print("WAVE2_PASS: " + detail)
	else:
		printerr("WAVE2_TAVERN_FAILED: " + detail)
		session.save_manager.delete_save(save_path)
		quit(1)
	return condition
