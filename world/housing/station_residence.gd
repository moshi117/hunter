extends "res://world/housing/apartment07/apartment07.gd"

const Protagonist := preload("res://protagonist_profile.gd")

const Trade := preload("res://world/trade_manager.gd")
const Calendar := preload("res://world/city_calendar.gd")
const StreetDialogue := preload("res://world/street_dialogue.gd")
const CityLife := preload("res://world/city_life.gd")
const CityJournal := preload("res://world/city_journal.gd")
const Appointments := preload("res://world/appointments.gd")
const SampleCase := preload("res://world/sample_case.gd")
const Bonds := preload("res://world/bond_manager.gd")
const TeaReactions := preload("res://world/tavern_reactions.gd")
const GUEST_PAGE_SIZE := 3
const PARCEL_MARKERS := [&"concierge", &"parcel", &"neighbor_evening"]

@export var property_id := "d07_station_residence"

var parcel_dialogue: StreetDialogue
var storage_ui: Control
var storage_list: ItemList
var stow_button: Button
var take_button: Button
var _neighbor_hours: Array = []
@onready var _neighbor_spot := get_node_or_null(^"ResidentSpots/NeighborEvening") as Node3D

func _ready() -> void:
	super()
	if not _parcel_case_enabled():
		return
	for step: Dictionary in GameSession.apartment_case_catalog.get("steps", {}).values():
		if step.get("marker") == "neighbor_evening" and step.has("availability"):
			_neighbor_hours = step["availability"]
			break
	_refresh_neighbor()

func _refresh_neighbor() -> void:
	if not is_instance_valid(_neighbor_spot) or _neighbor_hours.is_empty():
		return
	var minute: int = GameSession.city_calendar.minute
	_neighbor_spot.visible = minute >= int(_neighbor_hours[0]) and minute < int(_neighbor_hours[1])

func _physics_process(delta: float) -> void:
	if is_instance_valid(storage_ui) or is_instance_valid(parcel_dialogue):
		puppet.desire = Vector3.ZERO
		return
	super(delta)

func _process(delta: float) -> void:
	if is_instance_valid(parcel_dialogue):
		return
	super(delta)
	if is_instance_valid(storage_ui):
		_prompt.text = ""
		return
	GameSession.tick_city_clock(delta)
	if _parcel_case_enabled():
		_refresh_neighbor()
		var nearest := _nearest_interaction()
		var marker: StringName = nearest[0] if not nearest.is_empty() else &""
		var status := GameSession.apartment_case_status()
		var key: String = GameSession.get_action_hint("interact", "", true)
		if not status.is_empty() and status["ready"] and marker == StringName(status["step"].get("marker", "")):
			_prompt.text = "%s　%s" % [key, status["title"]]
		elif marker == &"desk" and (GameSession.journal_archive >= 0 or _can_archive()):
			_prompt.text = "%s　城市手记" % key
		elif marker == &"cook" and GameSession.city_life_unlocked():
			_prompt.text = "%s　在家备餐" % key
		elif marker == &"neighbor_day" and GameSession.city_life_unlocked():
			_prompt.text = "%s　和藤原聊聊" % key
		elif marker == &"concierge" and _evening_return_available():
			_prompt.text = "%s　岩濑 · 归途寒暄" % key
		elif marker == &"guest" and GameSession.city_life_unlocked():
			_prompt.text = "%s　二楼茶座" % key
		elif marker == &"neighbor_evening" and is_instance_valid(_neighbor_spot) and not _neighbor_spot.visible:
			_prompt.text = "%s　小野门口" % key

func _residence_status() -> String:
	return "自家公寓　·　%s" % ("二楼" if puppet.global_position.y > 2.8 else "大堂")

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(parcel_dialogue):
		parcel_dialogue.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(storage_ui):
		if event.is_action_pressed(&"pause"):
			_close_storage()
		get_viewport().set_input_as_handled()
		return
	super(event)

func interact(id: StringName) -> void:
	if is_instance_valid(parcel_dialogue):
		return
	var status: Dictionary = GameSession.apartment_case_status() if _parcel_case_enabled() else {}
	if not status.is_empty() and id in PARCEL_MARKERS and is_at_apartment_point(id):
		if StringName(status["step"].get("marker", "")) == id and status["ready"]:
			_open_parcel_dialogue(status, id)
			return
		if id == &"parcel" or StringName(status["step"].get("marker", "")) == id:
			_notice(_parcel_hint(status))
			return
	if id == &"neighbor_day" and is_at_apartment_point(id):
		var phase: String = GameSession.sample_neighbor_phase()
		if not phase.is_empty():
			var entry: Dictionary = SampleCase.catalog()["neighbor"]
			_show_parcel_dialogue({
				"title": SampleCase.catalog()["title"], "speaker": entry["speaker"],
				"line": entry["hint"] if phase == "hint" else entry["next"],
				"options": [{"label": entry["accept"] if phase == "hint" else "说说回执结果"}],
				"choose": func(index: int) -> Dictionary: return GameSession.submit_sample_step(phase, index),
			})
			return
		if GameSession.city_life_unlocked():
			_show_parcel_dialogue({"title": "邻里闲聊", "speaker": "藤原", "line": Appointments.data()["fujiwara_hint"]})
			return
	match id:
		&"entry":
			GameSession.exit_station_residence()
		&"concierge":
			if _evening_return_available() and is_at_apartment_point(id):
				_open_evening_return()
			else:
				super(id)
		&"guest":
			if _parcel_case_enabled() and GameSession.city_life_unlocked() and is_at_apartment_point(id):
				_open_guest_menu()
			else:
				super(id)
		&"cook":
			if _parcel_case_enabled() and GameSession.city_life_unlocked():
				_open_home_activity("home_breakfast")
			else:
				super(id)
		&"desk":
			if _parcel_case_enabled() and is_at_apartment_point(&"desk") and (GameSession.journal_archive >= 0 or _can_archive()):
				_open_city_journal()
				return
			var summary := "%s　·　零钱 ¥%d　·　存款 ¥%d" % [GameSession.city_calendar.label(), GameSession.trade.credits, GameSession.housing.bank]
			if _parcel_case_enabled() and GameSession.sample_case_progress.get("result", "") == "c":
				summary += "\n私人备忘 · 装卸平台留下现场关注记录。"
			if _can_wait_for_neighbor(status) and is_at_apartment_point(&"desk"):
				_offer_neighbor_wait(status, summary)
			else:
				_notice(summary if status.is_empty() else _parcel_hint(status) + "\n" + summary)
		&"rest":
			if not GameSession.city_life_unlocked():
				_notice("完成首日交接后，可以在家休息到明早。")
				return
			if _parcel_case_enabled() and is_at_apartment_point(id):
				_open_return_summary()
				return
			var until_morning := posmod(420 - GameSession.city_calendar.minute, Calendar.MINUTES_PER_DAY)
			GameSession.advance_city_time(until_morning if until_morning > 0 else Calendar.MINUTES_PER_DAY)
			_notice("休息好了　·　" + GameSession.city_calendar.label())
		&"storage":
			_open_storage()
		&"neighbor_evening":
			if is_instance_valid(_neighbor_spot) and not _neighbor_spot.visible:
				_notice("小野这会儿不在走廊。晚班回来后，通常会在门口坐一会儿。")
			else:
				super(id)
		_:
			super(id)

func _evening_return_available() -> bool:
	return _parcel_case_enabled() and GameSession.city_life_unlocked() and GameSession.city_calendar.time_slot() in ["evening", "night"]

func _open_evening_return() -> void:
	var weather: String = GameSession.station_arrival_weather
	_show_parcel_dialogue({"title": "二日庭 · 傍晚归途", "speaker": "岩濑", "portrait_id": "shopkeeper", "roomy": true,
		"line": GameSession.tavern.evening_line(weather),
		"options": [{"label": "听听明日街区小贴士"}, {"label": "上楼休息"}],
		"choose": func(index: int) -> Dictionary:
			return GameSession.tavern.take_tip(weather) if index == 0 else {"ok": true},
	})

func _open_guest_menu() -> void:
	var ids: Array[String] = GameSession.tavern.guests()
	var spec := _guest_page(ids, 0) if not ids.is_empty() else {
		"line": "今天的茶座已收好。" if GameSession.terminal_threads.day_record(GameSession.city_calendar.day_offset)["guest"]
		else "沙发旁备了两只杯子。与熟络的朋友交谈，或在终端约好今晚的碰面，再回来坐坐。"}
	spec.merge({"title": "二日庭 · 二楼茶座", "speaker": "会客区", "roomy": true})
	_show_parcel_dialogue(spec)

func _guest_page(ids: Array[String], offset: int) -> Dictionary:
	var options: Array[Dictionary] = []
	var page := ids.slice(offset, offset + GUEST_PAGE_SIZE)
	for id in page:
		options.append({"label": "邀请 " + str(Bonds.person(id)["name"])})
	var has_more := ids.size() > GUEST_PAGE_SIZE
	if has_more:
		options.append({"label": "下一页" if offset + GUEST_PAGE_SIZE < ids.size() else "回到第一页"})
	return {"line": "茶已经沏好。今天可以邀请一位朋友上楼坐一会儿。", "options": options,
		"choose": func(index: int) -> Dictionary:
			if has_more and index == page.size():
				var next := offset + GUEST_PAGE_SIZE
				return {"turn": _guest_page(ids, next if next < ids.size() else 0)}
			return _serve_guest(page[index]),
	}

func _serve_guest(char_id: String) -> Dictionary:
	var episode := TeaReactions.tea_episode(char_id)
	if episode.is_empty():
		return _finish_guest(char_id)
	var branches: Array = episode["branches"]
	var choices: Array[Dictionary] = []
	for branch: Dictionary in branches:
		choices.append({"label": branch["label"]})
	var opening := _guest_turn(char_id, episode["open"], "neutral")
	opening["options"] = choices
	opening["choose"] = func(index: int) -> Dictionary:
		var branch: Dictionary = branches[index]
		var answer := _guest_turn(char_id, branch["answer"], branch["emotion"])
		answer["options"] = [{"label": branch["continue"]}]
		answer["choose"] = func(_next: int) -> Dictionary:
			var closing := _guest_turn(char_id, branch["last"], branch["emotion"])
			closing["options"] = [{"label": "送客 · 收好茶具"}]
			closing["choose"] = func(_confirm: int) -> Dictionary: return _finish_guest(char_id, index)
			return {"turn": closing}
		return {"turn": answer}
	return {"turn": opening}

func _guest_turn(char_id: String, line: String, emotion: String) -> Dictionary:
	return {"line": line, "speaker": Bonds.person(char_id)["name"], "character_id": char_id,
		"emotion": emotion, "player_emotion": "shy"}

func _finish_guest(char_id: String, choice: int = -1) -> Dictionary:
	var result: Dictionary = GameSession.tavern.host_guest(char_id, choice)
	if result["ok"]:
		puppet.health = mini(puppet.maximum_health(), puppet.health + int(result["heal"]))
		var person := Bonds.person(char_id)
		result.merge({"speaker": person["name"], "character_id": char_id,
			"portrait": person.get("portrait", ""), "player_emotion": "shy"})
	return result

func _open_return_summary() -> void:
	_show_parcel_dialogue({"title": "今日归途小结", "speaker": "床铺", "roomy": true, "ambient": true,
		"line": GameSession.tavern.return_summary(),
		"options": [{"label": "确认休息 · 明早 07:00"}, {"label": "再待一会儿"}],
		"choose": func(index: int) -> Dictionary:
			if index != 0 or not is_at_apartment_point(&"rest"):
				return {"ok": true}
			var result: Dictionary = GameSession.tavern.rest_until_morning()
			if result["ok"]:
				puppet.recover_platform(puppet.global_position)
				puppet.health = puppet.maximum_health()
			return result,
	})

func _open_home_activity(id: String) -> void:
	var activity: Dictionary = CityLife.activity(id)
	var status: Dictionary = GameSession.city_activity_status(id)
	var options: Array[Dictionary] = []
	if status["code"] == "available":
		for item: Dictionary in activity["options"]:
			var error: String = GameSession.city_activity_option_error(activity, item)
			var detail := "%d 分钟" % int(item["minutes"]) if error.is_empty() else error
			options.append({"label": "%s（%s）" % [item["label"], detail], "disabled": not error.is_empty()})
	var choose := func(index: int) -> Dictionary: return GameSession.complete_city_activity(id, index)
	_show_parcel_dialogue({"title": activity["title"], "speaker": activity["speaker"],
		"line": activity["line"] if status["code"] == "available" else status["label"], "options": options, "choose": choose})

func _can_archive() -> bool:
	return GameSession.city_life_unlocked() and CityJournal.completed_entries(GameSession).size() >= int(CityJournal.data()["threshold"])

func _open_city_journal() -> void:
	var data := CityJournal.data()
	var choices: Array[Dictionary] = []
	var line: String = data["done"]
	if GameSession.journal_archive < 0:
		line = data["ready"]
		for ending: Dictionary in data["closing"]:
			choices.append({"label": ending["label"]})
	else:
		line = str(data["closing"][GameSession.journal_archive]["line"]) + "\n" + str(data["done"])
	_show_parcel_dialogue({"title": data["title"], "speaker": Protagonist.display_name(), "line": line,
		"options": choices, "choose": GameSession.archive_city_journal})

func _parcel_case_enabled() -> bool:
	return scene_file_path == GameSession.STATION_RESIDENCE and property_id == GameSession.STATION_HOME

func is_at_owned_home_service(id: String, marker: StringName) -> bool:
	if property_id != id or not GameSession.housing.owns(id) or not is_instance_valid(puppet):
		return false
	var point := _nearest_interaction()
	return not point.is_empty() and point[0] == marker

func is_at_apartment_point(marker: StringName) -> bool:
	if not _parcel_case_enabled():
		return false
	var point := _nearest_interaction()
	return not point.is_empty() and point[0] == marker

func _parcel_hint(status: Dictionary) -> String:
	var detail: String = status["step"]["objective"]
	if status["ready"]:
		return detail
	var day: String = Calendar.date_label(status["next_day"])
	var at: String = Calendar.clock_label(status["next_minute"])
	var window: Array = status["step"].get("availability", [])
	if window.is_empty():
		return "%s\n%s 起可回访" % [detail, day]
	return "%s\n下次可办 %s %s" % [detail, day, at]

func _input(event: InputEvent) -> void:
	if not is_instance_valid(parcel_dialogue):
		return
	if event.is_action(&"interact") or event.is_action(&"pause") or event.is_action(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			parcel_dialogue.handle_input(event)

func _can_wait_for_neighbor(status: Dictionary) -> bool:
	return not status.is_empty() and not status["ready"] and status["step"].get("marker") == "neighbor_evening" \
		and status["step"].has("availability")

func _offer_neighbor_wait(status: Dictionary, summary: String) -> void:
	_show_parcel_dialogue({
		"title": status["title"], "speaker": "工作台", "line": _parcel_hint(status) + "\n" + summary,
		"options": [{"label": "等到小野回家"}, {"label": "先去做别的"}],
		"choose": func(index: int) -> Dictionary:
			if index == 0:
				return GameSession.wait_for_apartment_neighbor(status["id"])
			return {"ok": true}
	})


func _open_parcel_dialogue(status: Dictionary, marker: StringName) -> void:
	var step: Dictionary = status["step"]
	var options: Array[Dictionary] = []
	for choice: Dictionary in step["choices"]:
		var label: String = choice["label"]
		var minutes: int = int(choice["minutes"])
		var suffix := " · %d 分钟" % minutes
		if minutes > 0 and not label.ends_with(suffix):
			label += suffix
		options.append({"label": label})
	_show_parcel_dialogue({
		"title": status["title"], "speaker": step["speaker"], "portrait_id": step["portrait_id"],
		"line": step["line"], "options": options,
		"choose": func(index: int) -> Dictionary:
			return GameSession.submit_apartment_case_step(status["id"], marker, index)
	})

func _show_parcel_dialogue(spec: Dictionary) -> void:
	var ui: Control = _prompt.get_parent()
	parcel_dialogue = StreetDialogue.new()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	puppet.desire = Vector3.ZERO
	puppet.controls_enabled = false
	puppet.play_motion("Idle", 1.0, 0.10)
	_prompt.hide()
	_message.hide()
	_message_until = 0.0
	parcel_dialogue.setup(ui, ui.theme, spec, null)
	parcel_dialogue.closed.connect(_close_parcel_dialogue)

func _close_parcel_dialogue() -> void:
	parcel_dialogue = null
	puppet.controls_enabled = true
	_prompt.show()



func _open_modal(area: Rect2) -> Panel:
	if is_instance_valid(storage_ui):
		return null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	puppet.controls_enabled = false
	puppet.play_motion("Idle", 1.0, 0.10)
	storage_ui = UI.create_layer(self)
	var panel := UI.glass(storage_ui, area)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	return panel

func _open_storage() -> void:
	var panel := _open_modal(Rect2(330, 144, 620, 430))
	if panel == null:
		return
	UI.porcelain_label(panel, "住宅收纳柜", Rect2(22, 13, 400, 31), 24)
	UI.glass_button(panel, "关闭", Rect2(497, 15, 101, 34), _close_storage)
	UI.porcelain_label(panel, "选中一件物品，存入或取出 1 份。", Rect2(24, 55, 572, 26), 16)
	storage_list = ItemList.new()
	storage_list.position = Vector2(24, 94)
	storage_list.size = Vector2(572, 253)
	storage_list.add_theme_font_size_override("font_size", 17)
	storage_list.add_theme_stylebox_override("panel", UI.style(Color("f1f5ef"), Color("b4cbc6"), 9))
	storage_list.add_theme_stylebox_override("selected", UI.style(Color("d5eee5"), Color("90bdb0"), 6))
	storage_list.add_theme_stylebox_override("selected_focus", UI.style(Color("c3e8dc"), Color("79a99b"), 6))
	storage_list.add_theme_color_override("font_color", UI.INK)
	storage_list.add_theme_color_override("font_selected_color", UI.INK)
	panel.add_child(storage_list)
	storage_list.item_selected.connect(_update_storage_buttons)
	stow_button = UI.glass_button(panel, "存入 1 份", Rect2(24, 365, 220, 42), func() -> void: _transfer_item(true))
	take_button = UI.glass_button(panel, "取出 1 份", Rect2(256, 365, 220, 42), func() -> void: _transfer_item(false))
	_refresh_storage()
	storage_list.grab_focus()

func _refresh_storage(keep_id: String = "") -> void:
	storage_list.clear()
	var items := GameSession.housing.stored_items(property_id)
	var ids := items.keys()
	for id in GameSession.trade.inventory.keys():
		if not id in ids:
			ids.append(id)
	ids.sort()
	var keep_index := -1
	for id: String in ids:
		var row := storage_list.add_item("%s　·　背包 %d　/　柜内 %d" % [Trade.item(id).get("name", id), _quantity(id, true), _quantity(id, false)])
		storage_list.set_item_metadata(row, id)
		if id == keep_id:
			keep_index = row
	if ids.is_empty():
		storage_list.add_item("背包和收纳柜都是空的。", null, false)
	elif keep_index >= 0:
		storage_list.select(keep_index)
	_update_storage_buttons(keep_index)

func _quantity(id: String, carrying: bool) -> int:
	var items := GameSession.trade.inventory if carrying else GameSession.housing.stored_items(property_id)
	return int(items.get(id, {}).get("qty", 0))

func _update_storage_buttons(index: int) -> void:
	var id := str(storage_list.get_item_metadata(index)) if index >= 0 else ""
	stow_button.disabled = _quantity(id, true) == 0
	take_button.disabled = _quantity(id, false) == 0

func _transfer_item(into_home: bool) -> void:
	var selected := storage_list.get_selected_items()
	if selected.is_empty():
		return
	var id := str(storage_list.get_item_metadata(selected[0]))
	if GameSession.transfer_housing_item(property_id, id, 1, into_home) == OK:
		_refresh_storage(id)

func _close_storage() -> void:
	storage_ui.get_parent().queue_free()
	storage_ui = null
	puppet.controls_enabled = true
