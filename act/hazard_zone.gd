class_name HazardZone
extends Node3D

signal erupted(zone: HazardZone, origin: Vector3, radius: float, damage: int)

var radius := 2.2
var delay := 0.90
var elapsed := 0.0
var damage := 18
var active := true
var source: CharacterBody3D = null

var _fill_mesh: MeshInstance3D
var _fill_mat: StandardMaterial3D
var _inner_disc: MeshInstance3D
var _ring_mesh: MeshInstance3D

func configure(at: Vector3, zone_radius: float = 2.2, zone_delay: float = 0.90, zone_damage: int = 18, owner_enemy: CharacterBody3D = null) -> void:
	position = at + Vector3(0.0, 0.04, 0.0)
	radius = maxf(0.4, zone_radius)
	delay = maxf(0.15, zone_delay)
	damage = zone_damage
	source = owner_enemy
	elapsed = 0.0
	active = true

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_visuals()

func _build_visuals() -> void:
	_fill_mat = _make_mat(Color("ff444f"), 0.16)
	_fill_mesh = MeshInstance3D.new()
	_fill_mesh.mesh = _build_disc_mesh(radius, 32, _fill_mat)
	_fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fill_mesh)

	var inner_mat := _make_mat(Color("ff5757"), 0.34)
	_inner_disc = MeshInstance3D.new()
	_inner_disc.mesh = _build_disc_mesh(radius, 32, inner_mat)
	_inner_disc.position.y = 0.005
	_inner_disc.scale = Vector3(0.05, 1.0, 0.05)
	_inner_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_inner_disc)

	var ring_mat := _make_mat(Color("ff7077"), 0.92)
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = _build_ring_mesh(radius - 0.075, radius, 32, ring_mat)
	_ring_mesh.position.y = 0.008
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_mesh)

func _make_mat(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, alpha)
	return mat

func _build_disc_mesh(r: float, segments: int, mat: Material) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		var b := TAU * float(i + 1) / float(segments)
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(Vector3(sin(a) * r, 0.0, cos(a) * r))
		mesh.surface_add_vertex(Vector3(sin(b) * r, 0.0, cos(b) * r))
	mesh.surface_end()
	return mesh

func _build_ring_mesh(r_in: float, r_out: float, segments: int, mat: Material) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		var b := TAU * float(i + 1) / float(segments)
		var p1 := Vector3(sin(a) * r_out, 0.0, cos(a) * r_out)
		var p2 := Vector3(sin(b) * r_out, 0.0, cos(b) * r_out)
		var p3 := Vector3(sin(b) * r_in, 0.0, cos(b) * r_in)
		var p4 := Vector3(sin(a) * r_in, 0.0, cos(a) * r_in)
		for pt in [p1, p2, p3, p1, p3, p4]:
			mesh.surface_add_vertex(pt)
	mesh.surface_end()
	return mesh

func contains_point(point: Vector3) -> bool:
	if absf(point.y - global_position.y) > 1.35:
		return false
	var dx := point.x - global_position.x
	var dz := point.z - global_position.z
	return dx * dx + dz * dz <= radius * radius

func _physics_process(delta: float) -> void:
	if not active:
		return
	elapsed += delta
	var ratio := clampf(elapsed / delay, 0.0, 1.0)
	if is_instance_valid(_inner_disc):
		var s := lerpf(0.08, 1.0, ratio)
		_inner_disc.scale = Vector3(s, 1.0, s)
	if is_instance_valid(_fill_mat):
		_fill_mat.albedo_color = Color(Color("ff444f"), lerpf(0.14, 0.42, ratio))
	if elapsed >= delay:
		active = false
		erupted.emit(self, global_position, radius, damage)
		queue_free()
