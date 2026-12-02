extends Node3D

const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")

const PlayerScene := preload("res://act/player.tscn")
const PlayerScript := preload("res://act/fighter.gd")
const ChaseCamera := preload("res://act/chase_camera.gd")
const Sound := preload("res://act/sound.gd")
const StoryRuntime := preload("res://story_runtime.gd")
const UI := preload("res://interface.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const CC0 := preload("res://world/cc0_materials.gd")
const WorldRegistry := preload("res://world/world_registry.gd")
const D7RenderLook := preload("res://world/d7_render_look.gd")
const D7CafeWindow := preload("res://world/d7_cafe_window.gdshader")
const DialogueCamera := preload("res://dialogue_camera.gd")
const CafeChair := preload("res://art/city/cafe_chair.glb")
const CafeCounterService := preload("res://art/city/cafe_counter_service.glb")
const AiharaCafeMotion := preload("res://art/render/aihara_cafe.tres")
const AIHARA_CAFE_LIBRARY := &"CafeAihara"
const CafeCampus := preload("res://art/textures/cafe_campus_skyline.svg")
const CAFE_SKIES := {
	"day": preload("res://art/textures/anime_sky_day.png"),
	"evening": preload("res://art/textures/anime_sky_evening.png"),
	"night": preload("res://art/textures/anime_sky_night.png"),
}
const StreetPopulation := preload("res://world/street_population.gd")
const DisplaySettingsPanel := preload("res://display_settings_panel.gd")
const RebindPanel := preload("res://rebind_panel.gd")
const AiSettingsPanel := preload("res://world/ai_settings_panel.gd")
const BondPanel := preload("res://world/bond_panel.gd")
const Bonds := preload("res://world/bond_manager.gd")
const CafeMenuPanel := preload("res://world/cafe_menu_panel.gd")
const Appointments := preload("res://world/appointments.gd")
const CastAvatarLoader := preload("res://world/cast_avatar_loader.gd")
const StreetDialogue := preload("res://world/street_dialogue.gd")
const Art := preload("res://art_library.gd")
const CityLife := preload("res://world/city_life.gd")

const COUNTER_POINT := Vector3(0.0, 0.0, -2.0)
const WINDOW_SEAT_POINT := Vector3(3.0, 0.0, 1.8)
const EXIT_POINT := Vector3(0.0, 0.0, 4.1)
const APPOINTMENT_GUEST := "aihara"
const APPOINTMENT_FOV := 47.0
const APPOINTMENT_CAMERA_SPEED := 8.0
const APPOINTMENT_PORTRAITS: Array[Rect2] = [Rect2(20, 198, 298, 428), Rect2(962, 198, 298, 428)]

var art: Node3D
var colliders_root: Node3D
var puppet: CharacterBody3D
var camera: Camera3D
var sound: Node3D
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var pendant_lights: Array[OmniLight3D] = []
var window_materials: Array[StandardMaterial3D] = []
var window_look: ShaderMaterial
var story := StoryRuntime.new()

var font: SystemFont
var panels: Control
var hud: Control
var time_label: Label
var balance_label: Label
var toast_panel: Panel
var toast_label: Label
var toast_timer := 0.0
var preview: Panel
var action_label: Label
var footer_hint: Label

var appointment_guest: Node3D
var appointment_marker: Label3D
var appointment_position := Vector3.ZERO
var appointment_dialogue: StreetDialogue
var appointment_has_refined_motion := false
var appointment_lens: CameraAttributesPractical
var appointment_camera_weight := 0.0
var appointment_shot := Transform3D.IDENTITY
var appointment_focus := Vector3.ZERO
var active_modal_layer: ColorRect
var active_modal_kind := ""
var menu_panel: Panel
var rest_panel: Panel
var bond_panel: Panel
var pause_layer: ColorRect
var settings_sub_layer: ColorRect
var settings_panel: Control
var rebind_panel: Control
var ai_settings_panel: Control

var yaw := 0.0
var pitch := 0.24
var override_control := false
var current_time_slot := "day"
var _materials := {}
var _meshes := {}

func _ready() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	current_time_slot = GameSession.open_world_time_slot if not GameSession.open_world_time_slot.is_empty() else "day"
	_build_environment()
	_build_interior()
	_spawn_player()
	_build_hud()
	_build_appointment_guest()
	_apply_time_lighting(current_time_slot)
	GameSession.bond_feedback.connect(show_toast)
	GameSession.trade_updated.connect(_refresh_hud_stats)
	GameSession.audio.set_open_world_time(self, current_time_slot)

func _exit_tree() -> void:
	if GameSession.bond_feedback.is_connected(show_toast):
		GameSession.bond_feedback.disconnect(show_toast)
	if GameSession.trade_updated.is_connected(_refresh_hud_stats):
		GameSession.trade_updated.disconnect(_refresh_hud_stats)

func _mat(hex: String, rough: float = 0.78, metal: float = 0.0, flame: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s:%.2f:%.2f:%.2f:%.2f" % [hex, rough, metal, flame, alpha]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		var c := Color(hex)
		c.a = alpha
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		if alpha < 0.99:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if flame > 0.0:
			m.emission_enabled = true
			m.emission = Color(hex)
			m.emission_energy_multiplier = flame
		_materials[key] = m
	return _materials[key]

func _box_mesh() -> BoxMesh:
	if not _meshes.has("box"):
		_meshes["box"] = BoxMesh.new()
	return _meshes["box"]

func _cyl_mesh() -> CylinderMesh:
	if not _meshes.has("cyl"):
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.5
		cyl.bottom_radius = 0.5
		cyl.height = 1.0
		cyl.radial_segments = 14
		_meshes["cyl"] = cyl
	return _meshes["cyl"]

func _cone_mesh() -> CylinderMesh:
	if not _meshes.has("cone"):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.16
		cone.bottom_radius = 0.5
		cone.height = 1.0
		cone.radial_segments = 14
		_meshes["cone"] = cone
	return _meshes["cone"]

func _part(pos: Vector3, sz: Vector3, mat: Material, shape_kind: String = "box", shadow: bool = true) -> MeshInstance3D:
	var mesh_node := MeshInstance3D.new()
	match shape_kind:
		"cyl":
			mesh_node.mesh = _cyl_mesh()
		"cone":
			mesh_node.mesh = _cone_mesh()
		_:
			mesh_node.mesh = _box_mesh()
	mesh_node.position = pos
	mesh_node.scale = sz
	mesh_node.material_override = mat
	if not shadow:
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(mesh_node)
	return mesh_node

func _solid_box(center: Vector3, sz: Vector3, mat: Material = null, shadow: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	body.add_child(cs)
	colliders_root.add_child(body)
	if mat != null:
		_part(center, sz, mat, "box", shadow)
	return body

func _label3d(text: String, pos: Vector3, rot_y: float, px_width: float, color: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = text
	lbl.font_size = 76
	lbl.pixel_size = px_width / 76.0
	lbl.outline_size = 4
	lbl.outline_modulate = Color("2a211bd0")
	lbl.modulate = color
	lbl.position = pos
	lbl.rotation.y = rot_y
	art.add_child(lbl)

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("d8e9f2")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe6c9")
	env.ambient_light_energy = 0.72
	WorldRegistry.apply_realtime_quality(env, current_time_slot)
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-28, 72, 0)
	sun_light.light_color = Color("fff0d6")
	sun_light.light_energy = 1.25
	sun_light.shadow_enabled = true
	WorldRegistry.apply_sun_quality(sun_light)
	add_child(sun_light)

func _build_interior() -> void:
	art = Node3D.new()
	art.name = "CafeMeshes"
	add_child(art)
	colliders_root = Node3D.new()
	colliders_root.name = "CafeColliders"
	add_child(colliders_root)

	var wood_floor := Surfaces.pbr("wood", Color("e4c79c"), 0.36)
	var walnut := CC0.make_pbr_material("wood", Color("6e4b36"), Vector3.ONE * 0.42, 0.56)
	var oak := CC0.make_pbr_material("wood", Color("c99968"), Vector3.ONE * 0.36, 0.52)
	var cream_wall := CC0.make_pbr_material("plaster", Color("f7efe2"), Vector3.ONE * 0.25, 0.84)
	var marble := _mat("f5f0e8", 0.32, 0.04)
	var leather := _mat("b86f54", 0.62)
	var seat_cushion := _mat("5f8b80", 0.74)
	var chrome := _mat("cfd8dc", 0.28, 0.72)
	var brass := _mat("d6ad6e", 0.36, 0.55)
	var glass_pane := _mat("d4eef8", 0.14, 0.1, 0.0, 0.42)
	var refined := D7RenderLook.enabled()
	if refined:
		wood_floor = Surfaces.pbr("paver", Color("758480"), 0.33)
		walnut = CC0.make_pbr_material("wood", Color("403c35"), Vector3.ONE * 0.42, 0.66)
		oak = CC0.make_pbr_material("wood", Color("92806b"), Vector3.ONE * 0.36, 0.62)
		cream_wall = CC0.make_pbr_material("plaster", Color("e3edec"), Vector3.ONE * 0.25, 0.87)
		leather = _mat("426766", 0.78)
		seat_cushion = _mat("749790", 0.83)
	var paneling := _mat("859f97", 0.82) if refined else walnut

	# Room shell + solid floor/wall/ceiling colliders
	_solid_box(Vector3(0.0, -0.15, 0.0), Vector3(13.4, 0.3, 10.2), wood_floor, false)
	_solid_box(Vector3(0.0, 4.05, 0.0), Vector3(13.4, 0.3, 10.2), cream_wall, false)
	_solid_box(Vector3(0.0, 1.95, -4.95), Vector3(13.4, 4.2, 0.3), cream_wall, false)
	_solid_box(Vector3(0.0, 1.95, 4.95), Vector3(13.4, 4.2, 0.3), cream_wall, false)
	_solid_box(Vector3(-6.65, 1.95, 0.0), Vector3(0.3, 4.2, 10.0), cream_wall, false)
	_solid_box(Vector3(6.65, 1.95, 0.0), Vector3(0.3, 4.2, 10.0), cream_wall, false)

	# Wainscoting & ceiling beams
	_part(Vector3(0.0, 0.52, -4.77), Vector3(12.9, 1.04, 0.08), paneling, "box", false)
	_part(Vector3(-6.47, 0.52, 0.0), Vector3(0.08, 1.04, 9.6), paneling, "box", false)
	_part(Vector3(6.47, 0.52, -3.55), Vector3(0.08, 1.04, 2.5), paneling, "box", false)
	_part(Vector3(6.47, 0.52, 3.8), Vector3(0.08, 1.04, 2.0), paneling, "box", false)
	if refined:
		_part(Vector3(0.0, 1.02, -4.71), Vector3(12.90, 0.075, 0.07), walnut, "box", false)
		_part(Vector3(-6.41, 1.02, 0.0), Vector3(0.07, 0.075, 9.60), walnut, "box", false)
	for bz in [-3.0, -0.4, 2.2]:
		_part(Vector3(0.0, 3.82, bz), Vector3(12.9, 0.16, 0.24), walnut, "box", false)

	# Sunlit windows on East wall + flanking South door
	var win_mat := _mat("d6f0ff", 0.2, 0.0, 0.82)
	window_materials.append(win_mat)
	var pane: Material = win_mat
	if refined:
		window_look = ShaderMaterial.new()
		window_look.shader = D7CafeWindow
		window_look.set_shader_parameter("horizon", CAFE_SKIES[current_time_slot])
		window_look.set_shader_parameter("campus_silhouette", CafeCampus)
		pane = window_look
	for wz in [-1.1, 1.65]:
		_part(Vector3(6.45, 1.85, wz), Vector3(0.08, 2.15, 2.1), pane, "box", false)
		if refined:
			for dz: float in [-1.02, 0.0, 1.02]:
				_part(Vector3(6.39, 1.85, wz + dz), Vector3(0.11, 2.12, 0.042), walnut, "box", false)
		_part(Vector3(6.41, 0.74, wz), Vector3(0.18, 0.08, 2.24), walnut, "box", false)
		_part(Vector3(6.41, 2.95, wz), Vector3(0.18, 0.08, 2.24), walnut, "box", false)
	for sx in [-3.6, 3.6]:
		_part(Vector3(sx, 1.85, 4.76), Vector3(2.4, 2.05, 0.08), pane, "box", false)
		if refined:
			for dx: float in [-1.17, 0.0, 1.17]:
				_part(Vector3(sx + dx, 1.85, 4.70), Vector3(0.042, 2.02, 0.11), walnut, "box", false)
		_part(Vector3(sx, 0.80, 4.72), Vector3(2.54, 0.08, 0.16), walnut, "box", false)

	# 4 Warm Pendant Lamps
	for lp in [Vector3(-2.4, 3.22, -1.0), Vector3(2.4, 3.22, -1.0), Vector3(-2.4, 3.22, 1.8), Vector3(2.4, 3.22, 1.8)]:
		_part(lp + Vector3(0, 0.36, 0), Vector3(0.04, 0.72, 0.04), brass, "cyl", false)
		_part(lp, Vector3(0.46, 0.24, 0.46), _mat("ffe5b4", 0.45, 0.0, 0.65), "cone", false)
		var omni := OmniLight3D.new()
		omni.position = lp + Vector3(0, -0.18, 0)
		omni.light_color = Color("ffdca8")
		omni.light_energy = 1.05
		omni.omni_range = 8.5
		add_child(omni)
		pendant_lights.append(omni)

	# North Service Counter & Pastry Display Case
	_solid_box(Vector3(0.0, 0.50, -3.35), Vector3(6.4, 1.0, 0.90), walnut)
	_part(Vector3(0.0, 1.03, -3.35), Vector3(6.54, 0.08, 1.02), marble)
	if refined:
		var service := CafeCounterService.instantiate() as Node3D
		service.position = Vector3(0.0, 1.07, -3.35)
		art.add_child(service)
		var glass := service.find_child("CafePastryGlass", true, false) as MeshInstance3D
		if glass != null:
			glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		_part(Vector3(-1.75, 1.33, -3.32), Vector3(1.55, 0.54, 0.68), glass_pane, "box", false)
		_part(Vector3(-1.75, 1.10, -3.32), Vector3(1.52, 0.04, 0.64), chrome, "box", false)
		var treat_colors := ["f692a6", "90c97e", "f7d68d", "e88d72", "fff1d0"]
		for i in range(5):
			_part(Vector3(-2.32 + i * 0.28, 1.24, -3.30), Vector3(0.18, 0.16, 0.22), _mat(treat_colors[i], 0.5), "cyl", false)
		_part(Vector3(1.65, 1.32, -3.38), Vector3(0.76, 0.52, 0.48), chrome)
		for cx in [0.95, 1.12]:
			_part(Vector3(cx, 1.14, -3.28), Vector3(0.10, 0.12, 0.10), marble, "cyl", false)
	# Chalkboard Menu on North Wall
	_part(Vector3(0.0, 2.38, -4.74), Vector3(4.0, 1.25, 0.08), _mat("27423e", 0.72), "box", false)
	_part(Vector3(0.0, 2.38, -4.76), Vector3(4.16, 1.40, 0.06), walnut, "box", false)
	_label3d("家庭餐厅 · 甜点与热饮", Vector3(0.0, 2.52, -4.67), 0.0, 0.34, Color("fff3d4"))
	_label3d("柜台点单  /  外带甜点", Vector3(0.0, 2.08, -4.67), 0.0, 0.18, Color("bfe9da"))

	# West Booths & East Window Tables
	for tz in [-1.1, 1.8]:
		# West booth (center x = -4.5)
		_solid_box(Vector3(-4.5, 0.37, tz), Vector3(1.3, 0.74, 1.25), oak)
		_part(Vector3(-4.5, 0.75, tz), Vector3(1.36, 0.06, 1.30), walnut)
		for side_z in [-0.88, 0.88]:
			_solid_box(Vector3(-4.5, 0.24, tz + side_z), Vector3(1.45, 0.48, 0.52), leather)
			_solid_box(Vector3(-4.5, 0.62, tz + side_z + (0.20 if side_z > 0 else -0.20)), Vector3(1.45, 0.46, 0.14), leather)
		_part(Vector3(-4.15, 0.84, tz - 0.18), Vector3(0.10, 0.12, 0.10), marble, "cyl", false)
		_part(Vector3(-4.75, 0.84, tz + 0.18), Vector3(0.10, 0.12, 0.10), marble, "cyl", false)

		# East window table (center x = 4.6; leaves x <= 3.3 completely clear for WINDOW_SEAT_POINT at 3.0)
		if refined:
			_solid_box(Vector3(4.6, 0.37, tz), Vector3(1.15, 0.74, 1.25))
			_part(Vector3(4.6, 0.045, tz), Vector3(0.53, 0.09, 0.53), walnut, "cyl")
			_part(Vector3(4.6, 0.39, tz), Vector3(0.18, 0.69, 0.18), walnut, "cyl")
			_part(Vector3(4.6, 0.74, tz), Vector3(1.22, 0.10, 1.32), walnut, "cyl")
			_part(Vector3(4.6, 0.805, tz), Vector3(1.17, 0.03, 1.27), oak, "cyl", false)
			for side: float in [-1.0, 1.0]:
				var chair_position := Vector3(4.6 + side * 0.92, 0.0, tz)
				_solid_box(chair_position + Vector3.UP * 0.24, Vector3(0.46, 0.48, 0.52))
				var chair := CafeChair.instantiate() as Node3D
				chair.position = chair_position
				chair.rotation.y = -side * PI * 0.50
				art.add_child(chair)
		else:
			_solid_box(Vector3(4.6, 0.37, tz), Vector3(1.15, 0.74, 1.25), oak)
			_part(Vector3(4.6, 0.75, tz), Vector3(1.22, 0.06, 1.32), walnut)
			_solid_box(Vector3(3.68, 0.24, tz), Vector3(0.46, 0.48, 0.52), seat_cushion)
			_solid_box(Vector3(5.52, 0.24, tz), Vector3(0.46, 0.48, 0.52), seat_cushion)
		_part(Vector3(4.6, 0.85, tz), Vector3(0.14, 0.16, 0.14), _mat("8ac99c", 0.6), "cyl", false)
		_part(Vector3(4.35, 0.84, tz + 0.26), Vector3(0.10, 0.12, 0.10), marble, "cyl", false)

	# Decorative potted plants at corners
	for pp in [Vector3(-5.7, 0.0, -4.0), Vector3(5.7, 0.0, -4.0), Vector3(-5.6, 0.0, 4.1), Vector3(5.6, 0.0, 4.1)]:
		_part(pp + Vector3(0, 0.25, 0), Vector3(0.46, 0.50, 0.46), _mat("b87d56", 0.75), "cyl", false)
		_part(pp + Vector3(0, 0.78, 0), Vector3(0.68, 0.65, 0.68), _mat("4d8f5c", 0.72), "cone", false)

	# South Exit Double Glass Door & Mat
	_part(Vector3(0.0, 0.015, 4.35), Vector3(1.85, 0.03, 0.72), _mat("4e6f68", 0.85), "box", false)
	_part(Vector3(0.0, 1.25, 4.74), Vector3(1.85, 2.45, 0.08), glass_pane, "box", false)
	_part(Vector3(0.0, 2.52, 4.72), Vector3(2.1, 0.14, 0.16), walnut, "box", false)
	for dx in [-0.96, 0.0, 0.96]:
		_part(Vector3(dx, 1.25, 4.72), Vector3(0.09, 2.45, 0.14), walnut, "box", false)
	_label3d("出口 · 返回第七学区", Vector3(0.0, 2.86, 4.62), PI, 0.24, Color("ffe8be"))

	# Waiter Behind Counter + 2 Ambient Patrons
	StreetPopulation.warm_cast()
	var waiter := StreetPopulation.make_cast("shopkeeper", &"Idle")
	waiter.position = Vector3(0.0, 0.0, -4.08)
	waiter.rotation.y = 0.0
	art.add_child(waiter)

	var patron_a := StreetPopulation.make_cast("student_female", &"Idle")
	patron_a.position = Vector3(-4.15, 0.0, -0.25)
	patron_a.rotation.y = PI * 0.45
	art.add_child(patron_a)

	var patron_b := StreetPopulation.make_cast("volunteer", &"Idle")
	patron_b.position = Vector3(-4.15, 0.0, 2.65)
	patron_b.rotation.y = PI * 0.6
	art.add_child(patron_b)

func _spawn_player() -> void:
	puppet = PlayerScene.instantiate() as CharacterBody3D
	puppet.dark_outfit_override = 0
	puppet.allow_roam_traversal = true
	puppet.set_mode(PlayerScript.Mode.ROAM)
	puppet.position = Vector3(0.0, 0.04, 2.9)
	add_child(puppet)
	puppet.reset_physics_interpolation()

	sound = Sound.new()
	add_child(sound)

	camera = ChaseCamera.new()
	add_child(camera)
	if D7RenderLook.enabled():
		appointment_lens = DialogueCamera.attach(camera, 1.55)
	_update_camera(1.0, true)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panels = Control.new()
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panels)
	panels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := UI.glass(hud, Rect2(26, 24, 264, 83))
	UI.porcelain_label(card, "第七学区 · 家庭餐厅", Rect2(15, 8, 234, 25), 18)
	time_label = UI.porcelain_label(card, "", Rect2(15, 34, 234, 20), 13)
	balance_label = UI.porcelain_label(card, "", Rect2(15, 56, 234, 19), 12, UI.SOFT_INK)

	UI.glass_button(hud, "返回街区", Rect2(972, 24, 96, 32), GameSession.exit_cafe_interior)
	UI.glass_button(hud, "百科 B", Rect2(1076, 24, 88, 32), _open_bonds)
	UI.glass_button(hud, "菜单 Esc", Rect2(1172, 24, 82, 32), _open_pause_menu)

	var footer_plate := UI.glass(hud, Rect2(26, 658, 592, 32), false, 16)
	footer_hint = UI.label(footer_plate, "WASD 移动   E 交互   B 百科   右键转镜头   Esc 菜单", Rect2(14, 0, 564, 32), 12)

	preview = UI.interaction_prompt(hud)
	action_label = UI.porcelain_label(preview, "", Rect2(14, 0, 412, 42), 15)
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	toast_panel = UI.glass(hud, Rect2(378, 92, 524, 38))
	toast_label = UI.porcelain_label(toast_panel, "", Rect2(14, 0, 496, 38), 14)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.z_index = 3
	toast_panel.hide()
	_refresh_hud_stats()

func _refresh_hud_stats() -> void:
	if is_instance_valid(time_label):
		time_label.text = GameSession.city_calendar.label()
	if is_instance_valid(balance_label):
		balance_label.text = "¥%d  ·  %d 探索点" % [GameSession.trade.credits, GameSession.exploration_points]

func _apply_time_lighting(slot_id: String) -> void:
	current_time_slot = slot_id if slot_id in ["day", "evening", "night"] else "day"
	PmxMaterials.set_ambient(self, PmxMaterials.INTERIOR_AMBIENT[current_time_slot])
	GameSession.audio.set_open_world_time(self, current_time_slot)
	var bg := Color("d8e9f2")
	var amb := Color("ffe6c9")
	var amb_e := 0.72
	var sun_c := Color("fff0d6")
	var sun_e := 1.25
	var win_c := Color("d6f0ff")
	var win_f := 0.85
	var lamp_e := 0.95
	if current_time_slot == "evening":
		bg = Color("f2bf96")
		amb = Color("ffc89b")
		amb_e = 0.64
		sun_c = Color("ffab6e")
		sun_e = 1.05
		win_c = Color("ffcf9b")
		win_f = 0.95
		lamp_e = 1.25
	elif current_time_slot == "night":
		bg = Color("1f2c42")
		amb = Color("ffd8ad")
		amb_e = 0.56
		sun_c = Color("86a6d4")
		sun_e = 0.42
		win_c = Color("294163")
		win_f = 0.55
		lamp_e = 1.55
	if is_instance_valid(world_env) and world_env.environment != null:
		world_env.environment.background_color = bg
		world_env.environment.ambient_light_color = amb
		world_env.environment.ambient_light_energy = amb_e
	if is_instance_valid(sun_light):
		sun_light.light_color = sun_c
		sun_light.light_energy = sun_e
	var profile := D7RenderLook.apply_cafe(world_env.environment, sun_light, current_time_slot)
	if not profile.is_empty():
		win_c = profile["window"]
		win_f = profile["window_energy"]
		lamp_e = profile["lamp_energy"]
	if is_instance_valid(window_look):
		window_look.set_shader_parameter("horizon", CAFE_SKIES[current_time_slot])
		window_look.set_shader_parameter("glass_tint", win_c)
		window_look.set_shader_parameter("daylight", win_f)
	for wm in window_materials:
		wm.albedo_color = win_c
		wm.emission = win_c
		wm.emission_energy_multiplier = win_f
	for omni in pendant_lights:
		if is_instance_valid(omni):
			omni.light_energy = lamp_e
	_refresh_hud_stats()

func show_toast(msg: String, duration: float = 3.2) -> void:
	if msg.is_empty() or not is_instance_valid(toast_panel):
		return
	toast_label.text = msg
	toast_panel.show()
	toast_timer = duration

func near_counter() -> bool:
	return puppet.position.distance_squared_to(COUNTER_POINT) < 5.2

func near_window_seat() -> bool:
	return puppet.position.distance_squared_to(WINDOW_SEAT_POINT) < 4.4

func near_exit() -> bool:
	return puppet.position.distance_squared_to(EXIT_POINT) < 4.0

func _build_appointment_guest() -> void:
	var spec := Appointments.contact(APPOINTMENT_GUEST)
	appointment_position = Appointments.position(spec)
	appointment_guest = CastAvatarLoader.instantiate_avatar(APPOINTMENT_GUEST, &"Idle")
	if appointment_guest == null:
		appointment_guest = StreetPopulation.make_cast("researcher", &"Idle")
	appointment_guest.position = appointment_position
	appointment_guest.rotation.y = -PI * 0.5
	add_child(appointment_guest)
	_install_appointment_motion()
	appointment_marker = Label3D.new()
	appointment_marker.font = font
	appointment_marker.text = "赴约 · " + str(spec["name"])
	appointment_marker.position = appointment_position + Vector3.UP * 2.0
	appointment_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	appointment_marker.font_size = 25
	appointment_marker.pixel_size = 0.006
	appointment_marker.outline_size = 6
	appointment_marker.modulate = Color("ffe1a8")
	add_child(appointment_marker)
	_refresh_appointment_guest()

func _install_appointment_motion() -> void:
	if not D7RenderLook.enabled() or not appointment_guest.has_method("play_motion"):
		return
	var model := appointment_guest.get("model_root") as Node3D
	# 用户定制模型继续使用自己的动作，内置相原才应用这组轨道。
	if model == null or model.scene_file_path != CastAvatarLoader.CAST_DIR + APPOINTMENT_GUEST + ".glb":
		return
	var animator := appointment_guest.get("animations") as AnimationPlayer
	var rig := appointment_guest.get("skeleton") as Skeleton3D
	if animator == null or rig == null:
		return
	var motion_root := animator.get_node_or_null(animator.root_node)
	var track_path := AiharaCafeMotion.get_animation(&"Stand").track_get_path(0)
	if motion_root == null or motion_root.get_path_to(rig) != NodePath(track_path.get_concatenated_names()):
		return
	animator.add_animation_library(AIHARA_CAFE_LIBRARY, AiharaCafeMotion)
	appointment_has_refined_motion = true
	_play_appointment_motion(false)

func _play_appointment_motion(talking: bool) -> void:
	if not D7RenderLook.enabled() or not appointment_guest.has_method("play_motion"):
		return
	var label := "Talk" if talking else "Idle"
	if appointment_has_refined_motion:
		label = "%s/%s" % [AIHARA_CAFE_LIBRARY, "Reply" if talking else "Stand"]
	appointment_guest.call("play_motion", label)

func _refresh_appointment_guest() -> void:
	var talking := is_instance_valid(appointment_dialogue)
	var available: bool = GameSession.appointment_phase(APPOINTMENT_GUEST) == "due" or talking
	var marker_visible := available and (not talking or appointment_lens == null)
	if appointment_guest.visible == available and appointment_marker.visible == marker_visible:
		return
	appointment_guest.visible = available
	appointment_marker.visible = marker_visible
	appointment_guest.process_mode = Node.PROCESS_MODE_INHERIT if available else Node.PROCESS_MODE_DISABLED

func _near_appointment_guest() -> bool:
	return appointment_guest.visible and puppet.global_position.distance_squared_to(appointment_position) \
		<= Appointments.REACH_METERS * Appointments.REACH_METERS

func _open_appointment_guest() -> void:
	var facing := puppet.global_position - appointment_position
	if Vector2(facing.x, facing.z).length_squared() > 0.04:
		appointment_guest.rotation.y = atan2(facing.x, facing.z)
	puppet.desire = Vector3.ZERO
	puppet.velocity.x = 0.0
	puppet.velocity.z = 0.0
	var figure: Node3D = puppet.figure
	if D7RenderLook.enabled() and is_instance_valid(figure) and figure.has_method("play_show_way"):
		if Vector2(facing.x, facing.z).length_squared() > 0.04:
			puppet.aim = -Vector3(facing.x, 0.0, facing.z).normalized()
			figure.rotation.y = atan2(puppet.aim.x, puppet.aim.z)
		figure.play_motion("Idle", 1.0, 0.08)
		figure.call("play_show_way")
	_play_appointment_motion(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.hide()
	appointment_dialogue = StreetDialogue.new()
	var backdrop: Texture2D
	if not GameSession.display_settings.live_dialogue:
		backdrop = Art.get_scene_backdrop("cafe")
	var areas: Array[Rect2] = []
	if _uses_live_appointment_camera():
		_frame_appointment()
		areas = APPOINTMENT_PORTRAITS
	appointment_dialogue.setup(panels, hud.theme,
		Appointments.meeting_dialogue(APPOINTMENT_GUEST, GameSession.complete_appointment.bind(APPOINTMENT_GUEST)),
		backdrop, areas)
	appointment_dialogue.closed.connect(func() -> void:
		appointment_dialogue = null
		_play_appointment_motion(false)
		hud.show()
		_refresh_appointment_guest()
	)

func current_prompt_label() -> String:
	if _near_appointment_guest():
		return "赴约 · 相原"
	if near_counter():
		return "点单 / 购买外带甜点"
	if near_window_seat():
		return "靠窗小憩 / 切换时段"
	if near_exit():
		return "离开家庭餐厅 · 返回第七学区"
	return ""

func interact() -> void:
	if is_modal_open():
		return
	if _near_appointment_guest():
		_open_appointment_guest()
	elif near_counter():
		open_counter_menu()
	elif near_window_seat():
		open_window_rest()
	elif near_exit():
		GameSession.exit_cafe_interior()

func is_modal_open() -> bool:
	return is_instance_valid(appointment_dialogue) or is_instance_valid(active_modal_layer) or is_instance_valid(pause_layer) or is_instance_valid(settings_sub_layer) or is_instance_valid(settings_panel) or is_instance_valid(rebind_panel) or is_instance_valid(ai_settings_panel)

func _mount_modal(kind: String, panel_node: Panel, area: Rect2) -> void:
	close_active_modal()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	active_modal_kind = kind
	active_modal_layer = UI.curtain(panels)
	active_modal_layer.color = Color("203b5087")
	panel_node.position = area.position
	panel_node.size = area.size
	panel_node.add_theme_stylebox_override("panel", UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 20, 1, 0.14))
	active_modal_layer.add_child(panel_node)
	UI.pop_in(panel_node)

func close_active_modal() -> void:
	if is_instance_valid(active_modal_layer):
		active_modal_layer.hide()
		active_modal_layer.queue_free()
		active_modal_layer = null
	active_modal_kind = ""
	menu_panel = null
	rest_panel = null
	bond_panel = null

func open_counter_menu() -> void:
	if is_modal_open():
		return
	var panel_node := CafeMenuPanel.new()
	_mount_modal("menu", panel_node, Rect2(170, 86, 940, 548))
	menu_panel = panel_node
	panel_node.setup(current_time_slot, close_active_modal, _on_dine_in_ordered, _choose_cafe_time)

func _on_dine_in_ordered(dish_id: String, result: Dictionary) -> void:
	if is_instance_valid(puppet):
		puppet.health = puppet.MAX_HEALTH
	if dish_id == "pancake_platter":
		var line_msg := _pick_cafe_story_line()
		show_toast(line_msg, 4.6)
	else:
		show_toast(str(result.get("message", "享用完美味餐点")), 3.6)

func _pick_cafe_story_line() -> String:
	var entry := story.pick_and_trigger_pool("cafe")
	var fallback := "店员：靠窗的位置空着，刚出炉的松饼正适合配手冲咖啡。"
	if entry.is_empty():
		return fallback
	var lines: Array = entry.get("lines", [])
	if lines.is_empty() or not (lines[0] is Dictionary):
		return fallback
	return "%s：%s" % [str(lines[0].get("speaker", "店员")), str(lines[0].get("text", fallback))]

func _choose_cafe_time(slot: String) -> void:
	GameSession.choose_city_time_slot(slot)
	_apply_time_lighting(slot)

func _preview_rest_time(slot: String) -> void:
	_choose_cafe_time(slot)
	close_active_modal()

func _rest_city_minutes(minutes: int) -> void:
	GameSession.advance_city_time(minutes)
	_apply_time_lighting(GameSession.open_world_time_slot)
	show_toast("休息 %d 分钟 · %s" % [minutes, GameSession.city_calendar.label()], 3.2)
	close_active_modal()

func open_window_rest() -> void:
	if is_modal_open():
		return
	var panel_node := Panel.new()
	_mount_modal("rest", panel_node, Rect2(310, 174, 660, 372))
	rest_panel = panel_node
	UI.porcelain_label(panel_node, "靠窗小憩", Rect2(28, 22, 420, 36), 24)
	UI.glass_button(panel_node, "关闭  Esc", Rect2(520, 22, 112, 34), close_active_modal)

	var story_text := _pick_cafe_story_line()
	var line_lbl := UI.porcelain_label(panel_node, story_text, Rect2(28, 76, 604, 86), 17, UI.INK)
	line_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var slot_btns: Array[Button] = []
	if GameSession.city_life_unlocked():
		var morning: int = CityLife.Calendar.MINUTES_PER_DAY + CityLife.REST_WAKE_MINUTE - GameSession.city_calendar.minute
		UI.porcelain_label(panel_node, "现在  " + GameSession.city_calendar.label(),
			Rect2(28, 178, 595, 26), 15, UI.SOFT_INK)
		for option: Array in [["休息 30 分钟", 30], ["休息 90 分钟", 90], ["等到明日 " + CityLife.Calendar.clock_label(CityLife.REST_WAKE_MINUTE), morning]]:
			var index: int = slot_btns.size()
			var duration: int = int(option[1])
			var caption: String = str(option[0])
			if index == 2:
				caption += "（+%d 分）" % duration
			var button := UI.glass_button(panel_node, caption, Rect2(28 + index * 204, 214, 192, 42),
				_rest_city_minutes.bind(duration))
			button.add_theme_font_size_override("font_size", 13)
			slot_btns.append(button)
	else:
		UI.porcelain_label(panel_node, "顺便看看窗外的天色变化", Rect2(28, 178, 420, 26), 14, UI.SOFT_INK)
		for option: Array in [["day", "正午 13:30"], ["evening", "黄昏 17:45"], ["night", "夜晚 22:15"]]:
			var index: int = slot_btns.size()
			var slot: String = str(option[0])
			slot_btns.append(UI.glass_button(panel_node, str(option[1]), Rect2(28 + index * 204, 214, 192, 42),
				_preview_rest_time.bind(slot), current_time_slot == slot))

	UI.glass_button(panel_node, "换下一段店员近况", Rect2(28, 294, 210, 38), func() -> void:
		line_lbl.text = _pick_cafe_story_line()
	)
	UI.glass_button(panel_node, "起身离开座位", Rect2(468, 294, 164, 38), close_active_modal, true)
	if not slot_btns.is_empty():
		slot_btns[0].grab_focus()

func _open_bonds() -> void:
	if is_modal_open():
		return
	var page := BondPanel.new()
	page.ambush_requested.connect(func(_char_id: String, _opener: String) -> void:
		close_active_modal()
		show_toast("店内不宜起冲突，若有摩擦请前往街区处理。", 3.4)
	)
	_mount_modal("bonds", page, Rect2(82, 55, 1116, 610))
	bond_panel = page
	var first_id: String = str(Bonds.catalog()["people"].keys()[0])
	page.setup(first_id, "", close_active_modal)

func _open_pause_menu() -> void:
	if is_instance_valid(pause_layer) or is_instance_valid(active_modal_layer):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_layer = UI.curtain(panels)
	var card := UI.panel(pause_layer, Rect2(420, 166, 440, 388))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "家庭餐厅", Rect2(28, 22, 384, 42), 28)
	var resume_btn := UI.button(card, "继续留在餐厅", Rect2(28, 84, 384, 46), _close_pause_menu, true)
	var exit_btn := UI.button(card, "返回第七学区", Rect2(28, 142, 384, 46), func() -> void:
		_close_pause_menu()
		GameSession.exit_cafe_interior()
	)
	var bonds_btn := UI.button(card, "学园人物百科 (B)", Rect2(28, 200, 384, 46), func() -> void:
		_close_pause_menu()
		_open_bonds()
	)
	var sys_btn := UI.button(card, "系统设置", Rect2(28, 258, 384, 46), _open_settings_sub_menu)
	var main_btn := UI.button(card, "返回主菜单", Rect2(28, 316, 384, 46), func() -> void:
		_close_pause_menu()
		GameSession.change(GameSession.SHELL)
	)
	var items := [resume_btn, exit_btn, bonds_btn, sys_btn, main_btn]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	resume_btn.grab_focus()

func _close_pause_menu() -> void:
	_close_settings_sub_menu()
	if is_instance_valid(settings_panel):
		settings_panel.close()
		settings_panel = null
	if is_instance_valid(pause_layer):
		pause_layer.queue_free()
		pause_layer = null

func _open_settings_sub_menu() -> void:
	if is_instance_valid(settings_sub_layer):
		return
	settings_sub_layer = UI.curtain(panels)
	var card := UI.panel(settings_sub_layer, Rect2(410, 168, 460, 376))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "系统设置", Rect2(28, 20, 404, 42), 28)
	var disp_m := UI.button(card, "画面与音频设置", Rect2(28, 82, 404, 44), func() -> void:
		if not is_instance_valid(settings_panel):
			settings_panel = DisplaySettingsPanel.new()
			settings_panel.closed.connect(func() -> void: settings_panel = null)
			panels.add_child(settings_panel)
	, true)
	var rebind_m := UI.button(card, "按键设置", Rect2(28, 136, 404, 44), func() -> void:
		if not is_instance_valid(rebind_panel):
			rebind_panel = RebindPanel.open_in(panels, func() -> void: rebind_panel = null)
	)
	var ai_m := UI.button(card, "AI 接口设置", Rect2(28, 190, 404, 44), func() -> void:
		if not is_instance_valid(ai_settings_panel):
			ai_settings_panel = AiSettingsPanel.open_in(panels, func() -> void: ai_settings_panel = null)
	)
	var full_m := UI.button(card, "切换全屏", Rect2(28, 244, 404, 44), GameSession.toggle_fullscreen)
	var back_m := UI.button(card, "返回", Rect2(28, 304, 404, 44), _close_settings_sub_menu)
	var items := [disp_m, rebind_m, ai_m, full_m, back_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	disp_m.grab_focus()

func _close_settings_sub_menu() -> void:
	if is_instance_valid(settings_sub_layer):
		settings_sub_layer.queue_free()
		settings_sub_layer = null

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(appointment_dialogue):
		appointment_dialogue.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(rebind_panel) or is_instance_valid(ai_settings_panel):
		return
	if is_instance_valid(settings_panel):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			settings_panel.close()
			settings_panel = null
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(settings_sub_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			_close_settings_sub_menu()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(pause_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			_close_pause_menu()
			get_viewport().set_input_as_handled()
		return

	if active_modal_kind == "bonds" and is_instance_valid(bond_panel):
		var focused_edit := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		if focused_edit is LineEdit:
			if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
				focused_edit.release_focus()
				get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			if bond_panel.has_method("handle_cancel") and bond_panel.handle_cancel():
				get_viewport().set_input_as_handled()
				return
			close_active_modal()
			get_viewport().set_input_as_handled()
			return
		var b_key: bool = event is InputEventKey and event.physical_keycode == KEY_B and event.pressed and not event.echo
		if b_key and not (bond_panel.has_method("has_sub_modal") and bond_panel.has_sub_modal()):
			close_active_modal()
			get_viewport().set_input_as_handled()
		return

	if is_instance_valid(active_modal_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close_active_modal()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("toggle_fullscreen"):
		GameSession.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return

	var open_b: bool = event is InputEventKey and event.physical_keycode == KEY_B and event.pressed and not event.echo
	if open_b:
		_open_bonds()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw = wrapf(yaw - event.relative.x * 0.004, -PI, PI)
		pitch = clampf(pitch + event.relative.y * 0.0024, 0.16, 0.72)

	if event.is_action_pressed("interact"):
		interact()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			_open_pause_menu()
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(puppet) or not is_instance_valid(camera):
		return
	camera.sample_collision(puppet.global_position + Vector3.UP * 1.25, yaw, pitch)
	if is_modal_open():
		puppet.desire = Vector3.ZERO
		puppet.sprint_held = false
	elif not override_control:
		var move_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		puppet.desire = Vector3(move_vec.x, 0.0, move_vec.y).rotated(Vector3.UP, yaw)
		puppet.sprint_held = Input.is_action_pressed("dash")

func _uses_live_appointment_camera() -> bool:
	return appointment_lens != null and GameSession.display_settings.live_dialogue

func _frame_appointment() -> void:
	var from_player := appointment_guest.global_position - puppet.global_position
	from_player.y = 0.0
	var side := from_player.normalized().cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.BACK
	elif side.z < 0.0 or (is_zero_approx(side.z) and side.x > 0.0):
		side = -side
	appointment_focus = (puppet.global_position + appointment_guest.global_position) * 0.5 + Vector3.UP * 1.32
	var eye := appointment_focus + side * 2.85 + from_player.normalized() * 0.46 + Vector3.UP * 0.37
	# 镜位留在中间通道，避开北侧柜台和东侧卡座。
	eye.x = clampf(eye.x, -3.13, 3.15)
	eye.z = clampf(eye.z, -2.65, 4.24)
	appointment_shot = Transform3D(Basis.IDENTITY, eye).looking_at(appointment_focus)

func _update_camera(delta: float, snap: bool = false) -> void:
	if not is_instance_valid(puppet) or not is_instance_valid(camera):
		return
	var origin := puppet.global_position if snap else puppet.get_global_transform_interpolated().origin
	var anchor := origin + Vector3.UP * 1.25
	camera.follow(anchor, anchor, yaw, pitch, 0.0, delta)
	if appointment_lens == null:
		return
	var active := is_instance_valid(appointment_dialogue) and _uses_live_appointment_camera()
	appointment_camera_weight = lerpf(appointment_camera_weight, 1.0 if active else 0.0,
		1.0 if snap else 1.0 - exp(-delta * APPOINTMENT_CAMERA_SPEED))
	if appointment_camera_weight > 0.01:
		camera.global_transform = camera.global_transform.interpolate_with(appointment_shot, appointment_camera_weight)
		camera.fov = lerpf(camera.fov, APPOINTMENT_FOV, appointment_camera_weight)
	DialogueCamera.update(appointment_lens, camera, appointment_focus, appointment_camera_weight, 0.74)

func _process(delta: float) -> void:
	_refresh_appointment_guest()
	if not is_modal_open() and GameSession.tick_city_clock(delta):
		if current_time_slot == GameSession.open_world_time_slot:
			_refresh_hud_stats()
		else:
			_apply_time_lighting(GameSession.open_world_time_slot)
	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
		if toast_timer <= 0.0 and is_instance_valid(toast_panel):
			toast_panel.hide()
	var cam_vec := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if not is_modal_open() and cam_vec.length_squared() > 0.0:
		yaw = wrapf(yaw - cam_vec.x * 2.5 * delta, -PI, PI)
		pitch = clampf(pitch + cam_vec.y * 1.45 * delta, 0.16, 0.72)
	_update_camera(delta)

	var label_text := "" if is_modal_open() else current_prompt_label()
	if is_instance_valid(preview) and is_instance_valid(action_label):
		if label_text.is_empty():
			preview.hide()
		else:
			var key: String = GameSession.input.get_action_hint("interact", "", true)
			action_label.text = "%s  %s" % [key, label_text]
			preview.show()
