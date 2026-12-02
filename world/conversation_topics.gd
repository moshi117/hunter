extends RefCounted

const Protagonist := preload("res://protagonist_profile.gd")

const PATH := "res://data/rpg/conversation_topics.json"
const Encounters := preload("res://world/city_encounters.gd")
const Calendar := preload("res://world/city_calendar.gd")
const MENU_CHOICES := 3
const PRIORITY_STORY := 3
const PRIORITY_CONTEXT := 2
const PRIORITY_BOND := 1
const FALLBACK_REPLIES := [
	"后来怎么样了？",
	"你自己是怎么想的？",
	"说起来，这附近还有什么值得留意的？",
]
static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var value: Variant = JSON.parse_string(Protagonist.text(FileAccess.get_file_as_string(PATH)))
		if value is Dictionary:
			_data = value
	return _data

static func available(character: String, district: int, day: int, weather: String, slot: String,
		progress: Dictionary = {}) -> Array[Dictionary]:
	var topics: Array[Dictionary] = []
	var eligible: Array[Dictionary] = []
	var current: Dictionary = {}
	var current_priority := 0
	for topic in _character_topics(character, day, weather, slot, progress):
		var priority := _priority(topic)
		if priority == 0:
			eligible.append(topic)
		elif priority > current_priority and not _finished_story_link(topic, character, progress.get("records", {})):
			current = topic
			current_priority = priority
	var shared: Array = data().get("shared", [])
	if shared.size() < 6:
		if not current.is_empty():
			eligible.append(current)
		return eligible.slice(0, MENU_CHOICES)
	if not eligible.is_empty():
		topics.append(eligible[0])
	# 保留角色主话题，每天轮换另一个，给天气或公共话题留出第三格。
	if eligible.size() > 1:
		topics.append(eligible[1 + posmod(day + district, eligible.size() - 1)])
	# 前两格维持角色的常驻话题轮换，第三格优先放符合此刻条件的专属对话。
	if not current.is_empty():
		topics.append(current)
	elif weather == "rain":
		topics.append(shared[3])
	elif slot == "night":
		topics.append(shared[5])
	var rotation: int = posmod(int(hash(character)) + day + district, 4)
	var common := [0, 1, 2, 4]
	for i in common.size():
		if topics.size() >= MENU_CHOICES:
			break
		topics.append(shared[common[(rotation + i) % common.size()]])
	return topics

static func library(character: String, district: int, day: int, weather: String, slot: String,
		progress: Dictionary = {}) -> Array[Dictionary]:
	var featured := available(character, district, day, weather, slot, progress)
	var remaining: Array[Dictionary] = []
	for topic in _character_topics(character, day, weather, slot, progress):
		if not featured.has(topic):
			remaining.append(topic)
	for topic in remaining:
		if topic.has("when") or is_extended(topic):
			featured.append(topic)
	for topic in remaining:
		if not topic.has("when") and not is_extended(topic):
			featured.append(topic)
	return featured

static func is_extended(topic: Dictionary) -> bool:
	var follows: Array = topic.get("follows", [])
	return follows.any(func(follow: Dictionary) -> bool: return not follow.get("extra", []).is_empty())

static func _priority(topic: Dictionary) -> int:
	var rule: Dictionary = topic.get("when", {})
	if rule.has("after_topic") or rule.has("after_appointment"):
		return PRIORITY_STORY
	if rule.has("bond_level"):
		return PRIORITY_BOND
	return PRIORITY_CONTEXT if not rule.is_empty() else 0

static func label_prefix(topic: Dictionary) -> String:
	match _priority(topic):
		PRIORITY_STORY: return "接续 · "
		PRIORITY_CONTEXT: return "此刻 · "
		PRIORITY_BOND: return "羁绊 · "
	if topic.has("revisit_id"):
		var follows: Array = topic.get("follows", [])
		if follows.any(func(branch: Dictionary) -> bool: return branch.has("lead")):
			return "见闻 · "
	return ""

static func _character_topics(character: String, day: int, weather: String, slot: String, progress: Dictionary) -> Array[Dictionary]:
	var authored: Array = data().get("characters", {}).get(character, data().get("roles", {}).get(character, []))
	var eligible: Array[Dictionary] = []
	for topic: Dictionary in authored:
		var current: Dictionary = topic.get("when", {})
		if day >= int(current.get("from_day", day)) and day <= int(current.get("through_day", topic.get("through_day", day))) \
			and weather == current.get("weather", weather) and slot == current.get("slot", slot) \
			and int(progress.get("bond_level", 1)) >= int(current.get("bond_level", 1)) \
			and _meets_story_link(current.get("after_topic", {}), progress.get("records", {}), day) \
			and _meets_appointment_link(current.get("after_appointment", {}), progress.get("appointments", {}), day):
			eligible.append(topic)
	return eligible

static func _finished_story_link(topic: Dictionary, character: String, records: Dictionary) -> bool:
	return _priority(topic) == PRIORITY_STORY and records.get(character, {}).has(topic.get("revisit_id", ""))

static func _meets_story_link(link: Dictionary, records: Dictionary, day: int) -> bool:
	if link.is_empty():
		return true
	# 跨角色只引用已经听完并保存的分支，保留原有的存档结构。
	var contact_records: Dictionary = records.get(link["character"], {})
	var record: Dictionary = contact_records.get(link["id"], {})
	return not record.is_empty() and int(record["day"]) <= day and int(record["branch"]) == int(link.get("branch", record["branch"]))

static func _meets_appointment_link(link: Dictionary, memories: Dictionary, day: int) -> bool:
	if link.is_empty():
		return true
	var record: Dictionary = memories.get(link["character"], {})
	return not record.is_empty() and int(record["day"]) <= day and int(record["option"]) == int(link["option"])

static func revisit_source(character: String, id: String) -> Dictionary:
	if id.is_empty():
		return {}
	for topic: Dictionary in data().get("characters", {}).get(character, []):
		if topic.get("revisit_id") == id:
			return topic
	return {}

static func pending_revisits(character: String, records: Dictionary, day: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for id: String in records:
		var record: Dictionary = records[id]
		var source := revisit_source(character, id)
		# 回访来自曾经听完的分支，允许跨日回访；结束一次后就不再提示。
		var lines: Array = source.get("revisits", [])
		if lines.size() != 2 or record["seen"] or day <= int(record["day"]):
			continue
		var line: Dictionary = lines[int(record["branch"])]
		entries.append({"label": "续谈 · " + str(source["label"]).left(11), "revisit_id": id,
			"player": line["player"], "reply": line["reply"], "follows": []})
	return entries

static func sanitize_revisits(raw: Variant, day: int) -> Dictionary:
	var clean: Dictionary = {}
	if not raw is Dictionary or raw.is_empty():
		return clean
	for character: String in data().get("characters", {}):
		var saved: Variant = raw.get(character)
		if not saved is Dictionary:
			continue
		var entries: Dictionary = {}
		for topic: Dictionary in data()["characters"][character]:
			var id: String = topic.get("revisit_id", "")
			var record: Variant = saved.get(id)
			if id.is_empty() or not record is Dictionary:
				continue
			var started: Variant = record.get("day")
			var branch: Variant = record.get("branch")
			if (started is int or started is float) and is_finite(float(started)) and float(started) == int(started) \
				and float(started) >= 0 and float(started) <= mini(day, Calendar.MAX_DAY) \
				and (branch is int or branch is float) and float(branch) in [0.0, 1.0]:
				entries[id] = {"day": int(started), "branch": int(branch), "seen": record.get("seen") == true and int(started) < day}
		if not entries.is_empty():
			clean[character] = entries
	return clean

static func street_menu(topics: Array[Dictionary], line: String) -> Dictionary:
	var options: Array[Dictionary] = []
	for entry in topics:
		options.append({"label": entry["label"]})
	options.append({"label": "告别"})
	return {"line": line, "options": options, "choose": func(index: int) -> Dictionary:
		return {"turn": _street_branch(topics[index])} if index >= 0 and index < topics.size() else {}
	}

static func _street_branch(entry: Dictionary) -> Dictionary:
	var follows: Array = entry["follows"]
	var options: Array[Dictionary] = []
	for follow: Dictionary in follows:
		options.append({"label": follow["player"]})
	options.append({"label": "告别"})
	return {"line": entry["reply"], "options": options, "choose": func(index: int) -> Dictionary:
		if index < 0 or index >= follows.size():
			return {}
		var next: Dictionary = follows[index]
		return {"turn": {"line": next["reply"], "options": [{"label": "继续听"}, {"label": "告别"}],
			"choose": func(pick: int) -> Dictionary:
				return {"reply": next["end"]} if pick == 0 else {}
		}}
	}

static func clean_replies(value: Variant) -> Array[String]:
	var replies: Array[String] = []
	if value is Array:
		for item: Variant in value:
			var line := Encounters.safe_text(item, 34)
			if not line.is_empty() and line not in replies:
				replies.append(line)
			if replies.size() == 3:
				break
	return replies

static func suggested_replies(value: Variant) -> Array[String]:
	var replies := clean_replies(value)
	for fallback: String in FALLBACK_REPLIES:
		if replies.size() == 3:
			break
		if fallback not in replies:
			replies.append(fallback)
	return replies
