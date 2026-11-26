extends SceneTree

const StageScript = preload("res://act/stage.gd")
const EncounterDefScript = preload("res://act/encounter_def.gd")
const MarkersScript = preload("res://act/stage_markers.gd")
const Moves = preload("res://act/moves.gd")
const OpponentScript = preload("res://act/opponent.gd")

const DOCK_TRAINING := "res://act/data/encounters/dock_training.tres"
const DOCK_MISSION := "res://act/data/encounters/dock_mission.tres"
const COURTYARD_TEST := "res://act/data/encounters/courtyard_test.tres"

func _initialize() -> void:
	call_deferred("exercise")

func tick(count: int) -> void:
	for i in range(count):
		await physics_frame

func until(predicate: Callable, count: int = 120) -> bool:
	for i in range(count):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("ENCOUNTER_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func _collect_stage_snapshot(node: Node, out: Dictionary) -> void:
	if node is WorldEnvironment:
		var env: Environment = node.environment
		out["env"] = {
			"bg_mode": env.background_mode,
			"bg_color": env.background_color,
			"amb_src": env.ambient_light_source,
			"amb_color": env.ambient_light_color,
			"amb_energy": env.ambient_light_energy,
			"fog": env.fog_enabled,
			"fog_color": env.fog_light_color,
			"fog_density": env.fog_density,
		}
	elif node is DirectionalLight3D:
		out["light"] = {
			"rot": node.rotation_degrees,
			"color": node.light_color,
			"energy": node.light_energy,
			"shadow": node.shadow_enabled,
			"shadow_mode": node.directional_shadow_mode,
			"shadow_dist": node.directional_shadow_max_distance,
		}
	elif node is StaticBody3D:
		var shape_node := node.get_child(0) as CollisionShape3D
		var box := shape_node.shape as BoxShape3D
		out["colliders"].append({
			"pos": node.global_position if node.is_inside_tree() else node.position,
			"layer": node.collision_layer,
			"size": box.size,
		})
	elif node is MeshInstance3D and node.name != "finish_marker":
		var mesh := node.mesh as BoxMesh
		var mat := node.material_override as StandardMaterial3D
		out["meshes"].append({
			"pos": node.global_position if node.is_inside_tree() else node.position,
			"size": mesh.size,
			"color": mat.albedo_color,
			"emission": mat.emission_enabled,
			"emission_energy": mat.emission_energy_multiplier if mat.emission_enabled else 0.0,
			"shadow": node.cast_shadow,
		})
	for child in node.get_children():
		_collect_stage_snapshot(child, out)

func _verify_dock_data_and_parity() -> bool:
	var training := load(DOCK_TRAINING) as EncounterDefScript
	var mission := load(DOCK_MISSION) as EncounterDefScript
	if not expect(training != null and mission != null, "dock encounter resources load"):
		return false
	if not expect(training.id == "dock_training" and training.title == "动作训练  /  装卸平台" and not training.is_mission, "dock_training metadata matches"):
		return false
	if not expect(mission.id == "dock_mission" and mission.title == "第十一学区  /  交付前夜" and mission.is_mission, "dock_mission metadata matches"):
		return false
	for def in [training, mission]:
		if not expect(def.spawn_point.is_equal_approx(StageScript.SPAWN), def.id + " spawn matches Stage.SPAWN"):
			return false
		if not expect(def.respawn_point.is_equal_approx(Vector3(-3.55, 0.055, 3.1)), def.id + " respawn matches (-3.55, 0.055, 3.1)"):
			return false
		if not expect(def.two_phase_respawn, def.id + " enables two_phase_respawn"):
			return false
		if not expect(def.exit_point.is_equal_approx(StageScript.EXIT), def.id + " exit matches Stage.EXIT"):
			return false
		if not expect(def.use_enemy_bounds and is_equal_approx(def.enemy_bounds.end.x, -3.1), def.id + " enemy_bounds matches -3.1 upper x"):
			return false
	if not expect(training.enemies.size() == 3 and mission.enemies.size() == 2, "dock enemy counts are 3 for training and 2 for mission"):
		return false
	if not expect(training.enemies[0]["behavior"] == OpponentScript.STRIKER and training.enemies[1]["behavior"] == OpponentScript.GUARD and training.enemies[2]["behavior"] == OpponentScript.STRIKER, "dock_training enemy kinds match"):
		return false

	# Compare legacy act/stage.gd against act/stages/dock_stage.tscn
	var legacy_stage := StageScript.new()
	var packed_dock := load("res://act/stages/dock_stage.tscn") as PackedScene
	var tscn_stage := packed_dock.instantiate()
	root.add_child(legacy_stage)
	root.add_child(tscn_stage)
	await physics_frame

	var legacy_snap := {"colliders": [], "meshes": []}
	var tscn_snap := {"colliders": [], "meshes": []}
	_collect_stage_snapshot(legacy_stage, legacy_snap)
	_collect_stage_snapshot(tscn_stage, tscn_snap)

	# legacy_stage includes finish_marker as its last MeshInstance3D without the name "finish_marker"
	legacy_snap["meshes"].pop_back()

	if not expect(legacy_snap["env"]["bg_color"].is_equal_approx(tscn_snap["env"]["bg_color"]) and is_equal_approx(legacy_snap["env"]["fog_density"], tscn_snap["env"]["fog_density"]), "dock_stage.tscn environment matches stage.gd"):
		return false
	if not expect(legacy_snap["light"]["rot"].is_equal_approx(tscn_snap["light"]["rot"]) and is_equal_approx(legacy_snap["light"]["energy"], tscn_snap["light"]["energy"]), "dock_stage.tscn light matches stage.gd"):
		return false
	if not expect(legacy_snap["colliders"].size() == tscn_snap["colliders"].size(), "dock_stage.tscn collider count matches stage.gd"):
		return false
	for i in range(legacy_snap["colliders"].size()):
		var a: Dictionary = legacy_snap["colliders"][i]
		var b: Dictionary = tscn_snap["colliders"][i]
		if not expect(a["pos"].is_equal_approx(b["pos"]) and a["size"].is_equal_approx(b["size"]) and a["layer"] == b["layer"], "dock collider %d matches" % i):
			return false
	if not expect(legacy_snap["meshes"].size() == tscn_snap["meshes"].size(), "dock_stage.tscn mesh count matches stage.gd"):
		return false
	for i in range(legacy_snap["meshes"].size()):
		var a: Dictionary = legacy_snap["meshes"][i]
		var b: Dictionary = tscn_snap["meshes"][i]
		if not expect(a["pos"].is_equal_approx(b["pos"]) and a["size"].is_equal_approx(b["size"]) and a["color"].is_equal_approx(b["color"]) and a["shadow"] == b["shadow"], "dock mesh %d matches" % i):
			return false

	var markers := MarkersScript.resolve_for_stage(tscn_stage)
	if not expect(markers.has_spawn_point and markers.spawn_point.is_equal_approx(StageScript.SPAWN), "dock StageMarkers SpawnPoint matches"):
		return false
	if not expect(markers.has_respawn_point and markers.respawn_point.is_equal_approx(Vector3(-3.55, 0.055, 3.1)), "dock StageMarkers RespawnPoint matches"):
		return false
	if not expect(markers.has_exit_point and markers.exit_point.is_equal_approx(StageScript.EXIT) and is_instance_valid(markers.finish_marker) and not markers.finish_marker.visible, "dock StageMarkers ExitPoint and hidden finish_marker match"):
		return false
	if not expect(markers.has_enemy_bounds and is_equal_approx(markers.enemy_bounds.end.x, -3.1), "dock StageMarkers EnemyBounds matches"):
		return false

	legacy_stage.queue_free()
	tscn_stage.queue_free()
	await physics_frame
	return true

func _verify_dock_live() -> bool:
	var game_session := root.get_node("GameSession")
	game_session.open_training()
	await scene_changed
	var arena := current_scene
	if not expect(arena.fighter.position.is_equal_approx(StageScript.SPAWN), "dock_training spawns at Stage.SPAWN"):
		return false
	await tick(2)
	if not expect(arena.encounter.id == "dock_training" and arena.opponents.size() == 3, "dock_training loads 3 enemies"):
		return false
	if not expect(arena.hud.title.text == "动作训练  /  装卸平台", "dock_training HUD title matches"):
		return false
	arena.override_control = true
	for guard in arena.opponents:
		guard.set_physics_process(false)
	arena.fighter.position = Vector3(0.0, -3.5, 0.0)
	await tick(2)
	if not expect(arena.fighter.position.distance_to(StageScript.SPAWN) < 0.1, "dock phase 0 fall recovers to SpawnPoint"):
		return false
	for enemy in arena.opponents:
		enemy.position = arena.fighter.position + Vector3.FORWARD
	arena.resolve_swing(Moves.MOVES[1][2].merged({"damage": 150}, true), Vector3.FORWARD)
	if not expect(arena.phase == 1 and arena.finish_marker.visible, "dock clearing enemies opens phase 1 and finish_marker"):
		return false
	arena.fighter.position = Vector3(0.0, -3.5, 0.0)
	await tick(2)
	if not expect(arena.fighter.position.distance_to(Vector3(-3.55, 0.055, 3.1)) < 0.1, "dock phase 1 fall recovers to RespawnPoint"):
		return false

	game_session.open_encounter(DOCK_MISSION)
	await scene_changed
	arena = current_scene
	await tick(2)
	if not expect(arena.encounter.id == "dock_mission" and arena.opponents.size() == 2 and arena.hud.title.text == "第十一学区  /  交付前夜", "dock_mission loads 2 enemies and mission title"):
		return false
	if not expect(game_session.mission and arena.fighter.figure.dark_outfit, "dock_mission applies mission outfit"):
		return false
	return true

func _verify_courtyard_live() -> bool:
	var game_session := root.get_node("GameSession")
	var def := load(COURTYARD_TEST) as EncounterDefScript
	if not expect(def != null, "courtyard_test.tres loads"):
		return false

	game_session.open_encounter(COURTYARD_TEST)
	await scene_changed
	var arena := current_scene
	if not expect(arena.fighter.position.is_equal_approx(def.spawn_point), "courtyard_test spawns at new SpawnPoint"):
		return false
	await tick(2)

	if not expect(arena.encounter.id == "courtyard_test" and arena.opponents.size() == 3, "courtyard_test loads 3 enemies"):
		return false
	if not expect(arena.opponents[0].behavior == OpponentScript.STRIKER and arena.opponents[1].behavior == OpponentScript.STRIKER and arena.opponents[2].behavior == OpponentScript.GUARD, "courtyard_test has 2 STRIKER + 1 GUARD"):
		return false
	if not expect(not arena.encounter_started, "courtyard_test spawns outside EncounterTrigger with encounter_started=false"):
		return false

	# Stay outside EncounterTrigger and verify enemies stay standby/idle
	var initial_positions: Array[Vector3] = []
	for guard in arena.opponents:
		if not expect(not guard.engaged, "enemy starts unengaged outside trigger"):
			return false
		initial_positions.append(guard.global_position)

	arena.override_control = true
	arena.fighter.desire = Vector3.FORWARD
	await tick(8)
	arena.fighter.desire = Vector3.ZERO
	await tick(18)
	if not expect(not arena.encounter_started, "staying in entry walkway keeps EncounterTrigger inactive"):
		return false
	for i in range(arena.opponents.size()):
		var g: CharacterBody3D = arena.opponents[i]
		var moved_xz := Vector2(g.global_position.x - initial_positions[i].x, g.global_position.z - initial_positions[i].z).length()
		if not expect(moved_xz < 0.05 and g.prep == 0.0 and not g.engaged, "standby enemy %d does not move or attack before trigger" % i):
			return false

	# Walk forward into EncounterTrigger
	arena.fighter.desire = Vector3.FORWARD
	if not expect(await until(func() -> bool: return arena.encounter_started, 90), "walking into EncounterTrigger activates encounter"):
		return false
	arena.fighter.desire = Vector3.ZERO
	for guard in arena.opponents:
		if not expect(guard.engaged, "all enemies become engaged after trigger"):
			return false

	# Verify EnemyBounds replaces hardcoded -3.1 and clamps at new bounds
	var chaser: CharacterBody3D = arena.opponents[0]
	for i in range(1, arena.opponents.size()):
		arena.opponents[i].set_physics_process(false)
	chaser.can_start = false
	chaser.position = Vector3(-4.0, 0.05, 1.8)
	chaser.velocity = Vector3.ZERO
	arena.fighter.position = Vector3(2.0, 0.05, 1.8)
	arena.fighter.velocity = Vector3.ZERO
	if not expect(await until(func() -> bool: return chaser.global_position.x > -2.0, 120), "enemy crosses old -3.1 threshold using courtyard EnemyBounds"):
		return false

	# Verify enemy stops at courtyard EnemyBounds.end.x (9.5) and EnemyBounds Z bounds
	chaser.position = Vector3(9.45, 0.05, 1.8)
	chaser.velocity = Vector3.ZERO
	arena.fighter.position = Vector3(10.6, 0.05, 1.8)
	await tick(30)
	if not expect(chaser.global_position.x <= def.enemy_bounds.end.x + 0.08, "enemy respects new EnemyBounds upper x (%.2f <= %.2f)" % [chaser.global_position.x, def.enemy_bounds.end.x]):
		return false

	chaser.position = Vector3(2.0, 0.05, 8.45)
	chaser.velocity = Vector3.ZERO
	arena.fighter.position = Vector3(2.0, 0.05, 12.0)
	await tick(20)
	if not expect(chaser.global_position.z <= def.enemy_bounds.end.y + 0.08, "enemy respects EnemyBounds upper z (%.2f <= %.2f)" % [chaser.global_position.z, def.enemy_bounds.end.y]):
		return false

	# Verify StageMarkers auto_start override disables trigger requirement
	arena.stage_markers.auto_start = true
	if not expect(not arena.stage_markers.requires_trigger(), "auto_start=true bypasses EncounterTrigger"):
		return false

	# Verify fall recovery goes to new RespawnPoint
	chaser.set_physics_process(false)
	arena.fighter.position = Vector3(12.75, 0.4, 0.0)
	arena.fighter.velocity = Vector3.ZERO
	if not expect(await until(func() -> bool: return arena.fighter.position.distance_to(def.respawn_point) < 0.25, 120), "fall recovers to courtyard RespawnPoint"):
		return false

	# Defeat all enemies and verify finish at new ExitPoint
	for guard in arena.opponents:
		guard.position = arena.fighter.position + Vector3.FORWARD
	arena.resolve_swing(Moves.MOVES[1][2].merged({"damage": 150}, true), Vector3.FORWARD)
	if not expect(arena.phase == 1 and arena.active_count() == 0 and arena.finish_marker.visible, "clearing courtyard opens exit marker"):
		return false

	arena.fighter.position = def.exit_point
	arena.fighter.velocity = Vector3.ZERO
	await tick(2)
	if not expect(arena.hud.objective.text == def.objective_exit, "objective shows courtyard exit prompt near ExitPoint"):
		return false
	arena.perform_action("finish")
	if not expect(arena.phase == 2 and arena.outcome and is_instance_valid(arena.hud.modal), "courtyard ExitPoint triggers finish modal"):
		return false

	arena.leave()
	await scene_changed
	if not expect(game_session.encounter_path.is_empty(), "leaving ACT clears encounter_path"):
		return false
	return true

func exercise() -> void:
	if not await _verify_dock_data_and_parity():
		return
	if not await _verify_dock_live():
		return
	if not await _verify_courtyard_live():
		return
	print("ENCOUNTER_CHECK_OK: dock data & geometry parity, two-phase respawn, mission & courtyard pure-data trigger/bounds/respawn/exit")
	quit()
