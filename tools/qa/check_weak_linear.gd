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

	# 1. Multiple quests & events are simultaneously active on Day 1 across Districts 7 and 15
	var active_d7: Array = game.story.get_active_quests_for_district(7)
	var active_d15: Array = game.story.get_active_quests_for_district(15)
	if not expect(active_d7.size() >= 3 and active_d15.size() == 1, "Day 1 simultaneously exposes multi-district quests/events (D7=%d, D15=%d)" % [active_d7.size(), active_d15.size()]):
		return

	# 2. 23-district map marks active districts with star badge and lists events in detail panel
	game.open_map(7)
	if not expect(game.map_buttons[6].text.contains("★") and game.map_buttons[14].text.contains("★"), "23-district map marks active event districts (07 & 15)"):
		return
	game.select_district(15)
	if not expect(game.map_route_label.text.contains("蓝色号码夹"), "District 15 detail panel lists active Saten side quest"):
		return
	game.close_overlay()

	# 3. Pin/track a different quest in Quest Board, verify HUD & persistence through save/load
	game.open_quest_board()
	if not expect(game.quest_board_open and is_instance_valid(game.overlay), "Quest Board opens cleanly"):
		return
	game.close_overlay()
	game.story.set_tracked_quest("q_city_bulletin")
	game.update_goals()
	game.save_checkpoint("wl_track_bulletin", "追踪二日站通告事件")
	if not expect(game.quick_action_target == "bulletin" and game.goal_title.text.contains("二日站通告"), "tracking q_city_bulletin switches HUD quick_action to bulletin"):
		return

	# Complete bulletin event directly in city (non-linear before Tokiwadai class!)
	game.interact("bulletin")
	if not expect(game.key_dialogue and bool(game.story.get_flag("bulletin_checked", false)), "bulletin event triggers dialogue and sets bulletin_checked=true"):
		return
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(game.story.get_tracked_quest().is_empty(), "completing tracked quest automatically clears tracked_quest_id"):
		return

	# 4. Non-linear order: skip Tokiwadai class, complete Cafe rumor -> unlocks District 11 night mission via intel path!
	game.go_scene("cafe")
	game.open_cafe()
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(not game.lesson_done and game.cafe_seen == 1, "cafe rumor completed while Tokiwadai lesson is still undone"):
		return
	var active_d11: Array = game.story.get_active_quests_for_district(11)
	if not expect(active_d11.size() == 1 and str(active_d11[0]["id"]) == "q_depot_night", "cafe rumor intel unlocks q_depot_night without requiring linear lesson first"):
		return

	# Track Saten side quest on Day 1, save & reload, verify tracked_quest_id & bulletin_checked persist
	game.story.set_tracked_quest("q_market_saten")
	game.update_goals()
	game.save_checkpoint("wl_track_saten", "追踪第十五学区佐天支线")
	gs.continue_from_save(TEMP_SAVE_PATH)
	await scene_changed
	await wait_frames(2)
	game = current_scene
	if not expect(
		str(game.story.get_flag("tracked_quest_id", "")) == "q_market_saten"
		and bool(game.story.get_flag("bulletin_checked", false))
		and game.goal_title.text.contains("蓝色号码夹"),
		"save/load round-trip preserves tracked_quest_id and bulletin_checked flag"
	):
		return

	# Complete Saten side quest on Day 1 before ever visiting Tokiwadai
	game.go_scene("market")
	for step in [1, 2, 3]:
		game.action_button.pressed.emit()
		if not await wait_until(func() -> bool: return game.key_dialogue, "Day 1 Saten side quest step %d" % step):
			return
		while game.key_dialogue:
			game.next_dialogue()
	if not expect(game.market_task == 3 and not game.lesson_done, "Saten side quest completes cleanly on Day 1 in non-linear order"):
		return

	# Verify District 11 depot mission_confirm is also unlocked via cafe intel alone
	game.go_scene("depot")
	game.interact("mission")
	if not expect(is_instance_valid(game.overlay) and not game.key_dialogue, "District 11 mission_confirm opens via cafe intel path without requiring lesson_done"):
		return
	game.close_overlay()

	print("WEAK_LINEAR_CHECK_OK: multi-district concurrent quests, 23-district map event badges, Quest Board tracking & persistence, non-linear Day 1 completion & multi-path mission unlock")
	cleanup()
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await wait_frames(2)
	quit()
