extends SceneTree

const SaveManager = preload("res://save_manager.gd")
const DisplaySettings = preload("res://display_settings.gd")
const Moves = preload("res://act/moves.gd")

const TEMP_SAVE_PATH := "user://__qa_save_slot.json"
const TEMP_V0_PATH := "user://__qa_save_v0.json"
const TEMP_BAD_PATH := "user://__qa_save_bad.json"
const TEMP_DISPLAY_PATH := "user://__qa_display_settings.json"

var session: Node
var sm: Node
var ds: Node

func _initialize() -> void:
	call_deferred("exercise")

func wait_frames(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func wait_until(predicate: Callable, description: String, seconds: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return expect(false, description)
		await process_frame
	return true

func _remove_user_file(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))

func cleanup() -> void:
	_remove_user_file(TEMP_SAVE_PATH)
	_remove_user_file(TEMP_V0_PATH)
	_remove_user_file(TEMP_BAD_PATH)
	_remove_user_file(TEMP_DISPLAY_PATH)
	_remove_user_file(DisplaySettings.SAVE_PATH)
	if is_instance_valid(sm):
		sm.reset_save_path()
	if is_instance_valid(ds):
		ds.apply_dict({})
		ds.runtime_applied = false
	if is_instance_valid(session):
		session.start_new_chapter(false)

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("SAVE_LOAD_CHECK_FAILED: " + detail)
		cleanup()
		quit(1)
	return ok

func _advance_dialogues(game: Node) -> void:
	while game.key_dialogue:
		game.next_dialogue()

func _option(game: Node, prefix: String) -> Button:
	if not is_instance_valid(game.overlay):
		return null
	for node in game.overlay.get_children():
		if node is Button and node.text.begins_with(prefix):
			return node
	return null

func _press_option(game: Node, prefix: String) -> bool:
	var btn := _option(game, prefix)
	if not expect(btn != null and not btn.disabled, "missing or disabled option: " + prefix):
		return false
	btn.pressed.emit()
	return true

func _test_migration_and_rejection() -> bool:
	if not expect(sm.should_skip_auto_save(SaveManager.DEFAULT_SAVE_PATH), "--script skips auto-save on default slot"):
		return false

	# 1. v0 -> v1 lossless migration (in-memory & from file)
	var v0_raw := {
		"scene": "cafe",
		"day": 1,
		"lesson": true,
		"paper": false,
		"cafe_seen": 1,
		"cafe_followed": false,
		"market_task": 0,
	}
	var migrated: Dictionary = sm.migrate_save(v0_raw)
	if not expect(not migrated.is_empty(), "v0 save migrates cleanly"):
		return false
	if not expect(int(migrated.get("version", -1)) == 1 and str(migrated.get("scene", "")) == "cafe", "migrated v1 keeps version=1 and scene=cafe"):
		return false
	var mflags: Dictionary = migrated.get("flags", {})
	var rpg: Dictionary = migrated.get("rpg", {})
	var trade: Dictionary = rpg.get("trade", {})
	var bonds: Dictionary = rpg.get("bonds", {})
	if not expect(trade.get("credits", -1) == 1500 and trade.get("inventory") == {} and bonds.get("points") == {}, "legacy save receives the initial economy and empty bond state"):
		return false
	if not expect(
		int(mflags.get("day", 0)) == 1
		and bool(mflags.get("lesson_done", false)) == true
		and bool(mflags.get("bridge_answer_done", true)) == false
		and int(mflags.get("cafe_seen", 0)) == 1
		and bool(mflags.get("cafe_followed", true)) == false
		and int(mflags.get("market_task", -1)) == 0
		and str(mflags.get("chapter_date", "")) == "09-16",
		"migrated v1 preserves all v0 flags losslessly"
	):
		return false
	var menc: Dictionary = migrated.get("encounter_checkpoint", {})
	if not expect(bool(menc.get("active", true)) == false and menc.get("cleared_encounters", ["x"]).is_empty() and migrated.get("unlocked_challenges", ["x"]).is_empty(), "migrated v1 initializes encounter_checkpoint and unlocked_challenges"):
		return false

	var f_v0 := FileAccess.open(TEMP_V0_PATH, FileAccess.WRITE)
	if not expect(f_v0 != null, "can write temp v0 file"):
		return false
	f_v0.store_string(JSON.stringify({
		"scene": "school",
		"day": 2,
		"lesson": true,
		"paper": true,
		"cafe_seen": 2,
		"cafe_followed": true,
		"market_task": 2,
	}))
	f_v0.close()
	var loaded_v0: Dictionary = sm.load_from(TEMP_V0_PATH)
	if not expect(
		int(loaded_v0.get("version", 0)) == 1
		and str(loaded_v0.get("scene", "")) == "school"
		and int(loaded_v0.get("flags", {}).get("day", 0)) == 2
		and bool(loaded_v0.get("flags", {}).get("bridge_answer_done", false)) == true
		and bool(loaded_v0.get("flags", {}).get("cafe_followed", false)) == true
		and int(loaded_v0.get("flags", {}).get("market_task", 0)) == 2
		and str(loaded_v0.get("flags", {}).get("chapter_date", "")) == "09-18",
		"load_from migrates day 2 v0 JSON file"
	):
		return false

	# 2. Higher version and corrupted JSON rejection
	if not expect(sm.migrate_save({"version": 99, "scene": "city", "flags": {}}).is_empty(), "rejects version > SCHEMA_VERSION"):
		return false
	if not expect(sm.migrate_save({"version": 1, "scene": 123, "flags": "broken"}).is_empty(), "rejects corrupted field types"):
		return false
	if not expect(sm.migrate_save({"unknown": "data"}).is_empty(), "rejects non-save dictionary"):
		return false

	for bad_text in ["{corrupted json", "[1, 2, 3]", "{\"version\": 2, \"scene\": \"city\", \"flags\": {}}", "{\"version\": 1, \"scene\": \"\"}"]:
		var f_bad := FileAccess.open(TEMP_BAD_PATH, FileAccess.WRITE)
		f_bad.store_string(bad_text)
		f_bad.close()
		if not expect(sm.load_from(TEMP_BAD_PATH).is_empty() and not sm.has_valid_save(TEMP_BAD_PATH), "load_from safely rejects bad payload: " + bad_text):
			return false

	return true

func _test_resolution_settings() -> bool:
	for opt in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		if not expect(opt in DisplaySettings.RESOLUTION_OPTIONS, "RESOLUTION_OPTIONS includes %s" % str(opt)):
			return false

	ds.set_resolution(Vector2i(2560, 1440), true, TEMP_DISPLAY_PATH)
	if not expect(FileAccess.file_exists(TEMP_DISPLAY_PATH), "resolution saved to JSON"):
		return false
	ds.resolution = Vector2i(1280, 720)
	if not expect(ds.load_settings(TEMP_DISPLAY_PATH) and ds.resolution == Vector2i(2560, 1440), "load_settings restores saved 2560x1440 resolution"):
		return false

	ds.apply_dict({"resolution": [800, 600]})
	if not expect(ds.resolution == Vector2i(1280, 720), "invalid resolution sanitizes to 1280x720"):
		return false

	# Verify UI panel integration in shell
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await wait_frames(2)
	var shell := current_scene
	shell.settings_button.pressed.emit()
	await wait_frames(2)
	var panel: Control = shell.settings_panel
	if not expect(is_instance_valid(panel) and panel.resolution_buttons.has(Vector2i(1920, 1080)), "DisplaySettingsPanel exposes resolution_buttons"):
		return false
	var card := panel.resolution_buttons[Vector2i(1920, 1080)].get_parent() as Control
	if not expect(card.position.y + card.size.y <= 720.0, "DisplaySettingsPanel card fits within 720p height"):
		return false
	panel.resolution_buttons[Vector2i(1920, 1080)].pressed.emit()
	if not expect(ds.resolution == Vector2i(1920, 1080), "clicking 1920x1080 updates DisplaySettings.resolution"):
		return false
	panel.back_button.pressed.emit()
	await wait_frames(2)
	_remove_user_file(DisplaySettings.SAVE_PATH)
	ds.apply_dict({})
	return true

func _simulate_restart_and_continue() -> void:
	session.start_new_chapter(false)
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await wait_frames(2)
	var shell := current_scene
	if not expect(is_instance_valid(shell.continue_button) and shell.continue_button.text == "继续游戏", "shell exposes 继续游戏 when valid save exists"):
		return
	shell.continue_button.pressed.emit()
	await scene_changed
	await wait_frames(2)

func _capture_game_expectations(game: Node) -> Dictionary:
	var saved: Dictionary = sm.load_from(TEMP_SAVE_PATH)
	return {
		"scene": game.scene,
		"day": game.day,
		"goal_title": game.goal_title.text,
		"goal_body": game.goal_body.text,
		"cafe_seen": game.cafe_seen,
		"market_task": game.market_task,
		"location": Vector2(game.location),
		"encounter_checkpoint": saved.get("encounter_checkpoint", {}).duplicate(true),
		"cleared_encounters": session.cleared_encounters.duplicate(),
		"unlocked_challenges": session.unlocked_challenges.duplicate(),
	}

func _assert_game_matches(game: Node, expected: Dictionary, label: String, check_location: bool = true) -> bool:
	var saved: Dictionary = sm.load_from(TEMP_SAVE_PATH)
	var ok: bool = (
		game.scene == expected["scene"]
		and game.day == expected["day"]
		and game.goal_title.text == expected["goal_title"]
		and game.goal_body.text == expected["goal_body"]
		and game.cafe_seen == expected["cafe_seen"]
		and game.market_task == expected["market_task"]
		and saved.get("encounter_checkpoint", {}) == expected["encounter_checkpoint"]
		and session.cleared_encounters == expected["cleared_encounters"]
		and session.unlocked_challenges == expected["unlocked_challenges"]
	)
	if check_location:
		ok = ok and game.location.distance_to(expected["location"]) < 0.5
	return expect(ok, "roundtrip mismatch at %s (got scene=%s day=%d cafe=%d market=%d cleared=%s unlocked=%s)" % [
		label, str(game.scene), int(game.day), int(game.cafe_seen), int(game.market_task),
		str(session.cleared_encounters), str(session.unlocked_challenges)
	])

func _test_chapter_roundtrips() -> bool:
	sm.set_isolated_save_path(TEMP_SAVE_PATH)
	_remove_user_file(TEMP_SAVE_PATH)

	# Checkpoint 1: Day 1 City Street (with custom player location)
	session.start_new_chapter()
	await scene_changed
	await wait_frames(2)
	var game := current_scene
	if not expect(game.scene == "city" and sm.has_valid_save(TEMP_SAVE_PATH), "entering city auto-saves checkpoint 1"):
		return false
	game.location = Vector2(512.0, 412.0)
	game.save_checkpoint("cp1_city", "第七学区 · 街口")
	var exp1 := _capture_game_expectations(game)
	await _simulate_restart_and_continue()
	game = current_scene
	if not _assert_game_matches(game, exp1, "Checkpoint 1 (Day 1 City)"):
		return false

	# Checkpoint 2: Day 1 Lever Experiment Completed
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.scene == "school", "enter school"):
		return false
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "lever lesson dialogue"):
		return false
	_advance_dialogues(game)
	if not _press_option(game, "30 厘米"):
		return false
	_advance_dialogues(game)
	if not expect(game.lesson_done and game.world.lesson_answer == 30, "lever lesson updates lesson_done and world.lesson_answer"):
		return false
	var exp2 := _capture_game_expectations(game)
	await _simulate_restart_and_continue()
	game = current_scene
	if not _assert_game_matches(game, exp2, "Checkpoint 2 (Day 1 Lever Done)", false):
		return false
	if not expect(game.lesson_done and game.world.lesson_answer == 30, "Checkpoint 2 restores world.lesson_answer == 30"):
		return false

	# Checkpoint 3: Day 1 Cafe Event
	game.move_to_marker("exit")
	if not await wait_until(func() -> bool: return game.scene == "city", "leave school to city"):
		return false
	game.move_to_marker("cafe")
	if not await wait_until(func() -> bool: return game.scene == "cafe", "enter cafe"):
		return false
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "cafe event dialogue"):
		return false
	_advance_dialogues(game)
	if not expect(game.cafe_seen == 1, "cafe event increments cafe_seen"):
		return false
	var exp3 := _capture_game_expectations(game)
	await _simulate_restart_and_continue()
	game = current_scene
	if not _assert_game_matches(game, exp3, "Checkpoint 3 (Day 1 Cafe Event)", false):
		return false

	# Checkpoint 4: District 11 Encounter Entry Checkpoint
	game.move_to_marker("exit_cafe")
	if not await wait_until(func() -> bool: return game.scene == "city", "leave cafe to city"):
		return false
	game.move_to_marker("rail")
	if not await wait_until(func() -> bool: return is_instance_valid(_option(game, "乘车前往")), "rail map opens"):
		return false
	if not _press_option(game, "乘车前往"):
		return false
	if not await wait_until(func() -> bool: return game.scene == "depot", "arrive at district 11 depot"):
		return false
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return is_instance_valid(_option(game, "开始行动")), "mission confirm opens"):
		return false
	if not _press_option(game, "开始行动"):
		return false
	await scene_changed
	await wait_frames(2)
	var warehouse := current_scene
	if not expect(warehouse.get("encounter") != null and warehouse.encounter.id == "warehouse_a_yard" and session.mission, "mission launches seamless warehouse_a_yard"):
		return false
	var saved_enc: Dictionary = sm.load_from(TEMP_SAVE_PATH)
	var enc_cp: Dictionary = saved_enc.get("encounter_checkpoint", {})
	if not expect(
		bool(enc_cp.get("active", false)) == true
		and str(enc_cp.get("encounter_id", "")) == "warehouse_a_yard"
		and session.unlocked_challenges.has("warehouse_a_yard")
		and session.cleared_encounters.is_empty(),
		"warehouse entry writes active encounter_checkpoint and unlocks warehouse_a_yard challenge"
	):
		return false

	# Clear Zone A so checkpoint advances to Zone B, then verify restart restores directly at Zone B with Zone A cleared
	warehouse.override_control = true
	warehouse.trigger_zone(0)
	for enemy in warehouse.opponents:
		enemy.set_physics_process(false)
		enemy.position = warehouse.fighter.position + Vector3.RIGHT
	warehouse.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await wait_frames(2)
	if not expect(warehouse.cleared_zones[0] and session.cleared_encounters.has("warehouse_a_yard"), "clearing Zone A marks warehouse_a_yard cleared"):
		return false
	var saved_zone_b: Dictionary = sm.load_from(TEMP_SAVE_PATH)
	var cp_b: Dictionary = saved_zone_b.get("encounter_checkpoint", {})
	if not expect(bool(cp_b.get("active", false)) and str(cp_b.get("encounter_id", "")) == "warehouse_b_aisle", "clearing Zone A auto-saves Zone B checkpoint"):
		return false

	await _simulate_restart_and_continue()
	warehouse = current_scene
	if not expect(
		warehouse.get("encounter") != null
		and warehouse.encounter.id == "warehouse_b_aisle"
		and session.mission
		and warehouse.cleared_zones[0]
		and not warehouse.cleared_zones[1]
		and session.cleared_encounters.has("warehouse_a_yard")
		and session.unlocked_challenges.has("warehouse_b_aisle"),
		"Checkpoint 4 restores directly into Warehouse Zone B with Zone A preserved cleared"
	):
		return false

	# Clear Zones B, C, D and complete extraction to advance to Day 2 Paper Bridge Experiment
	warehouse.override_control = true
	for z_idx in [1, 2, 3]:
		warehouse.trigger_zone(z_idx)
		for enemy in warehouse.opponents:
			enemy.set_physics_process(false)
			enemy.position = warehouse.fighter.position + Vector3.RIGHT
		warehouse.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
		await wait_frames(2)
	if not expect(warehouse.phase == 1 and warehouse.active_count() == 0, "defeating all warehouse zones opens extraction"):
		return false
	warehouse.fighter.position = warehouse.exit_point
	warehouse.finish()
	if not expect(warehouse.outcome and session.cleared_encounters.has("warehouse_d_elite"), "finishing warehouse marks warehouse_d_elite cleared"):
		return false
	var post_clear_save: Dictionary = sm.load_from(TEMP_SAVE_PATH)
	if not expect(bool(post_clear_save.get("encounter_checkpoint", {}).get("active", true)) == false, "finishing warehouse clears active encounter flag"):
		return false
	warehouse.leave()
	await scene_changed
	await wait_frames(2)
	game = current_scene
	if not expect(game.scene == "depot" and game.day == 2, "post-mission return sets depot day 2"):
		return false
	_advance_dialogues(game)

	# Checkpoint 5: Day 2 Paper Bridge Experiment Completed
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return is_instance_valid(_option(game, "乘车前往")), "depot return map opens"):
		return false
	if not _press_option(game, "乘车前往"):
		return false
	if not await wait_until(func() -> bool: return game.scene == "city", "return to city"):
		return false
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.scene == "school", "enter day 2 school"):
		return false
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "paper bridge dialogue"):
		return false
	_advance_dialogues(game)
	if not _press_option(game, "两桥跨距相同"):
		return false
	_advance_dialogues(game)
	if not expect(game.bridge_answer_done and game.world.paper_lesson, "day 2 paper lesson completed"):
		return false
	var exp5 := _capture_game_expectations(game)
	await _simulate_restart_and_continue()
	game = current_scene
	if not _assert_game_matches(game, exp5, "Checkpoint 5 (Day 2 Paper Bridge Done)", false):
		return false
	if not expect(game.bridge_answer_done and game.world.paper_lesson, "Checkpoint 5 restores world.paper_lesson == true"):
		return false

	# Checkpoint 6 & 7: District 15 Market Saten Side Quest Stages 1 & 3
	game.move_to_marker("exit")
	if not await wait_until(func() -> bool: return game.scene == "city", "leave day 2 school"):
		return false
	game.move_to_marker("rail")
	if not await wait_until(func() -> bool: return is_instance_valid(_option(game, "乘车前往")), "district 7 rail opens"):
		return false
	game.select_district(15)
	if not _press_option(game, "乘车前往"):
		return false
	if not await wait_until(func() -> bool: return game.scene == "market", "arrive at district 15 market"):
		return false

	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "market stage 1 dialogue"):
		return false
	_advance_dialogues(game)
	if not expect(game.market_task == 1, "market_task advances to 1"):
		return false
	var exp6 := _capture_game_expectations(game)
	await _simulate_restart_and_continue()
	game = current_scene
	if not _assert_game_matches(game, exp6, "Checkpoint 6 (Market Stage 1)", false):
		return false

	for target_stage in [2, 3]:
		game.action_button.pressed.emit()
		if not await wait_until(func() -> bool: return game.key_dialogue, "market stage %d dialogue" % target_stage):
			return false
		if not expect(game.market_task == target_stage, "market_task advances to %d" % target_stage):
			return false
		_advance_dialogues(game)
	var exp7 := _capture_game_expectations(game)
	await _simulate_restart_and_continue()
	game = current_scene
	if not _assert_game_matches(game, exp7, "Checkpoint 7 (Market Stage 3)", false):
		return false

	return true

func exercise() -> void:
	session = get_root().get_node_or_null("GameSession")
	if not expect(is_instance_valid(session) and is_instance_valid(session.save_manager) and is_instance_valid(session.display_settings), "GameSession attaches save_manager and display_settings"):
		return
	sm = session.save_manager
	ds = session.display_settings

	if not _test_migration_and_rejection():
		return
	if not await _test_resolution_settings():
		return
	if not await _test_chapter_roundtrips():
		return

	cleanup()
	if not expect(not FileAccess.file_exists(TEMP_SAVE_PATH) and not FileAccess.file_exists(TEMP_DISPLAY_PATH), "temporary save and display files cleaned up"):
		return
	print("SAVE_LOAD_CHECK_OK: v0->v1 migration, corruption rejection, resolution persistence, and 7-checkpoint roundtrips verified")
	quit()
