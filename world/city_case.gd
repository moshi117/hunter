extends RefCounted

const Calendar := preload("res://world/city_calendar.gd")
const DATA_PATH := "res://data/world/city_case_0918.json"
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
		for choice: Variant in choices:
			if not choice is Dictionary or not choice.get("next") is String:
				return false
			if not choice["next"].is_empty() and not steps.has(choice["next"]):
				return false
	return true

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

static func status(catalog: Dictionary, state: Dictionary, story_day: int, city_day: int) -> Dictionary:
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
	return {
		"id": step_id, "title": catalog["title"], "step": step,
		"position": Vector3(float(at[0]), float(at[1]), float(at[2])),
		"district": int(step.get("district", 0)), "available_day": available_day,
		"ready": city_day >= available_day,
	}
