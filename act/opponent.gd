extends CharacterBody3D

const Warning = preload("attack_warning.gd")
signal attack_landed(opponent: CharacterBody3D, impact: int)
signal defeated(opponent: CharacterBody3D)
const STRIKER := 0
const GUARD := 1
const ATTACKS := [
	{"reach": 1.64, "arc": 0.39, "windup": 0.43, "recovery": 0.72, "damage": 10, "tone": Color("f4b972")},
	{"reach": 2.25, "arc": -0.48, "windup": 0.62, "recovery": 0.87, "damage": 14, "tone": Color("fc926f")},
]
var behavior := STRIKER
var health := 60
var maximum := 60
var destination: CharacterBody3D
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
var pattern: Dictionary
var feedback: MeshInstance3D
var warning: MeshInstance3D
var body: Node3D
var lock_indicator: Label3D
var body_color: StandardMaterial3D
var arms: Array[MeshInstance3D] = []
var strike_pose := 0.0
var fall_tween: Tween

func _ready() -> void:
	pattern = ATTACKS[behavior]
	maximum = custom_max_health if custom_max_health > 0 else (78 if behavior == GUARD else 56)
	health = maximum
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.57
	capsule.radius = 0.4
	shape.shape = capsule
	shape.position.y = 0.83
	add_child(shape)
	body = Node3D.new()
	add_child(body)
	body_color = tint(Color("657f96") if behavior == STRIKER else Color("777466"))
	part(Vector3(0, 1.00, 0), Vector3(0.82, 0.66, 0.56), body_color)
	part(Vector3(0, 1.46, 0), Vector3(0.43, 0.37, 0.42), tint(Color("263a49")))
	part(Vector3(0, 1.47, 0.224), Vector3(0.26, 0.08, 0.05), tint(Color("f89475"), 0.7))
	for x in [-0.415, 0.415]:
		arms.append(part(Vector3(x, 1.12, 0.04), Vector3(0.24, 0.52, 0.29), body_color))
	for x in [-0.24, 0.24]:
		part(Vector3(x, 0.37, 0), Vector3(0.24, 0.70, 0.33), tint(Color("374c5a")))
	if behavior == GUARD:
		part(Vector3(0.42, 0.91, 0.29), Vector3(0.43, 0.70, 0.14), tint(Color("b18a62")))
	feedback = part(Vector3(0, 1.064, 0.302), Vector3(0.79, 0.54, 0.02), tint(Color("d9fff1"), 1.1))
	feedback.hide()
	warning = Warning.new()
	warning.configure(pattern["reach"], pattern["arc"], pattern["tone"])
	add_child(warning)
	lock_indicator = Label3D.new()
	lock_indicator.text = "◆"
	lock_indicator.font_size = 32
	lock_indicator.pixel_size = 0.006
	lock_indicator.outline_size = 0
	lock_indicator.modulate = Color("b7f6df")
	lock_indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lock_indicator.position.y = 2.07
	add_child(lock_indicator)
	lock_indicator.hide()
	body.rotation = Vector3(0.0, atan2(heading.x, heading.z), 0.0)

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

func range_of_attack() -> float:
	return pattern["reach"]

func warns_at(point: Vector3) -> bool:
	var offset := point - global_position
	if absf(offset.y) > 1.24:
		return false
	offset.y = 0.0
	var distance := offset.length()
	return distance <= range_of_attack() and (distance <= 0.01 or heading.dot(offset / distance) >= float(pattern["arc"]) - 0.0001)

func hurt(move: Dictionary, direction: Vector3) -> void:
	if not active:
		return
	health = maxi(0, health - int(move["damage"]))
	momentum = direction * float(move["push"]) * 2.15
	var lift := float(move.get("lift", 0.0))
	if lift > 0.0:
		velocity.y = maxf(velocity.y, lift)
	stagger = maxf(float(move.get("stun", 0.0)), 0.44 if float(move["push"]) >= 2.0 else 0.24)
	freeze = float(move["stop"])
	prep = 0.0
	strike_pose = 0.0
	cooldown = 0.37
	warning.hide()
	feedback.show()
	if health == 0:
		active = false
		lock_indicator.hide()
		if is_instance_valid(fall_tween):
			fall_tween.kill()
		fall_tween = create_tween().set_parallel()
		fall_tween.tween_property(body, "rotation:z", 1.43, 0.28).set_trans(Tween.TRANS_QUAD)
		fall_tween.tween_property(body, "position:y", -0.54, 0.28)
		defeated.emit(self)

func reset_state(at: Vector3, start_heading: Vector3 = Vector3.BACK) -> void:
	if is_instance_valid(fall_tween):
		fall_tween.kill()
		fall_tween = null
	position = at
	velocity = Vector3.ZERO
	move_and_slide()
	active = true
	health = maximum
	can_start = true
	prep = 0.0
	cooldown = 0.20
	stagger = 0.0
	freeze = 0.0
	momentum = Vector3.ZERO
	heading = start_heading
	strike_pose = 0.0
	warning.hide()
	feedback.hide()
	lock_indicator.hide()
	body.position = Vector3.ZERO
	body.rotation = Vector3(0.0, atan2(heading.x, heading.z), 0.0)
	if arms.size() >= 2:
		arms[0].rotation = Vector3.ZERO
		arms[1].rotation = Vector3.ZERO
		arms[1].position.z = 0.04
	reset_physics_interpolation()
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	if not active or not is_instance_valid(destination):
		if not active:
			feedback.hide()
		return
	if not engaged:
		feedback.hide()
		warning.hide()
		prep = 0.0
		strike_pose = 0.0
		velocity.y -= 20.0 * delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if global_position.y < fall_y_threshold:
			hurt({"damage": health, "push": 0.0, "stop": 0.0}, Vector3.ZERO)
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
	var offset := destination.global_position - global_position
	var height := offset.y
	offset.y = 0.0
	var distance := offset.length()
	var direction := offset.normalized()
	var motion := Vector3.ZERO
	if stagger > 0.0:
		stagger = maxf(stagger - delta, 0.0)
		momentum = momentum.move_toward(Vector3.ZERO, delta * 10.0)
		motion = momentum
	elif not is_on_floor():
		motion = momentum * 0.33
	elif prep > 0.0:
		prep = maxf(prep - delta, 0.0)
		var charge := 1.0 - prep / float(pattern["windup"])
		warning.set_charge(charge)
		body.rotation.x = -0.20 * charge
		if prep <= 0.0:
			warning.hide()
			body.rotation.x = 0.0
			strike_pose = 0.18
			cooldown = pattern["recovery"]
			attack_landed.emit(self, pattern["damage"])
	else:
		cooldown = maxf(cooldown - delta, 0.0)
		heading = direction
		if can_start and distance < range_of_attack() * 0.94 and cooldown <= 0.0 and absf(height) < 1.1:
			prep = pattern["windup"]
			warning.rotation.y = atan2(heading.x, heading.z)
			warning.set_charge(0.0)
			warning.show()
		elif distance > range_of_attack() * 0.76 and absf(height) < 1.35:
			motion = direction * (2.05 if behavior == GUARD else 2.85)
	if has_move_bounds:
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
	body.rotation.x = lerpf(body.rotation.x, -0.26 if not is_on_floor() else 0.0, minf(1.0, delta * 12.0)) if prep <= 0.0 else body.rotation.x
	if global_position.y < fall_y_threshold:
		hurt({"damage": health, "push": 0.0, "stop": 0.0}, Vector3.ZERO)
	body.rotation.y = lerp_angle(body.rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 15.0))
	strike_pose = maxf(strike_pose - delta, 0.0)
	var swing := strike_pose / 0.18
	arms[0].rotation.x = -swing * (0.78 if behavior == GUARD else 0.24)
	arms[1].rotation.x = -swing * 1.16
	arms[1].position.z = 0.04 + swing * 0.35
