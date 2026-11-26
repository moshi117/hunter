extends CharacterBody3D

const Archetype = preload("enemy_archetype.gd")
const Warning = preload("attack_warning.gd")

signal attack_landed(opponent: CharacterBody3D, impact: int)
signal defeated(opponent: CharacterBody3D)
signal posture_broke(opponent: CharacterBody3D)
signal wall_bounced(opponent: CharacterBody3D, point: Vector3, normal: Vector3)
signal hazard_requested(opponent: CharacterBody3D, target_pos: Vector3, radius: float, delay: float, impact: int)

const STRIKER := Archetype.STRIKER
const GUARD := Archetype.GUARD
const RANGED := Archetype.RANGED
const BRUISER := Archetype.BRUISER
const ELITE := Archetype.ELITE

const POSTURE_BREAK_DURATION := 3.0
const POSTURE_DECAY_DELAY := 5.0
const POSTURE_DECAY_RATE := 6.0
const WALL_BOUNCE_DAMAGE := 16
const WALL_BOUNCE_POSTURE := 35.0
const WALL_BOUNCE_MIN_SPEED := 2.4

var behavior := STRIKER
var spec: Dictionary = {}
var attacks: Array = []
var attack_index := 0
var health := 56
var maximum := 56
var posture := 0.0
var max_posture := 65.0
var posture_broken := false
var broken_timer := 0.0
var posture_idle_timer := 0.0
var destination: CharacterBody3D
var token_manager: RefCounted = null
var active := true
var engaged := true
var can_start := true
var prep := 0.0
var cooldown := 0.20
var stagger := 0.0
var freeze := 0.0
var momentum := Vector3.ZERO
var heading := Vector3.BACK
var custom_max_health := 0
var has_move_bounds := false
var move_bounds := Rect2()
var fall_y_threshold := -3.2
var pattern: Dictionary = {}
var feedback: MeshInstance3D
var shield_mesh: MeshInstance3D
var armor_glow_mesh: MeshInstance3D
var warning: MeshInstance3D
var laser_line: MeshInstance3D
var body: Node3D
var lock_indicator: Label3D
var break_indicator: Label3D
var body_color: StandardMaterial3D
var arms: Array[MeshInstance3D] = []
var strike_pose := 0.0
var fall_tween: Tween
var wall_bounce_armed := false
var defeat_reason := ""
var last_hit_outcome := ""
var _terrain_ray := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	spec = Archetype.get_spec(behavior)
	attacks = Archetype.get_attacks(behavior)
	attack_index = 0
	pattern = attacks[0].duplicate()
	maximum = custom_max_health if custom_max_health > 0 else int(spec["max_health"])
	health = maximum
	max_posture = float(spec["max_posture"])
	posture = 0.0
	posture_broken = false
	broken_timer = 0.0
	posture_idle_timer = 0.0
	defeat_reason = ""
	last_hit_outcome = ""

	collision_layer = 4
	collision_mask = 1
	_terrain_ray.collision_mask = 1

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = float(spec.get("capsule_height", 1.57))
	capsule.radius = float(spec.get("capsule_radius", 0.4))
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5 + 0.045
	add_child(shape)

	_build_body()

	warning = Warning.new()
	warning.configure(pattern["reach"], pattern["arc"], pattern["tone"])
	add_child(warning)

	if behavior == RANGED:
		_build_laser_line()

	lock_indicator = Label3D.new()
	lock_indicator.text = "◆"
	lock_indicator.font_size = 32
	lock_indicator.pixel_size = 0.006
	lock_indicator.outline_size = 0
	lock_indicator.modulate = Color("b7f6df")
	lock_indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lock_indicator.position.y = 2.45 if behavior == ELITE else 2.07
	add_child(lock_indicator)
	lock_indicator.hide()

	break_indicator = Label3D.new()
	break_indicator.text = "破绽"
	break_indicator.font_size = 34
	break_indicator.pixel_size = 0.0065
	break_indicator.outline_size = 3
	break_indicator.modulate = Color("ffd166")
	break_indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	break_indicator.position.y = 2.75 if behavior == ELITE else 2.36
	add_child(break_indicator)
	break_indicator.hide()

	body.rotation = Vector3(0.0, atan2(heading.x, heading.z), 0.0)

func _build_body() -> void:
	body = Node3D.new()
	body.scale = spec.get("body_scale", Vector3.ONE)
	add_child(body)
	arms.clear()
	shield_mesh = null
	armor_glow_mesh = null

	body_color = tint(spec.get("body_color", Color("657f96")))
	var head_mat := tint(spec.get("head_color", Color("263a49")))
	var visor_mat := tint(spec.get("visor_color", Color("f89475")), 1.2 if behavior == ELITE or behavior == RANGED else 0.7)
	var leg_mat := tint(spec.get("leg_color", Color("374c5a")))

	part(Vector3(0, 1.00, 0), Vector3(0.82, 0.66, 0.56), body_color)
	part(Vector3(0, 1.46, 0), Vector3(0.43, 0.37, 0.42), head_mat)
	part(Vector3(0, 1.47, 0.224), Vector3(0.26, 0.08, 0.05), visor_mat)
	for x in [-0.415, 0.415]:
		arms.append(part(Vector3(x, 1.12, 0.04), Vector3(0.24, 0.52, 0.29), body_color))
	for x in [-0.24, 0.24]:
		part(Vector3(x, 0.37, 0), Vector3(0.24, 0.70, 0.33), leg_mat)

	if behavior == GUARD:
		shield_mesh = part(Vector3(0.42, 0.91, 0.29), Vector3(0.43, 0.70, 0.14), tint(spec.get("shield_color", Color("b18a62"))))
	elif behavior == RANGED:
		var emitter_mat := tint(spec.get("emitter_color", Color("5ee7ff")), 1.4)
		part(Vector3(0.42, 1.05, 0.38), Vector3(0.14, 0.16, 0.56), head_mat)
		part(Vector3(0.42, 1.05, 0.67), Vector3(0.09, 0.09, 0.14), emitter_mat)
	elif behavior == BRUISER:
		var armor_mat := tint(spec.get("armor_color", Color("7d5956")))
		for x in [-0.50, 0.50]:
			part(Vector3(x, 1.28, 0.0), Vector3(0.32, 0.28, 0.42), armor_mat)
		part(Vector3(0, 1.04, 0.28), Vector3(0.68, 0.46, 0.12), armor_mat)
		armor_glow_mesh = part(Vector3(0, 1.06, 0.35), Vector3(0.32, 0.22, 0.05), tint(Color("ff7847"), 1.8))
		armor_glow_mesh.hide()
	elif behavior == ELITE:
		var armor_mat := tint(spec.get("armor_color", Color("4a576d")))
		var trim_mat := tint(spec.get("trim_color", Color("ffba52")), 1.45)
		# High-collar reinforced armor around head
		part(Vector3(-0.26, 1.45, -0.02), Vector3(0.10, 0.34, 0.44), armor_mat)
		part(Vector3(0.26, 1.45, -0.02), Vector3(0.10, 0.34, 0.44), armor_mat)
		part(Vector3(0.0, 1.46, -0.23), Vector3(0.56, 0.36, 0.10), armor_mat)
		# Reinforced pauldrons & chest plate
		for x in [-0.52, 0.52]:
			part(Vector3(x, 1.30, 0.0), Vector3(0.32, 0.26, 0.44), armor_mat)
			part(Vector3(x, 1.43, 0.0), Vector3(0.30, 0.04, 0.42), trim_mat)
		part(Vector3(0, 1.04, 0.29), Vector3(0.70, 0.48, 0.12), armor_mat)
		# Amber light strips on chest and visor wrap
		part(Vector3(0, 1.18, 0.355), Vector3(0.54, 0.05, 0.03), trim_mat)
		part(Vector3(0, 1.47, 0.235), Vector3(0.36, 0.09, 0.04), trim_mat)
		armor_glow_mesh = part(Vector3(0, 0.96, 0.36), Vector3(0.46, 0.06, 0.04), tint(Color("ffba52"), 2.2))
		armor_glow_mesh.hide()

	feedback = part(Vector3(0, 1.064, 0.302), Vector3(0.79, 0.54, 0.02), tint(Color("d9fff1"), 1.1))
	feedback.hide()

func _build_laser_line() -> void:
	laser_line = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 1.0)
	laser_line.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ff3b3b")
	mat.emission_enabled = true
	mat.emission = Color("ff3b3b")
	mat.emission_energy_multiplier = 2.0
	laser_line.material_override = mat
	laser_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(laser_line)
	laser_line.hide()

func configure_bounds(enabled: bool, bounds: Rect2) -> void:
	has_move_bounds = enabled
	move_bounds = bounds

func tint(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material

func part(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = at
	node.material_override = material
	body.add_child(node)
	return node

func get_display_name() -> String:
	return Archetype.get_display_name(behavior)

func range_of_attack() -> float:
	return float(pattern["reach"])

func has_super_armor() -> bool:
	return bool(pattern.get("super_armor", false)) and (prep > 0.0 or strike_pose > 0.0) and not posture_broken and active

func warns_at(point: Vector3) -> bool:
	var offset := point - global_position
	if absf(offset.y) > 1.24:
		return false
	offset.y = 0.0
	var distance := offset.length()
	return distance <= range_of_attack() and (distance <= 0.01 or heading.dot(offset / distance) >= float(pattern["arc"]) - 0.0001)

func _select_pattern(index: int) -> void:
	if attacks.is_empty():
		return
	attack_index = posmod(index, attacks.size())
	pattern = attacks[attack_index].duplicate()
	if is_instance_valid(warning):
		warning.configure(pattern["reach"], pattern["arc"], pattern["tone"])

func _release_token(apply_cooldown: bool = true) -> void:
	if token_manager != null and is_instance_valid(self):
		token_manager.release_token(self, apply_cooldown)

func _can_break_shield(move: Dictionary, direction: Vector3) -> bool:
	if posture_broken:
		return true
	if bool(move.get("takedown", false)) or bool(move.get("guard_break", false)) or bool(move.get("bypass_defense", false)):
		return true
	if float(move.get("lift", 0.0)) > 0.0:
		return true
	if float(move.get("stun", 0.0)) > 0.0:
		return true
	if bool(move.get("dive", false)) or bool(move.get("airborne", false)):
		return true
	if str(move.get("clip", "")).begins_with("Air"):
		return true
	if is_instance_valid(destination) and not destination.is_on_floor():
		return true
	if float(move.get("push", 0.0)) >= 2.0 or int(move.get("damage", 0)) >= 100:
		return true
	var to_attacker := Vector3.ZERO
	if move.has("attacker_pos"):
		to_attacker = Vector3(move["attacker_pos"]) - global_position
	elif direction.length_squared() > 0.0001:
		to_attacker = -direction
	to_attacker.y = 0.0
	if to_attacker.length_squared() > 0.0001:
		if heading.dot(to_attacker.normalized()) < 0.0:
			return true
	return false

func _add_posture(amount: float) -> bool:
	if not active or posture_broken or amount <= 0.0:
		return false
	posture_idle_timer = 0.0
	posture = minf(max_posture, posture + amount)
	if posture >= max_posture:
		_trigger_posture_break()
		return true
	return false

func _trigger_posture_break() -> void:
	if posture_broken or not active:
		return
	posture_broken = true
	broken_timer = POSTURE_BREAK_DURATION
	prep = 0.0
	strike_pose = 0.0
	cooldown = maxf(cooldown, 0.35)
	_release_token(true)
	if is_instance_valid(warning):
		warning.hide()
	if is_instance_valid(laser_line):
		laser_line.hide()
	if is_instance_valid(armor_glow_mesh):
		armor_glow_mesh.hide()
	if is_instance_valid(break_indicator):
		break_indicator.show()
	posture_broke.emit(self)

func reset_posture() -> void:
	posture = 0.0
	posture_broken = false
	broken_timer = 0.0
	posture_idle_timer = 0.0
	if is_instance_valid(break_indicator):
		break_indicator.hide()
	if is_instance_valid(body) and active:
		body.position.y = 0.0
		body.rotation.x = 0.0

func _finish_defeat(reason: String = "combat") -> void:
	if not active:
		return
	active = false
	defeat_reason = reason
	last_hit_outcome = "defeated"
	prep = 0.0
	strike_pose = 0.0
	wall_bounce_armed = false
	_release_token(false)
	if is_instance_valid(warning):
		warning.hide()
	if is_instance_valid(laser_line):
		laser_line.hide()
	if is_instance_valid(armor_glow_mesh):
		armor_glow_mesh.hide()
	if is_instance_valid(lock_indicator):
		lock_indicator.hide()
	if is_instance_valid(break_indicator):
		break_indicator.hide()
	if is_instance_valid(fall_tween):
		fall_tween.kill()
	fall_tween = create_tween().set_parallel()
	fall_tween.tween_property(body, "rotation:z", 1.43, 0.28).set_trans(Tween.TRANS_QUAD)
	fall_tween.tween_property(body, "position:y", -0.54, 0.28)
	defeated.emit(self)

func apply_takedown(damage_amount: int, direction: Vector3) -> void:
	if not active:
		return
	reset_posture()
	hurt({
		"damage": damage_amount,
		"push": 1.6,
		"stop": 0.0,
		"stun": 0.55,
		"takedown": true,
		"bypass_defense": true,
		"posture_damage": 0.0,
	}, direction)
	if active:
		reset_posture()

func hurt(move: Dictionary, direction: Vector3) -> void:
	if not active:
		return
	var raw_damage := int(move.get("damage", 0))
	var bypass := bool(move.get("bypass_defense", false))
	var has_shield := bool(spec.get("has_shield", false))
	var broke_shield := false
	var blocked_by_shield := false
	var shattered_armor := false

	if not bypass and has_shield:
		if _can_break_shield(move, direction):
			broke_shield = not posture_broken
		else:
			blocked_by_shield = true

	var armor_active := (not bypass) and has_super_armor()
	if armor_active:
		if bool(move.get("counter", false)) or bool(move.get("takedown", false)):
			shattered_armor = true
			armor_active = false
		else:
			last_hit_outcome = "super_armor"

	if blocked_by_shield:
		var ratio := float(spec.get("shield_damage_ratio", 0.30))
		var reduced := maxi(1, roundi(float(raw_damage) * ratio)) if raw_damage > 0 else 0
		health = maxi(0, health - reduced)
		freeze = float(move.get("stop", 0.0)) * 0.4
		feedback.show()
		last_hit_outcome = "blocked"
		var block_posture := Archetype.compute_posture_damage(move, false, true, false)
		var broke_from_block := _add_posture(block_posture)
		if health == 0:
			_finish_defeat("combat")
		elif broke_from_block:
			last_hit_outcome = "posture_broken"
		return

	health = maxi(0, health - raw_damage)
	var posture_dmg := Archetype.compute_posture_damage(move, broke_shield, false, shattered_armor)
	var broke_now := _add_posture(posture_dmg)

	if armor_active and not broke_now and health > 0:
		freeze = float(move.get("stop", 0.0)) * 0.5
		feedback.show()
		last_hit_outcome = "super_armor"
		return

	var push := float(move.get("push", 0.0))
	momentum = direction * push * 2.15
	var lift := float(move.get("lift", 0.0))
	if lift > 0.0:
		velocity.y = maxf(velocity.y, lift)
	stagger = maxf(float(move.get("stun", 0.0)), 0.44 if push >= 2.0 else 0.24)
	if shattered_armor:
		stagger = maxf(stagger, 0.65)
	freeze = float(move.get("stop", 0.0))
	wall_bounce_armed = push >= 2.0
	if prep > 0.0:
		_release_token(true)
	prep = 0.0
	strike_pose = 0.0
	cooldown = 0.37
	warning.hide()
	if is_instance_valid(laser_line):
		laser_line.hide()
	if is_instance_valid(armor_glow_mesh):
		armor_glow_mesh.hide()
	feedback.show()

	if health == 0:
		_finish_defeat("takedown" if bool(move.get("takedown", false)) else "combat")
	elif broke_now:
		last_hit_outcome = "posture_broken"
	elif shattered_armor:
		last_hit_outcome = "armor_shatter"
	elif broke_shield:
		last_hit_outcome = "shield_break"
	else:
		last_hit_outcome = "hit"

func reset_state(at: Vector3, start_heading: Vector3 = Vector3.BACK) -> void:
	if is_instance_valid(fall_tween):
		fall_tween.kill()
		fall_tween = null
	position = at
	velocity = Vector3.ZERO
	move_and_slide()
	active = true
	health = maximum
	posture = 0.0
	posture_broken = false
	broken_timer = 0.0
	posture_idle_timer = 0.0
	defeat_reason = ""
	last_hit_outcome = ""
	wall_bounce_armed = false
	_select_pattern(0)
	_release_token(false)
	can_start = true
	prep = 0.0
	cooldown = 0.20
	stagger = 0.0
	freeze = 0.0
	momentum = Vector3.ZERO
	heading = start_heading
	strike_pose = 0.0
	warning.hide()
	if is_instance_valid(laser_line):
		laser_line.hide()
	if is_instance_valid(armor_glow_mesh):
		armor_glow_mesh.hide()
	feedback.hide()
	lock_indicator.hide()
	if is_instance_valid(break_indicator):
		break_indicator.hide()
	body.position = Vector3.ZERO
	body.rotation = Vector3(0.0, atan2(heading.x, heading.z), 0.0)
	if arms.size() >= 2:
		arms[0].rotation = Vector3.ZERO
		arms[1].rotation = Vector3.ZERO
		arms[1].position.z = 0.04
	reset_physics_interpolation()
	set_physics_process(true)

func _attack_priority(distance: float) -> float:
	return float(spec.get("token_priority", 1.0)) * 10.0 - distance

func _update_laser_visual() -> void:
	if not is_instance_valid(laser_line):
		return
	if behavior != RANGED or prep <= 0.0 or not active:
		laser_line.hide()
		return
	var start := global_position + Vector3.UP * 1.05
	var max_len := range_of_attack()
	var end := start + heading * max_len
	_terrain_ray.from = start
	_terrain_ray.to = end
	var hit := get_world_3d().direct_space_state.intersect_ray(_terrain_ray)
	var beam_len := max_len
	if not hit.is_empty():
		beam_len = clampf((Vector3(hit["position"]) - start).length(), 0.25, max_len)
	laser_line.position = Vector3(heading.x * beam_len * 0.5, 1.05, heading.z * beam_len * 0.5)
	laser_line.rotation = Vector3(0.0, atan2(heading.x, heading.z), 0.0)
	laser_line.scale = Vector3(1.0, 1.0, beam_len)
	laser_line.show()

func _check_wall_bounce() -> void:
	if not wall_bounce_armed or not active:
		return
	if stagger <= 0.0 and is_on_floor():
		wall_bounce_armed = false
		return
	var speed_xz := Vector2(momentum.x, momentum.z).length()
	if speed_xz < WALL_BOUNCE_MIN_SPEED:
		return
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var normal := col.get_normal()
		var n_xz := Vector2(normal.x, normal.z)
		if absf(normal.y) >= 0.55 or n_xz.length() < 0.65:
			continue
		var n_dir := Vector3(n_xz.x, 0.0, n_xz.y).normalized()
		var mom_dir := Vector3(momentum.x, 0.0, momentum.z).normalized()
		if mom_dir.dot(n_dir) > -0.35:
			continue
		wall_bounce_armed = false
		var in_vel := Vector3(momentum.x, 0.0, momentum.z)
		var reflected := in_vel.bounce(n_dir)
		if reflected.dot(n_dir) < 1.2:
			reflected = n_dir * maxf(speed_xz * 0.70, 3.4)
		else:
			reflected = reflected.normalized() * maxf(speed_xz * 0.72, 3.4)
		momentum = reflected
		velocity.x = momentum.x
		velocity.z = momentum.z
		velocity.y = maxf(velocity.y, 2.2)
		stagger = maxf(stagger, 0.42)
		health = maxi(0, health - WALL_BOUNCE_DAMAGE)
		feedback.show()
		if health == 0:
			wall_bounced.emit(self, col.get_position(), n_dir)
			_finish_defeat("wall_bounce")
		else:
			_add_posture(WALL_BOUNCE_POSTURE)
			wall_bounced.emit(self, col.get_position(), n_dir)
		return

func _physics_process(delta: float) -> void:
	if not active or not is_instance_valid(destination):
		if not active:
			feedback.hide()
			if is_instance_valid(laser_line):
				laser_line.hide()
		return
	if not engaged:
		feedback.hide()
		warning.hide()
		if is_instance_valid(laser_line):
			laser_line.hide()
		prep = 0.0
		strike_pose = 0.0
		velocity.y -= 20.0 * delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if global_position.y < fall_y_threshold:
			_finish_defeat("fall")
			return
		body.rotation.x = lerpf(body.rotation.x, -0.26 if not is_on_floor() else 0.0, minf(1.0, delta * 12.0))
		body.rotation.y = lerp_angle(body.rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 15.0))
		arms[0].rotation.x = 0.0
		arms[1].rotation.x = 0.0
		arms[1].position.z = 0.04
		return
	if freeze > 0.0:
		freeze = maxf(freeze - delta, 0.0)
		return
	feedback.hide()
	velocity.y -= 20.0 * delta

	if not posture_broken and posture > 0.0:
		posture_idle_timer += delta
		if posture_idle_timer >= POSTURE_DECAY_DELAY:
			posture = maxf(0.0, posture - POSTURE_DECAY_RATE * delta)

	var offset := destination.global_position - global_position
	var height := offset.y
	offset.y = 0.0
	var distance := offset.length()
	var direction := offset.normalized() if distance > 0.001 else heading
	var motion := Vector3.ZERO
	var move_speed := float(spec.get("move_speed", 2.85))

	if posture_broken:
		broken_timer = maxf(broken_timer - delta, 0.0)
		if stagger > 0.0:
			stagger = maxf(stagger - delta, 0.0)
			momentum = momentum.move_toward(Vector3.ZERO, delta * 10.0)
			motion = momentum
		elif not is_on_floor():
			motion = momentum * 0.33
		else:
			momentum = Vector3.ZERO
			motion = Vector3.ZERO
		if broken_timer <= 0.0:
			reset_posture()
	elif stagger > 0.0:
		stagger = maxf(stagger - delta, 0.0)
		momentum = momentum.move_toward(Vector3.ZERO, delta * 10.0)
		motion = momentum
	elif not is_on_floor():
		motion = momentum * 0.33
	elif prep > 0.0:
		wall_bounce_armed = false
		prep = maxf(prep - delta, 0.0)
		var windup := maxf(float(pattern["windup"]), 0.01)
		var charge := 1.0 - prep / windup
		if behavior == RANGED and charge < 0.68 and distance > 0.01:
			heading = heading.lerp(direction, minf(1.0, delta * 5.0)).normalized()
			warning.rotation.y = atan2(heading.x, heading.z)
		if str(pattern.get("kind", "melee")) != "hazard_zone":
			warning.set_charge(charge)
		body.rotation.x = -0.20 * charge
		if is_instance_valid(armor_glow_mesh):
			armor_glow_mesh.visible = bool(pattern.get("super_armor", false))
		if prep <= 0.0:
			warning.hide()
			if is_instance_valid(laser_line):
				laser_line.hide()
			if is_instance_valid(armor_glow_mesh):
				armor_glow_mesh.hide()
			body.rotation.x = 0.0
			strike_pose = 0.18
			cooldown = float(pattern["recovery"])
			_release_token(true)
			var kind_str := str(pattern.get("kind", "melee"))
			if kind_str == "hazard_zone":
				var target_pos := destination.global_position
				hazard_requested.emit(
					self,
					target_pos,
					float(pattern.get("hazard_radius", 2.2)),
					float(pattern.get("hazard_delay", 0.90)),
					int(pattern["damage"])
				)
			else:
				attack_landed.emit(self, int(pattern["damage"]))
			if attacks.size() > 1:
				_select_pattern(attack_index + 1)
	else:
		wall_bounce_armed = false
		if is_instance_valid(armor_glow_mesh):
			armor_glow_mesh.hide()
		cooldown = maxf(cooldown - delta, 0.0)
		heading = direction
		var max_h := 2.2 if behavior == RANGED or str(pattern.get("kind", "")) == "hazard_zone" else 1.1
		var start_range := range_of_attack() * 0.94
		var can_attack_now := can_start and distance < start_range and cooldown <= 0.0 and absf(height) < max_h
		if can_attack_now and behavior == RANGED and distance < 2.0:
			can_attack_now = false
		if can_attack_now:
			var granted := true
			if token_manager != null:
				granted = token_manager.request_token(self, _attack_priority(distance))
			if granted:
				prep = float(pattern["windup"])
				if str(pattern.get("kind", "melee")) != "hazard_zone":
					warning.rotation.y = atan2(heading.x, heading.z)
					warning.set_charge(0.0)
					warning.show()
		if prep <= 0.0:
			if behavior == RANGED:
				var min_r := float(spec.get("preferred_min_range", 5.5))
				var max_r := float(spec.get("preferred_max_range", 9.0))
				if distance < min_r and absf(height) < 2.2:
					motion = -direction * (move_speed * 0.90)
				elif distance > max_r and absf(height) < 2.2:
					motion = direction * move_speed
			else:
				var approach_threshold := 2.75 * 0.76 if behavior == ELITE and attack_index == 0 else range_of_attack() * 0.76
				if distance > approach_threshold and absf(height) < 1.35:
					motion = direction * move_speed

	if has_move_bounds and stagger <= 0.0 and is_on_floor() and not posture_broken:
		if global_position.x < move_bounds.position.x:
			motion.x = maxf(motion.x, 0.0)
		if global_position.x > move_bounds.end.x:
			motion.x = minf(motion.x, 0.0)
		if global_position.z < move_bounds.position.y:
			motion.z = maxf(motion.z, 0.0)
		if global_position.z > move_bounds.end.y:
			motion.z = minf(motion.z, 0.0)

	velocity.x = motion.x
	velocity.z = motion.z
	move_and_slide()
	_check_wall_bounce()
	if not active:
		return

	_update_laser_visual()

	if posture_broken:
		body.position.y = lerpf(body.position.y, -0.14, minf(1.0, delta * 12.0))
		body.rotation.x = lerpf(body.rotation.x, 0.34, minf(1.0, delta * 12.0))
	else:
		body.position.y = lerpf(body.position.y, 0.0, minf(1.0, delta * 12.0))
		body.rotation.x = lerpf(body.rotation.x, -0.26 if not is_on_floor() else 0.0, minf(1.0, delta * 12.0)) if prep <= 0.0 else body.rotation.x

	if global_position.y < fall_y_threshold:
		_finish_defeat("fall")
		return
	body.rotation.y = lerp_angle(body.rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 15.0))
	strike_pose = maxf(strike_pose - delta, 0.0)
	var swing := strike_pose / 0.18
	arms[0].rotation.x = -swing * (0.78 if behavior == GUARD else 0.24)
	arms[1].rotation.x = -swing * 1.16
	arms[1].position.z = 0.04 + swing * 0.35
