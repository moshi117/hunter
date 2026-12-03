extends RefCounted

const Bonds := preload("res://world/bond_manager.gd")
const Trade := preload("res://world/trade_manager.gd")
const DATA := "res://data/rpg/tavern_reactions.json"
static var _catalog: Dictionary = {}

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if raw is Dictionary:
			_catalog = raw
	return _catalog

static func _cast(char_id: String) -> Dictionary:
	return catalog()["cast"].get(char_id, {})

static func _group(char_id: String) -> Dictionary:
	var faction := str(Bonds.faction_of(char_id).get("id", ""))
	var group: String = catalog()["factions"].get(faction, "night" if Bonds.is_night_contact(char_id) else "street")
	return catalog()["groups"][group]

static func action_ids(char_id: String) -> Array[String]:
	var ids: Array[String] = ["pause", "gaze", "tease", "drink"]
	if Bonds.is_night_contact(char_id) or char_id in catalog()["sensitive"]:
		ids.append("probe")
	return ids

static func label(id: String) -> String:
	return catalog()["actions"][id]["label"]

static func episode_stage(impression: Dictionary, familiar: bool) -> String:
	var stages: Dictionary = catalog()["stages"]
	if int(impression.get("suspicion", 0)) >= int(stages["suspicion"]) \
			or int(impression.get("armor_awe", 0)) >= int(stages["armor_awe"]):
		return "discrepancy"
	if familiar or int(impression.get("teacher_trust", 0)) >= int(stages["teacher_trust"]):
		return "familiar"
	return "first"

static func reaction(char_id: String, id: String, drink: String = "", spoken: String = "",
		impression: Dictionary = {}, history: Array = [], familiar: bool = false) -> Dictionary:
	var cast := _cast(char_id)
	var group := _group(char_id)
	var action: Dictionary = catalog()["actions"][id]
	var reply: String = cast.get(id, group.get(id, catalog()["groups"]["duty"].get(id, "")))
	var text := str(action.get("text", spoken))
	if id == "talk" and spoken == cast.get("follow", "") and cast.has("after"):
		reply = cast["after"]
	if reply.contains("|"):
		var parts := reply.split("|", false, 1)
		text = parts[0]
		reply = parts[1]
	var episode: Dictionary = catalog()["episodes"].get(char_id, {})
	var stage: String = episode_stage(impression, familiar)
	var beat: Dictionary = episode.get(stage, {})
	var rumor: bool = stage == "discrepancy" and int(impression.get("armor_awe", 0)) < int(catalog()["stages"]["armor_awe"])
	if rumor:
		beat = episode.get("rumor", {})
	var pause: bool = id == "pause" or (id == "talk" and spoken in catalog()["pause_inputs"])
	if not beat.is_empty():
		if id != "talk":
			reply = beat[id] if beat.has(id) else episode["first"][id] + "\n" + beat["pause"]
			# 旧角色的试探动作曾默认掌握情报。初见改用普通问法，保留食蜂的当面试探。
			if id == "probe" and not (char_id == "shokuhou_misaki" and stage == "first"):
				text = action["text"]
		elif pause:
			reply = beat["pause"]
		else:
			# 信任值可能刚跨过门槛，仍要接住上一轮已经展示给玩家的选项。
			for earlier: Dictionary in episode.values():
				if spoken == earlier["continue"]:
					reply = earlier["answer"]
					break
	var tag: String = action["tag"]
	var delta: Array = action["delta"].duplicate()
	var mail := ""
	if id == "drink":
		var product := str(Trade.item(drink).get("name", "饮料"))
		text = text.replace("{drink}", product)
		reply = reply.replace("{drink}", product)
		tag = "treated_corn_soup" if drink == "hot_corn_soup" else tag
		mail = "drink"
	elif id == "probe":
		match char_id:
			"shokuhou_misaki":
				tag = "mind_blindspot_triggered"
				delta[0] = 0
			"shirai_kuroko", "hokaze_junko":
				delta[0] = 0
			"measure_heart", "iizumi_rita":
				tag = "exchanged_private_number"
				mail = "contact"
	if not beat.is_empty() and (id != "talk" or pause):
		var second: String = beat["repeat"] + "\n" + str(beat["again"] if pause else reply)
		reply = _alternate(reply, second, text, history)
	var choices: Array = catalog()["choices"].duplicate()
	if pause and not beat.is_empty():
		choices.push_front(beat["continue"])
	elif id != "talk" or spoken != cast.get("follow", group["follow"]):
		choices.push_front(cast.get("follow", group["follow"]))
	return {"id": id, "text": text, "reply": reply, "emotion": catalog()["emotions"]["pause" if pause else id],
		"choices": choices, "reason": action["label"], "tag": tag, "delta": delta, "mail": mail, "drink": drink,
		"stage": stage}

static func _alternate(primary: String, alternate: String, text: String, history: Array) -> String:
	# 从已结算历史里反转同动作的上一个版本。滚动裁剪聊天记录后也能继续交替。
	for index in range(history.size() - 2, -1, -1):
		if history[index].get("role") == "user" and history[index].get("content") == text \
				and history[index + 1].get("role") == "assistant":
			return primary if str(history[index + 1]["content"]) == alternate else alternate
	return primary

static func tea_episode(char_id: String) -> Dictionary:
	return catalog()["tea_episodes"].get(char_id, {})

static func tea_line(char_id: String) -> String:
	return _cast(char_id).get("tea", _group(char_id)["tea"])
