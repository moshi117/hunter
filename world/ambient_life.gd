extends Node3D

var drones: Array[Dictionary] = []
var bots: Array[Dictionary] = []
var clock := 0.0
var mat_body: StandardMaterial3D
var mat_trim: StandardMaterial3D
var mat_glow: StandardMaterial3D

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mat_body = StandardMaterial3D.new()
	mat_body.albedo_color = Color("e8f0f2")
	mat_body.roughness = 0.42
	mat_body.metallic = 0.22

	mat_trim = StandardMaterial3D.new()
	mat_trim.albedo_color = Color("3c6c75")
	mat_trim.roughness = 0.46
	mat_trim.metallic = 0.35

	mat_glow = StandardMaterial3D.new()
	mat_glow.albedo_color = Color("7cf5df")
	mat_glow.emission_enabled = true
	mat_glow.emission = Color("72f2e0")
	mat_glow.emission_energy_multiplier = 1.25

func add_patrol_drone(center: Vector3, radius_x: float, radius_z: float, altitude: float, speed: float = 0.45, phase: float = 0.0) -> void:
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(root)

	var hull := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.46
	sm.height = 0.52
	sm.radial_segments = 12
	sm.rings = 6
	hull.mesh = sm
	hull.material_override = mat_body
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull.visibility_range_end = 155.0
	root.add_child(hull)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.52
	tm.outer_radius = 0.62
	tm.rings = 14
	tm.ring_segments = 6
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.material_override = mat_trim
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visibility_range_end = 155.0
	root.add_child(ring)

	var eye := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.14, 0.16)
	eye.mesh = bm
	eye.position = Vector3(0.0, 0.0, 0.42)
	eye.material_override = mat_glow
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eye.visibility_range_end = 155.0
	root.add_child(eye)

	drones.append({
		"node": root,
		"center": center,
		"rx": radius_x,
		"rz": radius_z,
		"alt": altitude,
		"speed": speed,
		"phase": phase,
	})

func add_cleaning_bot(point_a: Vector3, point_b: Vector3, speed: float = 1.65, phase: float = 0.0) -> void:
	var root := make_cleaner()
	add_child(root)
	bots.append({"node": root, "a": point_a, "b": point_b, "speed": speed, "phase": phase})

func make_cleaner(beacon_color: Color = Color.TRANSPARENT) -> Node3D:
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.46
	cyl.height = 0.88
	cyl.radial_segments = 12
	body.mesh = cyl
	body.position = Vector3(0.0, 0.44, 0.0)
	body.material_override = mat_body
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.visibility_range_end = 115.0
	root.add_child(body)

	var band := MeshInstance3D.new()
	var band_m := CylinderMesh.new()
	band_m.top_radius = 0.44
	band_m.bottom_radius = 0.44
	band_m.height = 0.16
	band_m.radial_segments = 12
	band.mesh = band_m
	band.position = Vector3(0.0, 0.66, 0.0)
	band.material_override = mat_trim
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.visibility_range_end = 115.0
	root.add_child(band)

	var beacon := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.11
	bm.height = 0.22
	bm.radial_segments = 8
	bm.rings = 4
	beacon.mesh = bm
	beacon.position = Vector3(0.0, 0.94, 0.0)
	if beacon_color.a > 0.0:
		var alarm := mat_glow.duplicate() as StandardMaterial3D
		alarm.albedo_color = beacon_color
		alarm.emission = beacon_color
		beacon.material_override = alarm
	else:
		beacon.material_override = mat_glow
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.visibility_range_end = 115.0
	root.add_child(beacon)

	return root

func _process(delta: float) -> void:
	clock += delta
	for d in drones:
		var node: Node3D = d["node"]
		if not is_instance_valid(node):
			continue
		var angle := clock * float(d["speed"]) + float(d["phase"])
		var c: Vector3 = d["center"]
		var nx := c.x + cos(angle) * float(d["rx"])
		var nz := c.z + sin(angle) * float(d["rz"])
		var ny := float(d["alt"]) + sin(angle * 2.1) * 0.65
		var vx := -sin(angle) * float(d["rx"])
		var vz := cos(angle) * float(d["rz"])
		node.position = Vector3(nx, ny, nz)
		node.rotation.y = atan2(vx, vz)

	for b in bots:
		var node: Node3D = b["node"]
		if not is_instance_valid(node):
			continue
		var a: Vector3 = b["a"]
		var target_b: Vector3 = b["b"]
		var dist := maxf(1.0, a.distance_to(target_b))
		var cycle := fposmod((clock * float(b["speed"]) / dist) + float(b["phase"]), 2.0)
		var t := cycle if cycle <= 1.0 else (2.0 - cycle)
		var pos := a.lerp(target_b, t)
		var dir := (target_b - a) if cycle <= 1.0 else (a - target_b)
		node.position = pos
		if dir.length_squared() > 0.001:
			node.rotation.y = atan2(dir.x, dir.z)
