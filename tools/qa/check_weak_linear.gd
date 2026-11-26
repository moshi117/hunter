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

	# 6. Verify Chapter 2 linear gate + 3 concurrent cross-district weak-linear side quests + portraits
	var ArtLib: GDScript = load("res://art_library.gd")
	var day2_board: Array = game.story.get_quest_board_entries()
	var day2_active := {}
	for item in day2_board:
		if str(item["status"]) == "active":
			day2_active[str(item["id"])] = item
	if not expect(day2_active.has("q_side_shiori_survey") and day2_active.has("q_side_festival_cargo") and day2_active.has("q_side_windmill_drone"), "Day 2 unlocks all 3 cross-district side quests concurrently"):
		return
	if not expect(not day2_active.has("q_ch2_daihaseisai_eve"), "Chapter 2 main quest remains linearly gated behind bridge_answer_done"):
		return

	# Test interleaved progression across Side A (07<->15), Side B (15<->11), Side C (07) + save persistence
	game.go_scene("city")
	game.interact("shiori_survey_d7")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("side_shiori_stage", 0)) == 1 and game.story.get_active_quests_for_district(15).any(func(q: Dictionary) -> bool: return str(q["id"]) == "q_side_shiori_survey"), "Side A step 0 advances and routes quest pin to District 15"):
		return

	game.go_scene("market")
	game.story.set_tracked_quest("q_side_festival_cargo")
	game.update_goals()
	game.interact("cargo_booth_d15")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("side_cargo_stage", 0)) == 1 and game.story.get_active_quests_for_district(11).any(func(q: Dictionary) -> bool: return str(q["id"]) == "q_side_festival_cargo"), "Side B step 0 routes quest pin to District 11"):
		return
	game.open_map(15)
	if not expect(game.map_buttons[10].text.contains("★"), "District 11 shows ★ star marker when Side B step 1 is active"):
		return
	game.close_overlay()

	# Mid-quest save & reload check with tracked_quest_id = q_side_festival_cargo
	game.save_checkpoint("qa_ch2_mid", "支线 B 中途校验")
	gs.continue_from_save(TEMP_SAVE_PATH)
	await scene_changed
	await wait_frames(2)
	game = current_scene
	if not expect(int(game.story.get_flag("side_shiori_stage", 0)) == 1 and int(game.story.get_flag("side_cargo_stage", 0)) == 1 and str(game.story.get_flag("tracked_quest_id", "")) == "q_side_festival_cargo", "Save/load persists Chapter 2 side-quest stages and tracked_quest_id"):
		return

	# Complete Side C (3 steps) in District 7 Windmill Park
	game.go_scene("city")
	for expected_stage in [1, 2, 3]:
		game.interact("windmill_drone_d7")
		while game.key_dialogue:
			game.next_dialogue()
		if not expect(int(game.story.get_flag("side_drone_stage", 0)) == expected_stage, "Side C windmill drone stage %d completes" % expected_stage):
			return

	# Complete Side B (Depot D11 -> Market D15)
	game.go_scene("depot")
	game.interact("cargo_dock_d11")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("side_cargo_stage", 0)) == 2, "Side B D11 dock check advances to stage 2"):
		return
	game.go_scene("market")
	game.interact("cargo_booth_d15")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("side_cargo_stage", 0)) == 3 and game.story.get_tracked_quest().is_empty(), "Side B completes in Market and clears tracker"):
		return

	# Complete Side A (Market D15 -> City D7)
	game.interact("shiori_survey_d15")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("side_shiori_stage", 0)) == 2, "Side A D15 survey advances to stage 2"):
		return
	game.go_scene("city")
	game.interact("shiori_survey_d7")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("side_shiori_stage", 0)) == 3, "Side A completes at D7 skybridge"):
		return

	# Verify Chapter 2 main quest unlocks linearly after bridge_answer_done and completes across City -> Market -> Cafe
	game.story.set_flag("bridge_answer_done", true)
	game.update_goals()
	if not expect(game.story.get_active_quests_for_district(7).any(func(q: Dictionary) -> bool: return str(q["id"]) == "q_ch2_daihaseisai_eve"), "Chapter 2 main quest unlocks after paper bridge lesson"):
		return
	game.open_quest_board()
	if not expect(game.quest_board_open and is_instance_valid(game.overlay), "Quest Board opens with scrollable Chapter 2 & side-quest list"):
		return
	game.close_overlay()
	game.interact("ch2_briefing")
	while game.key_dialogue:
		game.next_dialogue()
	game.go_scene("market")
	game.interact("ch2_market_check")
	while game.key_dialogue:
		game.next_dialogue()
	game.go_scene("cafe")
	game.interact("ch2_eve_wrap")
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(int(game.story.get_flag("ch2_eve_stage", 0)) == 3, "Chapter 2 main quest completes cleanly across D7 -> D15 -> D7"):
		return

	# Verify automatic ArtLib portrait matching across all 12 new dialogue files
	for did in [
		"ch2_eve_briefing", "ch2_eve_market", "ch2_eve_wrap",
		"side_shiori_step0", "side_shiori_step1", "side_shiori_step2",
		"side_cargo_step0", "side_cargo_step1", "side_cargo_step2",
		"side_drone_step0", "side_drone_step1", "side_drone_step2",
	]:
		var d_entry: Dictionary = game.story.get_dialogue_by_id(did)
		if not expect(not d_entry.is_empty(), "Loaded dialogue entry: " + did):
			return
		var scene_ctx := "depot" if did == "side_cargo_step1" else "city"
		for line_v in d_entry.get("lines", []):
			var sp := str(line_v.get("speaker", ""))
			if sp in ["久世律", "白峰栞"]:
				if not expect(ArtLib.get_portrait_for_line(sp, str(line_v.get("text", "")), false, scene_ctx) != null, "ArtLib portrait resolves for %s in %s" % [sp, did]):
					return

	print("WEAK_LINEAR_CHECK_OK: linear prologue + Chapter 2 main quest + 3 cross-district side quests + portraits verified")
	cleanup()
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await wait_frames(2)
	quit()
