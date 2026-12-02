extends SceneTree

const Moves = preload("res://act/moves.gd")
var arena: Node3D
var hero: CharacterBody3D
var foe: CharacterBody3D
var strikes: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("test_actions")

func press(action_name: String) -> void:
	if not verify(InputMap.has_action(action_name), "InputMap registers " + action_name):
		return
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = true
	arena._unhandled_input(event)

func tick(frames: int) -> void:
	for i in range(frames):
		await physics_frame

func until(predicate: Callable, frames: int = 95) -> bool:
	for i in range(frames):
		if predicate.call():
			return true
		await physics_frame
	return false

func verify(success: bool, detail: String) -> bool:
	if not success:
		printerr("MOVE_CHECK_FAILED: %s, clip: %s; hits: %d; hero: %s, target: %s" %
			[detail, hero.figure.current, strikes.size(), hero.position, foe.position])
		quit(1)
	return success

func reset_positions() -> void:
	hero.position = Vector3(-9.0, 0.025, 2.1)
	hero.velocity = Vector3.ZERO
	hero.desire = Vector3.ZERO
	foe.position = Vector3(-9.0, 0.025, 0.65)
	foe.velocity = Vector3.ZERO
	foe.momentum = Vector3.ZERO
	arena.set_lock(foe)
	await tick(12)

func observe(move: Dictionary, _direction: Vector3) -> void:
	strikes.append({"clip": move.get("clip", ""), "ground": hero.is_on_floor(), "hp": foe.health})

func verify_air_pair(style_action: String, first_clip: String, second_clip: String) -> bool:
	await tick(55)
	await reset_positions()
	press(style_action)
	hero.position.y = 3.1
	foe.position.y = 3.1
	await tick(4)
	var health_before: int = foe.health
	press("attack_light")
	if not await until(func() -> bool: return not strikes.is_empty() and strikes[-1].clip == first_clip and strikes[-1].hp < health_before):
		return false
	var first_health: int = foe.health
	press("attack_light")
	return await until(func() -> bool: return strikes[-1].clip == second_clip and strikes[-1].hp < first_health)

func test_actions() -> void:
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	arena = current_scene
	arena.override_control = true
	hero = arena.fighter
	foe = arena.opponents[0]
	for enemy in arena.opponents:
		enemy.can_start = false
		if enemy != foe:
			enemy.set_physics_process(false)
	foe.health = 500
	foe.maximum = 500
	hero.swing_hit.connect(observe)
	var clips: PackedStringArray = hero.figure.animations.get_animation_list()
	var extra := 2 if hero.figure.firefly_model_loaded else 0
	if hero.figure.firefly_run_transitions:
		var transitions := ["RunStart"]
		var phase_count := int(hero.figure.FireflyMotion.data["phase_count"]) if hero.figure.firefly_run_pivots else 4
		for index in phase_count:
			transitions.append("RunStop%d" % index)
			if hero.figure.firefly_run_pivots:
				transitions.append_array(["RunPivot%dL" % index, "RunPivot%dR" % index])
		for transition in transitions:
			if not verify(transition in clips, "the local sprint transitions load"):
				return
			extra += 1
	if not verify(clips.size() == 32 + extra, "the 32 combat clips and local animation clips load"):
		return
	for style in Moves.SPECIAL:
		for move in style.values():
			if not verify(move["clip"] in clips, "special move has a unique playable clip"):
				return
	await reset_positions()
	press("attack_heavy")
	if not verify(await until(func() -> bool: return hero.jump_cancel), "launcher hits and grants jump cancel"):
		return
	if not verify(foe.velocity.y > 0.0, "launcher physically lifts the foe"):
		return
	press("jump")
	if not verify(await until(func() -> bool: return hero.position.y > 0.35), "jump follows directly during launcher recovery"):
		return
	press("attack_light")
	if not verify(await until(func() -> bool: return strikes.any(func(hit: Dictionary) -> bool: return hit.clip == "AirKnee")), "air attack plays and resolves"):
		return
	if not verify(strikes[-1].hp < strikes[0].hp, "air knee damages the launched foe"):
		return
	press("attack_heavy")
	if not verify(await until(func() -> bool: return strikes.any(func(hit: Dictionary) -> bool: return hit.clip == "DiveElbow")), "air heavy resolves"):
		return
	if not verify(strikes[-1].ground and hero.figure.current == "DiveElbowLand", "dive only hits at landing"):
		return
	await tick(42)
	await reset_positions()
	press("attack_light")
	if not verify(await until(func() -> bool: return hero.resolved and hero.combo == 0), "normal light starts combo"):
		return
	press("attack_heavy")
	if not verify(await until(func() -> bool: return hero.figure.current == "Roundhouse"), "unarmed light plus heavy branches into a kick"):
		return
	await tick(45)
	press("style_staff")
	await reset_positions()
	press("attack_heavy")
	if not verify(await until(func() -> bool: return strikes.any(func(hit: Dictionary) -> bool: return hit.clip == "LowSweep")), "staff neutral heavy uses a wide sweep"):
		return
	if not verify(foe.stagger >= 0.58, "staff sweep has distinct interrupt time"):
		return
	await tick(47)
	await reset_positions()
	hero.desire = Vector3.RIGHT
	press("dash")
	if not verify(await until(func() -> bool: return hero.figure.current == "DodgeRight"), "right dodge uses its own clip"):
		return
	press("attack_light")
	if not verify(await until(func() -> bool: return hero.figure.current == "StaffReturn"), "attack buffered during dodge uses a separate follow-up"):
		return
	await tick(38)
	hero.position = Vector3(0.0, 1.05, 3.2)
	hero.velocity = Vector3.ZERO
	hero.desire = Vector3.ZERO
	hero.can_air_burst = false
	hero.aerial_chain = 2
	await tick(3)
	press("attack_heavy")
	if not verify(await until(func() -> bool: return hero.figure.current == "StaffPlunge"), "dive starts over gap"):
		return
	var contacts := strikes.size()
	press("attack_light")
	if not verify(await until(func() -> bool: return hero.position.x < -7.0), "fall restores platform"):
		return
	await tick(6)
	if not verify(hero.attack.is_empty() and hero.attack_buffer <= 0.0 and hero.aerial_chain == 0 and hero.can_air_burst and contacts == strikes.size(),
			"respawn clears dive and attack queue without a false landing hit"):
		return
	hero.position = Vector3(-12.1, 2.2, 4.3)
	hero.velocity = Vector3.ZERO
	await tick(3)
	hero.desire = Vector3.RIGHT
	if not verify(not hero.is_on_floor() and not hero.request_dash() and not hero.is_air_burst, "normal form rejects airborne dash"):
		return
	hero.desire = Vector3.ZERO
	if not verify(await verify_air_pair("style_unarmed", "AirKnee", "AirKick"), "unarmed two-hit air chain"):
		return
	if not verify(await verify_air_pair("style_staff", "AirStaffThrust", "AirStaffSpin"), "staff two-hit air chain"):
		return
	await tick(65)
	await tick(55)
	await reset_positions()
	press("style_unarmed")
	foe.health = 10
	press("attack_heavy")
	if not verify(await until(func() -> bool: return not foe.active), "launcher defeats the locked foe"):
		return
	if not verify(is_instance_valid(arena.locked) and arena.locked != foe and arena.locked.active and hero.target == arena.locked,
			"defeated target immediately hands off to another living opponent"):
		return
	print("MOVE_CHECK_OK: 32 clips; launcher, aerial and landing hits; branches, sweep and evade counter; fall reset, no ordinary air dash and lock handoff")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(3)
	quit()
