class_name ElectricBolt
extends Node3D

signal hit_fighter(bolt: ElectricBolt, hit_pos: Vector3, direction: Vector3, damage: int)
signal blocked_by_terrain(bolt: ElectricBolt, hit_pos: Vector3)

var velocity := Vector3.ZERO
var damage := 12
var max_distance := 14.0
var traveled := 0.0
var active := true
var source: CharacterBody3D = null
var target_fighter: CharacterBody3D = null

var _ray := PhysicsRayQueryParameters3D.new()
var _mesh: MeshInstance3D

func configure(origin: Vector3, dir: Vector3, speed: float, dmg: int, owner_enemy: CharacterBody3D, fighter_ref: CharacterBody3D, max_dist: float = 14.0) -> void:
	position = origin
	var normalized_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	velocity = normalized_dir * speed
	damage = dmg
	source = owner_enemy
	target_fighter = fighter_ref
	max_distance = max_dist
	traveled = 0.0
	active = true
	rotation = Vector3(0.0, atan2(normalized_dir.x, normalized_dir.z), 0.0)

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ray.collision_mask = 1
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, 0.68)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("7bf6ff")
	mat.emission_enabled = true
	mat.emission = Color("5ae4ff")
	mat.emission_energy_multiplier = 2.4
	_mesh = MeshInstance3D.new()
	_mesh.mesh = box
	_mesh.material_override = mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)

func _physics_process(delta: float) -> void:
	if not active:
		return
	var step := velocity * delta
	var prev_pos := global_position
	var next_pos := prev_pos + step

	_ray.from = prev_pos
	_ray.to = next_pos
	var space := get_world_3d().direct_space_state
	var terrain_hit := space.intersect_ray(_ray)
	if not terrain_hit.is_empty():
		var hit_point: Vector3 = terrain_hit.get("position", next_pos)
		active = false
		blocked_by_terrain.emit(self, hit_point)
		queue_free()
		return

	if is_instance_valid(target_fighter):
		var target_center := target_fighter.global_position + Vector3.UP * 0.90
		var closest := Geometry3D.get_closest_point_to_segment(target_center, prev_pos, next_pos)
		var horiz := Vector2(closest.x - target_center.x, closest.z - target_center.z).length()
		var vert := absf(closest.y - target_center.y)
		if horiz <= 0.56 and vert <= 0.96:
			active = false
			var hit_dir := Vector3(velocity.x, 0.0, velocity.z)
			hit_dir = hit_dir.normalized() if hit_dir.length_squared() > 0.001 else Vector3.FORWARD
			hit_fighter.emit(self, closest, hit_dir, damage)
			queue_free()
			return

	global_position = next_pos
	traveled += step.length()
	if traveled >= max_distance:
		active = false
		queue_free()
