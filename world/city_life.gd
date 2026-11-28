extends RefCounted

const Calendar = preload("res://world/city_calendar.gd")
const DATA_PATH := "res://data/world/city_life.json"
const INTERACT_RADIUS_SQUARED := 3.24
const RAIL_MINUTES := 25
const MAX_WAIT_MINUTES := 2 * Calendar.MINUTES_PER_DAY
const REST_WAKE_MINUTE := 510
static var _data: Dictionary

static func catalog() -> Dictionary:
	if _data.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if raw is Dictionary:
			_data = raw
		else:
			push_error("Invalid city life data: " + DATA_PATH)
	return _data

static func activity(id: String) -> Dictionary:
	return catalog().get("activities", {}).get(id, {})

static func at_district(district: int) -> String:
	var activities: Dictionary = catalog().get("activities", {})
	for id: String in activities:
		if int(activities[id]["district"]) == district:
			return id
	return ""

static func position(spec: Dictionary) -> Vector3:
	var at: Array = spec["position"]
	return Vector3(float(at[0]), float(at[1]), float(at[2]))

static func sanitize(raw: Dictionary, flags: Dictionary, slot: String) -> Dictionary:
	var value: Variant = raw.get("city_life")
	var data: Dictionary = value if value is Dictionary else {}
	var clock: Dictionary = Calendar.sanitize(data.get("clock", raw.get("open_world_calendar")), flags, slot)
	var completed: Dictionary = {}
	var raw_completed: Variant = data.get("completed", {})
	if raw_completed is Dictionary:
		for id: String in catalog().get("activities", {}):
			var day: int = Calendar.bounded_number(raw_completed.get(id), -1, -1, Calendar.MAX_DAY)
			if day >= 0 and day <= int(clock["day"]):
				completed[id] = day
	var rest: int = Calendar.bounded_number(data.get("cafe_rest_day", raw.get("cafe_daily_rest_day")), 0, 0, Calendar.MAX_DAY + 1)
	return {"clock": clock, "completed": completed, "cafe_rest_day": mini(rest, int(clock["day"]) + 1)}

static func window_label(spec: Dictionary) -> String:
	return "%s–%s" % [Calendar.clock_label(int(spec["opens"])), Calendar.clock_label(int(spec["closes"]))]

static func fits(spec: Dictionary, at: int, duration: int) -> bool:
	return at >= int(spec["opens"]) and at + duration <= int(spec["closes"])

static func status(id: String, clock: RefCounted, completed: Dictionary) -> Dictionary:
	var spec: Dictionary = activity(id)
	var first: int = int(spec["opens"])
	var last_day: bool = int(completed.get(id, -1)) == clock.day_offset
	var next_day: int = clock.day_offset + int(last_day or clock.minute >= int(spec["closes"]))
	if not last_day:
		for option: Dictionary in spec["options"]:
			if fits(spec, clock.minute, int(option["minutes"])):
				return {"code": "available", "label": "可参加"}
		if clock.minute >= first:
			next_day = clock.day_offset + 1
	var next_at: String = "%s %s" % [Calendar.date_label(next_day), Calendar.clock_label(first)]
	return {
		"code": "done" if last_day else "closed",
		"wait": (next_day - clock.day_offset) * Calendar.MINUTES_PER_DAY + first - clock.minute,
		"label": "%s · 下次 %s" % ["今日已完成" if last_day else "当前未开放", next_at],
	}

static func bulletin(clock: RefCounted) -> String:
	# 一次性的筹备和开幕公告只匹配故事开头这一年。
	if clock.day_offset >= 365:
		return ""
	var today: String = Calendar.date_label(clock.day_offset)
	for item: Dictionary in catalog().get("bulletins", []):
		if today >= str(item["from"]) and today <= str(item["through"]):
			return str(item["title"])
	return ""
