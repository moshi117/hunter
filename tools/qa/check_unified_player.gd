extends SceneTree

var PlayerScene: PackedScene
var PlayerScript: GDScript
var OpponentScript: GDScript
var LockOnScript: GDScript
var Moves: GDScript

func _initialize() -> void:
	call_deferred("_run_all")

func tick(frames: int) -> void:
	for i in range(frames):
		await physics_frame

func until(predicate: Callable, frames: int = 120) -> bool:
	for i in range(frames):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("UNIFIED_PLAYER_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func _send_action(target_node: Node, action_name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = true
	target_node._unhandled_input(ev)

func _test_fighter_state_and_modes() -> bool:
	var gs := root.get_node("GameSession")
	var prev_mission: bool = gs.mission

	var arena_root := Node3D.new()
	root.add_child(arena_root)

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(50.0, 1.0, 50.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	arena_root.add_child(floor_body)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.4, 6.0)
	arena_root.add_child(cam)
	cam.look_at(Vector3(0.0, 1.0, -1.0))
	cam.current = true

	# 1. Verify dark_outfit_override = 0, 1, -1
	gs.mission = true
	var p_casual := PlayerScene.instantiate() as CharacterBody3D
	p_casual.dark_outfit_override = 0
	p_casual.set_mode(PlayerScript.Mode.ROAM)
	arena_root.add_child(p_casual)
	await tick(2)
	if not expect(not p_casual.figure.dark_outfit, "dark_outfit_override=0 forces white coat even when GameSession.mission is true"):
		gs.mission = prev_mission
		return false

	gs.mission = false
	p_casual.dark_outfit_override = 1
	await tick(1)
	if not expect(p_casual.figure.dark_outfit, "dark_outfit_override=1 forces dark outfit even when GameSession.mission is false"):
		gs.mission = prev_mission
		return false
	p_casual.dark_outfit_override = -1
	await tick(1)
	if not expect(not p_casual.figure.dark_outfit, "dark_outfit_override=-1 follows GameSession.mission"):
		gs.mission = prev_mission
		return false
	gs.mission = prev_mission

	# 2. Verify Mode.ROAM speeds, animations, weapon hidden, combat actions disabled
	if not expect(p_casual.current_mode == PlayerScript.Mode.ROAM and not p_casual.weapon.visible, "Mode.ROAM hides weapon"):
		return false
	if not expect(p_casual.current_state == PlayerScript.State.GROUND, "Mode.ROAM grounded starts in State.GROUND"):
		return false
	p_casual.switch_style(1)
	p_casual.request_attack(false)
	p_casual.request_jump()
	var dash_roam: bool = p_casual.request_dash()
	await tick(3)
	if not expect(not dash_roam and not p_casual.weapon.visible and p_casual.attack.is_empty() and p_casual.current_state == PlayerScript.State.GROUND, "Mode.ROAM blocks style/attack/jump/dash"):
		return false

	p_casual.desire = Vector3.FORWARD
	p_casual.sprint_held = false
	await tick(18)
	var walk_speed := Vector2(p_casual.velocity.x, p_casual.velocity.z).length()
	var firefly: bool = p_casual.figure.firefly_model_loaded
	var expected_walk := 0.92 if firefly else 3.78
	if not expect(absf(walk_speed - expected_walk) < 0.1 and p_casual.figure.current == "Walk", "Mode.ROAM walks at %.2f m/s with the Walk clip (got %.2f, %s)" % [expected_walk, walk_speed, p_casual.figure.current]):
		return false
	if firefly:
		var clips: AnimationPlayer = p_casual.figure.animations
		if not expect(clips.get_animation(&"Walk").length > .85 and clips.get_animation(&"Run").length < .7,
				"Firefly has an independent, slower two-step Walk cycle"):
			return false
		if not expect(is_equal_approx(p_casual.figure.roam_step_distance(false), 0.49),
				"Firefly's stroll targets a 49 cm step during ground contact"):
			return false

	p_casual.sprint_held = true
	await tick(18)
	var run_speed := Vector2(p_casual.velocity.x, p_casual.velocity.z).length()
	var expected_run := 5.25 if firefly else 6.3
	if not expect(absf(run_speed - expected_run) < 0.1 and p_casual.figure.current == "Run",
			"Mode.ROAM sprints at %.2f m/s with Run clip (got %.2f, %s)" % [expected_run, run_speed, p_casual.figure.current]):
		return false

	p_casual.sprint_held = false
	await tick(25)
	walk_speed = Vector2(p_casual.velocity.x, p_casual.velocity.z).length()
	if not expect(absf(walk_speed - expected_walk) < 0.1 and p_casual.figure.current == "Walk",
			"releasing sprint while moving returns to the independent Walk clip"):
		return false
	p_casual.desire = Vector3.ZERO
	await tick(20)
	if not expect(p_casual.figure.current == "Idle", "Mode.ROAM stopping plays Idle"):
		return false

	# 3. Verify Mode.COMBAT explicit state machine across GROUND, AIR, ATTACK, DODGE, STAGGER
	p_casual.set_mode(PlayerScript.Mode.COMBAT)
	if not expect(p_casual.current_mode == PlayerScript.Mode.COMBAT and p_casual.current_state == PlayerScript.State.GROUND, "set_mode(COMBAT) enters Mode.COMBAT in State.GROUND"):
		return false

	p_casual.request_attack(false)
	if not expect(await until(func() -> bool: return p_casual.current_state == PlayerScript.State.ATTACK, 30), "attack transitions current_state to State.ATTACK"):
		return false
	if not expect(await until(func() -> bool: return p_casual.current_state == PlayerScript.State.GROUND, 60), "attack completion returns current_state to State.GROUND"):
		return false

	p_casual.desire = Vector3.RIGHT
	if not expect(p_casual.request_dash() and p_casual.current_state == PlayerScript.State.DODGE, "dodge transitions current_state to State.DODGE"):
		return false
	p_casual.desire = Vector3.ZERO
	if not expect(await until(func() -> bool: return p_casual.current_state == PlayerScript.State.GROUND, 60), "dodge completion returns current_state to State.GROUND"):
		return false

	await tick(15)
	p_casual.request_jump()
	if not expect(p_casual.current_state == PlayerScript.State.AIR, "jump transitions current_state to State.AIR"):
		return false
	await tick(4)
	if not expect(not p_casual.request_dash() and not p_casual.is_air_burst and p_casual.current_state == PlayerScript.State.AIR, "ordinary airborne dash leaves State.AIR intact"):
		return false
	if not expect(await until(func() -> bool: return p_casual.is_on_floor() and p_casual.current_state == PlayerScript.State.GROUND, 90), "landing returns current_state to State.GROUND"):
		return false

	await tick(20)
	if not expect(p_casual.take_damage(10, Vector3.BACK) and p_casual.current_state == PlayerScript.State.STAGGER, "take_damage transitions current_state to State.STAGGER"):
		return false
	if not expect(await until(func() -> bool: return p_casual.current_state == PlayerScript.State.GROUND, 45), "stagger recovery returns current_state to State.GROUND"):
		return false

	# 4. Verify LockOnController front-priority, cyclic switching, and defeat auto-handoff
	p_casual.position = Vector3.ZERO
	p_casual.velocity = Vector3.ZERO
	p_casual.aim = Vector3.FORWARD

	var opp_front: CharacterBody3D = OpponentScript.new()
	opp_front.position = Vector3(0.0, 0.0, -4.0)
	opp_front.destination = p_casual
	opp_front.engaged = false
	arena_root.add_child(opp_front)

	var opp_left: CharacterBody3D = OpponentScript.new()
	opp_left.position = Vector3(-4.0, 0.0, 0.0)
	opp_left.destination = p_casual
	opp_left.engaged = false
	arena_root.add_child(opp_left)

	var opp_back: CharacterBody3D = OpponentScript.new()
	opp_back.position = Vector3(0.0, 0.0, 2.5)
	opp_back.destination = p_casual
	opp_back.engaged = false
	arena_root.add_child(opp_back)

	var targets: Array[CharacterBody3D] = [opp_front, opp_left, opp_back]
	var lock: RefCounted = LockOnScript.new()
	lock.configure(p_casual, cam, targets)
	await tick(2)

	var acquired: CharacterBody3D = lock.acquire_lock(0.0)
	if not expect(acquired == opp_front, "LockOnController.acquire_lock prioritizes forward in-view target over closer rear target"):
		return false

	lock.set_lock(acquired)
	if not expect(lock.locked == opp_front and opp_front.lock_indicator.visible and p_casual.target == opp_front, "set_lock updates indicator and fighter.target"):
		return false

	var order: Array[CharacterBody3D] = [lock.locked]
	for _i in range(3):
		lock.cycle_lock(0.0)
		order.append(lock.locked)
	if not expect(order[1] == opp_left and order[2] == opp_back and order[3] == opp_front, "cycle_lock steps deterministically around all active targets and wraps"):
		return false

	lock.set_lock(opp_front)
	opp_front.hurt({"damage": 999, "push": 0.0, "stop": 0.0}, Vector3.FORWARD)
	lock.on_target_defeated(opp_front)
	if not expect(is_instance_valid(lock.locked) and lock.locked != opp_front and lock.locked.active, "defeating locked target automatically hands off lock to living opponent"):
		return false

	arena_root.queue_free()
	await tick(2)
	return true

func _test_district_seamless_combat() -> bool:
	change_scene_to_file("res://district.tscn")
	await scene_changed
	await tick(3)

	var dist := current_scene
	dist.override_control = true
	if not expect(is_instance_valid(dist.puppet) and dist.puppet is CharacterBody3D, "district uses CharacterBody3D unified player"):
		return false
	if not expect(dist.puppet.current_mode == PlayerScript.Mode.ROAM and dist.puppet.dark_outfit_override == 0 and not dist.puppet.figure.dark_outfit, "district starts in civilian roam without activating the armor"):
		return false
	if not expect(not dist.puppet.weapon.visible and not dist.combat_active, "district hides weapon and starts outside combat"):
		return false

	# 东侧立体橱窗使用真实碰撞面。允许两种外观各按自己的速度走到窗前。
	var start := Vector3(9.6, 0.0, 3.3)
	var ray := PhysicsRayQueryParameters3D.create(start + Vector3.UP * 0.85, Vector3(14.0, 0.85, 3.3), 1)
	var wall: Dictionary = dist.puppet.get_world_3d().direct_space_state.intersect_ray(ray)
	if not expect(not wall.is_empty() and wall["collider"] is StaticBody3D
			and wall["normal"].dot(Vector3.LEFT) > 0.99 and wall["position"].x > 10.2,
			"district east storefront has a real, road-facing collision boundary"):
		return false
	var capsule: CapsuleShape3D
	for child in dist.puppet.find_children("*", "CollisionShape3D", false, false):
		if child.shape is CapsuleShape3D:
			capsule = child.shape
			break
	if not expect(capsule != null, "district has a player capsule for the storefront collision"):
		return false
	var contact_x: float = wall["position"].x - capsule.radius
	dist.puppet.position = start
	dist.puppet.velocity = Vector3.ZERO
	dist.puppet.desire = Vector3.RIGHT
	if not expect(await until(func() -> bool: return dist.puppet.position.x >= contact_x - 0.08, 360),
			"civilian walking reaches the east storefront"):
		return false
	await tick(30)
	dist.puppet.desire = Vector3.ZERO
	if not expect(absf(dist.puppet.position.x - contact_x) < 0.08,
			"district storefront stops the driven capsule against the measured surface (actual %.3f, expected %.3f)" % [dist.puppet.position.x, contact_x]):
		return false

	# Real ground height difference between sidewalk (0.0) and asphalt road (-0.195)
	dist.puppet.position = Vector3(-3.8, 0.5, 3.3)
	dist.puppet.velocity = Vector3.ZERO
	await tick(25)
	if not expect(dist.puppet.is_on_floor() and absf(dist.puppet.position.y - (-0.195)) < 0.05, "district road StaticBody3D supports player at road elevation y=-0.195 (got %.3f)" % dist.puppet.position.y):
		return false

	# Confirm auto-triggered street mock-combat pads are removed
	if not expect(dist.get_node_or_null("PracticeTrigger") == null and dist.get_node_or_null("WestParkCombatTrigger") == null, "street mock-combat floor pads removed from district"):
		return false

	# Trigger seamless Mode.ROAM -> Mode.COMBAT transition without scene change
	dist._begin_open_combat("test", "街头遭遇战", null, Rect2(1.4, -42.5, 8.4, 14.5), -3.2, [
		{"pos": Vector3(5.8, 0.05, -38.0), "behavior": OpponentScript.STRIKER, "heading": Vector3.BACK},
		{"pos": Vector3(7.4, 0.05, -38.0), "behavior": OpponentScript.GUARD, "heading": Vector3.BACK},
	])
	await tick(2)

	if not expect(current_scene == dist and dist.combat_active, "seamless combat keeps exact same district scene instance"):
		return false
	if not expect(dist.puppet.current_mode == PlayerScript.Mode.COMBAT and dist.combat_opponents.size() == 2, "seamless combat switches to Mode.COMBAT and spawns 2 opponents"):
		return false
	if not expect(is_instance_valid(dist.combat_hud) and dist.combat_hud.visible, "seamless combat displays compact combat HUD"):
		return false

	# Test lock_on, cycle_lock, staff equip and real attack in district
	for g in dist.combat_opponents:
		g.can_start = false
	dist.puppet.position = Vector3(6.5, 0.05, -36.5)
	dist.combat_opponents[0].position = Vector3(5.8, 0.05, -38.0)
	dist.combat_opponents[1].position = Vector3(7.4, 0.05, -38.0)
	dist.yaw = 0.0
	await tick(3)

	_send_action(dist, "lock_on")
	await tick(2)
	if not expect(is_instance_valid(dist.lock_controller.locked), "lock_on works inside district seamless combat"):
		return false
	var first_locked: Node = dist.lock_controller.locked
	_send_action(dist, "cycle_lock")
	await tick(2)
	if not expect(is_instance_valid(dist.lock_controller.locked) and dist.lock_controller.locked != first_locked, "cycle_lock switches target inside district seamless combat"):
		return false

	_send_action(dist, "style_staff")
	await tick(2)
	if not expect(dist.puppet.style == 1 and dist.puppet.weapon.visible, "style_staff equips weapon during district seamless combat"):
		return false

	var hp_before: int = dist.lock_controller.locked.health
	_send_action(dist, "attack_light")
	if not expect(await until(func() -> bool: return dist.lock_controller.locked.health < hp_before, 45), "combat attack damages locked opponent in district"):
		return false

	# Defeat all opponents and verify seamless return to Mode.ROAM
	await tick(32)
	for g in dist.combat_opponents:
		if is_instance_valid(g) and g.active:
			g.position = dist.puppet.position + Vector3.FORWARD
	dist.resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.FORWARD)
	await tick(2)

	if not expect(current_scene == dist, "defeating all opponents keeps exact same district scene instance"):
		return false
	if not expect(not dist.combat_active and dist.puppet.current_mode == PlayerScript.Mode.ROAM, "defeating all opponents switches back to Mode.ROAM"):
		return false
	if not expect(not dist.puppet.weapon.visible and not is_instance_valid(dist.combat_hud), "returning to Mode.ROAM hides weapon and cleans up combat HUD"):
		return false

	# Verify street notice interaction still works after returning to ROAM
	dist.puppet.position = dist.NOTICE_POINT + Vector3(0.8, 0.0, 0.8)
	dist.puppet.velocity = Vector3.ZERO
	await tick(3)
	_send_action(dist, "interact")
	await tick(2)
	if not expect(dist.reading and is_instance_valid(dist.dialogue), "street notice interaction works after seamless combat"):
		return false
	_send_action(dist, "interact")
	await tick(2)
	if not expect(not dist.reading, "street dialogue closes cleanly"):
		return false
	return true

func _run_all() -> void:
	PlayerScene = load("res://act/player.tscn")
	PlayerScript = load("res://act/fighter.gd")
	OpponentScript = load("res://act/opponent.gd")
	LockOnScript = load("res://act/lock_on_controller.gd")
	Moves = load("res://act/moves.gd")
	if not await _test_fighter_state_and_modes():
		return
	if not await _test_district_seamless_combat():
		return
	print("UNIFIED_PLAYER_CHECK_OK: fighter state/mode machine, outfit override, LockOnController front-priority/cycle/defeat-handoff, district real collision & seamless roam->combat->roam loop")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(2)
	quit()
