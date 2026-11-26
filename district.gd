extends Node3D

const SkyShader = preload("res://sky.gdshader")
const WindowShader = preload("res://window.gdshader")
const LeavesShader = preload("res://leaves.gdshader")
const Character = preload("res://kuse_character.gd")
const StoryRuntime = preload("res://story_runtime.gd")
const UI = preload("res://interface.gd")
const RebindPanel = preload("res://rebind_panel.gd")
const CHARACTER_VIEWER = "res://character_viewer.tscn"
const CITY_TEXTURE = "res://art/city-materials.png"
const PORTRAIT = "res://art/kuse-portrait.png"
const PANORAMA = "res://art/street-sky.png"
const BOOKSHOP = "res://art/shop-interior.png"
const TINT = Color("dff5e7")
const SCENE_GAME = "res://main.tscn"
const ENTRY_POINT = Vector3(4.84, 0.0, 3.3)
const NOTICE_POINT = Vector3(4.55, 0.0, -2.5)
const ASSISTANT_POINT = Vector3(8.8, 0.0, -3.0)

var art: Node3D
var puppet: Node3D
var pivot: Node3D
var camera: Camera3D
var font: SystemFont
var panels: Control
var detail: Label
var action: Label
var footer_hint: Label
var story_button: Button
var viewer_button: Button
var dialogue: Panel
var dialogue_button: Button
var menu_layer: Control
var rebind_panel: Control
var preview: Panel
var stopping := false
var motion := Vector3.ZERO
var facing := PI
var yaw := 0.0
var pitch := -0.08
var elapsed := 0.0
var elevated_train: Node3D
var street_bus: Node3D
var reading := false
var detail_seen := false
var capture_dir := ""
var rng := RandomNumberGenerator.new()
var meshes := {}
var colors := {}
var atlas: Image
var story := StoryRuntime.new()

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var args := OS.get_cmdline_user_args()
	if "--character-preview" in args:
		get_tree().change_scene_to_file.call_deferred(CHARACTER_VIEWER)
		set_process(false)
		return
	if "--smoke" in args or "--benchmark" in args:
		get_tree().change_scene_to_file.call_deferred(SCENE_GAME)
		set_process(false)
		return
	for arg in args:
		if arg.begins_with("--district-capture="):
			capture_dir = arg.trim_prefix("--district-capture=")
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	if ResourceLoader.exists(CITY_TEXTURE):
		atlas = load(CITY_TEXTURE).get_image()
		if atlas.is_compressed():
			atlas.decompress()
	rng.seed = 43865
	art = Node3D.new()
	art.name = "DistrictMeshes"
	add_child(art)
	make_light()
	build_street()
	make_player()
	make_interface()
	if "--district-benchmark" in args:
		benchmark()

func make_light() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	if ResourceLoader.exists(PANORAMA):
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = load(PANORAMA)
		sky.sky_material = panorama
	else:
		var clouds := ShaderMaterial.new()
		clouds.shader = SkyShader
		sky.sky_material = clouds
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b1d3fb")
	env.ambient_light_energy = 0.53
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 3.8
	env.glow_enabled = true
	env.glow_bloom = 0.05
	env.glow_intensity = 0.27
	env.fog_enabled = true
	env.fog_light_color = Color("b3cedd")
	env.fog_light_energy = 0.78
	env.fog_density = 0.0026
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.09
	env.adjustment_contrast = 1.045
	var environment := WorldEnvironment.new()
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -133, 0)
	sun.light_color = Color("ffecd0")
	sun.light_energy = 1.71
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 52.0
	sun.shadow_normal_bias = 0.72
	sun.shadow_bias = 0.07
	sun.light_angular_distance = 0.75
	add_child(sun)

func material(hex: String, rough: float = 0.8, metal: float = 0.0, flame: float = 0.0) -> StandardMaterial3D:
	var id := "%s:%s:%s:%s" % [hex, rough, metal, flame]
	if not colors.has(id):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(hex)
		mat.roughness = rough
		mat.metallic = metal
		if flame > 0.0:
			mat.emission_enabled = true
			mat.emission = Color(hex)
			mat.emission_energy_multiplier = flame
		colors[id] = mat
	return colors[id]

func surface(quadrant: Vector2i, tint: String, repeat: Vector3) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = 0.86
	if atlas != null:
		var half_size := atlas.get_size() / 2
		var tile := atlas.get_region(Rect2i(half_size * quadrant + Vector2i(4, 4), half_size - Vector2i(8, 8)))
		tile.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(tile)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.uv1_scale = repeat
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
	return mat

func glazing(hex: String) -> ShaderMaterial:
	var id := "glazing:" + hex
	if not colors.has(id):
		var mat := ShaderMaterial.new()
		mat.shader = WindowShader
		mat.set_shader_parameter("tint", Color(hex))
		colors[id] = mat
	return colors[id]

func primitive(form: String) -> PrimitiveMesh:
	if not meshes.has(form):
		var mesh: PrimitiveMesh
		match form:
			"sphere":
				var sphere := SphereMesh.new()
				sphere.radius = 0.5
				sphere.height = 1.0
				sphere.radial_segments = 18
				sphere.rings = 9
				mesh = sphere
			"column", "cone":
				var cylinder := CylinderMesh.new()
				cylinder.top_radius = 0.0 if form == "cone" else 0.5
				cylinder.bottom_radius = 0.5
				cylinder.height = 1.0
				cylinder.radial_segments = 10
				cylinder.rings = 1
				mesh = cylinder
			_:
				mesh = BoxMesh.new()
		meshes[form] = mesh
	return meshes[form]

func piece(parent: Node3D, point: Vector3, dimensions: Vector3, mat: Material, form: String = "box", shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = primitive(form)
	node.position = point
	node.scale = dimensions
	node.material_override = mat
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func part(parent: Node3D, x: float, y: float, z: float, w: float, h: float, d: float, mat: Material, shadow: bool = true) -> MeshInstance3D:
	return piece(parent, Vector3(x, y, z), Vector3(w, h, d), mat, "box", shadow)

func node_at(parent: Node3D, point: Vector3, rotation_y: float = 0.0) -> Node3D:
	var node := Node3D.new()
	node.position = point
	node.rotation.y = rotation_y
	parent.add_child(node)
	return node

func word(parent: Node3D, caption: String, p: Vector3, width: float, hex: String) -> void:
	var text := Label3D.new()
	text.font = font
	text.text = caption
	text.font_size = 82
	text.pixel_size = width / 82.0
	text.outline_size = 0
	text.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	text.modulate = Color(hex)
	text.position = p
	parent.add_child(text)

func build_street() -> void:
	var stone := surface(Vector2i(0, 0), "f3ebdb", Vector3.ONE * 0.31)
	var asphalt := surface(Vector2i(1, 0), "9aabb4", Vector3.ONE * 0.48)
	var ivory := surface(Vector2i(0, 1), "f7f0e2", Vector3.ONE * 0.44)
	var glazed := surface(Vector2i(1, 1), "a8bfae", Vector3.ONE * 0.59)
	var curb := material("ded6c1")
	var stripes := material("e8e6dd")
	part(art, -3.8, -0.375, -28, 10, 0.36, 137, asphalt, false)
	part(art, 6.5, -0.12, -28, 12.4, 0.24, 137, stone, false)
	part(art, -12.5, -0.13, -28, 7.05, 0.24, 137, stone, false)
	for lane_side in [-8.78, 0.91]:
		part(art, lane_side, -0.065, -28, 0.235, 0.19, 137, curb, false)
		part(art, lane_side + (0.26 if lane_side < -4 else -0.26), -0.182, -28, 0.09, 0.01, 137, stripes, false)
	for i in range(20):
		part(art, -4.0, -0.187, 29.0 - i * 5.65, 0.145, 0.008, 2.1, stripes, false)
	for crossing in [4.8, -31.0]:
		for i in range(12):
			part(art, -8.14 + i * 0.742, -0.18, crossing, 0.43, 0.009, 2.85, stripes, false)
		for x in [-9.18, 1.32]:
			part(art, x, 0.017, crossing, 0.32, 0.028, 3.0, material("d2ae65"), false)
			for i in range(12):
				for line in range(2):
					piece(art, Vector3(x - 0.075 + line * 0.15, 0.042, crossing - 1.36 + i * 0.245), Vector3(0.065, 0.023, 0.069), material("c2a15d"), "sphere", false)
	for side in [-1, 1]:
		for i in range(6):
			var length := 11.8 + (i % 2) * 2.2
			var point := Vector3(10.8 if side > 0 else -11.9, 0, 12.4 - i * 15.25)
			var variant := i % 3
			var shell: Material = [ivory, material("c3b6a6"), material("b1c9c8")][variant]
			var accent: Material = [glazed, material("9c6555"), material("477a88")][variant]
			var name: String = ["白栞书店", "理科器材", "駅前ベーカリー", "交番", "展覧室", "第七学区"][(i + (0 if side > 0 else 3)) % 6]
			var building := node_at(art, point, -PI * 0.5 if side > 0 else PI * 0.5)
			if side < 0 and i == 2:
				science_pavilion(building)
			else:
				make_block(building, length, 7.2 + i % 4 * 1.65, shell, accent, name, variant, side > 0 and i < 2)
	for i in range(7):
		var z := 12.1 - i * 12.2
		lamp(1.45, z, i % 2 == 0)
		if i % 2 == 0:
			lamp(-9.34, z - 3.8, false)
	for tree_position in [Vector3(2.65, 0, 8.5), Vector3(3.1, 0, -9.5), Vector3(2.75, 0, -25.4), Vector3(2.6, 0, -48.4), Vector3(-10.3, 0, 1.4), Vector3(-10.5, 0, -21.0), Vector3(-10.8, 0, -46.5)]:
		tree(tree_position)
	draw_planter(Vector3(7.2, 0.0, 6.2), 2.55)
	draw_planter(Vector3(6.1, 0.0, -12.5), 2.6)
	draw_planter(Vector3(3.0, 0.0, -34.2), 2.3)
	draw_planter(Vector3(-10.3, 0.0, -8.6), 1.4)
	sign_station(Vector3(4.0, 0.0, -16.75))
	bench(Vector3(4.1, 0.0, -3.6), PI * 0.5)
	bench(Vector3(5.25, 0.0, -23.8), -PI * 0.5)
	bicycle(Vector3(7.9, 0.0, 6.8), -0.17, "567f82")
	bicycle(Vector3(7.9, 0.0, 5.6), 0.13, "a86752")
	notice_board(NOTICE_POINT)
	station_canopy(Vector3(5.60, 0.0, -17.85))
	bridge()
	for i in range(14):
		var distant := node_at(art, Vector3(-36.0 + i * 5.8, 0, -94.0 - rng.randf_range(0.0, 12.0)))
		var height := rng.randf_range(11.0, 26.0)
		part(distant, 0, height / 2.0, 0, rng.randf_range(4.2, 6.6), height, 4.6, material(["a0b8c4", "93b0c0", "aec0c2"][i % 3]), false)
		for level in range(1, roundi(height)):
			part(distant, 0, level, 2.33, 3.5, 0.24, 0.10, material("809da9"), false)
	batch_street()
	bus(Vector3(-6.4, 0.0, -15.7))
	add_elevated_train()
	add_pedestrians()

func make_block(unit: Node3D, width: float, height: float, shell: Material, accent: Material, name: String, variant: int, interiors: bool) -> void:
	var frame := material("486568", 0.46, 0.2)
	var glass := glazing("63878b")
	var inner := material("29373c")
	var ivory := material("ede0c8")
	part(unit, 0, height / 2.0, -3.6, width, height, 7.2, shell)
	part(unit, 0, height + 0.11, -3.6, width + 0.22, 0.23, 7.45, ivory)
	part(unit, 0, 0.27, 0.052, width + 0.012, 0.56, 0.107, accent)
	var count := int(width / 2.55)
	var bay := (width - 0.8) / count
	for floor_index in range(1, int(height / 2.5)):
		var level := 1.2 + floor_index * 2.51
		part(unit, 0, level - 0.71, 0.061, width, 0.075, 0.135, accent, false)
		for index in range(count):
			var x := -width / 2.0 + 0.4 + (index + 0.5) * bay
			part(unit, x, level, 0.085, bay - 0.35, 1.55, 0.19, frame, false)
			part(unit, x, level + 0.025, 0.191, bay - 0.49, 1.36, 0.041, glass, false)
			part(unit, x - 0.24, level, 0.215, 0.039, 1.39, 0.038, frame, false)
			part(unit, x, level - 0.51, 0.219, bay - 0.48, 0.04, 0.035, ivory, false)
			part(unit, x, level - 0.795, 0.19, bay - 0.19, 0.096, 0.39, ivory, false)
			if variant == 2 and index % 2 == 0:
				part(unit, x - 0.62, level + 0.078, 0.23, 0.38, 1.28, 0.16, accent, false)
	for index in range(count):
		var x := -width / 2.0 + 0.4 + (index + 0.5) * bay
		var opening := bay - 0.23
		part(unit, x, 1.44, 0.105, opening, 2.5, 0.22, accent)
		part(unit, x, 1.45, 0.232, opening - 0.19, 2.27, 0.068, inner, false)
		if interiors and index != count - 1 and ResourceLoader.exists(BOOKSHOP):
			store_interior(unit, Vector3(x, 1.45, 0.275), opening - 0.23)
			for offset in [-0.34, 0.34]:
				part(unit, x + offset, 1.48, 0.288, 0.028, 2.2, 0.027, frame, false)
		else:
			for panel_index in range(3):
				var dx := (panel_index - 1) * (opening - 0.22) / 3.0
				part(unit, x + dx, 1.49, 0.281, (opening - 0.22) / 3.0 - 0.055, 2.06, 0.047, glazing(["516c66", "646a53", "436679"][(index + panel_index) % 3]), false)
		part(unit, x, 0.935, 0.311, opening - 0.19, 0.044, 0.067, frame, false)
		if index % 2 == 0:
			part(unit, x - 0.37, 1.77, 0.314, 0.27, 0.34, 0.05, material(["e5c48c", "98bcb7", "d99c87"][index % 3]), false)
	part(unit, 0, 3.37, 0.159, width - 0.3, 0.53, 0.33, accent)
	part(unit, 0, 3.07, 0.22, width - 0.24, 0.06, 0.35, material("fce6b5", 0.63, 0, 0.45), false)
	word(unit, name, Vector3(0, 3.41, 0.348), 0.32, "fffae4")
	if variant != 2:
		for stripe in range(19):
			var strip := part(unit, (stripe - 9) * width / 21.0, 2.74, 0.82, width / 20.96, 0.067, 1.36, ivory if stripe % 3 == 0 else accent, false)
			strip.rotation.x = 0.20
			part(unit, (stripe - 9) * width / 21.0, 2.55, 1.49, width / 20.96, 0.24, 0.068, ivory if stripe % 3 == 0 else accent, false)
	for x in [-width / 2.0 + 0.36, width / 2.0 - 0.36]:
		part(unit, x, height * 0.5, 0.17, 0.11, height - 0.26, 0.13, ivory, false)
	part(unit, -width * 0.31, height + 0.54, -2.77, 2.0, 0.72, 1.21, material("7c9296"))
	for vent in range(7):
		part(unit, -width * 0.31 - 0.75 + vent * 0.23, height + 0.53, -2.15, 0.075, 0.4, 0.06, frame, false)

func store_interior(unit: Node3D, at: Vector3, width: float) -> void:
	if not colors.has("shop"):
		var interior := StandardMaterial3D.new()
		interior.albedo_texture = load(BOOKSHOP)
		interior.albedo_color = Color("baa89a")
		interior.emission_enabled = true
		interior.emission_texture = interior.albedo_texture
		interior.emission = Color("674f3f")
		interior.emission_energy_multiplier = 0.21
		interior.roughness = 0.62
		colors["shop"] = interior
	var quad := QuadMesh.new()
	quad.size = Vector2(width, 2.11)
	var picture := MeshInstance3D.new()
	picture.mesh = quad
	picture.position = at
	picture.material_override = colors["shop"]
	picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	unit.add_child(picture)

func science_pavilion(unit: Node3D) -> void:
	var white := material("e2d9bc")
	var frame := material("58797c", 0.44, 0.46)
	var lit := material("e9c282", 0.48, 0, 0.53)
	part(unit, 0, 3.28, -3.2, 13.3, 6.56, 6.4, white)
	part(unit, -0.1, 4.23, 0.01, 13.35, 2.86, 0.14, glazing("6f8e8d"))
	part(unit, 0, 2.14, 0.09, 13.4, 3.89, 0.36, glazing("405a66"))
	part(unit, 0, 4.05, 0.30, 14.1, 0.41, 1.31, frame)
	part(unit, 0, 3.83, 0.91, 13.97, 0.06, 0.13, lit, false)
	part(unit, 0, 4.26, 0.76, 6.33, 0.48, 0.34, frame)
	word(unit, "第七学区 · 科学见本市", Vector3(0, 4.27, 0.95), 0.34, "f2e5c8")
	for x in range(-6, 7):
		part(unit, x, 1.89, 0.29, 0.058, 3.81, 0.15, frame, false)
		part(unit, x, 5.04, 0.25, 0.059, 2.02, 0.14, frame, false)
	part(unit, 0, 0.10, 0.43, 13.72, 0.20, 1.43, white)
	var annulus := TorusMesh.new()
	annulus.inner_radius = 0.86
	annulus.outer_radius = 1.04
	for i in range(3):
		var ring := MeshInstance3D.new()
		ring.mesh = annulus
		ring.position = Vector3(3.1, 7.58, -0.22)
		ring.rotation = Vector3(PI / 2.0, i * 2.094, 0.52 + i * 0.32)
		ring.material_override = material(["33878b", "baa564", "76a6a6"][i], 0.36, 0.32)
		unit.add_child(ring)
	piece(unit, Vector3(3.1, 7.58, -0.22), Vector3(0.58, 0.58, 0.58), material("8ec2c5", 0.28, 0.2, 0.19), "sphere")

func lamp(x: float, z: float, banner: bool) -> void:
	var unit := node_at(art, Vector3(x, 0, z))
	var dark := material("405e65", 0.55, 0.4)
	piece(unit, Vector3(0, 2.2, 0), Vector3(0.14, 4.4, 0.14), dark, "column")
	piece(unit, Vector3(0, 0.22, 0), Vector3(0.28, 0.44, 0.28), dark, "column")
	var arm := part(unit, -0.55, 4.27, 0, 1.24, 0.095, 0.12, dark)
	arm.rotation.z = -0.10
	part(unit, -1.18, 4.2, 0, 0.46, 0.13, 0.26, dark)
	part(unit, -1.18, 4.12, 0, 0.39, 0.035, 0.20, material("faedb9", 0.42, 0, 0.8), false)
	if banner:
		part(unit, 0, 3.62, 0.39, 0.1, 0.066, 0.77, dark)
		var flag := node_at(unit, Vector3(0, 3.19, 0.42), PI * 0.5)
		part(flag, 0, 0, 0, 0.61, 0.80, 0.025, material("507d79"))
		word(flag, "大霸星祭", Vector3(0, 0.12, 0.021), 0.11, "e4eee2")
		word(flag, "07", Vector3(0, -0.15, 0.022), 0.24, "f6e6b8")

func notice_board(point: Vector3) -> void:
	var unit := node_at(art, point, -0.34)
	var frame := material("486c66", 0.52, 0.31)
	for x in [-0.44, 0.44]:
		part(unit, x, 0.84, 0, 0.061, 1.67, 0.09, frame)
	part(unit, 0, 1.27, 0, 1.04, 0.94, 0.102, frame)
	part(unit, 0, 1.27, 0.058, 0.939, 0.83, 0.020, material("e4e0c7"), false)
	part(unit, 0, 1.55, 0.072, 0.939, 0.23, 0.025, material("699884"), false)
	word(unit, "大霸星祭", Vector3(0, 1.55, 0.097), 0.165, "fdf1d2")
	word(unit, "试跑通告", Vector3(0, 1.29, 0.095), 0.107, "3b6359")
	for i in range(4):
		part(unit, -0.06, 1.15 - 0.054 * i, 0.080, 0.68 - 0.10 * (i % 3), 0.012, 0.007, material("8f9e88"), false)

func station_canopy(point: Vector3) -> void:
	var unit := node_at(art, point)
	var white := material("c8d0c3")
	var dark := material("507a7b", 0.52, 0.31)
	var floor_mat := material("a5b5ac")
	part(unit, 1.72, 0.067, -1.84, 4.58, 0.134, 4.02, floor_mat)
	for x in [-0.28, 3.7]:
		part(unit, x, 1.29, -1.78, 0.22, 2.58, 0.19, dark)
		part(unit, x, 0.46, -2.35, 0.17, 0.94, 1.23, white)
	for i in range(8):
		var angle := -0.72 + i * 0.19
		var canopy := part(unit, 1.72 + sin(angle) * 2.88, 1.08 + cos(angle) * 2.5, -1.86, 0.61, 0.10, 4.25, dark if i % 2 else white)
		canopy.rotation.z = -angle
	part(unit, 1.72, 2.78, 0.18, 4.42, 0.31, 0.13, dark)
	word(unit, "二日站  /  入口", Vector3(1.72, 2.79, 0.262), 0.22, "e6f4dd")
	part(unit, 3.89, 0.47, -0.01, 0.52, 0.96, 0.42, dark)

func gather_batches(node: Node3D, batches: Dictionary) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mesh_node := child as MeshInstance3D
			if mesh_node.mesh is TorusMesh:
				continue
			var point := mesh_node.global_position
			var tile := Vector2i(floori(point.x / 7.0), floori(point.z / 12.0))
			# Ground slabs stretch across the whole view and remain individually culled.
			if mesh_node.scale.x > 12.0 or mesh_node.scale.z > 12.0:
				continue
			var key := "%s/%s/%s/%s" % [tile, mesh_node.mesh.get_instance_id(), mesh_node.material_override.get_instance_id(), mesh_node.cast_shadow]
			if not batches.has(key):
				batches[key] = []
			batches[key].append(mesh_node)
		elif child is Node3D:
			gather_batches(child, batches)

func batch_street() -> void:
	var batches := {}
	gather_batches(art, batches)
	for copies: Array in batches.values():
		if copies.size() < 3:
			continue
		var reference: MeshInstance3D = copies[0]
		var data := MultiMesh.new()
		data.transform_format = MultiMesh.TRANSFORM_3D
		data.mesh = reference.mesh
		data.instance_count = copies.size()
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = data
		batch.material_override = reference.material_override
		batch.cast_shadow = reference.cast_shadow
		art.add_child(batch)
		for i in range(copies.size()):
			data.set_instance_transform(i, copies[i].global_transform)
			copies[i].free()

func tree(point: Vector3) -> void:
	var unit := node_at(art, point, rng.randf_range(-0.9, 0.9))
	var bark := material("827568")
	part(unit, 0, 0.08, 0, 1.8, 0.17, 1.85, material("a1a49a"))
	part(unit, 0, 0.178, 0, 1.62, 0.04, 1.64, material("7e8671"))
	piece(unit, Vector3(0, 1.62, 0), Vector3(0.26, 3.02, 0.26), bark, "column")
	for i in range(4):
		var angle := i * TAU / 4.0 + 0.37
		var branch := piece(unit, Vector3(cos(angle) * 0.31, 2.43 + i * 0.07, sin(angle) * 0.31), Vector3(0.125, 1.26, 0.125), bark, "column")
		branch.rotation = Vector3(sin(angle) * 0.53, 0, -cos(angle) * 0.53)
	for i in range(27):
		var phase := i * 2.399
		var ring := sqrt(float(i) / 26.0) * 1.27
		var center := Vector3(cos(phase) * ring, 4.23 - ring * 0.66 + rng.randf_range(-0.24, 0.23), sin(phase) * ring)
		var span := rng.randf_range(0.63, 1.10)
		var leaf := piece(unit, center, Vector3(span, span * 0.73, span * 0.91), material(["538861", "68975a", "789c5b", "719d64", "53866f"][i % 5]), "sphere", i % 2 == 0)
		leaf.rotation.z = rng.randf_range(-0.6, 0.6)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(590):
		var angle := rng.randf_range(0.0, TAU)
		var arc := rng.randf_range(-0.65, 1.24)
		var distance := rng.randf_range(1.15, 1.78)
		var center := Vector3(cos(angle) * distance * cos(arc), 3.62 + sin(arc) * distance * 0.76, sin(angle) * distance * cos(arc))
		var pitch_angle := rng.randf_range(-0.6, 0.9)
		var blade := Vector3(cos(angle) * cos(pitch_angle), sin(pitch_angle), sin(angle) * cos(pitch_angle)) * rng.randf_range(0.11, 0.23)
		var wing := Vector3(-sin(angle), 0.23, cos(angle)) * rng.randf_range(0.07, 0.12)
		var tip := center + blade
		var heel := center - blade * 0.73
		var tint: Color = [Color("549363"), Color("6eaa69"), Color("88b775"), Color("93be73"), Color("417b5c")][i % 5]
		for vertex in [heel, center + wing, tip, heel, tip, center - wing]:
			leaves.set_color(tint)
			leaves.add_vertex(vertex)
	leaves.generate_normals()
	var foliage := MeshInstance3D.new()
	foliage.mesh = leaves.commit()
	foliage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not colors.has("leaf_cards"):
		var foliage_material := ShaderMaterial.new()
		foliage_material.shader = LeavesShader
		colors["leaf_cards"] = foliage_material
	foliage.material_override = colors["leaf_cards"]
	unit.add_child(foliage)

func draw_planter(point: Vector3, width: float) -> void:
	var unit := node_at(art, point)
	part(unit, 0, 0.2, 0, width, 0.40, 0.97, material("c7c8b7"))
	part(unit, 0, 0.42, 0, width + 0.04, 0.085, 1.01, material("e3daca"))
	part(unit, 0, 0.465, 0, width - 0.16, 0.04, 0.83, material("77856c"))
	for i in range(14):
		var x := rng.randf_range(-0.48, 0.48) * width
		var z := rng.randf_range(-0.4, 0.4)
		piece(unit, Vector3(x, rng.randf_range(0.52, 0.70), z), Vector3(0.29, 0.37, 0.24), material(["628b5d", "739367", "8b9f69"][i % 3]), "sphere", false)
		piece(unit, Vector3(x, rng.randf_range(0.69, 0.85), z), Vector3(0.093, 0.067, 0.093), material(["d9a19c", "eee2b8", "e5b880"][i % 3]), "sphere", false)

func sign_station(point: Vector3) -> void:
	var unit := node_at(art, point, -0.11)
	var structure := material("496a73", 0.51, 0.24)
	part(unit, 0, 1.42, 0, 1.17, 2.84, 0.27, structure)
	part(unit, 0, 2.39, 0.147, 1.01, 0.62, 0.034, material("acdfcf", 0.46, 0.0, 0.19), false)
	word(unit, "M", Vector3(0, 2.43, 0.179), 0.57, "27494c")
	word(unit, "二日站", Vector3(0, 1.87, 0.151), 0.24, "edf7e8")
	word(unit, "FUTSUKA", Vector3(0, 1.64, 0.151), 0.115, "bddfcd")
	part(unit, 0, 0.9, 0.152, 0.84, 1.04, 0.045, material("e5e5d5"), false)
	for index in range(4):
		part(unit, 0, 1.17 - index * 0.13, 0.181, 0.56 - index * 0.04, 0.034, 0.015, material("8da89f"), false)

func bench(point: Vector3, angle: float) -> void:
	var unit := node_at(art, point, angle)
	var wood := material("a57c57")
	var leg := material("57777a", 0.63, 0.2)
	for side in [-0.76, 0.76]:
		part(unit, side, 0.23, 0, 0.085, 0.46, 0.43, leg)
		part(unit, side, 0.55, -0.19, 0.068, 0.64, 0.085, leg)
	for strip in range(5):
		part(unit, 0, 0.45, (strip - 2) * 0.09, 2.03, 0.045, 0.082, wood)
	for strip in range(4):
		part(unit, 0, 0.61 + strip * 0.077, -0.23, 2.03, 0.063, 0.052, wood)

func cable(parent: Node3D, a: Vector3, b: Vector3, width: float, mat: Material) -> void:
	var delta := b - a
	var cylinder := piece(parent, (a + b) / 2, Vector3(width, delta.length(), width), mat, "column", false)
	var axis := Vector3.UP.cross(delta.normalized())
	if axis.length_squared() > 0.001:
		cylinder.quaternion = Quaternion(axis.normalized(), Vector3.UP.angle_to(delta))

func bicycle(point: Vector3, angle: float, hex: String) -> void:
	var unit := node_at(art, point, angle)
	var dark := material("394e51")
	var trim := material(hex)
	var centers := [Vector3(0, 0.31, -0.51), Vector3(0, 0.31, 0.57)]
	for center in centers:
		var wheel := TorusMesh.new()
		wheel.inner_radius = 0.265
		wheel.outer_radius = 0.304
		wheel.rings = 18
		wheel.ring_segments = 8
		var tire := MeshInstance3D.new()
		tire.mesh = wheel
		tire.material_override = dark
		tire.position = center
		tire.rotation.z = PI / 2
		unit.add_child(tire)
		for spoke in range(6):
			var phase := spoke * PI / 3
			cable(unit, center, center + Vector3(0, cos(phase) * 0.27, sin(phase) * 0.27), 0.008, material("adada2"))
	var middle := Vector3(0, 0.33, 0.04)
	var saddle := Vector3(0, 0.85, -0.22)
	var steer := Vector3(0, 0.92, 0.43)
	for link in [[centers[0],saddle], [centers[0],middle], [middle,saddle], [middle,steer], [saddle,steer], [centers[1],steer]]:
		cable(unit, link[0], link[1], 0.029, trim)
	part(unit, 0, 0.875, -0.23, 0.13, 0.05, 0.26, dark)
	part(unit, 0, 0.94, 0.43, 0.37, 0.035, 0.041, dark)

func bus(point: Vector3) -> void:
	var unit := node_at(art, point, PI)
	street_bus = unit
	var shell := material("dce0c4")
	var lower := material("608b80")
	var window := material("596e79", 0.22, 0.27)
	part(unit, 0, 1.49, 0, 2.65, 2.56, 8.3, shell)
	part(unit, 0, 0.73, 0.02, 2.69, 0.80, 8.39, lower)
	part(unit, 0, 2.77, 0, 2.48, 0.18, 8.16, shell)
	part(unit, 0, 2, 4.18, 2.31, 1.15, 0.071, window)
	word(unit, "二日駅 循環", Vector3(0, 2.42, 4.23), 0.21, "fff0c4")
	for side in [-1, 1]:
		for i in range(6):
			part(unit, 1.337 * side, 1.99, (i - 2.5) * 1.33, 0.052, 1.11, 1.235, window, false)
		for z in [-2.51, 2.45]:
			var wheel := piece(unit, Vector3(1.164 * side, 0.50, z), Vector3(0.93, 0.37, 0.93), material("373e42"), "column")
			wheel.rotation.z = PI / 2
		part(unit, 1.01 * side, 0.96, 4.23, 0.36, 0.17, 0.063, material("fff0bd", 0.61, 0, 0.59), false)

func bridge() -> void:
	var steel := material("7c9ca0")
	var trim := material("b9c9bc")
	part(art, -4, 7.08, -49, 25.5, 0.27, 3.2, steel)
	part(art, -4, 8.61, -49, 25.5, 0.13, 3.35, steel)
	for x in [-13, 7.8]:
		part(art, x, 3.51, -49.2, 0.51, 7.0, 1.32, trim)
	for index in range(20):
		part(art, -16 + index * 1.27, 7.86, -47.46, 0.079, 1.51, 0.08, trim, false)
		var brace := part(art, -15.4 + index * 1.25, 7.86, -47.46, 0.055, 1.75, 0.08, trim, false)
		brace.rotation.z = 0.64 if index % 2 == 0 else -0.64
	part(art, -4, 7.33, -47.40, 25.5, 0.11, 0.052, trim)
	part(art, -4, 8.35, -47.4, 25.5, 0.11, 0.052, trim)
	part(art, -4, 8.83, -49.4, 36.0, 0.28, 2.45, material("60777d"))
	for i in range(14):
		part(art, 7.3, 6.86, -43.0 - i * 2.5, 0.10, 0.14, 1.35, trim, false)

func add_elevated_train() -> void:
	elevated_train = node_at(art, Vector3(-17, 9.02, -49.5))
	var body := material("dce4d5")
	var stripe := material("5d978e")
	var black := material("485e6a")
	for car in range(3):
		var x := car * -6.43
		part(elevated_train, x, 0.84, 0, 6.2, 1.66, 1.8, body, false)
		part(elevated_train, x, 0.31, 0.916, 6.19, 0.25, 0.047, stripe, false)
		for pane in range(6):
			part(elevated_train, x - 2.6 + pane * 1.04, 1.04, 0.924, 0.86, 0.64, 0.052, black, false)

func add_pedestrians() -> void:
	for i in range(6):
		var person := make_background_pedestrian(["a9a997", "647e88", "b28a7a", "9a9c82", "747d83", "a2837e"][i])
		person.position = [Vector3(4.5, 0, -10.1), ASSISTANT_POINT, Vector3(5.3, 0, -32.2), Vector3(-10.5, 0, -28.4), Vector3(3.1, 0, -19.5), Vector3(3.7, 0, -20.5)][i]
		person.rotation.y = [2.0, -1.0, 1.0, 0.84, 0.36, -1.32][i]

func make_background_pedestrian(tone: String) -> Node3D:
	var figure := node_at(art, Vector3.ZERO)
	var cloth := material(tone, 0.90)
	var shade := material(tone, 0.88)
	var pants := material("3d515b")
	var black := material("2b3d46")
	var hair := material("51484b", 0.58)
	var skin := material("e2ad98", 0.75)
	piece(figure, Vector3(0, 1.35, 0), Vector3(0.421, 0.51, 0.252), cloth, "sphere")
	piece(figure, Vector3(0, 1.13, 0.005), Vector3(0.353, 0.385, 0.244), cloth, "sphere")
	piece(figure, Vector3(0, 1.60, 0), Vector3(0.111, 0.15, 0.109), skin, "column")
	piece(figure, Vector3(0, 1.735, 0.013), Vector3(0.226, 0.303, 0.237), skin, "sphere")
	piece(figure, Vector3(0, 1.827, -0.032), Vector3(0.256, 0.219, 0.255), hair, "sphere")
	for i in range(8):
		var theta := i * TAU / 8.0
		var tuft := piece(figure, Vector3(cos(theta) * 0.075, 1.876 - (i % 3) * 0.016, sin(theta) * 0.073 - 0.025), Vector3(0.106, 0.168, 0.106), hair, "cone", false)
		tuft.rotation = Vector3(sin(theta) * 0.92 + 0.24, 0, -cos(theta) * 0.87 - 0.55)
	piece(figure, Vector3(0, 1.758, -0.056), Vector3(0.212, 0.157, 0.177), hair, "sphere", false)
	for side in [-1, 1]:
		piece(figure, Vector3(0.109 * side, 1.735, 0.009), Vector3(0.033, 0.059, 0.041), skin, "sphere", false)
		piece(figure, Vector3(0.046 * side, 1.758, 0.112), Vector3(0.035, 0.019, 0.018), material("eef4e4"), "sphere", false)
		piece(figure, Vector3(0.042 * side, 1.758, 0.117), Vector3(0.016, 0.018, 0.015), material("476971"), "sphere", false)
		var arm := node_at(figure, Vector3(0.195 * side, 1.475, 0.0))
		arm.name = "ArmLeft" if side < 0 else "ArmRight"
		arm.rotation.z = side * 0.13
		piece(arm, Vector3(0, -0.15, 0), Vector3(0.117, 0.366, 0.136), cloth, "sphere")
		piece(arm, Vector3(0.004 * side, -0.305, 0.011), Vector3(0.099, 0.26, 0.112), cloth, "sphere")
		piece(arm, Vector3(0.004 * side, -0.395, 0.019), Vector3(0.096, 0.061, 0.115), shade, "sphere", false)
		piece(arm, Vector3(0.002 * side, -0.45, 0.021), Vector3(0.073, 0.122, 0.071), skin, "sphere")
		var leg := node_at(figure, Vector3(0.095 * side, 0.956, 0.0))
		leg.name = "LegLeft" if side < 0 else "LegRight"
		piece(leg, Vector3(0, -0.27, 0), Vector3(0.153, 0.55, 0.168), pants, "sphere")
		piece(leg, Vector3(0, -0.654, 0), Vector3(0.127, 0.432, 0.139), pants, "sphere")
		piece(leg, Vector3(0, -0.886, 0.065), Vector3(0.145, 0.133, 0.254), black, "sphere")
		part(leg, 0, -0.935, 0.081, 0.137, 0.033, 0.232, material("6e8588"), false)
	return figure

func make_player() -> void:
	puppet = Character.new()
	art.add_child(puppet)
	puppet.position = ENTRY_POINT
	puppet.rotation.y = PI
	pivot = node_at(self, puppet.position + Vector3(0, 1.07, 0))
	camera = Camera3D.new()
	camera.position = Vector3(0.87, 1.38, 3.93)
	camera.fov = 63.5
	camera.near = 0.14
	camera.far = 132.0
	pivot.add_child(camera)
	camera.rotation.x = -0.09
	camera.current = true
	puppet.reset_physics_interpolation()
	pivot.reset_physics_interpolation()
	camera.reset_physics_interpolation()

func style(fill: String, edge: String, corners: int = 13) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(fill)
	box.border_color = Color(edge)
	box.set_border_width_all(1)
	box.set_corner_radius_all(corners)
	return box

func panel(area: Rect2, fill: String, edge: String, parent: Control = null) -> Panel:
	var node := Panel.new()
	node.position = area.position
	node.size = area.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style(fill, edge))
	(panels if parent == null else parent).add_child(node)
	return node

func caption(text: String, area: Rect2, size: int, tint: Color = TINT, parent: Control = null) -> Label:
	var node := Label.new()
	node.text = text
	node.position = area.position
	node.size = area.size
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", tint)
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(panels if parent == null else parent).add_child(node)
	return node

func control(text: String, area: Rect2, callback: Callable, parent: Control = null, allow_focus: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.position = area.position
	button.size = area.size
	button.focus_mode = Control.FOCUS_ALL if allow_focus else Control.FOCUS_NONE
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", style("203d43e9", "81aaa181", 9))
	button.add_theme_stylebox_override("hover", style("316267fa", "bad8c4a8", 9))
	button.add_theme_stylebox_override("pressed", style("1a5052f4", "bad8c4a8", 9))
	var focus_box := style("316267fa", "a0e8cb", 9)
	focus_box.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus_box)
	button.pressed.connect(callback)
	(panels if parent == null else parent).add_child(button)
	return button

func make_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panels = Control.new()
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panels)
	panels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var banner := panel(Rect2(26, 27, 352, 103), "17282ddd", "8caaa76b")
	var hud_identity := story.get_hud_identity("city", false)
	caption(str(hud_identity["title"]), Rect2(17, 10, 178, 29), 18, Color("eaf5e4"), banner)
	caption("第七学区 · 二日站街口", Rect2(17, 38, 319, 32), 22, TINT, banner)
	caption("大霸星祭筹备期", Rect2(204, 9, 125, 26), 13, Color("a9c8b9"), banner)
	detail = caption("前方公告栏 · 试跑路线有变", Rect2(17, 75, 318, 19), 13, Color("c1d7cb"), banner)
	story_button = control("进入序章", Rect2(1054, 28, 192, 43), enter_story)
	viewer_button = control("模型查看", Rect2(1054, 77, 192, 34), open_character_viewer)
	panel(Rect2(26, 652, 560, 41), "17282ddd", "8caaa76b")
	footer_hint = caption("", Rect2(42, 659, 530, 25), 13)
	preview = panel(Rect2(937, 624, 309, 68), "17282dea", "8caaa76b")
	action = caption("", Rect2(16, 8, 280, 49), 17, Color("e4f3e2"), preview)
	preview.hide()
	GameSession.input.device_changed.connect(_on_input_changed)
	GameSession.input.bindings_changed.connect(refresh_hints)
	refresh_hints()

func _on_input_changed(_mode: String) -> void:
	refresh_hints()

func _interact_prompt_key() -> String:
	var key: String = GameSession.input.get_action_hint("interact", "", true)
	return "%s / A" % key if GameSession.input.is_gamepad() else key

func refresh_hints() -> void:
	var ic: Node = GameSession.input
	if is_instance_valid(story_button):
		story_button.text = "进入序章　" + (ic.get_action_hint("pause", "gamepad", true) + "菜单" if ic.is_gamepad() else "↵")
	if is_instance_valid(viewer_button):
		var mv: String = ic.get_action_hint("open_model_viewer", "", true)
		viewer_button.text = "模型查看" if mv == "未绑定" else ("模型查看　" + mv)
	if is_instance_valid(footer_hint):
		if ic.is_gamepad():
			footer_hint.text = "%s 移动　%s 奔跑　%s 镜头　%s 菜单" % [
				ic.get_move_hint(),
				ic.get_action_hint("dash", "", true),
				ic.get_camera_hint(),
				ic.get_action_hint("pause", "", true),
			]
		else:
			footer_hint.text = "%s 移动　%s 奔跑　按住右键转动镜头　%s 菜单　%s 全屏" % [
				ic.get_move_hint(),
				ic.get_action_hint("dash", "", true),
				ic.get_action_hint("pause", "", true),
				ic.get_action_hint("toggle_fullscreen", "", true),
			]
	if is_instance_valid(dialogue_button):
		dialogue_button.text = "继续　" + _interact_prompt_key()

func open_character_viewer() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(CHARACTER_VIEWER)

func enter_story() -> void:
	if stopping:
		return
	stopping = true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(SCENE_GAME)

func close_conversation() -> void:
	if is_instance_valid(dialogue):
		dialogue.queue_free()
		dialogue = null
	dialogue_button = null
	reading = false

func open_district_menu() -> void:
	if is_instance_valid(menu_layer):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer = UI.curtain(panels)
	var card := UI.panel(menu_layer, Rect2(420, 148, 440, 424))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "街区菜单", Rect2(28, 22, 384, 42), 28)
	var resume_btn := UI.button(card, "继续漫游", Rect2(28, 82, 384, 44), close_district_menu, true)
	var story_m := UI.button(card, "进入序章", Rect2(28, 136, 384, 42), func() -> void:
		close_district_menu()
		enter_story()
	)
	var model_m := UI.button(card, "模型查看", Rect2(28, 188, 384, 42), func() -> void:
		close_district_menu()
		open_character_viewer()
	)
	var rebind_m := UI.button(card, "按键设置", Rect2(28, 240, 384, 42), func() -> void:
		if not is_instance_valid(rebind_panel):
			rebind_panel = RebindPanel.open_in(panels, func() -> void:
				rebind_panel = null
				if is_instance_valid(menu_layer):
					resume_btn.grab_focus()
			)
	)
	var full_m := UI.button(card, "切换全屏", Rect2(28, 292, 384, 42), GameSession.toggle_fullscreen)
	var main_m := UI.button(card, "返回主菜单", Rect2(28, 344, 384, 42), func() -> void:
		close_district_menu()
		GameSession.change(GameSession.SHELL)
	)
	var items := [resume_btn, story_m, model_m, rebind_m, full_m, main_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	resume_btn.grab_focus()

func close_district_menu() -> void:
	if is_instance_valid(menu_layer):
		menu_layer.queue_free()
		menu_layer = null

func interact() -> void:
	if reading:
		close_conversation()
		return
	var at_notice := near_notice()
	if not at_notice and not near_assistant():
		return
	detail_seen = detail_seen or at_notice
	reading = true
	dialogue = panel(Rect2(252, 471, 775, 184), "17282df9", "8caaa7b9")
	dialogue.mouse_filter = Control.MOUSE_FILTER_STOP
	var inset := 25
	if at_notice and ResourceLoader.exists(PORTRAIT):
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.texture = load(PORTRAIT)
		dialogue.add_child(portrait)
		portrait.position = Vector2(15, 17)
		portrait.size = Vector2(144, 144)
		inset = 179
	var dialogue_id := "city_street_notice" if at_notice else "city_street_assistant"
	var entry := story.get_dialogue_by_id(dialogue_id)
	var line_data: Dictionary = entry.get("lines", [{}])[0] if not entry.is_empty() else {}
	var speaker := str(line_data.get("speaker", "久世律" if at_notice else "相原 · 实验助手"))
	var remark := str(line_data.get("text", ""))
	caption(speaker, Rect2(inset, 22, 240, 28), 20, Color("b2e1cc"), dialogue)
	var line := caption(remark, Rect2(inset, 58, 551, 77), 20, TINT, dialogue)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_button = control("继续　" + _interact_prompt_key(), Rect2(627, 124, 124, 40), close_conversation, dialogue, true)
	dialogue_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(rebind_panel):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed and not reading and not is_instance_valid(menu_layer) else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not reading and not is_instance_valid(menu_layer):
		yaw -= event.relative.x * 0.004
		pitch = clampf(pitch - event.relative.y * 0.003, -0.64, 0.32)

	if event.is_action_pressed("toggle_fullscreen"):
		GameSession.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(menu_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close_district_menu()
			get_viewport().set_input_as_handled()
		return
	if reading:
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			close_conversation()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("interact") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A and (near_notice() or near_assistant())):
		interact()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("open_model_viewer"):
		open_character_viewer()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			open_district_menu()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		enter_story()
		get_viewport().set_input_as_handled()

func near_notice() -> bool:
	return puppet.position.distance_squared_to(NOTICE_POINT) < 8.0

func near_assistant() -> bool:
	return puppet.position.distance_squared_to(ASSISTANT_POINT) < 4.4

func blocked(point: Vector3) -> bool:
	if point.z > 14.3 or point.z < -43.0 or point.x < -11.35 or point.x > 10.0:
		return true
	if Rect2(-7.84, -20.2, 2.9, 9.1).has_point(Vector2(point.x, point.z)):
		return true
	for xz in [Vector2(2.65, 8.5), Vector2(3.1, -9.5), Vector2(2.75, -25.4), Vector2(-10.3, 1.4), Vector2(-10.5, -21.0), Vector2(4.0, -16.75), Vector2(NOTICE_POINT.x, NOTICE_POINT.z)]:
		if Vector2(point.x, point.z).distance_squared_to(xz) < 0.58:
			return true
	return false

func _process(delta: float) -> void:
	elapsed += delta
	var move_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var input := Vector3(move_vec.x, 0, move_vec.y).rotated(Vector3.UP, yaw)
	if reading or is_instance_valid(menu_layer):
		input = Vector3.ZERO
	var cam_vec := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if not reading and not is_instance_valid(menu_layer) and cam_vec.length_squared() > 0.0:
		yaw -= cam_vec.x * 2.2 * delta
		pitch = clampf(pitch - cam_vec.y * 1.4 * delta, -0.64, 0.32)
	var speed := 6.3 if Input.is_action_pressed("dash") else 3.78
	if motion != Vector3.ZERO:
		input = motion
		speed = 4.05
	var at := puppet.position
	var target := at + input * speed * minf(delta, 0.035)
	if not blocked(Vector3(target.x, 0, at.z)):
		at.x = target.x
	if not blocked(Vector3(at.x, 0, target.z)):
		at.z = target.z
	var moving := at.distance_squared_to(puppet.position) > 0.000002 and input.length_squared() > 0.001
	if input.length_squared() > 0.001:
		facing = atan2(input.x, input.z)
	puppet.rotation.y = lerp_angle(puppet.rotation.y, facing, 1.0 - exp(-delta * 11.0))
	puppet.play_motion(("Run" if speed >= 6.0 else "Walk") if moving else "Idle")
	puppet.position = at
	puppet.position.y = -0.197 if at.x < 1.0 and at.x > -8.8 else 0.0
	pivot.position = pivot.position.lerp(puppet.position + Vector3(0, 1.07, 0), 1.0 - exp(-delta * 7.0))
	pivot.rotation.y = yaw
	camera.rotation.x = pitch
	elevated_train.position.x = fposmod(elapsed * 5.3 + 12.0, 63.0) - 24.0
	street_bus.position.z = fposmod(-elapsed * 3.1 + 27.0, 75.0) - 37.0
	preview.visible = (near_notice() or near_assistant()) and not reading and not is_instance_valid(menu_layer)
	if preview.visible:
		action.text = "%s　%s" % [_interact_prompt_key(), "查看大霸星祭通告" if near_notice() else "和相原聊聊"]
	if detail_seen:
		detail.text = "已阅 · 二日站试跑通告"

func grab(tag: String) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(capture_dir.path_join(tag + ".png"))

func benchmark() -> void:
	var synchronize := "--synced" in OS.get_cmdline_user_args()
	if not synchronize:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(2.5).timeout
	await grab("district-entry")
	if not capture_dir.is_empty():
		puppet.position = NOTICE_POINT + Vector3(0.92, 0, 0.97)
		pivot.position = puppet.position + Vector3(0, 1.07, 0)
		puppet.reset_physics_interpolation()
		pivot.reset_physics_interpolation()
		interact()
		await grab("district-dialogue")
		close_conversation()
		puppet.position = ENTRY_POINT
		pivot.position = puppet.position + Vector3(0, 1.07, 0)
		puppet.reset_physics_interpolation()
		pivot.reset_physics_interpolation()
	await RenderingServer.frame_post_draw
	var resolution := get_viewport().get_texture().get_image().get_size()
	await get_tree().create_timer(0.4).timeout
	motion = Vector3.FORWARD
	# Pass to the right of the notice board during the measured walk.
	puppet.position.x = 5.58
	puppet.reset_physics_interpolation()
	var frames: Array[float] = []
	var last := Time.get_ticks_usec()
	var start := last
	while last - start < 7000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
	motion = Vector3.ZERO
	await grab("district-station")
	frames.sort()
	var result := {"gpu": RenderingServer.get_video_adapter_name(), "width": resolution.x, "height": resolution.y, "fps": snappedf(frames.size() * 1000000.0 / (last - start), 0.01), "p95_ms": frames[ceili(frames.size() * 0.95) - 1], "p99_ms": frames[ceili(frames.size() * 0.99) - 1]}
	print("DISTRICT_BENCHMARK " + JSON.stringify(result))
	get_tree().quit()
