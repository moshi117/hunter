extends RefCounted

const PATH := "res://data/rpg/conversation_topics.json"
const Encounters := preload("res://world/city_encounters.gd")
const MENU_CHOICES := 3
const FALLBACK_REPLIES := [
	"后来怎么样了？",
	"你自己是怎么想的？",
	"说起来，这附近还有什么值得留意的？",
]
static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if value is Dictionary:
			_data = value
	return _data

static func available(character: String, district: int, day: int, weather: String, slot: String) -> Array[Dictionary]:
	var topics: Array[Dictionary] = []
	var eligible := _character_topics(character, day)
	var shared: Array = data().get("shared", [])
	if shared.size() < 6:
		return eligible.slice(0, MENU_CHOICES)
	if not eligible.is_empty():
		topics.append(eligible[0])
	# 保留角色主话题，每天轮换另一个，给天气或公共话题留出第三格。
	if eligible.size() > 1:
		topics.append(eligible[1 + posmod(day + district, eligible.size() - 1)])
	if weather == "rain":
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

static func library(character: String, district: int, day: int, weather: String, slot: String) -> Array[Dictionary]:
	var featured := available(character, district, day, weather, slot)
	for topic in _character_topics(character, day):
		if not featured.has(topic):
			featured.append(topic)
	return featured

static func _character_topics(character: String, day: int) -> Array[Dictionary]:
	var authored: Array = data().get("characters", {}).get(character, data().get("roles", {}).get(character, []))
	var eligible: Array[Dictionary] = []
	for topic: Dictionary in authored:
		if day <= int(topic.get("through_day", day)):
			eligible.append(topic)
	return eligible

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
