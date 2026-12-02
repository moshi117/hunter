extends RefCounted

const Protagonist := preload("res://protagonist_profile.gd")

const PATH := "res://data/world/city_journal.json"
const PIN_ID := "journal_home"
static var _data: Dictionary

static func data() -> Dictionary:
	if _data.is_empty():
		var raw: Variant = JSON.parse_string(Protagonist.text(FileAccess.get_file_as_string(PATH)))
		if raw is Dictionary:
			_data = raw
	return _data

static func completed_entries(session: Node) -> Array[String]:
	var completed: Array[String] = []
	for entry: Dictionary in data()["entries"]:
		if _matches(entry, session):
			completed.append(entry["id"])
	return completed

static func _matches(entry: Dictionary, session: Node) -> bool:
	var keys: Array = entry["keys"]
	match entry["fact"]:
		"activity":
			return keys.any(func(id: String) -> bool: return session.city_completed.has(id))
		"receipt":
			return keys.any(func(id: String) -> bool: return session.city_receipts.has(id))
		"meeting":
			var memories: Dictionary = session.appointments.get("memories", {})
			return keys.any(func(id: String) -> bool: return memories.has(id))
		"exploration":
			var landmarks := keys.filter(func(id: String) -> bool: return session.is_anchor_unlocked(id))
			var old_notes: Array = entry.get("legacy_keys", [])
			var notes := old_notes.filter(func(id: String) -> bool: return session.is_world_node_collected(id))
			return landmarks.size() + notes.size() >= 2 or not session.completed_trials.is_empty()
		"cases":
			return bool(session.sample_case_progress.get("followup", false)) \
				or _case_closed(session.city_case_progress) or _case_closed(session.apartment_case_progress)
	return false

static func _case_closed(progress: Dictionary) -> bool:
	return not progress.get("choices", {}).is_empty() and str(progress.get("step", "")).is_empty()

static func archive_choice(value: Variant) -> int:
	var closing: Array = data().get("closing", [])
	if not (value is int or value is float) or not is_finite(float(value)) or value < 0 or value >= closing.size():
		return -1
	return int(value) if float(value) == int(value) else -1
