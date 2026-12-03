extends RefCounted

const Surfaces := preload("res://world/city_surfaces.gd")
const CC0 := preload("res://world/cc0_materials.gd")
const Scenic := preload("res://world/scenic_kit.gd")
const STOOL_FOOTPRINT_RADIUS := 0.226
const STOOL_HEIGHT := 0.474

var room: Node3D
var font: Font
var palette: Dictionary = {}
var profiles: Dictionary = {}
var materials: Dictionary = {}
var work_lights: Array[OmniLight3D] = []
var window_latches: Array[MeshInstance3D] = []
var window_leaves: Array[Node3D] = []
var lamps: StandardMaterial3D
var sun: DirectionalLight3D
var environment: Environment

func build(target: Node3D, typeface: Font, world: WorldEnvironment, key_light: DirectionalLight3D, fill_group: Node3D) -> void:
	room = target
	font = typeface
	sun = key_light
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 3.5
	world.environment = environment
	palette = {
		"wall": _color("ede9dd", 0.88), "ivory": _color("ece8d7", 0.52), "teal": _color("4c7777", 0.57),
		"edge": _color("314e54", 0.55), "steel": _color("a8b8b6", 0.34, 0.45), "gold": _color("c3a576", 0.42, 0.48),
		"chalk": _color("f8f2dc", 0.80), "slate": _color("244647", 0.90), "paper": _color("fff3d8", 0.95),
		"blue": _color("598caa", 0.35), "red": _color("c47262", 0.48), "rubber": _color("263941", 0.78),
		"clear": _color("a9d7d8", 0.19, 0.05, 0.14), "water": _color("72bddb", 0.22, 0.0, 0.52),
		"amber": _color("f4b76b", 0.30, 0.0, 0.56), "oak": Surfaces.pbr("wood", Color("d4b48c"), 0.68),
	}
	lamps = _color("fff3c1", 0.47)
	lamps.emission_enabled = true
	lamps.emission = Color("ffe2ac")
	_shell()
	_windows()
	_teaching_wall()
	for bank: float in [-2.95, 2.95]:
		for row in 3:
			_student_bench(Vector3(bank, 0, -1.42 + row * 2.35), row, bank > 0)
	_equipment_wall()
	_courtyard()
	_ceiling_lights(fill_group)

func illuminate(slot: String, closed: bool) -> void:
	var settings: Dictionary = {
		"day": [Vector3(16, 13, -6), Color("fff1d5"), 1.56, Color("d2e5f2"), 0.75, Color("fff3da"), 0.64, 1.16],
		"evening": [Vector3(20, 6.2, -6.5), Color("ffb06f"), 1.85, Color("aebedb"), 0.54, Color("ffddb0"), 1.10, 0.94],
		"night": [Vector3(16, 12, -7), Color("93b5ef"), 0.25, Color("a7b7d3"), 0.42, Color("ffdaac"), 1.50, 0.68],
	}
	var look: Array = settings.get(slot, settings["day"])
	if not profiles.has(slot):
		profiles[slot] = CC0.make_sky_material(slot, look[7])
	environment.sky.sky_material = profiles[slot]
	environment.ambient_light_color = look[3]
	environment.ambient_light_energy = look[4]
	var direction: Vector3 = look[0]
	sun.look_at_from_position(direction, Vector3.ZERO)
	sun.light_color = look[1]
	sun.light_energy = look[2]
	for light: OmniLight3D in work_lights:
		light.light_color = look[5]
		light.light_energy = look[6]
	lamps.emission_energy_multiplier = look[6] * 0.6
	var shut := closed or slot == "night"
	for latch: MeshInstance3D in window_latches:
		latch.rotation.x = 0.0 if shut else PI * 0.5
	for leaf: Node3D in window_leaves:
		leaf.rotation.y = 0.0 if shut else -0.28

func _color(hex: String, rough: float, metal: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s" % [hex, rough, metal, alpha]
	if not materials.has(key):
		var material := StandardMaterial3D.new()
		var shade := Color(hex)
		shade.a = alpha
		material.albedo_color = shade
		material.roughness = rough
		material.metallic = metal
		if alpha < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		materials[key] = material
	return materials[key]

func _mesh(parent: Node3D, geo: Mesh, at: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geo
	node.position = at
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, at, mat, shadow)

func _cylinder(parent: Node3D, at: Vector3, height: float, top: float, bottom: float, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 20
	mesh.rings = 1
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	return _mesh(parent, mesh, at, mat, shadow)

func _tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var axis := b - a
	var mesh := _cylinder(parent, (a + b) * 0.5, axis.length(), radius, radius, mat)
	mesh.quaternion = Quaternion(Vector3.UP, axis.normalized())

func _group(parent: Node3D, name: String, at: Vector3) -> Node3D:
	var group := Node3D.new()
	group.name = name
	group.position = at
	parent.add_child(group)
	return group

func _solid(parent: Node3D, at: Vector3, size: Vector3, mat: Material = null) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	if mat != null:
		_box(parent, at, size, mat)

func _label(parent: Node3D, words: String, at: Vector3, px: float, ink: String, yaw: float = 0.0) -> void:
	var label := Label3D.new()
	label.font = font
	label.font_size = 36
	label.pixel_size = px
	label.text = words
	label.modulate = Color(ink)
	label.outline_size = 0
	label.position = at
	label.rotation.y = yaw
	parent.add_child(label)

func _shell() -> void:
	var floor := _color("dfc4a0", 0.82)
	floor.albedo_texture = preload("res://art/textures/school_lab_surface.png")
	floor.uv1_scale = Vector3(3, 3, 1)
	_solid(room, Vector3(0, -0.12, 0), Vector3(12.6, 0.24, 11.55), floor)
	_solid(room, Vector3(0, 4.0, 0), Vector3(12.65, 0.18, 11.55), palette["wall"])
	_solid(room, Vector3(0, 1.95, -5.72), Vector3(12.65, 3.9, 0.20), palette["wall"])
	_solid(room, Vector3(-6.26, 1.95, 0), Vector3(0.22, 3.9, 11.55), palette["wall"])
	_solid(room, Vector3(0, 1.95, 5.73), Vector3(12.65, 3.9, 0.20), palette["wall"])
	_solid(room, Vector3(6.29, 1.95, 0), Vector3(0.22, 3.9, 11.55))
	for z: float in [-5.56, 5.56]:
		_box(room, Vector3(0, 0.38, z), Vector3(12.3, 0.72, 0.11), palette["ivory"])
		_box(room, Vector3(0, 0.76, z), Vector3(12.3, 0.065, 0.14), palette["oak"])
	_box(room, Vector3(-6.1, 0.38, 0), Vector3(0.11, 0.72, 11.15), palette["ivory"])
	_box(room, Vector3(-6.09, 0.76, 0), Vector3(0.14, 0.065, 11.15), palette["oak"])
	var door := _group(room, "ClassroomDoor", Vector3(0, 0, 5.51))
	_box(door, Vector3(0, 1.29, 0), Vector3(2.04, 2.58, 0.12), palette["oak"])
	_box(door, Vector3(0, 1.22, -0.079), Vector3(1.84, 2.44, 0.08), palette["teal"])
	_box(door, Vector3(0, 1.22, -0.129), Vector3(0.023, 2.44, 0.013), palette["edge"])
	for side: float in [-1, 1]:
		_box(door, Vector3(side * 0.46, 1.75, -0.128), Vector3(0.61, 0.94, 0.016), _color("94b2af", 0.26))
		_box(door, Vector3(side * 0.14, 1.01, -0.15), Vector3(0.055, 0.24, 0.08), palette["gold"])
	_label(door, "理科实验教室", Vector3(0, 2.81, -0.068), 0.0065, "355b59", PI)

func _windows() -> void:
	var panes := _group(room, "EastWindows", Vector3(6.2, 0, 0))
	for y: float in [0.18, 3.76]:
		_box(panes, Vector3(0, y, 0), Vector3(0.35, 0.30, 11.31), palette["ivory"])
	_box(panes, Vector3(-0.02, 0.39, 0), Vector3(0.40, 0.10, 11.38), palette["oak"])
	for bay in 5:
		var z := -4.45 + bay * 2.225
		_box(panes, Vector3(0.03, 2.05, z - 0.32), Vector3(0.042, 3.33, 1.49), palette["clear"], false)
		_box(panes, Vector3(-0.025, 2.22, z), Vector3(0.13, 0.036, 2.18), palette["ivory"])
		_box(panes, Vector3(-0.025, 2.07, z - 1.10), Vector3(0.16, 3.47, 0.072), palette["ivory"])
		_box(panes, Vector3(-0.025, 2.07, z + 0.48), Vector3(0.13, 3.47, 0.05), palette["ivory"])
		_box(panes, Vector3(-0.29, 0.53, z), Vector3(0.07, 0.23, 2.03), palette["teal"], false)
		var leaf := _group(panes, "Casement%d" % bay, Vector3(0.036, 0, z + 0.49))
		_box(leaf, Vector3(0, 1.29, 0.29), Vector3(0.028, 1.74, 0.57), palette["clear"], false)
		_box(panes, Vector3(0.036, 2.955, z + 0.787), Vector3(0.026, 1.44, 0.56), palette["clear"], false)
		for y: float in [0.417, 2.165]:
			_box(leaf, Vector3(0, y, 0.286), Vector3(0.061, 0.055, 0.58), palette["ivory"])
		for side: float in [0.004, 0.57]:
			_box(leaf, Vector3(0, 1.29, side), Vector3(0.061, 1.76, 0.050), palette["ivory"])
		window_leaves.append(leaf)
		var latch := _box(leaf, Vector3(-0.065, 1.22, 0.54), Vector3(0.045, 0.16, 0.055), palette["steel"], false)
		window_latches.append(latch)
	_box(panes, Vector3(-0.025, 2.07, 5.56), Vector3(0.16, 3.47, 0.09), palette["ivory"])
	for z: float in [-5.51, -1.09, 3.34, 5.54]:
		for fold in 7:
			var sweep := z + fold * 0.053
			var material := _color("eeede0" if fold % 2 == 0 else "d6e4e2", 0.91)
			var curtain := _cylinder(panes, Vector3(-0.26, 2.05, sweep), 3.3, 0.058, 0.072, material)
			curtain.rotation.x = -0.011 * fold
		_box(panes, Vector3(-0.27, 2.09, z + 0.18), Vector3(0.19, 0.052, 0.44), palette["teal"])

func _teaching_wall() -> void:
	var board := _group(room, "Chalkboard", Vector3(-0.7, 0, -5.49))
	_box(board, Vector3(0, 2.27, 0), Vector3(7.85, 1.94, 0.16), palette["oak"])
	_box(board, Vector3(0, 2.27, 0.105), Vector3(7.60, 1.73, 0.065), palette["slate"])
	_box(board, Vector3(0, 1.34, 0.16), Vector3(7.91, 0.062, 0.17), palette["steel"])
	_box(board, Vector3(-2.95, 1.40, 0.19), Vector3(0.27, 0.081, 0.13), palette["rubber"])
	for index in 4:
		var piece := _cylinder(board, Vector3(-2.44 + index * 0.13, 1.39, 0.15), 0.09, 0.012, 0.012, palette["chalk"])
		piece.rotation.z = PI * 0.5
	_label(board, "常 盤 台 中 学　　理 科 実 験", Vector3(0, 3.52, 0.05), 0.0094, "426662")
	_label(board, "光的折射     /     记录入射角与折射角", Vector3(-0.65, 2.78, 0.16), 0.008, "e4ecd3")
	_label(board, "空气", Vector3(2.83, 2.37, 0.16), 0.0043, "c4d8be")
	_label(board, "玻璃", Vector3(2.83, 1.76, 0.16), 0.0043, "c4d8be")
	_box(board, Vector3(0.66, 2.13, 0.15), Vector3(3.94, 0.014, 0.014), palette["chalk"], false)
	for segment: Vector4 in [Vector4(-0.25, 2.59, 0.85, 2.13), Vector4(0.85, 2.13, 1.27, 1.63)]:
		_tube(board, Vector3(segment.x, segment.y, 0.152), Vector3(segment.z, segment.w, 0.152), 0.013, palette["chalk"])
	for index in 7:
		_box(board, Vector3(0.85, 1.60 + index * 0.153, 0.151), Vector3(0.012, 0.066, 0.012), palette["chalk"], false)
	_box(room, Vector3(0, 0.008, -4.05), Vector3(7.3, 0.018, 2.88), _color("e3d2b2", 0.68), false)
	_box(room, Vector3(0, 0.020, -2.61), Vector3(7.3, 0.018, 0.038), palette["gold"], false)
	var desk := _group(room, "DemonstrationBench", Vector3(-0.88, 0, -3.49))
	_solid(desk, Vector3(0, 0.49, 0), Vector3(3.35, 0.98, 0.91))
	_box(desk, Vector3(0, 0.45, 0), Vector3(3.30, 0.86, 0.83), palette["teal"])
	_box(desk, Vector3(0, 0.42, 0.425), Vector3(3.22, 0.71, 0.026), palette["oak"])
	for x: float in [-1.05, -0.35, 0.35, 1.05]:
		_box(desk, Vector3(x, 0.66, 0.445), Vector3(0.22, 0.028, 0.035), palette["steel"])
	_box(desk, Vector3(0, 0.97, 0), Vector3(3.45, 0.14, 0.99), palette["edge"])
	_box(desk, Vector3(0, 1.05, 0), Vector3(3.34, 0.033, 0.90), palette["ivory"])
	_glassware(desk, Vector3(-1.14, 1.06, -0.13), 0.16, 0.29, palette["water"])
	_glassware(desk, Vector3(-0.79, 1.06, 0.14), 0.10, 0.18, palette["amber"])
	_balance(desk, Vector3(-0.22, 1.07, -0.18))
	_prism(desk, Vector3(0.74, 1.07, -0.09))
	_paper(desk, Vector3(1.28, 1.071, 0.12), -0.17)
	_box(desk, Vector3(-0.10, 1.084, 0.29), Vector3(0.38, 0.028, 0.14), palette["oak"])

func _student_bench(at: Vector3, row: int, sunward: bool) -> void:
	var bench := _group(room, "StudentBench%d%s" % [row + 1, "East" if sunward else "West"], at)
	const TOP_Y := 0.89
	_solid(bench, Vector3(0, 0.46, 0), Vector3(3.18, 0.92, 1.06))
	for x: float in [-1.42, 1.42]:
		_box(bench, Vector3(x, 0.43, -0.32), Vector3(0.075, 0.86, 0.075), palette["steel"])
		_box(bench, Vector3(x, 0.43, 0.35), Vector3(0.075, 0.86, 0.075), palette["steel"])
		_box(bench, Vector3(x, 0.20, 0), Vector3(0.06, 0.062, 0.76), palette["edge"])
	_box(bench, Vector3(-0.52, 0.42, -0.20), Vector3(1.66, 0.54, 0.46), palette["teal"])
	for y: float in [0.29, 0.48, 0.62]:
		_box(bench, Vector3(-0.52, y, 0.039), Vector3(1.57, 0.033, 0.023), palette["edge"])
	_box(bench, Vector3(-0.50, TOP_Y, 0), Vector3(2.29, 0.105, 1.05), palette["ivory"])
	# 以四条台面围住水盆，保留真实下凹的内胆。
	_box(bench, Vector3(1.15, TOP_Y, 0.395), Vector3(1.03, 0.105, 0.26), palette["ivory"])
	_box(bench, Vector3(1.15, TOP_Y, -0.395), Vector3(1.03, 0.105, 0.26), palette["ivory"])
	_box(bench, Vector3(0.76, TOP_Y, 0), Vector3(0.25, 0.105, 0.55), palette["ivory"])
	_box(bench, Vector3(1.53, TOP_Y, 0), Vector3(0.27, 0.105, 0.55), palette["ivory"])
	_box(bench, Vector3(1.15, 0.773, 0), Vector3(0.56, 0.07, 0.56), palette["steel"])
	for x: float in [0.90, 1.40]:
		_box(bench, Vector3(x, 0.85, 0), Vector3(0.025, 0.14, 0.57), palette["steel"])
	for z: float in [-0.27, 0.27]:
		_box(bench, Vector3(1.15, 0.85, z), Vector3(0.55, 0.14, 0.02), palette["steel"])
	_cylinder(bench, Vector3(1.15, 0.814, 0), 0.015, 0.053, 0.053, palette["rubber"])
	_tap(bench, Vector3(1.15, 0.94, -0.35))
	_rack(bench, Vector3(-1.01, 0.947, -0.23), row)
	_paper(bench, Vector3(-0.39, 0.946, 0.20), 0.08 * (row - 1))
	if sunward or row % 2 == 0:
		_glassware(bench, Vector3(0.24, 0.946, -0.13), 0.10, 0.20, palette["water"] if row % 2 == 0 else palette["amber"])
	else:
		_prism(bench, Vector3(0.24, 0.946, -0.13))
	for x: float in [-0.99, 0.22]:
		_stool(bench, Vector3(x, 0, 0.89), row)

func _tap(parent: Node3D, at: Vector3) -> void:
	_cylinder(parent, at + Vector3.UP * 0.015, 0.027, 0.09, 0.09, palette["steel"])
	var points: Array[Vector3] = [
		Vector3.ZERO, Vector3(0, 0.24, 0), Vector3(0, 0.32, 0.04),
		Vector3(0, 0.34, 0.12), Vector3(0, 0.31, 0.22), Vector3(0, 0.25, 0.24),
	]
	for i in points.size() - 1:
		_tube(parent, at + points[i], at + points[i + 1], 0.024, palette["steel"])
	_box(parent, at + Vector3(0.10, 0.09, 0), Vector3(0.12, 0.035, 0.052), palette["blue"])

func _stool(parent: Node3D, at: Vector3, row: int) -> void:
	var base := _group(parent, "Stool", at)
	var body := StaticBody3D.new()
	body.name = "StoolBody"
	body.collision_mask = 0
	body.position.y = STOOL_HEIGHT * 0.5
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = STOOL_FOOTPRINT_RADIUS
	shape.height = STOOL_HEIGHT
	collider.shape = shape
	body.add_child(collider)
	base.add_child(body)
	_cylinder(base, Vector3(0, 0.44, 0), 0.067, 0.186, 0.181, palette["oak"])
	for angle: float in [0.0, TAU / 3, TAU * 2 / 3]:
		var side := Vector3(cos(angle), 0, sin(angle))
		_tube(base, side * 0.145 + Vector3.UP * 0.42, side * 0.205 + Vector3.UP * 0.045, 0.021, palette["edge"])
	_cylinder(base, Vector3(0, 0.21, 0), 0.036, 0.12, 0.12, palette["teal"] if row % 2 == 0 else palette["steel"])

func _glassware(parent: Node3D, at: Vector3, radius: float, height: float, contents: Material) -> void:
	_cylinder(parent, at + Vector3.UP * height * 0.52, height, radius, radius * 0.86, palette["clear"], false)
	_cylinder(parent, at + Vector3.UP * height * 0.28, height * 0.51, radius * 0.885, radius * 0.79, contents, false)
	_cylinder(parent, at + Vector3.UP * height, 0.013, radius * 1.05, radius * 1.03, palette["clear"], false)
	for step in 4:
		_box(parent, at + Vector3(0, height * (0.21 + step * 0.15), radius * 0.97), Vector3(radius * (0.34 if step % 2 else 0.55), 0.006, 0.008), palette["chalk"], false)

func _rack(parent: Node3D, at: Vector3, row: int) -> void:
	_box(parent, at + Vector3.UP * 0.026, Vector3(0.73, 0.052, 0.25), palette["oak"])
	_box(parent, at + Vector3.UP * 0.23, Vector3(0.73, 0.032, 0.245), palette["teal"])
	for side: float in [-1.0, 1.0]:
		_box(parent, at + Vector3(side * 0.34, 0.125, 0), Vector3(0.045, 0.25, 0.24), palette["oak"])
	for index in 5:
		var tube_position := at + Vector3(-0.235 + index * 0.117, 0.17, 0)
		_cylinder(parent, tube_position + Vector3.UP * 0.10, 0.22, 0.034, 0.031, palette["clear"], false)
		if (row + index) % 3 != 0:
			_cylinder(parent, tube_position + Vector3.UP * 0.038, 0.093, 0.027, 0.025, palette["amber"] if index % 2 == 0 else palette["water"], false)

func _balance(parent: Node3D, at: Vector3) -> void:
	_box(parent, at + Vector3.UP * 0.035, Vector3(0.38, 0.067, 0.22), palette["edge"])
	_cylinder(parent, at + Vector3.UP * 0.21, 0.36, 0.025, 0.036, palette["steel"])
	_tube(parent, at + Vector3(-0.28, 0.37, 0), at + Vector3(0.27, 0.39, 0), 0.016, palette["gold"])
	for x: float in [-0.25, 0.25]:
		for z: float in [-0.08, 0.08]:
			_tube(parent, at + Vector3(x, 0.38, 0), at + Vector3(x, 0.21, z), 0.005, palette["steel"])
		_cylinder(parent, at + Vector3(x, 0.2, 0), 0.028, 0.121, 0.105, palette["gold"])
	_cylinder(parent, at + Vector3(-0.24, 0.244, 0), 0.055, 0.042, 0.063, palette["steel"])

func _prism(parent: Node3D, at: Vector3) -> void:
	_box(parent, at + Vector3.UP * 0.021, Vector3(0.35, 0.049, 0.24), palette["rubber"])
	var prism := PrismMesh.new()
	prism.size = Vector3(0.26, 0.21, 0.16)
	var glass := _mesh(parent, prism, at + Vector3.UP * 0.15, _color("b7e5ea", 0.16, 0.05, 0.58), false)
	glass.rotation.y = 0.46

func _paper(parent: Node3D, at: Vector3, angle: float) -> void:
	var page := _group(parent, "Handout", at)
	page.rotation.y = angle
	_box(page, Vector3.ZERO, Vector3(0.29, 0.009, 0.38), palette["paper"], false)
	for i in 5:
		_box(page, Vector3(-0.022, 0.006, -0.10 + i * 0.045), Vector3(0.18 - (i % 2) * 0.035, 0.002, 0.009), palette["blue"], false)
	var pencil := _cylinder(page, Vector3(0.13, 0.012, -0.04), 0.23, 0.009, 0.009, palette["gold"], false)
	pencil.rotation.x = PI * 0.5
	pencil.rotation.y = 0.18

func _equipment_wall() -> void:
	var cabinets := _group(room, "EquipmentCabinet", Vector3(-5.87, 0, 0.58))
	_solid(cabinets, Vector3(0, 1.23, 0), Vector3(0.64, 2.46, 4.58))
	_box(cabinets, Vector3(-0.32, 1.27, 0), Vector3(0.07, 2.42, 4.59), palette["oak"])
	for j in 4:
		var z := -1.71 + j * 1.14
		for y: float in [0.08, 0.76, 1.33, 1.89, 2.46]:
			_box(cabinets, Vector3(0, y, z), Vector3(0.65, 0.05, 1.14), palette["ivory"])
		_box(cabinets, Vector3(0.30, 0.41, z), Vector3(0.075, 0.62, 1.10), palette["teal"])
		_box(cabinets, Vector3(0.28, 1.62, z), Vector3(0.035, 1.69, 1.09), palette["clear"], false)
		_box(cabinets, Vector3(0.316, 1.65, z + 0.13), Vector3(0.029, 0.19, 0.036), palette["gold"])
		_box(cabinets, Vector3(0, 1.24, z - 0.57), Vector3(0.57, 2.47, 0.048), palette["ivory"])
		for shelf: float in [0.80, 1.37, 1.93]:
			_glassware(cabinets, Vector3(0.02, shelf, z - 0.20), 0.076, 0.22, palette["water"])
			_cylinder(cabinets, Vector3(0.02, shelf + 0.13, z + 0.22), 0.25, 0.087, 0.103, palette["amber"], false)
	_box(cabinets, Vector3(0.319, 2.65, 0), Vector3(0.16, 0.22, 4.27), palette["ivory"])
	_label(cabinets, "玻璃器皿　·　量具　·　光学器材", Vector3(0.421, 2.65, 0), 0.0047, "385954", PI * 0.5)
	var notice := _group(room, "SafetyNotice", Vector3(-6.095, 0, -3.88))
	_box(notice, Vector3(0, 1.94, 0), Vector3(0.11, 1.19, 1.7), palette["oak"])
	_box(notice, Vector3(0.075, 1.94, 0), Vector3(0.023, 1.08, 1.61), palette["paper"])
	_label(notice, "实 验 安 全 须 知", Vector3(0.098, 2.27, 0), 0.0060, "a6544b", PI * 0.5)
	_label(notice, "护目镜先于操作
器材归位 · 水槽擦干", Vector3(0.102, 1.86, 0), 0.0041, "476765", PI * 0.5)
	_label(room, "清洗区", Vector3(4.40, 2.40, -5.43), 0.006, "426662")

func _courtyard() -> void:
	var garden := _group(room, "Courtyard", Vector3(8.4, 0, 0))
	_box(garden, Vector3(7.4, -0.17, 0), Vector3(20, 0.24, 27), Surfaces.pbr("concrete", Color("d4dfd3"), 0.68))
	_box(garden, Vector3(5.3, -0.014, 0), Vector3(9.8, 0.08, 17), CC0.make_pbr_material("grass", Color("8bb16e"), Vector3.ONE * 0.56, 0.90))
	_box(garden, Vector3(11.0, 0.59, 0), Vector3(0.45, 1.3, 26), palette["ivory"])
	for at: Vector3 in [Vector3(1.65, 0, -2.8), Vector3(4.0, 0, 0), Vector3(2.12, 0, 4.27), Vector3(7.5, 0, -7.7), Vector3(8.9, 0, 7.76)]:
		Scenic.add_scenic_tree(garden, at, "emerald", 1.09)
	var terrace := _group(garden, "SchoolAnnex", Vector3(14.3, 0, -4.3))
	_box(terrace, Vector3(0, 1.34, 0), Vector3(3.6, 2.68, 18.5), _color("c7d8d4", 0.82))
	_box(terrace, Vector3(0, 2.72, 0), Vector3(3.82, 0.20, 18.7), palette["teal"])
	for i in 7:
		_box(terrace, Vector3(-1.82, 1.74, -7.2 + i * 2.37), Vector3(0.055, 1.24, 1.66), _color("83aebc", 0.28))

func _ceiling_lights(fill_group: Node3D) -> void:
	for x: float in [-2.93, 2.93]:
		for z: float in [-2.65, 1.88]:
			_box(room, Vector3(x, 3.80, z), Vector3(2.74, 0.145, 0.31), palette["steel"])
			_box(room, Vector3(x, 3.72, z), Vector3(2.53, 0.049, 0.23), lamps, false)
			var bounce := OmniLight3D.new()
			bounce.position = Vector3(x, 3.25, z)
			bounce.omni_range = 7.8
			bounce.omni_attenuation = 1.34
			bounce.distance_fade_enabled = true
			bounce.distance_fade_begin = 13.0
			bounce.distance_fade_length = 4.0
			fill_group.add_child(bounce)
			work_lights.append(bounce)
