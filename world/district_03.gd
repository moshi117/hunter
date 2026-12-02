extends "res://world/open_district_base.gd"

const ArtLib := preload("res://art_library.gd")
const ScenicKit := preload("res://world/scenic_kit.gd")
const Registry := preload("res://world/world_registry.gd")
const City := preload("res://world/city_props.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const Storefront := preload("res://world/d7_bookstore.gd")
const STATION := Vector3(0, 0, 65)
const WATERFRONT_FRONT := 5.5

var exhibit: Node3D
var recovery_wash: ColorRect

func _physics_process(delta: float) -> void:
	if is_instance_valid(puppet) and puppet.global_position.y < -0.55:
		_recover_from_canal()
	super(delta)

func _recover_from_canal() -> void:
	var start := puppet.global_position
	var shore := Vector3(clampf(start.x, -world_half_extent + 3.0, world_half_extent - 3.0), 0.055, -4.4 if start.z >= -18.0 else -31.7)
	var boardwalk := Vector3(-31, 0.24, clampf(start.z, -30.0, -6.0))
	var landing := boardwalk if start.distance_squared_to(boardwalk) < start.distance_squared_to(shore) else shore
	puppet.recover_platform(landing)
	camera.initialized = false
	hub.show_toast("已离开运河 · 返回最近的岸边或步廊")
	recovery_wash.color.a = 0.58
	create_tween().tween_property(recovery_wash, "color:a", 0.0, 0.25).set_trans(Tween.TRANS_SINE)

func _configure_district() -> void:
	district_id = 3
	district_name = "第三学区 · 国际科研展馆"
	district_short = "第三学区（科研会展）"
	district_subtitle = "水岸会展区  ·  开放漫游"
	spawn_point = Vector3(0.0, 0.06, 54.0)
	rng.seed = 30333

func _build_environment() -> void:
	world_env_node = WorldEnvironment.new()
	world_env_node.environment = Environment.new()
	add_child(world_env_node)
	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 70.0
	add_child(sun_light)
	Registry.apply_time_atmosphere(world_env_node, sun_light, "day", CC0)

func _build_world_geometry() -> void:
	var stone := Surfaces.pbr("paver", Color("e9e7dc"), 0.30)
	var timber := Surfaces.pbr("wood", Color("e2c39b"), 0.28)
	var shell := Surfaces.pbr("concrete", Color("e3edf2"), 0.36)
	var frame := material("577683", 0.52, 0.22)
	var cyan := material("75efed", 0.29, 0.12, 1.0)
	var glass := ScenicKit.make_curtain_wall("4f90ad", "dcebf0", "ffdfad", 0.16)

	# Independent walkable banks and shallow canal bed. Three bridges cross the water.
	var edge := world_half_extent
	solid_box(Vector3(0, -0.27, (edge - 6.0) * 0.5), Vector3(edge * 2.0, 0.54, edge + 6.0), stone, false)
	solid_box(Vector3(0, -0.27, (-edge - 30.0) * 0.5), Vector3(edge * 2.0, 0.54, edge - 30.0), stone, false)
	solid_box(Vector3(0, -1.36, -18), Vector3(edge * 2.0, 0.24, 24), stone, false)
	var water := ScenicKit.make_water_material("80c6cf", "397c9b").duplicate() as ShaderMaterial
	water.set_shader_parameter("wave_scale", 0.95)
	water.set_shader_parameter("sparkle_strength", 0.15)
	water.set_shader_parameter("foam_color", Color("d3ebef"))
	part(art, 0, -0.40, -18, edge * 2.0, 0.06, 24, water, false)
	for z: float in [-31.1, -4.9]:
		part(art, 0, 0.03, z, edge * 2.0 - 2.0, 0.05, 2.1, frame, false)
		part(art, 0, 0.077, z, edge * 2.0 - 2.0, 0.03, 0.10, cyan, false)

	solid_box(Vector3(-31, 0.06, -18), Vector3(8, 0.28, 32), timber)
	for x: float in [-35.1, -26.9]:
		part(art, x, 0.83, -18, 0.15, 0.12, 31, frame, false)
		for z in range(-32, -3, 4):
			part(art, x, 0.47, z, 0.15, 0.81, 0.15, frame, false)
	# Facing the entrance, each deck continues directly into a shallow accessibility ramp.
	for x: float in [-8, 16]:
		solid_box(Vector3(x, 3.83, -18), Vector3(6, 0.34, 29), shell)
		add_ramp(Vector3(x, 0, 14.5), Vector3(x, 4, -3.5), 6, stone)
		add_ramp(Vector3(x, 0, -50.5), Vector3(x, 4, -32.5), 6, stone)
		ScenicKit.add_glass_skybridge_canopy(art, Vector3(x, 4.0, -18), 28.0, 6.0, 4.0, PI * 0.5)
		for z: float in [-30, -6]:
			part(art, x + 2.6, 1.74, z, 0.52, 3.5, 0.64, frame, false)

	# Open exhibition pavilion. The three wide entrances stay clear of collision.
	solid_box(Vector3(0, 0.09, -63), Vector3(49, 0.18, 24), shell)
	solid_box(Vector3(0, 8.09, -63), Vector3(51, 0.45, 25), shell, true)
	part(art, 0, 7.78, -50.2, 51.0, 0.23, 0.21, cyan, false)
	for x: float in [-22, 0, 22]:
		for z: float in [-51, -74]:
			solid_box(Vector3(x, 3.95, z), Vector3(0.72, 7.9, 0.78), frame, false)
	for x: float in [-15, 0, 15]:
		part(art, x, 5.67, -74.65, 14.5, 3.9, 0.30, glass, false)
	solid_box(Vector3(0, 1.93, -74.84), Vector3(49, 3.5, 0.48), shell, false)
	part(art, 0, 3.72, -74.42, 49, 0.15, 0.20, frame, false)
	add_word(art, "国际科研展馆", Vector3(0, 7.0, -50.28), 0.54, "e2fffb")
	add_word(art, "流体观测 · 城市风场", Vector3(0, 1.55, -57.3), 0.28, "b6fff5")
	var plinth := material("263f52", 0.60, 0.18)
	solid_box(Vector3(0, 0.56, -63), Vector3(6.6, 0.76, 5.8), plinth, false)
	_build_exhibit(cyan)
	var display := material("23445e", 0.45, 0.14)
	for x: float in [-16, 16]:
		solid_box(Vector3(x, 0.56, -64), Vector3(3.6, 0.76, 2.1), frame, false)
		part(art, x, 0.96, -64, 3.45, 0.10, 1.95, display, false)
		part(art, x, 1.28, -64.7, 2.60, 0.59, 0.08, display, false)
		part(art, x, 1.34, -64.645, 2.42, 0.038, 0.03, cyan, false)
		add_word(art, "尾流模拟" if x < 0 else "压力分布", Vector3(x, 1.22, -64.60), 0.22, "b6fff5")
	for x: float in [-21, -7, 7, 21]:
		part(art, x, 7.78, -63, 2.5, 0.13, 19.0, display, false)
		part(art, x, 7.69, -63, 1.42, 0.06, 18.3, cyan, false)
	for x: float in [-72, 70]:
		ScenicKit.add_anime_tower(art, colliders, Vector3(x, 0, -62), 19, 18, 23, glass, shell, "76e5ef")
		ScenicKit.add_anime_tower(art, colliders, Vector3(x, 0, 15), 15, 19, 16, glass, shell, "76e5ef")
	for pos: Vector3 in [Vector3(-58, 0, 30), Vector3(-51, 0, 18), Vector3(52, 0, -4), Vector3(32, 0, -46), Vector3(-51, 0, -54)]:
		ScenicKit.add_scenic_tree(art, pos, "emerald", 1.12)
	ScenicKit.add_horizon_skyline(art, 172, 22, glass, shell, "a6dfed")
	_build_west_terrace(timber, stone, shell)
	_build_waterfront_shops(shell)
	_build_waterfront_lamp_posts()

func _build_waterfront_shops(shell: Material) -> void:
	var gallery := node_at(art, Vector3(-55.5, 0, WATERFRONT_FRONT), PI)
	gallery.name = "WaterfrontGallery"
	Storefront.build(gallery, self, 11.0, shell, "橱窗展览室")
	var cafe := node_at(art, Vector3(-43, 0, WATERFRONT_FRONT), PI)
	cafe.name = "WaterfrontCafe"
	Storefront.build_cafe(cafe, self, 14.0, shell)
	var trim := material("37565a", 0.52)
	var brass := material("ac885b", 0.46, 0.31)
	var warm := material("ffe0ad", 0.44, 0.0, 0.93)
	for x: float in [-5.32, -2.70, 2.70, 5.32]:
		part(cafe, x, 1.57, 0.25, 2.55, 2.18, 0.025, Storefront.window_glass(), false)
		part(cafe, x, 0.24, 0.20, 2.62, 0.48, 0.33, trim)
		part(cafe, x, 2.68, 0.20, 2.62, 0.096, 0.39, trim)
		part(cafe, x, 2.91, -0.58, 1.90, 0.045, 0.095, warm, false)
	for x: float in [-6.83, -4.01, -1.37, 1.37, 4.01, 6.83]:
		part(cafe, x, 1.54, 0.22, 0.16, 3.08, 0.40, trim)
	part(cafe, 0, 1.47, 0.23, 2.71, 2.85, 0.036, Storefront.window_glass(), false)
	City.collider(cafe, Vector3(0, 1.47, 0.15), Vector3(2.71, 2.94, 0.22))
	part(cafe, 0, 3.14, 0.16, 14.0, 0.23, 0.37, trim)
	part(cafe, 0, 3.42, 0.25, 4.1, 0.53, 0.22, trim)
	part(cafe, 0, 3.23, 0.373, 3.91, 0.022, 0.02, brass, false)
	word(cafe, "水岸咖啡", Vector3(0, 3.43, 0.39), 0.34, "fff0d1", 9)
	# 共用飘檐单独设置顶棚碰撞，整条步道可从檐下通过。
	var awning := node_at(art, Vector3(-49.25, 0, WATERFRONT_FRONT))
	awning.name = "WaterfrontCanopy"
	var canvas := material("608f8b", 0.84)
	for strip in 21:
		var x := (strip - 10) * 1.185
		part(awning, x, 3.86, -0.61, 1.185, 0.08, 1.94, canvas if strip % 2 == 0 else shell)
	part(awning, 0, 3.81, -1.59, 24.89, 0.13, 0.12, trim)
	City.collider(awning, Vector3(0, 3.86, -0.61), Vector3(24.89, 0.13, 1.94))
	# 水岸地面嵌条在白天保留材质，在夜间由同一条步廊的灯池照亮。
	for x: float in [-55.5, -43.0]:
		part(art, x, 0.034, 1.1, 11.0, 0.041, 6.0, Surfaces.pbr("paver", Color("d8ddd3"), 0.27), false)

func _build_waterfront_lamp_posts() -> void:
	for x: float in [-56, -44, -32, -18, 5, 25]:
		City.place(art, "lamp", Vector3(x, 0.08, -4.30))
	for z: float in [-28, -14, -8]:
		City.place(art, "lamp", Vector3(-34.7, 0.20, z), PI * 0.5)
	for x: float in [-3.4, 3.4]:
		City.place(art, "lamp", STATION + Vector3(x, 0, -2.8))

func _build_west_terrace(wood: Material, paving: Material, shell: Material) -> void:
	solid_box(Vector3(-96, 0.52, -2), Vector3(31, 1.04, 10), wood, false)
	add_ramp(Vector3(-72, 0, 3), Vector3(-80.5, 1.04, 1.8), 4.7, paving)
	City.railing(art, colliders, Vector3(-96, 1.04, -7.0), 31)
	for x: float in [-106.0, -96.0, -84.0]:
		City.place(art, "lamp", Vector3(x, 1.04, -3.8))
		City.place(art, "flowerbed", Vector3(x, 1.04, 1.9), 0, Vector3(1.38, 1, 1))
		City.place(art, "bench", Vector3(x + 2.7, 1.04, -3.2))
		ScenicKit.add_scenic_tree(art, Vector3(x, 0, 14), "emerald", 1.14)
	solid_box(Vector3(84, 0.20, -18), Vector3(6.5, 0.40, 31.8), wood, false)
	add_ramp(Vector3(84, 0, -38), Vector3(84, 0.40, -33.9), 6.5, paving)
	add_ramp(Vector3(84, 0, 2), Vector3(84, 0.40, -2.1), 6.5, paving)
	for x: float in [80.75, 87.25]:
		City.railing(art, colliders, Vector3(x, 0.40, -18), 30, PI * 0.5)
	for x: float in [64.0, 97.0]:
		solid_box(Vector3(x, 0.31, -40), Vector3(13.5, 0.62, 6.6), shell, false)
		City.place(art, "sheltered_bench", Vector3(x, 0.62, -40.8))

func _build_exhibit(cyan: Material) -> void:
	exhibit = Node3D.new()
	exhibit.position = Vector3(0, 3.0, -63)
	art.add_child(exhibit)
	var ring := TorusMesh.new()
	ring.inner_radius = 1.27
	ring.outer_radius = 1.31
	ring.rings = 32
	ring.ring_segments = 5
	for tilt: Vector3 in [Vector3(0.28, 0, 0.36), Vector3(0.30, 0, 1.62), Vector3(-0.72, 0, -0.8)]:
		var contour := MeshInstance3D.new()
		contour.mesh = ring
		contour.material_override = cyan
		contour.rotation = tilt
		contour.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		contour.visibility_range_end = 105.0
		exhibit.add_child(contour)
	var core := piece(exhibit, Vector3.ZERO, Vector3(0.92, 1.3, 0.92), cyan, "sphere", false)
	core.visibility_range_end = 105.0

func _populate_open_world() -> void:
	add_rail_station_kiosk(STATION, "国际展馆站")
	recovery_wash = ColorRect.new()
	recovery_wash.color = Color("203c4e00")
	recovery_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.add_child(recovery_wash)
	recovery_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hub.add_patrol_drone(Vector3(-24, 0, -14), 30, 14, 9.5, 0.38, 0.0)
	hub.add_patrol_drone(Vector3(23, 0, -53), 29, 11, 11.8, 0.32, 2.4)
	hub.add_cleaning_bot(Vector3(-20, 0, 38), Vector3(21, 0, 38), 1.42, 0.20)
	hub.register_rotor(exhibit, 0.36)
	hub.add_anchor("d03_station", "国际展馆站前", Vector3(-6, 0, 56), true)
	hub.add_anchor("d03_boardwalk", "水上步廊", Vector3(-31, 0.20, -16))
	hub.add_anchor("d03_hall", "科研展厅入口", Vector3(0, 0, -47))
	hub.add_anchor("d03_hydro_terrace", "西岸水文露台", Vector3(-93, 1.04, -1.8))
