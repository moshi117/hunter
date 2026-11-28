extends Node3D

const SkyShader = preload("res://sky.gdshader")
const WindowShader = preload("res://window.gdshader")
const LeavesShader = preload("res://leaves.gdshader")
const PlayerScene = preload("res://act/player.tscn")
const PlayerScript = preload("res://act/fighter.gd")
const Opponent = preload("res://act/opponent.gd")
const LockOn = preload("res://act/lock_on_controller.gd")
const ChaseCamera = preload("res://act/chase_camera.gd")
const Sound = preload("res://act/sound.gd")
const Fx = preload("res://act/impact_fx.gd")
const DamageNumbersScript = preload("res://act/damage_numbers.gd")
const MoveBook = preload("res://act/moves.gd")
const StyleBook = preload("res://act/moves.gd")
const StoryRuntime = preload("res://story_runtime.gd")
const UI = preload("res://interface.gd")
const DisplaySettingsPanel = preload("res://display_settings_panel.gd")
const RebindPanel = preload("res://rebind_panel.gd")
const AiSettingsPanel = preload("res://world/ai_settings_panel.gd")
const CC0 = preload("res://world/cc0_materials.gd")
const ArtLib = preload("res://art_library.gd")
const DialogueCamera = preload("res://dialogue_camera.gd")
const DialogueStage = preload("res://dialogue_stage.gd")
const ScenicKit = preload("res://world/scenic_kit.gd")
const WorldRegistry = preload("res://world/world_registry.gd")
const D7RenderLook := preload("res://world/d7_render_look.gd")
const CafeEntryTrim := preload("res://art/city/cafe_entry_trim.glb")
const CafeStreetFacade := preload("res://art/city/cafe_street_facade.glb")
const FutsukaStationShelter := preload("res://art/city/futsuka_station_shelter.glb")
const FutsukaStationPylon := preload("res://art/city/futsuka_station_pylon.glb")
const D7StreetTree := preload("res://art/city/d7_street_tree.glb")
const D7StreetTreePit := preload("res://art/city/d7_street_tree_pit.glb")
const LEGACY_TREE_CROWN_GROUPS := 27
const LEGACY_TREE_LEAF_CARDS := 590
const OpenWorldHub = preload("res://world/open_world_hub.gd")
const CastAvatarLoader = preload("res://world/cast_avatar_loader.gd")
const City := preload("res://world/city_props.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const CITY_TEXTURE = "res://art/city-materials.png"
const PANORAMA = "res://art/street-sky.png"
const BOOKSHOP = "res://art/shop-interior.png"
const TINT = Color("dff5e7")
const ENTRY_POINT = Vector3(4.84, 0.0, 3.3)
const NOTICE_POINT = Vector3(4.55, 0.0, -2.5)
const ASSISTANT_POINT = Vector3(8.8, 0.0, -3.0)
const CAFE_PORTAL = Vector3(-10.1, 0.0, -2.85)
const CAFE_RETURN_POS = Vector3(-9.1, 0.04, -2.85)
const STATION_PORTAL = Vector3(5.6, 0.0, -17.5)

var art: Node3D
var puppet: CharacterBody3D
var pivot: Node3D
var camera: Camera3D
var font: SystemFont
var panels: Control
var district_hud: Control
var detail: Label
var action: Label
var footer_hint: Label
var footer_plate: Panel
var dialogue: Panel
var conversation_layer: Control
var dialogue_button: Button
var menu_layer: Control
var settings_sub_layer: Control
var settings_panel: Control
var rebind_panel: Control
var ai_settings_panel: Control
var preview: Panel
var stopping := false
var motion := Vector3.ZERO
var facing := PI
var yaw := 0.0
var pitch := 0.30
var elapsed := 0.0
var elevated_train: Node3D
var train_was_audible := false
var street_bus: Node3D
var reading := false
var dialogue_focus_point := Vector3.ZERO
var dialogue_cam_blend := 0.0
var dialogue_lens: CameraAttributesPractical
var detail_seen := false
var capture_dir := ""
var rng := RandomNumberGenerator.new()
var meshes := {}
var colors := {}
var atlas: Image
var story := StoryRuntime.new()

var lock_controller := LockOn.new()
var combat_opponents: Array[CharacterBody3D] = []
var opponents: Array[CharacterBody3D]:
	get:
		return combat_opponents
var locked: CharacterBody3D:
	get:
		return lock_controller.locked
var combat_active := false
var active_combat_zone := ""
var active_combat_title := "街头遭遇战"
var hub: Node
var world_env_node: WorldEnvironment
var sun_light: DirectionalLight3D
var damage_numbers: CanvasLayer
var colliders_root: Node3D
var perfect_dodge_active := false
var perfect_dodge_timer := 0.0
var sound: Node3D
var effects: Node3D
var terrain_trace := PhysicsRayQueryParameters3D.new()
var shake := 0.0
var hit_count := 0
var hit_clock := 0.0
var manual_camera := false
var override_control := false
var combat_hud: Control
var combat_objective_label: Label
var combat_target_label: Label
var combat_target_bar: ProgressBar
var combat_hp_bar: ProgressBar
var combat_hp_label: Label
var combat_style_label: Label
var combat_combo_label: Label
var combat_flash_label: Label
var combat_follow_label: Label
var combat_message_time := 0.0
var combat_shown_hp := -1
var combat_shown_style := -1
var combat_shown_count := -1
var combat_shown_target_id := 0

func _ready() -> void:
	GameSession.current_open_district = 7
	var args := OS.get_cmdline_user_args()
	if "--character-preview" in args:
		GameSession.open_model_viewer(scene_file_path)
		set_process(false)
		set_physics_process(false)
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
	terrain_trace.collision_mask = 1
	art = Node3D.new()
	art.name = "DistrictMeshes"
	add_child(art)
	make_light()
	build_street_collisions()
	build_street()
	make_player()
	make_interface()
	build_open_world_expansion()
	_apply_pending_spawn()
	City.flush(art)
	if "--smoke" in args:
		_run_open_world_smoke()
	elif "--district-benchmark" in args or not capture_dir.is_empty():
		benchmark()

func _run_open_world_smoke() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var fail := func(msg: String) -> void:
		printerr("SMOKE_FAILED: " + msg)
		get_tree().quit(1)
	if not is_instance_valid(puppet) or not is_instance_valid(camera) or not is_instance_valid(hub) or not is_instance_valid(hub.rpg):
		fail.call("district core nodes missing")
		return
	if hub.rpg.contacts.is_empty():
		fail.call("no RPG contacts spawned in District 7")
		return
	var cast_ids: Array[String] = CastAvatarLoader.list_available_cast_ids()
	if cast_ids.size() < 45:
		fail.call("expected >= 45 cast glbs, got %d" % cast_ids.size())
		return
	hub.open_map(puppet)
	await get_tree().process_frame
	if not hub.is_map_open():
		fail.call("hub map failed to open")
		return
	hub.close_map()
	await get_tree().process_frame
	if hub.is_map_open():
		fail.call("hub map failed to close")
		return
	open_district_menu()
	await get_tree().process_frame
	if not is_instance_valid(menu_layer):
		fail.call("district pause menu failed to open")
		return
	close_district_menu()
	var playable := WorldRegistry.get_playable_districts()
	if playable.size() < 5:
		fail.call("expected 5 playable open-world districts")
		return
	for d in playable:
		if not ResourceLoader.exists(str(d.get("scene", ""))):
			fail.call("missing playable district scene: " + str(d))
			return
	print("SMOKE_OK: 3D open-world district, cast avatars (%d), hub map, pause menu, and %d playable districts verified" % [cast_ids.size(), playable.size()])
	get_tree().quit(0)

func _apply_pending_spawn() -> void:
	if GameSession.pending_hospital_recovery:
		GameSession.pending_hospital_recovery = false
		var lost := GameSession.hospital_recovery_lost
		GameSession.hospital_recovery_lost = 0
		puppet.global_position = Vector3(104.0, 0.05, 38.0)
		puppet.reset_physics_interpolation()
		update_camera(0.0, true)
		if is_instance_valid(hub):
			hub.show_toast("遭遇突袭负伤，已送至第七学区医院门前 · 医疗费 ¥%d" % lost, 4.6)
	elif GameSession.pending_open_world_pos.is_finite():
		puppet.global_position = GameSession.pending_open_world_pos
		GameSession.pending_open_world_pos = Vector3.INF
		puppet.reset_physics_interpolation()
		update_camera(0.0, true)

func _exit_tree() -> void:
	if perfect_dodge_active:
		perfect_dodge_active = false
		Engine.time_scale = 1.0

func make_light() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = CC0.make_sky_material("day", 1.05)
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
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.11
	env.adjustment_contrast = 1.05
	WorldRegistry.apply_realtime_quality(env, "day")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.76
	var environment := WorldEnvironment.new()
	environment.environment = env
	add_child(environment)
	world_env_node = environment
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36, -133, 0)
	sun.light_color = Color("ffefd4")
	sun.light_energy = 1.82
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 88.0
	WorldRegistry.apply_sun_quality(sun)
	sun.shadow_normal_bias = 0.26
	sun.shadow_bias = 0.03
	sun.light_angular_distance = 0.75
	add_child(sun)
	sun_light = sun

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
	var stone := Surfaces.pbr("paver", Color("f4efe4"), 0.34)
	var asphalt := CC0.make_pbr_material("asphalt", Color("96a6b0"), Vector3.ONE * 0.28, 0.86)
	var ivory := CC0.make_pbr_material("plaster", Color("f5ede0"), Vector3.ONE * 0.28, 0.82)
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
			City.place(art, "signal", Vector3(x, 0, crossing + (1.76 if x < 0 else -1.76)), PI if x < 0 else 0.0)
			part(art, x, 0.017, crossing, 0.32, 0.028, 3.0, material("d2ae65"), false)
			for i in range(12):
				for line in range(2):
					piece(art, Vector3(x - 0.075 + line * 0.15, 0.042, crossing - 1.36 + i * 0.245), Vector3(0.065, 0.023, 0.069), material("c2a15d"), "sphere", false)
	var cafe_building: Node3D
	for side in [-1, 1]:
		for i in range(6):
			var length := 11.8 + (i % 2) * 2.2
			var point := Vector3(10.8 if side > 0 else -11.9, 0, 12.4 - i * 15.25)
			var variant := i % 3
			var shell: Material = [ivory, material("c3b6a6"), material("b1c9c8")][variant]
			var accent: Material = [glazed, material("9c6555"), material("477a88")][variant]
			var name: String = ["白栞书店", "理科器材", "駅前ベーカリー", "交番", "展覧室", "第七学区"][(i + (0 if side > 0 else 3)) % 6]
			if side < 0 and i == 1:
				name = "家庭餐厅"
			var building := node_at(art, point, -PI * 0.5 if side > 0 else PI * 0.5)
			if name == "家庭餐厅":
				cafe_building = building
			if side < 0 and i == 2:
				science_pavilion(building)
			else:
				make_block(building, length, 7.2 + i % 4 * 1.65, shell, accent, name, variant, (side > 0 and i < 2) or (side < 0 and i == 1))
	for i in range(7):
		var z := 12.1 - i * 12.2
		lamp(1.45, z, i % 2 == 0)
		if i % 2 == 0:
			lamp(-9.34, z - 3.8, false)
	var tree_positions: Array[Vector3] = [
		Vector3(2.65, 0, 8.5), Vector3(3.1, 0, -9.5), Vector3(2.75, 0, -25.4),
		Vector3(2.6, 0, -48.4), Vector3(-10.3, 0, 1.4), Vector3(-10.5, 0, -21.0),
		Vector3(-10.8, 0, -46.5),
	]
	for index in range(tree_positions.size()):
		var refined_tree := D7RenderLook.enabled() and (index == 1 or index == 2 or index == 4)
		tree(tree_positions[index], refined_tree, index == 4)
	draw_planter(Vector3(7.2, 0.0, 6.2), 2.55)
	draw_planter(Vector3(6.1, 0.0, -12.5), 2.6)
	draw_planter(Vector3(3.0, 0.0, -34.2), 2.3)
	draw_planter(Vector3(-10.3, 0.0, -8.6), 1.4)
	sign_station(Vector3(4.0, 0.0, -16.75))
	bench(Vector3(4.1, 0.0, -3.6), PI * 0.5)
	bench(Vector3(5.25, 0.0, -23.8), -PI * 0.5)
	City.place(art, "bike_rack", Vector3(7.9, 0.0, 6.2), PI * 0.5)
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
	_add_cafe_storefront(cafe_building)
	bus(Vector3(-6.4, 0.0, -15.7))
	add_elevated_train()

func _add_cafe_storefront(building: Node3D) -> void:
	var refined := D7RenderLook.enabled()
	var frame := material("523a2c", 0.52, 0.18)
	var warm_glow := material("ad8c68", 0.38, 0.0, 0.28) if refined else material("ffdfa8", 0.35, 0.0, 0.72)
	var board := material("274440", 0.65)
	var brass := material("d9b37c", 0.38, 0.35)
	if refined:
		# Blender 模型自带材质槽，在街景批处理后挂入，保留完整窗框与檐口。
		building.add_child(CafeStreetFacade.instantiate())
		# 与 build_cafe_street_facade.py 底层窗框对齐，窗景嵌在窗框内侧。
		var pane_centers: Array[float] = [-5.32, -2.70, 2.70, 5.32]
		var backdrop_panels: Array[int] = [2, 1, 0, 1]
		for index in range(pane_centers.size()):
			store_interior(building, Vector3(pane_centers[index], 1.46, 0.208), 2.25, backdrop_panels[index])
	# Recessed doorway & warm light portal flush against west storefront
	part(art, -11.45, 1.25, -2.85, 0.14, 2.45, 1.9, warm_glow, false)
	part(art, -11.40, 2.52, -2.85, 0.32, 0.16, 2.35, frame, false)
	for dz in [-1.05, 1.05]:
		part(art, -11.40, 1.25, -2.85 + dz, 0.24, 2.45, 0.14, frame, false)
	if refined:
		var trim := CafeEntryTrim.instantiate() as Node3D
		trim.position = Vector3(-11.50, 0.0, -2.85)
		trim.rotation.y = PI * 0.5
		art.add_child(trim)
		part(art, -11.365, 1.33, -2.85, 0.04, 1.94, 0.04, frame, false)
		part(art, -11.335, 1.14, -2.72, 0.08, 0.46, 0.045, brass, false)
		part(art, -11.335, 1.14, -2.98, 0.08, 0.46, 0.045, brass, false)
	else:
		# Compact sidewalk menu A-frame stand outside doorway
		part(art, -11.2, 0.52, -1.1, 0.34, 0.96, 0.54, frame, false)
		part(art, -11.02, 0.58, -1.1, 0.04, 0.66, 0.44, board, false)
		part(art, -11.02, 0.98, -1.1, 0.06, 0.06, 0.48, brass, false)
	if DisplayServer.get_name() != "headless":
		var entry_sign := Label3D.new()
		entry_sign.font = font
		entry_sign.text = "家庭餐厅" if refined else "家庭餐厅 · 入口"
		entry_sign.font_size = 64
		entry_sign.pixel_size = 0.0042
		entry_sign.outline_size = 6
		entry_sign.outline_modulate = Color("2b3c46c8")
		entry_sign.modulate = Color("ffe6b8")
		entry_sign.position = Vector3(-11.21, 2.935, -2.85) if refined else Vector3(-11.3, 2.75, -2.85)
		entry_sign.rotation.y = PI * 0.5
		art.add_child(entry_sign)

func make_block(unit: Node3D, width: float, height: float, shell: Material, accent: Material, name: String, variant: int, interiors: bool) -> void:
	var frame := material("486568", 0.46, 0.2)
	var glass := glazing("63878b")
	var inner := material("29373c")
	var ivory := material("ede0c8")
	part(unit, 0, height / 2.0, -3.6, width, height, 7.2, shell)
	part(unit, 0, height + 0.11, -3.6, width + 0.22, 0.23, 7.45, ivory)
	part(unit, -width * 0.31, height + 0.54, -2.77, 2.0, 0.72, 1.21, material("7c9296"))
	for vent in range(7):
		part(unit, -width * 0.31 - 0.75 + vent * 0.23, height + 0.53, -2.15, 0.075, 0.4, 0.06, frame, false)
	if name == "家庭餐厅" and D7RenderLook.enabled():
		return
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
		City.span(art, "shop_awning", art.to_local(unit.to_global(Vector3(0, 0.23, 0.29))), width - 0.58, unit.rotation.y)
	for x in [-width / 2.0 + 0.36, width / 2.0 - 0.36]:
		part(unit, x, height * 0.5, 0.17, 0.11, height - 0.26, 0.13, ivory, false)

func store_interior(unit: Node3D, at: Vector3, width: float, cafe_panel: int = -1) -> void:
	var key := "shop" if cafe_panel < 0 else "cafe_glass_%d" % cafe_panel
	if not colors.has(key):
		var interior := StandardMaterial3D.new()
		interior.albedo_texture = load(BOOKSHOP if cafe_panel < 0 else "res://art/textures/cafe_window_backdrop.png")
		interior.albedo_color = Color("baa89a") if cafe_panel < 0 else Color("92aab2")
		interior.emission_enabled = true
		interior.emission_texture = interior.albedo_texture
		interior.emission = Color("674f3f") if cafe_panel < 0 else Color("737b83")
		interior.emission_energy_multiplier = 0.21
		interior.roughness = 0.62
		if cafe_panel >= 0:
			interior.uv1_scale = Vector3(0.32, 0.91, 1.0)
			interior.uv1_offset = Vector3(0.02 + cafe_panel * 0.32, 0.04, 0.0)
		colors[key] = interior
	var quad := QuadMesh.new()
	quad.size = Vector2(width, 2.11)
	var picture := MeshInstance3D.new()
	picture.mesh = quad
	picture.position = at
	picture.material_override = colors[key]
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
	City.place(art, "lamp", Vector3(x, 0, z), -PI * 0.5)
	if banner:
		var flag := node_at(art, Vector3(x, 3.15, z + 0.42), PI * 0.5)
		part(flag, 0, 0, 0, 0.61, 0.80, 0.025, material("507d79"), false)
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
	var center := point + Vector3(1.55, 0, -1.86)
	var refined := D7RenderLook.enabled()
	if refined:
		node_at(art, center).add_child(FutsukaStationShelter.instantiate())
	else:
		City.place(art, "station_shelter", center, 0.0, Vector3(0.8, 0.91, 1.23))
	# Keep the chase camera outside the canopy and rear glazing.
	City.collider(colliders_root, center + Vector3.UP * 3.01, Vector3(4.86, 0.20, 4.20))
	City.collider(colliders_root, center + Vector3(0, 1.26, -1.49), Vector3(4.58, 2.25, 0.14))
	var caption := "入口" if refined else "二日站  /  入口"
	word(art, caption, center + Vector3(0, 2.76, 1.77), 0.19, "e6f4dd")

func gather_batches(node: Node3D, batches: Dictionary) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mesh_node := child as MeshInstance3D
			# 自带多个材质槽的 Blender 网格单独绘制，保留玻璃和灯罩属性。
			if mesh_node.material_override == null or mesh_node.mesh is TorusMesh:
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

func tree(point: Vector3, refined: bool, cafe_pit: bool) -> void:
	var unit := node_at(art, point, rng.randf_range(-0.9, 0.9))
	if refined and cafe_pit:
		unit.add_child(D7StreetTreePit.instantiate())
	else:
		part(unit, 0, 0.08, 0, 1.8, 0.17, 1.85, material("a1a49a"))
		part(unit, 0, 0.178, 0, 1.62, 0.04, 1.64, material("7e8671"))
	if refined:
		var model := D7StreetTree.instantiate() as Node3D
		unit.add_child(model)
		D7RenderLook.style_tree_canopy(model)
		# 消耗原树冠的三次/组六次/片随机样本，后续街区布局沿用同一随机序列。
		for sample_index in range(3 * LEGACY_TREE_CROWN_GROUPS + 6 * LEGACY_TREE_LEAF_CARDS):
			rng.randf()
		return
	var bark := material("827568")
	piece(unit, Vector3(0, 1.62, 0), Vector3(0.26, 3.02, 0.26), bark, "column")
	for i in range(4):
		var angle := i * TAU / 4.0 + 0.37
		var branch := piece(unit, Vector3(cos(angle) * 0.31, 2.43 + i * 0.07, sin(angle) * 0.31), Vector3(0.125, 1.26, 0.125), bark, "column")
		branch.rotation = Vector3(sin(angle) * 0.53, 0, -cos(angle) * 0.53)
	for i in range(LEGACY_TREE_CROWN_GROUPS):
		var phase := i * 2.399
		var ring := sqrt(float(i) / float(LEGACY_TREE_CROWN_GROUPS - 1)) * 1.27
		var center := Vector3(cos(phase) * ring, 4.23 - ring * 0.66 + rng.randf_range(-0.24, 0.23), sin(phase) * ring)
		var span := rng.randf_range(0.63, 1.10)
		var leaf := piece(unit, center, Vector3(span, span * 0.73, span * 0.91), material(["538861", "68975a", "789c5b", "719d64", "53866f"][i % 5]), "sphere", i % 2 == 0)
		leaf.rotation.z = rng.randf_range(-0.6, 0.6)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(LEGACY_TREE_LEAF_CARDS):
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
	City.place(art, "flowerbed", point, 0.0, Vector3(width / 2.4, 1, 1.03))

func sign_station(point: Vector3) -> void:
	var unit := node_at(art, point, -0.11)
	if D7RenderLook.enabled():
		unit.add_child(FutsukaStationPylon.instantiate())
	else:
		var structure := material("496a73", 0.51, 0.24)
		part(unit, 0, 1.42, 0, 1.17, 2.84, 0.27, structure)
		part(unit, 0, 2.39, 0.147, 1.01, 0.62, 0.034, material("acdfcf", 0.46, 0.0, 0.19), false)
		part(unit, 0, 0.9, 0.152, 0.84, 1.04, 0.045, material("e5e5d5"), false)
		for index in range(4):
			part(unit, 0, 1.17 - index * 0.13, 0.181, 0.56 - index * 0.04, 0.034, 0.015, material("8da89f"), false)
	word(unit, "M", Vector3(0, 2.43, 0.179), 0.57, "27494c")
	word(unit, "二日站", Vector3(0, 1.87, 0.151), 0.24, "edf7e8")
	word(unit, "FUTSUKA", Vector3(0, 1.64, 0.151), 0.115, "bddfcd")

func bench(point: Vector3, angle: float) -> void:
	City.place(art, "bench", point, angle)





func bus(point: Vector3) -> void:
	var unit := node_at(art, point, PI)
	unit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	elevated_train.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var body := material("dce4d5")
	var stripe := material("5d978e")
	var black := material("485e6a")
	for car in range(3):
		var x := car * -6.43
		part(elevated_train, x, 0.84, 0, 6.2, 1.66, 1.8, body, false)
		part(elevated_train, x, 0.31, 0.916, 6.19, 0.25, 0.047, stripe, false)
		for pane in range(6):
			part(elevated_train, x - 2.6 + pane * 1.04, 1.04, 0.924, 0.86, 0.64, 0.052, black, false)

func _add_box_collider(parent: Node3D, center: Vector3, size: Vector3, rot_z: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.rotation.z = rot_z
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body

func _add_cylinder_collider(parent: Node3D, center: Vector3, radius: float, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	parent.add_child(body)
	return body

func build_street_collisions() -> void:
	var colliders := Node3D.new()
	colliders.name = "StreetColliders"
	add_child(colliders)
	colliders_root = colliders
	# Real ground slabs matching asphalt road (-0.195m) and east/west sidewalks (0.0m / -0.01m).
	_add_box_collider(colliders, Vector3(-3.8, -0.375, -28.0), Vector3(10.0, 0.36, 137.0))
	_add_box_collider(colliders, Vector3(6.805, -0.12, -28.0), Vector3(11.79, 0.24, 137.0))
	_add_box_collider(colliders, Vector3(-12.4025, -0.13, -28.0), Vector3(7.245, 0.24, 137.0))
	# Smooth curb ramps so CharacterBody3D crosses between road and sidewalk without snagging.
	_add_box_collider(colliders, Vector3(0.71, -0.125, -28.0), Vector3(0.46, 0.06, 137.0), 0.444)
	_add_box_collider(colliders, Vector3(-8.58, -0.13, -28.0), Vector3(0.46, 0.06, 137.0), -0.43)
	# Storefront building walls along the central core street (South z>14.5 & North z<-43 open into the 240m district!).
	_add_box_collider(colliders, Vector3(-12.18, 2.5, -14.0), Vector3(1.0, 6.0, 56.0))
	_add_box_collider(colliders, Vector3(10.83, 2.5, -14.0), Vector3(1.0, 6.0, 56.0))
	# Road bus obstacle and sidewalk pillars (trees, station sign, notice board).
	_add_box_collider(colliders, Vector3(-6.39, 1.2, -15.65), Vector3(2.24, 2.8, 8.44))
	for xz in [
		Vector2(2.65, 8.5), Vector2(3.1, -9.5), Vector2(2.75, -25.4),
		Vector2(-10.3, 1.4), Vector2(-10.5, -21.0), Vector2(4.0, -16.75),
		Vector2(NOTICE_POINT.x, NOTICE_POINT.z)
	]:
		_add_cylinder_collider(colliders, Vector3(xz.x, 1.5, xz.y), 0.43, 3.0)

func _ow_solid(center: Vector3, size: Vector3, mat: Material, shadow: bool = true, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.rotation = rot
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	colliders_root.add_child(body)
	var mesh := piece(art, center, size, mat, "box", shadow)
	mesh.rotation = rot
	return body

func _ow_ramp(start_pos: Vector3, end_pos: Vector3, width: float, mat: Material) -> void:
	var delta := end_pos - start_pos
	var horiz := Vector2(delta.x, delta.z).length()
	var length := delta.length()
	var mid := (start_pos + end_pos) * 0.5 - Vector3(0.0, 0.14, 0.0)
	var yaw_angle := atan2(delta.x, delta.z)
	var pitch_angle := -atan2(delta.y, maxf(horiz, 0.01))
	_ow_solid(mid, Vector3(width, 0.28, length + 0.45), mat, true, Vector3(pitch_angle, yaw_angle, 0.0))

func _ow_wind_turbine(pos: Vector3, tower_h: float, speed: float) -> void:
	var rotor := ScenicKit.add_aero_turbine(art, pos, tower_h)
	if is_instance_valid(hub):
		hub.register_rotor(rotor, speed)

func is_grass_at(feet: Vector3) -> bool:
	if absf(feet.y) > 0.2:
		return false
	var map_point := Vector2(feet.x, feet.z)
	return Rect2(-65, 44, 38, 24).has_point(map_point) or Rect2(-82, -59, 56, 50).has_point(map_point)

func build_open_world_expansion() -> void:
	var pavers := Surfaces.pbr("paver", Color("f0eadd"), 0.28)
	var asphalt := CC0.make_pbr_material("asphalt", Color("7a8b96"), Vector3.ONE * 0.22, 0.86)
	var concrete := Surfaces.pbr("concrete", Color("dce3e6"), 0.24)
	var plaster := CC0.make_pbr_material("plaster", Color("f4eee4"), Vector3.ONE * 0.24, 0.78)
	var grass := CC0.make_pbr_material("grass", Color("92c786"), Vector3.ONE * 0.24, 0.90)
	var mint_glow := material("7ce8cc", 0.35, 0.0, 0.85)
	var glass_sky := ScenicKit.make_curtain_wall("529cb8", "e2ecef", "ffe3a8", 0.14)
	var glass_teal := ScenicKit.make_curtain_wall("49969e", "dbe8e8", "d6f5ff", 0.14)
	var trim_teal := CC0.make_pbr_material("metal", Color("6c9aa2"), Vector3.ONE * 0.34, 0.42, 0.44)

	# Preserve the original street's collision height and connect the four outer slabs.
	var e: float = hub.half_extent
	_ow_solid(Vector3((-e - 16.0) * 0.5, -0.35, 0.0), Vector3(e - 16.0, 0.70, e * 2.0), pavers, false)
	_ow_solid(Vector3((e + 12.7) * 0.5, -0.35, 0.0), Vector3(e - 12.7, 0.70, e * 2.0), pavers, false)
	_ow_solid(Vector3(-1.65, -0.35, (40.5 + e) * 0.5), Vector3(28.7, 0.70, e - 40.5), asphalt, false)
	_ow_solid(Vector3(-1.65, -0.35, (-96.5 - e) * 0.5), Vector3(28.7, 0.70, e - 96.5), asphalt, false)

	for spec in [
		[Vector3(0.0, 4.0, e + 0.8), Vector3(e * 2.0 + 2.0, 10.0, 1.6)],
		[Vector3(0.0, 4.0, -e - 0.8), Vector3(e * 2.0 + 2.0, 10.0, 1.6)],
		[Vector3(-e - 0.8, 4.0, 0.0), Vector3(1.6, 10.0, e * 2.0 + 2.0)],
		[Vector3(e + 0.8, 4.0, 0.0), Vector3(1.6, 10.0, e * 2.0 + 2.0)],
	]:
		_add_box_collider(colliders_root, spec[0], spec[1])

	# --- Landmark 1: Elevated Glass-Roof Pedestrian Skybridge & Rooftop Air-Burst Course (z = 24.5, y = 4.2m) ---
	_ow_solid(Vector3(0.0, 4.05, 24.5), Vector3(52.0, 0.32, 5.4), concrete)
	ScenicKit.add_glass_skybridge_canopy(art, Vector3(0.0, 4.2, 24.5), 50.0, 5.4, 4.2)
	for px in [-24.0, -11.0, 11.0, 24.0]:
		_ow_solid(Vector3(px, 2.0, 24.5), Vector3(0.85, 4.0, 0.85), trim_teal)
	_ow_ramp(Vector3(-26.0, 0.0, 39.0), Vector3(-26.0, 4.2, 27.0), 4.6, concrete)
	_ow_ramp(Vector3(26.0, 0.0, 39.0), Vector3(26.0, 4.2, 27.0), 4.6, concrete)
	# Rooftop Air-Burst parkour stepping decks east of the skybridge
	_ow_solid(Vector3(38.0, 5.05, 24.5), Vector3(8.0, 0.34, 7.0), plaster)
	_ow_solid(Vector3(52.0, 6.05, 24.5), Vector3(9.5, 0.34, 8.5), plaster)
	part(art, 52.0, 6.42, 28.6, 9.0, 0.12, 0.12, mint_glow, false)

	# --- Landmark 2: School Garden Outer Wall & Gatehouse Promenade (SW: x=-68..-24, z=48..88) ---
	_ow_solid(Vector3(-46.0, 2.2, 82.0), Vector3(44.0, 4.4, 1.4), plaster)
	_ow_solid(Vector3(-68.0, 2.2, 66.0), Vector3(1.4, 4.4, 32.0), plaster)
	ScenicKit.add_academy_gate(art, colliders_root, Vector3(-46.0, 0.0, 72.0), plaster, trim_teal)
	word(art, "学舍之园", Vector3(-46.0, 5.72, 70.95), 0.28, "f4fffa")
	part(art, -46.0, 0.03, 56.0, 38.0, 0.06, 24.0, grass, false)

	# --- Landmark 3: West Windmill Scenic Fountain Park (NW: x=-84..-24, z=-64..-10) ---
	part(art, -54.0, 0.03, -34.0, 56.0, 0.06, 50.0, grass, false)
	ScenicKit.add_scenic_fountain(art, colliders_root, Vector3(-54.0, 0.0, -34.0), 6.2)

	# --- Landmark 4: North Science Observatory Plaza (N: z=-100..-64) ---
	_ow_solid(Vector3(0.0, 1.2, -88.0), Vector3(22.0, 2.4, 22.0), concrete)
	piece(art, Vector3(0.0, 6.2, -88.0), Vector3(15.5, 10.0, 15.5), glass_sky, "sphere", false)
	part(art, 0.0, 2.6, -76.8, 18.0, 0.25, 0.25, mint_glow, false)
	word(art, "第七学区 · 科学观测广场", Vector3(0.0, 3.6, -76.7), 0.48, "eafff6")

	# --- High-Craft Academy City Skyscrapers (Curtain Wall + Podium + Comms Spires) ---
	for i in range(6):
		var bz := -76.0 + i * 28.0
		var bh := 18.0 + float((i * 5) % 4) * 6.5
		ScenicKit.add_anime_tower(art, colliders_root, Vector3(74.0, 0.0, bz), 17.5, 17.5, bh, glass_sky if i % 2 == 0 else glass_teal, plaster if i % 2 == 0 else concrete, "7ce8cc")
	for i in range(5):
		var bx := -92.0 + i * 24.0
		var bh := 20.0 + float((i * 3) % 4) * 7.0
		ScenicKit.add_anime_tower(art, colliders_root, Vector3(bx, 0.0, -104.0), 16.5, 14.0, bh, glass_teal if i % 2 == 0 else glass_sky, concrete if i % 2 == 0 else plaster, "86e8ff")
	for i in range(4):
		var bx := 26.0 + i * 24.0
		var bh := 16.0 + float(i % 3) * 6.0
		ScenicKit.add_anime_tower(art, colliders_root, Vector3(bx, 0.0, 92.0), 16.5, 14.5, bh, glass_sky, plaster if i % 2 == 0 else concrete, "7ce8cc")

	# --- Lush Sakura Cherry-Blossom & Sunlit Summer Trees Across District 7 ---
	for t_spec in [
		[Vector3(-36.0, 0.0, -46.0), "sakura", 1.15],
		[Vector3(-68.0, 0.0, -48.0), "sakura", 1.20],
		[Vector3(-72.0, 0.0, -24.0), "emerald", 1.10],
		[Vector3(-36.0, 0.0, -14.0), "sakura", 1.05],
		[Vector3(-66.0, 0.0, -14.0), "emerald", 1.15],
		[Vector3(-32.0, 0.0, 48.0), "sakura", 1.15],
		[Vector3(-60.0, 0.0, 48.0), "sakura", 1.15],
		[Vector3(-32.0, 0.0, 68.0), "emerald", 1.05],
		[Vector3(-60.0, 0.0, 68.0), "sakura", 1.10],
		[Vector3(-18.0, 0.0, 34.0), "sakura", 1.00],
		[Vector3(18.0, 0.0, 34.0), "sakura", 1.00],
		[Vector3(-18.0, 0.0, 52.0), "emerald", 1.05],
		[Vector3(18.0, 0.0, 52.0), "emerald", 1.05],
		[Vector3(-22.0, 0.0, -68.0), "sakura", 1.10],
		[Vector3(22.0, 0.0, -68.0), "sakura", 1.10],
		[Vector3(38.0, 0.0, -34.0), "emerald", 1.12],
		[Vector3(38.0, 0.0, -4.0), "sakura", 1.08],
		[Vector3(38.0, 0.0, 54.0), "emerald", 1.10],
	]:
		ScenicKit.add_scenic_tree(art, t_spec[0], str(t_spec[1]), float(t_spec[2]))

	# Drifting Sakura petals in sunlit breeze + scenic boulevard flowerbeds & 360-degree Horizon Skyline
	ScenicKit.add_flowerbed_island(art, Vector3(-20.0, 0.0, 44.0), 6.2)
	ScenicKit.add_flowerbed_island(art, Vector3(20.0, 0.0, 44.0), 6.2)
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(-34.0, 0.0, 44.0), "f4faf8")
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(36.0, 0.0, 44.0), "fcebe6")
	ScenicKit.add_vending_and_kiosk(art, colliders_root, Vector3(16.0, 0.0, 18.0), -PI * 0.5)
	ScenicKit.add_vending_and_kiosk(art, colliders_root, Vector3(-34.0, 0.0, -18.0), 0.35)
	ScenicKit.add_vending_and_kiosk(art, colliders_root, Vector3(-36.0, 0.0, 66.0), -0.45)
	ScenicKit.add_anime_shopfront_panel(art, Vector3(64.8, 2.2, 8.0), 16.0, 4.2, -PI * 0.5)
	ScenicKit.add_anime_shopfront_panel(art, Vector3(64.8, 2.2, 36.0), 16.0, 4.2, -PI * 0.5)
	ScenicKit.add_ambient_particles(art, Vector3(-24.0, 7.5, 10.0), Vector3(68.0, 6.0, 68.0), 96, "ffdce8")
	ScenicKit.add_horizon_skyline(art, 188.0, 36, glass_sky, concrete, "7ce8cc")
	ScenicKit.add_horizon_skyline(art, 272.0, 32, glass_teal, plaster, "c7e2e7")

	# --- 5 Iconic Rotating Academy City Wind Turbines ---
	_ow_wind_turbine(Vector3(-66.0, 0.0, -46.0), 38.0, 0.72)
	_ow_wind_turbine(Vector3(-92.0, 0.0, -14.0), 42.0, 0.62)
	_ow_wind_turbine(Vector3(-84.0, 0.0, 56.0), 36.0, 0.80)
	_ow_wind_turbine(Vector3(82.0, 0.0, -82.0), 44.0, 0.56)
	_ow_wind_turbine(Vector3(86.0, 0.0, 62.0), 38.0, 0.68)

	# --- Register Open-World Anchors, Collectibles, Jump Pads, Time Trial & Ambient Life ---
	if is_instance_valid(hub):
		hub.register_atmosphere(world_env_node, sun_light)
		hub.add_static_poi(STATION_PORTAL, "station", "二日站")
		hub.add_static_poi(CAFE_PORTAL, "portal", "家庭餐厅")
		hub.add_static_poi(GameSession.HOME_ENTRANCE, "portal", "二日庭公寓")
		var home_sign := Label3D.new()
		home_sign.text = "二日庭公寓"
		home_sign.pixel_size = 0.0055
		home_sign.modulate = Color("f2f8eb")
		home_sign.outline_modulate = Color("324b51")
		home_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		home_sign.position = GameSession.HOME_ENTRANCE + Vector3.UP * 1.72
		art.add_child(home_sign)

		hub.add_anchor("d7_futsuka", "二日站前广场", Vector3(4.6, 0.0, -15.5), true)
		hub.add_anchor("d7_skybridge", "南大道高架连廊", Vector3(0.0, 4.22, 24.5), false)
		hub.add_anchor("d7_garden_gate", "学舍之园外墙门岗", Vector3(-46.0, 0.0, 62.0), false)
		hub.add_anchor("d7_windmill_park", "西区风车公园", Vector3(-54.0, 0.0, -18.0), false)

		hub.add_collectible("d7_c1", "高架连廊风速记", Vector3(12.0, 4.22, 24.5))
		hub.add_collectible("d7_c2", "屋顶跃迁终端", Vector3(52.0, 6.22, 24.5))
		hub.add_collectible("d7_c3", "学舍外墙手记", Vector3(-58.0, 0.0, 74.0))
		hub.add_collectible("d7_c4", "风车公园观测日志", Vector3(-64.0, 0.0, -36.0))
		hub.add_collectible("d7_c5", "北区观测塔频段", Vector3(0.0, 0.0, -72.0))
		hub.add_collectible("d7_c6", "东大道试跑路标", Vector3(46.0, 0.0, -18.0))

		hub.add_jump_pad(Vector3(14.0, 0.0, 32.0), Vector3(0.0, 12.8, -1.5), "高架连廊风场")
		hub.add_jump_pad(Vector3(24.0, 4.22, 24.5), Vector3(6.2, 10.6, 0.0), "屋顶跃迁风场")

		var d7_rings: Array[Vector3] = [
			Vector3(14.0, 2.6, 30.0),
			Vector3(8.0, 5.4, 24.5),
			Vector3(20.0, 5.4, 24.5),
			Vector3(38.0, 6.5, 24.5),
			Vector3(52.0, 7.5, 24.5),
		]
		hub.add_time_trial("d7_skyrun", "南大道高架屋顶试跑", Vector3(8.0, 0.0, 34.0), d7_rings, 40.0)

		# Living Academy City sky drones & autonomous street-cleaning robots
		hub.add_patrol_drone(Vector3(-48.0, 0.0, -30.0), 22.0, 18.0, 11.5, 0.42, 0.0)
		hub.add_patrol_drone(Vector3(0.0, 0.0, 32.0), 28.0, 14.0, 10.2, 0.36, 2.1)
		hub.add_patrol_drone(Vector3(24.0, 0.0, -72.0), 26.0, 16.0, 13.0, 0.38, 4.2)
		hub.add_cleaning_bot(Vector3(-32.0, 0.0, 56.0), Vector3(-60.0, 0.0, 56.0), 1.55, 0.0)
		hub.add_cleaning_bot(Vector3(-34.0, 0.0, -16.0), Vector3(-70.0, 0.0, -16.0), 1.70, 0.5)
		hub.add_cleaning_bot(Vector3(32.0, 0.0, -28.0), Vector3(32.0, 0.0, 12.0), 1.60, 1.1)
	_build_outer_neighborhood(pavers, concrete, glass_sky, grass)

func _build_outer_neighborhood(pavers: Material, porcelain: Material, glass: Material, grass: Material) -> void:
	var wood := Surfaces.pbr("wood", Color("f1d9b8"), 0.31)
	var clay := material("bb9583", 0.86)
	var shade := material("658c8c", 0.66)
	var lanes := Surfaces.marked_road(12.0)
	var road := PlaneMesh.new()
	road.size = Vector2(7.8, 88.0)
	var surface_mesh := MeshInstance3D.new()
	surface_mesh.mesh = road
	surface_mesh.position = Vector3(103, 0.014, 39)
	surface_mesh.material_override = lanes
	surface_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(surface_mesh)

	# East shopping avenue with a two-sided shaded pedestrian arcade.
	for side: float in [-1.0, 1.0]:
		var x := 122.5 + side * 8.0
		City.span(art, "arcade_arch", Vector3(x, 0, 34), 60.0, PI * 0.5)
		City.collider(colliders_root, Vector3(x, 4.7, 34), Vector3(3.8, 0.21, 59.6))
		part(art, x, 4.70, 34, 3.8, 0.20, 59.6, porcelain, false)
		for pier in range(13):
			City.collider(colliders_root, Vector3(x, 1.35, 4.0 + pier * 5.0), Vector3(0.66, 2.70, 0.55))
		for z: float in [9, 33, 57]:
			City.place(art, "lamp", Vector3(x - side * 1.64, 0, z), side * PI * 0.5)
			City.place(art, "flowerbed", Vector3(x + side * 2.35, 0, z + 5), PI * 0.5)
			City.place(art, "bench", Vector3(x + side * 2.3, 0, z - 3), -side * PI * 0.5)
	for z: float in [10, 31, 52]:
		_ow_solid(Vector3(143.0, 4.4, z), Vector3(12.2, 8.8, 17.4), clay, false)
		for h: float in [0.05, 4.24]:
			City.span(art, "campus_bay", Vector3(136.77, h, z), 17, -PI * 0.5)
		ScenicKit.add_anime_shopfront_panel(art, Vector3(136.51, 1.52, z), 16, 2.8, -PI * 0.5)
		part(art, 142.4, 9.0, z, 13.1, 0.31, 18.2, porcelain, false)
	for z: float in [1, 69]:
		City.place(art, "signal", Vector3(108.4, 0, z), -PI * 0.5)
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(127.2, 0, 53.5))
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(127.2, 0, 40.6))
	ScenicKit.add_scenic_tree(art, Vector3(135.0, 0, 66.6), "sakura", 1.10)
	part(art, 130.2, 2.89, 65.2, 4.1, 0.32, 0.16, shade, false)
	word(art, "东街商业拱廊", Vector3(130.2, 2.89, 65.32), 0.22, "e9fff4")

	# A terrace behind the garden walls. Two low ramps continue the woodland footpath.
	part(art, -113.0, 0.019, 81, 50, 0.035, 56, grass, false)
	_ow_solid(Vector3(-121.5, 0.39, 82.0), Vector3(24.0, 0.78, 24.0), wood)
	_ow_ramp(Vector3(-96, 0, 82), Vector3(-109.5, 0.78, 82), 7.5, pavers)
	for z: float in [73, 82, 91]:
		ScenicKit.add_plaza_cafe_cluster(art, Vector3(-121, 0.78, z), "e8e1d0")
		City.place(art, "flowerbed", Vector3(-129, 0.78, z), PI * 0.5, Vector3(2.3, 1, 1))
		ScenicKit.add_scenic_tree(art, Vector3(-137, 0.0, z), "emerald", 1.24)
	for x: float in [-133, -112, -93]:
		ScenicKit.add_scenic_tree(art, Vector3(x, 0, 109), "sakura", 1.16)
	City.place(art, "sheltered_bench", Vector3(-105, 0, 66), PI * 0.5)
	word(art, "林荫咖啡露台", Vector3(-117.5, 2.85, 95), 0.27, "f6f1df")

	# North overlook above the second skyline tier, reached from both sides.
	_ow_solid(Vector3(-22, 5.69, -131), Vector3(38, 0.42, 16), wood)
	for x: float in [-42, -24, -3]:
		_ow_solid(Vector3(x, 2.72, -135), Vector3(1.05, 5.45, 0.95), shade, false)
	_ow_ramp(Vector3(-47, 0, -107), Vector3(-39, 5.90, -125), 6.8, porcelain)
	_ow_ramp(Vector3(6, 0, -106), Vector3(-5, 5.90, -125), 6.8, porcelain)
	City.railing(art, colliders_root, Vector3(-22, 5.90, -139), 38)
	City.railing(art, colliders_root, Vector3(-41, 5.90, -132), 13, PI * 0.5)
	City.railing(art, colliders_root, Vector3(-3, 5.90, -132), 13, PI * 0.5)
	for x: float in [-29, -15]:
		City.place(art, "sheltered_bench", Vector3(x, 5.90, -135))
		City.place(art, "flowerbed", Vector3(x, 5.90, -125), 0.0, Vector3(1.75, 1, 1))

	# Futsuka station east block, with a separate pedestrian link behind the original street.
	_ow_solid(Vector3(24.0, 0.08, -18.5), Vector3(18, 0.16, 21.5), pavers, false)
	City.place(art, "station_shelter", Vector3(23.5, 0.16, -26.8), PI * 0.5)
	City.place(art, "bike_rack", Vector3(26.5, 0.16, -18.0))
	City.place(art, "vending", Vector3(25, 0.16, -10.65))
	for x: float in [17, 31]:
		City.place(art, "hedge", Vector3(x, 0.16, -29), 0.0, Vector3(2.4, 1, 1))
		City.place(art, "lamp", Vector3(x, 0.16, -19))
	ScenicKit.add_anime_tower(art, colliders_root, Vector3(38, 0, -23), 12, 15, 16, glass, porcelain)
	word(art, "二日站 · 东口联络庭", Vector3(23.5, 4.2, -25), 0.31, "e6f9f1")
	hub.add_static_poi(Vector3(122.5, 0, 34), "poi", "东街商业拱廊")
	hub.add_anchor("d7_overlook", "北街高架观景台", Vector3(-22, 5.9, -131))
	hub.add_anchor("d7_woodland", "林荫咖啡露台", Vector3(-114, 0.78, 82))
	hub.add_collectible("d7_c7", "东街拱廊导览", Vector3(122.5, 0, 57))
	hub.add_collectible("d7_c8", "北街天际线观测点", Vector3(-19, 5.9, -134))

func make_player() -> void:
	puppet = PlayerScene.instantiate() as CharacterBody3D
	puppet.dark_outfit_override = 0
	puppet.allow_roam_traversal = true
	puppet.set_mode(PlayerScript.Mode.ROAM)
	puppet.position = ENTRY_POINT
	puppet.swing_hit.connect(resolve_swing)
	puppet.dashed.connect(dash_effect)
	puppet.hit_taken.connect(player_hit)
	puppet.move_started.connect(show_combat_message)
	puppet.input_hint.connect(show_combat_message)
	add_child(puppet)
	puppet.reset_physics_interpolation()

	sound = Sound.new()
	add_child(sound)
	effects = Fx.new()
	add_child(effects)
	damage_numbers = DamageNumbersScript.new()
	add_child(damage_numbers)

	pivot = node_at(self, puppet.position + Vector3(0, 1.07, 0))
	camera = ChaseCamera.new()
	add_child(camera)
	dialogue_lens = DialogueCamera.attach(camera, 3.6)
	lock_controller.configure(puppet, camera, combat_opponents)
	update_camera(1.0, true)
	pivot.reset_physics_interpolation()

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
	(district_hud if parent == null else parent).add_child(node)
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
	(district_hud if parent == null else parent).add_child(node)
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
	(district_hud if parent == null else parent).add_child(button)
	return button

func make_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panels = Control.new()
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panels)
	panels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	district_hud = Control.new()
	district_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.add_child(district_hud)
	district_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.glass_button(district_hud, "百科 B", Rect2(998, 24, 80, 32), func() -> void:
		if is_instance_valid(hub) and not combat_active and not reading and not hub.is_modal_open():
			hub.rpg.open_bonds(puppet)
	)
	UI.glass_button(district_hud, "地图 M", Rect2(1086, 24, 80, 32), func() -> void:
		if is_instance_valid(hub) and not combat_active and not reading:
			hub.open_map(puppet)
	)
	UI.glass_button(district_hud, "菜单 Esc", Rect2(1174, 24, 80, 32), func() -> void:
		if not reading:
			open_district_menu()
	)
	footer_plate = UI.glass(district_hud, Rect2(26, 658, 690, 32), false, 16)
	footer_hint = UI.label(footer_plate, "", Rect2(13, 0, 664, 32), 12)
	preview = UI.interaction_prompt(district_hud)
	action = UI.porcelain_label(preview, "", Rect2(13, 0, 414, 42), 15)
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hub = OpenWorldHub.new()
	add_child(hub)
	hub.setup(self, district_hud, 7, "第七学区（昼）", 0.56)
	detail = hub.atmosphere_label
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
	if is_instance_valid(footer_hint):
		if combat_active:
			footer_hint.text = "%s 轻击　%s 重击　%s 锁定　%s 换锁　%s 闪避　%s 跳跃　%s 流派" % [
				ic.get_action_hint("attack_light"),
				ic.get_action_hint("attack_heavy", "", true),
				ic.get_action_hint("lock_on", "", true),
				ic.get_action_hint("cycle_lock", "", true),
				ic.get_action_hint("dash", "", true),
				ic.get_action_hint("jump", "", true),
				ic.get_style_hint(),
			]
		elif ic.is_gamepad():
			footer_hint.text = "%s 移动　%s 奔跑　%s 镜头　%s 菜单" % [
				ic.get_move_hint(),
				ic.get_action_hint("dash", "", true),
				ic.get_camera_hint(),
				ic.get_action_hint("pause", "", true),
			]
		else:
			footer_hint.text = "%s 移动　%s 奔跑/空爆　%s 跳跃　B 百科　%s 地图/电车　右键转镜头　%s 菜单" % [
				ic.get_move_hint(),
				ic.get_action_hint("dash", "", true),
				ic.get_action_hint("jump", "", true),
				ic.get_action_hint("open_map", "", true),
				ic.get_action_hint("pause", "", true),
			]
	if is_instance_valid(dialogue_button):
		dialogue_button.text = "继续　" + _interact_prompt_key()

func open_character_viewer() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameSession.open_model_viewer(scene_file_path)

func close_conversation() -> void:
	if is_instance_valid(conversation_layer):
		conversation_layer.hide()
		conversation_layer.queue_free()
		conversation_layer = null
	dialogue = null
	dialogue_button = null
	reading = false
	hub.street_population.dialogue_focus = Vector3.INF
	hub.street_population.dialogue_camera = Vector3.INF
	hub.street_population.dialogue_actor = null
	district_hud.show()

func open_district_menu() -> void:
	if is_instance_valid(menu_layer):
		return
	if combat_active:
		puppet.controls_enabled = false
		for g in combat_opponents:
			if is_instance_valid(g):
				g.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer = UI.curtain(panels)
	var card := UI.panel(menu_layer, Rect2(420, 100, 440, 520))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "学区菜单", Rect2(28, 22, 384, 42), 28)
	var resume_btn := UI.button(card, "继续漫游", Rect2(28, 82, 384, 46), close_district_menu, true)
	var save_m := UI.button(card, "存档 / 读档", Rect2(28, 140, 384, 46), func() -> void:
		if is_instance_valid(hub):
			hub.open_save_panel(puppet, func() -> void:
				if is_instance_valid(menu_layer) and is_instance_valid(resume_btn):
					resume_btn.grab_focus()
			)
	)
	var encyc_m := UI.button(card, "学园人物百科 (B)", Rect2(28, 198, 384, 46), func() -> void:
		close_district_menu()
		if is_instance_valid(hub) and not combat_active:
			hub.rpg.open_bonds(puppet)
	)
	var map_m := UI.button(card, "地图与跨区电车 (M)", Rect2(28, 256, 384, 46), func() -> void:
		close_district_menu()
		if is_instance_valid(hub) and not combat_active:
			hub.open_map(puppet)
	)
	var model_m := UI.button(card, "角色图鉴", Rect2(28, 314, 384, 46), func() -> void:
		close_district_menu()
		open_character_viewer()
	)
	var sys_m := UI.button(card, "系统设置", Rect2(28, 372, 384, 46), open_settings_sub_menu)
	var main_m := UI.button(card, "返回主菜单", Rect2(28, 430, 384, 46), func() -> void:
		close_district_menu()
		GameSession.change(GameSession.SHELL)
	)
	var items := [resume_btn, save_m, encyc_m, map_m, model_m, sys_m, main_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	resume_btn.grab_focus()

func open_settings_sub_menu() -> void:
	if is_instance_valid(settings_sub_layer):
		return
	settings_sub_layer = UI.curtain(panels)
	var card := UI.panel(settings_sub_layer, Rect2(410, 148, 460, 424))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "系统设置", Rect2(28, 20, 404, 42), 28)
	var disp_m := UI.button(card, "画面与音频设置", Rect2(28, 82, 404, 44), func() -> void:
		if not is_instance_valid(settings_panel):
			settings_panel = DisplaySettingsPanel.new()
			settings_panel.closed.connect(func() -> void:
				settings_panel = null
			)
			panels.add_child(settings_panel)
	, true)
	var rebind_m := UI.button(card, "按键设置", Rect2(28, 136, 404, 44), func() -> void:
		if not is_instance_valid(rebind_panel):
			rebind_panel = RebindPanel.open_in(panels, func() -> void:
				rebind_panel = null
			)
	)
	var ai_m := UI.button(card, "AI 接口设置", Rect2(28, 190, 404, 44), func() -> void:
		if not is_instance_valid(ai_settings_panel):
			ai_settings_panel = AiSettingsPanel.open_in(panels, func() -> void:
				ai_settings_panel = null
			)
	)
	var full_m := UI.button(card, "切换全屏", Rect2(28, 244, 404, 44), GameSession.toggle_fullscreen)
	var settings := GameSession.display_settings
	var mode_m := UI.button(card, settings.dialogue_mode_label(), Rect2(28, 298, 404, 44), settings.toggle_dialogue_presentation)
	mode_m.pressed.connect(func() -> void: mode_m.text = settings.dialogue_mode_label())
	var back_m := UI.button(card, "返回", Rect2(28, 356, 404, 44), close_settings_sub_menu)
	var items := [disp_m, rebind_m, ai_m, full_m, mode_m, back_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	disp_m.grab_focus()

func close_settings_sub_menu() -> void:
	if is_instance_valid(settings_sub_layer):
		settings_sub_layer.queue_free()
		settings_sub_layer = null

func close_district_menu() -> void:
	close_settings_sub_menu()
	if is_instance_valid(settings_panel):
		settings_panel.close()
		settings_panel = null
	if is_instance_valid(menu_layer):
		menu_layer.queue_free()
		menu_layer = null
	if combat_active:
		puppet.controls_enabled = true
		for g in combat_opponents:
			if is_instance_valid(g):
				g.set_physics_process(true)

func interact() -> void:
	if reading:
		close_conversation()
		return
	var at_notice := near_notice()
	var at_assistant := near_assistant()
	if at_assistant and not at_notice and GameSession.city_life_unlocked() and is_instance_valid(hub) \
			and hub.rpg.nearby_contact(puppet.global_position) == "aihara":
		hub.interact_street(puppet)
		return
	if not at_notice and not at_assistant:
		if near_residence_portal():
			GameSession.enter_station_residence()
			return
		if is_instance_valid(hub):
			var trial_node: Node3D = hub.nearby_trial_start(puppet.global_position)
			if is_instance_valid(trial_node):
				trial_node.start_trial()
				return
			if not hub.rpg.nearby_contact(puppet.global_position).is_empty():
				hub.interact_street(puppet)
				return
		if near_cafe_portal():
			GameSession.enter_cafe_interior(CAFE_RETURN_POS)
		elif near_station_portal():
			if is_instance_valid(hub):
				hub.open_map(puppet)
		elif is_instance_valid(hub):
			hub.interact_street(puppet)
		return
	detail_seen = detail_seen or at_notice
	reading = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dialogue_focus_point = NOTICE_POINT if at_notice else ASSISTANT_POINT
	district_hud.hide()
	conversation_layer = Control.new()
	conversation_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	panels.add_child(conversation_layer)
	conversation_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stage := DialogueStage.new()
	var use_live: bool = GameSession.display_settings.live_dialogue
	if use_live:
		hub.street_population.dialogue_focus = dialogue_focus_point
		if at_assistant:
			for route: Dictionary in hub.street_population.routes:
				if route["a"] == ASSISTANT_POINT:
					hub.street_population.dialogue_actor = route["figure"]
					break
	stage.setup(conversation_layer, null if use_live else ArtLib.get_scene_backdrop("city"))
	dialogue = UI.glass(conversation_layer, Rect2(148, 528, 984, 154), true, 18)
	var dialogue_id := "city_street_notice" if at_notice else "city_street_assistant"
	var entry := story.get_dialogue_by_id(dialogue_id)
	var line_data: Dictionary = entry.get("lines", [{}])[0] if not entry.is_empty() else {}
	GameSession.record_public_conversation([line_data], GameSession.public_story_day())
	var speaker := str(line_data.get("speaker", "久世律" if at_notice else "相原 · 实验助手"))
	var remark := str(line_data.get("text", ""))
	if not at_notice:
		stage.present(0, ArtLib.get_portrait_by_name("kuse_ritsu_casual_neutral.png"), 0.62)
	stage.show_speaker(speaker, ArtLib.get_portrait_for_line(speaker, remark))
	UI.porcelain_label(dialogue, speaker, Rect2(26, 13, 710, 25), 17)
	var line := UI.porcelain_label(dialogue, remark, Rect2(26, 43, 906, 64), 21)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_button = UI.glass_button(dialogue, "继续  " + _interact_prompt_key(), Rect2(806, 109, 148, 33), close_conversation, true)
	dialogue_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(hub):
		hub.note_input(event)
		if hub.handle_walkman_input(event):
			get_viewport().set_input_as_handled()
			return
		if hub.handle_street_dialogue_input(event):
			get_viewport().set_input_as_handled()
			return
		if hub.rpg.handle_input(event, puppet, not combat_active and not reading and not is_instance_valid(menu_layer) and not hub.is_map_open() and not is_instance_valid(hub.save_panel) and not is_instance_valid(ai_settings_panel)):
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(rebind_panel) or is_instance_valid(ai_settings_panel) or (is_instance_valid(hub) and is_instance_valid(hub.save_panel)):
		return
	if is_instance_valid(settings_panel):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			settings_panel.close()
			settings_panel = null
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(settings_sub_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close_settings_sub_menu()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed and not reading and not is_instance_valid(menu_layer) else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not reading and not is_instance_valid(menu_layer):
		yaw = wrapf(yaw - event.relative.x * 0.004, -PI, PI)
		pitch = clampf(pitch + event.relative.y * 0.0024, 0.20, 0.88)

	if event.is_action_pressed("toggle_fullscreen"):
		GameSession.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(hub) and hub.is_map_open():
		if event.is_action_pressed("open_map") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			hub.close_map()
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

	if not combat_active and event.is_action_pressed("open_map"):
		if is_instance_valid(hub):
			hub.open_map(puppet)
		get_viewport().set_input_as_handled()
		return

	if combat_active:
		if event.is_action_pressed("attack_light"):
			puppet.request_attack(false)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("attack_heavy"):
			puppet.request_attack(true)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("lock_on"):
			lock_controller.toggle_lock(yaw)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("cycle_lock"):
			lock_controller.cycle_lock(yaw)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("dash"):
			puppet.request_dash()
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("jump"):
			puppet.request_jump()
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("style_unarmed"):
			puppet.switch_style(0)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("style_staff"):
			puppet.switch_style(1)
			get_viewport().set_input_as_handled()
			return

	if not combat_active and event.is_action_pressed("jump"):
		puppet.request_jump()
		get_viewport().set_input_as_handled()
	elif not combat_active and event.is_action_pressed("dash") and not puppet.is_on_floor():
		puppet.request_dash()
		get_viewport().set_input_as_handled()
	elif not combat_active and (event.is_action_pressed("interact") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A and (near_notice() or near_assistant()))):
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

func near_notice() -> bool:
	return puppet.position.distance_squared_to(NOTICE_POINT) < 8.0

func near_assistant() -> bool:
	return puppet.position.distance_squared_to(ASSISTANT_POINT) < 4.4 and GameSession.appointment_phase("aihara") != "due"

func near_residence_portal() -> bool:
	return puppet.position.distance_squared_to(GameSession.HOME_ENTRANCE) < 2.1

func near_cafe_portal() -> bool:
	return puppet.position.distance_squared_to(CAFE_PORTAL) < 4.4

func near_station_portal() -> bool:
	return puppet.position.distance_squared_to(STATION_PORTAL) < 6.2

func blocked(point: Vector3) -> bool:
	if point.z > 14.3 or point.z < -43.0 or point.x < -11.35 or point.x > 10.0:
		return true
	if Rect2(-7.84, -20.2, 2.9, 9.1).has_point(Vector2(point.x, point.z)):
		return true
	for xz in [Vector2(2.65, 8.5), Vector2(3.1, -9.5), Vector2(2.75, -25.4), Vector2(-10.3, 1.4), Vector2(-10.5, -21.0), Vector2(4.0, -16.75), Vector2(NOTICE_POINT.x, NOTICE_POINT.z)]:
		if Vector2(point.x, point.z).distance_squared_to(xz) < 0.58:
			return true
	return false

func _make_combat_bar(area: Rect2, fill_color: Color, parent: Control) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = area.position
	bar.size = area.size
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UI.style(Color("2e3e4a"), Color("2e3e4a"), 4))
	bar.add_theme_stylebox_override("fill", UI.style(fill_color, fill_color, 4))
	parent.add_child(bar)
	return bar

func build_combat_hud() -> void:
	destroy_combat_hud()
	combat_shown_hp = -1
	combat_shown_style = -1
	combat_shown_count = -1
	combat_shown_target_id = -1
	combat_hud = Control.new()
	combat_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panels.add_child(combat_hud)

	var top_card := panel(Rect2(436, 27, 408, 92), "142431e8", "8caaa76b", combat_hud)
	caption(active_combat_title, Rect2(16, 10, 180, 24), 16, UI.MINT, top_card)
	combat_objective_label = caption("", Rect2(204, 10, 188, 24), 14, TINT, top_card)
	combat_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combat_target_label = caption("", Rect2(16, 38, 376, 22), 14, UI.MUTED, top_card)
	combat_target_bar = _make_combat_bar(Rect2(452, 95, 376, 10), UI.AMBER, combat_hud)
	combat_target_bar.hide()

	var self_card := panel(Rect2(26, 544, 290, 92), "142431e8", "8caaa76b", combat_hud)
	caption("久世律", Rect2(16, 10, 100, 24), 16, TINT, self_card)
	combat_hp_label = caption("", Rect2(150, 10, 124, 24), 13, UI.MUTED, self_card)
	combat_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combat_hp_bar = _make_combat_bar(Rect2(42, 588, 258, 13), UI.MINT, combat_hud)
	combat_style_label = caption("", Rect2(16, 61, 140, 22), 14, UI.MINT, self_card)
	combat_combo_label = caption("", Rect2(160, 61, 114, 22), 13, UI.MUTED, self_card)
	combat_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	combat_flash_label = caption("", Rect2(416, 560, 448, 34), 20, UI.AMBER, combat_hud)
	combat_flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combat_follow_label = caption("", Rect2(416, 598, 448, 26), 15, UI.MINT, combat_hud)
	combat_follow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	update_combat_hud()

func destroy_combat_hud() -> void:
	if is_instance_valid(combat_hud):
		combat_hud.queue_free()
		combat_hud = null
	combat_objective_label = null
	combat_target_label = null
	combat_target_bar = null
	combat_hp_bar = null
	combat_hp_label = null
	combat_style_label = null
	combat_combo_label = null
	combat_flash_label = null
	combat_follow_label = null

func show_combat_message(text: String) -> void:
	if is_instance_valid(combat_flash_label):
		combat_flash_label.text = text
		combat_message_time = 1.2

func active_practice_count() -> int:
	var count := 0
	for guard in combat_opponents:
		if is_instance_valid(guard) and guard.active:
			count += 1
	return count

func update_combat_hud() -> void:
	if not is_instance_valid(combat_hud):
		return
	combat_objective_label.text = "剩余教官 %d 名" % active_practice_count()
	if combat_shown_hp != puppet.health:
		combat_shown_hp = puppet.health
		combat_hp_bar.max_value = puppet.MAX_HEALTH
		combat_hp_bar.value = combat_shown_hp
		combat_hp_label.text = "%d / %d" % [combat_shown_hp, puppet.MAX_HEALTH]
	if combat_shown_style != puppet.style or combat_shown_count != hit_count:
		combat_shown_style = puppet.style
		combat_shown_count = hit_count
		combat_style_label.text = "流派  " + StyleBook.STYLES[combat_shown_style]
		combat_combo_label.text = ("命中 %d 连" % hit_count) if hit_count > 0 else ("徒手快攻" if combat_shown_style == 0 else "短杖强攻")
	var cue: String = puppet.follow_up_hint()
	if combat_follow_label.text != cue:
		combat_follow_label.text = cue
	var current_locked := lock_controller.locked
	var target_id := current_locked.get_instance_id() if is_instance_valid(current_locked) else 0
	if target_id != combat_shown_target_id:
		combat_shown_target_id = target_id
		combat_target_bar.visible = target_id != 0
		if target_id != 0:
			var label_role := "重型体能教官" if current_locked.behavior == Opponent.GUARD else "机动体能教官"
			combat_target_label.text = "锁定  /  " + label_role
		else:
			combat_target_label.text = "%s  锁定战术体能教官" % GameSession.input.get_action_hint("lock_on", "", true)
	if target_id != 0 and is_instance_valid(current_locked):
		combat_target_bar.max_value = current_locked.maximum
		combat_target_bar.value = current_locked.health

func start_street_spar(location: Vector3, title: String, health: int, role: String) -> bool:
	if combat_active:
		return false
	var toward := puppet.global_position - location
	toward.y = 0.0
	_begin_open_combat("street_event", title, null, Rect2(Vector2(location.x, location.z) - Vector2(3, 3), Vector2(6, 6)), -4.0, [
		{"pos": location + Vector3.UP * 0.06, "behavior": Opponent.STRIKER,
		"heading": toward.normalized() if toward.length_squared() > 0.01 else Vector3.BACK, "health": health, "street_role": role},
	])
	return true

func start_hostile_ambush(location: Vector3, title: String, health: int, role: String, enemy_name: String = "") -> bool:
	if combat_active or reading:
		return false
	var toward := puppet.global_position - location
	toward.y = 0.0
	var half := float(hub.half_extent) - 4.0 if is_instance_valid(hub) else 110.0
	_begin_open_combat("hostile_ambush", title, null, Rect2(-half, -half, half * 2.0, half * 2.0), -4.0, [
		{"pos": location + Vector3.UP * 0.06, "behavior": Opponent.STRIKER,
		"heading": toward.normalized() if toward.length_squared() > 0.01 else Vector3.BACK, "health": health, "street_role": role, "custom_name": enemy_name},
	])
	return combat_active

func cancel_street_spar() -> void:
	if active_combat_zone == "street_event":
		end_practice_combat(false)

func _begin_open_combat(zone: String, title: String, marker: Node3D, bounds: Rect2, fall_y: float, specs: Array) -> void:
	if combat_active:
		return
	active_combat_zone = zone
	active_combat_title = title if not title.is_empty() else "街头遭遇战"
	combat_active = true
	GameSession.audio.set_combat(self, true)
	hit_count = 0
	hit_clock = 0.0
	combat_message_time = 0.0
	puppet.health = puppet.MAX_HEALTH
	puppet.sprint_held = false
	puppet.set_mode(PlayerScript.Mode.COMBAT)
	if is_instance_valid(marker):
		marker.hide()
	for spec in specs:
		if spec.has("street_role"):
			var pooled: CharacterBody3D = hub.street_spar
			if not pooled.attack_landed.is_connected(enemy_strike):
				pooled.attack_landed.connect(enemy_strike)
				pooled.defeated.connect(enemy_down)
			pooled.activate(spec["pos"], spec["heading"], spec["health"], spec["street_role"], puppet, bounds, str(spec.get("custom_name", "")))
			combat_opponents.append(pooled)
			continue
		var guard := Opponent.new()
		guard.position = spec["pos"]
		guard.behavior = int(spec["behavior"])
		guard.custom_max_health = int(spec.get("health", 0))
		guard.heading = spec["heading"]
		guard.destination = puppet
		guard.engaged = true
		guard.fall_y_threshold = fall_y
		guard.configure_bounds(true, bounds)
		guard.attack_landed.connect(enemy_strike)
		guard.defeated.connect(enemy_down)
		add_child(guard)
		guard.reset_physics_interpolation()
		combat_opponents.append(guard)

	lock_controller.configure(puppet, camera, combat_opponents)
	lock_controller.set_lock(null)
	build_combat_hud()
	refresh_hints()
	show_combat_message(title + "开始")

func end_practice_combat(cleared: bool) -> void:
	if not combat_active:
		return
	combat_active = false
	GameSession.audio.set_combat(self, false)
	if perfect_dodge_active:
		perfect_dodge_active = false
		Engine.time_scale = 1.0
	hit_count = 0
	hit_clock = 0.0
	lock_controller.set_lock(null)
	var is_ambush := active_combat_zone == "hostile_ambush"
	var pooled_fight := active_combat_zone == "street_event" or is_ambush
	for guard in combat_opponents:
		if is_instance_valid(guard):
			if pooled_fight:
				hub.street_spar.recycle()
			else:
				guard.queue_free()
	combat_opponents.clear()
	lock_controller.targets = combat_opponents
	destroy_combat_hud()
	if is_ambush and is_instance_valid(hub) and is_instance_valid(hub.hostility):
		hub.hostility.finish_ambush(cleared, puppet)
	puppet.controls_enabled = true
	puppet.health = puppet.MAX_HEALTH
	puppet.set_mode(PlayerScript.Mode.ROAM)
	refresh_hints()
	if active_combat_zone == "street_event":
		hub.street_events.finish_spar(cleared)
	elif not is_ambush and is_instance_valid(detail):
		hub.show_toast("战斗结束 · 已恢复自由漫游" if cleared else "战斗中止 · 已恢复自由漫游")

func terrain_blocks(from: Vector3, to: Vector3) -> bool:
	terrain_trace.from = from + Vector3.UP * 0.87
	terrain_trace.to = to + Vector3.UP * 0.87
	return not get_world_3d().direct_space_state.intersect_ray(terrain_trace).is_empty()

func resolve_swing(move: Dictionary, direction: Vector3) -> void:
	if not combat_active:
		return
	var center := puppet.global_position
	var hit := 0
	var blocked_by_wall := false
	for guard in combat_opponents:
		if not is_instance_valid(guard) or not guard.active:
			continue
		var offset := guard.global_position - center
		if absf(offset.y) > 1.55:
			continue
		offset.y = 0.0
		var distance := offset.length()
		if distance <= float(move["reach"]) and (distance < 0.48 or direction.dot(offset.normalized()) >= float(move["arc"])):
			if terrain_blocks(center, guard.global_position):
				blocked_by_wall = true
				continue
			var push_direction := offset.normalized() if move.get("dive", false) and distance > 0.03 else direction
			var hit_move := move
			if puppet.perfect_counter_ready:
				puppet.perfect_counter_ready = false
				hit_move = move.duplicate(true)
				hit_move["damage"] = int(round(float(move["damage"]) * 1.4))
				hit_move["posture"] = float(move.get("posture", 16.0)) + 25.0
			var hp_pre: int = guard.health
			guard.hurt(hit_move, push_direction)
			sound.play_impact_outcome(guard.last_hit_outcome, guard.global_position + Vector3.UP)
			var dealt: int = maxi(0, hp_pre - guard.health)
			hit += 1
			effects.pulse(guard.global_position + Vector3.UP, "contact", 0.41 if float(move["push"]) > 2.0 else 0.23)
			if is_instance_valid(damage_numbers):
				damage_numbers.spawn(guard.global_position + Vector3.UP * 1.45, "-%d" % dealt, "break" if float(move["push"]) > 2.0 else "normal")
	if hit > 0:
		if move.get("jump_cancel", false):
			puppet.offer_jump_cancel()
		hit_count += hit
		hit_clock = 1.6
		puppet.hitstop = float(move["stop"])
		shake = 0.115 if float(move["push"]) > 2.0 or move.get("dive", false) else 0.061
		if is_instance_valid(camera) and (float(move["push"]) > 2.0 or move.get("dive", false)):
			camera.kick_fov(3.0)
		sound.play_effect("heavy" if shake > 0.10 else "light", center + direction)
	elif blocked_by_wall:
		show_combat_message("障碍挡住了攻击")
	effects.slash(center, direction, float(move["reach"]), hit > 0)

func enemy_strike(guard: CharacterBody3D, damage: int) -> void:
	if not combat_active or not is_instance_valid(guard):
		return
	if not guard.warns_at(puppet.global_position) or terrain_blocks(guard.global_position, puppet.global_position):
		return
	var offset := puppet.global_position - guard.global_position
	offset.y = 0.0
	if not puppet.take_damage(damage, offset.normalized()) and puppet.is_evading():
		puppet.perfect_counter_ready = true
		if not override_control:
			perfect_dodge_active = true
			perfect_dodge_timer = 0.24
			Engine.time_scale = 0.38
		GameSession.audio.play_perfect_dodge()
		if is_instance_valid(camera):
			camera.kick_fov(-4.8)
		if is_instance_valid(damage_numbers):
			damage_numbers.spawn(puppet.global_position + Vector3.UP * 1.6, "极限闪避！", "perfect")
		show_combat_message("闪避成功")

func player_hit(damage: int) -> void:
	if not combat_active:
		return
	shake = 0.13
	hit_count = 0
	sound.play_effect("hurt", puppet.global_position)
	if is_instance_valid(damage_numbers):
		damage_numbers.spawn(puppet.global_position + Vector3.UP * 1.45, "-%d" % damage, "hurt")
	if puppet.health <= 0:
		end_practice_combat(false)

func enemy_down(guard: CharacterBody3D) -> void:
	if not combat_active:
		return
	lock_controller.on_target_defeated(guard)
	if active_practice_count() == 0:
		end_practice_combat(true)

func dash_effect(direction: Vector3, airborne: bool) -> void:
	sound.play_effect("air", puppet.global_position)
	if combat_active:
		show_combat_message("空气爆发" if airborne else "闪避")
	for i in range(4 if airborne else 2):
		var trail := puppet.global_position - direction * i * 0.38
		trail.y += 0.8 - i * 0.082
		effects.pulse(trail, "air" if airborne else "dash", 0.44 - i * 0.078)

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(puppet) or not is_instance_valid(camera):
		return
	camera.sample_collision(puppet.global_position + Vector3.UP * 1.25, yaw, pitch)
	var blocked_ui: bool = reading or is_instance_valid(menu_layer) or (is_instance_valid(hub) and bool(hub.is_modal_open()))
	if motion != Vector3.ZERO:
		puppet.desire = motion
		puppet.sprint_held = false
	elif blocked_ui:
		puppet.desire = Vector3.ZERO
		puppet.sprint_held = false
	elif not override_control:
		var move_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		puppet.desire = Vector3(move_vec.x, 0.0, move_vec.y).rotated(Vector3.UP, yaw)
		puppet.sprint_held = Input.is_action_pressed("dash") and not combat_active

	if not combat_active and not blocked_ui and is_instance_valid(hub):
		hub.physics_tick(puppet, sound, camera, _delta)

	if combat_active:
		var preparing := false
		for guard in combat_opponents:
			if is_instance_valid(guard) and guard.active and guard.engaged and guard.prep > 0.0:
				preparing = true
		for guard in combat_opponents:
			if is_instance_valid(guard):
				guard.can_start = guard.engaged and (not preparing or guard.prep > 0.0)

func update_camera(delta: float, snap: bool = false) -> void:
	if not is_instance_valid(puppet) or not is_instance_valid(camera):
		return
	var fighter_origin := puppet.global_position if snap else puppet.get_global_transform_interpolated().origin
	var anchor := fighter_origin + Vector3.UP * 1.25
	var focus := anchor
	if combat_active:
		var cam_track := lock_controller.update_camera_tracking(
			anchor,
			fighter_origin,
			yaw,
			delta,
			snap,
			Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or manual_camera,
			true
		)
		yaw = cam_track["yaw"]
		focus = cam_track["focus"]
	shake = maxf(0.0, shake - delta * 1.9)
	var use_dialogue_camera: bool = is_instance_valid(conversation_layer) and GameSession.display_settings.live_dialogue
	dialogue_cam_blend = lerpf(dialogue_cam_blend, 1.0 if use_dialogue_camera else 0.0, 1.0 if snap else (1.0 - exp(-delta * 8.0)))
	camera.follow(anchor, focus, yaw, pitch, shake, delta)
	if dialogue_cam_blend > 0.01:
		var mid := (fighter_origin + dialogue_focus_point) * 0.5 + Vector3.UP * 1.32
		var side_dir := (dialogue_focus_point - fighter_origin)
		side_dir.y = 0.0
		var direction := side_dir.normalized() if side_dir.length_squared() > 0.04 else Vector3.FORWARD
		var cam_side := direction.cross(Vector3.UP)
		if cam_side.x > 0.0:
			cam_side = -cam_side
		var shot := mid + cam_side * 2.35 + Vector3.UP * 0.31 - direction * 0.85
		shot.x = minf(shot.x, 9.85)
		camera.global_position = camera.global_position.lerp(shot, dialogue_cam_blend)
		focus = focus.lerp(mid, dialogue_cam_blend)
		camera.look_at(focus, Vector3.UP)
	if not is_instance_valid(hub) or not hub.update_street_camera(camera, fighter_origin, focus, delta):
		DialogueCamera.update(dialogue_lens, camera, focus, dialogue_cam_blend, 0.75)

func _process(delta: float) -> void:
	elapsed += delta
	if perfect_dodge_active:
		var real_dt := delta / maxf(Engine.time_scale, 0.05)
		perfect_dodge_timer = maxf(0.0, perfect_dodge_timer - real_dt)
		if perfect_dodge_timer <= 0.0:
			perfect_dodge_active = false
			Engine.time_scale = 1.0
	var cam_vec := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	manual_camera = cam_vec.length_squared() > 0.01
	var blocked_ui: bool = reading or is_instance_valid(menu_layer) or (is_instance_valid(hub) and bool(hub.is_modal_open()))
	if not blocked_ui and cam_vec.length_squared() > 0.0:
		yaw = wrapf(yaw - cam_vec.x * 2.5 * delta, -PI, PI)
		pitch = clampf(pitch + cam_vec.y * 1.45 * delta, 0.20, 0.88)
	update_camera(delta)
	pivot.position = puppet.position + Vector3(0, 1.07, 0)
	pivot.rotation.y = yaw
	elevated_train.position.x = fposmod(elapsed * 5.3 + 12.0, 63.0) - 24.0
	if GameSession.audio.is_audio_active():
		var train_at := elevated_train.global_position
		var in_range := train_at.distance_squared_to(puppet.global_position) < 24.0 * 24.0
		GameSession.audio.update_rail_pass(train_at, in_range, in_range and not train_was_audible)
		train_was_audible = in_range
	street_bus.position.z = fposmod(-elapsed * 3.1 + 27.0, 75.0) - 37.0
	if is_instance_valid(hub):
		if is_instance_valid(conversation_layer):
			hub.street_population.dialogue_camera = camera.global_position
		hub.tick(delta, puppet.global_position, yaw, sound, camera, not blocked_ui and not combat_active)
	if combat_active:
		hit_clock = maxf(0.0, hit_clock - delta)
		combat_message_time = maxf(0.0, combat_message_time - delta)
		if hit_clock == 0.0:
			hit_count = 0
		if combat_message_time == 0.0 and is_instance_valid(combat_flash_label):
			combat_flash_label.text = ""
		update_combat_hud()
	var prompt_label := ""
	if not combat_active and not blocked_ui:
		var near_trial: Node3D = hub.nearby_trial_start(puppet.global_position)
		if is_instance_valid(near_trial):
			prompt_label = "开启限时试跑 · " + str(near_trial.trial_title)
		elif near_notice():
			prompt_label = "查看大霸星祭通告"
		elif near_assistant():
			prompt_label = "和相原聊聊"
		elif near_residence_portal():
			prompt_label = "进入二日庭公寓"
		elif not hub.rpg.nearby_contact(puppet.global_position).is_empty():
			prompt_label = hub.street_prompt(puppet.global_position)
		elif near_cafe_portal():
			prompt_label = "进入家庭餐厅"
		elif near_station_portal():
			prompt_label = "二日站 · 电车与锚点"
		else:
			prompt_label = hub.street_prompt(puppet.global_position)
	hub.update_exploration_ui(delta, puppet.desire.length_squared() > 0.01 or manual_camera, footer_plate, preview, action, prompt_label, _interact_prompt_key() if not prompt_label.is_empty() else "")

func grab(tag: String) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(capture_dir.path_join(tag + ".png"))

func benchmark() -> void:
	var synchronize := "--synced" in OS.get_cmdline_user_args()
	if not synchronize:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if not capture_dir.is_empty():
		hub.set_weather("clear", false)
	await get_tree().create_timer(4.8 if not capture_dir.is_empty() else 2.5).timeout
	await grab("district-entry")
	if not capture_dir.is_empty():
		hub.set_weather("rain", false)
		await get_tree().create_timer(1.4).timeout
		await grab("district-rain")
		hub.open_map(puppet)
		await get_tree().create_timer(0.3).timeout
		await grab("district-weather-map")
		hub.close_map()
		hub.set_weather("clear", false)
		await get_tree().create_timer(0.95).timeout
		puppet.position = NOTICE_POINT + Vector3(0.92, 0, 0.97)
		pivot.position = puppet.position + Vector3(0, 1.07, 0)
		puppet.reset_physics_interpolation()
		pivot.reset_physics_interpolation()
		interact()
		await get_tree().create_timer(0.5).timeout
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
	if not capture_dir.is_empty():
		puppet.recover_platform(Vector3(5.58, 0.04, -17.0))
		pitch = 0.23
		await get_tree().create_timer(0.35).timeout
	await grab("district-station")
	frames.sort()
	var result := {"gpu": RenderingServer.get_video_adapter_name(), "width": resolution.x, "height": resolution.y, "fps": snappedf(frames.size() * 1000000.0 / (last - start), 0.01), "p95_ms": frames[ceili(frames.size() * 0.95) - 1], "p99_ms": frames[ceili(frames.size() * 0.99) - 1]}
	print("DISTRICT_BENCHMARK " + JSON.stringify(result))
	get_tree().quit()
