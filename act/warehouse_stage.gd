extends Node3D

const Markers = preload("res://act/stage_markers.gd")
const KickableCrateScript = preload("res://act/kickable_crate.gd")
const CC0 = preload("res://world/cc0_materials.gd")
const ArtLib = preload("res://art_library.gd")

var materials := {}
var gates := {}
var zone_triggers := {}
var install_service_walkway := false
var kickable_crates: Array[CharacterBody3D] = []
var finish_marker: MeshInstance3D
var technician_visual: Node3D

func _ready() -> void:
	_build_environment()
	_build_geometry()
	_build_gates()
	_build_zone_triggers()
	_build_kickable_crates()
	_build_technician_marker()

func _mat(hex: String, rough: float = 0.82, metal: float = 0.08, emit_energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s" % [hex, rough, metal, emit_energy]
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = rough
		m.metallic = metal
		if emit_energy > 0.0:
			m.emission_enabled = true
			m.emission = Color(hex)
			m.emission_energy_multiplier = emit_energy
		materials[key] = m
	return materials[key]

func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = CC0.make_sky_material("night", 0.52)
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb8d4")
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_light_color = Color("1a2a38")
	env.fog_density = 0.0072
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	moon.light_color = Color("d8e8ff")
	moon.light_energy = 1.25
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 70.0
	add_child(moon)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24.0, 148.0, 0.0)
	rim.light_color = Color("7fc3b5")
	rim.light_energy = 0.42
	rim.shadow_enabled = false
	add_child(rim)

func _add_solid_box(parent: Node3D, node_name: String, center: Vector3, size: Vector3, mat: Material, shadow: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	if node_name.begins_with("FloorZoneC"):
		body.set_meta("footstep_surface", "metal")

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)

	var mesh_inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_inst.mesh = mesh
	mesh_inst.material_override = mat
	if not shadow:
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_inst)

	parent.add_child(body)
	return body

func _add_visual_box(parent: Node3D, center: Vector3, size: Vector3, mat: Material, shadow: bool = false) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_inst.mesh = mesh
	mesh_inst.position = center
	mesh_inst.material_override = mat
	if not shadow:
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_inst)
	return mesh_inst

func _build_geometry() -> void:
	var geo := Node3D.new()
	geo.name = "WarehouseGeometry"
	add_child(geo)

	var floor_a := ArtLib.make_tiled_material("warehouse_floor_concrete.png", Color("c8d8e2"), Vector3.ONE * 0.28, 0.84, 0.05)
	var floor_b := ArtLib.make_tiled_material("warehouse_floor_concrete.png", Color("bacad6"), Vector3.ONE * 0.28, 0.84, 0.06)
	var floor_c := ArtLib.make_tiled_material("warehouse_catwalk_metal.png", Color("cddce6"), Vector3.ONE * 0.42, 0.62, 0.34)
	var floor_d := ArtLib.make_tiled_material("warehouse_floor_concrete.png", Color("b2c4d0"), Vector3.ONE * 0.26, 0.82, 0.08)
	var wall_mat := ArtLib.make_tiled_material("warehouse_wall_corrugated.png", Color("cad8e2"), Vector3.ONE * 0.28, 0.74, 0.22)
	var wall_accent := ArtLib.make_tiled_material("warehouse_wall_corrugated.png", Color("9db2c0"), Vector3.ONE * 0.28, 0.72, 0.26)
	var crate_teal := ArtLib.make_tiled_material("warehouse_crate_teal.png", Color("eaf6f8"), Vector3.ONE * 0.52, 0.68, 0.16)
	var crate_amber := ArtLib.make_tiled_material("warehouse_crate_amber.png", Color("f5eae0"), Vector3.ONE * 0.52, 0.72, 0.12)
	var stripe_gold := _mat("dfaf6e", 0.55, 0.0, 0.35)
	var beacon_mint := _mat("7be0be", 0.35, 0.0, 0.85)
	var pit_dark := _mat("141e27", 0.95, 0.0)

	# Visual pit floor below chasm and edges.
	_add_visual_box(geo, Vector3(3.0, -4.8, 0.0), Vector3(110.0, 0.2, 34.0), pit_dark, false)

	# --- Zone A: Outer Loading Yard (x: -44 .. -20) ---
	_add_solid_box(geo, "FloorZoneA", Vector3(-32.0, -0.32, 0.0), Vector3(24.0, 0.64, 17.0), floor_a, false)
	_add_solid_box(geo, "WallZoneA_W", Vector3(-44.3, 1.6, 0.0), Vector3(0.6, 3.2, 17.4), wall_mat)
	_add_solid_box(geo, "WallZoneA_N", Vector3(-32.0, 1.1, -8.75), Vector3(24.6, 2.2, 0.5), wall_accent)
	_add_solid_box(geo, "WallZoneA_S", Vector3(-32.0, 1.1, 8.75), Vector3(24.6, 2.2, 0.5), wall_accent)
	_add_solid_box(geo, "CrateA_North", Vector3(-35.2, 0.8, -5.8), Vector3(3.2, 1.6, 2.2), crate_teal)
	_add_visual_box(geo, Vector3(-39.4, 0.02, 0.0), Vector3(0.18, 0.03, 15.8), stripe_gold)
	_add_visual_box(geo, Vector3(-20.4, 0.02, 0.0), Vector3(0.18, 0.03, 15.8), stripe_gold)

	# --- Zone B: Rack Aisle with real LOS cover (x: -20 .. +4) ---
	_add_solid_box(geo, "FloorZoneB", Vector3(-8.0, -0.32, 0.0), Vector3(24.0, 0.64, 17.0), floor_b, false)
	_add_solid_box(geo, "WallZoneB_N", Vector3(-8.0, 1.7, -8.75), Vector3(24.0, 3.4, 0.5), wall_mat)
	_add_solid_box(geo, "WallZoneB_S", Vector3(-8.0, 1.7, 8.75), Vector3(24.0, 3.4, 0.5), wall_mat)
	# Cargo cover crates in Zone B (block RANGED electric bolts on layer 1)
	_add_solid_box(geo, "CoverCrateB1", Vector3(-12.5, 0.9, -2.6), Vector3(2.2, 1.8, 2.2), crate_amber)
	_add_solid_box(geo, "CoverCrateB2", Vector3(-8.0, 0.9, 2.9), Vector3(2.4, 1.8, 2.2), crate_teal)
	_add_solid_box(geo, "CoverCrateB3", Vector3(-4.2, 0.9, -2.6), Vector3(2.2, 1.8, 2.2), crate_amber)
	_add_visual_box(geo, Vector3(3.6, 0.02, 0.0), Vector3(0.18, 0.03, 15.8), stripe_gold)

	# --- Zone C: Recovery Catwalk & Air-Burst Gap (x: +4 .. +26, gap x: 11.2 .. 16.0) ---
	_add_solid_box(geo, "FloorZoneC_W", Vector3(7.6, -0.32, 0.0), Vector3(7.2, 0.64, 14.0), floor_c, false)
	_add_solid_box(geo, "FloorZoneC_E", Vector3(21.0, -0.32, 0.0), Vector3(10.0, 0.64, 14.0), floor_c, false)
	if install_service_walkway:
		_add_solid_box(geo, "ZoneCServiceWalkway", Vector3(13.6, -0.14, 0.0), Vector3(4.84, 0.28, 3.2), floor_c, false)
	# North guard rail along both decks; South edge on East deck left open for fall knock-offs!
	_add_solid_box(geo, "RailZoneC_WN", Vector3(7.6, 0.65, -7.2), Vector3(7.2, 1.3, 0.4), wall_accent)
	_add_solid_box(geo, "RailZoneC_WS", Vector3(7.6, 0.65, 7.2), Vector3(7.2, 1.3, 0.4), wall_accent)
	_add_solid_box(geo, "RailZoneC_EN", Vector3(21.0, 0.65, -7.2), Vector3(10.0, 1.3, 0.4), wall_accent)
	# Yellow takeoff & landing hazard lines
	_add_visual_box(geo, Vector3(11.0, 0.025, 0.0), Vector3(0.24, 0.04, 13.6), stripe_gold)
	_add_visual_box(geo, Vector3(16.2, 0.025, 0.0), Vector3(0.24, 0.04, 13.6), stripe_gold)
	_add_visual_box(geo, Vector3(21.0, 0.025, 6.85), Vector3(9.6, 0.04, 0.22), stripe_gold)

	# --- Zone D: Core Loading Platform / Elite Arena (x: +26 .. +50) ---
	_add_solid_box(geo, "FloorZoneD", Vector3(38.0, -0.32, 0.0), Vector3(24.0, 0.64, 18.0), floor_d, false)
	# Solid walls around Zone D for wall-bounce interactions
	_add_solid_box(geo, "WallZoneD_N", Vector3(38.0, 1.8, -9.25), Vector3(24.6, 3.6, 0.5), wall_mat)
	_add_solid_box(geo, "WallZoneD_S", Vector3(38.0, 1.8, 9.25), Vector3(24.6, 3.6, 0.5), wall_mat)
	_add_solid_box(geo, "WallZoneD_E", Vector3(50.3, 1.8, 0.0), Vector3(0.6, 3.6, 19.0), wall_mat)
	# Overhead light strip beacons marking progression eastwards
	for bx in [-32.0, -8.0, 7.6, 21.0, 38.0]:
		_add_visual_box(geo, Vector3(bx, 4.4, -7.8), Vector3(4.6, 0.14, 0.22), beacon_mint)
		_add_visual_box(geo, Vector3(bx, 4.4, 7.8), Vector3(4.6, 0.14, 0.22), beacon_mint)

func _build_gates() -> void:
	var gate_root := Node3D.new()
	gate_root.name = "SecurityGates"
	add_child(gate_root)

	var gate_specs := {
		"A": {"x": -20.0, "z_span": 16.8},
		"B": {"x": 4.0, "z_span": 14.0},
		"C": {"x": 26.0, "z_span": 14.0},
	}
	var locked_mat := ArtLib.make_tiled_material("warehouse_gate_shutter.png", Color("f2d8d0"), Vector3.ONE * 0.36, 0.58, 0.28, 0.16)
	for key in gate_specs.keys():
		var spec: Dictionary = gate_specs[key]
		var body := StaticBody3D.new()
		body.name = "Gate" + key
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(float(spec["x"]), 1.6, 0.0)

		var shape := CollisionShape3D.new()
		shape.name = "CollisionShape"
		var box := BoxShape3D.new()
		box.size = Vector3(0.55, 3.2, float(spec["z_span"]))
		shape.shape = box
		body.add_child(shape)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "Mesh"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.28, 2.8, float(spec["z_span"]) - 0.4)
		mesh_inst.mesh = mesh
		mesh_inst.material_override = locked_mat
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mesh_inst)

		gate_root.add_child(body)
		gates[key] = body
		set_gate_locked(key, false)

func set_gate_locked(key: String, locked: bool) -> void:
	if not gates.has(key):
		return
	var body: StaticBody3D = gates[key]
	body.visible = locked
	body.collision_layer = 1 if locked else 0
	var shape := body.get_node_or_null("CollisionShape") as CollisionShape3D
	if shape != null:
		shape.disabled = not locked

func _build_zone_triggers() -> void:
	var triggers_root := Node3D.new()
	triggers_root.name = "ZoneTriggers"
	add_child(triggers_root)

	var specs := {
		"A": {"center": Vector3(-31.2, 1.2, 0.0), "size": Vector3(16.6, 3.0, 15.6)},
		"B": {"center": Vector3(-8.0, 1.2, 0.0), "size": Vector3(18.0, 3.0, 15.6)},
		"C": {"center": Vector3(20.6, 1.2, 0.0), "size": Vector3(8.6, 3.0, 13.0)},
		"D": {"center": Vector3(38.5, 1.2, 0.0), "size": Vector3(18.0, 3.0, 16.8)},
	}
	for key in specs.keys():
		var spec: Dictionary = specs[key]
		var area := Area3D.new()
		area.name = "TriggerZone" + key
		area.collision_layer = 0
		area.collision_mask = 2
		area.monitoring = true
		area.monitorable = false
		area.position = spec["center"]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec["size"]
		shape.shape = box
		area.add_child(shape)
		triggers_root.add_child(area)
		zone_triggers[key] = area

func _build_kickable_crates() -> void:
	var crates_root := Node3D.new()
	crates_root.name = "KickableCrates"
	add_child(crates_root)
	var placements := [
		{"zone": "A", "pos": Vector3(-33.0, 0.0, 0.0)},
		{"zone": "B", "pos": Vector3(-13.8, 0.0, 0.5)},
		{"zone": "D", "pos": Vector3(33.2, 0.0, 1.8)},
		{"zone": "D", "pos": Vector3(33.2, 0.0, -2.2)},
	]
	for item in placements:
		var crate := KickableCrateScript.new()
		crate.configure(item["pos"], str(item["zone"]))
		crates_root.add_child(crate)
		kickable_crates.append(crate)

func reset_zone_crates(zone_key: String) -> void:
	for crate in kickable_crates:
		if is_instance_valid(crate) and crate.zone_key == zone_key:
			crate.reset_crate()

func _build_technician_marker() -> void:
	var exit_pos := Vector3(47.0, 0.04, 0.0)
	var pad := BoxMesh.new()
	pad.size = Vector3(2.4, 0.06, 2.4)
	finish_marker = MeshInstance3D.new()
	finish_marker.name = "finish_marker"
	finish_marker.mesh = pad
	finish_marker.position = exit_pos
	finish_marker.material_override = _mat("7ce0ba", 0.4, 0.0, 0.72)
	finish_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(finish_marker)
	finish_marker.hide()

	# Simple technician silhouette & case waiting behind Zone D
	technician_visual = Node3D.new()
	technician_visual.name = "TechnicianMarker"
	technician_visual.position = Vector3(47.8, 0.0, -0.6)
	add_child(technician_visual)
	var coat := _mat("d6deda", 0.85, 0.0)
	var dark := _mat("2e3c48", 0.85, 0.0)
	var skin := _mat("e3b89e", 0.8, 0.0)
	_add_visual_box(technician_visual, Vector3(0.0, 0.42, 0.0), Vector3(0.36, 0.84, 0.24), dark, true)
	_add_visual_box(technician_visual, Vector3(0.0, 1.12, 0.0), Vector3(0.44, 0.62, 0.28), coat, true)
	_add_visual_box(technician_visual, Vector3(0.0, 1.56, 0.0), Vector3(0.24, 0.26, 0.24), skin, true)
	_add_visual_box(technician_visual, Vector3(-0.38, 0.22, 0.24), Vector3(0.42, 0.34, 0.24), _mat("4d6d7a", 0.6, 0.25), true)

func get_zone_trigger(key: String) -> Area3D:
	return zone_triggers.get(key, null)
