extends RefCounted

const Protagonist := preload("res://protagonist_profile.gd")

const Calendar := preload("res://world/city_calendar.gd")
const CityLife := preload("res://world/city_life.gd")
const PATH := "res://data/world/appointments.json"
const PIN_PREFIX := "appointment_"
const LEAD_MINUTES := 20
const SEARCH_DAYS := 7
const CHOICES_PER_DAY := 2
const CHOICES_TOTAL := 4
const REACH_METERS := 1.6
static var _data: Dictionary

static func data() -> Dictionary:
	if _data.is_empty():
		var raw: Variant = JSON.parse_string(Protagonist.text(FileAccess.get_file_as_string(PATH)))
		if raw is Dictionary:
			_data = raw
	return _data

static func contact(id: String) -> Dictionary:
	return data().get("contacts", {}).get(id, {})

static func can_book(state: Dictionary, id: String, bond_level: int) -> bool:
	var spec := contact(id)
	return not spec.is_empty() and bond_level >= int(spec.get("bond_level", 1)) \
		and not (spec.get("one_shot", false) and state.get("memories", {}).has(id))

static func position(spec: Dictionary, key: String = "position") -> Vector3:
	var values: Array = spec[key]
	return Vector3(values[0], values[1], values[2])

static func sanitize(raw: Variant) -> Dictionary:
	var source: Dictionary = raw if raw is Dictionary else {}
	var source_bookings: Dictionary = source.get("bookings", {}) if source.get("bookings") is Dictionary else {}
	var source_memories: Dictionary = source.get("memories", {}) if source.get("memories") is Dictionary else {}
	var bookings: Dictionary = {}
	var memories: Dictionary = {}
	for id: String in data().get("contacts", {}):
		var spec := contact(id)
		var entry: Variant = source_memories.get(id)
		if entry is Dictionary:
			var day := Calendar.bounded_number(entry.get("day"), -1, -1, Calendar.MAX_DAY)
			var choice := Calendar.bounded_number(entry.get("option"), -1, -1, spec["options"].size())
			if day >= 0 and choice >= 0 and choice < spec["options"].size():
				memories[id] = {"day": day, "option": choice}
		entry = source_bookings.get(id)
		if entry is Dictionary:
			var day := Calendar.bounded_number(entry.get("day"), -1, -1, Calendar.MAX_DAY)
			var minute := Calendar.bounded_number(entry.get("minute"), -1, -1, Calendar.MINUTES_PER_DAY)
			var slots: Array = spec["slots"]
			if day > int(memories.get(id, {}).get("day", -1)) and slots.any(func(at: Variant) -> bool: return int(at) == minute):
				bookings[id] = {"day": day, "minute": minute}
	return {"bookings": bookings, "memories": memories}

static func booking(state: Dictionary, id: String) -> Dictionary:
	return state.get("bookings", {}).get(id, {})

static func meeting_outcome(state: Dictionary, id: String) -> Dictionary:
	var entry: Dictionary = state.get("memories", {}).get(id, {})
	return {} if entry.is_empty() else contact(id)["options"][entry["option"]]

static func summary(state: Dictionary, id: String) -> String:
	return str(meeting_outcome(state, id).get("memory", ""))

static func label(spec: Dictionary, entry: Dictionary) -> String:
	var minute: int = entry["minute"]
	return "%s %s–%s" % [Calendar.date_label(entry["day"]), Calendar.clock_label(minute), Calendar.clock_label(minute + int(spec["minutes"]))]

static func phase(state: Dictionary, id: String, day: int, minute: int) -> String:
	var entry := booking(state, id)
	if entry.is_empty():
		return ""
	var now := day * Calendar.MINUTES_PER_DAY + minute
	var start: int = int(entry["day"]) * Calendar.MINUTES_PER_DAY + int(entry["minute"])
	if now < start:
		return "upcoming"
	return "due" if now < start + int(contact(id)["minutes"]) else "missed"

static func choices(state: Dictionary, id: String, day: int, minute: int) -> Array[Dictionary]:
	var spec := contact(id)
	var options: Array[Dictionary] = []
	if spec.is_empty():
		return options
	var existing := booking(state, id)
	var last_day: int = int(state.get("memories", {}).get(id, {}).get("day", -1))
	var earliest := day * Calendar.MINUTES_PER_DAY + minute + LEAD_MINUTES
	var excluded: Array = spec.get("excluded_days", [])
	for date in range(day, mini(day + SEARCH_DAYS, Calendar.MAX_DAY) + 1):
		if date <= last_day or excluded.any(func(value: Variant) -> bool: return int(value) == date) \
				or not CityLife.date_hold("contacts", id, date).is_empty():
			continue
		var slots_today := 0
		for value: Variant in spec["slots"]:
			var at := int(value)
			var start := date * Calendar.MINUTES_PER_DAY + at
			var candidate := {"day": date, "minute": at}
			if start < earliest or candidate == existing or _overlaps_other(state, id, start, int(spec["minutes"])):
				continue
			candidate["label"] = label(spec, candidate)
			options.append(candidate)
			slots_today += 1
			if options.size() == CHOICES_TOTAL:
				return options
			if slots_today == CHOICES_PER_DAY:
				break
	return options

static func _overlaps_other(state: Dictionary, id: String, start: int, duration: int) -> bool:
	var bookings: Dictionary = state.get("bookings", {})
	for other: String in bookings:
		if other == id:
			continue
		var entry: Dictionary = bookings[other]
		var other_start: int = int(entry["day"]) * Calendar.MINUTES_PER_DAY + int(entry["minute"])
		if start < other_start + int(contact(other)["minutes"]) and other_start < start + duration:
			return true
	return false

static func meeting_dialogue(id: String, on_choose: Callable) -> Dictionary:
	var spec := contact(id)
	var options: Array[Dictionary] = []
	for option: Dictionary in spec["options"]:
		options.append({"label": option["label"]})
	return {"title": spec.get("title", "赴约"), "speaker": spec["name"], "portrait_id": id,
		"line": spec["line"], "options": options, "choose": _preview_meeting.bind(id, on_choose)}

static func _preview_meeting(index: int, id: String, on_choose: Callable) -> Dictionary:
	var option: Dictionary = contact(id)["options"][index]
	if not option.has("proposal"):
		return on_choose.call(index)
	# 先听完角色对做法的回应，只有确认才结算原有的邀约。
	return {"turn": {"line": option["proposal"],
		"options": [{"label": "就照这个做"}, {"label": "再想想另一种做法"}],
		"choose": func(choice: int) -> Dictionary:
			return on_choose.call(index) if choice == 0 else {"turn": meeting_dialogue(id, on_choose)}
	}}

static func booking_dialogue(state: Dictionary, id: String, options: Array[Dictionary], on_choose: Callable) -> Dictionary:
	var spec := contact(id)
	var entry := booking(state, id)
	var line: String = spec["invite"]
	if not entry.is_empty():
		line = "原约在 %s · %s。可以选一个新时间。" % [label(spec, entry), spec["location"]]
	var buttons: Array[Dictionary] = []
	for option: Dictionary in options:
		buttons.append({"label": option["label"]})
	if buttons.is_empty():
		line = "今天没有合适的空档，稍后可以再看看。"
	return {"title": "约个时间", "speaker": spec["name"], "portrait_id": id,
		"line": line, "options": buttons, "choose": on_choose}
