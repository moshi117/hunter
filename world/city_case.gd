extends RefCounted

const Calendar := preload("res://world/city_calendar.gd")
const DATA_PATH := "res://data/world/city_case_0918.json"
const PARCEL_DATA_PATH := "res://data/world/city_case_apartment_parcel.json"
const PIN_PREFIX := "city_case_"

static func load_catalog(path: String = DATA_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if value is Dictionary and _valid_catalog(value):
		return value
	push_error("Invalid city case data: " + path)
	return {}

static func _valid_catalog(data: Dictionary) -> bool:
	if not data.get("id") is String or not data.get("title") is String:
		return false
	var steps: Variant = data.get("steps")
	if not steps is Dictionary or not steps.has(data.get("start_step", "")):
		return false
	for step: Variant in steps.values():
		if not step is Dictionary:
			return false
		var at: Variant = step.get("position")
		var choices: Variant = step.get("choices")
		if not at is Array or at.size() != 3 or not choices is Array or choices.is_empty() or choices.size() > 3:
			return false
		for axis: Variant in at:
			if not (axis is int or axis is float) or not is_finite(float(axis)):
				return false
		if step.has("availability") and not _valid_hours(step["availability"]):
			return false
		for choice: Variant in choices:
			if not choice is Dictionary or not choice.get("next") is String:
				return false
			if not choice["next"].is_empty() and not steps.has(choice["next"]):
				return false
	return true

static func _valid_hours(window: Variant) -> bool:
	if not window is Array or window.size() != 2:
		return false
	for point: Variant in window:
		if not (point is int or point is float) or not is_finite(float(point)):
			return false
		if point != floorf(float(point)) or point < 0 or point > Calendar.MINUTES_PER_DAY:
			return false
	return int(window[0]) < Calendar.MINUTES_PER_DAY and window[0] != window[1]

static func sanitize(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("id") is String or not value.get("step") is String:
		return {}
	var choices: Dictionary = {}
	var raw_choices: Variant = value.get("choices")
	if raw_choices is Dictionary:
		for step: Variant in raw_choices:
			var index := Calendar.bounded_number(raw_choices[step], -1, -1, 2)
			if step is String and index >= 0:
				choices[step] = index
	return {"id": value["id"], "step": value["step"], "choices": choices,
		"available_day": Calendar.bounded_number(value.get("available_day"), 0, 0, Calendar.MAX_DAY)}

static func status(catalog: Dictionary, state: Dictionary, story_day: int, city_day: int, minute: int = 0) -> Dictionary:
	if catalog.is_empty() or story_day < int(catalog.get("minimum_story_day", 2)):
		return {}
	var step_id: String = catalog.get("start_step", "")
	var available_day: int = 0
	if state.get("id", "") == catalog["id"]:
		step_id = state["step"]
		available_day = state["available_day"]
	# 空步骤表示完结。即使同一存档跨了多日，也不回到第一步。
	var step: Dictionary = catalog["steps"].get(step_id, {})
	if step.is_empty():
		return {}
	var at: Array = step["position"]
	var next_day := available_day
	var next_minute := 0
	var ready := city_day >= available_day
	var window: Array = step.get("availability", [])
	if not window.is_empty():
		var opens: int = window[0]
		var closes: int = window[1]
		next_minute = opens
		if ready:
			# 用当天的分钟判断是否营业，关门后提示下一次开门。
			if opens < closes:
				ready = minute >= opens and minute < closes
				next_day = city_day + int(minute >= closes)
			else:
				ready = minute >= opens or minute < closes
				next_day = city_day
	return {
		"id": step_id, "title": catalog["title"], "step": step,
		"position": Vector3(float(at[0]), float(at[1]), float(at[2])),
		"district": int(step.get("district", 0)), "available_day": available_day,
		"ready": ready, "next_day": next_day, "next_minute": next_minute,
	}
