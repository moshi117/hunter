extends "res://world/open_district_base.gd"

const ArtLib := preload("res://art_library.gd")
const ScenicKit := preload("res://world/scenic_kit.gd")
const Registry := preload("res://world/world_registry.gd")

var exhibit: Node3D
var recovery_wash: ColorRect

func _physics_process(delta: float) -> void:
	if is_instance_valid(puppet) and puppet.global_position.y < -0.55:
		_recover_from_canal()
	super(delta)

func _recover_from_canal() -> void:
	var start := puppet.global_position
	var shore := Vector3(clampf(start.x, -90.0, 90.0), 0.055, -4.4 if start.z >= -18.0 else -31.7)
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
	world_half_extent = 95.0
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
	var stone := ArtLib.make_tiled_material("street_pavement_clean.png", Color("e9e7dc"), Vector3.ONE * 0.30)
	var timber := ArtLib.make_tiled_material("anime_wood_deck.png", Color("e2c39b"), Vector3.ONE * 0.28)
	var shell := ArtLib.make_tiled_material("anime_plaster_facade.png", Color("e3edf2"), Vector3.ONE * 0.36)
	var frame := material("577683", 0.52, 0.22)
	var cyan := material("75efed", 0.29, 0.12, 1.0)
	var glass := ScenicKit.make_curtain_wall("4f90ad", "dcebf0", "ffdfad", 0.16)

	# Independent walkable banks and shallow canal bed. Three bridges cross the water.
	solid_box(Vector3(0, -0.27, 44.5), Vector3(190, 0.54, 101), stone, false)
	solid_box(Vector3(0, -0.27, -62.5), Vector3(190, 0.54, 65), stone, false)
	solid_box(Vector3(0, -1.36, -18), Vector3(190, 0.24, 24), stone, false)
	var water := ScenicKit.make_water_material("80c6cf", "397c9b").duplicate() as ShaderMaterial
	water.set_shader_parameter("wave_scale", 0.95)
	water.set_shader_parameter("sparkle_strength", 0.15)
	water.set_shader_parameter("foam_color", Color("d3ebef"))
	part(art, 0, -0.40, -18, 190, 0.06, 24, water, false)
	for z: float in [-31.1, -4.9]:
		part(art, 0, 0.03, z, 188, 0.05, 2.1, frame, false)
		part(art, 0, 0.077, z, 188, 0.03, 0.10, cyan, false)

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
		var span := Node3D.new()
		span.position = Vector3(x, 0, -18)
		span.rotation.y = PI * 0.5
		art.add_child(span)
		ScenicKit.add_glass_skybridge_canopy(span, Vector3(0, 4.0, 0), 28.0, 6.0, 4.0, "76e5ef" if x < 0 else "aed6ff")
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
	ScenicKit.add_horizon_skyline(art, 148, 16, glass, shell, "a6dfed")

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
	add_rail_station_kiosk(Vector3(0, 0, 65), "国际展馆站")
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
	hub.add_collectible("d03_c1", "展馆接待频段", Vector3(13, 0, 45))
	hub.add_collectible("d03_c2", "水岸流速记录", Vector3(-29.1, 0.20, -25))
	hub.add_collectible("d03_c3", "连桥结构巡检单", Vector3(16, 4.0, -25))
	hub.add_collectible("d03_c4", "全息风场校准档", Vector3(-13, 0.18, -67))
	hub.add_jump_pad(Vector3(8, 0, 5), Vector3(4, 12.4, -2.4), "东桥气浪风场")
	hub.add_jump_pad(Vector3(-16, 0, -40), Vector3(4, 12.8, 2.2), "西桥气浪风场")
	var route: Array[Vector3] = [
		Vector3(-31, 0.9, -3), Vector3(-31, 0.9, -19), Vector3(-31, 0.9, -31),
		Vector3(-20, 0.9, -45), Vector3(-8, 1.3, -48), Vector3(-8, 4.9, -32),
		Vector3(-8, 4.9, -17), Vector3(-8, 4.9, -4), Vector3(-8, 1.4, 12),
	]
	hub.add_time_trial("d03_waterfront_run", "双桥流场巡回", Vector3(-31, 0, 14), route, 48.0)
	add_combat_zone("d03_sparring", "展馆东侧 · 交流切磋", Vector3(48, 1.1, -57), Vector3(6, 2.2, 6), Rect2(36, -70, 24, 26), [
		{"pos": Vector3(45, 0.06, -61), "behavior": Opponent.STRIKER, "heading": Vector3.BACK},
		{"pos": Vector3(51, 0.06, -61), "behavior": Opponent.GUARD, "heading": Vector3.BACK},
	])
