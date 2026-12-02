extends SceneTree

const Rules := preload("res://turn_based/battle_rules.gd")
const Fixture := preload("res://data/battles/depot_drill.json")
const TEST_SAVE := "user://__qa_turn_battle.json"

var _capture_dir := ""
var _session: Node

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> bool:
	if not condition:
		printerr("TURN_BASED_FAILED: " + message)
		quit(1)
	return condition

func _check_rules() -> bool:
	var model := Rules.new()
	model.setup(Fixture.data)
	if not _expect(model.commit("transform", 0).is_empty() and model.commit("strike", 7).is_empty(),
			"invalid energy and unavailable targets do not consume turns"):
		return false
	var break_hit := model.commit("break", 0)
	if not _expect(break_hit["hits"][0]["broke"] and model.enemies[0]["hp"] == 33
			and model.commit("strike", 1).is_empty(), "shield damage, break spillover and input gating"):
		return false
	var guard_action := model.step_enemy()
	var captain_action := model.step_enemy()
	model.step_enemy()
	if not _expect(bool(guard_action["stagger"]) and int(captain_action["damage"]) == 13
			and model.round_number == 2 and model.phase == Rules.Phase.PLAYER,
			"break skips the guard turn and preserves the other enemy action"):
		return false

	model.setup(Fixture.data)
	model.commit("guard", 0)
	while model.phase == Rules.Phase.ENEMY:
		model.step_enemy()
	model.commit("transform", 0)
	model.barrier = 23
	model.commit("guard", 0)
	if not _expect(model.barrier == 34 and model.energy == 0,
			"armor guard restores barrier up to its limit"):
		return false
	model.setup(Fixture.data)
	while model.phase == Rules.Phase.PLAYER:
		model.commit("strike", 1 if model.is_alive(1) else 0)
		while model.phase == Rules.Phase.ENEMY:
			model.step_enemy()
	return _expect(model.phase == Rules.Phase.LOST and model.hp == 0 and model.step_enemy().is_empty(),
			"the defeat state is terminal")

func _run() -> void:
	if not _check_rules():
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-turn-based="):
			_capture_dir = arg.trim_prefix("--capture-turn-based=")
	_session = root.get_node("GameSession")
	_session.save_manager.set_isolated_save_path(TEST_SAVE)
	_session.start_new_chapter(false)
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	var shell := current_scene
	await _grab("main-menu")
	if not _expect(not shell.find_children("*", "Button", true, false).any(
			func(button: Button) -> bool: return button.text.contains("挑战") or button.text.contains("训练")),
			"the main menu has no side-mode combat entries"):
		return
	_session.start_warehouse_battle()
	await process_frame
	if not _expect(current_scene == shell and _session.pending_story_battle.is_empty(), "the first-day lesson still gates the warehouse"):
		return
	_session.chapter_state.get_or_add("flags", {})["lesson_done"] = true
	_session.start_warehouse_battle()
	await scene_changed
	var drill := current_scene
	await _grab("turn-based-start")
	if not _expect(drill.command_buttons[3].disabled and drill.battle.round_number == 1
			and not drill.target_buttons[1].disabled, "the scene exposes forecast and legal commands"):
		return

	drill.command_buttons[2].pressed.emit()
	if not await _wait_turn(drill):
		return
	var hp_after_guard: int = drill.battle.hp
	if not _expect(drill.battle.energy == drill.battle.energy_limit() and hp_after_guard == 100
			and drill.battle.round_number == 2, "guard mitigates both hits and fills the gauge"):
		return
	drill.command_buttons[3].pressed.emit()
	if not await _wait_turn(drill):
		return
	if not _expect(drill.battle.armored and drill.battle.barrier > 0 and drill.battle.round_number == 2,
			"transform supplies a barrier and grants an immediate action"):
		return
	await _grab("turn-based-sam")
	drill.command_buttons[0].pressed.emit()
	if not await _wait_turn(drill):
		return
	if not _expect(drill.battle.enemies[0]["shield"] == 0 and drill.battle.enemies[1]["hp"] == 61
			and drill.battle.barrier < 34 and drill.battle.hp == hp_after_guard,
			"overload breaks shields, splashes the other target and the barrier absorbs reprisal"):
		return
	drill.target_buttons[1].pressed.emit()
	drill.command_buttons[1].pressed.emit()
	if not await _wait_turn(drill):
		return
	if not _expect(not drill.battle.is_alive(1) and drill.target_buttons[1].disabled,
			"target choice resolves against the selected enemy"):
		return
	drill.command_buttons[1].pressed.emit()
	if not await _wait_turn(drill):
		return
	if not _expect(drill.battle.phase == Rules.Phase.WON and is_instance_valid(drill.result_layer)
			and drill.command_buttons[0].disabled, "winning opens a terminal result"):
		return
	await _grab("turn-based-result")
	drill._leave()
	await scene_changed
	if not _expect(current_scene.scene_file_path == _session.DISTRICT_11 and _session.city_life_unlocked()
			and _session.pending_story_battle.is_empty(), "warehouse victory returns to the port and unlocks free city life"):
		return
	_session.save_manager.delete_save(TEST_SAVE)
	print("TURN_BASED_OK")
	quit(0)

func _wait_turn(drill: Node) -> bool:
	for tick in 240:
		await process_frame
		if not drill.get("_busy"):
			return true
	return _expect(false, "animation queue never restored input")

func _grab(name: String) -> void:
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_capture_dir.path_join(name + ".png"))
