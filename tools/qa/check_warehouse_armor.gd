extends SceneTree

var fighter_script: GDScript
const QA_SAVE := "user://__qa_warehouse_armor_%s.json"
const B_CAMERA_TEST_POS := Vector3(-12.45, 0.05, -0.89)
const PORTAL_TEST_POS := Vector3(46.0, 0.05, -26.5)

var session: Node
var output: String
var expect_model: bool
var play_only: bool

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	expect_model = "--expect-model" in args
	play_only = "--play" in args
	for arg in args:
		if arg.begins_with("--shots="):
			output = arg.trim_prefix("--shots=")
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("WAREHOUSE_ARMOR_FAILED: " + detail)
		quit(1)
	else:
		print("WAREHOUSE_ARMOR_OK: " + detail)
	return ok

func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame

func _until(predicate: Callable, count: int = 150) -> bool:
	for frame in range(count):
		if predicate.call():
			return true
		await physics_frame
	return false

func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = action
	Input.parse_input_event(release)

func _shot(name: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	for frame in range(8):
		await RenderingServer.frame_post_draw
	var visual: String = "local" if expect_model else "fallback"
	var path: String = output.path_join("warehouse-%s-%s.png" % [visual, name])
	_check(root.get_texture().get_image().save_png(path) == OK, "captured " + name)

func _quiet_opponents(warehouse: Node) -> void:
	for guard: CharacterBody3D in warehouse.opponents:
		guard.set_physics_process(false)
		guard.position = warehouse.fighter.position + Vector3(1.52, 0.0, 0.0)

func _is_civilian() -> bool:
	if current_scene.scene_file_path != session.DISTRICT_11:
		return false
	var pawn: CharacterBody3D = current_scene.puppet
	return not session.mission and not pawn.warehouse_armor and not pawn.figure.dark_outfit \
		and not pawn.figure.warehouse_armor_model_loaded

func _run() -> void:
	fighter_script = load("res://act/fighter.gd")
	session = root.get_node("GameSession")
	session.start_new_chapter(false)
	if play_only:
		session.save_manager.set_isolated_save_path("user://warehouse_armor_preview.json")
		session.open_mission({})
		return

	var checkpoint: String = QA_SAVE % OS.get_process_id()
	session.save_manager.set_isolated_save_path(checkpoint)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 1, "lesson_done": true}}, "warehouse_armor_qa", "Warehouse armor QA")
	session.open_district(11)
	await scene_changed
	await _frames(6)
	if not _check(_is_civilian(), "public port has ordinary appearance before mission"):
		return
	current_scene.puppet.recover_platform(PORTAL_TEST_POS)
	_press(&"interact")
	if not _check(await _until(func() -> bool: return current_scene != null and current_scene.scene_file_path == session.WAREHOUSE_MISSION), "E enters from the existing port gate"):
		return
	await _frames(5)
	var warehouse: Node = current_scene
	var player: CharacterBody3D = warehouse.fighter
	warehouse.override_control = true
	if "--warehouse-intro" in OS.get_cmdline_user_args():
		var intro: Node3D = warehouse.get("_armor_intro")
		if not _check(expect_model and is_instance_valid(intro) and intro.active
				and not player.controls_enabled and not warehouse.hud.ui.visible and not player.figure.visible,
				"landing marker appears while the armor is above the camera"):
			return
		await _shot("marker")
		if "--skip-intro" in OS.get_cmdline_user_args():
			_press(&"interact")
		else:
			if not _check(await _until(func() -> bool: return player.figure.visible, 130)
					and is_instance_valid(intro) and not player.controls_enabled,
					"armor descends before the cinematic releases movement"):
				return
			if not _check(await _until(func() -> bool: return intro.elapsed >= intro.IMPACT + 0.16, 140),
					"the impact window reaches the locked-foot pose"):
				return
			var landing: RefCounted = intro.get("_landing")
			var rig: Skeleton3D = landing.get("rig")
			var left := rig.to_global(rig.get_bone_global_pose(rig.find_bone("foot.L")).origin)
			var right := rig.to_global(rig.get_bone_global_pose(rig.find_bone("foot.R")).origin)
			var contact: Vector3 = landing.left_foot_point() + Vector3.UP * float(landing.SOLE_DEPTH)
			if not _check(left.distance_to(contact) < 0.04 and right.y - left.y > 0.25,
					"the leading boot stays within %.3f m of contact and the rear boot stays %.2f m above it" %
					[left.distance_to(contact), right.y - left.y]):
				return
			await _shot("impact")
		if not _check(await _until(func() -> bool: return player.controls_enabled, 260)
				and warehouse.hud.ui.visible and warehouse.camera.is_current() and player.figure.visible,
				"natural completion or skip restores camera, input and the armor"):
			return
	if not _check(player.warehouse_armor and player.figure.dark_outfit and not warehouse.combat_active \
			and warehouse.hud.flash_label.text.contains("代号 HUNTER"), "armor and encrypted message available at safe entry"):
		return
	if not _check(warehouse.hud.player_portrait == null and warehouse.hud.player_name.text == "装甲已同步", "armor HUD omits civilian portrait and identity"):
		return
	var actual_asset: String = "local GLB loaded" if player.figure.warehouse_armor_model_loaded else "baseline night outfit"
	if not _check(player.figure.warehouse_armor_model_loaded == expect_model,
			"%s, %d named clips" % [actual_asset, player.figure.animations.get_animation_list().size()]):
		return
	if not _check(is_instance_valid(player.weapon) and player.weapon.get_parent().bone_name == "hand.R", "hand.R staff mount"):
		return
	await _shot("entry")

	player.desire = Vector3.RIGHT
	if not _check(await _until(func() -> bool: return warehouse.combat_active and warehouse.active_zone_index == 0), "walk into the existing Zone A encounter"):
		return
	player.desire = Vector3.ZERO
	_quiet_opponents(warehouse)
	var target: CharacterBody3D = warehouse.opponents[0]
	if not _check(player.maximum_health() == player.MAX_HEALTH * 10 and player.health == player.maximum_health(), "armor has ten times ordinary health"):
		return
	target.maximum = 2400
	target.health = target.maximum
	warehouse.set_lock(target)
	var hits: Array[int] = []
	player.swing_hit.connect(func(move: Dictionary, _direction: Vector3) -> void:
		hits.append(int(move.get("armor_step", 0)))
	)
	for step: int in range(1, 4):
		_press(&"attack_heavy")
		if not _check(await _until(func() -> bool: return int(player.attack.get("armor_step", 0)) == step), "G queues armor heavy %d" % step):
			return
	var hp_before: int = player.health
	var armor_hit: bool = player.take_damage(100, Vector3.LEFT)
	if not _check(armor_hit and player.health == hp_before - 5 and player.stagger == 0.0 and not player.attack.is_empty(), "armor reduces incoming damage 95% and keeps its active attack"):
		return
	var resolved_chain: bool = await _until(func() -> bool: return hits == [1, 2, 3])
	if not _check(resolved_chain and warehouse.locked == target and target.health <= 1040, "all three hit windows resolve and lock is retained (steps %s, HP %d)" % [hits, target.health]):
		return
	if not _check(await _until(func() -> bool: return player.attack.is_empty()), "third punch recovers"):
		return
	warehouse.set_lock(null)
	target.global_position = player.global_position + Vector3.LEFT * 2.2
	var hp_before_ram: int = target.health
	player.desire = Vector3.LEFT
	var dash_start: float = player.position.x
	_press(&"dash")
	if not _check(await _until(func() -> bool: return player.dash_left > 0.0, 8) and player.dash_left <= fighter_script.ARMOR_DODGE_LENGTH \
			and not player.is_air_burst, "Shift starts ground boost"):
		return
	player.desire = Vector3.ZERO
	await _frames(18)
	var dash_distance: float = dash_start - player.position.x
	if not _check(dash_distance > 4.25 and dash_distance < 8.5, "ground boost displacement %.2f m" % dash_distance):
		return
	if not _check(target.health == hp_before_ram - 480, "ground boost deals 480 contact damage once per target"):
		return
	var landings: Array[float] = []
	player.armor_landed.connect(func(speed: float) -> void: landings.append(speed))
	await _frames(12)
	_press(&"jump")
	if not _check(await _until(func() -> bool: return player.position.y > 0.35), "Space leaves the ground"):
		return
	player.desire = Vector3.RIGHT
	_press(&"dash")
	if not _check(await _until(func() -> bool: return player.is_air_burst, 8) and not player.can_air_burst
			and player.dash_left > 0.20, "air burst keeps original full window"):
		return
	player.desire = Vector3.ZERO
	if not _check(await _until(func() -> bool: return not landings.is_empty()) and landings.size() == 1 \
			and player.landing_clock > 0.0, "air burst lands with one weighted impact"):
		return

	# 使用已清掉 A 区的夹具，检查点仍由正式 B 区触发代码写盘。
	warehouse.cleared_zones[0] = true
	session.mark_encounter_cleared("warehouse_a_yard", false)
	# 强化震爆覆盖身后，保留货箱实体遮断；使用高生命盾卫观察这两条路径。
	warehouse.trigger_zone(1)
	player.recover_platform(Vector3(-14.3, 0.045, -2.6))
	var shield: CharacterBody3D = warehouse.opponents[0]
	for guard in warehouse.opponents:
		guard.set_physics_process(false)
		guard.position = Vector3(-16.0, 0.045, 4.0)
	shield.global_position = Vector3(-10.5, 0.045, -2.6)
	shield.maximum = 1800
	shield.health = 1800
	var move_book: GDScript = load("res://act/moves.gd")
	var shock: Dictionary = move_book.warehouse_armor_heavies()[2]
	await _frames(2)
	warehouse.resolve_swing(shock, Vector3.RIGHT)
	if not _check(shield.health == 1800, "intervening cargo blocks the armor shockwave"):
		return
	shield.global_position = player.global_position + Vector3.LEFT * 1.40
	shield.heading = Vector3.RIGHT
	warehouse.resolve_swing(shock, Vector3.RIGHT)
	if not _check(shield.health == 1020 and shield.posture_broken, "shockwave hits behind the player and crushes the frontal shield"):
		return
	player.hitstop = 0.0
	player.recover_platform(B_CAMERA_TEST_POS)
	_quiet_opponents(warehouse)
	warehouse.camera_yaw = PI
	await _frames(14)
	if not _check(warehouse.camera.sweep_result < 1.0 and warehouse.camera.boom_length < warehouse.ARMOR_CAMERA_HIDE_DISTANCE
			and player.figure.visible != expect_model,
			"Zone B close cover retracts camera and hides only the local armor (%.2f m)" % warehouse.camera.boom_length):
		return
	await _shot("aisle-close")
	player.desire = Vector3.BACK
	var recovered: bool = await _until(func() -> bool:
		return player.position.z >= 0.70 and warehouse.camera.boom_length >= warehouse.ARMOR_CAMERA_RESTORE_DISTANCE \
			and player.figure.visible
	, 60)
	player.desire = Vector3.ZERO
	if not _check(recovered, "walking away from cover restores armor beyond 0.85 m"):
		return
	warehouse.camera_yaw = -PI * 0.5
	await _frames(18)
	await _shot("aisle")
	var same_figure: Node3D = player.figure
	warehouse.retry_current_zone()
	await _frames(3)
	if not _check(player.figure == same_figure and player.warehouse_armor and warehouse.active_zone_index == 1, "retry keeps equipped figure and reloads Zone B"):
		return
	warehouse.leave()
	await scene_changed
	await _frames(4)
	if not _check(_is_civilian() and not session.mission_complete, "abort returns to ordinary appearance"):
		return

	if not _check(session.continue_from_save(checkpoint), "existing checkpoint can be read back"):
		return
	await scene_changed
	await _frames(5)
	warehouse = current_scene
	player = warehouse.fighter
	if not _check(warehouse.checkpoint_zone_index == 1 and player.warehouse_armor \
			and player.figure.warehouse_armor_model_loaded == expect_model, "Zone B checkpoint re-equips the right appearance"):
		return
	warehouse.cleared_zones.assign([true, true, true, true])
	warehouse.phase = 1
	player.recover_platform(warehouse.exit_point)
	# 传送后地面接触和 HUD 在不同阶段更新；跟随玩家实际看见的提示再按键。
	var interact_key: String = session.input.get_action_hint("interact", "", true)
	var extraction_prompt: String = "%s  接应测定技师并撤离" % interact_key
	var extraction_ready: bool = await _until(func() -> bool:
		return player.is_on_floor() and warehouse.hud.objective.text == extraction_prompt
	)
	if not _check(extraction_ready, "grounded at the exit with the extraction prompt visible (phase %d, floor %s, prompt %s)" %
			[warehouse.phase, player.is_on_floor(), warehouse.hud.objective.text]):
		return
	_press(&"interact")
	var extracted: bool = await _until(func() -> bool: return warehouse.outcome)
	if not _check(extracted and warehouse.phase == 2 and warehouse.halted and player.warehouse_armor,
			"extraction prompt completes mission while still equipped inside (phase %d, halted %s)" %
			[warehouse.phase, warehouse.halted]):
		return
	warehouse.leave()
	await scene_changed
	await _frames(5)
	if not _check(_is_civilian() and session.mission_complete, "extract returns to ordinary appearance"):
		return
	await _shot("return")
	var before: Dictionary = session.save_manager.load_from(checkpoint)
	current_scene.puppet.recover_platform(PORTAL_TEST_POS)
	_press(&"interact")
	if not _check(await _until(func() -> bool: return current_scene != null and current_scene.scene_file_path == session.WAREHOUSE_MISSION),
			"the same gate replays the armor action after the prologue"):
		return
	warehouse = current_scene
	if not _check(session.warehouse_rehearsal and not session.mission and warehouse.fighter.warehouse_armor \
			and warehouse.cleared_zones == [false, false, false, false], "rehearsal starts a fresh four-zone run"):
		return
	warehouse.leave()
	await scene_changed
	await _frames(6)
	if not _check(_is_civilian() and session.save_manager.load_from(checkpoint)["encounter_checkpoint"] == before["encounter_checkpoint"],
			"rehearsal returns to the port and preserves mission progress"):
		return
	session.save_manager.delete_save(checkpoint)
	print("WAREHOUSE_ARMOR_PASS (%s)" % actual_asset)
	quit()
