extends RefCounted

const DATA := "res://data/world/terminal_threads.json"
const Bonds := preload("res://world/bond_manager.gd")
const Calendar := preload("res://world/city_calendar.gd")
const MAX_MESSAGES := 96
const MAX_DAY_EVENTS := 512
static var _catalog: Dictionary = {}

var messages: Array = []
var operations: Dictionary = {}
var resolved_field_events: Dictionary = {}
var openers: Dictionary = {}
var invitations: Dictionary = {}
var today: Dictionary = {}

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if raw is Dictionary:
			_catalog = raw
	return _catalog

static func sanitize(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var result := {"messages": [], "operations": {}, "resolved_field_events": {}, "openers": {}, "invitations": {}, "today": {}}
	var entries: Variant = data.get("messages")
	var seen: Dictionary = {}
	if entries is Array:
		for entry in entries.slice(-MAX_MESSAGES):
			if not entry is Dictionary:
				continue
			var id := str(entry.get("id", "")).substr(0, 128)
			var char_id := str(entry.get("character", ""))
			var day := _day(entry.get("day"))
			var line := str(entry.get("line", "")).substr(0, 300)
			if id.is_empty() or line.is_empty() or day < 0 or seen.has(id) or Bonds.person(char_id).is_empty():
				continue
			seen[id] = true
			var choice := Calendar.bounded_number(entry.get("choice"), -1, -1, catalog()["replies"].size() - 1)
			result["messages"].append({"id": id, "character": char_id, "day": day, "line": line,
				"read": bool(entry.get("read", false)) or choice >= 0, "choice": choice, "receipt": bool(entry.get("receipt", false))})
	var ops: Variant = data.get("operations")
	if ops is Dictionary:
		for id in catalog()["operations"]:
			if _day(ops.get(id)) >= 0:
				result["operations"][id] = _day(ops[id])
	var field_events: Variant = data.get("resolved_field_events")
	if field_events is Dictionary:
		for id in catalog()["field_events"]:
			var resolved_day := _day(field_events.get(id))
			if resolved_day >= 0 and resolved_day <= int(result["operations"].get(id, -1)):
				result["resolved_field_events"][id] = resolved_day
	var saved_openers: Variant = data.get("openers")
	if saved_openers is Dictionary:
		for char_id in saved_openers:
			var op := str(saved_openers[char_id])
			if result["operations"].has(op) and catalog()["operations"][op]["targets"].get(char_id, {}).has("opener"):
				result["openers"][char_id] = op
	var saved_invites: Variant = data.get("invitations")
	if saved_invites is Dictionary:
		for char_id in saved_invites:
			if not Bonds.person(str(char_id)).is_empty() and _day(saved_invites[char_id]) >= 0:
				result["invitations"][char_id] = _day(saved_invites[char_id])
	var saved_today: Variant = data.get("today")
	if saved_today is Dictionary and _day(saved_today.get("day")) >= 0:
		result["today"] = _sanitize_today(saved_today)
	return result

static func _day(value: Variant) -> int:
	return Calendar.bounded_number(value, -1, -1, Calendar.MAX_DAY)

static func _sanitize_today(data: Dictionary) -> Dictionary:
	var result := _new_day(_day(data.get("day")))
	var seen: Variant = data.get("seen")
	if seen is Array:
		for id in seen:
			if id is String and not Bonds.person(id).is_empty() and id not in result["seen"]:
				result["seen"].append(id)
	var events: Variant = data.get("events")
	if events is Array:
		for id in events.slice(-MAX_DAY_EVENTS):
			if id is String and id.length() <= 96 and id not in result["events"]:
				result["events"].append(id)
	for key in ["drinks", "favors"]:
		result[key] = Calendar.bounded_number(data.get(key), 0, 0, 9999)
	result["suspicion"] = Calendar.bounded_number(data.get("suspicion"), 0, -9999, 9999)
	result["guest"] = bool(data.get("guest", false))
	result["tip"] = bool(data.get("tip", false))
	return result

static func _new_day(day: int) -> Dictionary:
	return {"day": day, "seen": [], "events": [], "drinks": 0, "favors": 0, "suspicion": 0, "guest": false, "tip": false}

func restore(raw: Variant) -> void:
	var data := sanitize(raw)
	messages = data["messages"]
	operations = data["operations"]
	resolved_field_events = data["resolved_field_events"]
	openers = data["openers"]
	invitations = data["invitations"]
	today = data["today"]

func snapshot() -> Dictionary:
	return {"messages": messages.duplicate(true), "operations": operations.duplicate(), "openers": openers.duplicate(),
		"invitations": invitations.duplicate(), "today": today.duplicate(true),
		"resolved_field_events": resolved_field_events.duplicate()}

func day_record(day: int) -> Dictionary:
	if int(today.get("day", -1)) != day:
		today = _new_day(day)
	return today

func deliver(char_id: String, source: String, day: int, line: String = "", receipt: bool = false) -> bool:
	if Bonds.person(char_id).is_empty():
		return false
	var id := "%s:%s:%d" % [char_id, source, day]
	if not message(id).is_empty():
		return false
	if line.is_empty():
		var threads: Dictionary = catalog()["threads"]
		line = threads.get(char_id, {}).get(source, threads["default"].get(source, ""))
	if line.is_empty():
		return false
	# 收件箱保持到达顺序，超出容量时优先清理最旧的已读短讯。
	if messages.size() >= MAX_MESSAGES:
		var oldest_read := messages.find_custom(func(entry: Dictionary) -> bool: return entry["read"])
		messages.remove_at(maxi(0, oldest_read))
	messages.append({"id": id, "character": char_id, "day": day, "line": line, "read": false, "choice": -1, "receipt": receipt})
	return true

func message(id: String) -> Dictionary:
	for entry: Dictionary in messages:
		if entry["id"] == id:
			return entry
	return {}

func unread_count() -> int:
	var count := 0
	for entry: Dictionary in messages:
		if not entry["read"]:
			count += 1
	return count

func operation_used(id: String, day: int) -> bool:
	return operations.has(id) and (not catalog()["operations"][id].get("daily", false) or int(operations[id]) >= day)

func field_event_pending(id: String, day: int) -> bool:
	return operation_used(id, day) and int(resolved_field_events.get(id, -1)) != int(operations[id])

func opening_line(char_id: String) -> String:
	if not openers.has(char_id):
		return ""
	return catalog()["operations"][openers[char_id]]["targets"][char_id]["opener"]

func contact_topic(char_id: String) -> Dictionary:
	for id in operations:
		var target: Dictionary = catalog()["operations"][id]["targets"].get(char_id, {})
		if target.has("topic"):
			return {"label": target["topic"], "player": target["player"], "reply": target["reply"], "follows": []}
	return {}
