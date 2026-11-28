extends RefCounted

const START_DATE := "2000-09-16"
const MINUTES_PER_DAY := 1440
const SECONDS_PER_MINUTE := 4.0
const MAX_DAY := 36524
const SLOT_MINUTES := {"day": 810, "evening": 1065, "night": 1335}
const DAY_START := 360
const EVENING_START := 1020
const NIGHT_START := 1140

var day_offset: int = 0
var minute: int = 810
var _elapsed: float = 0.0

static func sanitize(value: Variant, flags: Dictionary, slot: String) -> Dictionary:
	var raw: Dictionary = value if value is Dictionary else {}
	var fallback: int = 2 if int(flags.get("day", 1)) > 1 else 0
	var legacy_date: String = str(flags.get("chapter_date", ""))
	if legacy_date.length() == 5 and legacy_date.begins_with("09-") and legacy_date.substr(3).is_valid_int():
		var september_day: int = int(legacy_date.substr(3))
		if september_day >= 16 and september_day <= 30:
			fallback = september_day - 16
	var legacy_slot: String = slot if not slot.is_empty() else str(flags.get("time_slot", "day"))
	return {
		"day": bounded_number(raw.get("day"), fallback, 0, MAX_DAY),
		"minute": bounded_number(raw.get("minute"), int(SLOT_MINUTES.get(legacy_slot, 810)), 0, MINUTES_PER_DAY - 1),
	}

static func bounded_number(value: Variant, fallback: int, low: int, high: int) -> int:
	if (value is float or value is int) and is_finite(float(value)):
		return int(clampf(float(value), low, high))
	return fallback

func restore(value: Variant, flags: Dictionary = {}, slot: String = "") -> void:
	var data: Dictionary = sanitize(value, flags, slot)
	day_offset = data["day"]
	minute = data["minute"]
	_elapsed = 0.0

func snapshot() -> Dictionary:
	return {"day": day_offset, "minute": minute}

func tick(delta: float) -> bool:
	_elapsed += delta
	if _elapsed < SECONDS_PER_MINUTE:
		return false
	var minutes: int = floori(_elapsed / SECONDS_PER_MINUTE)
	_elapsed -= minutes * SECONDS_PER_MINUTE
	advance(minutes)
	return true

func wait_minutes(minutes: int) -> void:
	_elapsed = 0.0
	advance(minutes)

func advance(minutes: int) -> void:
	var total: int = mini(day_offset * MINUTES_PER_DAY + minute + maxi(minutes, 0),
		(MAX_DAY + 1) * MINUTES_PER_DAY - 1)
	day_offset = floori(float(total) / MINUTES_PER_DAY)
	minute = total % MINUTES_PER_DAY

func slot_delay(slot: String) -> int:
	return posmod(int(SLOT_MINUTES.get(slot, minute)) - minute, MINUTES_PER_DAY)

func preview_slot(slot: String) -> void:
	minute = int(SLOT_MINUTES.get(slot, minute))
	_elapsed = 0.0

func time_slot() -> String:
	if minute < DAY_START or minute >= NIGHT_START:
		return "night"
	return "evening" if minute >= EVENING_START else "day"

func minutes_until_next_slot() -> int:
	for boundary in [DAY_START, EVENING_START, NIGHT_START]:
		if minute < boundary:
			return int(boundary) - minute
	return MINUTES_PER_DAY - minute + DAY_START

static func clock_label(at: int) -> String:
	return "%02d:%02d" % [floori(float(at) / 60.0), at % 60]

static func date_label(offset: int) -> String:
	var start: int = Time.get_unix_time_from_datetime_string(START_DATE + "T00:00:00")
	return Time.get_date_string_from_unix_time(start + offset * 86400).substr(5)

func label() -> String:
	return "%s  %s" % [date_label(day_offset), clock_label(minute)]
