extends RefCounted

const DATA := "res://data/rpg/bonds.json"
const NIGHT_DATA := "res://data/rpg/night_contacts.json"
const RELATIONS_DATA := "res://data/rpg/relations.json"
const Runtime := preload("res://story_runtime.gd")
const Trade := preload("res://world/trade_manager.gd")
const MIN_POINTS := -100
const MAX_POINTS := 100
const MAX_CHAT_HISTORY := 16
const MAX_EVENT_LOG := 8
static var _catalog: Dictionary = {}
static var _night_catalog: Dictionary = {}
static var _relations: Dictionary = {}

var points: Dictionary = {}
var last_talk_day: Dictionary = {}
var rewarded_quests: Array[String] = []
var chat_history: Dictionary = {}
var ambush_cooldowns: Dictionary = {}
var event_log: Dictionary = {}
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

static func relations() -> Dictionary:
	if _relations.is_empty():
		if FileAccess.file_exists(RELATIONS_DATA):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(RELATIONS_DATA))
			if data is Dictionary:
				_relations = data
		if _relations.is_empty():
			_relations = {"factions": {}, "characters": {}}
	return _relations

static func factions() -> Dictionary:
	return relations().get("factions", {})

static func faction(faction_id: String) -> Dictionary:
	return factions().get(faction_id, {})

static func relation_profile(char_id: String) -> Dictionary:
	return relations().get("characters", {}).get(char_id, {})

static func faction_of(char_id: String) -> Dictionary:
	var fid := str(relation_profile(char_id).get("faction_id", ""))
	return faction(fid)

static func faction_members(faction_id: String) -> Array[String]:
	var members: Array[String] = []
	var chars: Dictionary = relations().get("characters", {})
	for cid: String in all_people():
		if str(chars.get(cid, {}).get("faction_id", "")) == faction_id:
			members.append(cid)
	return members

static func character_friends(char_id: String) -> Array:
	return relation_profile(char_id).get("friends", [])

static func character_rivals(char_id: String) -> Array:
	return relation_profile(char_id).get("rivals", [])

static func character_traits(char_id: String) -> Array:
	return relation_profile(char_id).get("traits", [])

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
	return MAX_POINTS

static func sanitize(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var clean := {
		"points": {},
		"last_talk_day": {},
		"rewarded_quests": [],
		"chat_history": {},
		"ambush_cooldowns": {},
		"event_log": {},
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
	var raw_log: Variant = data.get("event_log")
	if raw_log is Dictionary:
		for id in raw_log:
			if people.has(id) and raw_log[id] is Array:
				var entries: Array = []
				for row in raw_log[id]:
					if row is Dictionary:
						var msg := str(row.get("text", "")).strip_edges()
						if not msg.is_empty():
							entries.append({
								"day": maxi(1, int(row.get("day", 1))),
								"delta": clampi(int(row.get("delta", 0)), -100, 100),
								"text": msg.substr(0, 80),
							})
				if entries.size() > MAX_EVENT_LOG:
					entries = entries.slice(entries.size() - MAX_EVENT_LOG)
				if not entries.is_empty():
					clean["event_log"][id] = entries
	return clean

func restore(raw: Variant) -> void:
	var clean := sanitize(raw)
	points = clean["points"]
	last_talk_day = clean["last_talk_day"]
	rewarded_quests.assign(clean["rewarded_quests"])
	chat_history = clean["chat_history"]
	ambush_cooldowns = clean["ambush_cooldowns"]
	event_log = clean["event_log"]

func snapshot() -> Dictionary:
	return {
		"points": points.duplicate(),
		"last_talk_day": last_talk_day.duplicate(),
		"rewarded_quests": rewarded_quests.duplicate(),
		"chat_history": chat_history.duplicate(true),
		"ambush_cooldowns": ambush_cooldowns.duplicate(),
		"event_log": event_log.duplicate(true),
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

static func relation_tier_for_score(score: int) -> String:
	if score <= -60:
		return "死敌"
	if score <= -40:
		return "仇恨"
	if score <= -20:
		return "敌视"
	if score <= -5:
		return "冷淡"
	if score < 10:
		return "中立"
	if score < 30:
		return "友善"
	if score < 60:
		return "信赖"
	return "挚交"

func relation_tier_name(id: String) -> String:
	return relation_tier_for_score(int(points.get(id, 0)))

static func relation_color(score: int) -> Color:
	if score <= -40:
		return Color("c94a4a")
	if score <= -15:
		return Color("d67456")
	if score < 10:
		return Color("55707a")
	if score < 30:
		return Color("2d8f6f")
	return Color("1f7a68")

func faction_score(faction_id: String) -> int:
	var members := faction_members(faction_id)
	if members.is_empty():
		return 0
	var total := 0
	for cid in members:
		total += int(points.get(cid, 0))
	return int(round(float(total) / float(members.size())))

func faction_tier_name(faction_id: String) -> String:
	return relation_tier_for_score(faction_score(faction_id))

func district_trade_perk(district_id: int) -> Dictionary:
	var best_fid := ""
	var best_name := ""
	var best_score := 0
	var has_candidate := false
	for fid: String in factions():
		var fdata: Dictionary = faction(fid)
		if int(fdata.get("district", 0)) != district_id:
			continue
		var fscore := faction_score(fid)
		var is_pub := str(fdata.get("category", "public")) == "public"
		if not has_candidate or absi(fscore) > absi(best_score) or (absi(fscore) == absi(best_score) and is_pub):
			has_candidate = true
			best_fid = fid
			best_name = str(fdata.get("short", fdata.get("name", fid)))
			best_score = fscore
	if best_score >= 40:
		return {"faction_id": best_fid, "score": best_score, "buy_mult": 0.90, "sell_mult": 1.05, "label": "%s信赖 · 采购9折" % best_name}
	if best_score >= 15:
		return {"faction_id": best_fid, "score": best_score, "buy_mult": 0.95, "sell_mult": 1.02, "label": "%s友善 · 采购95折" % best_name}
	if best_score <= -25:
		return {"faction_id": best_fid, "score": best_score, "buy_mult": 1.06, "sell_mult": 0.95, "label": "%s敌视 · 采购+6%%" % best_name}
	return {"faction_id": best_fid, "score": best_score, "buy_mult": 1.0, "sell_mult": 1.0, "label": ""}

func log_event(id: String, day: int, delta: int, text: String) -> void:
	var msg := text.strip_edges()
	if id.is_empty() or msg.is_empty():
		return
	var arr: Array = event_log.get(id, [])
	arr.append({
		"day": maxi(1, day),
		"delta": clampi(delta, -100, 100),
		"text": msg.substr(0, 80),
	})
	if arr.size() > MAX_EVENT_LOG:
		arr = arr.slice(arr.size() - MAX_EVENT_LOG)
	event_log[id] = arr

func get_events(id: String) -> Array:
	return event_log.get(id, []).duplicate(true)

func apply_relation_ripple(source_id: String, delta: int, day: int, source_reason: String = "") -> Array[Dictionary]:
	var ripples: Array[Dictionary] = []
	if absi(delta) < 5:
		return ripples
	var source_name := str(person(source_id).get("name", source_id))
	var reason_tag := source_reason.strip_edges()
	for entry in character_friends(source_id):
		if not (entry is Dictionary):
			continue
		var fid := str(entry.get("id", ""))
		if fid.is_empty() or fid == source_id or person(fid).is_empty():
			continue
		var r_delta := clampi(int(round(float(delta) * 0.25)), -5, 4)
		if r_delta == 0:
			continue
		var actual := add_delta(fid, r_delta)
		if actual != 0:
			var desc := "受%s关系涟漪影响" % source_name
			if not reason_tag.is_empty():
				desc += "（%s）" % reason_tag
			log_event(fid, day, actual, desc)
			ripples.append({"id": fid, "name": str(person(fid).get("name", fid)), "delta": actual})
	for entry in character_rivals(source_id):
		if not (entry is Dictionary):
			continue
		var rid := str(entry.get("id", ""))
		if rid.is_empty() or rid == source_id or person(rid).is_empty():
			continue
		var opp_delta := 0
		var desc := ""
		if delta <= -8:
			opp_delta = clampi(int(round(float(-delta) * 0.2)), 1, 4)
			desc = "见你与宿敌%s交恶，对你另眼相看" % source_name
		elif delta >= 12:
			opp_delta = -2 if delta >= 16 else -1
			desc = "得知你与宿敌%s走得很近，略生戒心" % source_name
		if opp_delta != 0:
			var actual := add_delta(rid, opp_delta)
			if actual != 0:
				log_event(rid, day, actual, desc)
				ripples.append({"id": rid, "name": str(person(rid).get("name", rid)), "delta": actual})
	return ripples

func build_ai_social_context(char_id: String) -> String:
	var lines := PackedStringArray()
	var traits := character_traits(char_id)
	if not traits.is_empty():
		var t_strs := PackedStringArray()
		for t in traits:
			if t is Dictionary:
				var lvl := int(t.get("level", 1))
				t_strs.append("%s(%s%d)" % [str(t.get("label", "")), "+" if lvl > 0 else "", lvl])
		lines.append("性格特质：" + "、".join(t_strs))
	var fdata := faction_of(char_id)
	if not fdata.is_empty():
		var fid := str(fdata["id"])
		var fscore := faction_score(fid)
		lines.append("所属势力：%s（当前势力整体印象：%s %d）" % [str(fdata["name"]), relation_tier_for_score(fscore), fscore])
	var rel_bits := PackedStringArray()
	for f in character_friends(char_id):
		if f is Dictionary:
			var tid := str(f.get("id", ""))
			var tname := str(person(tid).get("name", tid))
			var sc := int(points.get(tid, 0))
			if sc != 0 or rel_bits.size() < 2:
				rel_bits.append("亲友%s[%s:%s %d]" % [tname, str(f.get("tag", "")), relation_tier_for_score(sc), sc])
	for r in character_rivals(char_id):
		if r is Dictionary:
			var tid := str(r.get("id", ""))
			var tname := str(person(tid).get("name", tid))
			var sc := int(points.get(tid, 0))
			if sc != 0 or rel_bits.size() < 4:
				rel_bits.append("宿敌%s[%s:%s %d]" % [tname, str(r.get("tag", "")), relation_tier_for_score(sc), sc])
	if not rel_bits.is_empty():
		lines.append("人际圈风评：" + "；".join(rel_bits))
	var events := get_events(char_id)
	if not events.is_empty():
		var recent := PackedStringArray()
		for i in range(maxi(0, events.size() - 2), events.size()):
			var ev: Dictionary = events[i]
			var d := int(ev.get("delta", 0))
			var dtxt := (" (%+d)" % d) if d != 0 else ""
			recent.append("第%d日 %s%s" % [int(ev.get("day", 1)), str(ev.get("text", "")), dtxt])
		lines.append("近期交集：" + "；".join(recent))
	return "\n".join(lines)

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
	var gained := add_points(id, int(catalog()["gains"]["talk"]))
	if gained > 0:
		log_event(id, day, gained, "街区日常交谈")
	return gained

func gift_value(id: String, item_id: String) -> int:
	var profile := person(id)
	var product := Trade.item(item_id)
	if profile.is_empty() or product.is_empty():
		return 0
	var favorite := Trade.has_matching_tag(product["tags"], profile["likes"])
	var amount: int = catalog()["gains"]["favorite" if favorite else "ordinary"]
	return mini(amount, _cap() - int(points.get(id, 0)))

func reward_completed(entries: Array[Dictionary], story_day: int = 1) -> Dictionary:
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
				var g := add_points(id, int(rewards[quest_id]))
				if g > 0:
					log_event(id, story_day, g, "协力完成「%s」" % str(entry.get("title", quest_id)))
				gains[id] = int(gains.get(id, 0)) + g
	return gains
