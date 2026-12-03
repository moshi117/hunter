extends SceneTree

const StoryRuntime = preload("res://story_runtime.gd")
const Trade := preload("res://world/trade_manager.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Registry := preload("res://world/world_registry.gd")
const StreetCatalog := preload("res://world/street_catalog.gd")
const CityEncounters := preload("res://world/city_encounters.gd")
const Commissions := preload("res://world/street_commissions.gd")
const Art := preload("res://art_library.gd")

const CLASSIFIED_PUBLIC_TERMS := [
	"HUNTER", "Lv.5", "Level 5", "暗部", "理事长", "亚雷斯塔",
	"没有窗户的大楼", "测定报告", "克隆体", "妹妹们"
]

const KNOWS_HUNTER_FORBIDDEN_TERMS := [
	"HUNTER", "暗部", "理事长", "亚雷斯塔", "没有窗户的大楼", "测定报告"
]

const PUBLIC_SCENES := ["city", "school", "cafe", "market", "railcar"]
const PUBLIC_POOLS := [
	"school_lesson", "cafe", "market_friend", "market_bench",
	"city_street", "city_bulletin", "notebook_start", "notebook_return", "depot_patrol",
	"ch2_eve_briefing", "ch2_eve_market", "ch2_eve_wrap",
	"side_shiori_d7", "side_shiori_d15", "side_cargo_d15", "side_cargo_d11", "side_drone_d7", "bond"
]
const HOSPITALIZED_SEPT := ["accelerator", "last_order"]
const INJURED_AFTER_0914 := ["shirai_kuroko"]
const CONFLICT_DATES_PREP := [
	"09-01", "09-03", "09-04", "09-05", "09-06", "09-07",
	"09-08", "09-09", "09-10", "09-19", "09-20", "09-30"
]

const FORBIDDEN_LEGACY_PROTAGONIST_TERMS := [
	"久世律", "久世老师", "久世先生", "久世君", "久世", "外聘理科", "外聘课",
	"外聘研究员", "外聘研究", "外聘", "夜间立领行动服", "经外围门岗检录进入",
	"外部男教师", "研究员先生", "研究员君", "Ritsu Kuse", "Kuse Ritsu", "理事长特批单向通道",
	"猎物先生", "同行先生", "校对先生", "稳重先生"
]

const FORBIDDEN_MAIKA_PATTERNS := [
	"常盘台学生土御门", "常盘台在籍", "常盘台理科生", "舞夏同学",
	"土御门同学", "常盘台二年级", "常盘台一年级", "常盘台的舞夏",
	"舞夏也是常盘台", "舞夏在常盘台读书", "常盘台学生舞夏"
]

const NON_NAMED_WHITELIST := {
	"narrator": {"name": "旁白", "knows_hunter": false},
	"system_hint": {"name": "日程提醒", "knows_hunter": false},
	"encrypted_comm": {"name": "加密通讯", "knows_hunter": true},
	"cafe_staff": {"name": "店员", "knows_hunter": false},
	"dock_worker": {"name": "装卸员", "knows_hunter": false},
	"test_technician": {"name": "测定技师", "knows_hunter": false},
	"district_notice": {"name": "公告栏", "knows_hunter": false}
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var errors := lint_project()
	if errors.is_empty():
		print("STORY_LINT_OK")
		quit(0)
		return
	for err in errors:
		printerr("STORY_LINT_FAILED: " + err)
	quit(1)

static func _strip_yaml_quotes(raw: String) -> String:
	var s := raw.strip_edges()
	if s.length() >= 2 and ((s.begins_with("\"") and s.ends_with("\"")) or (s.begins_with("'") and s.ends_with("'"))):
		return s.substr(1, s.length() - 2)
	return s

static func parse_lore_yaml(path: String, root_key: String) -> Dictionary:
	var records := {}
	if not FileAccess.file_exists(path):
		return records
	var text := FileAccess.get_file_as_string(path)
	var in_section := false
	var current_id := ""
	var current := {}
	for raw_line in text.split("\n"):
		var line := raw_line.rstrip("\r")
		var trimmed := line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		if not in_section:
			if trimmed == root_key + ":":
				in_section = true
			continue
		if line.begins_with("  - "):
			if not current_id.is_empty():
				records[current_id] = current
			current = {}
			current_id = ""
			var rest := trimmed.substr(2).strip_edges()
			var colon := rest.find(":")
			if colon > 0:
				var k := rest.substr(0, colon).strip_edges()
				var v := _strip_yaml_quotes(rest.substr(colon + 1))
				current[k] = v
				if k == "id":
					current_id = v
		elif line.begins_with("    ") and not current.is_empty():
			var colon := trimmed.find(":")
			if colon > 0:
				var k := trimmed.substr(0, colon).strip_edges()
				var v_raw := trimmed.substr(colon + 1).strip_edges()
				if v_raw == "true":
					current[k] = true
				elif v_raw == "false":
					current[k] = false
				else:
					current[k] = _strip_yaml_quotes(v_raw)
	if not current_id.is_empty():
		records[current_id] = current
	return records

static func find_classified_hits(text: String, terms: Array) -> Array[String]:
	var hits: Array[String] = []
	var lower := text.to_lower()
	var compact := text.replace(" ", "").replace("\t", "").replace("\u3000", "").to_lower()
	for term_v in terms:
		var term := str(term_v)
		var norm_term := term.replace(" ", "").to_lower()
		if lower.contains(term.to_lower()) or compact.contains(norm_term):
			hits.append(term)
	return hits

static func extract_gd_hud_strings(path: String) -> Array[String]:
	var results: Array[String] = []
	if not FileAccess.file_exists(path):
		return results
	var text := FileAccess.get_file_as_string(path)
	var re := RegEx.new()
	re.compile("\"([^\"]*)\"")
	var hud_markers := ["caption(", "label(", "glass_button(", "detail =", "action.text =", "hud_title", "hud_subtitle", "place_label", "time_label", "goal_title", "goal_body", "status_label", "speaker :=", "remark :="]
	for raw_line in text.split("\n"):
		var trimmed := raw_line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		var relevant := false
		for marker in hud_markers:
			if trimmed.contains(marker):
				relevant = true
				break
		if not relevant:
			continue
		for m in re.search_all(trimmed):
			var lit := m.get_string(1)
			if not lit.is_empty() and not lit.begins_with("res://"):
				results.append(lit)
	return results

static func load_project_bundle(data_root: String = "res://data/story") -> Dictionary:
	var characters := parse_lore_yaml("res://docs/lore/characters.yaml", "characters")
	var locations := parse_lore_yaml("res://docs/lore/locations.yaml", "locations")
	var runtime := StoryRuntime.new(data_root)
	var scenes_data: Variant = runtime._read_json(data_root.path_join("scenes.json"))
	var quests_data: Variant = runtime._read_json(data_root.path_join("quests.json"))
	var quest_board_path := data_root.path_join("quest_board.json")
	var quest_board_data: Variant = runtime._read_json(quest_board_path) if FileAccess.file_exists(quest_board_path) else {}
	var script_hud := {
		"open_district_base.gd": extract_gd_hud_strings("res://world/open_district_base.gd"),
		"district.gd": extract_gd_hud_strings("res://district.gd"),
		"bond_panel.gd": extract_gd_hud_strings("res://world/bond_panel.gd"),
		"trade_panel.gd": extract_gd_hud_strings("res://world/trade_panel.gd")
	}
	for name in ["open_world_hub", "street_dialogue", "street_events", "contact_dialogue", "contact_terminal", "terminal_field_events", "tavern_loop"]:
		script_hud[name + ".gd"] = extract_gd_hud_strings("res://world/" + name + ".gd")
	return {
		"characters": characters,
		"locations": locations,
		"scenes_data": scenes_data if scenes_data is Dictionary else {},
		"quests_data": quests_data if quests_data is Dictionary else {},
		"quest_board_data": quest_board_data if quest_board_data is Dictionary else {},
		"dialogues": runtime.dialogues,
		"script_hud": script_hud,
		"runtime": runtime
	}

static func lint_project(data_root: String = "res://data/story") -> Array[String]:
	var bundle := load_project_bundle(data_root)
	var errors := lint_bundle(bundle)
	_lint_legacy_protagonist_tree(data_root, errors)
	if data_root == "res://data/story":
		_lint_legacy_project_text(errors)
		_lint_rpg(bundle, errors)
		_scan_rpg_text(preload("res://world/conversation_topics.gd").data(), "conversation_topics.json", errors)
		_lint_street_catalog(errors)
		_lint_city_encounters(errors)
		_lint_commissions(errors)
		_lint_city_schedule(errors)
		_scan_rpg_text(preload("res://world/city_journal.gd").data(), "city_journal.json", errors)
		_scan_rpg_text(preload("res://world/appointments.gd").data(), "appointments.json", errors)
		var sample_case_path := "res://data/world/sample_case.json"
		_scan_rpg_text(JSON.parse_string(FileAccess.get_file_as_string(sample_case_path)), sample_case_path, errors)
		_scan_rpg_text(preload("res://world/city_life.gd").catalog(), "city_life.json", errors)
		for path in ["res://data/rpg/tavern_reactions.json", "res://data/world/terminal_threads.json"]:
			_scan_rpg_text(JSON.parse_string(FileAccess.get_file_as_string(path)), path, errors)
	return errors

static func _lint_legacy_project_text(errors: Array[String]) -> void:
	for directory in ["res://data/characters", "res://data/rpg", "res://data/world", "res://world", "res://act", "res://turn_based", "res://docs"]:
		_lint_legacy_protagonist_tree(directory, errors)
	for file in DirAccess.get_files_at("res://"):
		if file.get_extension() in ["gd", "tscn", "md"]:
			_lint_legacy_protagonist_file("res://" + file, errors)

static func _lint_legacy_protagonist_tree(directory: String, errors: Array[String]) -> void:
	for file in DirAccess.get_files_at(directory):
		if file.get_extension() in ["json", "gd", "tscn", "tres", "md", "yaml"]:
			_lint_legacy_protagonist_file(directory.path_join(file), errors)
	for child in DirAccess.get_directories_at(directory):
		_lint_legacy_protagonist_tree(directory.path_join(child), errors)

static func _lint_legacy_protagonist_file(path: String, errors: Array[String]) -> void:
	var source := FileAccess.get_file_as_string(path)
	var hits := find_classified_hits(source, FORBIDDEN_LEGACY_PROTAGONIST_TERMS)
	# 涵盖也可能在机密对白和 JSON 转义字符串里出现的旧设定。
	if hits.is_empty() and path.get_extension() == "json" and source.contains("\\u"):
		var decoded: Variant = JSON.parse_string(source)
		hits = find_classified_hits(JSON.stringify(decoded), FORBIDDEN_LEGACY_PROTAGONIST_TERMS)
	if not hits.is_empty():
		errors.append("%s: legacy protagonist terminology: %s" % [path, ", ".join(hits)])

static func _scan_rpg_text(value: Variant, path: String, errors: Array[String]) -> void:
	if value is String:
		if not find_classified_hits(value, CLASSIFIED_PUBLIC_TERMS).is_empty():
			errors.append("%s: public text leaks a classified term" % path)
		_check_maika_constraints(value, errors, path)
	elif value is Dictionary:
		for field in value:
			_scan_rpg_text(value[field], path + "." + str(field), errors)
	elif value is Array:
		for entry in value:
			_scan_rpg_text(entry, path, errors)

static func _lint_city_encounters(errors: Array[String]) -> void:
	var data := CityEncounters.data()
	_scan_rpg_text(data, "city_encounters.json", errors)
	_scan_rpg_text(CityEncounters.OUTCOMES, "city encounter outcomes", errors)
	_scan_rpg_text(preload("res://world/street_population.gd").ROUTINE_LINES, "street routines", errors)
	var titles: Array[String] = []
	var genres: Array[String] = []
	var districts := Registry.get_playable_districts().map(func(area: Dictionary) -> float: return float(area["id"]))
	for group: Dictionary in data.get("groups", []):
		if StreetCatalog.role(str(group.get("role", ""))).is_empty() or group.get("districts", []).is_empty() or group["districts"].any(func(id: Variant) -> bool: return id not in districts):
			errors.append("city_encounters.json: unexpected area or cast in " + str(group.get("id", "")))
		for row: Array in group.get("scenes", []):
			if row.size() < 2 or row.size() > 3:
				errors.append("city_encounters.json: malformed seed")
				continue
			var genre: String = row[2] if row.size() == 3 else "choice"
			if row[0] in titles or CityEncounters.safe_text(row[0], 22).is_empty() or CityEncounters.safe_text(row[1], 105).is_empty() or genre not in CityEncounters.GENRES:
				errors.append("city_encounters.json: invalid or duplicate seed " + str(row[0]))
			titles.append(row[0])
			if genre not in genres:
				genres.append(genre)
	if titles.size() < 100 or genres.size() != CityEncounters.GENRES.size():
		errors.append("city_encounters.json: expected 100 unique seeds covering all genres")
	for area: Dictionary in Registry.get_playable_districts():
		for routine: Dictionary in area["street"].get("routines", []):
			if StreetCatalog.role(str(routine.get("role", ""))).is_empty() or routine.get("activity") not in ["head_home", "browse", "wait", "shift", "inspect"] \
					or routine.get("hours", []).size() != 2 or routine.get("route", []).size() != 2:
				errors.append("districts.json: malformed NPC routine")
			_scan_rpg_text(routine, "districts.json.routines", errors)

static func _lint_commissions(errors: Array[String]) -> void:
	_scan_rpg_text(Commissions.data(), "street_commissions.json", errors)
	for area: Dictionary in Registry.get_playable_districts():
		var district := int(area["id"])
		var stop := Commissions.stop(district)
		if stop.get("pos", []).size() != 3 or stop.get("routes", []).size() != 2 or StreetCatalog.role(stop.get("role", "")).is_empty():
			errors.append("street_commissions.json: invalid stop for " + str(district))
			continue
		for route: Array in stop["routes"]:
			if route.size() != 2 or route[0] == route[1] or float(district) in route or route.any(func(id: Variant) -> bool: return Commissions.stop(int(id)).is_empty()):
				errors.append("street_commissions.json: invalid route for " + str(district))

static func _lint_city_schedule(errors: Array[String]) -> void:
	var city: Dictionary = preload("res://world/city_life.gd").catalog()
	var timeline := parse_lore_yaml("res://docs/lore/timeline.yaml", "events")
	for item: Dictionary in city.get("bulletins", []):
		var lore_id := str(item.get("lore_event", ""))
		var start_minute := int(item.get("from_minute", 0))
		if str(item.get("from", "")) > str(item.get("through", "")) or start_minute < 0 or start_minute >= 1440:
			errors.append("city_life.json: invalid bulletin schedule")
		if not lore_id.is_empty() and not timeline.has(lore_id):
			errors.append("city_life.json: unknown lore entry " + lore_id)
		if str(item.get("detail", "")).is_empty():
			errors.append("city_life.json: bulletin missing public detail")
	for rule: Dictionary in city.get("date_holds", []):
		if not _valid_city_dates(rule.get("days")) or str(rule.get("notice", "")).is_empty():
			errors.append("city_life.json: invalid date hold")
		for contact: String in rule.get("contacts", []):
			if Bonds.person(contact).is_empty():
				errors.append("city_life.json: unknown date hold contact " + contact)

static func _valid_city_dates(value: Variant) -> bool:
	return value is Array and value.size() == 2 and (value[0] is float or value[0] is int) \
		and (value[1] is float or value[1] is int) and float(value[0]) == int(value[0]) \
		and float(value[1]) == int(value[1]) and int(value[0]) >= 0 and int(value[0]) <= int(value[1])

static func _lint_street_catalog(errors: Array[String]) -> void:
	var catalog := StreetCatalog.data()
	_scan_rpg_text(catalog, "random_events.json", errors)
	for script in ["open_world_hub", "street_dialogue", "street_events"]:
		_scan_rpg_text(extract_gd_hud_strings("res://world/%s.gd" % script), script, errors)
	var cast: Dictionary = catalog["cast"]
	if cast.size() != 6 or catalog["events"].size() < 24:
		errors.append("random_events.json: expected six cast roles and at least 24 events")
	for id in cast:
		if not Art.STREET_PORTRAITS.has(id) or str(cast[id].get("name", "")).is_empty() or cast[id].get("lines", {}).is_empty():
			errors.append("random_events.json: invalid cast role " + id)
		for lines: Array in cast[id]["lines"].values():
			if lines.is_empty() or lines.any(func(line: Variant) -> bool: return str(line).strip_edges().is_empty()):
				errors.append("random_events.json: empty ambient lines for " + id)
	for area: Dictionary in Registry.get_playable_districts():
		var roles: Array = area["street"].get("walker_cast", [])
		if roles.is_empty() or roles.any(func(id: Variant) -> bool: return not cast.has(id)):
			errors.append("districts.json: invalid walker cast in " + str(area["id"]))
		for standing: Dictionary in area["street"].get("standers", []):
			if not cast.has(standing.get("role")) or standing.get("pos", []).size() != 3:
				errors.append("districts.json: invalid standing actor in " + str(area["id"]))
	var ids := {}
	var kinds := {}
	var district_ids: Array = Registry.get_playable_districts().map(func(area: Dictionary) -> float: return float(area["id"]))
	var time_ids: Array = Registry.get_time_slots().map(func(slot: Dictionary) -> String: return slot["id"])
	for event: Dictionary in catalog["events"]:
		var id: String = event.get("id", "")
		var kind: String = event.get("kind", "")
		var label := "random_events.json." + id
		if id.is_empty() or ids.has(id) or kind not in StreetCatalog.KINDS:
			errors.append(label + ": missing or duplicate event id, or invalid event kind")
		ids[id] = true
		kinds[kind] = true
		if not cast.has(event.get("actor")) and not (kind == "challenge" and event.get("actor") == "robot"):
			errors.append(label + ": invalid street actor")
		for field in ["title", "line", "done", "prompt"]:
			if str(event.get(field, "")).strip_edges().is_empty():
				errors.append(label + ": missing " + field)
		if not StreetCatalog.PREPARATION_DAYS.has(str(int(event.get("min_day", 1)))) or event["districts"].is_empty() or event["districts"].any(func(code: Variant) -> bool: return code not in district_ids):
			errors.append(label + ": invalid story gate or district")
		if event.has("calendar_days") and not _valid_city_dates(event["calendar_days"]):
			errors.append(label + ": invalid city calendar range")
		if event.get("time", []).any(func(slot: Variant) -> bool: return slot not in time_ids) or event.get("weather", []).any(func(state: Variant) -> bool: return state not in Registry.WEATHER_IDS):
			errors.append(label + ": invalid time or weather")
		match kind:
			"choice":
				var options: Array = event.get("options", [])
				if options.size() < 2 or options.size() > 3:
					errors.append(label + ": expected two or three branches")
				for option: Dictionary in options:
					if str(option.get("label", "")).is_empty() or str(option.get("reply", "")).is_empty():
						errors.append(label + ": missing branch label or reply")
					_lint_event_reward(option.get("reward", {}), label, errors)
			"challenge":
				if float(event.get("limit", 0)) <= 0.0 or event.get("mode") not in ["moving", "checkpoints"] or event.get("prop") not in ["cleaner", "balloon", "beacon"]:
					errors.append(label + ": invalid challenge configuration")
				if event.get("mode") == "checkpoints" and event.get("offsets", []).is_empty() or event.get("mode") == "moving" and float(event.get("gate_seconds", 0.0)) <= 0.0:
					errors.append(label + ": invalid challenge targets")
			"spar":
				if int(event.get("health", 0)) <= 0 or int(event.get("limit", 0)) <= 0:
					errors.append(label + ": spar requires positive health and time")
			"sale":
				var offer: Dictionary = event.get("offer", {})
				if Trade.item(offer.get("item", "")).is_empty() or int(offer.get("price", 0)) <= 0:
					errors.append(label + ": invalid flash sale offer")
			"encounter":
				if not event.has("weather") and not event.has("time"):
					errors.append(label + ": encounter needs a weather or time restriction")
		if kind in ["aid", "encounter"] and str(event.get("reply", "")).strip_edges().is_empty():
			errors.append(label + ": missing conclusion")
		if kind != "choice":
			_lint_event_reward(event.get("reward", {}), label, errors)
	if kinds.size() != StreetCatalog.KINDS.size():
		errors.append("random_events.json: every supported event kind must be present")

static func _lint_event_reward(reward: Dictionary, label: String, errors: Array[String]) -> void:
	if reward.is_empty() or (reward.has("item") and Trade.item(reward["item"]).is_empty()) or (reward.has("bond") and Bonds.person(reward["bond"]).is_empty()):
		errors.append(label + ": invalid reward")
	for key in ["points", "credits", "affection"]:
		if int(reward.get(key, 0)) < 0:
			errors.append(label + ": unexpected negative reward " + key)

static func _lint_rpg(bundle: Dictionary, errors: Array[String]) -> void:
	var trade := Trade.catalog()
	var bonds := Bonds.catalog()
	_scan_rpg_text(trade, "trade.json", errors)
	_scan_rpg_text(bonds, "bonds.json", errors)
	var tags: Dictionary = trade["tags"]
	for id in trade["items"]:
		var product: Dictionary = trade["items"][id]
		if float(product["price"]) <= 0 or product["tags"].any(func(tag: Variant) -> bool: return not tags.has(tag)):
			errors.append("trade.json: invalid item price or tag for " + id)
	for district in Registry.get_playable_districts():
		var shop := Trade.shop(int(district["id"]))
		if shop.is_empty() or shop["stock"].is_empty():
			errors.append("trade.json: missing stock for district " + str(district["id"]))
		elif shop["stock"].any(func(id: Variant) -> bool: return Trade.item(str(id)).is_empty()):
			errors.append("trade.json: unknown stock in district " + str(district["id"]))
	var tiers: Array = bonds["levels"]
	if tiers.size() != 4 or int(tiers[0]["min"]) != 0:
		errors.append("bonds.json: expected four levels starting at zero")
	else:
		for i in range(1, tiers.size()):
			if int(tiers[i]["min"]) <= int(tiers[i - 1]["min"]):
				errors.append("bonds.json: thresholds must be increasing")
	var runtime: StoryRuntime = bundle["runtime"]
	var quest_ids := {}
	for entry in runtime.quest_board:
		quest_ids[entry["id"]] = true
	for id in bonds["people"]:
		var profile := Bonds.person(id)
		if not bundle["characters"].has(id) or profile["stories"].size() != tiers.size() or profile["likes"].any(func(tag: Variant) -> bool: return not tags.has(tag)):
			errors.append("bonds.json: unknown character or invalid story and gift configuration for " + id)
		for quest in profile["quests"]:
			if not quest_ids.has(quest):
				errors.append("bonds.json: unknown quest " + quest)
		for story_id in profile["stories"]:
			var dialogue := runtime.get_dialogue_by_id(story_id)
			if dialogue.is_empty() or dialogue.get("pool") != "bond" or dialogue.get("chapter_date") not in ["09-16", "09-18"]:
				errors.append("bonds.json: missing or invalid dated story " + story_id)
			else:
				_scan_rpg_text(dialogue.get("title", ""), story_id + ".title", errors)
	var night_people: Dictionary = Bonds.night_catalog().get("people", {})
	for id in night_people:
		var profile: Dictionary = night_people[id]
		if not bundle["characters"].has(id) or profile["stories"].size() != tiers.size() or profile["likes"].any(func(tag: Variant) -> bool: return not tags.has(tag)):
			errors.append("night_contacts.json: unknown character or invalid story and gift configuration for " + id)
		for story_id in profile["stories"]:
			var dialogue := runtime.get_dialogue_by_id(story_id)
			if dialogue.is_empty() or dialogue.get("pool") != "night_bond" or dialogue.get("visibility") != "classified" or dialogue.get("chapter_date") not in ["09-16", "09-18"]:
				errors.append("night_contacts.json: missing or invalid classified dated story " + story_id)

static func _check_maika_constraints(text: String, errors: Array[String], context: String) -> void:
	for bad in FORBIDDEN_MAIKA_PATTERNS:
		if text.contains(bad):
			errors.append("%s: violates Maika lore (must not depict Tsuchimikado Maika as enrolled Tokiwadai student): '%s'" % [context, bad])

static func lint_bundle(bundle: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var characters: Dictionary = bundle.get("characters", {})
	var locations: Dictionary = bundle.get("locations", {})
	var scenes_data: Dictionary = bundle.get("scenes_data", {})
	var quests_data: Dictionary = bundle.get("quests_data", {})
	var quest_board_data: Dictionary = bundle.get("quest_board_data", {})
	var dialogues: Array = bundle.get("dialogues", [])
	var script_hud: Dictionary = bundle.get("script_hud", {})

	if characters.is_empty():
		errors.append("characters.yaml parsed 0 characters")
	if locations.is_empty():
		errors.append("locations.yaml parsed 0 locations")

	var scenes: Dictionary = scenes_data.get("scenes", {})
	for req_scene in ["city", "school", "cafe", "market", "railcar", "depot"]:
		if not scenes.has(req_scene):
			errors.append("scenes.json missing required scene: " + req_scene)

	for scene_id in scenes.keys():
		var cfg: Dictionary = scenes[scene_id]
		var vis := str(cfg.get("visibility", ""))
		if not vis in ["public", "classified"]:
			errors.append("scenes.json[%s]: invalid visibility '%s'" % [scene_id, vis])
		if scene_id in PUBLIC_SCENES and vis != "public":
			errors.append("scenes.json[%s]: public scene must have visibility == 'public'" % scene_id)
		var loc_id := str(cfg.get("location_id", ""))
		if loc_id.is_empty() or not locations.has(loc_id):
			errors.append("scenes.json[%s]: unregistered location_id '%s'" % [scene_id, loc_id])
		for npc in cfg.get("npcs", []):
			if npc is Dictionary and npc.has("character_id"):
				var cid := str(npc["character_id"])
				if not characters.has(cid) and not NON_NAMED_WHITELIST.has(cid):
					errors.append("scenes.json[%s]: unregistered npc character_id '%s'" % [scene_id, cid])
		if vis == "public":
			var public_texts: Array[String] = [
				str(cfg.get("place_title", "")),
				str(cfg.get("time_template", "")),
				str(cfg.get("public_hud_title", "")),
				str(cfg.get("public_hud_subtitle", "")),
				str(cfg.get("guide", ""))
			]
			if cfg.has("classified_hud_title"):
				errors.append("scenes.json[%s]: public scene must not define classified_hud_title" % scene_id)
			for spot in cfg.get("hotspots", []):
				if spot is Dictionary:
					public_texts.append(str(spot.get("label", "")))
					for lrule in spot.get("label_rules", []):
						if lrule is Dictionary:
							public_texts.append(str(lrule.get("label", "")))
			for exp in cfg.get("experiments", []):
				if exp is Dictionary:
					public_texts.append(str(exp.get("title", "")))
					public_texts.append(str(exp.get("prompt", "")))
					public_texts.append(str(exp.get("wrong_feedback", "")))
					for opt in exp.get("options", []):
						public_texts.append(str(opt))
			for pt in public_texts:
				var hits := find_classified_hits(pt, CLASSIFIED_PUBLIC_TERMS)
				if not hits.is_empty():
					errors.append("scenes.json[%s]: public field leaks classified term(s) %s in '%s'" % [scene_id, str(hits), pt])
				_check_maika_constraints(pt, errors, "scenes.json[%s]" % scene_id)

	for dname in scenes_data.get("districts", []):
		var hits := find_classified_hits(str(dname), CLASSIFIED_PUBLIC_TERMS)
		if not hits.is_empty():
			errors.append("scenes.json[districts]: leaks classified term(s) %s in '%s'" % [str(hits), str(dname)])

	var stations: Variant = scenes_data.get("stations", {})
	if stations is Dictionary:
		for skey in stations.keys():
			var st: Dictionary = stations[skey]
			for field_val in [str(st.get("station_name", "")), str(st.get("summary", ""))]:
				var hits := find_classified_hits(field_val, CLASSIFIED_PUBLIC_TERMS)
				if not hits.is_empty():
					errors.append("scenes.json[stations.%s]: leaks classified term(s) %s in '%s'" % [str(skey), str(hits), field_val])

	for script_name in script_hud.keys():
		for lit in script_hud[script_name]:
			var hits := find_classified_hits(str(lit), CLASSIFIED_PUBLIC_TERMS)
			if not hits.is_empty():
				errors.append("%s public HUD string literal leaks classified term(s) %s: '%s'" % [script_name, str(hits), str(lit)])

	var runtime: Variant = bundle.get("runtime", null)
	if runtime != null:
		for pub_scene in PUBLIC_SCENES:
			for flag_state in [false, true]:
				var hud_id: Dictionary = runtime.get_hud_identity(pub_scene, flag_state)
				for val in [str(hud_id.get("title", "")), str(hud_id.get("subtitle", ""))]:
					var hits := find_classified_hits(val, CLASSIFIED_PUBLIC_TERMS)
					if not hits.is_empty():
						errors.append("runtime HUD[%s] leaks classified term(s) %s: '%s'" % [pub_scene, str(hits), val])

	for rule in quests_data.get("rules", []):
		if not rule is Dictionary:
			continue
		var rid := str(rule.get("id", "<unnamed>"))
		var scene_id := str(rule.get("scene", ""))
		var qvis := str(rule.get("visibility", ""))
		if not scenes.has(scene_id):
			errors.append("quests.json[%s]: unknown scene '%s'" % [rid, scene_id])
			continue
		var scene_vis := str(scenes[scene_id].get("visibility", "public"))
		if scene_vis == "public" and qvis != "public":
			errors.append("quests.json[%s]: rule in public scene '%s' must have visibility == 'public'" % [rid, scene_id])
		var check_fields := [str(rule.get("title", "")), str(rule.get("details", "")), str(rule.get("action_label", ""))]
		for txt in check_fields:
			if scene_vis == "public" or qvis == "public":
				var hits := find_classified_hits(txt, CLASSIFIED_PUBLIC_TERMS)
				if not hits.is_empty():
					errors.append("quests.json[%s]: public quest leaks classified term(s) %s in '%s'" % [rid, str(hits), txt])
			_check_maika_constraints(txt, errors, "quests.json[%s]" % rid)

	for qitem in quest_board_data.get("quests", []):
		if not qitem is Dictionary:
			continue
		var qid := str(qitem.get("id", "<unnamed>"))
		var qscene := str(qitem.get("scene", ""))
		var qvis := str(qitem.get("visibility", "public"))
		if not scenes.has(qscene):
			errors.append("quest_board.json[%s]: unknown scene '%s'" % [qid, qscene])
			continue
		var texts := [
			str(qitem.get("location_label", "")),
			str(qitem.get("title", "")),
			str(qitem.get("summary", "")),
			str(qitem.get("action_label", ""))
		]
		for st in qitem.get("stages", []):
			if st is Dictionary:
				var st_scene := str(st.get("scene", ""))
				if not st_scene.is_empty() and not scenes.has(st_scene):
					errors.append("quest_board.json[%s]: stage unknown scene '%s'" % [qid, st_scene])
				texts.append(str(st.get("location_label", "")))
				texts.append(str(st.get("summary", "")))
				texts.append(str(st.get("action_label", "")))
		for txt in texts:
			if qvis == "public":
				var hits := find_classified_hits(txt, CLASSIFIED_PUBLIC_TERMS)
				if not hits.is_empty():
					errors.append("quest_board.json[%s]: public quest leaks classified term(s) %s in '%s'" % [qid, str(hits), txt])
			_check_maika_constraints(txt, errors, "quest_board.json[%s]" % qid)

	var seen_dialogue_ids := {}
	for entry_v in dialogues:
		if not entry_v is Dictionary:
			continue
		var entry: Dictionary = entry_v
		var eid := str(entry.get("id", ""))
		var src := str(entry.get("_source_file", eid))
		if eid.is_empty():
			errors.append("dialogue missing id in " + src)
			continue
		if seen_dialogue_ids.has(eid):
			errors.append("duplicate dialogue id '%s' in %s" % [eid, src])
		seen_dialogue_ids[eid] = true
		var pool := str(entry.get("pool", ""))
		var evis := str(entry.get("visibility", ""))
		var cdate := str(entry.get("chapter_date", ""))
		if not evis in ["public", "classified"]:
			errors.append("dialogue[%s]: invalid visibility '%s'" % [eid, evis])
		if pool in PUBLIC_POOLS and evis != "public":
			errors.append("dialogue[%s]: public pool '%s' must have visibility == 'public'" % [eid, pool])
		if cdate.is_empty():
			errors.append("dialogue[%s]: missing chapter_date" % eid)
		elif pool in PUBLIC_POOLS and cdate in CONFLICT_DATES_PREP:
			errors.append("dialogue[%s]: chapter_date '%s' conflicts with September canon timeline for pool '%s'" % [eid, cdate, pool])

		var lines: Variant = entry.get("lines", [])
		if not lines is Array or lines.is_empty():
			errors.append("dialogue[%s]: lines must be a non-empty array" % eid)
			continue
		for idx in range(lines.size()):
			var line_v: Variant = lines[idx]
			if not line_v is Dictionary:
				errors.append("dialogue[%s] line %d must be an object" % [eid, idx])
				continue
			var line: Dictionary = line_v
			var cid := str(line.get("character_id", ""))
			var speaker := str(line.get("speaker", ""))
			var lid := str(line.get("location_id", ""))
			var lvis := str(line.get("visibility", evis))
			var txt := str(line.get("text", ""))
			var ctx := "dialogue[%s]#%d" % [eid, idx]

			if cid.is_empty() or (not characters.has(cid) and not NON_NAMED_WHITELIST.has(cid)):
				errors.append("%s: unregistered character_id '%s'" % [ctx, cid])
				continue
			if speaker.is_empty():
				errors.append("%s: empty speaker" % ctx)
			if lid.is_empty() or not locations.has(lid):
				errors.append("%s: unregistered location_id '%s'" % [ctx, lid])
			if evis == "public" and lvis != "public":
				errors.append("%s: public event cannot contain non-public line visibility '%s'" % [ctx, lvis])
			if not lvis in ["public", "classified"]:
				errors.append("%s: invalid line visibility '%s'" % [ctx, lvis])

			if lvis == "public":
				for field_val in [speaker, txt]:
					var hits := find_classified_hits(field_val, CLASSIFIED_PUBLIC_TERMS)
					if not hits.is_empty():
						errors.append("%s: public line leaks classified term(s) %s in '%s'" % [ctx, str(hits), field_val])

			var knows_hunter := false
			if characters.has(cid):
				knows_hunter = bool(characters[cid].get("knows_hunter", false))
			elif NON_NAMED_WHITELIST.has(cid):
				knows_hunter = bool(NON_NAMED_WHITELIST[cid].get("knows_hunter", false))
			if not knows_hunter:
				var k_hits := find_classified_hits(txt, KNOWS_HUNTER_FORBIDDEN_TERMS)
				if not k_hits.is_empty():
					errors.append("%s: character '%s' (knows_hunter=false) speaks beyond knowledge boundary %s in '%s'" % [ctx, cid, str(k_hits), txt])

			if cid in HOSPITALIZED_SEPT and (lvis == "public" or lid != "loc_d7_heaven_canceller_hospital"):
				errors.append("%s: '%s' is hospitalized all September and cannot appear at '%s' (%s)" % [ctx, cid, lid, lvis])
			if cid in INJURED_AFTER_0914 and cdate >= "09-15" and cdate <= "09-25" and lid != "loc_d7_heaven_canceller_hospital":
				errors.append("%s: '%s' is hospitalized/wheelchair-bound on '%s' and cannot appear freely at '%s'" % [ctx, cid, cdate, lid])

			_check_maika_constraints(txt, errors, ctx)
			if cid == "tsuchimikado_maika" and lid == "loc_d7_tokiwadai_school":
				if not (txt.contains("缭乱") or txt.contains("研修") or txt.contains("协勤")):
					errors.append("%s: tsuchimikado_maika at Tokiwadai must clarify Ryouran housekeeping/internship role" % ctx)

	return errors
