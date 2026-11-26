extends Node3D

const PlayerScene = preload("player.tscn")
const Opponent = preload("opponent.gd")
const LockOn = preload("lock_on_controller.gd")
const EncounterDefScript = preload("encounter_def.gd")
const Markers = preload("stage_markers.gd")
const Hud = preload("hud.gd")
const Sound = preload("sound.gd")
const Fx = preload("impact_fx.gd")
const ChaseCamera = preload("chase_camera.gd")
const Tuning = preload("tuning_tools.gd")
const TokenManager = preload("attack_token_manager.gd")
const HazardZoneScript = preload("hazard_zone.gd")
const ElectricBoltScript = preload("electric_bolt.gd")
const DamageNumbersScript = preload("damage_numbers.gd")

const TAKEDOWN_RANGE := 2.6
const TAKEDOWN_DURATION := 0.45
const TAKEDOWN_DAMAGE := 75

var fighter: CharacterBody3D
var opponents: Array[CharacterBody3D] = []
var lock_controller := LockOn.new()
var locked: CharacterBody3D:
	get:
		return lock_controller.locked
	set(value):
		lock_controller.set_lock(value)
var stage: Node3D
var stage_markers: Markers
var finish_marker: MeshInstance3D
var encounter: EncounterDefScript
var spawn_point := Vector3.ZERO
var respawn_point := Vector3.ZERO
var exit_point := Vector3.ZERO
var two_phase_respawn := false
var use_enemy_bounds := false
var enemy_bounds := Rect2()
var encounter_started := true
var hud: Node
var sound: Node3D
var effects: Node3D
var camera: Camera3D
var camera_yaw := 0.0
var camera_pitch := 0.37
var shake := 0.0
var hit_count := 0
var hit_clock := 0.0
var message_time := 0.0
var phase := 0
var halted := false
var override_control := false
var outcome := false
var lock_distance_hold: bool:
	get:
		return lock_controller.lock_distance_hold
	set(value):
		lock_controller.lock_distance_hold = value
var use_interpolated_camera := true
var manual_camera := false
var terrain_trace := PhysicsRayQueryParameters3D.new()
var tuning: Node3D
var token_manager := TokenManager.new(1, 0.55)
var hazard_zones: Array[Node3D] = []
var projectiles: Array[Node3D] = []
var takedown_active := false
var takedown_timer := 0.0
var takedown_struck := false
var takedown_target: CharacterBody3D = null
var last_defeat_reason := ""
var run_start_usec := 0
var hits_taken_count := 0
var challenge_rules: Dictionary = {}
var last_rank := ""
var damage_numbers: CanvasLayer
var perfect_dodge_timer := 0.0
var perfect_dodge_active := false

func _ready() -> void:
	run_start_usec = Time.get_ticks_usec()
	hits_taken_count = 0
	last_rank = ""
	var args := OS.get_cmdline_user_args()
	var encounter_path := GameSession.get_encounter_path()
	for arg in args:
		if arg.begins_with("--encounter="):
			encounter_path = arg.trim_prefix("--encounter=")
			break
	encounter = load(encounter_path) as EncounterDefScript
	assert(encounter != null, "Failed to load EncounterDef: " + encounter_path)
	if encounter_path != GameSession.get_encounter_path():
		GameSession.mission = encounter.is_mission

	var stage_scene := load(encounter.stage_scene_path) as PackedScene
	assert(stage_scene != null, "Failed to load stage scene: " + encounter.stage_scene_path)
	stage = stage_scene.instantiate()
	terrain_trace.collision_mask = 1
	add_child(stage)
	stage_markers = Markers.resolve_for_stage(stage)
	stage_markers.encounter_triggered.connect(_on_encounter_triggered)

	spawn_point = stage_markers.spawn_point if (stage_markers.has_spawn_point and encounter.spawn_point == Vector3.ZERO) else encounter.spawn_point
	respawn_point = stage_markers.respawn_point if (stage_markers.has_respawn_point and encounter.respawn_point == Vector3.ZERO) else encounter.respawn_point
	if respawn_point == Vector3.ZERO and not stage_markers.has_respawn_point:
		respawn_point = spawn_point
	exit_point = stage_markers.exit_point if (stage_markers.has_exit_point and encounter.exit_point == Vector3.ZERO) else encounter.exit_point
	two_phase_respawn = encounter.two_phase_respawn or stage_markers.two_phase_respawn
	use_enemy_bounds = encounter.use_enemy_bounds or stage_markers.has_enemy_bounds
	enemy_bounds = encounter.enemy_bounds if encounter.use_enemy_bounds else stage_markers.enemy_bounds
	encounter_started = not stage_markers.requires_trigger()

	finish_marker = stage_markers.finish_marker
	if not is_instance_valid(finish_marker):
		finish_marker = _create_fallback_finish_marker(exit_point)
	elif stage_markers.has_exit_point and not exit_point.is_equal_approx(stage_markers.exit_point):
		finish_marker.global_position = exit_point + Vector3(0.0, 0.04, 0.0)

	fighter = PlayerScene.instantiate() as CharacterBody3D
	fighter.position = spawn_point
	fighter.swing_hit.connect(resolve_swing)
	fighter.dashed.connect(dash_effect)
	fighter.hit_taken.connect(player_hit)
	fighter.move_started.connect(show_message)
	fighter.input_hint.connect(show_message)
	add_child(fighter)
	fighter.reset_physics_interpolation()
	sound = Sound.new()
	add_child(sound)
	effects = Fx.new()
	add_child(effects)
	damage_numbers = DamageNumbersScript.new()
	add_child(damage_numbers)
	for spec in encounter.enemies:
		add_guard(
			spec.get("position", Vector3.ZERO),
			int(spec.get("behavior", Opponent.STRIKER)),
			spec.get("heading", Vector3.BACK),
			int(spec.get("max_health", 0))
		)
	hud = Hud.new()
	hud.restart.connect(restart)
	hud.leave.connect(leave)
	hud.resume.connect(toggle_pause)
	add_child(hud)
	hud.title.text = encounter.title
	challenge_rules = encounter.challenge_rules.duplicate(true)
	if not GameSession.active_challenge_rules.is_empty():
		challenge_rules.merge(GameSession.active_challenge_rules, true)
	var style_lock := int(challenge_rules.get("style_lock", -1))
	if style_lock == 0 or style_lock == 1:
		fighter.switch_style(style_lock)
		hud.title.text += "  ·  限%s" % ("徒手" if style_lock == 0 else "训练棍")
	if bool(challenge_rules.get("no_damage", false)):
		hud.title.text += "  ·  无伤"
	if encounter.enemies.is_empty():
		phase = 1
		set_finish_marker_visible(true)
	else:
		set_finish_marker_visible(not encounter.require_clear_for_exit)
	camera = ChaseCamera.new()
	add_child(camera)
	lock_controller.configure(fighter, camera, opponents)
	update_camera(1.0, true)
	update_objective()
	GameSession.input.device_changed.connect(_on_input_changed)
	GameSession.input.bindings_changed.connect(update_objective)
	tuning = Tuning.new()
	tuning.arena = self
	add_child(tuning)
	if "--act-check" in args or "--act-benchmark" in args or ("--smoke" in args and GameSession.mission):
		var verifier := Node.new()
		verifier.set_script(load("res://act/check.gd"))
		verifier.arena = self
		verifier.measure = "--act-benchmark" in args
		verifier.chapter_handoff = "--smoke" in args
		add_child(verifier)
	else:
		GameSession.pending_load_save = {}
		if GameSession.mission:
			GameSession.record_encounter_checkpoint(encounter_path, encounter.id)

func _create_fallback_finish_marker(at: Vector3) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = Vector3(2.25, 0.065, 2.20)
	var marker := MeshInstance3D.new()
	marker.mesh = shape
	marker.position = at + Vector3(0.0, 0.04, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("84d4b3")
	mat.emission_enabled = true
	mat.emission = Color("84d4b3")
	mat.emission_energy_multiplier = 0.50
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(marker)
	marker.hide()
	return marker

func set_finish_marker_visible(show_marker: bool) -> void:
	if is_instance_valid(finish_marker):
		finish_marker.visible = show_marker

func add_guard(at: Vector3, kind: int, start_heading: Vector3 = Vector3.BACK, max_hp: int = 0) -> CharacterBody3D:
	var guard := Opponent.new()
	guard.position = at
	guard.behavior = kind
	guard.heading = start_heading.normalized() if start_heading.length_squared() > 0.001 else Vector3.BACK
	guard.custom_max_health = max_hp
	guard.destination = fighter
	guard.token_manager = token_manager
	guard.engaged = encounter_started
	guard.fall_y_threshold = encounter.fall_y_threshold
	guard.configure_bounds(use_enemy_bounds, enemy_bounds)
	guard.attack_landed.connect(enemy_strike)
	guard.defeated.connect(enemy_down)
	guard.posture_broke.connect(_on_enemy_posture_broke)
	guard.wall_bounced.connect(_on_enemy_wall_bounced)
	guard.hazard_requested.connect(_on_enemy_hazard_requested)
	add_child(guard)
	guard.reset_physics_interpolation()
	opponents.append(guard)
	return guard

func clear_transient_combat_objects() -> void:
	for zone in hazard_zones:
		if is_instance_valid(zone):
			zone.queue_free()
	hazard_zones.clear()
	for bolt in projectiles:
		if is_instance_valid(bolt):
			bolt.queue_free()
	projectiles.clear()
	takedown_active = false
	takedown_timer = 0.0
	takedown_struck = false
	takedown_target = null
	token_manager.reset()

func _on_encounter_triggered() -> void:
	if encounter_started:
		return
	encounter_started = true
	for guard in opponents:
		guard.engaged = true
	show_message("遭遇敌人")
	update_objective()

func active_count() -> int:
	var count := 0
	for opponent in opponents:
		count += int(opponent.active)
	return count

func closest() -> CharacterBody3D:
	return lock_controller.closest()

func get_takedown_target() -> CharacterBody3D:
	if not is_instance_valid(fighter) or fighter.health <= 0 or takedown_active:
		return null
	if is_instance_valid(locked) and locked.active and locked.posture_broken:
		var offset_locked := locked.global_position - fighter.global_position
		if absf(offset_locked.y) <= 1.5 and Vector2(offset_locked.x, offset_locked.z).length() <= TAKEDOWN_RANGE:
			return locked
	var best: CharacterBody3D = null
	var best_dist := TAKEDOWN_RANGE + 0.001
	for guard in opponents:
		if not guard.active or not guard.posture_broken:
			continue
		var offset := guard.global_position - fighter.global_position
		if absf(offset.y) > 1.5:
			continue
		var dist := Vector2(offset.x, offset.z).length()
		if dist <= TAKEDOWN_RANGE and dist < best_dist:
			best_dist = dist
			best = guard
	return best

func start_takedown() -> bool:
	var target_enemy := get_takedown_target()
	if not is_instance_valid(target_enemy):
		return false
	set_lock(target_enemy)
	takedown_active = true
	takedown_timer = TAKEDOWN_DURATION
	takedown_struck = false
	takedown_target = target_enemy

	fighter.controls_enabled = false
	fighter.invulnerable = maxf(fighter.invulnerable, TAKEDOWN_DURATION + 0.30)
	fighter.attack = {}
	fighter.attack_buffer = 0.0
	fighter.jump_cancel = false
	fighter.jump_buffer = 0.0
	fighter.dash_left = 0.0
	fighter.stagger = 0.0
	fighter.velocity = Vector3.ZERO
	fighter.desire = Vector3.ZERO

	var delta_xz := fighter.global_position - target_enemy.global_position
	delta_xz.y = 0.0
	var approach: Vector3 = delta_xz.normalized() if delta_xz.length_squared() > 0.01 else Vector3(target_enemy.heading)
	var stand_pos: Vector3 = target_enemy.global_position + approach * 1.15
	stand_pos.y = target_enemy.global_position.y
	fighter.global_position = stand_pos
	fighter.aim = -approach
	fighter.figure.rotation.y = atan2(fighter.aim.x, fighter.aim.z)
	fighter.reset_physics_interpolation()

	target_enemy.freeze = maxf(target_enemy.freeze, TAKEDOWN_DURATION)
	fighter.figure.play_motion("StepPunch" if fighter.style == 0 else "StaffReturn", 1.0, 0.04)
	effects.pulse(fighter.global_position + Vector3.UP, "air", 0.38)
	show_message("压制技！")
	return true

func _process_takedown(delta: float) -> void:
	fighter.invulnerable = maxf(fighter.invulnerable, 0.25)
	takedown_timer = maxf(0.0, takedown_timer - delta)
	if not takedown_struck and takedown_timer <= TAKEDOWN_DURATION * 0.45:
		takedown_struck = true
		if is_instance_valid(takedown_target) and takedown_target.active:
			var dmg := maxi(TAKEDOWN_DAMAGE, takedown_target.health) if takedown_target.health <= int(ceil(float(takedown_target.maximum) * 0.45)) else TAKEDOWN_DAMAGE
			takedown_target.freeze = 0.0
			takedown_target.apply_takedown(dmg, fighter.aim)
			if takedown_target.active:
				takedown_target.freeze = 0.08
			fighter.hitstop = 0.08
			shake = maxf(shake, 0.16)
			hit_count += 1
			hit_clock = 1.6
			effects.pulse(takedown_target.global_position + Vector3.UP, "contact", 0.58)
			effects.slash(fighter.global_position, fighter.aim, 2.6, true)
			sound.play_effect("heavy", takedown_target.global_position)
			if is_instance_valid(camera):
				camera.kick_fov(5.5)
			if is_instance_valid(damage_numbers):
				damage_numbers.spawn(takedown_target.global_position + Vector3.UP * 1.5, "压制 -%d!" % dmg, "takedown")
	if takedown_timer <= 0.0:
		takedown_active = false
		takedown_target = null
		if not halted:
			fighter.controls_enabled = true
		if is_instance_valid(fighter.figure):
			fighter.figure.play_motion("Idle", 1.0, 0.08)

func set_lock(target: CharacterBody3D) -> void:
	lock_controller.set_lock(target)

func acquire_lock() -> CharacterBody3D:
	return lock_controller.acquire_lock(camera_yaw)

func cycle_lock() -> void:
	lock_controller.cycle_lock(camera_yaw)

func perform_action(action: String) -> void:
	if halted or takedown_active:
		return
	if is_instance_valid(tuning):
		tuning.record_action(action)
	match action:
		"light": fighter.request_attack()
		"heavy": fighter.request_attack(true)
		"lock": set_lock(null if is_instance_valid(locked) else acquire_lock())
		"cycle_lock": cycle_lock()
		"dash": fighter.request_dash()
		"jump": fighter.request_jump()
		"style_0":
			if int(challenge_rules.get("style_lock", -1)) == 1:
				show_message("挑战规则：仅限训练棍")
			else:
				fighter.switch_style(0)
		"style_1":
			if int(challenge_rules.get("style_lock", -1)) == 0:
				show_message("挑战规则：仅限徒手")
			else:
				fighter.switch_style(1)
		"takedown": start_takedown()
		"interact":
			if is_instance_valid(get_takedown_target()):
				start_takedown()
			else:
				finish()
		"finish": finish()

func _on_input_changed(_mode: String) -> void:
	update_objective()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed and not halted else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and not halted and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_yaw -= event.relative.x * 0.004
		camera_pitch = clampf(camera_pitch + event.relative.y * 0.0024, 0.20, 0.88)

	if is_instance_valid(hud) and hud.is_rebind_open():
		return

	if event.is_action_pressed("pause"):
		if is_instance_valid(hud) and is_instance_valid(hud.settings_panel):
			hud.close_settings()
		else:
			toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_fullscreen"):
		GameSession.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if halted and event.is_action_pressed("ui_cancel"):
		if is_instance_valid(hud) and is_instance_valid(hud.settings_panel):
			hud.close_settings()
		else:
			toggle_pause()
		get_viewport().set_input_as_handled()
		return

	if not halted:
		if event.is_action_pressed("attack_light"):
			perform_action("light")
		elif event.is_action_pressed("attack_heavy"):
			perform_action("heavy")
		elif event.is_action_pressed("lock_on"):
			perform_action("lock")
		elif event.is_action_pressed("cycle_lock"):
			perform_action("cycle_lock")
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("dash"):
			perform_action("dash")
		elif event.is_action_pressed("jump"):
			perform_action("jump")
		elif event.is_action_pressed("style_unarmed"):
			perform_action("style_0")
		elif event.is_action_pressed("style_staff"):
			perform_action("style_1")
		elif event.is_action_pressed("interact"):
			perform_action("takedown" if is_instance_valid(get_takedown_target()) else "finish")
		elif event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_F3:
					if is_instance_valid(tuning):
						tuning.toggle_debug()
				KEY_F4:
					if is_instance_valid(tuning):
						tuning.cycle_time_scale()
				KEY_F5:
					if is_instance_valid(tuning):
						tuning.toggle_recording()
				KEY_F6:
					if is_instance_valid(tuning):
						tuning.replay_last()

func _arbitrate_attack_tokens() -> void:
	var candidates: Array = []
	for guard in opponents:
		if not guard.active or not guard.engaged or guard.posture_broken:
			continue
		if not guard.can_start or guard.stagger > 0.0 or guard.prep > 0.0 or guard.cooldown > 0.0:
			continue
		var offset := guard.global_position - fighter.global_position
		var dist := Vector2(offset.x, offset.z).length()
		if dist < guard.range_of_attack() * 0.94:
			candidates.append({"enemy": guard, "priority": guard._attack_priority(dist)})
	token_manager.arbitrate_candidates(candidates)

func _physics_process(delta: float) -> void:
	if halted:
		return
	camera.sample_collision(fighter.global_position + Vector3.UP * 1.25, camera_yaw, camera_pitch)
	if not encounter_started and is_instance_valid(stage_markers):
		stage_markers.check_overlap(fighter)
	token_manager.tick(delta)
	if takedown_active:
		_process_takedown(delta)
	if override_control:
		if is_instance_valid(tuning) and tuning.is_recording:
			tuning.commit_recorded_frame()
		return
	if not takedown_active:
		var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var move := Vector3(input_vec.x, 0.0, input_vec.y)
		fighter.desire = move.rotated(Vector3.UP, camera_yaw)
	_arbitrate_attack_tokens()
	if is_instance_valid(tuning) and tuning.is_recording:
		tuning.commit_recorded_frame()

func _exit_tree() -> void:
	if perfect_dodge_active:
		perfect_dodge_active = false
		Engine.time_scale = 1.0

func _trigger_perfect_dodge() -> void:
	fighter.perfect_counter_ready = true
	if not override_control:
		perfect_dodge_timer = 0.26
		perfect_dodge_active = true
		Engine.time_scale = 0.38
	effects.pulse(fighter.global_position + Vector3.UP * 0.9, "air", 0.55)
	GameSession.audio.play_perfect_dodge()
	if is_instance_valid(camera):
		camera.kick_fov(-5.0)
	if is_instance_valid(damage_numbers):
		damage_numbers.spawn(fighter.global_position + Vector3.UP * 1.65, "极限闪避！", "perfect")
	show_message("闪避成功")

func _process(delta: float) -> void:
	if perfect_dodge_active:
		var real_dt := delta / maxf(Engine.time_scale, 0.05)
		perfect_dodge_timer = maxf(0.0, perfect_dodge_timer - real_dt)
		if perfect_dodge_timer <= 0.0 or halted:
			perfect_dodge_active = false
			Engine.time_scale = 1.0
	if halted:
		return
	var cam_vec := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	manual_camera = cam_vec.length_squared() > 0.01
	if cam_vec.length_squared() > 0.0:
		camera_yaw = wrapf(camera_yaw - cam_vec.x * 2.5 * delta, -PI, PI)
		camera_pitch = clampf(camera_pitch + cam_vec.y * 1.45 * delta, 0.20, 0.88)
	update_camera(delta)
	hit_clock = maxf(0.0, hit_clock - delta)
	message_time = maxf(0.0, message_time - delta)
	if hit_clock == 0.0:
		hit_count = 0
	if message_time == 0.0:
		hud.flash_label.text = ""
	hud.update_fighter(fighter, locked, hit_count, get_takedown_target())
	if fighter.position.y < encounter.fall_y_threshold:
		var recover_at := spawn_point if (two_phase_respawn and phase == 0) else respawn_point
		fighter.recover_platform(recover_at)
		show_message("失足  ·  返回平台")
	if phase > 0 or not encounter.require_clear_for_exit:
		update_objective()

func _visual_origin(node: Node3D, snap: bool) -> Vector3:
	if not snap and use_interpolated_camera:
		return node.get_global_transform_interpolated().origin
	return node.global_position

func update_camera(delta: float, snap: bool = false) -> void:
	var fighter_origin := _visual_origin(fighter, snap)
	var anchor := fighter_origin + Vector3.UP * 1.25
	var cam_track := lock_controller.update_camera_tracking(
		anchor,
		fighter_origin,
		camera_yaw,
		delta,
		snap,
		Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or manual_camera,
		use_interpolated_camera
	)
	camera_yaw = cam_track["yaw"]
	var focus: Vector3 = cam_track["focus"]
	shake = maxf(0.0, shake - delta * 1.9)
	camera.follow(anchor, focus, camera_yaw, camera_pitch, shake, delta)

func resolve_swing(move: Dictionary, direction: Vector3) -> void:
	var center := fighter.global_position
	var hit := 0
	var blocked := false
	var any_unblocked_hit := false
	var strong_break := false
	var feedback_msg := ""
	for guard in opponents:
		var offset := guard.global_position - center
		if not guard.active or absf(offset.y) > 1.55:
			continue
		offset.y = 0
		var distance := offset.length()
		if distance <= float(move["reach"]) and (distance < 0.48 or direction.dot(offset.normalized()) >= float(move["arc"])):
			if terrain_blocks(center, guard.global_position):
				blocked = true
				continue
			var push_direction := offset.normalized() if move.get("dive", false) and distance > 0.03 else direction
			var hit_move := move.duplicate()
			hit_move["airborne"] = not fighter.is_on_floor()
			hit_move["attacker_pos"] = center
			if fighter.perfect_counter_ready:
				fighter.perfect_counter_ready = false
				hit_move["damage"] = roundi(float(hit_move.get("damage", 16)) * 1.4)
				hit_move["posture_damage"] = float(hit_move.get("posture_damage", 24.0)) + 25.0
				hit_move["counter"] = true
			var hp_pre: int = guard.health
			guard.hurt(hit_move, push_direction)
			sound.play_impact_outcome(guard.last_hit_outcome, guard.global_position + Vector3.UP)
			var dealt: int = maxi(0, hp_pre - guard.health)
			hit += 1
			match guard.last_hit_outcome:
				"blocked":
					effects.pulse(guard.global_position + Vector3.UP * 0.95 + guard.heading * 0.45, "miss", 0.28)
					if is_instance_valid(damage_numbers):
						damage_numbers.spawn(guard.global_position + Vector3.UP * 1.45, "格挡 -%d" % dealt, "blocked")
					if feedback_msg.is_empty():
						feedback_msg = "正面格挡"
				"shield_break":
					any_unblocked_hit = true
					strong_break = true
					effects.pulse(guard.global_position + Vector3.UP, "contact", 0.46)
					if is_instance_valid(damage_numbers):
						damage_numbers.spawn(guard.global_position + Vector3.UP * 1.55, "破盾 -%d!" % dealt, "break")
					feedback_msg = "破盾！"
				"armor_shatter":
					any_unblocked_hit = true
					strong_break = true
					effects.pulse(guard.global_position + Vector3.UP, "contact", 0.50)
					if is_instance_valid(damage_numbers):
						damage_numbers.spawn(guard.global_position + Vector3.UP * 1.55, "碎霸体 -%d!" % dealt, "break")
					feedback_msg = "击碎霸体！"
				"super_armor":
					any_unblocked_hit = true
					effects.pulse(guard.global_position + Vector3.UP, "strike", 0.28)
					if is_instance_valid(damage_numbers):
						damage_numbers.spawn(guard.global_position + Vector3.UP * 1.45, "-%d" % dealt, "normal")
					if feedback_msg.is_empty():
						feedback_msg = "敌方霸体"
				"posture_broken":
					any_unblocked_hit = true
					strong_break = true
					effects.pulse(guard.global_position + Vector3.UP, "contact", 0.50)
					if is_instance_valid(damage_numbers):
						damage_numbers.spawn(guard.global_position + Vector3.UP * 1.55, "破绽 -%d!" % dealt, "break")
					feedback_msg = "破绽暴露！"
				_:
					any_unblocked_hit = true
					effects.pulse(guard.global_position + Vector3.UP, "contact", 0.41 if float(move["push"]) > 2.0 else 0.23)
					if is_instance_valid(damage_numbers):
						damage_numbers.spawn(guard.global_position + Vector3.UP * 1.45, "-%d" % dealt, "break" if float(move["push"]) > 2.0 else "normal")
	if hit > 0:
		if move.get("jump_cancel", false) and any_unblocked_hit:
			fighter.offer_jump_cancel()
		hit_count += hit
		hit_clock = 1.6
		fighter.hitstop = float(move["stop"]) if any_unblocked_hit else float(move["stop"]) * 0.4
		shake = 0.125 if strong_break or float(move["push"]) > 2.0 or move.get("dive", false) else 0.061
		if is_instance_valid(camera) and (strong_break or float(move["push"]) > 2.0 or move.get("dive", false)):
			camera.kick_fov(3.8 if strong_break else 2.6)
		sound.play_effect("heavy" if shake > 0.10 else "light", center + direction)
		if not feedback_msg.is_empty():
			show_message(feedback_msg)
	elif blocked:
		show_message("障碍挡住了攻击")
	effects.slash(center, direction, float(move["reach"]), hit > 0)

func terrain_blocks(from: Vector3, to: Vector3) -> bool:
	terrain_trace.from = from + Vector3.UP * 0.87
	terrain_trace.to = to + Vector3.UP * 0.87
	return not get_world_3d().direct_space_state.intersect_ray(terrain_trace).is_empty()

func enemy_strike(guard: CharacterBody3D, damage: int) -> void:
	if guard.behavior == Opponent.RANGED:
		var origin := guard.global_position + Vector3.UP * 1.05
		var target_pt := fighter.global_position + Vector3.UP * 0.90
		var aim_dir: Vector3 = guard.heading
		var to_target := target_pt - origin
		var horiz := Vector2(to_target.x, to_target.z)
		if horiz.length() > 0.2:
			var flat_dir := Vector3(horiz.x, 0.0, horiz.y).normalized()
			if guard.heading.dot(flat_dir) >= float(guard.pattern["arc"]) - 0.05:
				aim_dir = to_target.normalized()
		var bolt := ElectricBoltScript.new()
		var speed := float(guard.pattern.get("projectile_speed", 22.0))
		bolt.configure(origin, aim_dir, speed, damage, guard, fighter, guard.range_of_attack() + 1.5)
		bolt.hit_fighter.connect(_on_bolt_hit_fighter)
		bolt.blocked_by_terrain.connect(_on_bolt_blocked)
		add_child(bolt)
		projectiles.append(bolt)
		effects.pulse(origin + aim_dir * 0.4, "air", 0.26)
		sound.play_effect("light", origin)
		return
	if not guard.warns_at(fighter.global_position) or terrain_blocks(guard.global_position, fighter.global_position):
		return
	var offset := fighter.global_position - guard.global_position
	offset.y = 0.0
	if not fighter.take_damage(damage, offset.normalized()) and fighter.is_evading():
		_trigger_perfect_dodge()

func _on_bolt_hit_fighter(bolt: Node3D, hit_pos: Vector3, direction: Vector3, damage: int) -> void:
	projectiles.erase(bolt)
	effects.pulse(hit_pos, "air", 0.34)
	if not fighter.take_damage(damage, direction) and fighter.is_evading():
		_trigger_perfect_dodge()

func _on_bolt_blocked(bolt: Node3D, hit_pos: Vector3) -> void:
	projectiles.erase(bolt)
	effects.pulse(hit_pos, "miss", 0.25)

func _on_enemy_posture_broke(guard: CharacterBody3D) -> void:
	effects.pulse(guard.global_position + Vector3.UP * 1.1, "contact", 0.52)
	sound.play_effect("heavy", guard.global_position)
	shake = maxf(shake, 0.11)
	show_message("破绽暴露！")

func _on_enemy_wall_bounced(_guard: CharacterBody3D, point: Vector3, _normal: Vector3) -> void:
	effects.pulse(point + Vector3.UP * 0.4, "contact", 0.48)
	sound.play_effect("heavy", point)
	shake = maxf(shake, 0.12)
	if is_instance_valid(camera):
		camera.kick_fov(3.2)
	if is_instance_valid(damage_numbers):
		damage_numbers.spawn(point + Vector3.UP * 1.2, "撞墙 -16!", "break")
	show_message("撞墙弹回")

func _on_enemy_hazard_requested(guard: CharacterBody3D, target_pos: Vector3, radius: float, delay: float, impact: int) -> void:
	var zone := HazardZoneScript.new()
	var floor_y := guard.global_position.y
	if absf(target_pos.y - floor_y) < 1.2 and fighter.is_on_floor():
		floor_y = target_pos.y
	zone.configure(Vector3(target_pos.x, floor_y, target_pos.z), radius, delay, impact, guard)
	zone.erupted.connect(_on_hazard_erupted)
	add_child(zone)
	hazard_zones.append(zone)
	show_message("警戒：区域封锁")

func _on_hazard_erupted(zone: Node3D, origin: Vector3, radius: float, impact: int) -> void:
	hazard_zones.erase(zone)
	effects.pulse(origin + Vector3.UP * 0.5, "strike", radius * 0.65)
	sound.play_effect("heavy", origin)
	shake = maxf(shake, 0.11)
	if zone.contains_point(fighter.global_position):
		var dir := fighter.global_position - origin
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.BACK
		if not fighter.take_damage(impact, dir) and fighter.is_evading():
			_trigger_perfect_dodge()

func player_hit(damage: int) -> void:
	hits_taken_count += 1
	shake = 0.13
	hit_count = 0
	sound.play_effect("hurt", fighter.global_position)
	if is_instance_valid(damage_numbers):
		damage_numbers.spawn(fighter.global_position + Vector3.UP * 1.45, "-%d" % damage, "hurt")
	if bool(challenge_rules.get("no_damage", false)):
		set_halted(true)
		hud.show_modal("无伤挑战失败", "已受到伤害。重试可立即重新挑战。", false)
		return
	if fighter.health <= 0:
		set_halted(true)
		hud.show_modal("行动中止", "重试会从平台入口开始。", false)

func enemy_down(guard: CharacterBody3D) -> void:
	if not guard.defeat_reason.is_empty():
		last_defeat_reason = guard.defeat_reason
	if guard.defeat_reason == "fall":
		show_message("坠落淘汰")
	token_manager.release_token(guard, false)
	lock_controller.on_target_defeated(guard)
	if active_count() == 0:
		phase = 1
		set_finish_marker_visible(true)
		if guard.defeat_reason != "fall":
			show_message("目标区域开放")
	update_objective()

func finish() -> void:
	var can_finish := phase == 1 or (phase == 0 and not encounter.require_clear_for_exit)
	if not can_finish or fighter.global_position.distance_to(exit_point) > 2.25:
		return
	phase = 2
	outcome = true
	var elapsed := snappedf((Time.get_ticks_usec() - run_start_usec) / 1000000.0, 0.1)
	var par_sec := float(challenge_rules.get("par_seconds", 60.0))
	last_rank = "S" if (hits_taken_count == 0 and elapsed <= par_sec) else ("A" if hits_taken_count <= 2 else "B")
	GameSession.record_challenge_result(encounter.id, last_rank, elapsed, hits_taken_count)
	GameSession.mark_encounter_cleared(encounter.id, GameSession.mission)
	set_halted(true)
	var body_text := "%s（评级 %s · %.1fs · 受击 %d 次）" % [encounter.finish_body, last_rank, elapsed, hits_taken_count]
	hud.show_modal(encounter.finish_title, body_text, false, true)

func _format_combat_objective(template: String, remaining: int) -> String:
	if "%d" in template:
		return template % remaining
	if "{count}" in template:
		return template.replace("{count}", str(remaining))
	return template

func update_objective() -> void:
	var can_finish := phase == 1 or (phase == 0 and not encounter.require_clear_for_exit)
	if can_finish and fighter.global_position.distance_to(exit_point) < 2.25:
		var interact_key: String = GameSession.input.get_action_hint("interact", "", true)
		var exit_text := encounter.objective_exit
		if exit_text.begins_with("E  "):
			exit_text = "%s  %s" % [interact_key, exit_text.substr(3)]
		elif exit_text.is_empty():
			exit_text = "%s  %s" % [interact_key, "接应技师" if GameSession.mission else "完成训练"]
		hud.objective.text = exit_text
	elif phase == 0:
		if not encounter_started:
			hud.objective.text = "前往战斗区域触发遭遇"
		else:
			hud.objective.text = _format_combat_objective(encounter.objective_combat, active_count())
	elif not encounter.objective_traversal.is_empty() and fighter.global_position.x < encounter.bridge_hint_threshold_x:
		var dash_key: String = GameSession.input.get_action_hint("dash", "", true)
		hud.objective.text = encounter.objective_traversal.replace("Shift", dash_key)
	else:
		hud.objective.text = "抵达对岸的绿色标记"

func show_message(text: String) -> void:
	hud.flash_label.text = text
	message_time = 1.2

func set_halted(value: bool) -> void:
	halted = value
	fighter.controls_enabled = (not value) and (not takedown_active)
	fighter.figure.animations.speed_scale = 0.0 if value else 1.0
	for guard in opponents:
		guard.set_physics_process(not value)
	for zone in hazard_zones:
		if is_instance_valid(zone):
			zone.set_physics_process(not value)
	for bolt in projectiles:
		if is_instance_valid(bolt):
			bolt.set_physics_process(not value)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func toggle_pause() -> void:
	if phase == 2 or fighter.health <= 0:
		return
	set_halted(not halted)
	if halted:
		hud.show_modal("战斗暂停", "可继续、从入口重试或离开。", true)
	else:
		hud.hide_modal()

func restart() -> void:
	GameSession.change(GameSession.ACT)

func leave() -> void:
	GameSession.return_from_act(outcome)

func dash_effect(direction: Vector3, airborne: bool) -> void:
	sound.play_effect("air", fighter.global_position)
	show_message("空气爆发" if airborne else "闪避")
	for i in range(4 if airborne else 2):
		var trail := fighter.global_position - direction * i * 0.38
		trail.y += 0.8 - i * 0.082
		effects.pulse(trail, "air" if airborne else "dash", 0.44 - i * 0.078)
