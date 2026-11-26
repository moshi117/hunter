extends RefCounted

const WaterShader = preload("res://shaders/anime_water.gdshader")
const CurtainShader = preload("res://shaders/anime_curtain_wall.gdshader")
const FoliageShader = preload("res://shaders/anime_foliage.gdshader")
const CC0 = preload("res://world/cc0_materials.gd")
const LandmarkMesh = preload("res://world/landmark_mesh.gd")

static var _meshes := {}
static var _mats := {}
static var _curtain_mats: Array[ShaderMaterial] = []

static func _mesh(kind: String) -> PrimitiveMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: PrimitiveMesh
	match kind:
		"sphere":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 14
			s.rings = 7
			m = s
		"cyl":
			var c := CylinderMesh.new()
			c.top_radius = 0.45
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 10
			c.rings = 1
			m = c
		"trunk":
			var t := CylinderMesh.new()
			t.top_radius = 0.28
			t.bottom_radius = 0.50
			t.height = 1.0
			t.radial_segments = 8
			t.rings = 1
			m = t
		"oct":
			var o := CylinderMesh.new()
			o.top_radius = 0.5
			o.bottom_radius = 0.5
			o.height = 1.0
			o.radial_segments = 8
			o.rings = 1
			m = o
		_:
			m = BoxMesh.new()
	_meshes[kind] = m
	return m

static func _plain_mat(hex: String, rough: float = 0.78, metal: float = 0.0, emit_e: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s:%s" % [hex, rough, metal, emit_e, alpha]
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	var c := Color(hex)
	c.a = alpha
	mat.albedo_color = c
	mat.roughness = rough
	mat.metallic = metal
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit_e > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(hex)
		mat.emission_energy_multiplier = emit_e
	_mats[key] = mat
	return mat

static func make_water_material(shallow_hex: String = "4cd4e0", deep_hex: String = "1d6e96") -> ShaderMaterial:
	var key := "water:%s:%s" % [shallow_hex, deep_hex]
	if _mats.has(key):
		return _mats[key]
	var sm := ShaderMaterial.new()
	sm.shader = WaterShader
	sm.set_shader_parameter("shallow_color", Color(shallow_hex, 0.90))
	sm.set_shader_parameter("deep_color", Color(deep_hex, 0.96))
	_mats[key] = sm
	return sm

static func make_curtain_wall(glass_hex: String = "5aa2bc", frame_hex: String = "d8e4ea", glow_hex: String = "ffe0a6", night_glow: float = 0.16) -> ShaderMaterial:
	var key := "curtain:%s:%s:%s" % [glass_hex, frame_hex, glow_hex]
	if _mats.has(key):
		var existing: ShaderMaterial = _mats[key]
		existing.set_shader_parameter("night_glow", night_glow)
		return existing
	var sm := ShaderMaterial.new()
	sm.shader = CurtainShader
	sm.set_shader_parameter("glass_tint", Color(glass_hex))
	sm.set_shader_parameter("frame_color", Color(frame_hex))
	sm.set_shader_parameter("room_glow", Color(glow_hex))
	sm.set_shader_parameter("night_glow", night_glow)
	var cw_path := "res://art/textures/anime_tower_curtainwall.png"
	if ResourceLoader.exists(cw_path):
		sm.set_shader_parameter("facade_tex", load(cw_path))
		sm.set_shader_parameter("use_facade_tex", true)
	_mats[key] = sm
	_curtain_mats.append(sm)
	return sm

static func sync_time_of_day(time_id: String) -> void:
	var glow := 0.14
	match time_id:
		"evening": glow = 0.65
		"night": glow = 1.25
		_: glow = 0.14
	for sm in _curtain_mats:
		if is_instance_valid(sm):
			sm.set_shader_parameter("night_glow", glow)

static func make_foliage_material(variant: String = "emerald") -> ShaderMaterial:
	var key := "foliage:" + variant
	if _mats.has(key):
		return _mats[key]
	var sm := ShaderMaterial.new()
	sm.shader = FoliageShader
	match variant:
		"sakura":
			sm.set_shader_parameter("base_color", Color("e696b2"))
			sm.set_shader_parameter("sunlit_color", Color("ffe4ee"))
			var sk_path := "res://art/textures/anime_sakura_canopy.png"
			if ResourceLoader.exists(sk_path):
				sm.set_shader_parameter("canopy_tex", load(sk_path))
				sm.set_shader_parameter("use_canopy_tex", true)
		"autumn":
			sm.set_shader_parameter("base_color", Color("cc8846"))
			sm.set_shader_parameter("sunlit_color", Color("f7d07c"))
		_:
			sm.set_shader_parameter("base_color", Color("408754"))
			sm.set_shader_parameter("sunlit_color", Color("86cc7a"))
	_mats[key] = sm
	return sm

static func _add_part(parent: Node3D, pos: Vector3, scale_v: Vector3, mat: Material, kind: String = "box", shadow: bool = false, vis_end: float = 0.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(kind)
	mi.position = pos
	mi.scale = scale_v
	mi.rotation = rot
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	parent.add_child(mi)
	return mi

static func _landmark(parent: Node3D, label: String, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = label
	root.position = pos
	parent.add_child(root)
	return root

static func _detail(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, end: float, begin: float = 0.0) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_begin = begin
	part.visibility_range_end = end
	parent.add_child(part)
	return part

static func _beam_batch(parent: Node3D, specs: Array, mat: Material, end: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec in specs:
		var from: Vector3 = spec[0]
		var to: Vector3 = spec[1]
		var delta := to - from
		var direction := delta.normalized()
		var width: float = spec[2]
		var axes := Basis(Quaternion(Vector3.UP, direction))
		var size := Vector3(width, delta.length(), width)
		surface.append_from(_mesh("box"), 0, Transform3D(axes.scaled_local(size), (from + to) * 0.5))
	_detail(parent, surface.commit(), mat, Vector3.ZERO, end)

static func _blocker(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)

static func add_academy_gate(art: Node3D, colliders: Node3D, pos: Vector3, stone: Material, metal: Material) -> void:
	var gate := _landmark(art, "AcademyGardenGate", pos)
	var silver := _plain_mat("e1edea", 0.63, 0.12)
	var warm_light := _plain_mat("ffe4ac", 0.39, 0.0, 0.65)
	var pillar := LandmarkMesh.loft([
		LandmarkMesh.chamfered_section(0.81, 1.16, 0.0, 0.19),
		LandmarkMesh.chamfered_section(0.81, 1.16, 0.23, 0.19),
		LandmarkMesh.chamfered_section(0.63, 0.91, 0.39, 0.14),
		LandmarkMesh.chamfered_section(0.54, 0.82, 2.62, 0.12),
		LandmarkMesh.chamfered_section(0.72, 0.98, 2.85, 0.18),
		LandmarkMesh.chamfered_section(0.64, 0.90, 3.06, 0.15),
	])
	for side: float in [-1.0, 1.0]:
		var x := side * 3.68
		_detail(gate, pillar, stone, Vector3(x, 0, 0), 185.0)
		_blocker(colliders, pos + Vector3(x, 1.41, 0), Vector3(1.44, 2.82, 1.88))
		_add_part(gate, Vector3(x, 1.7, -0.90), Vector3(0.38, 0.55, 0.14), metal, "box", false, 98.0)
		_add_part(gate, Vector3(x, 1.74, -0.986), Vector3(0.27, 0.36, 0.03), warm_light, "box", false, 98.0)
	var spring := Vector3(0.0, 2.78, 0.0)
	_detail(gate, LandmarkMesh.arch(Vector2(3.68, 2.42), 0.66, 1.70, 30), stone, spring, 120.0)
	_detail(gate, LandmarkMesh.arch(Vector2(3.68, 2.42), 0.66, 1.70, 12), stone, spring, 205.0, 120.0)
	for side: float in [-1.0, 1.0]:
		_detail(gate, LandmarkMesh.arch(Vector2(3.68, 2.42), 0.18, 0.12, 30), metal, spring + Vector3(0, 0, side * 0.88), 118.0)
		_detail(gate, LandmarkMesh.arch(Vector2(3.40, 2.15), 0.072, 0.052, 30), silver, spring + Vector3(0, 0, side * 0.87), 95.0)

static func add_aero_turbine(art: Node3D, pos: Vector3, height: float) -> Node3D:
	var root := _landmark(art, "AeroTurbine", pos)
	var shell := _plain_mat("e2edf2", 0.51, 0.15)
	var blade := _plain_mat("aabecc", 0.56, 0.16)
	var mint := _plain_mat("598c8b", 0.48, 0.29)
	var dark := _plain_mat("4c6874", 0.58, 0.24)
	var foot := Vector3(0.0, height, 0.0)
	var mast := CylinderMesh.new()
	mast.bottom_radius = 1.02
	mast.top_radius = 0.48
	mast.height = height
	mast.radial_segments = 22
	mast.rings = 2
	_detail(root, mast, shell, foot * 0.5, 280.0)
	_add_part(root, Vector3(0, 0.37, 0), Vector3(2.6, 0.74, 2.6), mint, "oct", false, 145.0)
	var sections: Array[PackedVector3Array] = []
	for profile: Vector3 in [Vector3(-1.75, 0.39, 0.39), Vector3(-1.46, 0.58, 0.57), Vector3(-0.28, 0.79, 0.69), Vector3(1.02, 0.74, 0.59), Vector3(1.54, 0.47, 0.40)]:
		var ring := PackedVector3Array()
		for k in range(18):
			var angle := -TAU * float(k) / 18.0
			ring.append(Vector3(cos(angle) * profile.y, sin(angle) * profile.z, profile.x))
		sections.append(ring)
	_detail(root, LandmarkMesh.loft(sections, true), shell, foot, 245.0)
	var louvers := []
	for side: float in [-1.0, 1.0]:
		for k in range(5):
			var at := Vector3(side * 0.706, height + 0.27 - 0.09 * k, -0.92)
			louvers.append([at, at + Vector3(0, 0, 0.50), 0.045])
	_beam_batch(root, louvers, dark, 114.0)
	var rotor := _landmark(root, "WindRotor", foot + Vector3(0, 0, 1.59))
	_add_part(rotor, Vector3.ZERO, Vector3(1.13, 1.13, 1.28), mint, "sphere", false, 245.0)
	var high := LandmarkMesh.foil(height * 0.43, 12)
	var low := LandmarkMesh.foil(height * 0.43, 3)
	for index in range(3):
		var angle := index * TAU / 3.0
		_detail(rotor, high, blade, Vector3.ZERO, 124.0).rotation.z = angle
		_detail(rotor, low, blade, Vector3.ZERO, 260.0, 124.0).rotation.z = angle
	return rotor

static func add_diamond_tower(art: Node3D, colliders: Node3D, pos: Vector3, glass: Material, stone: Material) -> void:
	var tower := _landmark(art, "DiamondMediaTower", pos)
	var bright := _plain_mat("beebf3", 0.38, 0.21, 0.45)
	var base_h := 4.30
	_blocker(colliders, pos + Vector3(0, 19, 0), Vector3(15.5, 38, 15.5))
	var podium := LandmarkMesh.loft([
		LandmarkMesh.chamfered_section(8.3, 8.3, 0.0, 1.6),
		LandmarkMesh.chamfered_section(8.3, 8.3, 3.95, 1.6),
		LandmarkMesh.chamfered_section(8.66, 8.66, base_h, 1.50),
		LandmarkMesh.chamfered_section(8.37, 8.37, 4.57, 1.42),
	])
	_detail(tower, podium, stone, Vector3.ZERO, 272.0)
	var sections: Array[PackedVector3Array] = [
		LandmarkMesh.chamfered_section(7.63, 7.63, base_h, 1.20),
		LandmarkMesh.chamfered_section(7.63, 7.63, 19.0, 2.22),
		LandmarkMesh.chamfered_section(7.05, 7.47, 28.0, 2.35, Vector2(0.56, 0)),
		LandmarkMesh.chamfered_section(5.35, 6.05, 38.0, 2.46, Vector2(1.64, -0.88)),
	]
	for side_index in range(8):
		sections[3][side_index].y += sections[3][side_index].x * 0.48 - sections[3][side_index].z * 0.17
	_detail(tower, LandmarkMesh.loft(sections), glass, Vector3.ZERO, 300.0)
	var ribs := []
	for level in range(sections.size() - 1):
		for i in range(8):
			ribs.append([sections[level][i], sections[level + 1][i], 0.20 if i % 2 == 0 else 0.29])
	for face in [1, 3, 5, 7]:
		var j: int = (face + 1) % 8
		ribs.append([sections[0][face].lerp(sections[0][j], 0.34), sections[3][face].lerp(sections[3][j], 0.68), 0.15])
	for i in range(8):
		ribs.append([sections[3][i], sections[3][(i + 1) % 8], 0.35])
	_beam_batch(tower, ribs, bright, 182.0)
	var aerials := [[Vector3(3.8, 40, -3), Vector3(3.8, 44.1, -3), 0.19], [Vector3(0.65, 38, 0.5), Vector3(0.65, 42.4, 0.5), 0.16]]
	_beam_batch(tower, aerials, bright, 220.0)
	_add_part(tower, Vector3(3.8, 44.1, -3), Vector3(0.37, 0.37, 0.37), _plain_mat("ff986d", 0.5, 0, 0.9), "sphere", false, 210.0)

static func add_dock_crane(art: Node3D, pos: Vector3, paint: Material, steel: Material, marker: Material) -> void:
	var crane := _landmark(art, "DockTwinRailCrane", pos)
	var girder := LandmarkMesh.loft([
		LandmarkMesh.chamfered_section(0.60, 0.55, -25.2, 0.10),
		LandmarkMesh.chamfered_section(0.78, 0.61, -23.8, 0.12),
		LandmarkMesh.chamfered_section(0.78, 0.61, 23.8, 0.12),
		LandmarkMesh.chamfered_section(0.60, 0.55, 25.2, 0.10),
	])
	var supports := []
	var rails := []
	var lamps := []
	var girder_paint := _plain_mat("c9865b", 0.7, 0.19)
	for z: float in [-2.04, 2.04]:
		_detail(crane, girder, girder_paint, Vector3(0, 8.77, z), 230.0).rotation.z = PI * 0.5
		rails.append([Vector3(-25, 9.62, z), Vector3(25, 9.62, z), 0.19])
		for x: float in [-22.0, 0.0, 22.0]:
			supports.append([Vector3(x, 4.58, z), Vector3(x, 8.55, z), 0.66])
			for sign_x: float in [-1.0, 1.0]:
				supports.append([Vector3(x, 5.52, z), Vector3(x + sign_x * 3.1, 8.48, z), 0.17])
			lamps.append([Vector3(x - 0.53, 8.15, z), Vector3(x + 0.53, 8.15, z), 0.12])
	for x: float in [-23.8, -15.0, -7.5, 0.0, 7.5, 15.0, 23.8]:
		supports.append([Vector3(x, 9.16, -2.04), Vector3(x, 9.16, 2.04), 0.22])
	_beam_batch(crane, supports, steel, 166.0)
	_beam_batch(crane, rails, steel, 143.0)
	_beam_batch(crane, lamps, marker, 156.0)
	_add_part(crane, Vector3(-10.4, 9.42, 0), Vector3(2.5, 1.03, 4.9), steel, "box", false, 152.0)
	_add_part(crane, Vector3(-10.4, 8.69, 0), Vector3(1.15, 0.76, 2.6), paint, "box", false, 110.0)
	var cables := []
	for side: float in [-1.0, 1.0]:
		cables.append([Vector3(-10.4 + side * 0.31, 8.28, 0), Vector3(-10.4 + side * 0.23, 6.10, 0), 0.048])
	_beam_batch(crane, cables, steel, 124.0)
	_add_part(crane, Vector3(-10.4, 6.05, 0), Vector3(1.40, 0.16, 0.62), paint, "box", false, 126.0)

static func add_mooring_quay(art: Node3D, pos: Vector3, steel: Material, marker: Material) -> void:
	var quay := _landmark(art, "NorthMooringQuay", pos)
	var footing := _plain_mat("59616c", 0.87)
	var cast_iron := _plain_mat("687286", 0.67, 0.27)
	var curb := LandmarkMesh.loft([
		LandmarkMesh.chamfered_section(78.0, 0.50, -0.67, 0.14),
		LandmarkMesh.chamfered_section(78.0, 0.50, 0.19, 0.14),
		LandmarkMesh.chamfered_section(77.8, 0.39, 0.35, 0.10),
	])
	_detail(quay, curb, footing, Vector3.ZERO, 265.0)
	var dock_edge := _plain_mat("c2a579", 0.79, 0.0, 0.15)
	_beam_batch(quay, [[Vector3(-77.4, 0.359, -0.17), Vector3(77.4, 0.359, -0.17), 0.057]], dock_edge, 170.0)
	var bollard := CylinderMesh.new()
	bollard.top_radius = 0.14
	bollard.bottom_radius = 0.27
	bollard.height = 0.60
	bollard.radial_segments = 16
	for x in range(-70, 71, 14):
		_detail(quay, bollard, cast_iron, Vector3(x, 0.49, 0.25), 125.0)
		_add_part(quay, Vector3(x, 0.36, 0.25), Vector3(0.49, 0.081, 0.49), cast_iron, "oct", false, 125.0)
		_add_part(quay, Vector3(x, 0.79, 0.25), Vector3(0.61, 0.15, 0.38), marker, "cyl", false, 125.0)
		_add_part(quay, Vector3(x + 1.0, -0.18, -0.53), Vector3(0.71, 0.63, 0.21), steel, "oct", false, 135.0, Vector3(PI * 0.5, 0, 0))
	var ropes := []
	for x: float in [-42, -14, 14, 42]:
		var previous := Vector3(x, 0.56, 0.24)
		for step in range(1, 9):
			var t := float(step) / 8.0
			var at := Vector3(x + 2.65 * t, 0.56 - 0.12 * t - 0.25 * sin(PI * t), 0.24 - 0.70 * sin(PI * t))
			ropes.append([previous, at, 0.054])
			previous = at
		_add_part(quay, previous - Vector3.UP * 0.11, Vector3(0.24, 0.24, 0.24), steel, "oct", false, 122.0)
	_beam_batch(quay, ropes, _plain_mat("b9a58c", 0.85), 122.0)

static func add_anime_tower(art: Node3D, colliders: Node3D, pos: Vector3, w: float, d: float, h: float, glass_mat: Material, wall_mat: Material, accent_hex: String = "7ce8cc", cast_shadow: bool = false) -> void:
	# Clean single collision footprint
	if is_instance_valid(colliders):
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos + Vector3(0.0, h * 0.5, 0.0)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(w, h, d)
		cs.shape = box
		body.add_child(cs)
		colliders.add_child(body)

	var metal_trim := CC0.make_pbr_material("metal", Color("8aa4b2"), Vector3.ONE * 0.35, 0.42, 0.45)
	var accent_glow := _plain_mat(accent_hex, 0.3, 0.0, 0.85)
	var podium_h := minf(4.2, h * 0.24)

	# 1. Stepped architectural podium & arcade cornice
	_add_part(art, pos + Vector3(0.0, podium_h * 0.5, 0.0), Vector3(w + 0.8, podium_h, d + 0.8), wall_mat, "box", cast_shadow)
	_add_part(art, pos + Vector3(0.0, podium_h + 0.22, 0.0), Vector3(w + 1.3, 0.42, d + 1.3), metal_trim, "box", false)
	_add_part(art, pos + Vector3(0.0, podium_h + 0.48, 0.0), Vector3(w + 1.38, 0.14, d + 1.38), accent_glow, "box", false, 180.0)

	# 2. Main shimmering glass curtain-wall shaft
	var shaft_h := maxf(4.0, h - podium_h)
	_add_part(art, pos + Vector3(0.0, podium_h + shaft_h * 0.5, 0.0), Vector3(w - 0.35, shaft_h, d - 0.35), glass_mat, "box", cast_shadow)

	# 3. Corner structural white concrete pilasters & mid-height sky-band louver
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			_add_part(art, pos + Vector3(sx * (w - 0.4), podium_h + shaft_h * 0.5, sz * (d - 0.4)), Vector3(1.15, shaft_h + 0.5, 1.15), wall_mat, "box", false, 210.0)
	if h >= 18.0:
		_add_part(art, pos + Vector3(0.0, podium_h + shaft_h * 0.56, 0.0), Vector3(w + 0.45, 0.65, d + 0.45), wall_mat, "box", false, 200.0)

	# 4. Sculpted crown roof, mechanical penthouse & twin comms spires
	_add_part(art, pos + Vector3(0.0, h + 0.35, 0.0), Vector3(w + 0.55, 0.72, d + 0.55), wall_mat, "box", false)
	_add_part(art, pos + Vector3(0.0, h + 1.6, 0.0), Vector3(w * 0.52, 2.1, d * 0.52), metal_trim, "box", false, 210.0)
	_add_part(art, pos + Vector3(w * 0.18, h + 5.2, 0.0), Vector3(0.18, 6.4, 0.18), metal_trim, "cyl", false, 220.0)
	_add_part(art, pos + Vector3(-w * 0.18, h + 4.1, d * 0.12), Vector3(0.14, 4.2, 0.14), metal_trim, "cyl", false, 220.0)
	_add_part(art, pos + Vector3(w * 0.18, h + 8.45, 0.0), Vector3(0.32, 0.32, 0.32), accent_glow, "sphere", false, 240.0)

static func add_scenic_tree(art: Node3D, pos: Vector3, variant: String = "sakura", scale_factor: float = 1.0) -> void:
	var bark := _plain_mat("6b5649", 0.90)
	var stone := _plain_mat("d6cfc2", 0.84)
	var soil := _plain_mat("594c3d", 0.95)
	var foliage := make_foliage_material(variant)
	var s := scale_factor

	# Stone planter curb + soil
	_add_part(art, pos + Vector3(0.0, 0.14, 0.0), Vector3(1.95 * s, 0.28, 1.95 * s), stone, "oct", false, 130.0)
	_add_part(art, pos + Vector3(0.0, 0.27, 0.0), Vector3(1.62 * s, 0.06, 1.62 * s), soil, "oct", false, 120.0)

	# Tapered trunk & 3 branches
	_add_part(art, pos + Vector3(0.0, 1.65 * s, 0.0), Vector3(0.36 * s, 3.1 * s, 0.36 * s), bark, "trunk", false, 160.0)
	for i in range(3):
		var a := float(i) * TAU / 3.0 + 0.45
		var b_pos := pos + Vector3(cos(a) * 0.55 * s, 2.75 * s, sin(a) * 0.55 * s)
		_add_part(art, b_pos, Vector3(0.18 * s, 1.55 * s, 0.18 * s), bark, "trunk", false, 145.0, Vector3(sin(a) * 0.58, 0.0, -cos(a) * 0.58))

	# Lush organic layered foliage canopy (wind-swaying anime foliage shader)
	var crown_offsets := [
		[Vector3(0.0, 4.35, 0.0), Vector3(2.8, 2.0, 2.8)],
		[Vector3(1.15, 3.65, 0.45), Vector3(2.1, 1.65, 2.1)],
		[Vector3(-1.1, 3.70, 0.55), Vector3(2.2, 1.65, 2.0)],
		[Vector3(0.15, 3.60, -1.15), Vector3(2.2, 1.60, 2.1)],
		[Vector3(0.85, 4.15, -0.75), Vector3(1.85, 1.45, 1.85)],
		[Vector3(-0.75, 4.20, -0.55), Vector3(1.9, 1.50, 1.9)],
	]
	for item in crown_offsets:
		var ofs: Vector3 = item[0] * s
		var sz: Vector3 = item[1] * s
		_add_part(art, pos + ofs, sz, foliage, "sphere", false, 185.0)

static func add_scenic_fountain(art: Node3D, colliders: Node3D, pos: Vector3, radius: float = 6.2) -> void:
	var stone := CC0.make_pbr_material("arch_panel", Color("ebe6dc"), Vector3.ONE * 0.30, 0.76)
	var deck_wood := CC0.make_pbr_material("wood", Color("c9a47e"), Vector3.ONE * 0.36, 0.72)
	var water_mat := make_water_material()
	var glow_aqua := _plain_mat("7cf5ff", 0.25, 0.0, 0.95)

	if is_instance_valid(colliders):
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos + Vector3(0.0, 0.45, 0.0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = radius * 0.86
		cyl.height = 0.90
		cs.shape = cyl
		body.add_child(cs)
		colliders.add_child(body)

	# Warm timber boardwalk ring surrounding the stone basin
	_add_part(art, pos + Vector3(0.0, 0.06, 0.0), Vector3(radius * 2.45, 0.12, radius * 2.45), deck_wood, "oct", false)
	# Outer stone coping & inner animated sparkling water pool
	_add_part(art, pos + Vector3(0.0, 0.44, 0.0), Vector3(radius * 1.76, 0.88, radius * 1.76), stone, "oct", false)
	_add_part(art, pos + Vector3(0.0, 0.80, 0.0), Vector3(radius * 1.56, 0.16, radius * 1.56), water_mat, "oct", false)
	# Underwater glowing cyan rim ring
	_add_part(art, pos + Vector3(0.0, 0.86, 0.0), Vector3(radius * 0.72, 0.08, radius * 0.72), glow_aqua, "oct", false, 150.0)
	# Tiered central sculpture column + upper water bowl
	_add_part(art, pos + Vector3(0.0, 1.85, 0.0), Vector3(1.35, 2.4, 1.35), stone, "oct", false)
	_add_part(art, pos + Vector3(0.0, 2.85, 0.0), Vector3(3.2, 0.36, 3.2), stone, "oct", false)
	_add_part(art, pos + Vector3(0.0, 3.04, 0.0), Vector3(2.8, 0.12, 2.8), water_mat, "oct", false)
	_add_part(art, pos + Vector3(0.0, 3.65, 0.0), Vector3(0.65, 1.25, 0.65), stone, "cyl", false)

	# Sparkling fountain spray GPUParticles3D
	var spray := GPUParticles3D.new()
	spray.position = pos + Vector3(0.0, 4.25, 0.0)
	spray.amount = 64
	spray.lifetime = 1.45
	spray.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 28.0
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0.0, -9.2, 0.0)
	pm.scale_min = 0.08
	pm.scale_max = 0.16
	spray.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 6
	drop.rings = 4
	drop.material = _plain_mat("d9faff", 0.15, 0.0, 0.85, 0.82)
	spray.draw_pass_1 = drop
	art.add_child(spray)
	ScenicKit_add_fountain_details(art, pos, radius, stone, deck_wood, glow_aqua)

static func ScenicKit_add_fountain_details(art: Node3D, pos: Vector3, radius: float, stone: Material, deck_wood: Material, glow_aqua: Material) -> void:
	# 4 curved park benches + glowing garden bollards framing the fountain plaza
	for i in range(4):
		var a := float(i) * PI * 0.5 + PI * 0.25
		var bx := pos.x + cos(a) * (radius * 1.48)
		var bz := pos.z + sin(a) * (radius * 1.48)
		_add_part(art, Vector3(bx, 0.44, bz), Vector3(2.4, 0.14, 0.68), deck_wood, "box", false, 120.0, Vector3(0.0, -a + PI * 0.5, 0.0))
		_add_part(art, Vector3(bx, 0.22, bz), Vector3(2.0, 0.34, 0.45), stone, "box", false, 120.0, Vector3(0.0, -a + PI * 0.5, 0.0))
		var lx := pos.x + cos(a + 0.35) * (radius * 1.56)
		var lz := pos.z + sin(a + 0.35) * (radius * 1.56)
		_add_part(art, Vector3(lx, 0.48, lz), Vector3(0.22, 0.96, 0.22), stone, "cyl", false, 125.0)
		_add_part(art, Vector3(lx, 0.98, lz), Vector3(0.20, 0.18, 0.20), glow_aqua, "sphere", false, 130.0)

static func add_plaza_cafe_cluster(art: Node3D, pos: Vector3, umbrella_hex: String = "e8f4f2") -> void:
	var wood := CC0.make_pbr_material("wood", Color("cfa882"), Vector3.ONE * 0.45, 0.72)
	var metal := _plain_mat("48636d", 0.45, 0.45)
	var canopy := _plain_mat(umbrella_hex, 0.72)
	var planter := _plain_mat("dcd6c8", 0.84)
	var shrub := make_foliage_material("emerald")
	var flower := make_foliage_material("sakura")
	# Round cafe table + 2 seats + sun parasol
	_add_part(art, pos + Vector3(0.0, 0.76, 0.0), Vector3(1.15, 0.08, 1.15), wood, "cyl", false, 115.0)
	_add_part(art, pos + Vector3(0.0, 1.25, 0.0), Vector3(0.08, 2.5, 0.08), metal, "cyl", false, 115.0)
	_add_part(art, pos + Vector3(0.0, 2.52, 0.0), Vector3(2.75, 0.28, 2.75), canopy, "oct", false, 130.0)
	for side: float in [-0.95, 0.95]:
		_add_part(art, pos + Vector3(side, 0.44, 0.0), Vector3(0.48, 0.10, 0.48), wood, "box", false, 105.0)
		_add_part(art, pos + Vector3(side, 0.22, 0.0), Vector3(0.40, 0.42, 0.40), metal, "box", false, 105.0)
	# Adjacent flowering planter box
	_add_part(art, pos + Vector3(0.0, 0.26, -1.75), Vector3(2.4, 0.52, 0.88), planter, "box", false, 120.0)
	_add_part(art, pos + Vector3(-0.5, 0.64, -1.75), Vector3(0.9, 0.52, 0.72), shrub, "sphere", false, 115.0)
	_add_part(art, pos + Vector3(0.45, 0.68, -1.75), Vector3(0.85, 0.52, 0.68), flower, "sphere", false, 115.0)

static func add_flowerbed_island(art: Node3D, pos: Vector3, length_x: float = 5.2) -> void:
	var stone := _plain_mat("dfd8ca", 0.84)
	var shrub := make_foliage_material("emerald")
	var blossom := make_foliage_material("sakura")
	var gold := make_foliage_material("autumn")
	_add_part(art, pos + Vector3(0.0, 0.24, 0.0), Vector3(length_x, 0.48, 1.65), stone, "box", false, 130.0)
	var count := maxi(3, int(length_x / 1.2))
	for i in range(count):
		var x := -length_x * 0.38 + float(i) * (length_x * 0.76 / float(maxi(1, count - 1)))
		var mat := blossom if i % 3 == 0 else (gold if i % 3 == 1 else shrub)
		_add_part(art, pos + Vector3(x, 0.64, 0.0), Vector3(1.15, 0.65, 1.15), mat, "sphere", false, 120.0)

static func add_glass_skybridge_canopy(art: Node3D, center: Vector3, span_x: float, width_z: float, base_y: float, accent_hex: String = "7ce8cc") -> void:
	var steel := CC0.make_pbr_material("metal", Color("c4d6de"), Vector3.ONE * 0.40, 0.36, 0.52)
	var glass := _plain_mat("9edbf0", 0.12, 0.18, 0.08, 0.34)
	var rail_glass := _plain_mat("a8e2f2", 0.14, 0.16, 0.06, 0.42)
	var strip := _plain_mat(accent_hex, 0.3, 0.0, 0.95)
	var banner_mat := _plain_mat("4f8c86", 0.72)

	# Sleek translucent glass safety railings on both sides
	for sz: float in [-1.0, 1.0]:
		var rz := center.z + sz * (width_z * 0.5 - 0.12)
		_add_part(art, Vector3(center.x, base_y + 0.56, rz), Vector3(span_x, 0.95, 0.08), rail_glass, "box", false, 160.0)
		_add_part(art, Vector3(center.x, base_y + 1.06, rz), Vector3(span_x, 0.09, 0.14), steel, "box", false, 175.0)
		_add_part(art, Vector3(center.x, base_y - 0.16, rz), Vector3(span_x, 0.10, 0.12), strip, "box", false, 190.0)

	# Ribbed architectural steel arch frames + arched translucent glass roof
	var rib_count := maxi(3, int(span_x / 5.5))
	for i in range(rib_count + 1):
		var rx := center.x - span_x * 0.5 + float(i) * (span_x / float(rib_count))
		for sz: float in [-1.0, 1.0]:
			_add_part(art, Vector3(rx, base_y + 1.85, center.z + sz * (width_z * 0.5 - 0.14)), Vector3(0.22, 3.7, 0.22), steel, "box", false, 185.0)
		_add_part(art, Vector3(rx, base_y + 3.72, center.z), Vector3(0.24, 0.22, width_z + 0.4), steel, "box", false, 185.0)
		if i % 2 == 1 and i < rib_count:
			_add_part(art, Vector3(rx, base_y + 2.85, center.z + width_z * 0.5 + 0.18), Vector3(0.72, 1.15, 0.04), banner_mat, "box", false, 140.0)

	# Continuous translucent skylight roof
	_add_part(art, Vector3(center.x, base_y + 3.88, center.z), Vector3(span_x + 0.4, 0.10, width_z + 0.65), glass, "box", false, 200.0)

static func add_ambient_particles(parent: Node3D, center: Vector3, box_extents: Vector3, amount: int = 90, tint_hex: String = "ffdbe8") -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.add_to_group("district_weather_petals")
	p.position = center
	p.amount = amount
	p.lifetime = 7.5
	p.preprocess = 3.0
	p.visibility_aabb = AABB(-box_extents, box_extents * 2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box_extents
	pm.direction = Vector3(0.45, -0.65, 0.25)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.65
	pm.initial_velocity_max = 1.55
	pm.gravity = Vector3(0.18, -0.22, 0.08)
	pm.angular_velocity_min = -45.0
	pm.angular_velocity_max = 45.0
	pm.scale_min = 0.05
	pm.scale_max = 0.11
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.32, 0.20)
	var qm := StandardMaterial3D.new()
	var petal_path := "res://art/textures/anime_sakura_petal_sprite.png"
	if ResourceLoader.exists(petal_path):
		qm.albedo_texture = load(petal_path) as Texture2D
		qm.albedo_color = Color.WHITE
		quad.size = Vector2(0.42, 0.42)
	else:
		qm.albedo_color = Color(tint_hex, 0.88)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.emission_enabled = true
	qm.emission = Color(tint_hex)
	qm.emission_energy_multiplier = 0.45
	quad.material = qm
	p.draw_pass_1 = quad
	parent.add_child(p)
	return p

static func add_vending_and_kiosk(art: Node3D, colliders: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	var unit := Node3D.new()
	unit.position = pos
	unit.rotation.y = rot_y
	art.add_child(unit)

	var body_mat := _plain_mat("dce8ef", 0.42, 0.18)
	var mint_mat := _plain_mat("9edbd0", 0.45, 0.16)
	# Beverage Vending Machine chassis
	_add_part(unit, Vector3(-0.68, 1.02, 0.0), Vector3(1.22, 2.04, 0.78), body_mat, "box", false, 125.0)
	# Electronic Info Kiosk chassis
	_add_part(unit, Vector3(0.68, 0.98, 0.0), Vector3(0.68, 1.96, 0.26), mint_mat, "box", false, 125.0)

	var vk_path := "res://art/textures/anime_vending_kiosk.png"
	if ResourceLoader.exists(vk_path):
		var tex := load(vk_path) as Texture2D
		if tex != null:
			# Front quad for Vending Machine (left crop U: 0.04..0.64)
			var vm_mat := StandardMaterial3D.new()
			vm_mat.albedo_texture = tex
			vm_mat.uv1_scale = Vector3(0.60, 0.94, 1.0)
			vm_mat.uv1_offset = Vector3(0.04, 0.03, 0.0)
			vm_mat.emission_enabled = true
			vm_mat.emission_texture = tex
			vm_mat.emission_energy_multiplier = 0.24
			vm_mat.roughness = 0.35
			var q1 := MeshInstance3D.new()
			var qm1 := QuadMesh.new()
			qm1.size = Vector2(1.18, 1.98)
			q1.mesh = qm1
			q1.position = Vector3(-0.68, 1.02, 0.40)
			q1.material_override = vm_mat
			q1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			q1.visibility_range_end = 120.0
			unit.add_child(q1)

			# Front quad for Electronic Info Kiosk (right crop U: 0.69..0.97)
			var ki_mat := StandardMaterial3D.new()
			ki_mat.albedo_texture = tex
			ki_mat.uv1_scale = Vector3(0.28, 0.86, 1.0)
			ki_mat.uv1_offset = Vector3(0.69, 0.09, 0.0)
			ki_mat.emission_enabled = true
			ki_mat.emission_texture = tex
			ki_mat.emission_energy_multiplier = 0.38
			ki_mat.roughness = 0.28
			var q2 := MeshInstance3D.new()
			var qm2 := QuadMesh.new()
			qm2.size = Vector2(0.64, 1.88)
			q2.mesh = qm2
			q2.position = Vector3(0.68, 0.98, 0.145)
			q2.material_override = ki_mat
			q2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			q2.visibility_range_end = 120.0
			unit.add_child(q2)

	if is_instance_valid(colliders):
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos + Vector3(0.0, 1.0, 0.0)
		body.rotation.y = rot_y
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.4, 2.0, 0.86)
		cs.shape = box
		body.add_child(cs)
		colliders.add_child(body)

static func add_anime_shopfront_panel(art: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0) -> void:
	var sf_path := "res://art/textures/anime_shopfront_day.png"
	if not ResourceLoader.exists(sf_path):
		return
	var tex := load(sf_path) as Texture2D
	if tex == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.42
	mat.uv1_scale = Vector3(maxf(1.0, round(width / 8.0)), 1.0, 1.0)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(width, height)
	mi.mesh = qm
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 160.0
	art.add_child(mi)

static func add_horizon_skyline(art: Node3D, ring_radius: float, count: int, glass_mat: Material, wall_mat: Material, accent_hex: String = "7ce8cc") -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ring_radius) * 97 + count
	var accent_glow := _plain_mat(accent_hex, 0.35, 0.0, 0.72)
	for i in range(count):
		var angle := float(i) * TAU / float(count) + rng.randf_range(-0.04, 0.04)
		var dist := ring_radius + rng.randf_range(0.0, 38.0)
		var pos := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var w := rng.randf_range(12.0, 24.0)
		var d := rng.randf_range(12.0, 22.0)
		var h := rng.randf_range(26.0, 68.0)
		var use_glass := i % 3 != 0
		_add_part(art, pos + Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d), glass_mat if use_glass else wall_mat, "box", false)
		if i % 2 == 0:
			_add_part(art, pos + Vector3(0.0, h + 3.2, 0.0), Vector3(w * 0.55, 6.4, d * 0.55), wall_mat, "box", false)
		if i % 4 == 0:
			_add_part(art, pos + Vector3(0.0, h - 1.2, 0.0), Vector3(w + 0.5, 0.55, d + 0.5), accent_glow, "box", false)
