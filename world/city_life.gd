extends RefCounted

const Protagonist := preload("res://protagonist_profile.gd")

const Journal := preload("res://world/city_journal.gd")
const Encounters := preload("res://world/city_encounters.gd")
const Commissions := preload("res://world/street_commissions.gd")
const Topics := preload("res://world/conversation_topics.gd")
const Calendar = preload("res://world/city_calendar.gd")
const DATA_PATH := "res://data/world/city_life.json"
const INTERACT_RADIUS_SQUARED := 3.24
const RAIL_MINUTES := 25
const MAX_WAIT_MINUTES := 2 * Calendar.MINUTES_PER_DAY
const REST_WAKE_MINUTE := 510
const DAYS_PER_WEEK := 7
const START_WEEKDAY := 6 # 项目日历从 2000-09-16（周六）开始，周日为 0。
static var _data: Dictionary

static func catalog() -> Dictionary:
	if _data.is_empty():
		var raw: Variant = JSON.parse_string(Protagonist.text(FileAccess.get_file_as_string(DATA_PATH)))
		if raw is Dictionary:
			_data = raw
		else:
			push_error("Invalid city life data: " + DATA_PATH)
	return _data

static func activity(id: String) -> Dictionary:
	return catalog().get("activities", {}).get(id, {})

static func at_district(district: int, clock: RefCounted, completed: Dictionary) -> String:
	var activities: Dictionary = catalog().get("activities", {})
	var primary := ""
	for id: String in activities:
		var spec: Dictionary = activities[id]
		if int(spec["district"]) != district or spec.has("shared_desk") or not spec.has("position"):
			continue
		if spec.has("start_day"):
			if clock.day_offset >= int(spec["start_day"]) and status(id, clock, completed)["code"] in ["available", "closed"]:
				return id
		elif primary.is_empty():
			primary = id
	return primary

static func itinerary_step(completed: Dictionary) -> String:
	for id: String in catalog()["itinerary"]["steps"]:
		if not completed.has(id):
			return id
	return ""

static func shared_activities(desk_id: String) -> Array[String]:
	var choices: Array[String] = []
	var activities: Dictionary = catalog()["activities"]
	for id: String in activities:
		if activities[id].get("shared_desk") == desk_id:
			choices.append(id)
	return choices

static func position(spec: Dictionary) -> Vector3:
	var desk := activity(str(spec["shared_desk"])) if spec.has("shared_desk") else spec
	var at: Array = desk["position"]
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
	var receipts: Dictionary = {}
	var saved_receipts: Variant = data.get("receipts")
	if saved_receipts is Dictionary:
		for activity_spec: Dictionary in catalog().get("activities", {}).values():
			for option: Dictionary in activity_spec["options"]:
				var id := str(option.get("receipt", ""))
				if not id.is_empty() and saved_receipts.get(id) == true:
					receipts[id] = true
	return {"clock": clock, "completed": completed, "cafe_rest_day": mini(rest, int(clock["day"]) + 1),
		"receipts": receipts, "journal_archive": Journal.archive_choice(data.get("journal_archive")),
		"street_records": Encounters.sanitize_records(data.get("street_records"), int(clock["day"])),
		"street_commission": Commissions.sanitize(data.get("street_commission"), int(clock["day"])),
		"recent_city_events": Encounters.sanitize_recent(data.get("recent_city_events")),
		"contact_revisits": Topics.sanitize_revisits(data.get("contact_revisits"), int(clock["day"]))}

static func window_label(spec: Dictionary) -> String:
	return "%s–%s" % [Calendar.clock_label(int(spec["opens"])), Calendar.clock_label(int(spec["closes"]))]

static func fits(spec: Dictionary, at: int, duration: int) -> bool:
	return at >= int(spec["opens"]) and at + duration <= int(spec["closes"])

static func status(id: String, clock: RefCounted, completed: Dictionary) -> Dictionary:
	var spec: Dictionary = activity(id)
	var day: int = clock.day_offset
	var first_day: int = int(spec.get("start_day", 0))
	var last_open_day: int = int(spec.get("end_day", Calendar.MAX_DAY))
	var first: int = int(spec["opens"])
	var last_done: int = int(completed.get(id, -1))
	if spec.get("once", false) and last_done >= 0:
		return {"code": "done", "label": "已完成"}
	if day > last_open_day:
		return {"code": "expired", "label": "本次活动已结束"}
	for required: String in spec.get("requires", []):
		if not completed.has(required):
			return {"code": "incomplete", "label": "请先完成「%s」" % activity(required)["title"]}
	var weekdays: Array = spec.get("weekdays", [])
	var excluded_days: Array = spec.get("excluded_days", []).map(func(date: Variant) -> int: return int(date))
	if day >= first_day and last_done != day and _runs_on(weekdays, day) and not excluded_days.has(day):
		for option: Dictionary in spec["options"]:
			if not option.has("wrong") and fits(spec, clock.minute, int(option["minutes"])):
				return {"code": "available", "label": "可参加"}
	var next_day: int = maxi(first_day, day + int(last_done == day or clock.minute >= first))
	for _day in range(DAYS_PER_WEEK):
		if _runs_on(weekdays, next_day) and not excluded_days.has(next_day):
			break
		next_day += 1
	if next_day > last_open_day:
		return {"code": "expired", "label": "本次活动已结束"}
	var next_at := "%s %s" % [Calendar.date_label(next_day), Calendar.clock_label(first)]
	return {
		"code": "done" if last_done == day else "closed",
		"wait": (next_day - day) * Calendar.MINUTES_PER_DAY + first - clock.minute,
		"label": "%s · 下次 %s" % ["今日已完成" if last_done == day else "当前未开放", next_at],
	}

static func _runs_on(weekdays: Array, day: int) -> bool:
	var weekday := (day + START_WEEKDAY) % DAYS_PER_WEEK
	return weekdays.is_empty() or weekdays.any(func(value: Variant) -> bool: return int(value) == weekday)

static func date_hold(group: String, id: String, day: int) -> String:
	for rule: Dictionary in catalog().get("date_holds", []):
		if runs_between(day, rule["days"]) and id in rule.get(group, []):
			return rule["notice"]
	return ""

static func runs_between(day: int, bounds: Array) -> bool:
	return day >= int(bounds[0]) and day <= int(bounds[1])

static func bulletin_entry(clock: RefCounted) -> Dictionary:
	# 这些公告只属于当前剧情年份。
	if clock.day_offset >= 365:
		return {}
	var today := Calendar.date_label(clock.day_offset)
	for item: Dictionary in catalog().get("bulletins", []):
		if today >= str(item["from"]) and today <= str(item["through"]) and clock.minute >= int(item.get("from_minute", 0)):
			return item
	return {}

static func bulletin(clock: RefCounted) -> String:
	return str(bulletin_entry(clock).get("title", ""))
