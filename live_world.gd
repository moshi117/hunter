extends Node3D

const FloorShader = preload("res://surface.gdshader")
const ArtLib = preload("res://art_library.gd")
const KuseFigure = preload("res://kuse_character.gd")
const DialogueCamera = preload("res://dialogue_camera.gd")
const WindowSkyShader = preload("res://room_window_sky.gdshader")
const CurtainShader = preload("res://room_curtain.gdshader")
const W := 920.0
const H := 515.0
const PPU := 45.0
const TILT := 0.839
const CREAM := "d9c8a6"
const DEEP := "142b36"
const TEAL := "397e80"
const AMBER := "ffc781"

var lesson_answer := 0
var font: Font
var paper_lesson := false
var bridge_closed := false
var scene := "city"
var time_slot := "afternoon"
var building: Node3D
var light_rig: Node3D
var camera: Camera3D
var environment: Environment
var city_env := {}
var materials := {}
var primitives := {}
var cache := {}
var lever: Node3D
var bridge: Node3D
var paper_paper: Node3D
var agent_models: Array[Node3D] = []
var hero_model: Node3D
var drawing_agents := true
var dialogue_camera_active := false
var dialogue_focus_2d := Vector2(460.0, 340.0)
var dialogue_camera_weight := 0.0
var camera_aim := Vector3.ZERO
var dialogue_lens: CameraAttributesPractical
var window_sky: ShaderMaterial
var sky_weights := Vector3.RIGHT
var sky_target := Vector3.RIGHT
var base_cam_pos := Vector3(0.0, 19.0, 12.32)
var base_cam_size := H / PPU

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	light_rig = Node3D.new()
	add_child(light_rig)
	var world_environment := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.57
	environment.glow_bloom = 0.07
	environment.glow_hdr_threshold = 0.95
	world_environment.environment = environment
	add_child(world_environment)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = base_cam_size
	camera.position = base_cam_pos
	camera.near = 0.05
	camera.far = 57.0
	add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	dialogue_lens = DialogueCamera.attach(camera, 5.0)

func set_dialogue_focus(active: bool, focus_2d: Vector2 = Vector2(460.0, 340.0)) -> void:
	dialogue_camera_active = active
	dialogue_focus_2d = focus_2d

func _process(delta: float) -> void:
	var blend := 1.0 - exp(-delta * 8.5)
	var target_weight := 1.0 if dialogue_camera_active else 0.0
	dialogue_camera_weight = lerpf(dialogue_camera_weight, target_weight, blend)
	if absf(dialogue_camera_weight - target_weight) < 0.005:
		dialogue_camera_weight = target_weight
	var target_size := base_cam_size
	var target_look := Vector3.ZERO
	var target_pos := base_cam_pos
	if dialogue_camera_active:
		var focus_3d := ground(dialogue_focus_2d, 1.15)
		focus_3d.x = clampf(focus_3d.x, -4.9, 4.9)
		focus_3d.z = clampf(focus_3d.z, -2.5, 4.5)
		if scene in ["school", "cafe"]:
			target_size = 5.8
			target_look = focus_3d + Vector3.UP * 0.67
			target_pos = target_look + Vector3(1.1 if scene == "cafe" else -0.8, 1.8, 8.7)
		else:
			target_size = 7.1
			target_look = focus_3d + Vector3.UP * 0.29
			target_pos = target_look + Vector3(0.0, 4.1, 9.5)
	camera.size = lerpf(camera.size, target_size, blend)
	camera.position = camera.position.lerp(target_pos, blend)
	camera_aim = camera_aim.lerp(target_look, blend)
	camera.look_at(camera_aim)
	DialogueCamera.update(dialogue_lens, camera, camera_aim, dialogue_camera_weight, 1.15)
	if scene in ["school", "cafe"] and window_sky != null and sky_weights != sky_target:
		sky_weights = sky_weights.move_toward(sky_target, delta * 1.15)
		window_sky.set_shader_parameter("sky_weights", sky_weights)

func show_scene(next: String) -> void:
	scene = next
	var key := "school_paper" if next == "school" and paper_lesson else next
	for cached in cache.values():
		cached.hide()
	if not cache.has(key):
		building = Node3D.new()
		building.name = key.capitalize()
		add_child(building)
		cache[key] = building
		draw_scene(next)
	else:
		building = cache[key]
		building.show()
	setup_lighting(next)
	clear_people()
	queue_redraw()

func set_time_slot(slot: String) -> void:
	if slot in ["afternoon", "evening", "night"] and time_slot != slot:
		time_slot = slot
		sky_target = Vector3(0, 1, 0) if slot == "evening" else (Vector3(0, 0, 1) if slot == "night" else Vector3.RIGHT)
		if is_instance_valid(light_rig):
			setup_lighting(scene)

func setup_lighting(next: String) -> void:
	for light in light_rig.get_children():
		light.free()
	var time_driven := next in ["city", "depot", "school", "cafe"]
	var night := next in ["warehouse", "market"] or (time_slot == "night" and time_driven)
	var dusk := time_slot == "evening" and time_driven
	var indoor := next in ["school", "cafe", "railcar", "depot"]
	environment.background_color = Color("233044") if night else (Color("7f645c") if dusk else Color("938681"))
	environment.ambient_light_color = Color("7098ba") if night else (Color("b8aabc") if dusk else Color("a5b5c5"))
	environment.ambient_light_energy = 0.47 if night else (0.58 if dusk else 0.66)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -32 if indoor else 36, 0)
	sun.light_color = Color("9ebcfa") if night else (Color("ffcba7") if dusk else Color("fff0df" if indoor else "ffd8ac"))
	sun.light_energy = 1.05 if night else (1.13 if indoor else (1.35 if dusk else 1.52))
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 31.0
	sun.shadow_bias = 0.065
	sun.shadow_normal_bias = 0.58
	light_rig.add_child(sun)
	if next == "warehouse":
		point_light(271, 299, 2.2, "ffa453", 2.8, 5.0)
		point_light(675, 330, 2.5, "ffc783", 2.8, 5.1)
		point_light(524, 240, 1.6, "43b5cf", 2.1, 4.4)
	elif next == "market":
		point_light(226, 321, 1.5, "ff845e", 2.7, 5.5)
		point_light(650, 302, 2.0, "5adbc8", 2.5, 5.1)
	elif next in ["school", "cafe"]:
		point_light(462, 274, 3.6, "ffe4ab" if next == "cafe" else "fff1cc", 1.15, 7.1)
	elif next == "depot":
		point_light(277, 316, 3.1, "8ddadb", 1.8, 6.1)

func point_light(x: float, y: float, height: float, tint: String, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = ground(Vector2(x, y), height)
	lamp.light_color = Color(tint)
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.3
	light_rig.add_child(lamp)

func ground(p: Vector2, height: float = 0.0) -> Vector3:
	return Vector3((p.x - W / 2.0) / PPU, height, (p.y - H / 2.0) / (PPU * TILT))

func shade(id: String, rough: float = 0.7, metal: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s" % [id, rough, metal, emission]
	if materials.has(key):
		return materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(id)
	mat.roughness = rough
	mat.metallic = metal
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(id)
		mat.emission_energy_multiplier = emission
	materials[key] = mat
	return mat

func tiled(base: String, joints: String, tile_size: Vector2, roughness: float = 0.71) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FloorShader
	mat.set_shader_parameter("base_tint", Color(base))
	mat.set_shader_parameter("joint_tint", Color(joints))
	mat.set_shader_parameter("tile_size", tile_size)
	mat.set_shader_parameter("surface_roughness", roughness)
	return mat

func unit_mesh(form: String) -> PrimitiveMesh:
	if primitives.has(form):
		return primitives[form]
	var created: PrimitiveMesh
	match form:
		"sphere":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 14
			s.rings = 7
			created = s
		"cylinder", "cone":
			var c := CylinderMesh.new()
			c.top_radius = 0.0 if form == "cone" else 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 14
			c.rings = 1
			created = c
		_:
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			created = b
	primitives[form] = created
	return created

func piece(parent: Node3D, at: Vector3, size: Vector3, mat: Material, form: String = "box", casts_shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = unit_mesh(form)
	node.material_override = mat
	node.position = at
	node.scale = size
	if not casts_shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func solid(x: float, y: float, w: float, d: float, h: float, mat: Material, base: float = 0.0, parent: Node3D = null, shadow: bool = true) -> MeshInstance3D:
	return piece(building if parent == null else parent, ground(Vector2(x + w / 2, y + d / 2), base + h / 2), Vector3(w / PPU, h, d / (PPU * TILT)), mat, "box", shadow)

func slab(x: float, y: float, w: float, d: float, mat: Material, level: float = 0.0) -> void:
	solid(x, y, w, d, 0.035, mat, level - 0.035, null, false)

func signpost(title: String, x: float, y: float, height: float, pixels: int = 48, tint: String = "e5ead3") -> void:
	var text := Label3D.new()
	text.font = font
	text.text = title
	text.font_size = pixels
	text.pixel_size = 0.009
	text.outline_size = 0
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	text.modulate = Color(tint)
	text.position = ground(Vector2(x, y), height)
	text.no_depth_test = false
	building.add_child(text)

func draw_scene(key: String) -> void:
	match key:
		"city": city(false)
		"market": city(true)
		"school": school(false)
		"cafe": school(true)
		"depot": depot(false)
		"warehouse": depot(true)
		"railcar": train_car()

func city(market: bool) -> void:
	var stone := shade("cfbba8")
	var base := shade("4c5d5b")
	var glass := shade("416477", 0.26, 0.25)
	var steel := shade("354852", 0.58, 0.62)
	var glass_lit := shade("c78e5c", 0.42, 0.15, 0.45 if market else 0.1)
	var edge := shade("d9cb9e")
	slab(-30, -230, 980, 671, ArtLib.make_tiled_material("street_pavement_clean.png", Color("a8b2b6") if market else Color("e0dcd4"), Vector3.ONE * 0.48, 0.78))
	slab(-30, 441, 980, 82, tiled("3f4b51", "393e45", Vector2(3.0, 1.05)), -0.03)
	solid(-25, 435, 970, 8, 0.12, edge)
	for x in range(513, 890, 29):
		slab(x, 449, 13, 72, shade("cfbfb2"), 0.008)
	for i in range(13):
		var x := float(i * 78 - 25)
		var h := float((i * 37) % 260) / 49.0 + 1.8
		var z := -15.0 + (i % 4) * 23.0
		solid(x, z, 65, 48, h, shade(["475d69", "536975", "777e82", "5d6578"][i % 4]))
		for floor_i in range(1, int(h * 1.55)):
			solid(x + 7, z + 48, 47, 0.8, 0.083, shade("ccbc9e", 0.45, 0.0, 0.35 if market else 0.0), floor_i * 0.56, null, false)
	building_front(39, 122, 217, 109, 3.75, "77584f" if market else "887978", "974633", glass_lit, steel)
	building_front(313, 111, 299, 106, 4.3, "566770" if market else "a4ad98", "42736e", glass, steel)
	building_front(665, 145, 201, 105, 3.15, "52696f", "146d73", glass, steel)
	for x in [84, 126, 180, 228]:
		var lintel := solid(x, 227, 27, 35, 0.065, shade("d9b097") if x % 2 == 0 else shade("95614b"), 2.28)
		lintel.rotation.x = 0.12
	if market:
		panel_sign("季节限定", 133, 236, 2.67, "ff8559", 26)
		panel_sign("十五学区  /  商业街", 476, 221, 2.52, "65bfc9", 31)
	else:
		panel_sign("JULIAN", 152, 234, 2.67, "f0c795", 32)
		panel_sign("学舍之园", 459, 222, 2.55, "b2d8b7", 34)
	panel_sign("M  商业街站" if market else "M  二日站", 773, 255, 2.43, "8dedde", 33)
	for x in [265, 637, 885]:
		planter(float(x), 269, not market)
	for x in [278, 607, 866]:
		pole(float(x), 349, 2.38, "ffca82", false)
	for x in [81, 195, 349, 548, 788]:
		solid(float(x), 265, 4.4, 4.0, 0.55, steel)
		solid(float(x) - 0.8, 264, 6, 6, 0.05, edge, 0.5, null, false)
	for x in [57, 876]:
		solid(float(x), 365, 38, 11, 0.14, shade("9a7050"), 0.43)
		solid(float(x) + 3, 368, 3, 5, 0.43, base)
		solid(float(x) + 32, 368, 3, 5, 0.43, base)
	solid(700, 231, 114, 61, 0.12, stone)
	for step in range(5):
		solid(705, 240 + step * 7, 104, 9, 0.055, base, 0.08 + (4 - step) * 0.08)
	for x in [701, 812]:
		solid(x, 238, 2.4, 51, 0.05, steel, 0.77)

func building_front(x: float, y: float, w: float, d: float, h: float, base: String, trim: String, window_mat: Material, hardware: Material) -> void:
	var wall := shade(base)
	var accent := shade(trim)
	solid(x, y, w, d, h, wall)
	solid(x - 5, y - 5, w + 10, d + 10, 0.14, accent, h)
	solid(x + 5, y + 5, w - 10, d - 10, 0.07, shade("536569"), h + 0.12)
	solid(x + 16, y + 20, 46, 27, 0.26, shade("6e7779"), h + 0.18)
	solid(x + 20, y + 26, 35, 16, 0.04, hardware, h + 0.44)
	for i in range(4):
		solid(x + 23 + i * 8, y + 27, 1.0, 14, 0.04, wall, h + 0.47, null, false)
	for side in [x + 6, x + w - 15]:
		solid(side, y + d - 1, 9, 6, h * 0.94, accent)
	for i in range(4):
		var span := (w - 26) / 4.0
		var left := x + 13 + i * span
		window(left, y + d + 1.0, span - 9.0, 0.64, 1.38, window_mat, hardware)
		window(left + 2, y + d + 1.0, span - 11.0, h - 1.02, 0.2, window_mat, hardware)
	solid(x + 4, y + d - 2, w - 8, 12, 0.10, accent, 2.16)
	solid(x + 7, y + d - 1, w - 14, 6, 0.13, shade("cbc1a0"), 0.02)

func window(x: float, y: float, w: float, bottom: float, tall: float, glass: Material, frame: Material) -> void:
	solid(x - 2, y, w + 4, 2.3, tall + 0.12, frame, bottom - 0.04)
	solid(x, y + 1.1, w, 1.9, tall, glass, bottom)
	solid(x + w * 0.49, y + 2.8, 1.4, 1.2, tall, frame, bottom, null, false)
	solid(x, y + 2.8, w, 1.2, 0.03, frame, bottom + tall * 0.52, null, false)

func panel_sign(title: String, x: float, y: float, h: float, tint: String, size: int) -> void:
	solid(x - 57, y - 3.5, 114, 7.0, 0.47, shade("26353b"), h - 0.22)
	solid(x - 54, y + 3.6, 108, 1.7, 0.059, shade(tint, 0.48, 0.0, 0.83), h - 0.184, null, false)
	signpost(title, x, y + 5, h + 0.006, size, tint)

func planter(x: float, y: float, leafy: bool = true) -> void:
	solid(x - 21, y - 16, 42, 32, 0.23, shade("81938c"))
	solid(x - 18, y - 13, 36, 26, 0.06, shade("544c39"), 0.22)
	piece(building, ground(Vector2(x, y), 0.75), Vector3(0.14, 1.1, 0.14), shade("765b48"), "cylinder")
	for i in range(5):
		var delta := Vector2(cos(i * 1.74) * 13.5, sin(i * 1.74) * 11.7)
		var tint: String = ["537869", "67816c", "83916d", "42736a", "667b5d"][i] if leafy else ["7f795f", "6b8468", "826a55", "607e73", "645b57"][i]
		piece(building, ground(Vector2(x, y) + delta, 1.14 + 0.17 * (i % 3)), Vector3(0.68, 0.82, 0.69), shade(tint), "sphere")

func pole(x: float, y: float, tall: float, tint: String, lantern: bool) -> void:
	var metal := shade("4c5a5a", 0.47, 0.65)
	piece(building, ground(Vector2(x, y), tall / 2.0), Vector3(0.065, tall, 0.065), metal, "cylinder")
	solid(x - 4, y - 3, 8, 6, 0.08, metal)
	solid(x - 3, y - 2, 16.5, 4, 0.10, metal, tall - 0.05)
	solid(x + 5, y - 2, 8.5, 4, 0.065, shade(tint, 0.5, 0.0, 1.65 if lantern else 0.75), tall - 0.085, null, false)

func school(cafe: bool) -> void:
	var back := shade("d2c8ae")
	var trim := shade("647d71")
	var frame := shade("526e6d", 0.49, 0.28)
	slab(-15, 6, 950, 522, ArtLib.make_tiled_material("school_lab_surface.png", Color("e4d4be") if cafe else Color("f0e8da"), Vector3.ONE * 0.56, 0.72))
	solid(13, 93, 893, 11, 1.10, back)
	solid(13, 93, 893, 11, 0.71, back, 3.29)
	solid(18, 105, 885, 3, 0.12, trim, 0.16)
	solid(15, 105, 10, 238, 2.75, back)
	solid(897, 105, 10, 225, 2.75, back)
	var openings: Array[Vector2] = [Vector2(47, 92), Vector2(163, 92)]
	if cafe:
		openings.append_array([Vector2(328, 137), Vector2(474, 137)])
	openings.append_array([Vector2(685, 92), Vector2(802, 92)])
	var wall_start := 13.0
	for opening in openings:
		solid(wall_start, 93, opening.x - wall_start, 11, 2.19, back, 1.10)
		room_window(opening.x, opening.y, frame, not cafe)
		wall_start = opening.x + opening.y
	solid(wall_start, 93, 906.0 - wall_start, 11, 2.19, back, 1.10)
	build_window_sky()
	for x in [278, 495, 601]:
		solid(x, 146, 77, 6, 0.11, trim, 3.13)
		solid(x + 6, 149, 65, 2.4, 0.065, shade("f0cf9b" if cafe else "f5e4b9", 0.55, 0.0, 1.20), 3.07, null, false)
	if cafe:
		for x in [153, 421, 652]:
			booth(x, 234)
			booth(x, 353)
		panel_sign("JULIAN", 461, 111, 3.64, "e9c998", 30)
		solid(744, 163, 99, 43, 1.20, shade("827260"))
		solid(738, 158, 112, 52, 0.09, shade("ba976f"), 1.21)
		return
	solid(274, 109, 371, 4, 1.72, shade("928467"), 1.43)
	solid(284, 112, 350, 5, 1.52, shade("234741"), 1.54)
	solid(286, 118, 345, 7, 0.055, shade("9ba495"), 1.52)
	solid(286, 124, 345, 1.0, 0.041, shade("738478"), 1.57, null, false)
	for index in range(4):
		var chalk := solid(408 + index * 9, 120 + index % 2, 6, 0.9, 0.021, shade(["f9f3df", "efbeaf", "f4e2a0", "c1e3e0"][index]), 1.575, null, false)
		chalk.rotation.y = (index - 1.5) * 0.17
	solid(452, 119, 9, 3.6, 0.055, shade("bd936e"), 1.575, null, false)
	signpost("纸桥与测量" if paper_lesson else "基础理科  /  杠杆平衡", 459, 126, 2.52, 34, "dae7cd")
	for x in [104, 216, 602, 751]:
		for y in [234, 342]:
			table(x, y, 77, 46)
			chair(x + 25, y + 53, "557574")
			var book := solid(x + 14, y + 12, 20, 14, 0.045, shade("bdbea5" if x % 3 == 0 else "8bb1a6"), 0.83, null, false)
			book.rotation.y = 0.13
	solid(22, 381, 13, 89, 0.1, trim)
	for x in [45, 814]:
		solid(x, 160, 51, 42, 0.91, shade("899a8b"))
		solid(x - 2, 155, 55, 50, 0.055, shade("cbbd9b"), 0.92)
		solid(x + 9, 202, 34, 1.4, 0.025, frame, 0.52)
	table(352, 218, 232, 53)
	if paper_lesson:
		for x in [371, 478]:
			solid(x, 239, 8, 17, 0.12, frame, 0.84)
			solid(x + 59, 239, 8, 17, 0.12, frame, 0.84)
			solid(x - 4, 237, 73, 19, 0.06, shade("ece4bb"), 0.97)
			solid(x + 24, 242, 22, 10, 0.08, shade("c18b57"), 1.023)
	else:
		piece(building, ground(Vector2(467, 244), 0.99), Vector3(0.51, 0.33, 0.42), shade("567d7e"), "cone")
		lever = Node3D.new()
		lever.position = ground(Vector2(469, 244), 1.17)
		building.add_child(lever)
		piece(lever, Vector3.ZERO, Vector3(3.5, 0.042, 0.21), shade("63554b"))
		for row in range(3):
			piece(lever, Vector3(-1.51, 0.064 + row * 0.083, 0), Vector3(0.28, 0.083, 0.22), shade("8da7a6", 0.44, 0.70))
		for row in range(2):
			piece(lever, Vector3(1.53, 0.064 + row * 0.083, 0), Vector3(0.28, 0.083, 0.22), shade("bf8553", 0.45, 0.51))

func room_window(x: float, width: float, frame: Material, curtains: bool) -> void:
	solid(x - 2, 94, width + 4, 14, 0.075, frame, 3.25)
	solid(x - 4, 94, width + 8, 15, 0.085, shade("eadfc8"), 1.08)
	for edge in [x, x + width * 0.5, x + width - 1.8]:
		solid(edge, 97, 1.85, 9, 2.15, frame, 1.15, null, false)
	solid(x, 98, width, 7, 0.042, frame, 2.25, null, false)
	if not curtains:
		return
	solid(x - 2, 112, width + 4, 1.6, 0.042, shade("9d9a86", 0.48, 0.30), 3.34, null, false)
	if not primitives.has("curtain"):
		var cloth := QuadMesh.new()
		cloth.size = Vector2(0.61, 1.94)
		cloth.subdivide_width = 24
		cloth.subdivide_depth = 10
		cloth.custom_aabb = AABB(Vector3(-0.46, -1.05, -0.16), Vector3(0.92, 2.10, 0.36))
		primitives["curtain"] = cloth
		var cloth_material := ShaderMaterial.new()
		cloth_material.shader = CurtainShader
		materials["curtain"] = cloth_material
	for offset in [12.0, width - 12.0]:
		var drape := MeshInstance3D.new()
		drape.mesh = primitives["curtain"]
		drape.material_override = materials["curtain"]
		drape.set_instance_shader_parameter("breeze_phase", (x + offset) * 0.034)
		drape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drape.position = ground(Vector2(x + offset, 113), 2.36)
		building.add_child(drape)

func build_window_sky() -> void:
	if window_sky == null:
		window_sky = ShaderMaterial.new()
		window_sky.shader = WindowSkyShader
		for slot in ["day", "evening", "night"]:
			window_sky.set_shader_parameter(slot + "_sky", ArtLib.load_tex(ArtLib.TEX_DIR + "anime_sky_%s.png" % slot))
		window_sky.set_shader_parameter("sky_weights", sky_weights)
	var quad := QuadMesh.new()
	quad.size = Vector2(36, 13)
	var sky_view := MeshInstance3D.new()
	sky_view.mesh = quad
	sky_view.material_override = window_sky
	sky_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky_view.position = Vector3(0, 1.15, -7.05)
	building.add_child(sky_view)

func table(x: float, y: float, w: float, d: float) -> void:
	var metal := shade("59716f", 0.54, 0.3)
	for p in [Vector2(x + 5, y + 7), Vector2(x + w - 9, y + 7), Vector2(x + 5, y + d - 8), Vector2(x + w - 9, y + d - 8)]:
		solid(p.x, p.y, 3.1, 3.2, 0.78, metal)
	solid(x, y, w, d, 0.085, shade("b58c67", 0.56), 0.75)
	solid(x + 2, y + d + 1, w - 4, 2.3, 0.04, shade("dfb891"), 0.77, null, false)

func chair(x: float, y: float, seat: String) -> void:
	var frame := shade("556461", 0.61, 0.27)
	for p in [Vector2(x, y), Vector2(x + 24, y), Vector2(x, y + 16), Vector2(x + 24, y + 16)]:
		solid(p.x, p.y, 2.2, 2.8, 0.43, frame)
	solid(x - 1, y - 1, 28, 21, 0.10, shade(seat), 0.4)
	solid(x - 1, y + 19, 28, 2.4, 0.31, shade(seat), 0.49)

func booth(x: float, y: float) -> void:
	var cloth := shade("567b73", 0.80)
	var back := shade("385e5e", 0.78)
	for offset in [-41, 82]:
		solid(x + offset, y + 9, 29, 51, 0.45, cloth)
		solid(x + offset, y + 11, 7, 47, 0.41, back, 0.42)
	table(x, y, 70, 64)
	piece(building, ground(Vector2(x + 24, y + 32), 0.86), Vector3(0.155, 0.15, 0.155), shade("efcb99"), "cylinder")
	piece(building, ground(Vector2(x + 43, y + 28), 0.87), Vector3(0.17, 0.17, 0.17), shade("b96d61"), "cylinder")
	var lamp_pos := ground(Vector2(x + 54, y + 11), 0.85)
	var brass := shade("ba9565", 0.42, 0.44)
	piece(building, lamp_pos + Vector3.UP * 0.018, Vector3(0.20, 0.035, 0.20), brass, "cylinder", false)
	piece(building, lamp_pos + Vector3.UP * 0.17, Vector3(0.026, 0.31, 0.026), brass, "cylinder", false)
	piece(building, lamp_pos + Vector3.UP * 0.31, Vector3(0.30, 0.18, 0.30), shade("ffdcb1", 0.66, 0.0, 0.55), "cone", false)
	var lamp := OmniLight3D.new()
	lamp.position = lamp_pos + Vector3.UP * 0.27
	lamp.light_color = Color("ffd5a2")
	lamp.light_energy = 0.72
	lamp.omni_range = 1.58
	building.add_child(lamp)

func depot(night: bool) -> void:
	var concrete := ArtLib.make_tiled_material("warehouse_floor_concrete.png", Color("aeb8be"), Vector3.ONE * 0.44, 0.78)
	var dark_floor := tiled("2e424c", "273643", Vector2(0.82, 1.2), 0.87)
	var steel := shade("607778", 0.55, 0.45)
	var dark := shade("344f59", 0.55, 0.51)
	var light := shade("dfb17b", 0.67, 0.0, 0.95)
	if night:
		slab(-12, -20, 949, 174, dark_floor, -0.04)
		solid(-15, 157, 431, 371, 0.42, concrete, -0.409)
		solid(584, 157, 360, 371, 0.42, concrete, -0.409)
		solid(414, 155, 170, 370, 0.025, dark_floor, -0.84, null, false)
		for x in [403, 585]:
			solid(float(x), 155, 10, 359, 0.068, light, 0.014, null, false)
			for y in range(169, 507, 28):
				var stripes := solid(float(x), y, 10, 10, 0.044, dark, 0.05, null, false)
				stripes.rotation.y = 0.40
		for x in [441, 555]:
			solid(float(x), 158, 7, 368, 0.055, steel, -0.76, null, false)
		for y in range(183, 530, 28):
			solid(434, y, 128, 2.4, 0.045, dark, -0.8, null, false)
		bridge = Node3D.new()
		bridge.position = ground(Vector2(414, 337))
		building.add_child(bridge)
		piece(bridge, Vector3(1.65, 0.055, 0), Vector3(3.26, 0.11, 1.33), steel)
		for z in [-0.69, 0.69]:
			piece(bridge, Vector3(1.68, 0.14, z), Vector3(3.35, 0.06, 0.07), light)
		for i in range(8):
			piece(bridge, Vector3(0.27 + i * 0.4, 0.112, 0.0), Vector3(0.036, 0.014, 1.28), dark, "box", false)
		for unit in [[64, 288], [143, 226], [285, 279], [671, 297], [802, 240], [845, 297]]:
			cargo(unit[0], unit[1], 60, 37)
		for x in [38, 280, 659, 879]:
			pole(float(x), 270, 2.9, "ffbc70", true)
		panel_sign("装卸平台", 743, 207, 2.06, "ffc788", 29)
	else:
		slab(-12, -20, 949, 155, dark_floor, -0.015)
		slab(-10, 135, 933, 390, tiled("a9a69a", "78867e", Vector2(1.36, 0.59)))
		car_body(26, 102, 597, 55)
		solid(12, 182, 888, 65, 0.06, concrete)
		solid(14, 244, 890, 4, 0.03, light, 0.063, null, false)
		panel_sign("M  物流区站", 214, 262, 2.27, "bde9dc", 35)
		for x in [95, 330, 622, 860]:
			pole(float(x), 293, 2.70, "d3f4dc", false)
		for x in [144, 309, 467]:
			solid(float(x), 303, 43, 12, 0.14, dark, 0.42)
			solid(float(x) + 5, 305, 4, 6, 0.42, steel)
			solid(float(x) + 32, 305, 4, 6, 0.42, steel)
		building_front(713, 139, 170, 52, 2.57, "6c7777", "526565", shade("687d75"), dark)
		panel_sign("员工通道", 798, 196, 2.35, "f3cd92", 28)
		return
	building_front(18, 112, 369, 55, 2.7, "597075", "526267", shade("4e6270"), dark)
	building_front(613, 114, 293, 58, 2.8, "637575", "62736a", shade("435d63"), dark)
	for x in [16, 395, 595, 902]:
		solid(float(x), 210, 5, 157, 0.07, steel, 0.96)
		for y in range(213, 365, 37):
			solid(float(x), y, 4, 4, 0.97, dark)

func cargo(x: float, y: float, w: float, d: float) -> void:
	var wood := shade("9e7654", 0.85)
	var trim := shade("5b5141", 0.76)
	solid(x, y, w, d, 0.76, wood)
	for n in range(2):
		solid(x + 1, y + d, w - 2, 1.9, 0.076, trim, 0.06 + n * 0.58)
		solid(x + 5 + n * (w - 12), y + d + 2, 5.8, 1.9, 0.65, trim, 0.08)
	for n in range(5):
		solid(x + 2 + n * (w / 5), y + 2, 0.95, d - 3, 0.008, trim, 0.762, null, false)
	var label := solid(x + w / 3, y + d + 2.2, 14, 0.7, 0.11, shade("d9c9a3"), 0.46, null, false)
	label.rotation.y = 0.04

func car_body(x: float, y: float, w: float, d: float) -> void:
	var body := shade("a4b0ac", 0.44, 0.41)
	var frame := shade("355661", 0.47, 0.55)
	solid(x, y, w, d, 2.02, body)
	solid(x + 3, y + 3, w - 5, d - 6, 0.14, frame, 2.03)
	for i in range(7):
		window(x + 19 + i * (w - 27) / 7.0, y + d + 1, 61, 0.88, 0.64, shade("74adad", 0.28, 0.22, 0.14), frame)
	solid(x + 3, y + d + 2, w - 5, 2.0, 0.069, shade("da965c", 0.51, 0.3), 0.65)

func train_car() -> void:
	var metal := shade("9ea994", 0.65, 0.21)
	var glass := shade("2e5969", 0.31, 0.27, 0.29)
	var frame := shade("406371", 0.55, 0.48)
	slab(-23, 68, 969, 440, tiled("879fa0", "597679", Vector2(2.85, 0.9)))
	solid(0, 145, 920, 13, 3.6, metal)
	solid(0, 159, 920, 5, 0.11, frame, 0.21)
	for x in range(54, 853, 135):
		window(x, 161, 96, 0.98, 1.78, glass, frame)
		solid(x, 190, 105, 37, 0.42, shade("476f6d"))
		solid(x, 182, 102, 11, 0.61, shade("356064"), 0.38)
		piece(building, ground(Vector2(x + 14, 228), 1.37), Vector3(0.06, 2.75, 0.06), frame, "cylinder")
		solid(x, 142, 106, 12, 0.065, shade("f4ddae", 0.35, 0.0, 1.4), 3.51, null, false)

func clear_people() -> void:
	for agent in agent_models:
		agent.free()
	agent_models.clear()
	var dark := scene == "warehouse"
	if not is_instance_valid(hero_model):
		hero_model = KuseFigure.new()
		hero_model.dark_outfit = dark
		add_child(hero_model)
	elif hero_model.dark_outfit != dark:
		hero_model.dark_outfit = dark
		hero_model.style_meshes(hero_model)

func figure(coat: String, trousers: String, hair: String) -> Node3D:
	var person := Node3D.new()
	add_child(person)
	var cloth := shade(coat, 0.88)
	var dark := shade(trousers, 0.87)
	var skin := shade("d6a388", 0.64)
	var black := shade("25323b")
	var torso := piece(person, Vector3(0, 1.17, 0), Vector3(0.47, 0.60, 0.28), cloth, "sphere")
	torso.scale.z = 0.37
	piece(person, Vector3(0, 0.98, -0.003), Vector3(0.383, 0.247, 0.276), cloth)
	piece(person, Vector3(0, 1.59, 0), Vector3(0.274, 0.326, 0.265), skin, "sphere")
	piece(person, Vector3(0, 1.68, -0.028), Vector3(0.302, 0.205, 0.307), shade(hair, 0.85), "sphere")
	for x in [-0.094, 0.09]:
		piece(person, Vector3(x * 0.51, 1.597, 0.122), Vector3(0.025, 0.017, 0.025), black, "sphere", false)
		piece(person, Vector3(x, 1.627, 0.076), Vector3(0.122, 0.114, 0.125), shade(hair, 0.85), "sphere")
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var arm := Node3D.new()
		arm.position = Vector3(0.216 * side, 1.376, 0.0)
		person.add_child(arm)
		arm.rotation.z = 0.12 * side
		arm.name = "Arm%d" % i
		piece(arm, Vector3(0, -0.18, 0), Vector3(0.145, 0.42, 0.147), cloth, "sphere")
		piece(arm, Vector3(0, -0.37, 0.012), Vector3(0.121, 0.137, 0.116), skin, "sphere")
		var leg := Node3D.new()
		leg.position = Vector3(0.105 * side, 0.883, 0.0)
		person.add_child(leg)
		leg.name = "Leg%d" % i
		piece(leg, Vector3(0, -0.395, 0), Vector3(0.156, 0.80, 0.174), dark, "sphere")
		piece(leg, Vector3(0, -0.815, 0.048), Vector3(0.173, 0.130, 0.236), black, "sphere")
	return person

func update_people(p: Vector2, face: Vector2, moving: bool, lift: float, people: Array, enemies: Array) -> void:
	if not is_instance_valid(hero_model):
		return
	hero_model.position = ground(p, lift / 26.0)
	var toward_speaker := dialogue_focus_2d - p
	if dialogue_camera_active and toward_speaker.length_squared() > 100.0:
		face = toward_speaker
	hero_model.rotation.y = atan2(face.x, face.y)
	hero_model.play_motion("Walk" if moving else "Idle")
	var count := people.size() + enemies.size()
	while agent_models.size() < count:
		var i := agent_models.size()
		var tone: String = ["716a6c", "6b8278", "8b7370", "617c8b", "ddc0a2", "8b8065", "676d86"][i % 7]
		if scene == "warehouse":
			tone = "9c7056" if i < people.size() else "5e4545"
		agent_models.append(figure(tone, "384757", "4c3937" if i % 3 == 0 else "2b3940"))
	for i in range(count):
		var model := agent_models[i]
		if i < people.size():
			var person: Dictionary = people[i]
			pose(model, person["p"], Vector2.DOWN if i % 2 == 0 else Vector2(0.6, 0.7), 0.0, 0.0)
		else:
			var enemy: Dictionary = enemies[i - people.size()]
			pose(model, enemy["p"], Vector2.LEFT, 0.0, 0.0)
			if not enemy["active"]:
				model.rotation.z = 1.38

func pose(model: Node3D, p: Vector2, face: Vector2, gait: float, lift: float) -> void:
	model.position = ground(p, lift)
	model.rotation = Vector3(0, atan2(face.x, face.y), 0)
	for i in range(2):
		var sign_direction := 1.0 if i == 0 else -1.0
		model.get_node("Leg%d" % i).rotation.x = gait * sign_direction
		model.get_node("Arm%d" % i).rotation.x = -gait * sign_direction * 0.8

func queue_redraw() -> void:
	if scene == "school" and is_instance_valid(lever):
		lever.rotation.z = 0.0 if lesson_answer == 30 else -0.17
	if scene == "warehouse" and is_instance_valid(bridge):
		var goal := 0.24 if bridge_closed else 1.0
		if bridge_closed:
			create_tween().set_trans(Tween.TRANS_CUBIC).tween_property(bridge, "scale:x", goal, 0.43)
		else:
			bridge.scale.x = goal
