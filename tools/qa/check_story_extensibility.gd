extends SceneTree

const StoryRuntime = preload("res://story_runtime.gd")
const StoryLint = preload("res://tools/qa/lint_story.gd")
const Chat := preload("res://world/ai_chat_client.gd")
const Saves := preload("res://save_manager.gd")

const TEMP_CAFE_FILE := "res://data/story/dialogues/__ext_test_cafe_event.json"

func _initialize() -> void:
	call_deferred("_run")

func _cleanup_temp() -> void:
	if FileAccess.file_exists(TEMP_CAFE_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_CAFE_FILE))

func _fail(msg: String) -> void:
	_cleanup_temp()
	printerr("STORY_EXTENSIBILITY_FAILED: " + msg)
	quit(1)

func _assert(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false

func _run() -> void:
	_cleanup_temp()

	var base_errors := StoryLint.lint_project()
	if not _assert(base_errors.is_empty(), "baseline story lint failed: " + str(base_errors)):
		return

	# 1. Drop a brand-new cafe JSON file without touching any .gd code.
	var temp_event := {
		"id": "__ext_test_cafe_event",
		"pool": "cafe",
		"visibility": "public",
		"chapter_date": "09-16",
		"priority": 999,
		"repeatable": false,
		"conditions": {},
		"effects": {
			"set": {
				"ext_test_cafe_flag": true
			}
		},
		"lines": [
			{
				"character_id": "saten_ruiko",
				"speaker": "佐天泪子",
				"location_id": "loc_d7_famires_julian",
				"visibility": "public",
				"text": "临时扩展测试：餐厅今天新出了秋季限定栗子芭菲。"
			}
		]
	}
	var file := FileAccess.open(TEMP_CAFE_FILE, FileAccess.WRITE)
	if not _assert(file != null, "unable to write temp cafe JSON"):
		return
	file.store_string(JSON.stringify(temp_event, "  "))
	file.close()

	# Verify lint passes with the valid dynamically added JSON.
	var ext_lint_errors := StoryLint.lint_project()
	if not _assert(ext_lint_errors.is_empty(), "lint rejected valid temp cafe event: " + str(ext_lint_errors)):
		return

	# Verify StoryRuntime discovers and triggers it on reload().
	if not _check_legacy_identity():
		return
	var runtime := StoryRuntime.new()
	if not _assert(runtime.dialogues_by_id.has("__ext_test_cafe_event"), "StoryRuntime did not auto-discover temp cafe JSON"):
		return
	var candidates := runtime.get_eligible_pool_dialogues("cafe")
	if not _assert(candidates.size() == 1 and str(candidates[0].get("id", "")) == "__ext_test_cafe_event", "temp cafe JSON did not enter cafe pool"):
		return
	var triggered := runtime.pick_and_trigger_pool("cafe")
	if not _assert(str(triggered.get("id", "")) == "__ext_test_cafe_event", "temp cafe event failed to trigger"):
		return
	if not _assert(bool(runtime.get_flag("ext_test_cafe_flag", false)) == true, "temp cafe event did not update custom flag"):
		return
	if not _assert(int(runtime.get_flag("cafe_seen", 0)) == 1, "temp cafe event did not increment cafe_seen"):
		return

	# Also verify HUD identity masking & T11 warehouse comm beats on StoryRuntime.
	for pub_scene in ["city", "school", "cafe", "market", "railcar"]:
		var pub_hud: Dictionary = runtime.get_hud_identity(pub_scene, false)
		if not _assert(str(pub_hud.get("title", "")) == "Lv.0 · 理科教师" and not str(pub_hud.get("title", "")).contains("HUNTER"), "public HUD leaked classified title in " + pub_scene):
			return
	var depot_idle: Dictionary = runtime.get_hud_identity("depot", false)
	if not _assert(not str(depot_idle.get("title", "")).contains("HUNTER"), "depot idle HUD leaked HUNTER"):
		return
	var depot_active: Dictionary = runtime.get_hud_identity("depot", true)
	if not _assert(str(depot_active.get("title", "")) == "萨姆", "depot classified HUD did not return the active armor identity"):
		return

	_cleanup_temp()
	runtime.reload()
	if not _assert(not runtime.dialogues_by_id.has("__ext_test_cafe_event"), "cleanup did not remove temp cafe event on reload"):
		return

	for beat_id in ["warehouse_a_entry", "warehouse_b_aisle", "warehouse_c_bridge", "warehouse_d_elite", "cafe_banter_festival", "cafe_banter_tokiwadai"]:
		if not _assert(runtime.dialogues_by_id.has(beat_id), "missing T11 dialogue entry: " + beat_id):
			return

	# 2. Verify lint_story catches public classified leaks, HUD leaks, knowledge breaches, and canon violations.
	var base_bundle := StoryLint.load_project_bundle()

	var leak_bundle := base_bundle.duplicate(true)
	leak_bundle["dialogues"].append({
		"id": "__bad_public_leak",
		"pool": "cafe",
		"visibility": "public",
		"chapter_date": "09-16",
		"lines": [{
			"character_id": "kuse_ritsu",
			"speaker": "流萤",
			"location_id": "loc_d7_famires_julian",
			"visibility": "public",
			"text": "其实我就是暗部 HUNTER，Lv.5 的测定报告在我这里。"
		}]
	})
	var leak_errs := StoryLint.lint_bundle(leak_bundle)
	if not _assert(not leak_errs.is_empty(), "lint failed to reject public classified term leak"):
		return

	var hud_leak_bundle := base_bundle.duplicate(true)
	hud_leak_bundle["script_hud"]["district.gd"] = ["H U N T E R"]
	var hud_errs := StoryLint.lint_bundle(hud_leak_bundle)
	if not _assert(not hud_errs.is_empty(), "lint failed to reject public HUD leak in district.gd"):
		return

	var know_bundle := base_bundle.duplicate(true)
	know_bundle["dialogues"].append({
		"id": "__bad_knowledge_breach",
		"pool": "depot_mission_scene",
		"visibility": "classified",
		"chapter_date": "09-16",
		"lines": [{
			"character_id": "saten_ruiko",
			"speaker": "佐天泪子",
			"location_id": "loc_d11_warehouse_zone",
			"visibility": "classified",
			"text": "理事长亚雷斯塔让暗部 HUNTER 来接应了。"
		}]
	})
	var know_errs := StoryLint.lint_bundle(know_bundle)
	if not _assert(know_errs.any(func(e: String) -> bool: return e.contains("knows_hunter=false")), "lint failed to reject knows_hunter=false knowledge breach"):
		return

	var canon_bundle := base_bundle.duplicate(true)
	canon_bundle["dialogues"].append({
		"id": "__bad_canon_accel_maika",
		"pool": "cafe",
		"visibility": "public",
		"chapter_date": "09-16",
		"lines": [
			{
				"character_id": "accelerator",
				"speaker": "一方通行",
				"location_id": "loc_d7_famires_julian",
				"visibility": "public",
				"text": "路过买咖啡。"
			},
			{
				"character_id": "tsuchimikado_maika",
				"speaker": "土御门舞夏",
				"location_id": "loc_d7_tokiwadai_school",
				"visibility": "public",
				"text": "作为常盘台二年级同学，舞夏同学也要交实验表。"
			}
		]
	})
	var canon_errs := StoryLint.lint_bundle(canon_bundle)
	if not _assert(canon_errs.size() >= 2, "lint failed to reject hospitalized Accelerator & Maika enrollment conflict"):
		return

	print("STORY_EXTENSIBILITY_OK: dynamic cafe JSON discovery, flag update, and lint rejection verified")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await process_frame
	quit(0)

func _check_legacy_identity() -> bool:
	var old_name: String = StoryLint.FORBIDDEN_LEGACY_PROTAGONIST_TERMS[0]
	var old_role: String = StoryLint.FORBIDDEN_LEGACY_PROTAGONIST_TERMS[7]
	var probe_path := "user://__qa_legacy_protagonist_%d.json" % OS.get_process_id()
	var probe := FileAccess.open(probe_path, FileAccess.WRITE)
	if not _assert(probe != null, "open isolated legacy lint fixture"):
		return false
	var escaped := ""
	for index in old_name.length():
		escaped += "\\u%04x" % old_name.unicode_at(index)
	probe.store_string('{"visibility":"classified","text":"%s"}' % escaped)
	probe.close()
	var errors: Array[String] = []
	StoryLint._lint_legacy_protagonist_file(probe_path, errors)
	DirAccess.remove_absolute(probe_path)
	if not _assert(errors.size() == 1 and errors[0].contains(old_name), "lint catches JSON-escaped legacy text even in classified entries"):
		return false
	var prompt := Chat._build_system_prompt("saten_ruiko", Chat.persona("saten_ruiko"), {})
	if not _assert(prompt.contains("流萤") and prompt.contains("常盘台中学正式理科教师") and prompt.contains("Lv.0")
			and StoryLint.find_classified_hits(prompt, StoryLint.FORBIDDEN_LEGACY_PROTAGONIST_TERMS).is_empty(),
			"AI builds the current teacher identity from source without local assets"):
		return false
	var save := Saves.new()
	var migrated: Dictionary = save.migrate_save({
		"version": 1, "scene": "city", "flags": {"day": 2}, "checkpoint_id": "kuse_ritsu",
		"checkpoint_label": old_name + " · " + old_role,
		"rpg": {"bonds": {"chat_history": {"saten_ruiko": [{"role": "assistant", "content": old_name + "，您来啦。"}]}}}
	})
	save.free()
	return _assert(migrated["checkpoint_id"] == "kuse_ritsu" and migrated["checkpoint_label"] == "流萤 · 理科教师"
		and migrated["rpg"]["bonds"]["chat_history"]["saten_ruiko"][0]["content"] == "流萤，您来啦。",
		"existing save keys and conversation history survive the identity migration")
