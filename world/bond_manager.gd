extends RefCounted

const DATA := "res://data/rpg/bonds.json"
const NIGHT_DATA := "res://data/rpg/night_contacts.json"
const Runtime := preload("res://story_runtime.gd")
const Trade := preload("res://world/trade_manager.gd")
const MIN_POINTS := -100
const MAX_CHAT_HISTORY := 16
static var _catalog: Dictionary = {}
static var _night_catalog: Dictionary = {}

var points: Dictionary = {}
var last_talk_day: Dictionary = {}
var rewarded_quests: Array[String] = []
var chat_history: Dictionary = {}
var ambush_cooldowns: Dictionary = {}
var _story: Runtime

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if data is Dictionary:
			_catalog = data
		else:
			push_error("Invalid bond data: " + DATA)
	return _catalog

static func night_catalog() -> Dictionary:
	if _night_catalog.is_empty():
		if FileAccess.file_exists(NIGHT_DATA):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(NIGHT_DATA))
			if data is Dictionary:
				_night_catalog = data
		if _night_catalog.is_empty():
			_night_catalog = {"levels": catalog().get("levels", []), "gains": catalog().get("gains", {}), "people": {}}
	return _night_catalog

static func all_people() -> Dictionary:
	var combined: Dictionary = catalog()["people"].duplicate()
	var night_people: Dictionary = night_catalog().get("people", {})
	for id in night_people:
		combined[id] = night_people[id]
	return combined

static func is_night_contact(id: String) -> bool:
	return night_catalog().get("people", {}).has(id)

static func catalog_for(id: String) -> Dictionary:
	return night_catalog() if is_night_contact(id) else catalog()

static func person(id: String) -> Dictionary:
	var pub: Dictionary = catalog()["people"]
	if pub.has(id):
		return pub[id]
	return night_catalog().get("people", {}).get(id, {})

static func _cap() -> int:
	return int(catalog()["levels"].back()["min"])

static func sanitize(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var clean := {
		"points": {},
		"last_talk_day": {},
		"rewarded_quests": [],
		"chat_history": {},
		"ambush_cooldowns": {},
	}
	var people: Dictionary = all_people()
	for key in ["points", "last_talk_day"]:
		var saved: Variant = data.get(key)
		if not saved is Dictionary:
			continue
		for id in saved:
			var value: Variant = saved[id]
			if people.has(id) and (value is int or value is float) and is_finite(float(value)):
				var low := float(MIN_POINTS) if key == "points" else 0.0
				var high := float(_cap() if key == "points" else 9999)
				clean[key][id] = int(clampf(float(value), low, high))
	var quests: Variant = data.get("rewarded_quests")
	if quests is Array:
		for id in quests:
			if id is String and id not in clean["rewarded_quests"]:
				for profile: Dictionary in people.values():
					if profile.get("quests", {}).has(id):
						clean["rewarded_quests"].append(id)
						break
	var raw_hist: Variant = data.get("chat_history")
	if raw_hist is Dictionary:
		for id in raw_hist:
			if people.has(id) and raw_hist[id] is Array:
				var kept: Array = []
				for turn in raw_hist[id]:
					if turn is Dictionary and str(turn.get("role", "")) in ["user", "assistant"]:
						var txt := str(turn.get("content", "")).strip_edges()
						if not txt.is_empty():
							kept.append({"role": str(turn["role"]), "content": txt.substr(0, 600)})
				if kept.size() > MAX_CHAT_HISTORY:
					kept = kept.slice(kept.size() - MAX_CHAT_HISTORY)
				if not kept.is_empty():
					clean["chat_history"][id] = kept
	var raw_cd: Variant = data.get("ambush_cooldowns")
	if raw_cd is Dictionary:
		for id in raw_cd:
			var v: Variant = raw_cd[id]
			if people.has(id) and (v is int or v is float) and is_finite(float(v)) and float(v) > 0.0:
				clean["ambush_cooldowns"][id] = float(v)
	return clean

func restore(raw: Variant) -> void:
	var clean := sanitize(raw)
	points = clean["points"]
	last_talk_day = clean["last_talk_day"]
	rewarded_quests.assign(clean["rewarded_quests"])
	chat_history = clean["chat_history"]
	ambush_cooldowns = clean["ambush_cooldowns"]

func snapshot() -> Dictionary:
	return {
		"points": points.duplicate(),
		"last_talk_day": last_talk_day.duplicate(),
		"rewarded_quests": rewarded_quests.duplicate(),
		"chat_history": chat_history.duplicate(true),
		"ambush_cooldowns": ambush_cooldowns.duplicate(),
	}

func level(id: String) -> int:
	var index := 0
	var thresholds: Array = catalog()["levels"]
	for i in thresholds.size():
		if int(points.get(id, 0)) >= int(thresholds[i]["min"]):
			index = i
	return index + 1

func contact_available(id: String, day: int) -> bool:
	var profile := person(id)
	return not profile.is_empty() and day >= int(profile["day"])

func story_entry(id: String, tier: int, day: int, play: bool = false) -> Dictionary:
	if not contact_available(id, day) or tier < 1 or tier > level(id):
		return {}
	if _story == null:
		_story = Runtime.new()
	_story.set_flag("day", day)
	var story_id: String = person(id)["stories"][tier - 1]
	var entry := _story.get_dialogue_by_id(story_id)
	if entry.is_empty() or not _story.matches_conditions(entry.get("conditions", {}), story_id):
		return {}
	return _story.trigger_dialogue_by_id(story_id) if play else entry

func add_points(id: String, amount: int) -> int:
	var previous := int(points.get(id, 0))
	var total := mini(_cap(), previous + amount)
	if total > previous:
		points[id] = total
	return total - previous

func add_delta(id: String, delta: int) -> int:
	var previous := int(points.get(id, 0))
	var total := clampi(previous + delta, MIN_POINTS, _cap())
	points[id] = total
	return total - previous

func is_hostile(id: String) -> bool:
	return int(points.get(id, 0)) <= -40

func relation_label(id: String) -> String:
	var score := int(points.get(id, 0))
	if score <= -40:
		return "仇恨 · 危险 (%d)" % score
	if score <= -20:
		return "敌视 · 戒备 (%d)" % score
	if score < 0:
		return "疏远 (%d)" % score
	var tiers: Array = catalog_for(id)["levels"]
	return "Lv.%d %s" % [level(id), str(tiers[level(id) - 1]["name"])]

func append_chat(id: String, role: String, content: String) -> void:
	var txt := content.strip_edges()
	if id.is_empty() or txt.is_empty():
		return
	var arr: Array = chat_history.get(id, [])
	arr.append({"role": role, "content": txt.substr(0, 600)})
	if arr.size() > MAX_CHAT_HISTORY:
		arr = arr.slice(arr.size() - MAX_CHAT_HISTORY)
	chat_history[id] = arr

func get_chat(id: String) -> Array:
	return chat_history.get(id, []).duplicate(true)

func clear_chat(id: String) -> void:
	chat_history.erase(id)

func set_ambush_cooldown(id: String, seconds: float) -> void:
	if not id.is_empty():
		ambush_cooldowns[id] = Time.get_unix_time_from_system() + maxf(10.0, seconds)

func is_ambush_ready(id: String) -> bool:
	var until := float(ambush_cooldowns.get(id, 0.0))
	return Time.get_unix_time_from_system() >= until

func record_talk(id: String, day: int) -> int:
	if not contact_available(id, day) or int(last_talk_day.get(id, 0)) >= day:
		return 0
	last_talk_day[id] = day
	return add_points(id, int(catalog()["gains"]["talk"]))

func gift_value(id: String, item_id: String) -> int:
	var profile := person(id)
	var product := Trade.item(item_id)
	if profile.is_empty() or product.is_empty():
		return 0
	var favorite := Trade.has_matching_tag(product["tags"], profile["likes"])
	var amount: int = catalog()["gains"]["favorite" if favorite else "ordinary"]
	return mini(amount, _cap() - int(points.get(id, 0)))

func reward_completed(entries: Array[Dictionary]) -> Dictionary:
	var gains := {}
	for entry in entries:
		var quest_id := str(entry["id"])
		if entry["status"] != "completed" or quest_id in rewarded_quests:
			continue
		for id in catalog()["people"]:
			var rewards: Dictionary = person(id).get("quests", {})
			if rewards.has(quest_id):
				if quest_id not in rewarded_quests:
					rewarded_quests.append(quest_id)
				gains[id] = int(gains.get(id, 0)) + add_points(id, int(rewards[quest_id]))
	return gains
