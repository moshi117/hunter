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
	shell.system_menu_btn.pressed.emit()
	await wait_frames(2)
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
	shell.close_system_settings()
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

func _test_open_world_and_warehouse_roundtrips() -> bool:
	sm.set_isolated_save_path(TEMP_SAVE_PATH)
	_remove_user_file(TEMP_SAVE_PATH)

	# 1. Start new game -> enters 3D District 7 directly
	session.start_new_chapter()
	await scene_changed
	await wait_frames(2)
	if not expect(current_scene.scene_file_path == "res://district.tscn", "start_new_chapter launches 3D district.tscn directly"):
		return false

	# 2. Save 3D District 15 open-world position & resume via shell continue_button
	var payload: Dictionary = session._build_save_payload("manual_ow_15", "第十五学区（傍晚）", false)
	payload["open_world_mode"] = true
	payload["open_world_district"] = 15
	payload["open_world_pos"] = [12.0, 0.2, -6.0]
	if not expect(sm.save_to(TEMP_SAVE_PATH, payload) == OK and sm.has_valid_save(TEMP_SAVE_PATH), "saved open-world v1 checkpoint"):
		return false

	await _simulate_restart_and_continue()
	await wait_frames(2)
	var dist15 := current_scene
	if not expect(
		dist15.scene_file_path == "res://world/district_15.tscn"
		and is_instance_valid(dist15.get("puppet"))
		and dist15.puppet.global_position.distance_to(Vector3(12.0, 0.2, -6.0)) < 0.6,
		"continue_from_save restores directly into 3D District 15 at saved position"
	):
		return false

	# 3. Warehouse mission Zone A -> Zone B checkpoint resume -> extraction -> return to 3D District 11
	session.open_mission({})
	await scene_changed
	await wait_frames(2)
	var warehouse := current_scene
	if not expect(warehouse.get("encounter") != null and warehouse.encounter.id == "warehouse_a_yard" and session.mission, "open_mission launches seamless warehouse_a_yard"):
		return false

	warehouse.override_control = true
	warehouse.trigger_zone(0)
	for enemy in warehouse.opponents:
		enemy.set_physics_process(false)
		enemy.position = warehouse.fighter.position + Vector3.RIGHT
	warehouse.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await wait_frames(2)
	if not expect(warehouse.cleared_zones[0] and session.cleared_encounters.has("warehouse_a_yard"), "clearing Zone A marks warehouse_a_yard cleared"):
		return false

	await _simulate_restart_and_continue()
	warehouse = current_scene
	if not expect(
		warehouse.get("encounter") != null
		and warehouse.encounter.id == "warehouse_b_aisle"
		and session.mission
		and warehouse.cleared_zones[0]
		and not warehouse.cleared_zones[1]
		and session.cleared_encounters.has("warehouse_a_yard"),
		"continue_from_save restores directly into Warehouse Zone B with Zone A preserved cleared"
	):
		return false

	warehouse.override_control = true
	for z_idx in [1, 2, 3]:
		warehouse.trigger_zone(z_idx)
		for enemy in warehouse.opponents:
			enemy.set_physics_process(false)
			enemy.position = warehouse.fighter.position + Vector3.RIGHT
		warehouse.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
		await wait_frames(2)
	warehouse.fighter.position = warehouse.exit_point
	warehouse.finish()
	if not expect(warehouse.outcome and session.cleared_encounters.has("warehouse_d_elite"), "finishing warehouse marks warehouse_d_elite cleared"):
		return false
	warehouse.leave()
	await scene_changed
	await wait_frames(2)
	if not expect(current_scene.scene_file_path == "res://world/district_11.tscn", "warehouse.leave() returns directly to 3D District 11"):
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
	if not await _test_open_world_and_warehouse_roundtrips():
		return

	cleanup()
	if not expect(not FileAccess.file_exists(TEMP_SAVE_PATH) and not FileAccess.file_exists(TEMP_DISPLAY_PATH), "temporary save and display files cleaned up"):
		return
	print("SAVE_LOAD_CHECK_OK: v0->v1 migration, corruption rejection, resolution persistence, open-world & warehouse roundtrips verified")
	quit()
