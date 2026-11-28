extends RefCounted

const PATH := "res://data/world/street_commissions.json"
const Encounters = preload("res://world/city_encounters.gd")
const Calendar := preload("res://world/city_calendar.gd")
const PIN_ID := "street_commission"
const REACH_SQUARED := 5.52
const METHODS := ["parcel", "verify", "message"]
const FIRST_OPTIONS := {
	"parcel": ["核对封签再取件", "按登记号取件"],
	"verify": ["对照两份现场记录", "摘录现有结论"],
	"message": ["确认原话和语气", "记下要点并转达"],
}
const STEP_LABELS := {
	"parcel": ["领取交接物", "交付物件"],
	"verify": ["核对现场记录", "交回复核结果"],
	"message": ["确认转达内容", "向接收人转达"],
}
static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if source is Dictionary:
			_data = source
	return _data

static func stop(district: int) -> Dictionary:
	return data().get("stops", {}).get(str(district), {})

static func local_offer(district: int, route: int) -> Dictionary:
	var place := stop(district)
	if place.is_empty():
		return {}
	var method: String = METHODS[posmod(district + route, METHODS.size())]
	var steps := [
		"我把要带走的那一份预留出来了。你可以和我对一下，也可以先照登记的版本带走。",
		"刚才那边来确认过了，我正在等你带来的那份。现在可以登记了。",
	]
	return {"id": "commission_%d" % district, "kind": "city", "genre": "commission", "title": place["title"],
		"line": place["line"], "districts": [float(district)], "min_day": 2, "actor": place["role"],
		"prompt": "听听这份跨区委托", "done": "已接下跨区委托", "lifetime": 100.0,
		"plan": {"route": route, "method": method, "steps": steps},
		"follow_up": "昨天那份跨区委托已经签收了。两边的值班员今天还在聊这件事。"}

static func route_context(district: int) -> String:
	var place := stop(district)
	if place.is_empty():
		return ""
	var lines := PackedStringArray()
	for index in place["routes"].size():
		var route: Array = place["routes"][index]
		lines.append("%d 先到 %02d 区%s，再到 %02d 区%s" % [
			index, int(route[0]), stop(int(route[0]))["name"], int(route[1]), stop(int(route[1]))["name"]])
	return "；".join(lines)

static func clean_plan(value: Variant, route_count: int) -> Dictionary:
	if not value is Dictionary or value.size() not in [3, 4] or route_count <= 0:
		return {}
	var route := Calendar.bounded_number(value.get("route"), -1, -1, route_count)
	var raw_route: Variant = value.get("route")
	var method: String = str(value.get("method", ""))
	var steps: Variant = value.get("steps")
	if route < 0 or route >= route_count or float(raw_route) != route or method not in METHODS or not steps is Array or steps.size() != 2:
		return {}
	var first := Encounters.safe_text(steps[0], 105)
	var second := Encounters.safe_text(steps[1], 105)
	if first.is_empty() or second.is_empty() or first == second:
		return {}
	var plan := {"route": route, "method": method, "steps": [first, second]}
	if value.size() == 4:
		var alternate := Encounters.safe_text(value.get("quick_follow_up"), 85)
		if alternate.is_empty():
			return {}
		plan["quick_follow_up"] = alternate
	return plan

static func sanitize(value: Variant, day: int) -> Dictionary:
	var source: Dictionary = value if value is Dictionary else {}
	var last_done := Calendar.bounded_number(source.get("last_done"), -1, -1, day)
	var active: Dictionary = {}
	var raw: Variant = source.get("active")
	if raw is Dictionary:
		var origin := Calendar.bounded_number(raw.get("origin"), -1, -1, 23)
		var start_day := Calendar.bounded_number(raw.get("day"), -1, -1, Calendar.MAX_DAY)
		var stage := Calendar.bounded_number(raw.get("stage"), -1, -1, 2)
		var title := Encounters.safe_text(raw.get("title"), 22)
		var line := Encounters.safe_text(raw.get("line"), 105)
		var follow_up := Encounters.safe_text(raw.get("follow_up"), 85)
		var plan := clean_plan(raw.get("plan"), stop(origin).get("routes", []).size())
		if start_day >= 0 and start_day <= day and day < start_day + int(data().get("duration_days", 2)) \
				and stage in [0, 1] and not plan.is_empty() and not title.is_empty() and not line.is_empty() and not follow_up.is_empty():
			active = {"origin": origin, "day": start_day, "stage": stage, "title": title, "line": line,
				"follow_up": follow_up, "plan": plan, "verified": stage == 1 and raw.get("verified") == true}
	return {"active": active, "last_done": last_done}

static func point(active: Dictionary) -> Dictionary:
	if active.is_empty():
		return {}
	var plan: Dictionary = active["plan"]
	var stage: int = active["stage"]
	var route: Array = stop(active["origin"])["routes"][int(plan["route"])]
	var district := int(route[stage])
	var place := stop(district)
	var coords: Array = place["pos"]
	return {"id": PIN_ID, "district": district, "pos": Vector3(coords[0], coords[1], coords[2]),
		"kind": "street_event", "label": "%s · %s" % [STEP_LABELS[plan["method"]][stage], place["name"]],
		"place": place["name"], "role": place["role"], "line": plan["steps"][stage]}
