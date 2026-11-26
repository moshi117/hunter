extends SceneTree

const Archetype = preload("res://act/enemy_archetype.gd")
const TokenManager = preload("res://act/attack_token_manager.gd")
const Moves = preload("res://act/moves.gd")
const OpponentScript = preload("res://act/opponent.gd")

var arena: Node3D
var player: CharacterBody3D

func _initialize() -> void:
	call_deferred("exercise")

func tick(frames: int) -> void:
	for i in range(frames):
		await physics_frame

func until(predicate: Callable, max_frames: int = 120) -> bool:
	for i in range(max_frames):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("ENEMY_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func press(action_name: String) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	arena._unhandled_input(event)

func _isolate_all_opponents() -> void:
	for g in arena.opponents:
		g.active = false
		g.set_physics_process(false)
		g.position = Vector3(-14.0, 0.05, -6.0)
	arena.clear_transient_combat_objects()

func _spawn_test_enemy(kind: int, pos: Vector3, heading: Vector3 = Vector3.BACK) -> CharacterBody3D:
	var g: CharacterBody3D = arena.add_guard(pos, kind, heading)
	g.engaged = true
	g.configure_bounds(false, Rect2())
	return g

func _reset_player(pos: Vector3, aim_dir: Vector3 = Vector3.FORWARD) -> void:
	player.recover_platform(pos)
	player.velocity.y = -6.0
	player.move_and_slide()
	player.velocity = Vector3.ZERO
	player.health = player.MAX_HEALTH
	player.invulnerable = 0.0
	player.controls_enabled = true
	player.aim = aim_dir.normalized()
	player.switch_style(0)

func _test_striker_and_guard() -> bool:
	_isolate_all_opponents()
	# 1) STRIKER baseline
	var striker := _spawn_test_enemy(OpponentScript.STRIKER, Vector3(-9.0, 0.045, 0.6), Vector3.BACK)
	striker.can_start = false
	_reset_player(Vector3(-9.0, 0.045, 2.0), Vector3.FORWARD)
	arena.set_lock(striker)
	await tick(4)
	if not expect(striker.maximum == 56 and is_equal_approx(float(striker.spec["move_speed"]), 2.85), "STRIKER keeps baseline HP 56 and speed 2.85"):
		return false
	arena.resolve_swing(Moves.MOVES[0][0], Vector3.FORWARD)
	if not expect(striker.health == 40 and striker.stagger > 0.0, "STRIKER takes full 16 damage and staggers from light 1"):
		return false
	striker.active = false
	striker.set_physics_process(false)

	# 2) GUARD shield block vs breaks
	var guard := _spawn_test_enemy(OpponentScript.GUARD, Vector3(-9.0, 0.045, 0.6), Vector3.BACK)
	guard.can_start = false
	guard.prep = 0.50
	_reset_player(Vector3(-9.0, 0.045, 2.0), Vector3.FORWARD)
	arena.set_lock(guard)
	await tick(2)
	arena.resolve_swing(Moves.MOVES[0][0], Vector3.FORWARD)
	if not expect(guard.health == 73 and guard.stagger == 0.0 and guard.prep > 0.0, "GUARD front blocks light attack (~30% dmg, no stagger, keeps charging)"):
		return false
	if not expect(arena.hud.flash_label.text == "正面格挡", "GUARD block shows正面格挡 message"):
		return false

	# Launcher breaks shield
	arena.resolve_swing(Moves.SPECIAL[0]["heavy"], Vector3.FORWARD)
	if not expect(guard.health == 55 and guard.stagger > 0.0 and guard.velocity.y > 0.0 and guard.prep == 0.0, "launcher breaks GUARD shield with full dmg and lift"):
		return false
	await tick(35)
	guard.stagger = 0.0
	guard.momentum = Vector3.ZERO
	guard.position = Vector3(-9.0, 0.045, 0.6)
	guard.heading = Vector3.BACK

	# Backstab breaks shield
	_reset_player(Vector3(-9.0, 0.045, -0.8), Vector3.BACK)
	await tick(2)
	var hp_before: int = guard.health
	arena.resolve_swing(Moves.MOVES[0][0], Vector3.BACK)
	if not expect(guard.health == hp_before - 16 and guard.stagger > 0.0, "backstab breaks GUARD shield for full 16 damage"):
		return false
	guard.active = false
	guard.set_physics_process(false)
	return true

func _test_ranged() -> bool:
	_isolate_all_opponents()
	var ranged := _spawn_test_enemy(OpponentScript.RANGED, Vector3(-9.0, 0.045, -2.0), Vector3.BACK)
	# Test distance backing away when player is too close (< 5.5m)
	ranged.can_start = false
	_reset_player(Vector3(-9.0, 0.045, 1.0), Vector3.FORWARD)
	var initial_dist := ranged.global_position.distance_to(player.global_position)
	await tick(25)
	var after_dist := ranged.global_position.distance_to(player.global_position)
	if not expect(after_dist > initial_dist + 0.35, "RANGED backs away when player is too close (%.2f -> %.2f)" % [initial_dist, after_dist]):
		return false

	# Test mid-range charging with laser warning & projectile hit
	ranged.position = Vector3(-9.0, 0.045, -3.5)
	ranged.velocity = Vector3.ZERO
	_reset_player(Vector3(-9.0, 0.045, 3.5), Vector3.FORWARD)
	ranged.can_start = true
	ranged.cooldown = 0.0
	if not expect(await until(func() -> bool: return ranged.prep > 0.0, 40), "RANGED starts charging at 7m"):
		return false
	if not expect(is_instance_valid(ranged.laser_line) and ranged.laser_line.visible and ranged.warning.visible, "RANGED shows laser and warning during windup"):
		return false
	var hp_before: int = player.health
	if not expect(await until(func() -> bool: return player.health < hp_before, 120), "RANGED projectile hits unobstructed player"):
		return false

	# Test crate blocks RANGED projectile
	player.health = player.MAX_HEALTH
	player.invulnerable = 0.0
	ranged.position = Vector3(-11.2, 0.045, -6.3)
	ranged.cooldown = 0.0
	_reset_player(Vector3(-14.6, 0.045, -6.3), Vector3.RIGHT)
	if not expect(await until(func() -> bool: return ranged.prep > 0.0, 40), "RANGED starts charging across crate"):
		return false
	if not expect(await until(func() -> bool: return ranged.prep <= 0.0 and ranged.cooldown > 0.0, 90), "RANGED fires toward crate"):
		return false
	await tick(30)
	if not expect(player.health == player.MAX_HEALTH, "terrain crate blocks RANGED electric bolt"):
		return false

	# Test jump + air burst closing in interrupts RANGED
	ranged.position = Vector3(-9.0, 0.045, -4.0)
	ranged.cooldown = 0.0
	ranged.prep = 0.0
	_reset_player(Vector3(-9.0, 0.045, 4.5), Vector3.FORWARD)
	arena.set_lock(ranged)
	if not expect(await until(func() -> bool: return ranged.prep > 0.0, 40), "RANGED enters windup for interrupt test"):
		return false
	player.request_jump()
	await tick(8)
	player.desire = Vector3.FORWARD
	if not expect(player.request_dash() and player.is_air_burst, "player air bursts toward RANGED"):
		return false
	await tick(12)
	player.desire = Vector3.ZERO
	player.request_attack()
	if not expect(await until(func() -> bool: return ranged.prep == 0.0 and ranged.stagger > 0.0, 50), "jump + air burst interrupts RANGED windup"):
		return false
	ranged.active = false
	ranged.set_physics_process(false)
	return true

func _test_bruiser() -> bool:
	_isolate_all_opponents()
	var bruiser := _spawn_test_enemy(OpponentScript.BRUISER, Vector3(-9.0, 0.045, 0.4), Vector3.BACK)
	if not expect(bruiser.maximum == 115, "BRUISER has 115 max health"):
		return false
	_reset_player(Vector3(-9.0, 0.045, 1.9), Vector3.FORWARD)
	arena.set_lock(bruiser)
	bruiser.cooldown = 0.0
	if not expect(await until(func() -> bool: return bruiser.prep > 0.0, 40), "BRUISER begins super-armor windup"):
		return false
	if not expect(bruiser.has_super_armor(), "BRUISER has super_armor while charging"):
		return false
	var hp_before: int = bruiser.health
	arena.resolve_swing(Moves.MOVES[0][0], Vector3.FORWARD)
	if not expect(bruiser.health == hp_before - 16 and bruiser.prep > 0.0 and bruiser.stagger == 0.0, "BRUISER takes damage from light attack without interrupting charge"):
		return false

	# Reset charge to test dodge counter shattering super armor
	bruiser.prep = 0.70
	bruiser.warning.show()
	var posture_before: float = bruiser.posture
	player.desire = Vector3.FORWARD
	if not expect(player.request_dash(), "player dashes to set up counter"):
		return false
	await tick(3)
	player.desire = Vector3.ZERO
	player.request_attack()
	if not expect(await until(func() -> bool: return bruiser.prep == 0.0 and bruiser.stagger > 0.0, 50), "dodge counter shatters BRUISER super armor"):
		return false
	if not expect(bruiser.posture >= posture_before + 45.0, "dodge counter inflicts heavy posture shock on BRUISER"):
		return false
	bruiser.active = false
	bruiser.set_physics_process(false)
	return true

func _test_elite() -> bool:
	_isolate_all_opponents()
	var elite := _spawn_test_enemy(OpponentScript.ELITE, Vector3(-9.0, 0.045, 0.4), Vector3.BACK)
	if not expect(elite.maximum == 165 and elite.body.scale.y > 1.15, "ELITE has 165 HP and taller visual silhouette"):
		return false
	_reset_player(Vector3(-9.0, 0.045, 2.2), Vector3.FORWARD)
	arena.set_lock(elite)
	elite.cooldown = 0.0
	# Move 0: super-armor heavy melee
	if not expect(await until(func() -> bool: return elite.prep > 0.0, 40), "ELITE starts Move 0 (heavy melee)"):
		return false
	if not expect(elite.attack_index == 0 and elite.has_super_armor(), "ELITE Move 0 grants super armor"):
		return false
	# Evade out of range so player doesn't die, let Move 0 finish
	player.position = Vector3(-9.0, 0.045, 5.8)
	if not expect(await until(func() -> bool: return elite.attack_index == 1 and elite.prep <= 0.0, 80), "ELITE rotates to Move 1 after Move 0"):
		return false
	# Move 1: HazardZone
	elite.cooldown = 0.0
	if not expect(await until(func() -> bool: return arena.hazard_zones.size() > 0, 90), "ELITE Move 1 spawns HazardZone"):
		return false
	var zone: Node3D = arena.hazard_zones[0]
	if not expect(is_equal_approx(zone.delay, 0.90), "HazardZone uses ~0.9s warning delay"):
		return false
	# Move player inside zone to verify eruption damage
	player.position = Vector3(zone.global_position.x, 0.045, zone.global_position.z)
	player.invulnerable = 0.0
	var hp_before: int = player.health
	if not expect(await until(func() -> bool: return player.health < hp_before, 90), "HazardZone erupts and damages stationary target inside"):
		return false
	elite.active = false
	elite.set_physics_process(false)
	return true

func _test_token_manager() -> bool:
	_isolate_all_opponents()
	arena.override_control = false
	arena.token_manager.reset()
	arena.token_manager.max_concurrent_tokens = 1
	var e1 := _spawn_test_enemy(OpponentScript.STRIKER, Vector3(-9.0, 0.045, 0.8), Vector3.BACK)
	var e2 := _spawn_test_enemy(OpponentScript.STRIKER, Vector3(-8.2, 0.045, 1.0), Vector3.BACK)
	var e3 := _spawn_test_enemy(OpponentScript.GUARD, Vector3(-9.8, 0.045, 1.0), Vector3.BACK)
	_reset_player(Vector3(-9.0, 0.045, 2.0), Vector3.FORWARD)
	player.invulnerable = 10.0

	var max_simultaneous := 0
	var total_starts := 0
	var prev_prepping := [false, false, false]
	var group := [e1, e2, e3]
	for _i in range(110):
		await physics_frame
		var count := 0
		for idx in range(group.size()):
			var g: CharacterBody3D = group[idx]
			var is_prep: bool = g.prep > 0.0
			if is_prep:
				count += 1
				if not prev_prepping[idx]:
					total_starts += 1
			prev_prepping[idx] = is_prep
		max_simultaneous = maxi(max_simultaneous, count)
		if not expect(count <= 1 and arena.token_manager.active_token_count() <= 1, "concurrent windup enemies never exceed max_concurrent_tokens=1 (saw %d)" % count):
			return false
	if not expect(max_simultaneous == 1 and total_starts >= 2, "AttackTokenManager grants sequential attack tokens across multiple enemies (starts=%d)" % total_starts):
		return false
	arena.override_control = true
	for g in group:
		g.active = false
		g.set_physics_process(false)
	return true

func _test_posture_and_takedown() -> bool:
	_isolate_all_opponents()
	var bruiser := _spawn_test_enemy(OpponentScript.BRUISER, Vector3(-9.0, 0.045, 0.4), Vector3.BACK)
	bruiser.can_start = false
	_reset_player(Vector3(-9.0, 0.045, 1.8), Vector3.FORWARD)
	arena.set_lock(bruiser)
	# Build posture up to break
	bruiser.hurt({"damage": 10, "push": 0.5, "stop": 0.0, "posture_damage": 115.0}, Vector3.FORWARD)
	await tick(2)
	if not expect(bruiser.posture_broken and bruiser.broken_timer > 2.5 and bruiser.break_indicator.visible, "filling posture triggers 3.0s posture_broken state with overhead indicator"):
		return false
	if not expect(arena.hud.target_posture.visible and arena.hud.takedown_prompt.visible, "HUD shows posture bar and dynamic interact takedown prompt"):
		return false

	# Trigger takedown via interact input
	var hp_before: int = bruiser.health
	var player_hp_before: int = player.health
	press("interact")
	await tick(2)
	if not expect(arena.takedown_active and not player.controls_enabled, "interact triggers takedown sequence and locks controls"):
		return false
	# Verify complete invulnerability during takedown
	if not expect(not player.take_damage(30, Vector3.LEFT) and player.health == player_hp_before, "player is invulnerable during takedown"):
		return false
	if not expect(await until(func() -> bool: return not arena.takedown_active, 50), "takedown finishes within ~0.45s"):
		return false
	if not expect(bruiser.health <= hp_before - 75 and not bruiser.posture_broken and is_equal_approx(bruiser.posture, 0.0), "takedown deals >=75 damage and resets enemy posture"):
		return false
	if not expect(player.controls_enabled, "takedown restores player controls after completion"):
		return false
	bruiser.active = false
	bruiser.set_physics_process(false)
	return true

func _test_wall_bounce_and_fall() -> bool:
	_isolate_all_opponents()
	# 1) Wall bounce against west wall (x = -16.74)
	var striker := _spawn_test_enemy(OpponentScript.STRIKER, Vector3(-16.1, 0.045, 0.0), Vector3.RIGHT)
	striker.can_start = false
	striker.health = 56
	_reset_player(Vector3(-14.7, 0.045, 0.0), Vector3.LEFT)
	arena.set_lock(striker)
	await tick(2)
	# Strong push (>= 2.0) into the west wall
	arena.resolve_swing(Moves.MOVES[0][2], Vector3.LEFT)
	# Wait for wall bounce to happen
	if not expect(await until(func() -> bool: return striker.momentum.x > 0.5, 30), "strong knockback into wall triggers bounce vector"):
		return false
	# 32 swing + 16 wall bounce = 48 total damage -> 8 HP remaining
	if not expect(striker.health == 8 and striker.posture >= 60.0, "wall bounce inflicts extra 16 damage (hp=%d) and +35 posture (pst=%.1f)" % [striker.health, striker.posture]):
		return false
	if not expect(arena.hud.flash_label.text == "撞墙弹回", "wall bounce shows 撞墙弹回 cue"):
		return false
	striker.active = false
	striker.set_physics_process(false)

	# 2) Fall defeat off dock gap (x around 0.0, between left platform x=-2.1 and right platform x=3.2)
	var guard := _spawn_test_enemy(OpponentScript.GUARD, Vector3(-2.35, 0.045, 0.0), Vector3.LEFT)
	guard.can_start = false
	_reset_player(Vector3(-3.8, 0.045, 0.0), Vector3.RIGHT)
	await tick(2)
	# Push right off the ledge (with guard_break or push>=2.0)
	arena.resolve_swing(Moves.MOVES[0][2], Vector3.RIGHT)
	if not expect(await until(func() -> bool: return not guard.active, 120), "enemy knocked over gap falls below threshold and is defeated"):
		return false
	if not expect(guard.defeat_reason == "fall" and arena.hud.flash_label.text == "坠落淘汰", "fall defeat records defeat_reason='fall' and shows 坠落淘汰"):
		return false
	return true

func exercise() -> void:
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	arena = current_scene
	player = arena.fighter
	arena.override_control = true
	await tick(2)

	if not await _test_striker_and_guard():
		return
	if not await _test_ranged():
		return
	if not await _test_bruiser():
		return
	if not await _test_elite():
		return
	if not await _test_token_manager():
		return
	if not await _test_posture_and_takedown():
		return
	if not await _test_wall_bounce_and_fall():
		return

	print("ENEMY_ARCHETYPE_CHECK_OK: 5 archetypes, shield/super-armor rules, AttackTokenManager, posture break & takedown, wall bounce & fall defeat")
	quit()
