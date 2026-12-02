extends RefCounted

const Bonds := preload("res://world/bond_manager.gd")
const Calendar := preload("res://world/city_calendar.gd")
const MAX_TAGS := 8
const LIMIT := 100

var _records: Dictionary = {}

static func sanitize(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary:
		return result
	for id in raw:
		var entry: Variant = raw[id]
		if Bonds.person(str(id)).is_empty() or not entry is Dictionary:
			continue
		var tags: Array[String] = []
		var saved_tags: Variant = entry.get("tags")
		if saved_tags is Array:
			for tag in saved_tags:
				if tag is String and not tag.is_empty() and tag.length() <= 64:
					_push_tag(tags, tag)
		result[str(id)] = {
			"armor_awe": Calendar.bounded_number(entry.get("armor_awe"), 0, -LIMIT, LIMIT),
			"teacher_trust": Calendar.bounded_number(entry.get("teacher_trust"), 0, -LIMIT, LIMIT),
			"suspicion": Calendar.bounded_number(entry.get("suspicion"), 0, 0, LIMIT),
			"tags": tags,
			"summary": str(entry.get("summary", "")).substr(0, 200),
		}
	return result

static func _push_tag(tags: Array[String], tag: String) -> void:
	tags.erase(tag)
	tags.append(tag)
	if tags.size() > MAX_TAGS:
		tags.pop_front()

func restore(raw: Variant) -> void:
	_records = sanitize(raw)

func snapshot() -> Dictionary:
	return _records.duplicate(true)

func impression(char_id: String) -> Dictionary:
	return _records.get(char_id, {"armor_awe": 0, "teacher_trust": 0, "suspicion": 0, "tags": [], "summary": ""}).duplicate(true)

func record_event(char_id: String, armor_delta: int, trust_delta: int, suspicion_delta: int, tag: String, summary: String) -> void:
	if Bonds.person(char_id).is_empty():
		return
	var data := impression(char_id)
	data["armor_awe"] = clampi(data["armor_awe"] + armor_delta, -LIMIT, LIMIT)
	data["teacher_trust"] = clampi(data["teacher_trust"] + trust_delta, -LIMIT, LIMIT)
	data["suspicion"] = clampi(data["suspicion"] + suspicion_delta, 0, LIMIT)
	var tags: Array[String] = []
	tags.assign(data["tags"])
	if not tag.is_empty():
		_push_tag(tags, tag.substr(0, 64))
	data["tags"] = tags
	data["summary"] = summary.substr(0, 200)
	_records[char_id] = data

func ui_badge(char_id: String) -> String:
	var data := impression(char_id)
	return "装甲敬畏 %+d  ·  日常信任 %+d  ·  疑点 %d" % [data["armor_awe"], data["teacher_trust"], data["suspicion"]]

func summary_for_ai(char_id: String) -> String:
	var data := impression(char_id)
	return "分别保留你对眼前老师和装甲目击事件的印象。%s。根据你亲历的线索判断身份。最近记忆：%s。事件：%s" % [
		ui_badge(char_id), "、".join(data["tags"]), data["summary"]]
