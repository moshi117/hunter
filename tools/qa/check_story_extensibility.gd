extends SceneTree

const StoryRuntime = preload("res://story_runtime.gd")
const StoryLint = preload("res://tools/qa/lint_story.gd")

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

	# Also verify game.gd can load, open cafe, trigger the new dialogue, and update flag.
	var err := change_scene_to_file("res://main.tscn")
	if not _assert(err == OK, "failed to load res://main.tscn"):
		return
	await scene_changed
	await process_frame
	var game := current_scene
	if not _assert(game != null and game.get("story") != null, "main.tscn game script failed to initialize"):
		return
	game.story.reload()
	for pub_scene in ["city", "school", "cafe", "market", "railcar"]:
		game.go_scene(pub_scene)
		if not _assert(game.hud_title_label.text == "Lv.0 · 外聘教师" and not game.hud_title_label.text.contains("HUNTER"), "public HUD leaked classified title in " + pub_scene):
			return
	game.go_scene("depot")
	if not _assert(not game.hud_title_label.text.contains("HUNTER"), "depot idle HUD leaked HUNTER before confirm"):
		return
	game.confirm_mission()
	if not _assert(game.hud_title_label.text == "HUNTER", "depot confirm_mission did not show HUNTER"):
		return
	game.close_overlay()
	if not _assert(not game.hud_title_label.text.contains("HUNTER"), "depot HUD did not restore after closing confirm"):
		return
	game.go_scene("cafe")
	game.open_cafe()
	if not _assert(game.key_dialogue, "game did not open dialogue for dynamically added cafe JSON"):
		return
	if not _assert(bool(game.story.get_flag("ext_test_cafe_flag", false)), "game.story did not set flag from temp cafe JSON"):
		return
	if not _assert(game.cafe_seen == 1, "game.cafe_seen did not increment from temp cafe JSON"):
		return
	while game.key_dialogue:
		game.next_dialogue()

	_cleanup_temp()
	game.story.reload()
	if not _assert(not game.story.dialogues_by_id.has("__ext_test_cafe_event"), "cleanup did not remove temp cafe event on reload"):
		return

	# Verify T11 warehouse comm beats and Chapter 1 summary UI
	for beat_id in ["warehouse_a_entry", "warehouse_b_aisle", "warehouse_c_bridge", "warehouse_d_elite", "cafe_banter_festival", "cafe_banter_tokiwadai"]:
		if not _assert(game.story.dialogues_by_id.has(beat_id), "missing T11 dialogue entry: " + beat_id):
			return
	game.day = 2
	game.lesson_done = true
	game.bridge_answer_done = true
	game.open_chapter_summary()
	if not _assert(game.summary_open and is_instance_valid(game.overlay), "Chapter 1 summary panel failed to open"):
		return
	game.close_overlay()
	if not _assert(not game.summary_open and not is_instance_valid(game.overlay), "Chapter 1 summary panel failed to close"):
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
			"speaker": "久世律",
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
