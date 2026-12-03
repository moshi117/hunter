extends RefCounted

const Bonds := preload("res://world/bond_manager.gd")
const Trade := preload("res://world/trade_manager.gd")
const Calendar := preload("res://world/city_calendar.gd")
const CityLife := preload("res://world/city_life.gd")
const Reactions := preload("res://world/tavern_reactions.gd")
const Threads := preload("res://world/terminal_threads.gd")
const FAMILIAR_LEVEL := 2
const MAX_MORNING_MAIL := 3
const REST_MINUTE := 7 * 60
const SAVE_ERROR := "记录暂未保存，可以再试一次。"

var session: Node

func setup(owner: Node) -> void:
	session = owner

func _day() -> int:
	return session.city_calendar.day_offset

func _daily() -> Dictionary:
	return session.terminal_threads.day_record(_day())

func _snapshot() -> Dictionary:
	return {"memory": session.dual_identity_memory.snapshot(), "terminal": session.terminal_threads.snapshot(),
		"bonds": session.bonds.snapshot(), "trade": session.trade.snapshot()}

func _commit(before: Dictionary) -> bool:
	# 礼物、关系和来信一同落盘，写入失败时一起退回。
	if session._save_exploration(true) == OK:
		session.terminal_updated.emit()
		return true
	session.dual_identity_memory.restore(before["memory"])
	session.terminal_threads.restore(before["terminal"])
	session.bonds.restore(before["bonds"])
	session.trade.restore(before["trade"])
	return false

func _see(char_id: String) -> void:
	var seen: Array = _daily()["seen"]
	if char_id not in seen:
		seen.append(char_id)

func contact_arrived(char_id: String) -> String:
	var line: String = session.terminal_threads.opening_line(char_id)
	if char_id in _daily()["seen"] and line.is_empty():
		return ""
	var before := _snapshot()
	_see(char_id)
	session.terminal_threads.openers.erase(char_id)
	_commit(before)
	return line

func prepare_action(char_id: String, id: String, spoken: String = "", selected_drink: String = "") -> Dictionary:
	if not session.bonds.contact_available(char_id, session.public_story_day()) or (id != "talk" and id not in Reactions.action_ids(char_id)):
		return {"ok": false, "message": "这会儿不适合从这里开口。"}
	if id != "drink":
		return _reaction(char_id, id, "", spoken)
	var drinks: Array[String] = []
	for drink: String in Trade.catalog()["vending"]:
		if session.trade.quantity(drink) > 0:
			drinks.append(drink)
	if drinks.is_empty():
		return {"ok": false, "message": "背包里没有可分享的饮料。街角贩卖机有热玉米浓汤和焙茶。"}
	if selected_drink.is_empty() and drinks.size() > 1:
		return {"drinks": drinks}
	var drink: String = drinks[0] if selected_drink.is_empty() else selected_drink
	if drink not in drinks:
		return {"ok": false, "message": "背包里已经没有这罐饮料了。"}
	return _reaction(char_id, id, drink, spoken)

func _reaction(char_id: String, id: String, drink: String, spoken: String) -> Dictionary:
	return Reactions.reaction(char_id, id, drink, spoken, session.dual_identity_memory.impression(char_id),
		session.bonds.get_chat(char_id), session.bonds.level(char_id) >= FAMILIAR_LEVEL)

func settle_action(char_id: String, action: Dictionary, reply: String, extra_bond: int = 0) -> Dictionary:
	var before := _snapshot()
	var day := _daily()
	var drink: String = action["drink"]
	if not drink.is_empty():
		if not session.trade.remove_one(drink):
			return {"ok": false, "message": "背包里已经没有这罐饮料了。"}
		day["drinks"] += 1
	_see(char_id)
	var event_key := "%s:%s" % [char_id, action["id"]]
	var actual := 0
	if event_key not in day["events"]:
		day["events"].append(event_key)
		var delta: Array = action["delta"]
		_impression(char_id, delta, action["tag"], action["text"])
		actual = _bond(char_id, int(delta[3]) + extra_bond, action["reason"])
		if not str(action["mail"]).is_empty():
			session.terminal_threads.deliver(char_id, action["mail"], _day())
	session.bonds.append_chat(char_id, "user", action["text"])
	session.bonds.append_chat(char_id, "assistant", reply)
	if not _commit(before):
		return {"ok": false, "message": SAVE_ERROR}
	if not drink.is_empty():
		session.trade_updated.emit()
	return {"ok": true, "delta": actual}

func _bond(char_id: String, change: int, reason: String) -> int:
	var actual: int = session.bonds.add_delta(char_id, change)
	if actual != 0:
		session.bonds.log_event(char_id, session.public_story_day(), actual, reason)
	return actual

func _impression(char_id: String, delta: Array, tag: String, summary: String) -> void:
	var previous: Dictionary = session.dual_identity_memory.impression(char_id)
	session.dual_identity_memory.record_event(char_id, int(delta[0]), int(delta[1]), int(delta[2]), tag, summary)
	var current: Dictionary = session.dual_identity_memory.impression(char_id)
	_daily()["suspicion"] += int(current["suspicion"]) - int(previous["suspicion"])

func buy_drink(id: String) -> Dictionary:
	if id not in Trade.catalog()["vending"]:
		return {"ok": false, "message": "贩卖机暂时没有这一款。"}
	var before := _snapshot()
	var result: Dictionary = session.trade.purchase(id, int(Trade.item(id)["price"]))
	if result["ok"]:
		if not _commit(before):
			return {"ok": false, "message": SAVE_ERROR}
		session.trade_updated.emit()
	return result

func mark_read(id: String) -> bool:
	var entry: Dictionary = session.terminal_threads.message(id)
	if entry.is_empty() or entry["read"]:
		return false
	var before := _snapshot()
	entry["read"] = true
	return _commit(before)

func reply_to(id: String, index: int) -> Dictionary:
	var choices: Array = Threads.catalog()["replies"]
	var entry: Dictionary = session.terminal_threads.message(id)
	if entry.is_empty() or entry["receipt"] or entry["choice"] >= 0 or index < 0 or index >= choices.size():
		return {"ok": false, "message": "这条短讯已经处理完毕。"}
	var before := _snapshot()
	var choice: Dictionary = choices[index]
	var char_id: String = entry["character"]
	var daily_key := "%s:terminal_reply" % char_id
	entry["read"] = true
	entry["choice"] = index
	if daily_key not in _daily()["events"]:
		_daily()["events"].append(daily_key)
		_bond(char_id, int(choice["delta"][3]), "终端短讯")
		_impression(char_id, choice["delta"], "answered_private_message", choice["label"])
	var catalog := Threads.catalog()
	var thread: Dictionary = catalog["threads"].get(char_id, {})
	var receipt: String = choice["receipt"]
	if choice.get("appointment", false):
		session.terminal_threads.invitations[char_id] = _day()
		receipt = thread.get("tea", receipt)
	elif index == 0:
		receipt = thread.get("ack", receipt)
	# 回执沿用原短讯的唯一编号，防止多条同日短讯覆盖彼此。
	session.terminal_threads.deliver(char_id, "reply:" + id, _day(), receipt, true)
	if not _commit(before):
		return {"ok": false, "message": SAVE_ERROR}
	return {"ok": true, "reply": receipt}

func run_operation(id: String) -> Dictionary:
	var config: Dictionary = Threads.catalog()["operations"].get(id, {})
	if not session.city_life_unlocked() or config.is_empty() or session.terminal_threads.operation_used(id, _day()):
		return {"ok": false, "message": "这项调度目前不可用。"}
	var before := _snapshot()
	session.terminal_threads.operations[id] = _day()
	_daily()["favors"] += 1
	for char_id: String in config["targets"]:
		var target: Dictionary = config["targets"][char_id]
		_impression(char_id, config["delta"], config["tag"], config["label"])
		_bond(char_id, int(config["delta"][3]), config["label"])
		if target.has("mail"):
			session.terminal_threads.deliver(char_id, id, _day(), target["mail"])
		if target.has("opener"):
			session.terminal_threads.openers[char_id] = id
	if not _commit(before):
		return {"ok": false, "message": SAVE_ERROR}
	return {"ok": true, "reply": config["result"]}

func resolve_field_event(id: String, cast_ids: Array, title: String, route: Dictionary, response: Dictionary) -> Dictionary:
	var threads: Threads = session.terminal_threads
	if not threads.field_event_pending(id, _day()):
		return {"ok": false, "message": "这次碰面已经结束。"}
	var before := _snapshot()
	var delta: Array = route["delta"]
	var reply: String = response["reply"]
	var item: String = route.get("item", "")
	var shared_drink: bool = not item.is_empty() and session.trade.remove_one(item)
	if shared_drink:
		_daily()["drinks"] += 1
		delta = route["with_item_delta"]
		reply = response["with_item_reply"]
	# 完成记录、消耗、双身份印象与回执共用同一次存档写入。
	threads.resolved_field_events[id] = threads.operations[id]
	for char_id: String in cast_ids:
		_see(char_id)
		if threads.openers.get(char_id) == id:
			threads.openers.erase(char_id)
		_impression(char_id, delta, route["tag"], route["label"])
		_bond(char_id, int(delta[3]), title)
	if response.has("receipt"):
		threads.deliver(cast_ids[0], "field:" + id, _day(), response["receipt"], true)
	if not _commit(before):
		return {"ok": false, "message": SAVE_ERROR}
	if shared_drink:
		session.trade_updated.emit()
	return {"ok": true, "reply": reply}

func record_combat_event(char_id: String, outcome: String, warehouse: bool = false) -> void:
	var config: Dictionary = Reactions.catalog()["combat"]
	if outcome not in ["transformed", "victory", "defeat"] or (not warehouse and Bonds.person(char_id).is_empty()):
		return
	var key := "%s:combat:%s" % ["warehouse" if warehouse else char_id, outcome]
	if key in _daily()["events"]:
		return
	var before := _snapshot()
	_daily()["events"].append(key)
	var targets: Array = config["warehouse_contacts"] if warehouse else [char_id]
	var summary := "港区传来装甲行动的消息。" if warehouse else "记住了街头交手时双方的进退。"
	for target: String in targets:
		_impression(target, config[outcome], "combat_" + outcome, summary)
	if not warehouse and outcome != "transformed":
		_see(char_id)
		session.terminal_threads.deliver(char_id, "spar", _day())
		var faction := str(Bonds.faction_of(char_id).get("id", ""))
		if outcome == "victory" and not faction.is_empty():
			for ally in Bonds.faction_members(faction):
				if ally != char_id:
					_impression(ally, config["faction_echo"], "heard_of_street_spar", "听到同伴转述了街头交手。")
	_commit(before)

func rollover() -> bool:
	var threads: Threads = session.terminal_threads
	var previous: Dictionary = threads.today
	if int(previous.get("day", -1)) >= _day():
		return false
	var sent_to := _deliver_appointment_followups(threads)
	if previous.is_empty() and sent_to.is_empty():
		return false
	threads.day_record(_day())
	for char_id in threads.invitations.keys():
		if int(threads.invitations[char_id]) < _day():
			threads.invitations.erase(char_id)
	var candidates: Array = previous.get("seen", []).duplicate()
	candidates.reverse()
	for char_id in Threads.catalog()["threads"]:
		if char_id not in candidates and session.bonds.level(char_id) >= FAMILIAR_LEVEL:
			candidates.append(char_id)
	var sent := sent_to.size()
	for char_id: String in candidates:
		if char_id not in sent_to and session.bonds.contact_available(char_id, session.public_story_day()) \
				and threads.deliver(char_id, "next", _day()):
			sent += 1
			if sent >= MAX_MORNING_MAIL:
				break
	return true

func _deliver_appointment_followups(threads: Threads) -> Array[String]:
	var sent_to: Array[String] = []
	for char_id: String in Threads.catalog().get("appointment_followups", {}):
		var memory: Dictionary = session.appointments.get("memories", {}).get(char_id, {})
		if int(memory.get("day", -2)) != _day() - 1:
			continue
		var notes: Array = Threads.catalog()["appointment_followups"][char_id]
		var choice := int(memory.get("option", -1))
		if choice >= 0 and choice < notes.size() and threads.deliver(char_id, "appointment_next", _day(), notes[choice]):
			sent_to.append(char_id)
	return sent_to

func _names() -> String:
	var names := PackedStringArray()
	for char_id: String in _daily()["seen"].slice(0, 6):
		names.append(str(Bonds.person(char_id)["name"]))
	var extra: int = _daily()["seen"].size() - names.size()
	return ("、".join(names) + (" 等 %d 人" % (names.size() + extra) if extra > 0 else "")) if not names.is_empty() else "暂无会面记录"

func evening_line(weather: String) -> String:
	var unread: int = session.terminal_threads.unread_count()
	var outside := "伞架在门边，湿伞先搁这儿吧。" if weather == "rain" else "回来了？站台散场后，楼里总算安静了些。"
	var mail := "个人终端还有 %d 封未读，坐下慢慢看吧。" % unread if unread > 0 else "有消息就坐下慢慢回，别堵在门口。"
	var festival := CityLife.bulletin_entry(session.city_calendar)
	var news := ""
	if not festival.is_empty():
		news = "\n%s。%s" % [festival["title"], festival["detail"]]
	return "%s 今日碰面：%s。%s%s" % [outside, _names(), mail, news]

func take_tip(weather: String) -> Dictionary:
	var day := _daily()
	var line: String = Threads.catalog()["tips"]["rain" if weather == "rain" else "evening"]
	if not day["tip"]:
		var before := _snapshot()
		day["tip"] = true
		if not _commit(before):
			return {"ok": false, "message": SAVE_ERROR}
	return {"ok": true, "reply": line}

func guests() -> Array[String]:
	var result: Array[String] = []
	if _daily()["guest"]:
		return result
	for char_id: String in Bonds.all_people():
		var episode := Reactions.tea_episode(char_id)
		if _day() < int(episode.get("earliest_day", 0)):
			continue
		var invited: bool = int(session.terminal_threads.invitations.get(char_id, -1)) == _day()
		if session.bonds.contact_available(char_id, session.public_story_day()) and (invited or session.bonds.level(char_id) >= FAMILIAR_LEVEL):
			if invited:
				result.push_front(char_id)
			else:
				result.append(char_id)
	return result

func host_guest(char_id: String, choice: int = -1) -> Dictionary:
	if char_id not in guests():
		return {"ok": false, "message": "今天的茶座已经收好，改日再约吧。"}
	var before := _snapshot()
	var clock_before: Dictionary = session.city_calendar.snapshot()
	var slot_before: String = session.open_world_time_slot
	var tea: Dictionary = Reactions.catalog()["tea"]
	var line := Reactions.tea_line(char_id)
	var episode := Reactions.tea_episode(char_id)
	var branch: Dictionary = {}
	if not episode.is_empty():
		var branches: Array = episode["branches"]
		if choice < 0 or choice >= branches.size():
			return {"ok": false, "message": "先和客人把话聊完吧。"}
		branch = branches[choice]
		line = branch["close"]
	_daily()["guest"] = true
	session.terminal_threads.invitations.erase(char_id)
	_see(char_id)
	var summary: String = branch.get("memory", "在二楼会客区一起喝茶。")
	_impression(char_id, tea["delta"], tea["tag"], summary)
	if not branch.is_empty():
		session.dual_identity_memory.record_event(char_id, 0, 0, 0, episode["tag"], summary)
	var gain := _bond(char_id, int(tea["delta"][3]), "二楼茶座")
	session.advance_city_time(tea["minutes"], false)
	if not _commit(before):
		session.city_calendar.restore(clock_before)
		session.open_world_time_slot = slot_before
		return {"ok": false, "message": SAVE_ERROR}
	return {"ok": true, "reply": "%s\n好感 %+d · 放松，恢复生命" % [line, gain],
		"heal": int(tea["heal"])}

func return_summary() -> String:
	var day := _daily()
	return "今日碰面：%s\n送出饮料 %d 份　·　人情调度 %d 次　·　疑点净变化 %+d\n确认后休息到明早 07:00，恢复生命。" % [
		_names(), day["drinks"], day["favors"], day["suspicion"]]

func rest_until_morning() -> Dictionary:
	if _day() >= Calendar.MAX_DAY:
		return {"ok": false, "message": "今天已到日程上限。"}
	var minutes: int = Calendar.MINUTES_PER_DAY - session.city_calendar.minute + REST_MINUTE
	var result: Dictionary = session.wait_at_public_rest(minutes)
	if result["ok"]:
		result["reply"] = "休息好了　·　%s。个人终端可查看新来信。" % session.city_calendar.label()
	return result
