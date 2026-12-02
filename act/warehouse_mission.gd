extends Node3D

const PlayerScene = preload("res://act/player.tscn")
const PlayerScript = preload("res://act/fighter.gd")
const Opponent = preload("res://act/opponent.gd")
const KurosakiOpponent = preload("res://act/kurosaki_opponent.gd")
const LockOn = preload("res://act/lock_on_controller.gd")
const EncounterDefScript = preload("res://act/encounter_def.gd")
const WarehouseStageScene = preload("res://act/stages/warehouse_stage.tscn")
const Hud = preload("res://act/hud.gd")
const Sound = preload("res://act/sound.gd")
const Fx = preload("res://act/impact_fx.gd")
const ChaseCamera = preload("res://act/chase_camera.gd")
const TokenManager = preload("res://act/attack_token_manager.gd")
const HazardZoneScript = preload("res://act/hazard_zone.gd")
const ElectricBoltScript = preload("res://act/electric_bolt.gd")
const DamageNumbersScript = preload("res://act/damage_numbers.gd")
const Moves = preload("res://act/moves.gd")
const StoryRuntime = preload("res://story_runtime.gd")
const ArmorIntro = preload("res://act/warehouse_armor_intro.gd")
const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")

const ZONE_KEYS := ["A", "B", "C", "D"]
const ZONE_PATHS := [
	"res://act/data/encounters/warehouse_a_yard.tres",
	"res://act/data/encounters/warehouse_b_aisle.tres",
	"res://act/data/encounters/warehouse_c_bridge.tres",
	"res://act/data/encounters/warehouse_d_elite.tres",
]
const ZONE_FALLBACK_COMMS := [
	"加密通讯：已潜入 A 区外场，清理前方哨兵。",
	"加密通讯：B 区货架通道有持盾与远程警戒，注意掩体。",
	"加密通讯：跨越 C 区断桥，突破重装守卫防线。",
	"加密通讯：D 区确认护卫队长黑崎与技师位置，准备强攻。",
]
const ZONE_DIALOGUE_IDS := [
	"warehouse_a_entry",
	"warehouse_b_aisle",
	"warehouse_c_bridge",
	"warehouse_d_elite",
]
const TAKEDOWN_RANGE := 2.6
const TAKEDOWN_DURATION := 0.45
const TAKEDOWN_DAMAGE := 75
const EXTRACTION_POINT := Vector3(47.0, 0.05, 0.0)
const ARMOR_GROUND_KICK := 4.4
const ARMOR_AIR_KICK := 7.2
const ARMOR_RAM_WIDTH := 1.25
const ARMOR_RAM_HEIGHT := 1.8
const ARMOR_HIT_HEIGHT := 3.1
const ARMOR_LANDING_SHAKE := 0.085
const ARMOR_CAMERA_HIDE_DISTANCE := 0.62
const ARMOR_CAMERA_RESTORE_DISTANCE := 0.85

var stage: Node3D
var fighter: CharacterBody3D
var opponents: Array[CharacterBody3D] = []
var lock_controller := LockOn.new()
var locked: CharacterBody3D:
	get:
		return lock_controller.locked
	set(value):
		lock_controller.set_lock(value)
var hud: Node
var sound: Node3D
var effects: Node3D
var camera: Camera3D
var story := StoryRuntime.new()
var token_manager := TokenManager.new(1, 0.55)

var zone_defs: Array[Resource] = []
var cleared_zones: Array[bool] = [false, false, false, false]
var active_zone_index := -1
var checkpoint_zone_index := 0
var encounter: EncounterDefScript
var exit_point := EXTRACTION_POINT
var combat_active := false
var roam_jump_active := false
var phase := 0
var halted := false
var override_control := false
var outcome := false

var camera_yaw := -PI * 0.5
var camera_pitch := 0.36
var _armor_camera_hidden: bool = false
var _armor_intro: Node3D
var _boost_contacts: Dictionary = {}
var shake := 0.0
var hit_count := 0
var hit_clock := 0.0
var message_time := 0.0
var use_interpolated_camera := true
var manual_camera := false
var terrain_trace := PhysicsRayQueryParameters3D.new()

var hazard_zones: Array[Node3D] = []
var projectiles: Array[Node3D] = []
var takedown_active := false
var takedown_timer := 0.0
var takedown_struck := false
var takedown_target: CharacterBody3D = null
var last_defeat_reason := ""
var damage_numbers: CanvasLayer
var perfect_dodge_timer := 0.0
var perfect_dodge_active := false

# Mission telemetry for Chapter 1 summary
var start_usec := 0
var hits_taken_count := 0
var takedown_count := 0
var moves_used: Dictionary = {}
var last_retry_ms := 0.0

func _ready() -> void:
	start_usec = Time.get_ticks_usec()
	terrain_trace.collision_mask = 1
	zone_defs.clear()
	for path in ZONE_PATHS:
		var res := load(path) as EncounterDefScript
		assert(res != null, "Failed to load warehouse EncounterDef: " + path)
		zone_defs.append(res)

	stage = WarehouseStageScene.instantiate()
	var use_armor: bool = GameSession.mission or GameSession.sample_encounter_active or GameSession.warehouse_rehearsal
	stage.install_service_walkway = not use_armor
	add_child(stage)
	for crate in stage.kickable_crates:
		if is_instance_valid(crate):
			crate.impacted_enemy.connect(_on_crate_impacted_enemy)
			crate.shattered.connect(_on_crate_shattered)

	# Restore already cleared zones & starting checkpoint zone if continuing from save
	var start_zone := 0
	var pending_zone_id: String = GameSession.pending_warehouse_zone
	GameSession.pending_warehouse_zone = ""
	if GameSession.sample_encounter_active:
		start_zone = zone_defs.size() - 1
		for i in range(start_zone):
			cleared_zones[i] = true
	elif not GameSession.warehouse_rehearsal:
		for i in range(zone_defs.size()):
			var zid: String = zone_defs[i].id
			if GameSession.cleared_encounters.has(zid):
				cleared_zones[i] = true
			if not pending_zone_id.is_empty() and zid == pending_zone_id:
				start_zone = i
		if pending_zone_id.is_empty():
			while start_zone < zone_defs.size() - 1 and cleared_zones[start_zone]:
				start_zone += 1
	checkpoint_zone_index = clampi(start_zone, 0, zone_defs.size() - 1)
	encounter = zone_defs[checkpoint_zone_index]

	# Lock gates for uncleared zones beyond current progress? Keep gates open while roaming until combat starts,
	# except block skipping uncleared zones so player must clear Zone A before entering B, etc.
	_sync_gates()

	fighter = PlayerScene.instantiate() as CharacterBody3D
	fighter.dark_outfit_override = 1
	fighter.warehouse_armor = use_armor
	fighter.allow_roam_traversal = true
	fighter.set_mode(PlayerScript.Mode.ROAM)
	fighter.position = _zone_entry_spawn(checkpoint_zone_index)
	fighter.aim = Vector3.RIGHT
	fighter.swing_hit.connect(resolve_swing)
	fighter.dashed.connect(dash_effect)
	fighter.armor_landed.connect(_on_armor_landed)
	fighter.armor_boost_step.connect(_on_armor_boost_step)
	fighter.hit_taken.connect(player_hit)
	fighter.move_started.connect(_on_move_started)
	fighter.input_hint.connect(show_message)
	add_child(fighter)
	PmxMaterials.set_ambient(fighter, PmxMaterials.WAREHOUSE_AMBIENT)
	fighter.figure.rotation.y = atan2(fighter.aim.x, fighter.aim.z)
	fighter.reset_physics_interpolation()

	sound = Sound.new()
	add_child(sound)
	effects = Fx.new()
	add_child(effects)
	damage_numbers = DamageNumbersScript.new()
	add_child(damage_numbers)

	hud = Hud.new()
	hud.armor_status = fighter.warehouse_armor
	hud.restart.connect(retry_current_zone)
	hud.leave.connect(leave)
	hud.resume.connect(toggle_pause)
	add_child(hud)
	hud.title.text = "第十一学区  /  装卸平台" if GameSession.sample_encounter_active else "第十一学区  /  夜色仓库 A–D"

	camera = ChaseCamera.new()
	add_child(camera)
	lock_controller.configure(fighter, camera, opponents)
	update_camera(1.0, true)
	update_objective()
	if "--warehouse-armor-check" in OS.get_cmdline_user_args():
		var ready: bool = fighter.figure.warehouse_armor_model_loaded and fighter.health == fighter.ARMOR_HEALTH
		if ready:
			print("WAREHOUSE_ARMOR_PACKAGE_OK")
		else:
			printerr("WAREHOUSE_ARMOR_PACKAGE_FAILED")
		get_tree().quit(0 if ready else 1)
		return

	GameSession.input.device_changed.connect(_on_input_changed)
	GameSession.input.bindings_changed.connect(update_objective)
	GameSession.pending_load_save = {}
	if GameSession.mission and not ("--smoke" in OS.get_cmdline_user_args()):
		GameSession.record_encounter_checkpoint(ZONE_PATHS[checkpoint_zone_index], encounter.id)
	# 仅新行动演出着装。读取检查点和区段重试直接恢复操作。
	var fresh_arrival := pending_zone_id.is_empty() and (GameSession.sample_encounter_active or start_zone == 0)
	if fighter.figure.warehouse_armor_model_loaded and fresh_arrival and not cleared_zones[start_zone] and _wants_armor_intro():
		_armor_intro = ArmorIntro.new()
		add_child(_armor_intro)
		_armor_intro.completed.connect(_on_armor_intro_completed.bind(true))
		_armor_intro.start(fighter, camera, hud.ui, sound, effects)
	elif fighter.warehouse_armor:
		_on_armor_intro_completed()

	if _all_zones_cleared():
		phase = 1
		if is_instance_valid(stage.finish_marker):
			stage.finish_marker.show()
		update_objective()

	if "--smoke" in OS.get_cmdline_user_args() and GameSession.mission:
		call_deferred("_run_smoke_handoff")

func _wants_armor_intro() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--warehouse-intro" in args:
		return true
	if DisplayServer.get_name() == "headless" or "--smoke" in args or "--act-check" in args:
		return false
	return "--script" not in OS.get_cmdline_args()

func _on_armor_intro_completed(witnessed: bool = false) -> void:
	_armor_intro = null
	if witnessed and not GameSession.warehouse_rehearsal:
		GameSession.tavern.record_combat_event("", "transformed", true)
	show_message("加密通讯 · 代号 HUNTER · 行动外观就绪")

func _zone_entry_spawn(zone_idx: int) -> Vector3:
	match zone_idx:
		0: return Vector3(-41.0, 0.045, 0.0)
		1: return Vector3(-18.6, 0.045, 0.0)
		2: return Vector3(6.0, 0.045, 0.0)
		3: return Vector3(27.8, 0.045, 0.0)
	return Vector3(-41.0, 0.045, 0.0)

func _zone_respawn(zone_idx: int) -> Vector3:
	if zone_idx == 2:
		if combat_active or fighter.global_position.x >= 15.8:
			return Vector3(17.2, 0.045, 0.0)
		return Vector3(6.0, 0.045, 0.0)
	return _zone_entry_spawn(zone_idx)

func _sync_gates() -> void:
	if not is_instance_valid(stage):
		return
	stage.set_gate_locked("A", not cleared_zones[0])
	stage.set_gate_locked("B", not cleared_zones[1])
	stage.set_gate_locked("C", not cleared_zones[2])

func _all_zones_cleared() -> bool:
	for done in cleared_zones:
		if not done:
			return false
	return true

func _zone_comm_text(zone_idx: int) -> String:
	if zone_idx >= 0 and zone_idx < ZONE_DIALOGUE_IDS.size():
		var entry := story.get_dialogue_by_id(ZONE_DIALOGUE_IDS[zone_idx])
		if not entry.is_empty():
			var lines: Array = entry.get("lines", [])
			if not lines.is_empty() and lines[0] is Dictionary:
				var speaker := str(lines[0].get("speaker", "加密通讯"))
				var txt := str(lines[0].get("text", ""))
				if not txt.is_empty():
					return "%s：%s" % [speaker, txt]
	return ZONE_FALLBACK_COMMS[clampi(zone_idx, 0, ZONE_FALLBACK_COMMS.size() - 1)]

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

func _clear_opponents() -> void:
	lock_controller.set_lock(null)
	for guard in opponents:
		if is_instance_valid(guard):
			guard.queue_free()
	opponents.clear()
	lock_controller.targets = opponents

func add_guard(at: Vector3, kind: int, start_heading: Vector3 = Vector3.LEFT, max_hp: int = 0, bounds: Rect2 = Rect2(), use_bounds: bool = false) -> CharacterBody3D:
	var guard: Opponent = KurosakiOpponent.new() if kind == Opponent.ELITE else Opponent.new()
	guard.position = at
	guard.behavior = kind
	guard.heading = start_heading.normalized() if start_heading.length_squared() > 0.001 else Vector3.LEFT
	guard.custom_max_health = max_hp
	guard.destination = fighter
	guard.token_manager = token_manager
	guard.engaged = true
	guard.fall_y_threshold = -3.2
	guard.configure_bounds(use_bounds, bounds)
	guard.attack_landed.connect(enemy_strike)
	guard.defeated.connect(enemy_down)
	guard.posture_broke.connect(_on_enemy_posture_broke)
	guard.wall_bounced.connect(_on_enemy_wall_bounced)
	guard.hazard_requested.connect(_on_enemy_hazard_requested)
	add_child(guard)
	guard.reset_physics_interpolation()
	opponents.append(guard)
	return guard

func trigger_zone(zone_idx: int) -> bool:
	if zone_idx < 0 or zone_idx >= zone_defs.size():
		return false
	if cleared_zones[zone_idx] or (combat_active and active_zone_index == zone_idx):
		return false
	active_zone_index = zone_idx
	checkpoint_zone_index = zone_idx
	encounter = zone_defs[zone_idx]
	combat_active = true
	clear_transient_combat_objects()
	_clear_opponents()
	_sync_gates()

	fighter.sprint_held = false
	fighter.set_mode(PlayerScript.Mode.COMBAT)
	for spec in encounter.enemies:
		add_guard(
			spec.get("position", Vector3.ZERO),
			int(spec.get("behavior", Opponent.STRIKER)),
			spec.get("heading", Vector3.LEFT),
			int(spec.get("max_health", 0)),
			encounter.enemy_bounds,
			encounter.use_enemy_bounds
		)
	lock_controller.configure(fighter, camera, opponents)
	hud.title.text = encounter.title
	show_message(_zone_comm_text(zone_idx))
	if GameSession.mission and not ("--smoke" in OS.get_cmdline_user_args()):
		GameSession.record_encounter_checkpoint(ZONE_PATHS[zone_idx], encounter.id)
	update_objective()
	return true

func retry_current_zone() -> void:
	var retry_start := Time.get_ticks_usec()
	hud.hide_modal()
	clear_transient_combat_objects()
	_clear_opponents()
	combat_active = false
	active_zone_index = -1

	var target_zone := clampi(checkpoint_zone_index, 0, zone_defs.size() - 1)
	encounter = zone_defs[target_zone]
	fighter.health = fighter.maximum_health()
	fighter.recover_platform(_zone_entry_spawn(target_zone))
	fighter.set_mode(PlayerScript.Mode.ROAM)
	fighter.aim = Vector3.RIGHT
	fighter.figure.rotation.y = atan2(fighter.aim.x, fighter.aim.z)
	fighter.reset_physics_interpolation()
	camera_yaw = -PI * 0.5
	set_halted(false)
	_sync_gates()
	stage.reset_zone_crates(ZONE_KEYS[target_zone])
	if not cleared_zones[target_zone]:
		trigger_zone(target_zone)
	update_camera(1.0, true)
	update_objective()
	last_retry_ms = (Time.get_ticks_usec() - retry_start) / 1000.0
	show_message("已从当前区段重试")

func active_count() -> int:
	var count := 0
	for guard in opponents:
		if is_instance_valid(guard) and guard.active:
			count += 1
	return count

func closest() -> CharacterBody3D:
	return lock_controller.closest()

func set_lock(target: CharacterBody3D) -> void:
	lock_controller.set_lock(target)

func acquire_lock() -> CharacterBody3D:
	return lock_controller.acquire_lock(camera_yaw)

func cycle_lock() -> void:
	lock_controller.cycle_lock(camera_yaw)

func get_takedown_target() -> CharacterBody3D:
	if not combat_active or not is_instance_valid(fighter) or fighter.health <= 0 or takedown_active:
		return null
	if is_instance_valid(locked) and locked.active and locked.posture_broken:
		var offset_locked := locked.global_position - fighter.global_position
		if absf(offset_locked.y) <= 1.5 and Vector2(offset_locked.x, offset_locked.z).length() <= TAKEDOWN_RANGE:
			return locked
	var best: CharacterBody3D = null
	var best_dist := TAKEDOWN_RANGE + 0.001
	for guard in opponents:
		if not is_instance_valid(guard) or not guard.active or not guard.posture_broken:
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
	takedown_count += 1
	moves_used["压制技"] = true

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
	if takedown_timer <= 0.0:
		takedown_active = false
		takedown_target = null
		if not halted:
			fighter.controls_enabled = true
		if is_instance_valid(fighter.figure):
			fighter.figure.play_motion("Idle", 1.0, 0.08)

func _on_move_started(label: String) -> void:
	if not label.is_empty():
		moves_used[label] = true
		show_message(label)

func _on_input_changed(_mode: String) -> void:
	update_objective()

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_armor_intro):
		if event.is_action_pressed("interact") or event.is_action_pressed("pause"):
			_armor_intro.finish()
		get_viewport().set_input_as_handled()
		return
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

	if halted or takedown_active:
		return

	if event.is_action_pressed("jump"):
		# 装甲在栈桥上起跳后仍可按战斗规则推进。
		if fighter.warehouse_armor and not combat_active and fighter.current_mode == PlayerScript.Mode.ROAM:
			roam_jump_active = true
			fighter.set_mode(PlayerScript.Mode.COMBAT)
			fighter.request_jump()
		else:
			fighter.request_jump()
	elif event.is_action_pressed("dash"):
		if fighter.warehouse_armor and not combat_active and not fighter.is_on_floor():
			roam_jump_active = true
			fighter.set_mode(PlayerScript.Mode.COMBAT)
			fighter.request_dash()
		elif combat_active:
			fighter.request_dash()
	elif combat_active:
		if event.is_action_pressed("attack_light"):
			moves_used["轻击连段"] = true
			fighter.request_attack(false)
		elif event.is_action_pressed("attack_heavy"):
			moves_used["重击"] = true
			fighter.request_attack(true)
		elif event.is_action_pressed("lock_on"):
			set_lock(null if is_instance_valid(locked) else acquire_lock())
		elif event.is_action_pressed("cycle_lock"):
			cycle_lock()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("style_unarmed"):
			fighter.switch_style(0)
		elif event.is_action_pressed("style_staff"):
			fighter.switch_style(1)
		elif event.is_action_pressed("interact"):
			if is_instance_valid(get_takedown_target()):
				start_takedown()
			else:
				finish()
	else:
		if event.is_action_pressed("interact"):
			finish()

func _arbitrate_attack_tokens() -> void:
	if not combat_active:
		return
	var candidates: Array = []
	for guard in opponents:
		if not is_instance_valid(guard) or not guard.active or not guard.engaged or guard.posture_broken:
			continue
		if not guard.can_start or guard.stagger > 0.0 or guard.prep > 0.0 or guard.cooldown > 0.0:
			continue
		var offset := guard.global_position - fighter.global_position
		var dist := Vector2(offset.x, offset.z).length()
		if dist < guard.range_of_attack() * 0.94:
			candidates.append({"enemy": guard, "priority": guard._attack_priority(dist)})
	token_manager.arbitrate_candidates(candidates)

func _check_zone_triggers() -> void:
	if combat_active or phase == 2:
		return
	for i in range(ZONE_KEYS.size()):
		if cleared_zones[i]:
			continue
		if i > 0 and not cleared_zones[i - 1]:
			break
		var area: Area3D = stage.get_zone_trigger(ZONE_KEYS[i])
		if is_instance_valid(area) and area.overlaps_body(fighter):
			trigger_zone(i)
			return

func _physics_process(delta: float) -> void:
	if halted or is_instance_valid(_armor_intro):
		return
	camera.sample_collision(fighter.global_position + Vector3.UP * 1.25, camera_yaw, camera_pitch)
	token_manager.tick(delta)
	if takedown_active:
		_process_takedown(delta)
	if not override_control and not takedown_active:
		var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var move := Vector3(input_vec.x, 0.0, input_vec.y)
		fighter.desire = move.rotated(Vector3.UP, camera_yaw)
		fighter.sprint_held = Input.is_action_pressed("dash") and not combat_active
	# Return to ROAM smoothly after Zone C bridge traversal landing if not in combat
	if roam_jump_active and not combat_active and fighter.is_on_floor() and fighter.velocity.y <= 0.05 and fighter.dash_left <= 0.0 and fighter.attack.is_empty() and fighter.landing_clock <= 0.0:
		roam_jump_active = false
		fighter.set_mode(PlayerScript.Mode.ROAM)
	_check_zone_triggers()
	_arbitrate_attack_tokens()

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
	if halted or is_instance_valid(_armor_intro):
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
	if fighter.position.y < -3.2:
		var recover_at := _zone_respawn(checkpoint_zone_index)
		fighter.recover_platform(recover_at)
		show_message("失足  ·  返回当前平台")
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
	if fighter.figure.warehouse_armor_model_loaded:
		# 依据碰撞缩回后的实际镜头臂判断；恢复阈值留出间距以避免货架边缘闪烁。
		var threshold: float = ARMOR_CAMERA_RESTORE_DISTANCE if _armor_camera_hidden else ARMOR_CAMERA_HIDE_DISTANCE
		_armor_camera_hidden = camera.boom_length < threshold
		fighter.figure.visible = not _armor_camera_hidden

func terrain_blocks(from: Vector3, to: Vector3) -> bool:
	terrain_trace.from = from + Vector3.UP * 0.87
	terrain_trace.to = to + Vector3.UP * 0.87
	return not get_world_3d().direct_space_state.intersect_ray(terrain_trace).is_empty()

func resolve_swing(move: Dictionary, direction: Vector3) -> void:
	if move.has("label"):
		moves_used[str(move["label"])] = true
	var center := fighter.global_position
	var hit := 0
	var crate_kicked := false
	var blocked := false
	var any_unblocked_hit := false
	var strong_break := false
	var feedback_msg := ""
	if is_instance_valid(stage):
		var strong_kick: bool = float(move.get("push", 0.0)) >= 1.2 or bool(move.get("dive", false)) or bool(move.get("counter", false)) or float(move.get("lift", 0.0)) > 0.0
		if strong_kick:
			for crate in stage.kickable_crates:
				if not is_instance_valid(crate) or not crate.intact or crate.launched:
					continue
				var c_off: Vector3 = crate.global_position - center
				c_off.y = 0.0
				var c_dist := c_off.length()
				if c_dist <= float(move["reach"]) + 0.55 and (c_dist < 0.7 or direction.dot(c_off.normalized()) >= float(move["arc"]) - 0.15):
					if crate.launch(direction, opponents):
						crate_kicked = true
						moves_used["踢飞货箱"] = true
						effects.pulse(crate.global_position + Vector3.UP * 0.5, "air", 0.36)
						sound.play_effect("heavy", crate.global_position)
						if feedback_msg.is_empty():
							feedback_msg = "踢飞货箱！"
	for guard in opponents:
		if not is_instance_valid(guard) or not guard.active:
			continue
		var offset := guard.global_position - center
		var hit_height := ARMOR_HIT_HEIGHT if fighter.warehouse_armor else 1.55
		if absf(offset.y) > hit_height:
			continue
		offset.y = 0.0
		var distance := offset.length()
		if distance <= float(move["reach"]) and (distance < 0.48 or direction.dot(offset.normalized()) >= float(move["arc"])):
			if terrain_blocks(center, guard.global_position):
				blocked = true
				continue
			var radial: bool = move.get("dive", false) or move.get("armor_shock", false)
			var push_direction := offset.normalized() if radial and distance > 0.03 else direction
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
		var armor_step: int = int(move.get("armor_step", 0))
		if armor_step > 0 and any_unblocked_hit:
			shake = maxf(shake, 0.075 + 0.024 * armor_step)
		if is_instance_valid(camera) and (strong_break or float(move["push"]) > 2.0 or move.get("dive", false)):
			camera.kick_fov(3.8 if strong_break else 2.6)
		sound.play_effect("heavy" if shake > 0.10 else "light", center + direction)
		if not feedback_msg.is_empty():
			show_message(feedback_msg)
	elif crate_kicked:
		shake = maxf(shake, 0.08)
		if not feedback_msg.is_empty():
			show_message(feedback_msg)
	elif blocked:
		show_message("障碍挡住了攻击")
	if move.get("armor_shock", false):
		effects.pressure_ring(center + Vector3.UP * 0.08, float(move["reach"]))
		camera.kick_fov(7.0)
		shake = maxf(shake, 0.17)
		if hit == 0:
			sound.play_effect("heavy", center)
	else:
		effects.slash(center, direction, float(move["reach"]), hit > 0 or crate_kicked)

func _on_crate_impacted_enemy(_crate: CharacterBody3D, _enemy: CharacterBody3D, hit_pos: Vector3) -> void:
	hit_count += 1
	hit_clock = 1.6
	shake = maxf(shake, 0.14)
	if is_instance_valid(camera):
		camera.kick_fov(3.8)
	if is_instance_valid(damage_numbers):
		damage_numbers.spawn(hit_pos + Vector3.UP * 0.5, "货箱 -24!", "break")
	effects.pulse(hit_pos, "contact", 0.54)
	sound.play_effect("heavy", hit_pos)
	show_message("货箱撞击！")

func _on_crate_shattered(_crate: CharacterBody3D, pos: Vector3) -> void:
	effects.pulse(pos, "miss", 0.32)

func enemy_strike(guard: CharacterBody3D, damage: int) -> void:
	if not combat_active or not is_instance_valid(guard):
		return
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
			show_message("闪避成功")

func player_hit(_damage: int) -> void:
	hits_taken_count += 1
	shake = 0.13
	hit_count = 0
	sound.play_effect("hurt", fighter.global_position)
	if fighter.health <= 0:
		set_halted(true)
		hud.show_modal("行动中止", "重试会从当前区段入口重新开始（此前已清区段保持开启）。", false)

func enemy_down(guard: CharacterBody3D) -> void:
	if not guard.defeat_reason.is_empty():
		last_defeat_reason = guard.defeat_reason
	if guard.defeat_reason == "fall":
		show_message("坠落淘汰")
	token_manager.release_token(guard, false)
	lock_controller.on_target_defeated(guard)
	if combat_active and active_count() == 0:
		var cleared_idx := active_zone_index
		combat_active = false
		active_zone_index = -1
		if cleared_idx >= 0 and cleared_idx < cleared_zones.size():
			cleared_zones[cleared_idx] = true
			var cleared_def: EncounterDefScript = zone_defs[cleared_idx]
			var next_idx := mini(cleared_idx + 1, zone_defs.size() - 1)
			checkpoint_zone_index = next_idx
			if GameSession.mission and not ("--smoke" in OS.get_cmdline_user_args()):
				GameSession.mark_encounter_cleared(cleared_def.id, false)
				if cleared_idx < zone_defs.size() - 1:
					GameSession.record_encounter_checkpoint(ZONE_PATHS[next_idx], zone_defs[next_idx].id)
				else:
					GameSession.mark_encounter_cleared(cleared_def.id, true)
		clear_transient_combat_objects()
		_sync_gates()
		fighter.set_mode(PlayerScript.Mode.ROAM)
		if _all_zones_cleared():
			phase = 1
			if is_instance_valid(stage.finish_marker):
				stage.finish_marker.show()
			if guard.defeat_reason != "fall":
				show_message("前往东端交接标记" if GameSession.sample_encounter_active else "D 区已清空 · 前往东端接应技师")
		else:
			if guard.defeat_reason != "fall":
				show_message("区段已清空 · 安全门已开启")
	update_objective()

func finish() -> void:
	if phase != 1 or fighter.global_position.distance_to(exit_point) > 2.6:
		return
	if GameSession.sample_encounter_active:
		var result: Dictionary = GameSession.finish_sample_encounter()
		if not result["ok"]:
			show_message(result["message"])
			return
		GameSession.tavern.record_combat_event("", "victory", true)
		phase = 2
		outcome = true
		set_halted(true)
		hud.show_modal("装卸平台 · 交接完成", result["reply"], false, true)
		return
	if GameSession.warehouse_rehearsal:
		phase = 2
		outcome = true
		set_halted(true)
		hud.show_modal("装甲行动回放完成", "四个实战区段均已清空。", false, true)
		return
	phase = 2
	outcome = true
	var elapsed := (Time.get_ticks_usec() - start_usec) / 1000000.0
	var move_names: Array[String] = []
	for k in moves_used.keys():
		move_names.append(str(k))
	move_names.sort()
	GameSession.last_mission_stats = {
		"elapsed_sec": snappedf(elapsed, 0.1),
		"hits_taken": hits_taken_count,
		"takedowns": takedown_count,
		"moves_used": move_names,
		"zones_cleared": 4,
	}
	var body: String = zone_defs[3].finish_body
	if GameSession.mission and not ("--smoke" in OS.get_cmdline_user_args()):
		GameSession.tavern.record_combat_event("", "victory", true)
		GameSession.mark_encounter_cleared(zone_defs[3].id, false)
		if GameSession.complete_warehouse_prologue():
			var map_key: String = GameSession.input.get_action_hint("open_map", "", true)
			body = "自由生活已开放 · 按 %s 查看学区日程" % map_key
		else:
			GameSession.mark_encounter_cleared(zone_defs[3].id, true)
	set_halted(true)
	hud.show_modal(zone_defs[3].finish_title, body, false, true)

func update_objective() -> void:
	if not is_instance_valid(hud):
		return
	var interact_key: String = GameSession.input.get_action_hint("interact", "", true)
	var dash_key: String = GameSession.input.get_action_hint("dash", "", true)
	if GameSession.sample_encounter_active and not combat_active:
		if phase == 1:
			hud.objective.text = "%s  核对交接并撤离" % interact_key if fighter.global_position.distance_to(exit_point) <= 2.6 else "前往东端绿色交接标记"
		else:
			hud.objective.text = "向东进入装卸平台"
		return
	if phase == 1:
		if fighter.global_position.distance_to(exit_point) <= 2.6:
			hud.objective.text = "%s  接应测定技师并撤离" % interact_key
		else:
			hud.objective.text = "前往 D 区东端绿色标记接应技师"
	elif combat_active and active_zone_index >= 0:
		var def: EncounterDefScript = zone_defs[active_zone_index]
		hud.objective.text = def.objective_combat % active_count() if "%d" in def.objective_combat else def.objective_combat
	else:
		if not cleared_zones[0]:
			hud.objective.text = "向东推进进入 A 区外场"
		elif not cleared_zones[1]:
			hud.objective.text = "安全门已开 · 前往 B 区货架通道"
		elif not cleared_zones[2]:
			if fighter.global_position.x < 15.8:
				if fighter.warehouse_armor:
					hud.objective.text = "C 区断桥：黄线起跳 + 空中 %s 推进跨桥" % dash_key
				else:
					hud.objective.text = "沿中央检修便桥通过 C 区"
			else:
				hud.objective.text = "继续向东推进触发 C 区守卫"
		else:
			hud.objective.text = "进入 D 区装卸平台解救测定技师"

func show_message(text: String) -> void:
	if is_instance_valid(hud) and is_instance_valid(hud.flash_label):
		hud.flash_label.text = text
		message_time = 1.6

func set_halted(value: bool) -> void:
	halted = value
	fighter.controls_enabled = (not value) and (not takedown_active)
	fighter.figure.animations.speed_scale = 0.0 if value else 1.0
	for guard in opponents:
		if is_instance_valid(guard):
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
		hud.show_modal("行动暂停", "可继续、从当前区段重试或离开仓库。", true)
	else:
		hud.hide_modal()

func leave() -> void:
	if GameSession.sample_encounter_active:
		GameSession.leave_sample_encounter()
	elif GameSession.warehouse_rehearsal:
		GameSession.leave_armor_rehearsal()
	else:
		GameSession.return_from_act(outcome)

func dash_effect(direction: Vector3, airborne: bool) -> void:
	sound.play_effect("air", fighter.global_position)
	var action_name: String = "空中推进" if airborne else ("装甲推进" if fighter.warehouse_armor else "闪避")
	show_message(action_name)
	moves_used[action_name] = true
	if fighter.warehouse_armor:
		_boost_contacts.clear()
		shake = maxf(shake, 0.13 if airborne else 0.09)
		camera.kick_fov(ARMOR_AIR_KICK if airborne else ARMOR_GROUND_KICK)
		effects.armor_jet(fighter.global_position, direction, airborne)
		return
	for i in range(4 if airborne else 2):
		var trail := fighter.global_position - direction * i * 0.38
		trail.y += 0.8 - i * 0.082
		effects.pulse(trail, "air" if airborne else "dash", 0.44 - i * 0.078)

func _on_armor_boost_step(from: Vector3, to: Vector3) -> void:
	var travel := to - from
	travel.y = 0.0
	if travel.length_squared() < 0.0001:
		return
	var forward := travel.normalized()
	for guard in opponents:
		if not is_instance_valid(guard) or not guard.active or _boost_contacts.has(guard.get_instance_id()):
			continue
		var foot: Vector3 = guard.global_position
		var contact := Geometry3D.get_closest_point_to_segment(foot, from, to)
		if absf(foot.y - contact.y) > ARMOR_RAM_HEIGHT \
				or Vector2(foot.x - contact.x, foot.z - contact.z).length_squared() > ARMOR_RAM_WIDTH * ARMOR_RAM_WIDTH \
				or terrain_blocks(contact, foot):
			continue
		_boost_contacts[guard.get_instance_id()] = true
		var impact := Moves.ARMOR_RAM.merged({"attacker_pos": contact})
		guard.hurt(impact, forward)
		effects.pressure_ring(foot + Vector3.UP * 0.12, 2.1)
		sound.play_effect("heavy", foot)
		if is_instance_valid(damage_numbers):
			damage_numbers.spawn(foot + Vector3.UP * 1.36, "装甲冲撞", "break")
		shake = maxf(shake, 0.15)
		hit_count += 1
		hit_clock = 1.6
		moves_used[Moves.ARMOR_RAM["label"]] = true

func _on_armor_landed(speed: float) -> void:
	# 用着地前的速度驱动重量反馈，普通走步与出生落定不触发。
	shake = maxf(shake, ARMOR_LANDING_SHAKE * clampf(speed / 7.1, 0.6, 1.5))
	sound.play_effect("heavy", fighter.global_position)
	effects.pressure_ring(fighter.global_position + Vector3.UP * 0.06, 2.2)

func _run_smoke_handoff() -> void:
	override_control = true
	for _t in range(4):
		await get_tree().physics_frame
	# Zone A trigger & clear
	fighter.position = Vector3(-35.0, 0.045, 0.0)
	fighter.reset_physics_interpolation()
	for _t in range(10):
		if combat_active and active_zone_index == 0:
			break
		await get_tree().physics_frame
	for g in opponents:
		g.set_physics_process(false)
		g.position = fighter.position + Vector3.RIGHT
	resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await get_tree().physics_frame

	# Zone B trigger & clear
	fighter.position = Vector3(-12.0, 0.045, 0.0)
	fighter.reset_physics_interpolation()
	for _t in range(10):
		if combat_active and active_zone_index == 1:
			break
		await get_tree().physics_frame
	for g in opponents:
		g.set_physics_process(false)
		g.position = fighter.position + Vector3.RIGHT
	resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await get_tree().physics_frame

	# Zone C 按任务当前装备通过装甲跃迁路线或检修便桥。
	fighter.recover_platform(Vector3(10.0, 0.045, 0.0))
	fighter.set_mode(PlayerScript.Mode.COMBAT)
	for _t in range(6):
		await get_tree().physics_frame
	fighter.desire = Vector3.RIGHT
	if fighter.warehouse_armor:
		fighter.request_jump()
		for _t in range(20):
			if fighter.global_position.y > 0.35:
				break
			await get_tree().physics_frame
		fighter.request_dash()
	for _t in range(60):
		if fighter.global_position.x > 16.5 and fighter.is_on_floor():
			break
		await get_tree().physics_frame
	fighter.desire = Vector3.ZERO
	if not combat_active and not cleared_zones[2]:
		trigger_zone(2)
	for g in opponents:
		g.set_physics_process(false)
		g.position = fighter.position + Vector3.RIGHT
	resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await get_tree().physics_frame

	# Zone D trigger & clear
	fighter.position = Vector3(34.0, 0.045, 0.0)
	fighter.reset_physics_interpolation()
	for _t in range(10):
		if combat_active and active_zone_index == 3:
			break
		await get_tree().physics_frame
	for g in opponents:
		g.set_physics_process(false)
		g.position = fighter.position + Vector3.RIGHT
	resolve_swing(Moves.MOVES[1][2].merged({"damage": 500}, true), Vector3.RIGHT)
	await get_tree().physics_frame

	fighter.position = exit_point
	finish()
	leave()
