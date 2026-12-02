extends Node

const CityLife = preload("res://world/city_life.gd")
const Appointments = preload("res://world/appointments.gd")
const SampleCase = preload("res://world/sample_case.gd")
const CityCase = preload("res://world/city_case.gd")

const WEATHER_REGISTRY := preload("res://world/world_registry.gd")
const Trade := preload("res://world/trade_manager.gd")
const Housing := preload("res://world/housing_manager.gd")
const Bonds := preload("res://world/bond_manager.gd")
const DualIdentityMemory := preload("res://world/dual_identity_memory.gd")
const TerminalThreads := preload("res://world/terminal_threads.gd")

const SCHEMA_VERSION := 1
const DEFAULT_SAVE_PATH := "user://save_slot_1.json"
const MANUAL_SLOT_COUNT := 6
const BENCH_OR_QA_FLAGS := [
	"--act-benchmark",
	"--benchmark",
	"--district-benchmark",
	"--smoke",
	"--act-check",
]
const SCENE_DEFAULT_SPAWNS := {
	"city": [430.0, 394.0],
	"school": [117.0, 422.0],
	"cafe": [118.0, 422.0],
	"market": [752.0, 391.0],
	"depot": [118.0, 392.0],
}
const V0_KEYS := ["scene", "day", "lesson", "paper", "cafe_seen", "cafe_followed", "market_task"]

var active_save_path := DEFAULT_SAVE_PATH
var auto_save_skipped := false
var allow_isolated_auto_save := false

func _ready() -> void:
	auto_save_skipped = has_qa_or_bench_cli_args()

static func has_qa_or_bench_cli_args() -> bool:
	return args_skip_auto_save(OS.get_cmdline_args() + OS.get_cmdline_user_args())

static func args_skip_auto_save(args: PackedStringArray) -> bool:
	for arg in args:
		if arg in BENCH_OR_QA_FLAGS:
			return true
		if arg == "--script" or arg.begins_with("--script="):
			return true
	return false

func set_isolated_save_path(path: String) -> void:
	if path.is_empty() or path == DEFAULT_SAVE_PATH:
		reset_save_path()
		return
	active_save_path = path
	allow_isolated_auto_save = true

func reset_save_path() -> void:
	active_save_path = DEFAULT_SAVE_PATH
	allow_isolated_auto_save = false

func should_skip_auto_save(target_path: String = "") -> bool:
	var resolved := active_save_path if target_path.is_empty() else target_path
	var qa_mode := auto_save_skipped or has_qa_or_bench_cli_args()
	if not qa_mode:
		return false
	if resolved == DEFAULT_SAVE_PATH:
		return true
	return not allow_isolated_auto_save

static func _default_spawn_for_scene(scene_name: String, day_num: int = 1) -> Array:
	if scene_name == "city" and day_num > 1:
		return [762.0, 391.0]
	var fallback: Array = SCENE_DEFAULT_SPAWNS.get(scene_name, [430.0, 394.0])
	return [float(fallback[0]), float(fallback[1])]

static func _is_number(value: Variant) -> bool:
	var t := typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT

static func sanitize_exploration_points(value: Variant) -> int:
	return int(clampf(float(value), 0.0, 999999.0)) if _is_number(value) and is_finite(float(value)) else 0

static func _to_string_array(raw_val: Variant) -> Array[String]:
	var result: Array[String] = []
	if not raw_val is Array:
		return result
	for item in raw_val:
		var s := str(item).strip_edges()
		if not s.is_empty() and not result.has(s):
			result.append(s)
	return result

static func _sanitize_flags(raw_flags: Dictionary) -> Dictionary:
	var flags := raw_flags.duplicate(true)
	var day_val := maxi(1, int(flags.get("day", 1)))
	flags["day"] = day_val
	flags["lesson_done"] = bool(flags.get("lesson_done", false))
	flags["bridge_answer_done"] = bool(flags.get("bridge_answer_done", false))
	flags["cafe_seen"] = maxi(0, int(flags.get("cafe_seen", 0)))
	flags["cafe_followed"] = bool(flags.get("cafe_followed", false))
	flags["market_task"] = maxi(0, int(flags.get("market_task", 0)))
	var default_date := "09-18" if day_val > 1 else "09-16"
	var cdate := str(flags.get("chapter_date", default_date))
	flags["chapter_date"] = default_date if cdate.is_empty() else cdate
	flags["cafe_seen_ids"] = _to_string_array(flags.get("cafe_seen_ids", []))
	flags["seen_events"] = _to_string_array(flags.get("seen_events", []))
	flags["bulletin_checked"] = bool(flags.get("bulletin_checked", false))
	var ts := str(flags.get("time_slot", "afternoon"))
	flags["time_slot"] = ts if ts in ["afternoon", "evening", "night"] else "afternoon"
	flags["notebook_task"] = maxi(0, int(flags.get("notebook_task", 0)))
	flags["depot_patrol"] = maxi(0, int(flags.get("depot_patrol", 0)))
	flags["tracked_quest_id"] = str(flags.get("tracked_quest_id", ""))
	return flags

static func _sanitize_encounter_checkpoint(raw_cp: Variant) -> Dictionary:
	var cp: Dictionary = raw_cp if raw_cp is Dictionary else {}
	var active := bool(cp.get("active", false))
	var enc_path := str(cp.get("encounter_path", "")).strip_edges()
	var enc_id := str(cp.get("encounter_id", "")).strip_edges()
	if active and enc_path.is_empty():
		active = false
	var cleared := _to_string_array(cp.get("cleared_encounters", []))
	return {
		"active": active,
		"encounter_path": enc_path if active else "",
		"encounter_id": enc_id if active else "",
		"cleared_encounters": cleared,
	}

static func _sanitize_location(raw_loc: Variant, scene_name: String, day_num: int) -> Array:
	if raw_loc is Array and raw_loc.size() >= 2 and _is_number(raw_loc[0]) and _is_number(raw_loc[1]):
		var x := float(raw_loc[0])
		var y := float(raw_loc[1])
		if not is_nan(x) and not is_nan(y) and is_finite(x) and is_finite(y):
			return [x, y]
	return _default_spawn_for_scene(scene_name, day_num)

static func _has_v0_shape(raw: Dictionary) -> bool:
	for key in V0_KEYS:
		if raw.has(key):
			return true
	return false

static func _migrate_v0(raw: Dictionary) -> Dictionary:
	if not _has_v0_shape(raw):
		return {}
	var scene_name := "city"
	if raw.has("scene"):
		if typeof(raw["scene"]) != TYPE_STRING:
			return {}
		scene_name = str(raw["scene"]).strip_edges()
		if scene_name.is_empty():
			return {}
		if scene_name == "railcar":
			scene_name = "city"

	if raw.has("day") and not _is_number(raw["day"]):
		return {}
	if raw.has("cafe_seen") and not _is_number(raw["cafe_seen"]):
		return {}
	if raw.has("market_task") and not _is_number(raw["market_task"]):
		return {}
	if raw.has("lesson") and typeof(raw["lesson"]) != TYPE_BOOL:
		return {}
	if raw.has("paper") and typeof(raw["paper"]) != TYPE_BOOL:
		return {}
	if raw.has("cafe_followed") and typeof(raw["cafe_followed"]) != TYPE_BOOL:
		return {}

	var day_val := maxi(1, int(raw.get("day", 1)))
	var flags := _sanitize_flags({
		"day": day_val,
		"lesson_done": bool(raw.get("lesson", raw.get("lesson_done", false))),
		"bridge_answer_done": bool(raw.get("paper", raw.get("bridge_answer_done", false))),
		"cafe_seen": maxi(0, int(raw.get("cafe_seen", 0))),
		"cafe_followed": bool(raw.get("cafe_followed", false)),
		"market_task": maxi(0, int(raw.get("market_task", 0))),
		"chapter_date": str(raw.get("chapter_date", "09-18" if day_val > 1 else "09-16")),
		"time_slot": str(raw.get("time_slot", "afternoon")),
		"cafe_seen_ids": [],
		"seen_events": [],
	})
	var loc := _sanitize_location(raw.get("location", null), scene_name, day_val)
	var enc_cp := _sanitize_encounter_checkpoint(raw.get("encounter_checkpoint", {}))
	var unlocked := _to_string_array(raw.get("unlocked_challenges", []))
	var saved_at := str(raw.get("saved_at", ""))
	if saved_at.is_empty():
		saved_at = Time.get_datetime_string_from_system(false, true)
	return {
		"version": SCHEMA_VERSION,
		"saved_at": saved_at,
		"checkpoint_id": str(raw.get("checkpoint_id", "migrated_v0_" + scene_name)),
		"checkpoint_label": str(raw.get("checkpoint_label", "旧版存档迁移 · " + scene_name)),
		"scene": scene_name,
		"location": loc,
		"flags": flags,
		"encounter_checkpoint": enc_cp,
		"unlocked_challenges": unlocked,
		"city_life": CityLife.sanitize(raw, flags, str(raw.get("open_world_time_slot", ""))),
		"city_case": CityCase.sanitize(raw.get("city_case")),
		"apartment_case_progress": CityCase.sanitize(raw.get("apartment_case_progress")),
		"sample_case": SampleCase.sanitize(raw.get("sample_case")),
		"appointments": Appointments.sanitize(raw.get("appointments")),
		"rpg": _sanitize_rpg(raw.get("rpg")),
	}

static func slot_path(slot: int) -> String:
	if slot <= 0:
		return DEFAULT_SAVE_PATH
	var clamped := clampi(slot, 1, MANUAL_SLOT_COUNT)
	return "user://save_manual_%d.json" % clamped

func list_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot in range(0, MANUAL_SLOT_COUNT + 1):
		var path := slot_path(slot)
		var data := load_from(path)
		var empty := data.is_empty()
		var flags: Dictionary = data.get("flags", {})
		var life: Dictionary = data.get("city_life", {})
		var clock: Dictionary = life.get("clock", {}) if not empty else {}
		var trade_data: Dictionary = data.get("rpg", {}).get("trade", {}) if not empty else {}
		slots.append({
			"slot": slot,
			"title": "自动存档" if slot == 0 else "档案 %d" % slot,
			"path": path,
			"empty": empty,
			"saved_at": str(data.get("saved_at", "")),
			"label": str(data.get("checkpoint_label", data.get("scene", ""))),
			"day": int(flags.get("day", 1)),
			"city_time": "%s %s" % [CityLife.Calendar.date_label(int(clock["day"])),
				CityLife.Calendar.clock_label(int(clock["minute"]))] if not clock.is_empty() else "",
			"district": int(data.get("open_world_district", 7)),
			"time_slot": str(data.get("open_world_time_slot", "day")),
			"credits": int(trade_data.get("credits", 1500)),
			"open_world_mode": bool(data.get("open_world_mode", false)),
		})
	return slots

static func _sanitize_open_world_pos(raw_pos: Variant) -> Array:
	if raw_pos is Array and raw_pos.size() >= 3 and _is_number(raw_pos[0]) and _is_number(raw_pos[1]) and _is_number(raw_pos[2]):
		var x := float(raw_pos[0])
		var y := float(raw_pos[1])
		var z := float(raw_pos[2])
		if not is_nan(x) and not is_nan(y) and not is_nan(z) and is_finite(x) and is_finite(y) and is_finite(z):
			return [snappedf(x, 0.01), snappedf(y, 0.01), snappedf(z, 0.01)]
	return []

static func _sanitize_v1(raw: Dictionary) -> Dictionary:
	if not raw.has("scene") or typeof(raw["scene"]) != TYPE_STRING:
		return {}
	var scene_name := str(raw["scene"]).strip_edges()
	if scene_name.is_empty():
		return {}
	if scene_name == "railcar":
		scene_name = "city"

	if not raw.has("flags") or not raw["flags"] is Dictionary:
		return {}
	var flags := _sanitize_flags(raw["flags"])
	var day_val := int(flags["day"])

	if raw.has("location"):
		if not raw["location"] is Array or raw["location"].size() < 2 or not _is_number(raw["location"][0]) or not _is_number(raw["location"][1]):
			return {}
	var loc := _sanitize_location(raw.get("location", null), scene_name, day_val)

	if raw.has("encounter_checkpoint") and not raw["encounter_checkpoint"] is Dictionary:
		return {}
	var enc_cp := _sanitize_encounter_checkpoint(raw.get("encounter_checkpoint", {}))

	if raw.has("unlocked_challenges") and not raw["unlocked_challenges"] is Array:
		return {}
	var unlocked := _to_string_array(raw.get("unlocked_challenges", []))
	var anchors := _to_string_array(raw.get("unlocked_anchors", []))
	var collected := _to_string_array(raw.get("collected_world_nodes", []))
	var raw_trials: Variant = raw.get("completed_trials", {})
	var trials := {}
	if raw_trials is Dictionary:
		for k in raw_trials.keys():
			if _is_number(raw_trials[k]):
				trials[str(k)] = snappedf(float(raw_trials[k]), 0.1)
	var ow_time := str(raw.get("open_world_time_slot", ""))
	if not (ow_time in ["", "day", "evening", "night"]):
		ow_time = ""

	var saved_at := str(raw.get("saved_at", ""))
	if saved_at.is_empty():
		saved_at = Time.get_datetime_string_from_system(false, true)

	var ow_district := int(raw.get("open_world_district", 7))
	if not bool(WEATHER_REGISTRY.get_district(ow_district).get("playable", false)):
		ow_district = 7

	return {
		"version": SCHEMA_VERSION,
		"saved_at": saved_at,
		"checkpoint_id": str(raw.get("checkpoint_id", "checkpoint_" + scene_name)),
		"checkpoint_label": str(raw.get("checkpoint_label", scene_name)),
		"scene": scene_name,
		"location": loc,
		"flags": flags,
		"encounter_checkpoint": enc_cp,
		"unlocked_challenges": unlocked,
		"unlocked_anchors": anchors,
		"collected_world_nodes": collected,
		"completed_trials": trials,
		"open_world_time_slot": ow_time,
		"city_life": CityLife.sanitize(raw, flags, ow_time),
		"city_case": CityCase.sanitize(raw.get("city_case")),
		"apartment_case_progress": CityCase.sanitize(raw.get("apartment_case_progress")),
		"sample_case": SampleCase.sanitize(raw.get("sample_case")),
		"appointments": Appointments.sanitize(raw.get("appointments")),
		"open_world_mode": bool(raw.get("open_world_mode", false)),
		"open_world_district": ow_district,
		"open_world_pos": _sanitize_open_world_pos(raw.get("open_world_pos", [])),
		"district_weather": WEATHER_REGISTRY.sanitize_weather_selection(raw.get("district_weather", {})),
		"rpg": _sanitize_rpg(raw.get("rpg")),
		"dual_identity_memory": DualIdentityMemory.sanitize(raw.get("dual_identity_memory")),
		"terminal_threads": TerminalThreads.sanitize(raw.get("terminal_threads")),
		"exploration_points": sanitize_exploration_points(raw.get("exploration_points", 0)),
	}

# 仅迁移旧档内存中的显示文字，存档结构、动作存储键和关系 ID 保持原值。
const LEGACY_SAVE_TEXT := {
	"\u7ecf\u5916\u56f4\u95e8\u5c97\u68c0\u5f55\u8fdb\u5165": "按教职员通行规定进入",
	"\u591c\u95f4\u7acb\u9886\u884c\u52a8\u670d": "萨姆战术装甲",
	"\u5916\u8058\u7406\u79d1\u7814\u7a76\u5458": "正式理科教师",
	"\u5916\u8058\u7814\u7a76\u4e0e\u5de5\u574a": "教研与工坊",
	"\u5916\u8058\u7814\u7a76\u534f\u52e4": "理科教研协作",
	"\u5916\u8058\u7814\u7a76\u5458": "理科教师",
	"\u5916\u8058\u7406\u79d1\u8001\u5e08": "正式理科教师",
	"\u5916\u8058\u7406\u79d1": "理科",
	"\u5916\u8058\u6559\u5e08": "理科教师",
	"\u5916\u8058\u8001\u5e08": "流萤老师",
	"\u5916\u8058\u8bfe": "理科课",
	"\u5916\u8058": "教研",
	"\u4e45\u4e16\u8001\u5e08": "流萤老师",
	"\u4e45\u4e16\u5148\u751f": "流萤老师",
	"\u4e45\u4e16\u541b": "流萤",
	"\u4e45\u4e16\u5f8b": "流萤",
	"\u4e45\u4e16": "流萤",
	"\u7814\u7a76\u5458\u5148\u751f": "流萤老师",
	"\u7814\u7a76\u5458\u541b": "流萤老师",
	"\u0052\u0069\u0074\u0073\u0075\u0020\u004b\u0075\u0073\u0065": "Firefly",
	"\u004b\u0075\u0073\u0065\u0020\u0052\u0069\u0074\u0073\u0075": "Firefly",
}

static func _migrate_player_text(value: Variant) -> Variant:
	if value is String:
		var line: String = value
		for old: String in LEGACY_SAVE_TEXT:
			line = line.replace(old, LEGACY_SAVE_TEXT[old])
		return line
	if value is Array:
		var list: Array = []
		for entry: Variant in value:
			list.append(_migrate_player_text(entry))
		return list
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value:
			result[key] = _migrate_player_text(value[key])
		return result
	return value

func migrate_save(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	if raw.has("version"):
		var ver_val: Variant = raw["version"]
		if not _is_number(ver_val):
			return {}
		var ver_float := float(ver_val)
		if is_nan(ver_float) or not is_finite(ver_float):
			return {}
		var ver := int(ver_float)
		if float(ver) != ver_float or ver < 0 or ver > SCHEMA_VERSION:
			return {}
		if ver == 0:
			return _migrate_player_text(_migrate_v0(raw))
		return _migrate_player_text(_sanitize_v1(raw))
	return _migrate_player_text(_migrate_v0(raw))

func validate_save(raw: Dictionary) -> bool:
	return not migrate_save(raw).is_empty()

func build_save_data(params: Dictionary) -> Dictionary:
	var scene_name := str(params.get("scene", "city")).strip_edges()
	if scene_name.is_empty() or scene_name == "railcar":
		scene_name = "city"
	var raw_flags: Variant = params.get("flags", {})
	var flags := _sanitize_flags(raw_flags if raw_flags is Dictionary else {})
	var day_val := int(flags["day"])
	var loc := _sanitize_location(params.get("location", null), scene_name, day_val)
	var enc_cp := _sanitize_encounter_checkpoint(params.get("encounter_checkpoint", {}))
	var unlocked := _to_string_array(params.get("unlocked_challenges", []))
	var anchors := _to_string_array(params.get("unlocked_anchors", []))
	var collected := _to_string_array(params.get("collected_world_nodes", []))
	var raw_trials: Variant = params.get("completed_trials", {})
	var trials := {}
	if raw_trials is Dictionary:
		for k in raw_trials.keys():
			if _is_number(raw_trials[k]):
				trials[str(k)] = snappedf(float(raw_trials[k]), 0.1)
	var ow_time := str(params.get("open_world_time_slot", ""))
	if not (ow_time in ["", "day", "evening", "night"]):
		ow_time = ""
	var ow_district := int(params.get("open_world_district", 7))
	if not bool(WEATHER_REGISTRY.get_district(ow_district).get("playable", false)):
		ow_district = 7
	var saved_at := str(params.get("saved_at", ""))
	if saved_at.is_empty():
		saved_at = Time.get_datetime_string_from_system(false, true)
	return {
		"version": SCHEMA_VERSION,
		"saved_at": saved_at,
		"checkpoint_id": str(params.get("checkpoint_id", "checkpoint_" + scene_name)),
		"checkpoint_label": str(params.get("checkpoint_label", scene_name)),
		"scene": scene_name,
		"location": loc,
		"flags": flags,
		"encounter_checkpoint": enc_cp,
		"unlocked_challenges": unlocked,
		"unlocked_anchors": anchors,
		"collected_world_nodes": collected,
		"completed_trials": trials,
		"open_world_time_slot": ow_time,
		"city_life": CityLife.sanitize(params, flags, ow_time),
		"city_case": CityCase.sanitize(params.get("city_case")),
		"apartment_case_progress": CityCase.sanitize(params.get("apartment_case_progress")),
		"sample_case": SampleCase.sanitize(params.get("sample_case")),
		"appointments": Appointments.sanitize(params.get("appointments")),
		"open_world_mode": bool(params.get("open_world_mode", false)),
		"open_world_district": ow_district,
		"open_world_pos": _sanitize_open_world_pos(params.get("open_world_pos", [])),
		"district_weather": WEATHER_REGISTRY.sanitize_weather_selection(params.get("district_weather", {})),
		"rpg": _sanitize_rpg(params.get("rpg")),
		"dual_identity_memory": DualIdentityMemory.sanitize(params.get("dual_identity_memory")),
		"terminal_threads": TerminalThreads.sanitize(params.get("terminal_threads")),
		"exploration_points": sanitize_exploration_points(params.get("exploration_points", 0)),
	}

func save_to(path: String = "", data: Dictionary = {}, atomic: bool = false) -> Error:
	var resolved := active_save_path if path.is_empty() else path
	var normalized := migrate_save(data) if not data.is_empty() else {}
	if normalized.is_empty():
		return ERR_INVALID_DATA
	var json := JSON.stringify(normalized, "\t")
	if not atomic:
		return _write_save(resolved, json)
	# 案件进度与奖励同写一份临时档，写完后再替换正式档。
	var temp := resolved + ".tmp"
	var result := _write_save(temp, json)
	if result == OK:
		result = DirAccess.rename_absolute(temp, resolved)
	if result != OK and FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	return result

func auto_save(data: Dictionary, path: String = "", atomic: bool = false) -> Error:
	var resolved := active_save_path if path.is_empty() else path
	if should_skip_auto_save(resolved):
		return OK
	return save_to(resolved, data, atomic)


func _write_save(path: String, json: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(json):
		return file.get_error()
	file.flush()
	return file.get_error()

func load_from(path: String = "") -> Dictionary:
	var resolved := active_save_path if path.is_empty() else path
	if not FileAccess.file_exists(resolved):
		return {}
	var text := FileAccess.get_file_as_string(resolved)
	if text.strip_edges().is_empty():
		return {}
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	if not parser.data is Dictionary:
		return {}
	return migrate_save(parser.data)

func has_valid_save(path: String = "") -> bool:
	return not load_from(path).is_empty()

func delete_save(path: String = "") -> Error:
	var resolved := active_save_path if path.is_empty() else path
	if not FileAccess.file_exists(resolved):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(resolved))

static func _sanitize_rpg(value: Variant) -> Dictionary:
	var data: Dictionary = value if value is Dictionary else {}
	return {
		"trade": Trade.sanitize(data.get("trade")),
		"bonds": Bonds.sanitize(data.get("bonds")),
		"housing": Housing.sanitize(data.get("housing")),
	}
