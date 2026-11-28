extends SceneTree

var Moves: GDScript
var PlayerScript: GDScript
var OpponentScript: GDScript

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
		printerr("WAREHOUSE_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func _run_all() -> void:
	Moves = load("res://act/moves.gd")
	PlayerScript = load("res://act/fighter.gd")
	OpponentScript = load("res://act/opponent.gd")

	var gs: Node = root.get_node("GameSession")
	gs.start_new_chapter(false)
	gs.mission = true
	gs.pending_warehouse_zone = ""

	change_scene_to_file("res://act/warehouse_mission.tscn")
	await scene_changed
	await tick(3)

	var wh := current_scene
	wh.override_control = true
	var player: CharacterBody3D = wh.fighter

	if not expect(player.current_mode == PlayerScript.Mode.ROAM and player.figure.dark_outfit and not wh.combat_active, "warehouse starts in Mode.ROAM with dark outfit"):
		return

	# 1. Walk into Zone A trigger seamlessly -> COMBAT -> clear -> ROAM
	player.desire = Vector3.RIGHT
	player.sprint_held = true
	if not expect(await until(func() -> bool: return wh.combat_active and wh.active_zone_index == 0, 90), "walking east into Zone A triggers seamless combat without scene change"):
		return
	player.desire = Vector3.ZERO
	player.sprint_held = false
	if not expect(current_scene == wh and player.current_mode == PlayerScript.Mode.COMBAT and wh.opponents.size() == 2, "Zone A spawns 2 strikers in Mode.COMBAT inside same scene"):
		return
	for g in wh.opponents:
		g.set_physics_process(false)
		g.position = player.position + Vector3.RIGHT * 1.2
	wh.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await tick(2)
	if not expect(wh.cleared_zones[0] and not wh.combat_active and player.current_mode == PlayerScript.Mode.ROAM and not wh.stage.gates["A"].visible, "clearing Zone A opens GateA and seamlessly returns to Mode.ROAM"):
		return

	# 2. Zone B: enter trigger, test death + fast retry (< 3s, Zone A stays cleared), then launcher breaks GUARD shield and clear
	player.recover_platform(Vector3(-18.0, 0.045, 0.0))
	player.desire = Vector3.RIGHT
	player.sprint_held = true
	if not expect(await until(func() -> bool: return wh.combat_active and wh.active_zone_index == 1, 90), "walking into Zone B triggers seamless combat"):
		return
	player.desire = Vector3.ZERO
	player.sprint_held = false
	if not expect(wh.opponents.size() == 3, "Zone B spawns GUARD + STRIKER + RANGED"):
		return

	# Verify death & retry in Zone B (A3)
	player.invulnerable = 0.0
	player.health = 1
	player.take_damage(20, Vector3.LEFT)
	await tick(2)
	if not expect(wh.halted and player.health == 0 and is_instance_valid(wh.hud.modal), "dying in Zone B opens retry modal"):
		return
	wh.retry_current_zone()
	await tick(2)
	if not expect(
		not wh.halted
		and player.health == player.maximum_health()
		and wh.cleared_zones[0]
		and not wh.cleared_zones[1]
		and wh.combat_active
		and wh.active_zone_index == 1
		and wh.last_retry_ms < 3000.0,
		"retry_current_zone restores Zone B within 3s while preserving cleared Zone A (%.1f ms)" % wh.last_retry_ms
	):
		return

	# Verify GUARD shield break with launcher in Zone B
	var guard_b: CharacterBody3D = null
	for g in wh.opponents:
		g.can_start = false
		if g.behavior == OpponentScript.GUARD:
			guard_b = g
	if not expect(guard_b != null, "Zone B includes GUARD"):
		return
	player.recover_platform(Vector3(-11.4, 0.045, -0.4))
	player.velocity.y = -6.0
	player.move_and_slide()
	player.velocity = Vector3.ZERO
	guard_b.position = Vector3(-10.0, 0.045, -0.4)
	guard_b.heading = Vector3.LEFT
	await tick(2)
	var hp_guard_before: int = guard_b.health
	wh.resolve_swing(Moves.SPECIAL[0]["heavy"], Vector3.RIGHT)
	if not expect(guard_b.health == hp_guard_before - 18 and guard_b.velocity.y > 0.0, "launcher breaks Zone B GUARD shield"):
		return

	for g in wh.opponents:
		g.set_physics_process(false)
		g.position = player.position + Vector3.RIGHT * 1.1
	wh.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await tick(2)
	if not expect(wh.cleared_zones[1] and not wh.combat_active and not wh.stage.gates["B"].visible, "clearing Zone B opens GateB"):
		return

	# 3. Zone C: test fall recovery AND real Jump + Air Burst across chasm (x: 11.2..16.0), then clear BRUISER + STRIKER
	player.recover_platform(Vector3(13.5, -3.5, 0.0))
	await tick(3)
	if not expect(player.global_position.y > -0.5 and player.global_position.x < 11.0, "falling into Zone C chasm recovers player to west bridge deck"):
		return

	player.recover_platform(Vector3(10.0, 0.045, 0.0))
	player.velocity.y = -6.0
	player.move_and_slide()
	player.velocity = Vector3.ZERO
	await tick(2)
	player.set_mode(PlayerScript.Mode.COMBAT)
	player.desire = Vector3.RIGHT
	player.request_jump()
	if not expect(await until(func() -> bool: return player.global_position.y > 0.3, 30), "player jumps from Zone C west takeoff"):
		return
	if not expect(player.request_dash() and player.is_air_burst, "player executes Air Burst over Zone C chasm"):
		return
	if not expect(await until(func() -> bool: return player.global_position.x > 16.4 and player.is_on_floor(), 80), "Air Burst clears Zone C gap and lands on east deck"):
		return
	player.desire = Vector3.ZERO
	if not expect(await until(func() -> bool: return wh.combat_active and wh.active_zone_index == 2, 40), "landing on Zone C east deck seamlessly triggers Zone C combat"):
		return

	# 强化空爆可能直接抵达 C 区闸门，测试目标放回同侧避免隔墙命中。
	player.recover_platform(Vector3(18.5, 0.045, 0.0))
	for g in wh.opponents:
		g.set_physics_process(false)
		g.position = player.position + Vector3.RIGHT * 1.1
	wh.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await tick(2)
	if not expect(wh.cleared_zones[2] and not wh.stage.gates["C"].visible, "clearing Zone C opens GateC to Zone D"):
		return

	# 4. Zone D: Elite Captain boss — test posture break + takedown, wall bounce, and extraction
	player.recover_platform(Vector3(28.5, 0.045, 0.0))
	player.desire = Vector3.RIGHT
	player.sprint_held = true
	if not expect(await until(func() -> bool: return wh.combat_active and wh.active_zone_index == 3, 90), "entering Zone D seamlessly triggers Elite Captain battle"):
		return
	player.desire = Vector3.ZERO
	player.sprint_held = false

	var elite: CharacterBody3D = null
	for g in wh.opponents:
		g.can_start = false
		if g.behavior == OpponentScript.ELITE:
			elite = g
	if not expect(elite != null, "Zone D spawns ELITE captain"):
		return
	player.recover_platform(Vector3(37.4, 0.045, 0.0))
	elite.position = Vector3(38.8, 0.045, 0.0)
	wh.set_lock(elite)
	elite.hurt({"damage": 10, "push": 0.4, "stop": 0.0, "posture_damage": 140.0}, Vector3.RIGHT)
	await tick(2)
	if not expect(elite.posture_broken and wh.start_takedown(), "ELITE posture break allows invincible takedown"):
		return
	if not expect(await until(func() -> bool: return not wh.takedown_active, 60), "ELITE takedown finishes cleanly"):
		return

	for g in wh.opponents:
		if g.active:
			g.set_physics_process(false)
			g.position = player.position + Vector3.RIGHT * 1.1
	wh.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await tick(2)
	if not expect(wh.phase == 1 and wh.stage.finish_marker.visible, "clearing Zone D reveals Technician extraction marker"):
		return

	player.position = wh.exit_point
	wh.finish()
	if not expect(wh.outcome and gs.last_mission_stats.get("zones_cleared", 0) == 4 and gs.last_mission_stats.get("takedowns", 0) >= 1, "Zone D extraction records mission telemetry"):
		return

	# 5. Verify standalone Training Challenge loading for warehouse_d_elite in arena.tscn
	gs.open_training_challenge("res://act/data/encounters/warehouse_d_elite.tres")
	await scene_changed
	await tick(2)
	var arena := current_scene
	if not expect(arena.get("encounter") != null and arena.encounter.id == "warehouse_d_elite" and arena.opponents.size() == 2, "warehouse EncounterDef loads standalone in arena.tscn for Training Challenges"):
		return

	print("WAREHOUSE_CHECK_OK: seamless A->B->C->D transitions, Zone B retry <3s & shield break, Zone C air-burst gap & fall recovery, Zone D elite takedown & extraction, standalone training challenge")
	gs.start_new_chapter(false)
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(2)
	quit()
