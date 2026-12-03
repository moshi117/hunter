extends Node

const DisplaySettings = preload("res://display_settings.gd")
const AudioManager = preload("res://audio_manager.gd")
const InputConfigScript = preload("res://input_config.gd")
const SaveManager = preload("res://save_manager.gd")
const WorldRegistry = preload("res://world/world_registry.gd")
const Trade = preload("res://world/trade_manager.gd")
const Housing = preload("res://world/housing_manager.gd")
const Bonds = preload("res://world/bond_manager.gd")
const DualIdentityMemory := preload("res://world/dual_identity_memory.gd")
const TerminalThreads := preload("res://world/terminal_threads.gd")
const TavernLoop := preload("res://world/tavern_loop.gd")
const StoryRuntime = preload("res://story_runtime.gd")
const CityCalendar = preload("res://world/city_calendar.gd")
const CityJournal := preload("res://world/city_journal.gd")
const CityLife = preload("res://world/city_life.gd")
const CityEncounters := preload("res://world/city_encounters.gd")
const StreetCommissions := preload("res://world/street_commissions.gd")
const ContactTopics := preload("res://world/conversation_topics.gd")
const Appointments = preload("res://world/appointments.gd")
const SampleCase = preload("res://world/sample_case.gd")
const CityCase = preload("res://world/city_case.gd")
const DISTRICT := "res://district.tscn"
const STATION_RESIDENCE := "res://world/housing/station_residence.tscn"
const STATION_HOME := "d07_station_residence"
const HOME_ENTRANCE := Vector3(8.7, 0.0, -23.4)
const TOKIWADAI_LAB := "res://world/tokiwadai_lab/tokiwadai_lab.tscn"
const CAFE_INTERIOR := "res://world/cafe_interior.tscn"
const DISTRICT_15 := "res://world/district_15.tscn"
const DISTRICT_11 := "res://world/district_11.tscn"
const SHELL := "res://shell.tscn"
const ACT := "res://act/arena.tscn"
const WAREHOUSE_MISSION := "res://act/warehouse_mission.tscn"
const TURN_BATTLE := "res://turn_based/depot_drill.tscn"
const WAREHOUSE_BATTLE_RETURN := Vector3(46.0, 0.05, -23.5)
const MODEL := "res://character_viewer.tscn"
const TRAINING_ENCOUNTER := "res://act/data/encounters/dock_training.tres"
const MISSION_ENCOUNTER := "res://act/data/encounters/dock_mission.tres"
var input: Node
var mission := false
var mission_complete := false
var chapter_state := {}
var pending_load_save: Dictionary = {}
var pending_warehouse_zone := ""
var pending_story_battle := ""
var viewer_return_scene := SHELL
var pending_open_world_pos := Vector3.INF
var home_return_pos := Vector3.INF
var station_arrival_weather := ""
var cafe_return_pos := Vector3(-9.1, 0.04, -2.85)
var _tokiwadai_return_pos := Vector3.INF
var _tokiwadai_health := -1
var cafe_daily_rest_day := 0
var pending_hospital_recovery := false
var hospital_recovery_lost := 0
var last_mission_stats: Dictionary = {}
var active_challenge_rules: Dictionary = {}
var challenge_records: Dictionary = {}
var cleared_encounters: Array[String] = []
var unlocked_challenges: Array[String] = []
const START_ANCHORS: Array[String] = ["d7_futsuka", "d15_plaza", "d11_port"]
var unlocked_anchors: Array[String] = START_ANCHORS.duplicate()
var collected_world_nodes: Array[String] = []
var completed_trials: Dictionary = {}
var exploration_points := 0
var open_world_time_slot := ""
var city_calendar := CityCalendar.new()
var city_completed: Dictionary = {}
var street_records: Dictionary = {}
var street_commission: Dictionary = {}
var contact_revisits: Dictionary = {}
var recent_city_events: Array[String] = []
var city_receipts: Dictionary = {}
var journal_archive := -1
var city_case_catalog := CityCase.load_catalog()
var city_case_progress: Dictionary = {}
var apartment_case_catalog := CityCase.load_catalog(CityCase.PARCEL_DATA_PATH)
var apartment_case_progress: Dictionary = {}
var appointments: Dictionary = {}
var sample_case_progress: Dictionary = {}
var sample_encounter_active := false
var warehouse_rehearsal := false
var rehearsal_from_port := false
var district_weather: Dictionary = {}
var current_open_district := 7
var encounter_path := ""
var display_settings: Node
var audio: AudioManager
var save_manager: Node
var trade := Trade.new()
var housing := Housing.new()
var bonds := Bonds.new()
var dual_identity_memory := DualIdentityMemory.new()
var terminal_threads := TerminalThreads.new()
var tavern := TavernLoop.new()
var _quest_story: StoryRuntime
var _story_day := 1
var street_event_revisit: Dictionary = {}

signal bond_feedback(message: String)
signal trade_updated
signal housing_updated
signal terminal_updated

func _ready() -> void:
	tavern.setup(self)
	terminal_threads.day_record(city_calendar.day_offset)
	trade.restore({})
	housing.restore({})
	bonds.restore({})
	display_settings = DisplaySettings.new()
	add_child(display_settings)
	audio = AudioManager.new()
	audio.name = "AudioManager"
	audio.settings = display_settings
	add_child(audio)
	save_manager = SaveManager.new()
	save_manager.name = "SaveManager"
	add_child(save_manager)
	if not save_manager.should_skip_auto_save():
		var saved: Dictionary = save_manager.load_from()
		if not saved.is_empty():
			_restore_chapter_state(saved)
			_apply_saved_exploration(saved)

func apply_viewport_settings(viewport: Viewport) -> void:
	if is_instance_valid(display_settings):
		display_settings.apply_to_viewport_if_active(viewport)

func _enter_tree() -> void:
	if input == null:
		input = InputConfigScript.new()
		input.name = "InputConfig"
		add_child(input)

func open_training() -> void:
	mission = false
	active_challenge_rules = {}
	encounter_path = TRAINING_ENCOUNTER
	change(ACT)

func open_mission(state: Dictionary) -> void:
	warehouse_rehearsal = false
	if not state.is_empty():
		chapter_state = state.duplicate(true)
	mission = true
	mission_complete = false
	active_challenge_rules = {}
	encounter_path = "res://act/data/encounters/warehouse_a_yard.tres"
	pending_warehouse_zone = ""
	change(WAREHOUSE_MISSION)

func start_warehouse_battle() -> void:
	if city_life_unlocked() or not prologue_lesson_done() or not pending_story_battle.is_empty():
		return
	_start_story_battle("warehouse_prologue")

func _start_story_battle(id: String) -> void:
	pending_story_battle = id
	mission = id == "warehouse_prologue"
	mission_complete = false
	warehouse_rehearsal = false
	encounter_path = ""
	pending_warehouse_zone = ""
	change(TURN_BATTLE)

func finish_story_battle(outcome: String, id: String) -> void:
	if pending_story_battle != id:
		return
	pending_story_battle = ""
	pending_load_save = {}
	mission = false
	tavern.record_combat_event("", outcome, true)
	if id == "sample_handoff":
		if outcome == "victory":
			finish_sample_encounter()
		leave_sample_encounter()
		return
	if outcome == "victory":
		mark_encounter_cleared("warehouse_d_elite", false)
		mission_complete = complete_warehouse_prologue()
	pending_open_world_pos = WAREHOUSE_BATTLE_RETURN
	open_district(11)

func open_armor_rehearsal(from_port: bool = false) -> void:
	warehouse_rehearsal = true
	rehearsal_from_port = from_port
	mission = false
	sample_encounter_active = false
	pending_warehouse_zone = ""
	change(WAREHOUSE_MISSION)

func leave_armor_rehearsal() -> void:
	warehouse_rehearsal = false
	if rehearsal_from_port:
		pending_open_world_pos = Vector3(46.0, 0.05, -23.5)
		open_district(11)
	else:
		change(SHELL)

func open_model_viewer(return_scene: String = SHELL) -> void:
	viewer_return_scene = return_scene if not return_scene.is_empty() else SHELL
	change(MODEL)

func start_new_chapter(enter_scene: bool = true) -> void:
	warehouse_rehearsal = false
	pending_story_battle = ""
	_story_day = 1
	city_calendar.restore(null)
	city_completed.clear()
	street_records.clear()
	street_commission.clear()
	contact_revisits.clear()
	recent_city_events.clear()
	city_receipts.clear()
	journal_archive = -1
	city_case_progress.clear()
	apartment_case_progress.clear()
	sample_case_progress.clear()
	appointments.clear()
	sample_encounter_active = false
	cafe_daily_rest_day = 0
	open_world_time_slot = ""
	trade.restore({})
	housing.restore({})
	bonds.restore({})
	dual_identity_memory.restore(null)
	terminal_threads.restore(null)
	terminal_threads.day_record(city_calendar.day_offset)
	unlocked_anchors.assign(START_ANCHORS)
	collected_world_nodes.clear()
	completed_trials.clear()
	district_weather.clear()
	street_event_revisit.clear()
	exploration_points = 0
	_quest_story = null
	pending_load_save = {}
	pending_open_world_pos = Vector3.INF
	pending_warehouse_zone = ""
	last_mission_stats = {}
	pending_hospital_recovery = false
	hospital_recovery_lost = 0
	chapter_state = {}
	mission = false
	mission_complete = false
	encounter_path = ""
	cleared_encounters.clear()
	unlocked_challenges.clear()
	current_open_district = 7
	station_arrival_weather = ""
	if enter_scene:
		save_chapter_checkpoint({"scene": "city", "flags": {"day": 1}}, "prologue_entry", "第七学区 · 首日")
		open_district(7)

func _legacy_scene_to_district(scene_name: String) -> int:
	match scene_name:
		"depot":
			return 11
		"market":
			return 15
		_:
			return 7

func continue_from_save(path: String = "") -> bool:
	if not is_instance_valid(save_manager):
		return false
	var loaded: Dictionary = save_manager.load_from(path)
	if loaded.is_empty():
		return false
	pending_load_save = loaded.duplicate(true)
	var enc_cp: Dictionary = loaded.get("encounter_checkpoint", {})
	cleared_encounters = SaveManager._to_string_array(enc_cp.get("cleared_encounters", []))
	unlocked_challenges = SaveManager._to_string_array(loaded.get("unlocked_challenges", []))
	_apply_saved_exploration(loaded)
	_restore_chapter_state(loaded)
	pending_story_battle = ""
	mission = false
	mission_complete = false
	encounter_path = ""
	pending_warehouse_zone = ""
	var cp_id := str(enc_cp.get("encounter_id", ""))
	var cp_path := str(enc_cp.get("encounter_path", ""))
	# 旧仓库战斗存档保留剧情和已完成区段，回到入口再进入新的剧情战。
	if bool(enc_cp.get("active", false)) and (cp_id.begins_with("warehouse_") or cp_path.contains("warehouse_")):
		pending_open_world_pos = WAREHOUSE_BATTLE_RETURN
		open_district(11)
	else:
		var raw_pos: Variant = loaded.get("open_world_pos", [])
		if raw_pos is Array and raw_pos.size() >= 3:
			pending_open_world_pos = Vector3(float(raw_pos[0]), float(raw_pos[1]), float(raw_pos[2]))
		else:
			pending_open_world_pos = Vector3.INF
		var target_district := int(loaded.get("open_world_district", 0))
		if target_district <= 0:
			target_district = _legacy_scene_to_district(str(loaded.get("scene", "city")))
		open_district(target_district)
	return true

func _restore_chapter_state(loaded: Dictionary) -> void:
	chapter_state = {
		"scene": str(loaded.get("scene", "city")),
		"location": loaded.get("location", [430.0, 394.0]).duplicate(),
		"flags": loaded.get("flags", {}).duplicate(true),
		"checkpoint_id": str(loaded.get("checkpoint_id", "")),
		"checkpoint_label": str(loaded.get("checkpoint_label", "")),
	}

func _build_save_payload(checkpoint_id: String, checkpoint_label: String, enc_active: bool, enc_path: String = "", enc_id: String = "") -> Dictionary:
	var scene_name := str(chapter_state.get("scene", "city"))
	if scene_name.is_empty() or scene_name == "railcar":
		scene_name = "city"
	var loc_raw: Variant = chapter_state.get("location", [430.0, 394.0])
	var loc := [430.0, 394.0]
	if loc_raw is Array and loc_raw.size() >= 2:
		loc = [float(loc_raw[0]), float(loc_raw[1])]
	var raw_flags: Variant = chapter_state.get("flags", {})
	var flags_dict: Dictionary = raw_flags.duplicate(true) if raw_flags is Dictionary else {}
	return save_manager.build_save_data({
		"checkpoint_id": checkpoint_id,
		"checkpoint_label": checkpoint_label,
		"scene": scene_name,
		"location": loc,
		"flags": flags_dict,
		"encounter_checkpoint": {
			"active": enc_active,
			"encounter_path": enc_path if enc_active else "",
			"encounter_id": enc_id if enc_active else "",
			"cleared_encounters": cleared_encounters.duplicate(),
		},
		"unlocked_challenges": unlocked_challenges.duplicate(),
		"unlocked_anchors": unlocked_anchors.duplicate(),
		"collected_world_nodes": collected_world_nodes.duplicate(),
		"completed_trials": completed_trials.duplicate(true),
		"exploration_points": exploration_points,
		"open_world_time_slot": open_world_time_slot,
		"city_life": _city_life_snapshot(),
		"city_case": city_case_progress,
		"apartment_case_progress": apartment_case_progress,
		"sample_case": sample_case_progress,
		"appointments": appointments,
		"district_weather": district_weather.duplicate(),
		"rpg": _rpg_snapshot(),
		"dual_identity_memory": dual_identity_memory.snapshot(),
		"terminal_threads": terminal_threads.snapshot(),
	})

func save_chapter_checkpoint(snapshot: Dictionary, checkpoint_id: String, checkpoint_label: String, path: String = "") -> Error:
	chapter_state = snapshot.duplicate(true)
	var flags: Dictionary = snapshot.get("flags", {})
	_update_city_clock_for_chapter(flags)
	_story_day = maxi(1, int(flags.get("day", 1)))
	if _quest_story == null:
		_quest_story = StoryRuntime.new()
	_quest_story.import_flags(flags)
	_publish_bond_gains(bonds.reward_completed(_quest_story.get_quest_board_entries(), _story_day))
	if not is_instance_valid(save_manager):
		return ERR_UNAVAILABLE
	var payload := _build_save_payload(checkpoint_id, checkpoint_label, false)
	return save_manager.auto_save(payload, path)

func record_encounter_checkpoint(enc_path: String, encounter_id: String, auto_save_now: bool = true) -> void:
	if not encounter_id.is_empty() and not unlocked_challenges.has(encounter_id):
		unlocked_challenges.append(encounter_id)
	if auto_save_now and is_instance_valid(save_manager):
		var payload := _build_save_payload(
			"encounter_" + encounter_id,
			"遭遇战入口 · " + encounter_id,
			true,
			enc_path,
			encounter_id
		)
		save_manager.auto_save(payload)

func mark_encounter_cleared(encounter_id: String, auto_save_now: bool = true) -> void:
	if not encounter_id.is_empty():
		if not cleared_encounters.has(encounter_id):
			cleared_encounters.append(encounter_id)
		if not unlocked_challenges.has(encounter_id):
			unlocked_challenges.append(encounter_id)
	if auto_save_now and is_instance_valid(save_manager):
		var payload := _build_save_payload(
			"encounter_cleared_" + encounter_id,
			"遭遇战已清空 · " + encounter_id,
			false
		)
		save_manager.auto_save(payload)

func open_training_challenge(path: String, rules: Dictionary = {}) -> void:
	mission = false
	mission_complete = false
	active_challenge_rules = rules.duplicate(true)
	encounter_path = path
	change(ACT)

func record_challenge_result(challenge_id: String, rank: String, elapsed_sec: float, hits_taken: int) -> void:
	if challenge_id.is_empty():
		return
	var rank_order := {"S": 3, "A": 2, "B": 1}
	var prev: Dictionary = challenge_records.get(challenge_id, {})
	var prev_score := int(rank_order.get(str(prev.get("rank", "")), 0))
	var new_score := int(rank_order.get(rank, 0))
	if prev.is_empty() or new_score > prev_score or (new_score == prev_score and elapsed_sec < float(prev.get("best_sec", 9999.0))):
		challenge_records[challenge_id] = {
			"rank": rank,
			"best_sec": snappedf(elapsed_sec, 0.1),
			"hits": hits_taken,
		}

func open_encounter(path: String) -> void:
	encounter_path = path
	var def := load(path)
	if def != null and "is_mission" in def:
		mission = bool(def.get("is_mission"))
		if mission:
			mission_complete = false
	else:
		mission = false
	change(ACT)

func get_encounter_path() -> String:
	if not encounter_path.is_empty():
		return encounter_path
	return MISSION_ENCOUNTER if mission else TRAINING_ENCOUNTER

func return_from_act(completed: bool) -> void:
	encounter_path = ""
	if mission:
		mission_complete = completed
		mission = false
		open_district(11)
	else:
		change(SHELL)

func unlock_anchor(anchor_id: String) -> void:
	if not anchor_id.is_empty() and not unlocked_anchors.has(anchor_id):
		unlocked_anchors.append(anchor_id)

func is_anchor_unlocked(anchor_id: String) -> bool:
	return unlocked_anchors.has(anchor_id)

func is_world_node_collected(node_id: String) -> bool:
	return collected_world_nodes.has(node_id)

func _apply_saved_exploration(payload: Dictionary) -> void:
	unlocked_anchors.assign(START_ANCHORS)
	for aid in SaveManager._to_string_array(payload.get("unlocked_anchors", [])):
		unlock_anchor(aid)
	collected_world_nodes = SaveManager._to_string_array(payload.get("collected_world_nodes", []))
	var saved_trials: Variant = payload.get("completed_trials", {})
	completed_trials = saved_trials.duplicate(true) if saved_trials is Dictionary else {}
	exploration_points = SaveManager.sanitize_exploration_points(payload.get("exploration_points", 0))
	open_world_time_slot = str(payload.get("open_world_time_slot", ""))
	district_weather = WorldRegistry.sanitize_weather_selection(payload.get("district_weather", {}))
	var flags: Dictionary = payload.get("flags", {})
	_story_day = maxi(1, int(flags.get("day", 1)))
	var life: Dictionary = CityLife.sanitize(payload, flags, open_world_time_slot)
	city_calendar.restore(life["clock"])
	city_completed = life["completed"]
	street_records = life["street_records"]
	street_commission = life["street_commission"]
	contact_revisits = life["contact_revisits"]
	recent_city_events = life["recent_city_events"]
	city_receipts = life["receipts"]
	journal_archive = life["journal_archive"]
	city_case_progress = CityCase.sanitize(payload.get("city_case"))
	apartment_case_progress = CityCase.sanitize(payload.get("apartment_case_progress"))
	sample_case_progress = SampleCase.sanitize(payload.get("sample_case"))
	appointments = Appointments.sanitize(payload.get("appointments"))
	sample_encounter_active = false
	warehouse_rehearsal = false
	cafe_daily_rest_day = life["cafe_rest_day"]
	if city_life_unlocked() or open_world_time_slot.is_empty():
		open_world_time_slot = city_calendar.time_slot()
	var rpg: Dictionary = payload.get("rpg", {})
	trade.restore(rpg.get("trade"))
	housing.restore(rpg.get("housing"))
	bonds.restore(rpg.get("bonds"))
	dual_identity_memory.restore(payload.get("dual_identity_memory"))
	terminal_threads.restore(payload.get("terminal_threads"))
	terminal_threads.day_record(city_calendar.day_offset)

func _rpg_snapshot() -> Dictionary:
	return {"trade": trade.snapshot(), "bonds": bonds.snapshot(), "housing": housing.snapshot()}

func purchase_home(id: String) -> Error:
	var previous: Dictionary = housing.snapshot()
	var result := housing.purchase(id)
	if result == OK:
		result = _save_exploration(true)
		if result == OK:
			housing_updated.emit()
		else:
			housing.restore(previous)
	return result

func transfer_housing_cash(amount: int, to_bank: bool) -> Error:
	return _notify_housing_transfer(housing.transfer_cash(trade, amount, to_bank))

func transfer_housing_item(id: String, item_id: String, amount: int, into_home: bool) -> Error:
	return _notify_housing_transfer(housing.transfer_item(trade, id, item_id, amount, into_home))

func _notify_housing_transfer(result: Error) -> Error:
	if result == OK:
		_save_exploration()
		housing_updated.emit()
		trade_updated.emit()
	return result

func public_story_day() -> int:
	return _story_day

func city_life_unlocked() -> bool:
	return _story_day >= 2

func prologue_lesson_done() -> bool:
	return bool(chapter_state.get("flags", {}).get("lesson_done", false))

func complete_prologue_lesson(answer: int) -> Dictionary:
	var lesson: Dictionary = CityLife.catalog()["prologue"]
	if current_open_district != 7 or city_life_unlocked() or prologue_lesson_done():
		return {"ok": false, "message": "这份首日复测记录已经归档。"}
	if answer != int(lesson["answer"]):
		return {"ok": false, "message": lesson["wrong"]}
	var flags: Dictionary = chapter_state.get("flags", {}).duplicate(true)
	flags["lesson_done"] = true
	var snapshot: Dictionary = chapter_state.merged({"scene": "city", "flags": flags}, true)
	save_chapter_checkpoint(snapshot, "city_lever", "外围实验栋 · 首日复测完成")
	return {"ok": true, "reply": lesson["reply"]}

func complete_warehouse_prologue() -> bool:
	if city_life_unlocked() or not prologue_lesson_done():
		return false
	var flags: Dictionary = chapter_state.get("flags", {}).duplicate(true)
	flags.merge({"day": 2, "chapter_date": "09-18", "time_slot": "afternoon"}, true)
	var snapshot: Dictionary = chapter_state.merged({"scene": "depot", "flags": flags}, true)
	save_chapter_checkpoint(snapshot, "city_prologue_complete", "物流港 · 首日交接完成")
	return true

func _update_city_clock_for_chapter(flags: Dictionary) -> void:
	if not city_life_unlocked() and int(flags.get("day", 1)) >= 2:
		city_calendar.restore(null, flags, "day")
		open_world_time_slot = city_calendar.time_slot()

func _city_life_snapshot() -> Dictionary:
	return {"clock": city_calendar.snapshot(), "completed": city_completed.duplicate(),
		"cafe_rest_day": cafe_daily_rest_day, "receipts": city_receipts.duplicate(), "journal_archive": journal_archive,
		"street_records": street_records.duplicate(true), "street_commission": StreetCommissions.sanitize(street_commission, city_calendar.day_offset),
		"recent_city_events": recent_city_events.duplicate(), "contact_revisits": contact_revisits.duplicate(true)}

func tick_city_clock(delta: float) -> bool:
	if not city_life_unlocked():
		return false
	if not city_calendar.tick(delta):
		return false
	open_world_time_slot = city_calendar.time_slot()
	_save_exploration()
	return true

func advance_city_time(minutes: int, save_now: bool = true) -> void:
	if not city_life_unlocked() or minutes <= 0:
		return
	city_calendar.wait_minutes(mini(minutes, CityLife.MAX_WAIT_MINUTES))
	open_world_time_slot = city_calendar.time_slot()
	if save_now:
		_save_exploration()

func wait_at_public_rest(minutes: int) -> Dictionary:
	if not city_life_unlocked() or minutes <= 0 or minutes > CityLife.MAX_WAIT_MINUTES:
		return {"ok": false, "message": "这个时间暂时不可选。"}
	var before := city_calendar.snapshot()
	var slot_before := open_world_time_slot
	advance_city_time(minutes, false)
	if city_calendar.snapshot() == before:
		return {"ok": false, "message": "今天已经到达可等候的时间上限。"}
	if _save_exploration(true) != OK:
		city_calendar.restore(before)
		open_world_time_slot = slot_before
		return {"ok": false, "message": "存档写入失败，可以再试一次。"}
	return {"ok": true, "reply": "小憩结束。现在是 %s。" % city_calendar.label()}

func choose_city_time_slot(slot: String) -> void:
	if not CityCalendar.SLOT_MINUTES.has(slot):
		return
	if city_life_unlocked():
		advance_city_time(city_calendar.slot_delay(slot))
	else:
		# 首日仍可用原学区时段预览，日期和日程锁保持首日。
		city_calendar.preview_slot(slot)
		open_world_time_slot = slot

func city_case_status() -> Dictionary:
	if not city_life_unlocked():
		return {}
	return CityCase.status(city_case_catalog, city_case_progress, _story_day, city_calendar.day_offset, city_calendar.minute)

func submit_city_case_step(expected_step: String, index: int) -> Dictionary:
	var status := city_case_status()
	if status.is_empty() or status["id"] != expected_step or not status["ready"] \
			or status["district"] != current_open_district:
		return {"ok": false, "message": "请按地图上的当前目标办理"}
	return _commit_case_step(status, index, city_case_catalog, city_case_progress, false)

func apartment_case_status() -> Dictionary:
	if not city_life_unlocked():
		return {}
	return CityCase.status(apartment_case_catalog, apartment_case_progress,
		_story_day, city_calendar.day_offset, city_calendar.minute)

func submit_apartment_case_step(expected_step: String, marker: StringName, index: int) -> Dictionary:
	var status := apartment_case_status()
	var scene: Node = get_tree().current_scene
	if status.is_empty() or not status["ready"] or status["id"] != expected_step \
			or status["district"] != 7 or current_open_district != 7 \
			or scene == null or scene.scene_file_path != STATION_RESIDENCE \
			or StringName(status["step"].get("marker", "")) != marker \
			or not scene.is_at_apartment_point(marker):
		return {"ok": false, "message": "请到二日庭的当前交接点办理"}
	return _commit_case_step(status, index, apartment_case_catalog, apartment_case_progress, true)

func wait_for_apartment_neighbor(expected_step: String) -> Dictionary:
	var status := apartment_case_status()
	var scene: Node = get_tree().current_scene
	if status.is_empty() or status["id"] != expected_step or status["ready"] \
			or status["district"] != 7 or current_open_district != 7 \
			or StringName(status["step"].get("marker", "")) != &"neighbor_evening" \
			or not status["step"].has("availability") \
			or scene == null or scene.scene_file_path != STATION_RESIDENCE \
			or not scene.is_at_apartment_point(&"desk"):
		return {"ok": false, "message": "现在可以照常安排其他事务"}
	var clock_before: Dictionary = city_calendar.snapshot()
	var slot_before := open_world_time_slot
	var delay: int = (int(status["next_day"]) - city_calendar.day_offset) * CityCalendar.MINUTES_PER_DAY \
		+ int(status["next_minute"]) - city_calendar.minute
	if delay <= 0 or delay > CityLife.MAX_WAIT_MINUTES:
		return {"ok": false, "message": "请查看工作台上的下一次交接时间"}
	advance_city_time(delay, false)
	if _save_exploration(true) != OK:
		city_calendar.restore(clock_before)
		open_world_time_slot = slot_before
		return {"ok": false, "message": "存档写入失败，请重试等候"}
	return {"ok": true, "reply": "等到了 %s，可以去找小野核对领取凭据。" % city_calendar.label()}


func _set_case_progress(progress: Dictionary, apartment: bool) -> void:
	if apartment:
		apartment_case_progress = progress
	else:
		city_case_progress = progress

func _commit_case_step(status: Dictionary, index: int, catalog: Dictionary, previous: Dictionary, apartment: bool) -> Dictionary:
	var step_id: String = status["id"]
	var options: Array = status["step"]["choices"]
	var completed: Dictionary = previous.get("choices", {}).duplicate() if previous.get("id") == catalog["id"] else {}
	if index < 0 or index >= options.size() or completed.has(step_id):
		return {"ok": false, "message": "这项选择已失效"}
	var option: Dictionary = options[index]
	var clock_before: Dictionary = city_calendar.snapshot()
	var slot_before := open_world_time_slot
	var cash_before: int = trade.credits
	var contact: String = option.get("bond_id", "")
	var bond_delta: int = int(option.get("bond", 0))
	var bond_before: Dictionary = bonds.snapshot() if not contact.is_empty() and bond_delta != 0 else {}
	var favor: int = 0
	if not bond_before.is_empty():
		favor = bonds.add_delta(contact, bond_delta)
		if favor != 0:
			bonds.log_event(contact, _story_day, favor, status["title"])

	var cash: int = int(option.get("credits", 0))
	trade.credits = clampi(cash_before + cash, 0, Trade.MAX_CREDITS)
	var minutes: int = maxi(0, int(option["minutes"]))
	if minutes > 0:
		city_calendar.wait_minutes(minutes)
		open_world_time_slot = city_calendar.time_slot()
	completed[step_id] = index
	var next_day := bool(option.get("next_day", false))
	# 先扣除用时，再按实际结算日期安排次日回访。当前步骤和收益共用一次存档。
	_set_case_progress({"id": catalog["id"], "step": option["next"], "choices": completed,
		"available_day": mini(CityCalendar.MAX_DAY, city_calendar.day_offset + int(next_day))}, apartment)
	if _save_exploration(true) != OK:
		_set_case_progress(previous, apartment)
		city_calendar.restore(clock_before)
		open_world_time_slot = slot_before
		trade.credits = cash_before
		if not bond_before.is_empty():
			bonds.restore(bond_before)
		return {"ok": false, "message": "存档写入失败，请重试当前选项"}

	if trade.credits != cash_before:
		trade_updated.emit()
	var receipt := PackedStringArray()
	if minutes > 0:
		receipt.append("%d 分钟" % minutes)
	if trade.credits != cash_before:
		receipt.append("现金 %+d" % (trade.credits - cash_before))
	if favor != 0:
		receipt.append("好感 %+d" % favor)
	var reply: String = option["reply"]
	if not receipt.is_empty():
		reply += "\n" + " · ".join(receipt)
	return {"ok": true, "reply": reply}



func appointment_phase(id: String) -> String:
	if not city_life_unlocked():
		return ""
	return Appointments.phase(appointments, id, city_calendar.day_offset, city_calendar.minute)

func can_book_appointment(id: String) -> bool:
	return city_life_unlocked() and Appointments.can_book(appointments, id, bonds.level(id))

func appointment_options(id: String) -> Array[Dictionary]:
	if not can_book_appointment(id):
		return []
	return Appointments.choices(appointments, id, city_calendar.day_offset, city_calendar.minute)

func schedule_appointment(id: String, day: int, minute: int) -> Dictionary:
	for slot: Dictionary in appointment_options(id):
		if slot["day"] == day and slot["minute"] == minute:
			var previous := appointments
			appointments = Appointments.sanitize(appointments)
			appointments["bookings"][id] = {"day": day, "minute": minute}
			if _save_exploration(true) != OK:
				appointments = previous
				return {"ok": false, "message": "存档写入失败，请重试。"}
			return {"ok": true, "reply": "约好了 · %s。出发前可在地图查看地点。" % slot["label"]}
	return {"ok": false, "message": "这个时间已变动，请重新选择。"}

func complete_appointment(index: int, id: String) -> Dictionary:
	if appointment_phase(id) != "due":
		return {"ok": false, "message": "此刻不在约定时段，可以在地图改期。"}
	var spec := Appointments.contact(id)
	var venue: Node = get_tree().current_scene
	var expected: String = CAFE_INTERIOR if spec["scene"] == "cafe" else WorldRegistry.get_district(int(spec["district"]))["scene"]
	if venue == null or venue.scene_file_path != expected or current_open_district != int(spec["district"]) \
			or venue.puppet.global_position.distance_squared_to(Appointments.position(spec)) > pow(Appointments.REACH_METERS, 2.0):
		return {"ok": false, "message": "请到约定地点见面。"}
	var options: Array = spec["options"]
	if index < 0 or index >= options.size():
		return {"ok": false, "message": "请从当前的交流话题中选择。"}
	var previous := appointments
	var bond_before: Dictionary = bonds.snapshot()
	var option: Dictionary = options[index]
	appointments = Appointments.sanitize(appointments)
	appointments["bookings"].erase(id)
	appointments["memories"][id] = {"day": city_calendar.day_offset, "option": index}
	var favor := bonds.add_points(id, int(option["bond"]))
	bonds.log_event(id, _story_day, favor, option["memory"])
	# 同一份存档提交赴约状态、回忆与羁绊，失败时全部回滚。
	if _save_exploration(true) != OK:
		appointments = previous
		bonds.restore(bond_before)
		return {"ok": false, "message": "存档写入失败，请重试。"}
	if favor > 0:
		bond_feedback.emit("%s · 好感 +%d" % [spec["name"], favor])
	return {"ok": true, "reply": option["reply"]}

func sample_case_targets() -> Array:
	if not city_life_unlocked():
		return []
	return SampleCase.targets(sample_case_progress, city_calendar.day_offset, city_calendar.minute)

func sample_neighbor_phase() -> String:
	if not city_life_unlocked() or current_open_district != 7:
		return ""
	return SampleCase.neighbor_phase(sample_case_progress, city_calendar.day_offset)

func submit_sample_step(id: String, index: int = 0) -> Dictionary:
	var next := sample_case_progress.duplicate(true)
	var data := SampleCase.catalog()
	var reply := ""
	if id in ["hint", "neighbor"]:
		var scene := get_tree().current_scene
		if sample_neighbor_phase() != id or index != 0 or scene == null \
				or scene.scene_file_path != STATION_RESIDENCE or not scene.is_at_apartment_point(&"neighbor_day"):
			return {"ok": false, "message": "请在公寓与藤原交谈。"}
		next[id] = true
		var neighbor: Dictionary = data["neighbor"]
		reply = neighbor["accept_reply"] if id == "hint" else neighbor["reply"][next["result"]]
	else:
		var point := SampleCase.point(id)
		if not sample_case_targets().has(id) or int(point["district"]) != current_open_district \
				or index < 0 or index >= point["options"].size():
			return {"ok": false, "message": "请查看地图上的当前目标。"}
		if id == "lesson":
			next["lesson"] = true
			next["method"] = index
			reply = "%s\n%s" % [data["lesson_accounts"][index], data["lesson_replies"][index]]
			if bonds.level("shiramine_shiori") >= 2:
				reply += "\n" + str(data["optional_hint"])
		elif id in SampleCase.EVIDENCE:
			var evidence: Array = next.get("evidence", [])
			evidence.append(id)
			next["evidence"] = evidence
			reply = "已登记 %d / 2 份记录。%s" % [evidence.size(),
				"18:30 后可办理交接。" if evidence.size() == 2 else "再核对一处即可。"]
		elif id == "followup":
			next["followup"] = true
			reply = data["results"][next["result"]][1]
		elif id == "fallback":
			next["result"] = "late"
			reply = data["results"]["late"][0]
		else:
			var route: String = SampleCase.ROUTES[id]
			next["route"] = route
			if route != "c":
				next["result"] = route
				reply = data["results"][route][0]
	var result := _commit_sample_case(next, reply)
	if result["ok"] and id == "route_c":
		sample_encounter_active = true
		_start_story_battle("sample_handoff")
	return result

func finish_sample_encounter() -> Dictionary:
	if not sample_encounter_active or sample_case_progress.get("route") != "c" \
			or not str(sample_case_progress.get("result", "")).is_empty():
		return {"ok": false, "message": "这笔交接已处理。"}
	var next := sample_case_progress.duplicate(true)
	next["result"] = "c"
	return _commit_sample_case(next, SampleCase.catalog()["results"]["c"][0])

func leave_sample_encounter() -> void:
	sample_encounter_active = false
	pending_open_world_pos = SampleCase.point("route_c")["pos"] + Vector3(0, 0.05, 1.8)
	open_district(11)

func _commit_sample_case(next: Dictionary, reply: String) -> Dictionary:
	var previous := sample_case_progress
	var bond_before: Dictionary = {}
	if next.get("followup", false) and not previous.get("followup", false):
		bond_before = bonds.snapshot()
		var relationship := 2 if next.get("result") != "late" else 1
		var delta: int = bonds.add_points("shiramine_shiori", relationship)
		bonds.log_event("shiramine_shiori", _story_day, delta, SampleCase.catalog()["results"][next["result"]][2])
	sample_case_progress = SampleCase.sanitize(next)
	if _save_exploration(true) != OK:
		sample_case_progress = previous
		if not bond_before.is_empty():
			bonds.restore(bond_before)
		return {"ok": false, "message": "存档写入失败，请重新办理。"}
	return {"ok": true, "reply": reply}

func sample_public_summary(contact: String) -> String:
	var state := sample_case_progress
	var result := str(state.get("result", ""))
	if result.is_empty():
		return ""
	if (contact == "shiramine_shiori" and state.get("followup", false)) \
			or (contact == "aihara" and state.get("evidence", []).has("evidence_07") and result == "a"):
		return SampleCase.catalog()["results"][result][2]
	return ""

func archive_city_journal(index: int) -> Dictionary:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != STATION_RESIDENCE or not scene.is_at_apartment_point(&"desk"):
		return {"ok": false, "message": "请回到二日庭公寓的工作台。"}
	if not city_life_unlocked() or journal_archive >= 0 or CityJournal.archive_choice(index) < 0 \
			or CityJournal.completed_entries(self).size() < int(CityJournal.data()["threshold"]):
		return {"ok": false, "message": "手记目前无法归档。"}
	journal_archive = index
	if _save_exploration(true) != OK:
		journal_archive = -1
		return {"ok": false, "message": "存档写入失败，请重试。"}
	return {"ok": true, "reply": CityJournal.data()["closing"][index]["line"] + "\n试玩篇章已完成 · 可以继续自由生活。"}

func city_activity_status(id: String) -> Dictionary:
	if CityLife.activity(id).is_empty():
		return {"code": "unknown", "label": "该日程未登记"}
	if not city_life_unlocked():
		return {"code": "locked", "label": "首日交接结束后开放"}
	return CityLife.status(id, city_calendar, city_completed)

func city_activity_option_error(spec: Dictionary, option: Dictionary, weather_id: String = "clear") -> String:
	if not CityLife.fits(spec, city_calendar.minute, int(option["minutes"])):
		return "剩余时段不够完成这一项"
	if option.has("weather") and weather_id not in option["weather"]:
		return str(option.get("weather_unavailable", "当前天气暂停该项活动"))
	var required: String = str(option.get("consume", ""))
	if not required.is_empty() and trade.quantity(required) == 0:
		return "缺少 " + str(Trade.item(required)["name"])
	var grant: String = str(option.get("grant", ""))
	if not grant.is_empty() and trade.quantity(grant) >= Trade.MAX_STACK:
		return "该物品已达背包容量上限"
	return ""

func complete_city_activity(id: String, index: int, weather_id: String = "clear") -> Dictionary:
	var spec: Dictionary = CityLife.activity(id)
	if spec.is_empty() or int(spec["district"]) != current_open_district:
		return {"ok": false, "message": "请在日程所在学区办理。"}
	if spec.get("venue") == "home":
		var scene := get_tree().current_scene
		if scene == null or not scene.has_method("is_at_owned_home_service") \
				or not scene.is_at_owned_home_service(spec["property"], StringName(spec["marker"])):
			return {"ok": false, "message": "请到自家住宅的对应设施办理。"}
	var status: Dictionary = city_activity_status(id)
	if status["code"] != "available":
		return {"ok": false, "message": status["label"]}
	var options: Array = spec["options"]
	if index < 0 or index >= options.size():
		return {"ok": false, "message": "请选择当前可办事项。"}
	var option: Dictionary = options[index]
	var error: String = city_activity_option_error(spec, option, weather_id)
	if not error.is_empty():
		return {"ok": false, "message": error}
	if option.has("wrong"):
		return {"ok": false, "message": option["wrong"]}
	var clock_before: Dictionary = city_calendar.snapshot()
	var slot_before := open_world_time_slot
	var completed_before := city_completed.duplicate()
	var trade_before: Dictionary = trade.snapshot()
	var points_before := exploration_points
	var contact: String = str(spec.get("contact", ""))
	var bond_before: Dictionary = bonds.snapshot() if not contact.is_empty() else {}
	var required: String = str(option.get("consume", ""))
	var grant: String = str(option.get("grant", ""))
	if not required.is_empty():
		trade.remove_one(required)
	if not grant.is_empty():
		trade.gift_item(grant)
	var cash: int = mini(int(option["credits"]), Trade.MAX_CREDITS - trade.credits)
	var points: int = SaveManager.sanitize_exploration_points(exploration_points + int(option["points"])) - exploration_points
	trade.credits += cash
	exploration_points += points
	var favor: int = 0
	if not contact.is_empty():
		favor = bonds.add_points(contact, int(option.get("bond", 0)))
		if favor > 0:
			bonds.log_event(contact, _story_day, favor, str(spec["title"]))
	var minutes: int = int(option["minutes"])
	# 把消耗、收益和当日签收一起保存，跨区或读档都以同一笔记录为准。
	city_completed[id] = city_calendar.day_offset
	var receipt_id := str(option.get("receipt", ""))
	var already_recorded := city_receipts.has(receipt_id)
	if not receipt_id.is_empty():
		city_receipts[receipt_id] = true
	advance_city_time(minutes, false)
	if _save_exploration(true) != OK:
		city_calendar.restore(clock_before)
		open_world_time_slot = slot_before
		city_completed = completed_before
		if not already_recorded:
			city_receipts.erase(receipt_id)
		trade.restore(trade_before)
		exploration_points = points_before
		if not bond_before.is_empty():
			bonds.restore(bond_before)
		return {"ok": false, "message": "存档写入失败，请重试办理。"}
	trade_updated.emit()
	var receipt: Array[String] = ["%d 分钟" % minutes]
	if cash > 0:
		receipt.append("+¥%d" % cash)
	if points > 0:
		receipt.append("探索点 +%d" % points)
	if favor > 0:
		receipt.append("好感 +%d" % favor)
	if not grant.is_empty():
		receipt.append(str(Trade.item(grant)["name"]) + " ×1")
	return {"ok": true, "reply": "%s\n%s" % [option["reply"], " · ".join(receipt)]}

func exchange_goods(district_id: int, item_id: String, time_id: String, weather_id: String, buying: bool) -> Dictionary:
	var perk := bonds.district_trade_perk(district_id)
	var buy_mult := float(perk.get("buy_mult", 1.0))
	var sell_mult := float(perk.get("sell_mult", 1.0))
	var result := trade.buy(district_id, item_id, time_id, weather_id, buy_mult) if buying else trade.sell(district_id, item_id, time_id, weather_id, sell_mult)
	if result["ok"]:
		_save_exploration()
		trade_updated.emit()
	return result

func give_bond_gift(person_id: String, item_id: String) -> bool:
	var gain := bonds.gift_value(person_id, item_id)
	if gain <= 0 or not bonds.contact_available(person_id, _story_day) or not trade.remove_one(item_id):
		return false
	var actual := bonds.add_points(person_id, gain)
	var item_name := str(Trade.item(item_id).get("name", item_id))
	bonds.log_event(person_id, _story_day, actual, "收到礼物：%s" % item_name)
	var ripples := bonds.apply_relation_ripple(person_id, actual, _story_day, "赠礼")
	_save_exploration()
	var msg := "好感提升  ·  %s +%d" % [Bonds.person(person_id)["name"], actual]
	if not ripples.is_empty():
		var r_txt := PackedStringArray()
		for i in range(mini(2, ripples.size())):
			var r: Dictionary = ripples[i]
			r_txt.append("%s %+d" % [str(r["name"]), int(r["delta"])])
		msg += "  （波及 %s）" % "、".join(r_txt)
	bond_feedback.emit(msg)
	return true

func record_ai_bond_turn(person_id: String, user_text: String, reply: String, delta: int, reason: String) -> int:
	if not bonds.contact_available(person_id, _story_day) or user_text.strip_edges().is_empty() or reply.strip_edges().is_empty():
		return 0
	bonds.append_chat(person_id, "user", user_text)
	bonds.append_chat(person_id, "assistant", reply)
	if delta != 0:
		return adjust_bond_points(person_id, delta, reason)
	# 中性对话也需要落盘，让下一轮上下文与读档一致。
	_save_exploration()
	return 0

func adjust_bond_points(person_id: String, delta: int, reason: String = "", allow_ripple: bool = true) -> int:
	if Bonds.person(person_id).is_empty() or delta == 0:
		return 0
	var actual := bonds.add_delta(person_id, delta)
	var reason_txt := reason if not reason.is_empty() else ("好感上升" if actual > 0 else "产生摩擦")
	if actual != 0:
		bonds.log_event(person_id, _story_day, actual, reason_txt)
	var ripples: Array[Dictionary] = []
	if allow_ripple and absi(actual) >= 5:
		ripples = bonds.apply_relation_ripple(person_id, actual, _story_day, reason_txt)
	_save_exploration()
	var cname := str(Bonds.person(person_id).get("name", person_id))
	if actual > 0:
		var suffix := (" · " + reason) if not reason.is_empty() else ""
		bond_feedback.emit("好感提升  ·  %s +%d%s" % [cname, actual, suffix])
	elif actual < 0:
		var suffix := (" · " + reason) if not reason.is_empty() else ""
		var extra := ("（牵动 %d 人）" % ripples.size()) if not ripples.is_empty() else ""
		bond_feedback.emit("好感下降  ·  %s %d%s%s" % [cname, actual, suffix, extra])
	return actual

func broker_peace(person_id: String, cost: int = 200) -> Dictionary:
	var profile := Bonds.person(person_id)
	if profile.is_empty():
		return {"ok": false, "message": "未找到该角色"}
	var cur := int(bonds.points.get(person_id, 0))
	if cur > -20:
		return {"ok": false, "message": "当前并非敌对状态"}
	if trade.credits < cost:
		return {"ok": false, "message": "学园币不足（需要 ¥%d 置办赔礼）" % cost}
	trade.credits -= cost
	var diff := (-10) - cur
	bonds.add_delta(person_id, diff)
	bonds.ambush_cooldowns.erase(person_id)
	bonds.log_event(person_id, _story_day, diff, "托人递交赔礼，双方达成停战和解")
	_save_exploration()
	trade_updated.emit()
	var cname := str(profile.get("name", person_id))
	bond_feedback.emit("关系缓和  ·  与%s停战和解（当前 -10）" % cname)
	return {"ok": true, "message": "已与%s达成停战和解" % cname}

func declare_estrangement(person_id: String) -> Dictionary:
	var profile := Bonds.person(person_id)
	if profile.is_empty():
		return {"ok": false, "message": "未找到该角色"}
	var actual := adjust_bond_points(person_id, -30, "当面决裂，断绝往来", true)
	var cname := str(profile.get("name", person_id))
	return {"ok": true, "delta": actual, "message": "已与%s公开决裂" % cname}

func apply_ambush_defeat_penalty(attacker_id: String) -> int:
	var lost := mini(trade.credits, maxi(50, int(round(float(trade.credits) * 0.15))))
	if trade.credits < 50:
		lost = trade.credits
	trade.credits = maxi(0, trade.credits - lost)
	if not attacker_id.is_empty():
		bonds.set_ambush_cooldown(attacker_id, 240.0)
	pending_hospital_recovery = true
	hospital_recovery_lost = lost
	_save_exploration()
	trade_updated.emit()
	return lost

func save_to_slot(slot: int, open_world_mode: bool = true, district_id: int = -1, player_pos: Vector3 = Vector3.INF, label_override: String = "") -> Error:
	if not is_instance_valid(save_manager):
		return ERR_UNAVAILABLE
	var target_district := district_id if district_id > 0 else current_open_district
	var label_text := label_override
	if label_text.is_empty():
		label_text = str(WorldRegistry.get_district(target_district).get("short", "开放学区"))
	var payload := _build_save_payload("manual_slot_%d" % slot, label_text, false)
	payload["open_world_mode"] = open_world_mode
	payload["open_world_district"] = target_district
	if player_pos.is_finite():
		payload["open_world_pos"] = [snappedf(player_pos.x, 0.01), snappedf(player_pos.y, 0.01), snappedf(player_pos.z, 0.01)]
	return save_manager.save_to(save_manager.slot_path(slot), payload)

func load_from_slot(slot: int) -> bool:
	if not is_instance_valid(save_manager):
		return false
	var path: String = save_manager.slot_path(slot)
	var loaded: Dictionary = save_manager.load_from(path)
	if loaded.is_empty():
		return false
	if bool(loaded.get("open_world_mode", false)):
		pending_load_save = loaded.duplicate(true)
		_restore_chapter_state(loaded)
		var encounter: Dictionary = loaded.get("encounter_checkpoint", {})
		cleared_encounters = SaveManager._to_string_array(encounter.get("cleared_encounters", []))
		unlocked_challenges = SaveManager._to_string_array(loaded.get("unlocked_challenges", []))
		_apply_saved_exploration(loaded)
		var raw_pos: Variant = loaded.get("open_world_pos", [])
		if raw_pos is Array and raw_pos.size() >= 3:
			pending_open_world_pos = Vector3(float(raw_pos[0]), float(raw_pos[1]), float(raw_pos[2]))
		else:
			pending_open_world_pos = Vector3.INF
		mission = false
		mission_complete = false
		open_district(int(loaded.get("open_world_district", 7)))
		return true
	pending_open_world_pos = Vector3.INF
	return continue_from_save(path)

func delete_slot(slot: int) -> Error:
	if not is_instance_valid(save_manager):
		return ERR_UNAVAILABLE
	return save_manager.delete_save(save_manager.slot_path(slot))

func buy_street_offer(offer: Dictionary) -> Dictionary:
	var result := trade.purchase(offer["item"], int(offer["price"]))
	if result["ok"]:
		_save_exploration()
		trade_updated.emit()
	return result

func pending_contact_revisits(character: String) -> Array[Dictionary]:
	return ContactTopics.pending_revisits(character, contact_revisits.get(character, {}), city_calendar.day_offset)

func queue_contact_revisit(character: String, id: String, branch: int) -> void:
	if not bonds.contact_available(character, _story_day) or branch not in [0, 1]:
		return
	var source := ContactTopics.revisit_source(character, id)
	if source.is_empty() or city_calendar.day_offset > int(source.get("through_day", city_calendar.day_offset)):
		return
	var records: Dictionary = contact_revisits.get(character, {})
	if not records.has(id):
		_store_contact_revisit(character, id, {"day": city_calendar.day_offset, "branch": branch, "seen": false})

func finish_contact_revisit(character: String, id: String) -> bool:
	var records: Dictionary = contact_revisits.get(character, {})
	var entry: Dictionary = records.get(id, {})
	if entry.is_empty() or entry["seen"] or city_calendar.day_offset <= int(entry["day"]):
		return false
	return _store_contact_revisit(character, id, entry.merged({"seen": true}, true))

func _store_contact_revisit(character: String, id: String, entry: Dictionary) -> bool:
	var previous: Dictionary = contact_revisits.get(character, {})
	var updated := previous.duplicate()
	updated[id] = entry
	contact_revisits[character] = updated
	if _save_exploration(true) == OK:
		return true
	if previous.is_empty():
		contact_revisits.erase(character)
	else:
		contact_revisits[character] = previous
	return false

func remember_city_event(title: String) -> void:
	var clean := CityEncounters.safe_text(title, 22)
	if clean.is_empty():
		return
	recent_city_events.erase(clean)
	recent_city_events.append(clean)
	if recent_city_events.size() > CityEncounters.RECENT_LIMIT:
		recent_city_events.pop_front()

func active_street_commission() -> Dictionary:
	var active: Dictionary = street_commission.get("active", {})
	if not active.is_empty() and city_calendar.day_offset < int(active["day"]) + int(StreetCommissions.data()["duration_days"]):
		return active
	return {}

func street_commission_available() -> bool:
	return city_life_unlocked() and active_street_commission().is_empty() \
		and (int(street_commission.get("last_done", -1)) != city_calendar.day_offset or _has_port_commission_slot())

func _has_port_commission_slot() -> bool:
	var today: Dictionary = terminal_threads.today
	return current_open_district == 11 and terminal_threads.operations.has("restore_clearance") \
		and (today.get("day", -1) != city_calendar.day_offset or "port_clearance_slot" not in today["events"])

func accept_street_commission(offer: Dictionary) -> Dictionary:
	if not street_commission_available():
		return {"ok": false, "message": "今天的委托已排满，可在学区导航查看当前进度。"}
	var previous := street_commission
	var candidate := offer.merged({"origin": current_open_district, "day": city_calendar.day_offset, "stage": 0}, true)
	var next := StreetCommissions.sanitize({"active": candidate, "last_done": previous.get("last_done", -1)}, city_calendar.day_offset)
	if next["active"].is_empty():
		return {"ok": false, "message": "这份委托资料不齐，请稍后再试。"}
	street_commission = next
	var terminal_before := terminal_threads.snapshot()
	if int(previous.get("last_done", -1)) == city_calendar.day_offset:
		terminal_threads.day_record(city_calendar.day_offset)["events"].append("port_clearance_slot")
	if _save_exploration(true) != OK:
		street_commission = previous
		terminal_threads.restore(terminal_before)
		return {"ok": false, "message": "暂未存下委托，可以再试一次。"}
	return {"ok": true}

func advance_street_commission(expected: Dictionary, player_pos: Vector3, verified: bool) -> Dictionary:
	var active := active_street_commission()
	var point := StreetCommissions.point(active)
	if active.is_empty() or active != expected or point["district"] != current_open_district \
			or not player_pos.is_finite() or player_pos.distance_squared_to(point["pos"]) > StreetCommissions.REACH_SQUARED:
		return {"ok": false, "message": "请到地图上标记的当前交接点。"}
	var before := street_commission.duplicate(true)
	var final_step: bool = active["stage"] == 1
	var cash_before: int = trade.credits
	var points_before := exploration_points
	var records_before := street_records.duplicate(true)
	var cash := 0
	var points := 0
	# 委托进度、报酬与回访记录作为同一笔存档提交，失败时一起恢复。
	if final_step:
		var reward: Dictionary = StreetCommissions.data()["reward"]
		cash = mini(int(reward["credits"]) + int(reward["verified_bonus"]) * int(active["verified"]), Trade.MAX_CREDITS - trade.credits)
		points = SaveManager.sanitize_exploration_points(exploration_points + int(reward["points"])) - exploration_points
		trade.credits += cash
		exploration_points += points
		street_commission = {"active": {}, "last_done": city_calendar.day_offset}
		if not street_outcome_today(current_open_district, "station_bag"):
			var key := CityEncounters.record_key(current_open_district, city_calendar.day_offset)
			var follow_up: String = active["follow_up"] if active["verified"] else active["plan"].get("quick_follow_up", active["follow_up"])
			street_records[key] = {"id": "street_commission", "line": follow_up}
			street_records = CityEncounters.sanitize_records(street_records, city_calendar.day_offset)
	else:
		active["stage"] = 1
		active["verified"] = verified
	if _save_exploration(true) != OK:
		street_commission = before
		trade.credits = cash_before
		exploration_points = points_before
		street_records = records_before
		return {"ok": false, "message": "暂未保存交接，请稍后再试。"}
	if final_step:
		trade_updated.emit()
		return {"ok": true, "reply": "交接完成 · 学园币 +¥%d · 探索点 +%d" % [cash, points]}
	var next := StreetCommissions.point(active)
	return {"ok": true, "reply": "已登记。下一站是 %02d 区的%s。" % [next["district"], next["place"]]}

func street_follow_up(district: int) -> String:
	var entry: Dictionary = street_records.get(CityEncounters.record_key(district, city_calendar.day_offset - 1), {})
	return str(entry.get("line", ""))

func street_outcome_today(district: int, event_id: String) -> bool:
	var entry: Dictionary = street_records.get(CityEncounters.record_key(district, city_calendar.day_offset), {})
	return entry.get("id") == event_id

func record_street_outcome(district: int, event_id: String, reply: String, reward: Dictionary) -> String:
	if not street_outcome_today(district, "station_bag"):
		var key := CityEncounters.record_key(district, city_calendar.day_offset)
		street_records[key] = {"id": event_id, "line": reply}
		street_records = CityEncounters.sanitize_records(street_records, city_calendar.day_offset)
	var changes := reward_street_event(reward)
	if changes.is_empty():
		_save_exploration()
	return changes

func reward_street_event(reward: Dictionary) -> String:
	var changes := PackedStringArray()
	var cash := mini(int(reward.get("credits", 0)), Trade.MAX_CREDITS - trade.credits)
	var item_id: String = reward.get("item", "")
	var person_id: String = reward.get("bond", "")
	var points := mini(int(reward.get("points", 0)), 999999 - exploration_points)
	if cash > 0:
		trade.credits += cash
		changes.append("学园币 +¥%d" % cash)
	if not item_id.is_empty() and trade.gift_item(item_id):
		changes.append(Trade.item(item_id)["name"] + " ×1")
	if bonds.contact_available(person_id, _story_day):
		var gain := bonds.add_points(person_id, int(reward.get("affection", 0)))
		if gain > 0:
			changes.append("%s好感 +%d" % [Bonds.person(person_id)["name"], gain])
	if points > 0:
		exploration_points += points
		changes.append("探索点 +%d" % points)
	if not changes.is_empty():
		_save_exploration()
		trade_updated.emit()
	return "  ·  ".join(changes)

func record_public_conversation(lines: Array, day: int) -> void:
	_record_conversation(lines, day, "public")

func record_classified_conversation(lines: Array, day: int) -> void:
	_record_conversation(lines, day, "classified")

func _record_conversation(lines: Array, day: int, expected_visibility: String) -> void:
	var gains := {}
	for line in lines:
		if not line is Dictionary or line.get("visibility", "public") != expected_visibility:
			continue
		var id := str(line.get("character_id", ""))
		var gained := bonds.record_talk(id, day)
		if gained > 0:
			gains[id] = gained
	if not gains.is_empty():
		_save_exploration()
		_publish_bond_gains(gains)

func _publish_bond_gains(gains: Dictionary) -> void:
	var people := PackedStringArray()
	for id in gains:
		if gains[id] > 0:
			people.append("%s +%d" % [Bonds.person(id)["name"], gains[id]])
	if not people.is_empty():
		bond_feedback.emit("好感提升  ·  " + "　".join(people))

func set_district_weather(district_id: int, weather_id: String) -> void:
	var key := str(district_id)
	if weather_id.is_empty():
		district_weather.erase(key)
	elif weather_id in WorldRegistry.WEATHER_IDS:
		district_weather[key] = weather_id
	else:
		return
	_save_exploration()

func award_exploration_points(amount: int) -> void:
	if amount > 0:
		exploration_points = SaveManager.sanitize_exploration_points(exploration_points + amount)
		_save_exploration()

func spend_exploration_points(amount: int) -> bool:
	if amount < 1 or amount > exploration_points:
		return false
	exploration_points -= amount
	_save_exploration()
	return true

func _save_exploration(atomic: bool = false) -> Error:
	var prior_terminal: Dictionary = {}
	if int(terminal_threads.today.get("day", city_calendar.day_offset)) < city_calendar.day_offset:
		prior_terminal = terminal_threads.snapshot()
	var new_day := tavern.rollover()
	if save_manager.should_skip_auto_save():
		if new_day:
			terminal_updated.emit()
		return OK
	var payload: Dictionary = save_manager.load_from()
	if payload.is_empty():
		payload = _build_save_payload("open_world_entry", "开放漫游 · 探索记录", false)
	payload["open_world_mode"] = true
	if int(payload.get("open_world_district", 0)) != current_open_district:
		payload.erase("open_world_pos")
	payload["open_world_district"] = current_open_district
	if city_life_unlocked():
		# 从手动档继续时，城市自动档随当前游玩进度走。
		payload["flags"] = chapter_state.get("flags", {}).duplicate(true)
		payload["encounter_checkpoint"] = {"active": false, "cleared_encounters": cleared_encounters.duplicate()}
		payload["unlocked_challenges"] = unlocked_challenges.duplicate()
	payload["unlocked_anchors"] = unlocked_anchors.duplicate()
	payload["collected_world_nodes"] = collected_world_nodes.duplicate()
	payload["completed_trials"] = completed_trials.duplicate(true)
	payload["open_world_time_slot"] = open_world_time_slot
	payload["city_life"] = _city_life_snapshot()
	payload["city_case"] = city_case_progress
	payload["apartment_case_progress"] = apartment_case_progress
	payload["sample_case"] = sample_case_progress
	payload["appointments"] = appointments
	payload["district_weather"] = district_weather.duplicate()
	payload["rpg"] = _rpg_snapshot()
	payload["dual_identity_memory"] = dual_identity_memory.snapshot()
	payload["terminal_threads"] = terminal_threads.snapshot()
	payload["exploration_points"] = exploration_points
	var result: Error = save_manager.auto_save(payload, "", atomic)
	if new_day:
		if result == OK:
			terminal_updated.emit()
		else:
			terminal_threads.restore(prior_terminal)
	return result

func open_district(district_id: int) -> void:
	var entry := WorldRegistry.get_district(district_id)
	if bool(entry.get("playable", false)):
		current_open_district = district_id
		change(str(entry["scene"]))
	else:
		current_open_district = 7
		change(DISTRICT)

func enter_station_residence(weather_id: String = "") -> void:
	if current_open_district == 7 and housing.owns(STATION_HOME):
		station_arrival_weather = weather_id if weather_id in WorldRegistry.WEATHER_IDS else str(district_weather.get("7", "clear"))
		change(STATION_RESIDENCE)

func exit_station_residence() -> void:
	pending_open_world_pos = HOME_ENTRANCE + Vector3(0.0, 0.05, 0.65)
	open_district(7)

func visit_home(home: Dictionary, return_pos: Vector3) -> void:
	var path := str(home.get("scene", ""))
	if not path.is_empty() and int(home.get("district", -1)) == current_open_district:
		home_return_pos = return_pos
		change(path)

func leave_home(district_id: int) -> void:
	pending_open_world_pos = home_return_pos
	home_return_pos = Vector3.INF
	open_district(district_id)

func enter_tokiwadai_lab(return_pos: Vector3, health: int) -> void:
	_tokiwadai_return_pos = return_pos
	_tokiwadai_health = health
	change(TOKIWADAI_LAB)

func exit_tokiwadai_lab(health: int) -> void:
	pending_open_world_pos = _tokiwadai_return_pos
	_tokiwadai_return_pos = Vector3.INF
	_tokiwadai_health = health
	open_district(7)

func take_tokiwadai_health() -> int:
	var health := _tokiwadai_health
	_tokiwadai_health = -1
	return health

func enter_cafe_interior(return_pos: Vector3 = Vector3(-9.1, 0.04, -2.85)) -> void:
	cafe_return_pos = return_pos
	current_open_district = 7
	change(CAFE_INTERIOR)

func exit_cafe_interior() -> void:
	pending_open_world_pos = cafe_return_pos
	open_district(7)

func cafe_takeout_price(item_id: String) -> int:
	var product := Trade.item(item_id)
	if product.is_empty():
		return 0
	var base := float(product.get("price", 0))
	if base <= 0.0:
		return 0
	var perk := bonds.district_trade_perk(7)
	var mult := float(perk.get("buy_mult", 1.0))
	return maxi(2, roundi(base * mult))

func buy_cafe_takeout(item_id: String) -> Dictionary:
	var price := cafe_takeout_price(item_id)
	var result := trade.purchase(item_id, price)
	if result["ok"]:
		_save_exploration()
		trade_updated.emit()
	return result

func order_cafe_dine_in(dish_name: String, price: int, grant_daily_point: bool = false) -> Dictionary:
	if price <= 0 or trade.credits < price:
		return {"ok": false, "message": "学园币不足"}
	trade.credits -= price
	var bonus_point := false
	var cafe_day: int = city_calendar.day_offset + 1
	if grant_daily_point and cafe_daily_rest_day != cafe_day:
		cafe_daily_rest_day = cafe_day
		exploration_points = SaveManager.sanitize_exploration_points(exploration_points + 1)
		bonus_point = true
	_save_exploration()
	trade_updated.emit()
	var msg := "已享用 %s（¥%d）· 体力恢复至饱满" % [dish_name, price]
	if bonus_point:
		msg += " · 每日小憩 +1 探索点"
	return {"ok": true, "cost": price, "bonus_point": bonus_point, "message": msg}

func change(path: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(path)

func toggle_fullscreen() -> void:
	var leaving := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if DisplayServer.get_name() == "headless" and is_instance_valid(display_settings):
		leaving = display_settings.fullscreen
	if is_instance_valid(display_settings):
		display_settings.set_fullscreen(not leaving)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if leaving else DisplayServer.WINDOW_MODE_FULLSCREEN)

func get_action_hint(action_name: String, mode: String = "", primary_only: bool = false) -> String:
	return input.get_action_hint(action_name, mode, primary_only)

func get_device_mode() -> String:
	return input.get_device_mode()
