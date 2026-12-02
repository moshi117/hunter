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

static func reaction(char_id: String, id: String, drink: String = "", spoken: String = "") -> Dictionary:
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
	var choices: Array = catalog()["choices"].duplicate()
	if id != "talk" or spoken != cast.get("follow", group["follow"]):
		choices.push_front(cast.get("follow", group["follow"]))
	return {"id": id, "text": text, "reply": reply, "emotion": catalog()["emotions"][id],
		"choices": choices, "reason": action["label"], "tag": tag, "delta": delta, "mail": mail, "drink": drink}

static func tea_line(char_id: String) -> String:
	return _cast(char_id).get("tea", _group(char_id)["tea"])
