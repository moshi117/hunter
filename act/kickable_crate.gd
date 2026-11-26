extends CharacterBody3D

signal impacted_enemy(crate: CharacterBody3D, enemy: CharacterBody3D, hit_pos: Vector3)
signal shattered(crate: CharacterBody3D, pos: Vector3)

const CRATE_DAMAGE := 24
const CRATE_POSTURE := 45.0
const LAUNCH_SPEED := 14.5
const MAX_FLIGHT_TIME := 0.95

var home_position := Vector3.ZERO
var zone_key := ""
var intact := true
var launched := false
var launch_dir := Vector3.ZERO
var flight_timer := 0.0
var target_list: Array[CharacterBody3D] = []
var hit_enemy_ids := {}
var mesh_node: MeshInstance3D
var col_node: CollisionShape3D

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.95, 0.95, 0.95)
	shape.shape = box
	shape.position = Vector3(0.0, 0.475, 0.0)
	add_child(shape)
	col_node = shape

	var mesh := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.95, 0.95, 0.95)
	mesh.mesh = bmesh
	mesh.position = Vector3(0.0, 0.475, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c98b4e")
	mat.roughness = 0.72
	mat.metallic = 0.08
	mat.emission_enabled = true
	mat.emission = Color("e09d55")
	mat.emission_energy_multiplier = 0.18
	mesh.material_override = mat
	add_child(mesh)
	mesh_node = mesh
	home_position = position

func configure(pos: Vector3, zone: String) -> void:
	position = pos
	home_position = pos
	zone_key = zone

func reset_crate() -> void:
	intact = true
	launched = false
	launch_dir = Vector3.ZERO
	flight_timer = 0.0
	hit_enemy_ids.clear()
	velocity = Vector3.ZERO
	position = home_position
	visible = true
	if is_instance_valid(col_node):
		col_node.disabled = false
	reset_physics_interpolation()

func launch(direction: Vector3, enemies: Array[CharacterBody3D]) -> bool:
	if not intact or launched:
		return false
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.001:
		flat = Vector3.RIGHT
	launch_dir = flat.normalized()
	launched = true
	flight_timer = MAX_FLIGHT_TIME
	target_list = enemies
	hit_enemy_ids.clear()
	velocity = launch_dir * LAUNCH_SPEED
	return true

func _shatter() -> void:
	if not intact:
		return
	intact = false
	launched = false
	velocity = Vector3.ZERO
	visible = false
	if is_instance_valid(col_node):
		col_node.disabled = true
	shattered.emit(self, global_position + Vector3.UP * 0.5)

func _physics_process(delta: float) -> void:
	if not intact or not launched:
		return
	flight_timer -= delta
	velocity = launch_dir * LAUNCH_SPEED
	move_and_slide()

	for guard in target_list:
		if not is_instance_valid(guard) or not guard.active:
			continue
		var gid := guard.get_instance_id()
		if hit_enemy_ids.has(gid):
			continue
		var delta_pos := guard.global_position - global_position
		if absf(delta_pos.y) <= 1.3 and Vector2(delta_pos.x, delta_pos.z).length() <= 1.15:
			hit_enemy_ids[gid] = true
			guard.hurt({
				"damage": CRATE_DAMAGE,
				"push": 2.4,
				"stop": 0.04,
				"stun": 0.55,
				"guard_break": true,
				"posture_damage": CRATE_POSTURE,
			}, launch_dir)
			impacted_enemy.emit(self, guard, guard.global_position + Vector3.UP * 0.9)
			_shatter()
			return

	var hit_wall := false
	for i in range(get_slide_collision_count()):
		var normal := get_slide_collision(i).get_normal()
		if absf(normal.y) < 0.55:
			hit_wall = true
			break
	if hit_wall or flight_timer <= 0.0:
		_shatter()
