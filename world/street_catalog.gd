extends RefCounted

const CityLife := preload("res://world/city_life.gd")
const PATH := "res://data/world/random_events.json"
const KINDS := ["aid", "choice", "challenge", "spar", "sale", "encounter"]
const PREPARATION_DAYS := {"1": "09-16", "2": "09-18"}
static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("Invalid street catalog: " + PATH)
	return _data

static func role(id: String) -> Dictionary:
	return data().get("cast", {}).get(id, {})

static func available(event: Dictionary, district_id: int, time_id: String, weather_id: String, day: int, calendar_day: int = 0) -> bool:
	return PREPARATION_DAYS.has(str(day)) and event["districts"].has(float(district_id)) and day >= int(event.get("min_day", 1)) \
		and (not event.has("calendar_days") or CityLife.runs_between(calendar_day, event["calendar_days"])) \
		and (not event.has("time") or time_id in event["time"]) \
		and (not event.has("weather") or weather_id in event["weather"])
