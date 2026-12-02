extends CharacterBody3D

const Figure = preload("res://kuse_character.gd")
const MoveBook = preload("moves.gd")
const FireflyTransition := preload("res://art/render/firefly_roam_transition.gd")
const MAX_HEALTH := 140
const BASE_SPEED := 6.2
const ROAM_WALK_SPEED := 3.78
const ROAM_RUN_SPEED := 6.3
const FIREFLY_WALK_SPEED := 0.92
const FIREFLY_RUN_SPEED := 5.25
const FIREFLY_WALK_ACCEL := 17.0
# 起跑以及旧模型的匀减速参数，新的收步和回头曲线共用 JSON。
const FIREFLY_SPRINT_ACCEL := 15.0
const FIREFLY_SPRINT_BRAKE := 15.0
const FIREFLY_RUNOUT_SOFT_SPEED := 2.8
const FIREFLY_RUNOUT_END_ACCEL := 7.5
const FIREFLY_RUNOUT_HEADING_DOT := 0.90
const FIREFLY_MIN_FOOTSTEP_SPEED := 0.38
const ROAM_VISIBLE_TURN_SPEED := 0.6
const ROAM_TURN_RATE := 11.0
const ACCEL := 38.0
const GRAVITY := 20.0
const DODGE_LENGTH := 0.22
const ARMOR_DODGE_LENGTH := 0.20
const ARMOR_AIR_BOOST_LENGTH := 0.245
const ARMOR_GROUND_BOOST_SPEED := 31.0
const ARMOR_AIR_BOOST_SPEED := 40.0
const ARMOR_BOOST_RECOVERY := 0.22
const ARMOR_SPEED_MULTIPLIER := 1.65
const ARMOR_HEALTH := 1400
const ARMOR_DAMAGE_TAKEN := 0.05
const ARMOR_LAND_TIME := 0.24
const ARMOR_LAND_MIN_SPEED := 4.0
const ARMOR_CHAIN_WINDOW := 0.30

enum Mode { ROAM, COMBAT }
enum State { GROUND, AIR, ATTACK, DODGE, STAGGER }

signal swing_hit(move: Dictionary, direction: Vector3)
signal dashed(direction: Vector3, air: bool)
signal armor_landed(speed: float)
signal armor_boost_step(from: Vector3, to: Vector3)
signal hit_taken(amount: int)
signal move_started(label: String)
signal input_hint(message: String)

var current_mode: int = Mode.COMBAT
var current_state: int = State.GROUND
var sprint_held: bool = false
var _roam_transition := FireflyTransition.new()
var allow_roam_traversal: bool = false
# 仓库在安全点实例化角色前赋值，街区与训练场沿用默认形态。
var warehouse_armor: bool = false
var _armor_heavies: Array[Dictionary] = []
var _armor_heavy_step: int = 0
var dark_outfit_override: int = -1:
	set(value):
		dark_outfit_override = value
		_apply_outfit_override()

var health := MAX_HEALTH
var style := 0
var combo := -1
var aim := Vector3.FORWARD
var desire := Vector3.ZERO
var target: Node3D
var figure: Node3D
var weapon: MeshInstance3D
var controls_enabled := true
var attack := {}
var swing_clock := 0.0
var resolved := false
var chain_grace := 0.0
var attack_buffer := 0.0
var heavy_queued := false
var jump_buffer := 0.0
var jump_cancel := false
var jump_cancel_left := 0.0
var dodge_follow := 0.0
var aerial_chain := 0
var landing_clock := 0.0
var dash_left := 0.0
var dash_lock := 0.0
var invulnerable := 0.0
var evade_left := 0.0
var hitstop := 0.0
var stagger := 0.0
var dash_direction := Vector3.FORWARD
var _step_distance := 0.0
var _step_stride := 0.0
var _step_variant := 0
var _stepping := false
var can_air_burst := true
var is_air_burst := false
var perfect_counter_ready := false

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.76
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.90
	add_child(shape)
	figure = Figure.new()
	figure.dark_outfit = _resolve_dark_outfit()
	figure.use_warehouse_armor = warehouse_armor
	if warehouse_armor:
		_armor_heavies = MoveBook.warehouse_armor_heavies()
		health = maximum_health()
	add_child(figure)
	figure.rotation.y = PI
	weapon = figure.attach_staff()
	set_mode(current_mode)

func maximum_health() -> int:
	return ARMOR_HEALTH if warehouse_armor else MAX_HEALTH

func _resolve_dark_outfit() -> bool:
	if dark_outfit_override == 0:
		return false
	if dark_outfit_override == 1:
		return true
	return GameSession.mission

func _apply_outfit_override() -> void:
	if is_instance_valid(figure):
		var want_dark := _resolve_dark_outfit()
		if figure.dark_outfit != want_dark and not figure.warehouse_armor_model_loaded:
			figure.dark_outfit = want_dark
			figure.style_meshes(figure)
			figure.set_roam_visual(current_mode == Mode.ROAM)

func set_mode(next_mode: int) -> void:
	if next_mode != Mode.ROAM and next_mode != Mode.COMBAT:
		return
	if current_mode != next_mode:
		_roam_transition.reset()
	current_mode = next_mode
	if current_mode == Mode.ROAM:
		attack = {}
		attack_buffer = 0.0
		heavy_queued = false
		jump_buffer = 0.0
		jump_cancel = false
		jump_cancel_left = 0.0
		dodge_follow = 0.0
		chain_grace = 0.0
		_armor_heavy_step = 0
		combo = -1
		aerial_chain = 0
		dash_left = 0.0
		dash_lock = 0.0
		evade_left = 0.0
		invulnerable = 0.0
		stagger = 0.0
		hitstop = 0.0
		is_air_burst = false
		can_air_burst = true
		perfect_counter_ready = false
		landing_clock = 0.0
		target = null
		if is_instance_valid(weapon):
			weapon.visible = false
	else:
		if is_instance_valid(weapon):
			weapon.visible = style == 1
	if is_instance_valid(figure):
		figure.set_roam_visual(current_mode == Mode.ROAM)
	_refresh_state()

func play_motion(clip: String, speed: float = 1.0, blend: float = 0.21) -> void:
	if is_instance_valid(figure):
		figure.play_motion(clip, speed, blend)

func _refresh_state() -> void:
	if stagger > 0.0:
		current_state = State.STAGGER
	elif dash_left > 0.0:
		current_state = State.DODGE
	elif not attack.is_empty():
		current_state = State.ATTACK
	elif not is_on_floor() or velocity.y > 0.1:
		current_state = State.AIR
	else:
		current_state = State.GROUND

func switch_style(next: int) -> void:
	if current_mode == Mode.ROAM or not controls_enabled or not attack.is_empty():
		return
	style = clampi(next, 0, MoveBook.STYLES.size() - 1)
	_armor_heavy_step = 0
	combo = -1
	if is_instance_valid(weapon):
		weapon.visible = style == 1

func request_attack(heavy: bool = false) -> void:
	if current_mode == Mode.ROAM:
		return
	if controls_enabled and health > 0:
		attack_buffer = maxf(0.21, dash_left + 0.14)
		if not attack.is_empty() and not attack.get("dive", false):
			var until_chain := float(attack["length"]) * 0.70 - swing_clock
			attack_buffer = maxf(attack_buffer, until_chain + 0.095)
		heavy_queued = heavy

func offer_jump_cancel() -> void:
	jump_cancel = true
	jump_cancel_left = 0.34

func follow_up_hint() -> String:
	if current_mode == Mode.ROAM:
		return ""
	var jump_key: String = GameSession.input.get_action_hint("jump", "", true)
	var light_key: String = GameSession.input.get_action_hint("attack_light", "", true)
	var heavy_key: String = GameSession.input.get_action_hint("attack_heavy", "", true)
	if jump_cancel:
		return "%s  跳起追击" % jump_key
	if not is_on_floor():
		return ("%s  空中追击　%s  下砸" % [light_key, heavy_key]) if aerial_chain < 2 else ("%s  下砸收招" % heavy_key)
	if dodge_follow > 0.0:
		return "%s  闪避追打" % light_key
	if chain_grace > 0.0 and _armor_heavy_step > 0:
		return "%s  续接装甲重击" % heavy_key
	if chain_grace > 0.0 and combo >= 0:
		return "%s  继续连击　%s  派生重击" % [light_key, heavy_key]
	return ""

func request_jump() -> void:
	if current_mode == Mode.ROAM:
		if not allow_roam_traversal or not controls_enabled or not is_on_floor() or dash_left > 0.0:
			return
		velocity.y = 7.45
		can_air_burst = true
		landing_clock = 0.0
		_refresh_state()
		return
	if not controls_enabled or not is_on_floor() or dash_left > 0.0 or stagger > 0.0:
		return
	if attack.is_empty() or jump_cancel:
		leap()
	else:
		jump_buffer = 0.22

func leap() -> void:
	if jump_cancel:
		# Pursuit jumps keep the airborne target in front even after a running start.
		velocity.x *= 0.24
		velocity.z *= 0.24
	attack = {}
	attack_buffer = 0.0
	jump_buffer = 0.0
	jump_cancel = false
	combo = -1
	_armor_heavy_step = 0
	landing_clock = 0.0
	velocity.y = 7.1
	can_air_burst = true
	aerial_chain = 0
	_refresh_state()

func request_dash() -> bool:
	if not controls_enabled or dash_left > 0.0 or stagger > 0.0 or health <= 0:
		return false
	var airborne := not is_on_floor()
	# 常态保留地面闪避，空中推进由装甲提供。
	if current_mode == Mode.ROAM or (airborne and not warehouse_armor):
		return false
	if airborne and not can_air_burst:
		input_hint.emit("空中推进已用过　落地后可再用")
		return false
	if not airborne and dash_lock > 0.0:
		return false
	dash_direction = desire.normalized() if desire.length_squared() > 0.05 else aim
	is_air_burst = airborne
	# 两种装甲推进共用原碰撞与空中次数限制，地面推进独立调整持续时间。
	var ground_dash_length: float = ARMOR_DODGE_LENGTH if warehouse_armor else DODGE_LENGTH
	dash_left = ARMOR_AIR_BOOST_LENGTH if airborne else ground_dash_length
	dash_lock = ARMOR_BOOST_RECOVERY if warehouse_armor else 0.34
	evade_left = 0.30 if airborne else 0.27
	if airborne:
		can_air_burst = false
		velocity.y = 0.0
	else:
		dodge_follow = ground_dash_length + 0.34
	attack = {}
	attack_buffer = 0.0
	jump_cancel = false
	jump_buffer = 0.0
	combo = -1
	_armor_heavy_step = 0
	_refresh_state()
	dashed.emit(dash_direction, airborne)
	return true

func take_damage(amount: int, direction: Vector3) -> bool:
	if current_mode == Mode.ROAM or invulnerable > 0.0 or is_evading() or health <= 0:
		return false
	if warehouse_armor and amount > 0:
		amount = maxi(1, roundi(float(amount) * ARMOR_DAMAGE_TAKEN))
	health = maxi(0, health - amount)
	# 装甲被命中依然扣血，但生还时保留正在播放的招式和推进。
	if warehouse_armor and health > 0:
		hit_taken.emit(amount)
		return true
	stagger = 0.19
	invulnerable = 0.62
	attack = {}
	jump_cancel = false
	jump_buffer = 0.0
	dodge_follow = 0.0
	combo = -1
	_armor_heavy_step = 0
	velocity.x = direction.x * 3.9
	velocity.z = direction.z * 3.9
	_refresh_state()
	hit_taken.emit(amount)
	return true

func is_evading() -> bool:
	return evade_left > 0.0

func recover_platform(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	desire = Vector3.ZERO
	attack = {}
	attack_buffer = 0.0
	jump_buffer = 0.0
	jump_cancel = false
	combo = -1
	chain_grace = 0.0
	_armor_heavy_step = 0
	stagger = 0.0
	hitstop = 0.0
	dash_left = 0.0
	dash_lock = 0.0
	evade_left = 0.0
	dodge_follow = 0.0
	is_air_burst = false
	can_air_burst = true
	perfect_counter_ready = false
	aerial_chain = 0
	landing_clock = 0.0
	_refresh_state()
	reset_physics_interpolation()

func face_attack() -> void:
	if is_instance_valid(target):
		var offset := target.global_position - global_position
		offset.y = 0.0
		if offset.length_squared() > 0.05:
			aim = offset.normalized()
	elif desire.length_squared() > 0.05:
		aim = desire.normalized()

func attack_drive(power: float) -> Vector3:
	if is_instance_valid(target):
		var offset := target.global_position - global_position
		offset.y = 0.0
		if offset.length_squared() < 4.0:
			var ahead := offset.dot(aim)
			power = clampf((ahead - 0.62) * 12.0, 0.0, power)
	return aim * power

func start_attack() -> void:
	var airborne := not is_on_floor()
	var special := ""
	attack_buffer = 0.0
	jump_cancel = false
	var armor_heavy: bool = warehouse_armor and style == 0 and heavy_queued and not airborne \
		and (combo < 0 or chain_grace <= 0.0)
	if not armor_heavy or chain_grace <= 0.0:
		_armor_heavy_step = 0
	if airborne:
		if not heavy_queued and aerial_chain >= 2:
			input_hint.emit("空中轻击已接两段　%s 可下砸" % GameSession.input.get_action_hint("attack_heavy", "", true))
			return
		special = "dive" if heavy_queued else "air_%d" % (aerial_chain + 1)
		aerial_chain = 2 if heavy_queued else aerial_chain + 1
	elif heavy_queued:
		special = "branch" if combo >= 0 and chain_grace > 0.0 else "heavy"
	elif dodge_follow > 0.0:
		special = "counter"
	dodge_follow = 0.0
	var clip: String
	if armor_heavy:
		combo = -1
		attack = _armor_heavies[_armor_heavy_step]
		_armor_heavy_step = (_armor_heavy_step + 1) % _armor_heavies.size()
		chain_grace = float(attack["length"]) + ARMOR_CHAIN_WINDOW
		clip = attack["clip"]
		move_started.emit(attack["label"])
	elif special.is_empty():
		if chain_grace <= 0.0:
			combo = -1
		combo = (combo + 1) % 3
		attack = MoveBook.MOVES[style][combo]
		chain_grace = float(attack["length"]) + 0.30
		clip = ("Punch" if style == 0 else "Staff") + str(combo + 1)
	else:
		combo = -1
		chain_grace = 0.0
		attack = MoveBook.SPECIAL[style][special]
		clip = attack["clip"]
		move_started.emit(attack["label"])
		if airborne and not heavy_queued:
			velocity.y = maxf(velocity.y, 0.8)
	if warehouse_armor and not armor_heavy:
		attack = MoveBook.warehouse_armor_move(attack)
	swing_clock = 0.0
	resolved = false
	face_attack()
	figure.play_motion(clip, 1.0, 0.045)

func play_travel_motion(moving: bool) -> void:
	if dash_left > 0.0:
		if is_air_burst:
			figure.play_motion("AirBurst", 1.0, 0.05)
		else:
			var alignment := aim.dot(dash_direction)
			var clip: String
			if alignment > 0.59:
				clip = "DodgeForward"
			elif alignment < -0.59:
				clip = "DodgeBack"
			else:
				clip = "DodgeLeft" if aim.cross(dash_direction).y > 0.0 else "DodgeRight"
			figure.play_motion(clip, 1.0, 0.05)
	elif stagger > 0.0:
		figure.play_motion("Stagger", 1.0, 0.05)
	elif not is_on_floor():
		figure.play_motion("JumpRise" if velocity.y > 0.6 else "JumpFall", 1.0, 0.08)
	elif landing_clock > (0.07 if moving else 0.0):
		figure.play_motion("Land", 1.0, 0.07)
	else:
		figure.play_motion("Run" if moving else "Idle", 1.28 if moving else 1.0, 0.11)

func _update_footsteps(delta: float) -> void:
	if not GameSession.audio.is_audio_active():
		return
	var moving := get_real_velocity()
	var speed := Vector2(moving.x, moving.z).length()
	var civilian_roam: bool = current_mode == Mode.ROAM and figure.firefly_model_loaded
	var minimum_speed := FIREFLY_MIN_FOOTSTEP_SPEED if civilian_roam else 0.75
	if not is_on_floor() or desire.length_squared() < 0.01 or speed < minimum_speed or dash_left > 0.0 or stagger > 0.0 or not attack.is_empty():
		_stepping = false
		return
	var roam_running := sprint_held
	if civilian_roam and figure.current in ["Walk", "Run"]:
		roam_running = figure.current == "Run"
	var roam_stride: float = figure.roam_step_distance(roam_running) if current_mode == Mode.ROAM else 0.0
	var sync_steps := roam_stride > 0.0
	var fast := roam_running if sync_steps else speed > 4.65
	var stride := roam_stride if sync_steps else (1.88 if fast else 1.4)
	if not _stepping:
		_stepping = true
		_step_distance = stride * (2.0 * figure.roam_entry_phase(roam_running) if sync_steps else 0.68)
	elif sync_steps and _step_stride != stride:
		# 走跑切换时保留前一脚之后的进度，避免连响两次脚步。
		_step_distance *= stride / _step_stride
	_step_stride = stride
	_step_distance += speed * delta
	if _step_distance < stride:
		return
	_step_distance -= stride
	_step_variant = _step_variant % 3 + 1
	GameSession.audio.play_step(_footstep_surface(), global_position + Vector3.UP * 0.1, _step_variant, fast)

func _footstep_surface() -> String:
	var feet := global_position
	var floor_probe := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.45, feet - Vector3.UP * 0.45, 1, [get_rid()])
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(floor_probe)
	if not floor_hit.is_empty():
		var surface: String = floor_hit.collider.get_meta("footstep_surface", "")
		if not surface.is_empty():
			return surface
	var scene := get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("is_grass_at"):
		if scene.is_grass_at(feet):
			return "grass"
	return "asphalt"

func _advance_firefly_transition(delta: float) -> bool:
	if not is_on_floor():
		_roam_transition.reset()
		return false
	var requested := Vector2(desire.x, desire.z)
	var horizontal := Vector2(velocity.x, velocity.z)
	if _roam_transition.kind != FireflyTransition.Kind.NONE:
		if not _roam_transition.follows_input(sprint_held, requested):
			_roam_transition.reset()
			return false
	elif figure.current == "Run" and horizontal.length() >= float(FireflyTransition.CONFIG.data["run_speed"]) * FireflyTransition.MIN_FULL_STRIDE_RATIO:
		var yaw: float = figure.rotation.y
		if requested.length_squared() < 0.001:
			_roam_transition.begin_brake(horizontal, yaw)
			figure.begin_firefly_transition(false)
		elif sprint_held and horizontal.normalized().dot(requested.normalized()) < FireflyTransition.OPPOSITE_DOT:
			var turn := _roam_transition.begin_pivot(horizontal, requested, yaw)
			figure.begin_firefly_transition(true, turn)
	if _roam_transition.kind == FireflyTransition.Kind.NONE:
		return false
	var next := _roam_transition.advance(delta)
	velocity.x = next.x
	velocity.z = next.y
	return true


func _process_roam_physics(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var firefly_movement: bool = figure.firefly_model_loaded and not warehouse_armor
	var civilian_walk := firefly_movement and not sprint_held
	var walk_speed := FIREFLY_WALK_SPEED if firefly_movement else ROAM_WALK_SPEED
	var run_speed := FIREFLY_RUN_SPEED if firefly_movement else ROAM_RUN_SPEED
	if firefly_movement and figure.firefly_run_pivots:
		run_speed = float(FireflyTransition.CONFIG.data["run_speed"])
	var roam_speed := run_speed if sprint_held else walk_speed
	var acceleration := FIREFLY_WALK_ACCEL if civilian_walk else ACCEL
	if warehouse_armor and sprint_held:
		roam_speed *= ARMOR_SPEED_MULTIPLIER
	var desired_velocity := desire * roam_speed
	var has_input := desire.length_squared() > 0.001
	var choreographed: bool = firefly_movement and figure.firefly_run_pivots and _advance_firefly_transition(delta)
	if not choreographed and firefly_movement and figure.firefly_run_transitions:
		var horizontal := Vector2(velocity.x, velocity.z)
		if has_input and sprint_held:
			acceleration = FIREFLY_SPRINT_ACCEL
		elif not has_input and (figure.current == "Run" or figure.current == "RunStart" or figure.current.begins_with("RunStop")):
			acceleration = FIREFLY_SPRINT_BRAKE
		elif civilian_walk and has_input and figure.firefly_run_pivots and is_on_floor():
			var speed := horizontal.length()
			var target := Vector2(desired_velocity.x, desired_velocity.z)
			if speed > target.length() and horizontal.normalized().dot(target.normalized()) >= FIREFLY_RUNOUT_HEADING_DOT:
				# 松开冲刺但沿原方向走时，接近日常步速后放缓减速，给最后半步留时间。
				var braking := smoothstep(roam_speed, FIREFLY_RUNOUT_SOFT_SPEED, speed)
				acceleration = lerpf(FIREFLY_RUNOUT_END_ACCEL, acceleration, braking)
		horizontal = horizontal.move_toward(Vector2(desired_velocity.x, desired_velocity.z), acceleration * delta)
		velocity.x = horizontal.x
		velocity.z = horizontal.y
	elif not choreographed:
		velocity.x = move_toward(velocity.x, desired_velocity.x, acceleration * delta)
		velocity.z = move_toward(velocity.z, desired_velocity.z, acceleration * delta)
	move_and_slide()
	if has_input:
		aim = Vector3(desire.x, 0.0, desire.z).normalized()
	if is_instance_valid(figure):
		var on_ground := is_on_floor()
		var travel := get_real_velocity()
		var ground_speed := Vector2(travel.x, travel.z).length()
		var facing := aim
		# 摆腿沿真实的运动方向，转弯时不会先原地扭身再横向滑过去。
		if figure.firefly_model_loaded and on_ground and ground_speed > ROAM_VISIBLE_TURN_SPEED:
			facing = travel
		if choreographed:
			figure.rotation.y = _roam_transition.facing()
		else:
			figure.rotation.y = lerp_angle(figure.rotation.y, atan2(facing.x, facing.z), 1.0 - exp(-ROAM_TURN_RATE * delta))
		figure.rotation.z = lerpf(figure.rotation.z, 0.0, minf(delta * 20.0, 1.0))
		figure.update_sprint_start(on_ground and sprint_held and has_input, delta)
		if not on_ground:
			_roam_transition.reset()
			figure.play_motion("JumpRise" if velocity.y > 0.6 else "JumpFall", 1.0, 0.08)
		elif choreographed:
			if _roam_transition.finished():
				var pivoted := _roam_transition.kind == FireflyTransition.Kind.PIVOT
				figure.finish_firefly_transition(pivoted, ground_speed)
				_roam_transition.reset()
		else:
			# 剩余惯性由物理消化，松键后让动作自然收步。
			figure.play_roam_locomotion(sprint_held, ground_speed, has_input)
	_update_footsteps(delta)
	_refresh_state()

func _physics_process(delta: float) -> void:
	if hitstop > 0.0:
		figure.animations.speed_scale = 0.0
		hitstop = maxf(hitstop - delta, 0.0)
		return
	if not controls_enabled or health <= 0:
		return
	if current_mode == Mode.ROAM:
		_process_roam_physics(delta)
		return
	dash_lock = maxf(dash_lock - delta, 0.0)
	invulnerable = maxf(invulnerable - delta, 0.0)
	evade_left = maxf(evade_left - delta, 0.0)
	stagger = maxf(stagger - delta, 0.0)
	chain_grace = maxf(chain_grace - delta, 0.0)
	if jump_cancel:
		jump_cancel_left = maxf(jump_cancel_left - delta, 0.0)
		jump_cancel = jump_cancel_left > 0.0
	dodge_follow = maxf(dodge_follow - delta, 0.0)
	landing_clock = maxf(landing_clock - delta, 0.0)
	var grounded := is_on_floor()
	if grounded:
		can_air_burst = true
		aerial_chain = 0
	elif dash_left <= 0.0 or not is_air_burst:
		velocity.y -= GRAVITY * delta
	if grounded and jump_buffer > 0.0 and jump_cancel:
		leap()
	jump_buffer = maxf(jump_buffer - delta, 0.0)
	var speed := BASE_SPEED * (ARMOR_SPEED_MULTIPLIER if warehouse_armor else 1.0)
	var desired_velocity := desire * speed
	var finish_dive := false
	var boosting := warehouse_armor and dash_left > 0.0
	if dash_left > 0.0:
		var power := 13.3
		if boosting:
			power = ARMOR_AIR_BOOST_SPEED if is_air_burst else ARMOR_GROUND_BOOST_SPEED
		desired_velocity = dash_direction * power
		dash_left = maxf(dash_left - delta, 0.0)
		if is_air_burst:
			velocity.y = 0.12
	elif stagger > 0.0:
		desired_velocity = Vector3.ZERO
	elif not attack.is_empty():
		swing_clock += delta
		var diving: bool = attack.get("dive", false)
		var warming_up := swing_clock < float(attack["windup"])
		desired_velocity = attack_drive(float(attack.get("drive", 7.8))) if warming_up else Vector3.ZERO
		if diving and not resolved and not warming_up:
			if not grounded:
				velocity.y = -16.5
				desired_velocity = attack_drive(5.5)
			finish_dive = true
		elif not diving and not resolved and not warming_up:
			resolved = true
			swing_hit.emit(attack, aim)
		if not attack.is_empty() and (not diving or resolved) and (swing_clock >= float(attack["length"]) or
				(resolved and attack_buffer > 0.0 and swing_clock >= float(attack["length"]) * 0.70)):
			attack = {}
	elif desire.length_squared() > 0.05 or is_instance_valid(target):
		face_attack()
	if attack.is_empty() and dash_left <= 0.0 and attack_buffer > 0.0 and stagger <= 0.0:
		start_attack()
	attack_buffer = maxf(attack_buffer - delta, 0.0)
	var response := 300.0 if dash_left > 0.0 else ACCEL
	velocity.x = move_toward(velocity.x, desired_velocity.x, response * delta)
	velocity.z = move_toward(velocity.z, desired_velocity.z, response * delta)
	var fall_speed := velocity.y
	var previous_pos := global_position
	move_and_slide()
	if boosting and global_position.distance_squared_to(previous_pos) > 0.0001:
		armor_boost_step.emit(previous_pos, global_position)
	_update_footsteps(delta)
	if is_on_floor() and not grounded and fall_speed < -2.0:
		landing_clock = ARMOR_LAND_TIME if warehouse_armor else 0.18
		if warehouse_armor and fall_speed <= -ARMOR_LAND_MIN_SPEED:
			armor_landed.emit(-fall_speed)
	if finish_dive and is_on_floor() and not attack.is_empty():
		resolved = true
		swing_clock = float(attack["windup"])
		figure.play_motion(attack["clip"] + "Land", 1.0, 0.045)
		swing_hit.emit(attack, aim)
	var facing := dash_direction if dash_left > 0.0 and is_air_burst else aim
	figure.rotation.y = lerp_angle(figure.rotation.y, atan2(facing.x, facing.z), 1.0 - exp(-22.0 * delta))
	if attack.is_empty():
		play_travel_motion(desired_velocity.length_squared() > 3.7)
	else:
		figure.animations.speed_scale = 1.0
	var swing_lean := -0.15 if not attack.is_empty() else 0.0
	figure.rotation.z = lerpf(figure.rotation.z, swing_lean, minf(delta * 20.0, 1.0))
	_refresh_state()
