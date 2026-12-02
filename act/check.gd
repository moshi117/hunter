extends Node

const Moves = preload("moves.gd")
var arena: Node3D
var measure := false
var chapter_handoff := false
var directory := ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--act-capture="):
			directory = arg.trim_prefix("--act-capture=")
	await get_tree().physics_frame
	if measure:
		await benchmark()
	else:
		await exercise()

func require(predicate: bool, detail: String) -> bool:
	if predicate:
		return true
	printerr("ACT_CHECK_FAILED: " + detail)
	get_tree().quit(1)
	return false

func ticks(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func wait_for(predicate: Callable, duration: int = 90) -> bool:
	for i in range(duration):
		if predicate.call():
			return true
		await get_tree().physics_frame
	return false

func capture(name: String) -> void:
	if directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(directory.path_join(name + ".png"))

func exercise() -> void:
	arena.override_control = true
	for enemy in arena.opponents:
		enemy.set_physics_process(false)
	var player: CharacterBody3D = arena.fighter
	var first: CharacterBody3D = arena.opponents[0]
	if not require(is_instance_valid(player.weapon) and not player.weapon.visible, "initial unarmed weapon visibility"):
		return
	player.position = Vector3(-8.6, 0.035, 2.1)
	player.aim = Vector3.FORWARD
	first.position = Vector3(-8.6, 0.035, 0.57)
	first.health = 110
	first.maximum = 110
	arena.set_lock(first)
	await ticks(8)
	await capture("ACT-Training")
	player.request_attack()
	if not require(await wait_for(func() -> bool: return first.health == 94), "first strike causes 16 damage"):
		return
	if not require(player.hitstop > 0.0 and arena.hit_count == 1, "hit stop and count on contact"):
		return
	await capture("ACT-Impact")
	player.request_attack()
	if not require(await wait_for(func() -> bool: return first.health == 74), "queued second strike"):
		return
	await ticks(5)
	player.request_attack()
	if not require(await wait_for(func() -> bool: return first.health == 42), "queued third strike"):
		return
	await ticks(37)
	player.switch_style(1)
	if not require(player.style == 1 and player.weapon.visible, "training staff can be equipped"):
		return
	player.position = Vector3(-8.5, 0.031, 2.7)
	player.velocity = Vector3.ZERO
	first.position = Vector3(-8.5, 0.031, -0.18)
	player.request_attack()
	if not require(await wait_for(func() -> bool: return first.health == 25), "staff hits at long range"):
		return
	var health_before: int = player.health
	if not require(player.request_dash() and not player.take_damage(10, Vector3.RIGHT), "dodge cancels recovery and ignores damage"):
		return
	if not require(player.health == health_before, "health unaffected while dodging"):
		return
	arena.toggle_pause()
	if not require(arena.halted and is_instance_valid(arena.hud.modal), "pause opens modal"):
		return
	arena.toggle_pause()
	if not require(not arena.halted and not is_instance_valid(arena.hud.modal), "pause resumes and restores control"):
		return
	await ticks(27)
	for enemy in arena.opponents:
		enemy.position = player.position + Vector3.FORWARD
	arena.resolve_swing(Moves.MOVES[1][2].merged({"damage": 150}, true), Vector3.FORWARD)
	if not require(arena.phase == 1 and arena.active_count() == 0, "phase opens on final opponent defeat"):
		return
	player.position = Vector3(-3.22, 0.031, -1.8)
	player.velocity = Vector3.ZERO
	player.desire = Vector3.ZERO
	await ticks(8)
	player.desire = Vector3.RIGHT
	player.request_jump()
	if not require(await wait_for(func() -> bool: return player.global_position.y > 0.3), "player jumps off real collision floor"):
		return
	if not require(not player.request_dash() and not player.is_air_burst, "ordinary fighter cannot air boost"):
		return
	await capture("ACT-Walkway")
	if not require(await wait_for(func() -> bool: return player.global_position.x > 4.85 and player.is_on_floor(), 120), "the service walkway connects both platforms"):
		return
	player.desire = Vector3.ZERO
	arena.finish()
	if not require(arena.outcome and is_instance_valid(arena.hud.modal), "finish prompt closes the gameplay loop"):
		return
	print("ACT_CHECK_OK: first, queued and finishing attacks; staff reach; dodge immunity; pause; normal jump and walkway; results")
	if chapter_handoff:
		arena.leave()
	else:
		get_tree().quit()

func benchmark() -> void:
	await get_tree().create_timer(1.7).timeout
	await RenderingServer.frame_post_draw
	var pixels := get_viewport().get_texture().get_image().get_size()
	await get_tree().create_timer(0.18).timeout
	var first := Time.get_ticks_usec()
	var previous := first
	var samples: Array[float] = []
	var actor: CharacterBody3D = arena.fighter
	var last_attack := 0
	var iterations := 0
	arena.override_control = true
	arena.set_lock(arena.closest())
	while previous - first < 7800000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var time := (now - first) / 1000000.0
		var raw_move := Vector3(sin(time * 1.95) * 0.51, 0.0, -0.37 * cos(time * 0.91))
		actor.desire = raw_move
		if now - last_attack > 360000:
			iterations += 1
			if arena.active_count() == 0:
				for enemy in arena.opponents:
					enemy.active = true
					enemy.health = enemy.maximum
					enemy.position = actor.position + Vector3.FORWARD * 2.0
			if not is_instance_valid(arena.locked):
				arena.set_lock(arena.closest())
			if iterations == 10:
				actor.switch_style(1)
			actor.request_attack(iterations % 4 == 0)
			last_attack = now
		samples.append((now - previous) / 1000.0)
		previous = now
	samples.sort()
	var result := {"gpu": RenderingServer.get_video_adapter_name(),
		"width": pixels.x, "height": pixels.y,
		"fps": snappedf(samples.size() * 1000000.0 / (previous - first), 0.01),
		"p99_ms": samples[ceili(samples.size() * 0.99) - 1]}
	print("ACT_BENCHMARK " + JSON.stringify(result))
	get_tree().quit()
