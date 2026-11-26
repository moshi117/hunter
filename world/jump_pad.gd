extends Area3D

signal launched_player(pad: Node3D, player: CharacterBody3D)

var boost_velocity := Vector3(0.0, 12.8, 0.0)
var cooldown := 0.0
var ring_outer: MeshInstance3D
var ring_inner: MeshInstance3D
var beam_node: MeshInstance3D
var clock := 0.0

func configure(pos: Vector3, launch_vel: Vector3 = Vector3(0.0, 12.8, 0.0), label_text: String = "气浪风场") -> void:
	position = pos
	boost_velocity = launch_vel
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false

	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.55
	cyl.height = 1.6
	shape.shape = cyl
	shape.position = Vector3(0.0, 0.8, 0.0)
	add_child(shape)

	# Sci-fi vent pad base
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 1.55
	base_mesh.bottom_radius = 1.72
	base_mesh.height = 0.16
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.08, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("2d4c59")
	base_mat.roughness = 0.48
	base_mat.metallic = 0.42
	base.material_override = base_mat
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.visibility_range_end = 140.0
	add_child(base)

	# Glowing cyan wind rings
	var torus := TorusMesh.new()
	torus.inner_radius = 1.18
	torus.outer_radius = 1.38
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color("76f5e3")
	glow_mat.emission_enabled = true
	glow_mat.emission = Color("6defff")
	glow_mat.emission_energy_multiplier = 1.35

	ring_outer = MeshInstance3D.new()
	ring_outer.mesh = torus
	ring_outer.position = Vector3(0.0, 0.24, 0.0)
	ring_outer.rotation.x = PI * 0.5
	ring_outer.material_override = glow_mat
	ring_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_outer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ring_outer.visibility_range_end = 140.0
	add_child(ring_outer)

	ring_inner = MeshInstance3D.new()
	ring_inner.mesh = torus
	ring_inner.scale = Vector3(0.68, 0.68, 0.68)
	ring_inner.position = Vector3(0.0, 0.72, 0.0)
	ring_inner.rotation.x = PI * 0.5
	ring_inner.material_override = glow_mat
	ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_inner.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ring_inner.visibility_range_end = 140.0
	add_child(ring_inner)

	beam_node = MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 1.15
	beam_mesh.bottom_radius = 0.85
	beam_mesh.height = 4.2
	beam_node.mesh = beam_mesh
	beam_node.position = Vector3(0.0, 2.2, 0.0)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.45, 0.94, 0.96, 0.14)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.emission_enabled = true
	beam_mat.emission = Color("76f0ff")
	beam_mat.emission_energy_multiplier = 0.55
	beam_node.material_override = beam_mat
	beam_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam_node.visibility_range_end = 120.0
	add_child(beam_node)

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = "↑ " + label_text
	lbl.font_size = 28
	lbl.pixel_size = 0.0046
	lbl.outline_size = 3
	lbl.modulate = Color("9ef5ff")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 1.85, 0.0)
	lbl.visibility_range_end = 85.0
	add_child(lbl)

func try_launch(player: CharacterBody3D) -> bool:
	if cooldown > 0.0 or not is_instance_valid(player):
		return false
	if not overlaps_body(player):
		return false
	cooldown = 0.55
	player.velocity.y = boost_velocity.y
	if absf(boost_velocity.x) > 0.01:
		player.velocity.x = boost_velocity.x
	if absf(boost_velocity.z) > 0.01:
		player.velocity.z = boost_velocity.z
	if "can_air_burst" in player:
		player.can_air_burst = true
	launched_player.emit(self, player)
	return true

func _process(delta: float) -> void:
	clock += delta
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
	if is_instance_valid(ring_outer):
		ring_outer.position.y = 0.24 + fposmod(clock * 1.6, 1.8)
		var fade := 1.0 - fposmod(clock * 1.6, 1.8) / 1.8
		ring_outer.scale = Vector3.ONE * lerpf(0.85, 1.15, 1.0 - fade)
	if is_instance_valid(ring_inner):
		ring_inner.position.y = 0.24 + fposmod(clock * 1.6 + 0.9, 1.8)
