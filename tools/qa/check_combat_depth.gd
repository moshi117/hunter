extends SceneTree

var Moves: GDScript

func _initialize() -> void:
	call_deferred("_run_all")

func tick(frames: int) -> void:
	for _i in range(frames):
		await physics_frame

func until(predicate: Callable, max_frames: int = 120) -> bool:
	for _i in range(max_frames):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("COMBAT_DEPTH_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func _run_all() -> void:
	Moves = load("res://act/moves.gd")
	var gs: Node = root.get_node("GameSession")

	# 1. Verify Warehouse kickable crate launches on heavy/finisher hit and damages + posture-shocks enemy
	gs.start_new_chapter(false)
	gs.mission = false
	change_scene_to_file("res://act/warehouse_mission.tscn")
	await scene_changed
	await tick(3)
	var wh := current_scene
	wh.override_control = true
	wh.trigger_zone(0)
	var crate: CharacterBody3D = wh.stage.kickable_crates[0]
	var enemy: CharacterBody3D = wh.opponents[0]
	enemy.can_start = false
	enemy.set_physics_process(true)
	enemy.position = Vector3(-28.5, 0.045, 0.0)
	wh.fighter.recover_platform(Vector3(-34.2, 0.045, 0.0))
	wh.fighter.aim = Vector3.RIGHT
	await tick(2)
	var hp_before: int = enemy.health
	var pst_before: float = enemy.posture
	wh.resolve_swing(Moves.MOVES[0][2], Vector3.RIGHT)
	if not expect(crate.launched, "strong strike launches kickable supply crate"):
		return
	if not expect(await until(func() -> bool: return enemy.health < hp_before and enemy.posture >= pst_before + 40.0, 60), "launched crate impacts enemy for damage + posture shock"):
		return
	if not expect(not crate.intact and wh.hud.flash_label.text == "货箱撞击！", "crate shatters on impact and shows 货箱撞击！ cue"):
		return

	# 2. Verify Training Challenge rules (style_lock=1, no_damage failure, and S-rank recording)
	gs.open_training_challenge("res://act/data/encounters/dock_training.tres", {"style_lock": 1, "no_damage": true})
	await scene_changed
	await tick(3)
	var arena := current_scene
	arena.override_control = true
	if not expect(arena.fighter.style == 1, "style_lock=1 starts challenge with training staff equipped"):
		return
	arena.perform_action("style_0")
	if not expect(arena.fighter.style == 1 and arena.hud.flash_label.text.contains("仅限训练棍"), "style_lock=1 prevents switching back to unarmed"):
		return
	# Taking damage under no_damage=true fails immediately
	arena.fighter.invulnerable = 0.0
	arena.fighter.take_damage(10, Vector3.LEFT)
	await tick(2)
	if not expect(arena.halted and is_instance_valid(arena.hud.modal), "no_damage=true halts challenge immediately on hit"):
		return

	# Clean S-rank run
	gs.open_training_challenge("res://act/data/encounters/dock_training.tres", {"style_lock": -1, "no_damage": true, "par_seconds": 60.0})
	await scene_changed
	await tick(3)
	arena = current_scene
	arena.override_control = true
	for g in arena.opponents:
		g.set_physics_process(false)
		g.position = arena.fighter.position + Vector3.FORWARD
	arena.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.FORWARD)
	arena.fighter.position = arena.exit_point
	arena.finish()
	if not expect(arena.outcome and arena.last_rank == "S" and gs.challenge_records.get("dock_training", {}).get("rank", "") == "S", "clean fast clear awards S rank and saves challenge record"):
		return

	# 3. Verify D1 dialogue camera activation in district.tscn and main.tscn (live_world.gd)
	change_scene_to_file("res://district.tscn")
	await scene_changed
	await tick(3)
	var dist := current_scene
	dist.override_control = true
	dist.puppet.position = dist.NOTICE_POINT + Vector3(0.8, 0.0, 0.8)
	await tick(2)
	dist.interact()
	for _i in range(18):
		await process_frame
	if not expect(dist.reading and dist.dialogue_cam_blend > 0.5, "district activates D1 dialogue camera blend when reading notice"):
		return
	dist.close_conversation()
	for _i in range(25):
		await process_frame
	if not expect(not dist.reading and dist.dialogue_cam_blend < 0.25, "district returns smoothly from dialogue camera when closed"):
		return

	gs.start_new_chapter(false)
	gs.pending_chapter_scene = "cafe"
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await tick(2)
	var game := current_scene
	if not expect(game.scene == "cafe", "pending_chapter_scene drops player directly into cafe"):
		return
	var base_size: float = game.world.camera.size
	game.open_cafe()
	for _i in range(18):
		await process_frame
	if not expect(game.world.dialogue_camera_active and game.world.camera.size < base_size - 1.0, "live_world zooms smoothly into D1 dialogue framing during cafe dialogue"):
		return
	while game.key_dialogue:
		game.next_dialogue()
	if not expect(not game.world.dialogue_camera_active, "live_world restores overview framing after dialogue"):
		return

	print("COMBAT_DEPTH_CHECK_OK: kickable crate impact, challenge style_lock/no_damage/S-rank, D1 dialogue camera in district & live_world")
	gs.active_challenge_rules = {}
	gs.start_new_chapter(false)
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(2)
	quit()
