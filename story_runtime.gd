extends RefCounted

const Protagonist := preload("res://protagonist_profile.gd")

const DEFAULT_DATA_ROOT := "res://data/story"

var data_root := DEFAULT_DATA_ROOT
var flag_defs: Dictionary = {}
var flags: Dictionary = {}
var districts: Array[String] = []
var stations: Dictionary = {}
var date_labels: Dictionary = {}
var scenes: Dictionary = {}
var quest_rules: Array[Dictionary] = []
var quest_board: Array[Dictionary] = []
var dialogues: Array[Dictionary] = []
var dialogues_by_id: Dictionary = {}
var loaded_dialogue_files: Array[String] = []
var rng := RandomNumberGenerator.new()

func _init(root_dir: String = DEFAULT_DATA_ROOT) -> void:
	rng.randomize()
	reload(root_dir)

func reload(root_dir: String = data_root, preserve_flags: bool = false) -> bool:
	data_root = root_dir.rstrip("/")
	var saved_flags := export_flags() if preserve_flags else {}
	flag_defs.clear()
	districts.clear()
	stations.clear()
	date_labels.clear()
	scenes.clear()
	quest_rules.clear()
	quest_board.clear()
	dialogues.clear()
	dialogues_by_id.clear()
	loaded_dialogue_files.clear()

	var ok := true
	ok = _load_flags(data_root.path_join("flags.json")) and ok
	ok = _load_scenes(data_root.path_join("scenes.json")) and ok
	ok = _load_quests(data_root.path_join("quests.json")) and ok
	ok = _load_quest_board(data_root.path_join("quest_board.json")) and ok
	ok = _load_dialogues(data_root.path_join("dialogues")) and ok

	if preserve_flags and not saved_flags.is_empty():
		import_flags(saved_flags)
	else:
		reset_flags()
	return ok

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("StoryRuntime: missing JSON file: " + path)
		return null
	var text := Protagonist.text(FileAccess.get_file_as_string(path))
	var parser := JSON.new()
	var err := parser.parse(text)
	if err != OK:
		push_error("StoryRuntime: JSON parse error in %s line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data

func _load_flags(path: String) -> bool:
	var data: Variant = _read_json(path)
	if not data is Dictionary:
		return false
	var raw_flags: Variant = data.get("flags", {})
	if raw_flags is Dictionary:
		flag_defs = raw_flags.duplicate(true)
	return true

func _load_scenes(path: String) -> bool:
	var data: Variant = _read_json(path)
	if not data is Dictionary:
		return false
	for item in data.get("districts", []):
		districts.append(str(item))
	var raw_stations: Variant = data.get("stations", {})
	if raw_stations is Dictionary:
		for key in raw_stations.keys():
			stations[int(key)] = raw_stations[key]
	var raw_dates: Variant = data.get("date_labels", {})
	if raw_dates is Dictionary:
		date_labels = raw_dates.duplicate(true)
	var raw_scenes: Variant = data.get("scenes", {})
	if raw_scenes is Dictionary:
		scenes = raw_scenes.duplicate(true)
	return true

func _load_quests(path: String) -> bool:
	var data: Variant = _read_json(path)
	if not data is Dictionary:
		return false
	for item in data.get("rules", []):
		if item is Dictionary:
			quest_rules.append(item)
	return true

func _load_quest_board(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	var data: Variant = _read_json(path)
	if not data is Dictionary:
		return false
	for item in data.get("quests", []):
		if item is Dictionary:
			quest_board.append(item)
	return true

func _collect_json_files(dir_path: String) -> Array[String]:
	var names: Array[String] = []
	var seen := {}
	var dir := DirAccess.open(dir_path)
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			if not dir.current_is_dir():
				var normalized := entry.trim_suffix(".remap")
				if normalized.ends_with(".json") and not seen.has(normalized):
					seen[normalized] = true
					names.append(normalized)
			entry = dir.get_next()
		dir.list_dir_end()
	if names.is_empty():
		for entry in ResourceLoader.list_directory(dir_path):
			var normalized := str(entry).trim_suffix(".remap")
			if normalized.ends_with(".json") and not seen.has(normalized):
				seen[normalized] = true
				names.append(normalized)
	names.sort()
	var paths: Array[String] = []
	for name in names:
		paths.append(dir_path.path_join(name))
	return paths

func _load_dialogues(dir_path: String) -> bool:
	var paths := _collect_json_files(dir_path)
	if paths.is_empty():
		push_error("StoryRuntime: no dialogue JSON files found in " + dir_path)
		return false
	for path in paths:
		var parsed: Variant = _read_json(path)
		if parsed == null:
			return false
		loaded_dialogue_files.append(path)
		if parsed is Dictionary:
			if parsed.has("events") and parsed["events"] is Array:
				for item in parsed["events"]:
					if item is Dictionary:
						_register_dialogue(item, path)
			else:
				_register_dialogue(parsed, path)
		elif parsed is Array:
			for item in parsed:
				if item is Dictionary:
					_register_dialogue(item, path)
	return true

func _register_dialogue(raw: Dictionary, source_path: String) -> void:
	var entry := raw.duplicate(true)
	entry["_source_file"] = source_path
	var id := str(entry.get("id", ""))
	if id.is_empty():
		push_error("StoryRuntime: dialogue missing id in " + source_path)
		return
	dialogues.append(entry)
	dialogues_by_id[id] = entry

func _coerce_flag_value(key: String, value: Variant) -> Variant:
	if not flag_defs.has(key):
		return value
	var decl_type := str(flag_defs[key].get("type", ""))
	match decl_type:
		"int":
			return int(value)
		"bool":
			return bool(value)
		"string":
			return str(value)
		"array":
			return value.duplicate() if value is Array else []
	return value

func reset_flags() -> void:
	flags.clear()
	for key in flag_defs.keys():
		var def_val: Variant = flag_defs[key].get("default", null)
		flags[key] = _coerce_flag_value(key, def_val)

func get_flag(key: String, fallback: Variant = null) -> Variant:
	return flags.get(key, fallback)

func set_flag(key: String, value: Variant) -> void:
	flags[key] = _coerce_flag_value(key, value)
	if key == "day":
		var day_key := str(int(flags[key]))
		if date_labels.has(day_key):
			flags["chapter_date"] = str(date_labels[day_key].get("date", flags.get("chapter_date", "09-16")))

func inc_flag(key: String, delta: int = 1) -> void:
	set_flag(key, int(get_flag(key, 0)) + delta)

func append_unique_flag(key: String, value: Variant) -> void:
	var arr: Array = []
	var current: Variant = get_flag(key, [])
	if current is Array:
		arr = current.duplicate()
	if not arr.has(value):
		arr.append(value)
	set_flag(key, arr)

func export_flags() -> Dictionary:
	return flags.duplicate(true)

func import_flags(data: Dictionary) -> void:
	reset_flags()
	for key in data.keys():
		set_flag(str(key), data[key])

func _compare_scalar(actual: Variant, expected: Variant) -> bool:
	if (actual is int or actual is float) and (expected is int or expected is float):
		return is_equal_approx(float(actual), float(expected))
	return actual == expected

func _array_has_value(arr: Array, target: Variant) -> bool:
	for item in arr:
		if _compare_scalar(item, target):
			return true
	return false

func matches_conditions(conditions: Dictionary, event_id: String = "") -> bool:
	for key in conditions.keys():
		var rule: Variant = conditions[key]
		if key == "any_of":
			if not rule is Array or rule.is_empty():
				return false
			var any_ok := false
			for branch in rule:
				if branch is Dictionary and matches_conditions(branch, event_id):
					any_ok = true
					break
			if not any_ok:
				return false
			continue
		if key == "not_seen":
			if bool(rule) and not event_id.is_empty():
				var seen: Array = get_flag("seen_events", [])
				if seen.has(event_id):
					return false
			continue
		var actual: Variant = get_flag(key, null)
		if rule is Dictionary:
			for op in rule.keys():
				var target: Variant = rule[op]
				match str(op):
					"eq":
						if not _compare_scalar(actual, target):
							return false
					"ne":
						if _compare_scalar(actual, target):
							return false
					"gt":
						if actual == null or float(actual) <= float(target):
							return false
					"gte":
						if actual == null or float(actual) < float(target):
							return false
					"lt":
						if actual == null or float(actual) >= float(target):
							return false
					"lte":
						if actual == null or float(actual) > float(target):
							return false
					"in":
						if not (target is Array and _array_has_value(target, actual)):
							return false
					"not_in":
						if target is Array and _array_has_value(target, actual):
							return false
					"contains":
						if not (actual is Array and _array_has_value(actual, target)):
							return false
		else:
			if not _compare_scalar(actual, rule):
				return false
	return true

func apply_effects(effects: Dictionary, event_id: String = "", pool: String = "", repeatable: bool = true, counts_as_cafe_seen: bool = false) -> void:
	var set_map: Variant = effects.get("set", {})
	if set_map is Dictionary:
		for key in set_map.keys():
			set_flag(str(key), set_map[key])
	var inc_map: Variant = effects.get("inc", {})
	if inc_map is Dictionary:
		for key in inc_map.keys():
			inc_flag(str(key), int(inc_map[key]))
	var append_map: Variant = effects.get("append", {})
	if append_map is Dictionary:
		for key in append_map.keys():
			append_unique_flag(str(key), append_map[key])
	if not repeatable and not event_id.is_empty():
		append_unique_flag("seen_events", event_id)
		if pool == "cafe":
			append_unique_flag("cafe_seen_ids", event_id)
	if pool == "cafe" and counts_as_cafe_seen:
		inc_flag("cafe_seen", 1)

func get_scene_config(scene_id: String) -> Dictionary:
	return scenes.get(scene_id, {})

func get_hud_identity(scene_id: String, classified_active: bool = false) -> Dictionary:
	var cfg := get_scene_config(scene_id)
	var scene_vis := str(cfg.get("visibility", "public"))
	var use_classified := scene_vis == "classified" and classified_active
	if use_classified:
		return {
			"title": str(cfg.get("classified_hud_title", "HUNTER")),
			"subtitle": str(cfg.get("classified_hud_subtitle", "保密行动")),
			"is_classified": true
		}
	return {
		"title": str(cfg.get("public_hud_title", "Lv.0 · 外聘教师")),
		"subtitle": str(cfg.get("public_hud_subtitle", "学园都市 · 日常记录")),
		"is_classified": false
	}

func format_time(scene_id: String) -> String:
	var cfg := get_scene_config(scene_id)
	var tmpl := str(cfg.get("time_template", ""))
	var day_num := int(get_flag("day", 1))
	var day_info: Dictionary = date_labels.get(str(day_num), {})
	var date_str := str(day_info.get("date", get_flag("chapter_date", "09-16")))
	var date_label := str(day_info.get("label", "第 %d 日" % day_num))
	var slot := str(get_flag("time_slot", "afternoon"))
	var slot_label := "午后" if slot == "afternoon" else ("傍晚" if slot == "evening" else "深夜")
	return tmpl.replace("{day}", str(day_num)).replace("{date}", date_str).replace("{date_label}", date_label).replace("{time_slot_label}", slot_label)

func get_spawn(scene_id: String, from_marker: String = "") -> Vector2:
	var cfg := get_scene_config(scene_id)
	if not from_marker.is_empty():
		var from_map: Variant = cfg.get("from_markers", {})
		if from_map is Dictionary and from_map.has(from_marker):
			var pt: Array = from_map[from_marker]
			return Vector2(float(pt[0]), float(pt[1]))
	for rule in cfg.get("spawns", []):
		if rule is Dictionary and matches_conditions(rule.get("conditions", {})):
			var pt: Array = rule.get("position", [0, 0])
			return Vector2(float(pt[0]), float(pt[1]))
	var raw_spawn: Array = cfg.get("spawn", [400, 380])
	return Vector2(float(raw_spawn[0]), float(raw_spawn[1]))

func get_hotspots(scene_id: String) -> Array[Dictionary]:
	var cfg := get_scene_config(scene_id)
	var result: Array[Dictionary] = []
	for raw in cfg.get("hotspots", []):
		if not raw is Dictionary:
			continue
		if not matches_conditions(raw.get("conditions", {})):
			continue
		var title := str(raw.get("label", ""))
		for lrule in raw.get("label_rules", []):
			if lrule is Dictionary and matches_conditions(lrule.get("conditions", {})):
				title = str(lrule.get("label", title))
				break
		var pos: Array = raw.get("p", [0, 0])
		result.append({
			"id": str(raw.get("id", "")),
			"name": title,
			"p": Vector2(float(pos[0]), float(pos[1])),
			"interaction": raw.get("interaction", {})
		})
	return result

func get_quest_for_scene(scene_id: String) -> Dictionary:
	for rule in quest_rules:
		if str(rule.get("scene", "")) != scene_id:
			continue
		if matches_conditions(rule.get("conditions", {})):
			return rule
	return {}

func _resolve_quest_board_entry(raw: Dictionary) -> Dictionary:
	var qid := str(raw.get("id", ""))
	var completed := false
	var comp_cond: Variant = raw.get("complete_conditions", {})
	if comp_cond is Dictionary and not comp_cond.is_empty():
		completed = matches_conditions(comp_cond)
	var unlocked := completed or matches_conditions(raw.get("unlock_conditions", {}))
	if not unlocked:
		return {}
	var summary := str(raw.get("summary", ""))
	var target_marker := str(raw.get("target_marker", ""))
	var action_label := str(raw.get("action_label", ""))
	var target_district := int(raw.get("district", 7))
	var target_scene := str(raw.get("scene", "city"))
	var loc_label := str(raw.get("location_label", ""))
	var ow_district := int(raw.get("open_world_district", 0))
	if not completed:
		for st in raw.get("stages", []):
			if st is Dictionary and matches_conditions(st.get("conditions", {})):
				summary = str(st.get("summary", summary))
				target_marker = str(st.get("target_marker", target_marker))
				action_label = str(st.get("action_label", action_label))
				target_district = int(st.get("district", target_district))
				target_scene = str(st.get("scene", target_scene))
				loc_label = str(st.get("location_label", loc_label))
				ow_district = int(st.get("open_world_district", ow_district))
				break
	var tracked_id := str(get_flag("tracked_quest_id", ""))
	return {
		"id": qid,
		"kind": str(raw.get("kind", "event")),
		"visibility": str(raw.get("visibility", "public")),
		"district": target_district,
		"scene": target_scene,
		"location_label": loc_label,
		"open_world_district": ow_district,
		"title": str(raw.get("title", "")),
		"summary": summary,
		"target_marker": target_marker,
		"action_label": action_label,
		"status": "completed" if completed else "active",
		"tracked": (not completed) and (tracked_id == qid),
	}

func get_quest_board_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw in quest_board:
		var resolved := _resolve_quest_board_entry(raw)
		if not resolved.is_empty():
			out.append(resolved)
	return out

func get_active_quests_for_district(district_num: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in get_quest_board_entries():
		if str(item["status"]) == "active" and int(item["district"]) == district_num:
			out.append(item)
	return out

func get_tracked_quest() -> Dictionary:
	var tracked_id := str(get_flag("tracked_quest_id", ""))
	if tracked_id.is_empty():
		return {}
	for item in get_quest_board_entries():
		if str(item["id"]) == tracked_id:
			if str(item["status"]) == "active":
				return item
			set_flag("tracked_quest_id", "")
			return {}
	return {}

func set_tracked_quest(quest_id: String) -> void:
	set_flag("tracked_quest_id", quest_id)

func get_active_experiment(scene_id: String) -> Dictionary:
	var cfg := get_scene_config(scene_id)
	for exp in cfg.get("experiments", []):
		if exp is Dictionary and matches_conditions(exp.get("conditions", {})):
			return exp
	return {}

func get_eligible_pool_dialogues(pool: String) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	var best_priority := -2147483647
	for entry in dialogues:
		if str(entry.get("pool", "")) != pool:
			continue
		var event_id := str(entry.get("id", ""))
		var default_repeatable := pool != "cafe"
		var repeatable := bool(entry.get("repeatable", default_repeatable))
		if not repeatable:
			var seen: Array = get_flag("seen_events", [])
			var cafe_seen_ids: Array = get_flag("cafe_seen_ids", [])
			if seen.has(event_id) or (pool == "cafe" and cafe_seen_ids.has(event_id)):
				continue
		if not matches_conditions(entry.get("conditions", {}), event_id):
			continue
		var prio := int(entry.get("priority", 0))
		if prio > best_priority:
			best_priority = prio
			matched = [entry]
		elif prio == best_priority:
			matched.append(entry)
	return matched

func trigger_dialogue_entry(entry: Dictionary) -> Dictionary:
	if entry.is_empty():
		return {}
	var event_id := str(entry.get("id", ""))
	var pool := str(entry.get("pool", ""))
	var default_repeatable := pool != "cafe"
	var repeatable := bool(entry.get("repeatable", default_repeatable))
	var default_counts := (pool == "cafe" and not repeatable)
	var counts_as_cafe_seen := bool(entry.get("counts_as_cafe_seen", default_counts))
	apply_effects(entry.get("effects", {}), event_id, pool, repeatable, counts_as_cafe_seen)
	return entry

func pick_and_trigger_pool(pool: String) -> Dictionary:
	var candidates := get_eligible_pool_dialogues(pool)
	if candidates.is_empty():
		return {}
	var idx := 0 if candidates.size() == 1 else rng.randi_range(0, candidates.size() - 1)
	return trigger_dialogue_entry(candidates[idx])

func get_dialogue_by_id(event_id: String) -> Dictionary:
	return dialogues_by_id.get(event_id, {})

func trigger_dialogue_by_id(event_id: String) -> Dictionary:
	var entry := get_dialogue_by_id(event_id)
	return trigger_dialogue_entry(entry)
