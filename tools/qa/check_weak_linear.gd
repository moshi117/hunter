extends SceneTree

const TEMP_SAVE_PATH := "user://__qa_weak_linear_save.json"

func _initialize() -> void:
	call_deferred("_run_all")

func wait_frames(n: int = 2) -> void:
	for _i in range(n):
		await process_frame

func wait_until(predicate: Callable, detail: String, seconds: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return expect(false, detail)
		await process_frame
	return true

func cleanup() -> void:
	if FileAccess.file_exists(TEMP_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SAVE_PATH))
	var gs: Node = root.get_node_or_null("GameSession")
	if gs != null and is_instance_valid(gs.save_manager):
		gs.save_manager.reset_save_path()
		gs.start_new_chapter(false)

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("WEAK_LINEAR_CHECK_FAILED: " + detail)
		cleanup()
		quit(1)
	return ok

func _run_all() -> void:
	var gs: Node = root.get_node("GameSession")
	gs.save_manager.set_isolated_save_path(TEMP_SAVE_PATH)
	gs.start_new_chapter(false)

	change_scene_to_file("res://main.tscn")
	await scene_changed
	await wait_frames(2)
	var game := current_scene

	# 1. Verify prologue main quest remains strictly linear (cannot launch District 11 mission before Day 1 lever class)
	game.go_scene("depot")
	game.interact("mission")
	if not expect(game.key_dialogue, "District 11 mission stays locked behind Day 1 lever class (plays wait dialogue instead of confirm)"):
		return
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(game.story.get_active_quests_for_district(11).is_empty(), "q_depot_night stays locked until lesson_done=true"):
		return

	# 2. Verify concurrent public side quests/events and 23-district map event badges on Day 1
	game.go_scene("city")
	var active_d7: Array = game.story.get_active_quests_for_district(7)
	var active_d15: Array = game.story.get_active_quests_for_district(15)
	if not expect(active_d7.size() >= 3 and active_d15.size() == 1, "Day 1 exposes concurrent multi-district events alongside linear prologue"):
		return
	game.open_map(7)
	if not expect(game.map_buttons[6].text.contains("★") and game.map_buttons[14].text.contains("★"), "23-district map marks active event districts"):
		return
	game.close_overlay()

	# 3. Verify time_slot auto-shift after Day 1 lever lesson + unlocks q_depot_night and linear 2-stage q_lab_notebook
	game.go_scene("school")
	var exp: Dictionary = game.story.get_active_experiment("school")
	game.choose_experiment(exp, 1)
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(game.lesson_done and str(game.story.get_flag("time_slot", "")) == "evening" and game.world.time_slot == "evening", "completing lever lesson shifts time_slot to evening"):
		return
	if not expect(game.story.get_active_quests_for_district(11).size() == 1, "completing lever lesson linearly unlocks q_depot_night"):
		return

	# 4. Complete linear 2-stage side quest q_lab_notebook (city drop -> cafe return) while tracking it
	game.go_scene("city")
	game.story.set_tracked_quest("q_lab_notebook")
	game.update_goals()
	if not expect(game.quick_action_target == "notebook_drop", "tracking q_lab_notebook stage 1 points to notebook_drop"):
		return
	game.interact("notebook_drop")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("notebook_task", 0)) == 1 and game.quick_action_target == "cafe", "q_lab_notebook stage 2 routes player cleanly to cafe"):
		return

	# Advance time_slot manually, save & reload, verify persistence of time_slot + notebook_task + tracked_quest_id
	var next_slot: String = game.advance_time_slot()
	if not expect(next_slot == "night" and game.world.time_slot == "night", "advance_time_slot cycles evening -> night and updates world lighting"):
		return
	gs.continue_from_save(TEMP_SAVE_PATH)
	await scene_changed
	await wait_frames(2)
	game = current_scene
	if not expect(
		str(game.story.get_flag("time_slot", "")) == "night"
		and int(game.story.get_flag("notebook_task", 0)) == 1
		and str(game.story.get_flag("tracked_quest_id", "")) == "q_lab_notebook",
		"save/load persists time_slot, notebook_task, and tracked_quest_id"
	):
		return

	game.go_scene("cafe")
	if not expect(game.quick_action_target == "notebook_return", "inside cafe, tracked q_lab_notebook stage 2 targets notebook_return"):
		return
	game.interact("notebook_return")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("notebook_task", 0)) == 2 and game.story.get_tracked_quest().is_empty(), "returning notebook completes q_lab_notebook and clears tracker"):
		return

	# 5. Verify Day 2 depot patrol side quest unlocks cleanly on Day 2
	game.day = 2
	game.story.set_flag("time_slot", "afternoon")
	game.go_scene("depot")
	game.interact("signal_box")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("depot_patrol", 0)) == 1, "Day 2 depot signal_box patrol completes cleanly"):
		return

	print("WEAK_LINEAR_CHECK_OK: linear prologue gate preserved, time_slot lighting & save persistence, linear multi-stage side quests (notebook + depot patrol) verified")
	cleanup()
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await wait_frames(2)
	quit()
