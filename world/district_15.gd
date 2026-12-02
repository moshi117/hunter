extends "res://world/open_district_base.gd"

const ArtLib = preload("res://art_library.gd")
const ScenicKit = preload("res://world/scenic_kit.gd")
const City := preload("res://world/city_props.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const Storefront := preload("res://world/d7_bookstore.gd")
const RECEIPT_PATH := "res://data/world/festival_receipt_display.json"
const RECEIPT_STAND := Vector3(21.0, 0.0, 37.8)
const RECEIPT_POINT := RECEIPT_STAND + Vector3(0.0, 0.0, 1.3)

var _receipt_config: Dictionary
var _receipt_paper: StandardMaterial3D
var _receipt_title: Label3D
var _receipt_line := ""

func _configure_district() -> void:
	district_id = 15
	district_name = "第十五学区 · 钻石商业广场"
	district_short = "第十五学区（傍晚）"
	district_subtitle = "大霸星祭商业环廊  ·  黄昏漫游"
	spawn_point = Vector3(0.0, 0.04, 22.0)
	rng.seed = 15015

func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = CC0.make_sky_material("evening", 0.96)
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f0bfa0")
	env.ambient_light_energy = 0.56
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 3.8
	env.glow_enabled = true
	env.glow_bloom = 0.08
	env.glow_intensity = 0.34
	env.fog_enabled = true
	env.fog_light_color = Color("d89b7e")
	env.fog_light_energy = 0.72
	env.fog_density = 0.0020
	env.fog_sky_affect = 0.1
	const WorldRegistry = preload("res://world/world_registry.gd")
	WorldRegistry.apply_realtime_quality(env, "evening")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world_env_node = we

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18.0, -118.0, 0.0)
	sun.light_color = Color("ffc88c")
	sun.light_energy = 1.78
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 76.0
	WorldRegistry.apply_sun_quality(sun)
	add_child(sun)
	sun_light = sun

func _build_world_geometry() -> void:
	var plaza_stone := Surfaces.pbr("paver", Color("f2e2d2"), 0.28)
	var asphalt := CC0.make_pbr_material("asphalt", Color("6b7685"), Vector3.ONE * 0.22, 0.86)
	var facade_warm := CC0.make_pbr_material("plaster", Color("f5e7d8"), Vector3.ONE * 0.24, 0.78)
	var facade_cool := Surfaces.pbr("concrete", Color("d4dfe6"), 0.24)
	var glass_sunset := ScenicKit.make_curtain_wall("528ea8", "e5dcd4", "ffd085", 0.65)
	var neon_cyan := material("76ebff", 0.3, 0.0, 1.05)
	var neon_amber := material("ffbf69", 0.3, 0.0, 0.95)
	var width := world_half_extent * 2.0
	solid_box(Vector3(0.0, -0.35, 0.0), Vector3(width, 0.70, width), asphalt, false)
	part(art, 0.0, 0.01, 0.0, 112.0, 0.02, 112.0, plaza_stone, false)

	# Central Diamondoid Media Tower centerpiece (z = -24)
	ScenicKit.add_diamond_tower(art, colliders, Vector3(0.0, 0.0, -24.0), glass_sunset, facade_cool)
	add_word(art, "第十五学区 · 钻石广场", Vector3(0.0, 5.4, -15.4), 0.56, "fff0cf")

	# Two-tier Commercial Shopping Promenade + Glass-Roof Skybridge
	solid_box(Vector3(-28.0, 3.85, -4.0), Vector3(14.0, 0.34, 48.0), plaza_stone)
	solid_box(Vector3(28.0, 3.85, -4.0), Vector3(14.0, 0.34, 48.0), plaza_stone)
	solid_box(Vector3(0.0, 3.85, 8.0), Vector3(44.0, 0.34, 6.2), plaza_stone)
	ScenicKit.add_glass_skybridge_canopy(art, Vector3(0.0, 4.02, 8.0), 42.0, 6.2, 4.02)

	# Walkable ramps up to the East & West upper decks
	add_ramp(Vector3(-28.0, 0.0, 28.0), Vector3(-28.0, 4.0, 19.0), 5.4, facade_cool)
	add_ramp(Vector3(28.0, 0.0, 28.0), Vector3(28.0, 4.0, 19.0), 5.4, facade_cool)

	# Rooftop Air-Burst Parkour platforms (West upper deck -> higher sky lounge at y = 6.6m)
	solid_box(Vector3(-34.0, 5.4, -34.0), Vector3(8.5, 0.36, 8.5), facade_warm)
	solid_box(Vector3(-20.0, 6.5, -42.0), Vector3(9.5, 0.36, 9.5), facade_warm)
	part(art, -20.0, 6.9, -37.2, 9.2, 0.12, 0.12, neon_amber, false)

	# Evening Scenic Fountain in South-West plaza
	ScenicKit.add_scenic_fountain(art, colliders, Vector3(-26.0, 0.0, 48.0), 5.4)

	# Surrounding commercial anime skyscrapers framing the 184m plaza
	for side: int in [-1, 1]:
		for i in range(6):
			var z := -62.0 + i * 24.0
			var x: float = float(side) * 56.0
			var h := 16.0 + float((i * 3 + (1 if side > 0 else 0)) % 4) * 6.5
			ScenicKit.add_anime_tower(art, colliders, Vector3(x, 0.0, z), 17.0, 17.0, h, glass_sunset, facade_warm if i % 2 == 0 else facade_cool, "76ebff" if i % 2 == 0 else "ffbf69")
	for i in range(5):
		var x := -52.0 + i * 26.0
		var h := 20.0 + float(i % 3) * 6.5
		ScenicKit.add_anime_tower(art, colliders, Vector3(x, 0.0, -72.0), 18.0, 15.5, h, glass_sunset, facade_cool if i % 2 == 0 else facade_warm, "ffbf69")

	# Autumn-gold & sakura trees along the sunset promenade
	for tp in [
		[Vector3(-15.0, 0.0, 32.0), "autumn", 1.10],
		[Vector3(15.0, 0.0, 32.0), "autumn", 1.10],
		[Vector3(-15.0, 0.0, 52.0), "sakura", 1.05],
		[Vector3(15.0, 0.0, 52.0), "sakura", 1.05],
		[Vector3(-40.0, 0.0, 38.0), "autumn", 1.15],
		[Vector3(-40.0, 0.0, 58.0), "sakura", 1.10],
		[Vector3(16.0, 0.0, -40.0), "autumn", 1.10],
		[Vector3(-16.0, 0.0, -40.0), "sakura", 1.10],
	]:
		ScenicKit.add_scenic_tree(art, tp[0], str(tp[1]), float(tp[2]))

	# Illuminated street lamps, outdoor cafe terraces & blooming flowerbeds along main promenade
	for sx: float in [-12.0, 12.0]:
		for z: float in [-44.0, -28.0, -12.0, 18.0, 34.0, 50.0]:
			City.place(art, "lamp", Vector3(sx, 0, z), PI * 0.5 if sx > 0 else -PI * 0.5)
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(-11.0, 0.0, 24.0), "ffe7cc")
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(11.0, 0.0, 24.0), "d8f2f5")
	ScenicKit.add_plaza_cafe_cluster(art, Vector3(11.0, 0.0, 14.0), "ffe7cc")
	ScenicKit.add_flowerbed_island(art, Vector3(0.0, 0.0, -6.0), 9.0)
	ScenicKit.add_flowerbed_island(art, Vector3(-10.0, 0.0, 40.0), 6.0)
	ScenicKit.add_flowerbed_island(art, Vector3(10.0, 0.0, 40.0), 6.0)
	ScenicKit.add_vending_and_kiosk(art, colliders, Vector3(13.5, 0.0, 31.0), -PI * 0.5)
	ScenicKit.add_vending_and_kiosk(art, colliders, Vector3(-14.5, 0.0, 31.0), PI * 0.5)
	var dessert := node_at(art, Vector3(-44.5, 0.02, -14.0), PI * 0.5)
	dessert.name = "DessertStorefront"
	Storefront.build(dessert, self, 11.6, facade_warm, "杏糖甜品铺")
	var gallery := node_at(art, Vector3(44.5, 0.02, -14.0), -PI * 0.5)
	gallery.name = "GalleryStorefront"
	Storefront.build(gallery, self, 11.6, facade_cool, "橱窗展览室")
	for z: float in [-7.55, 6.40, 12.25]:
		City.place(art, "lamp", Vector3(-38.4, 0, z), PI * 0.5)
	var alley := node_at(art, Vector3(-39.0, 0.02, 7.06), PI * 0.5)
	var frame := material("344359", 0.59, 0.16)
	part(alley, 0, 3.37, 0, 5.12, 0.48, 0.25, frame)
	part(alley, 0, 3.60, 0.13, 4.9, 0.046, 0.048, material("fa82b0", 0.3, 0.0, 1.25), false)
	part(alley, 0, 3.15, 0.13, 4.9, 0.045, 0.048, neon_cyan, false)
	for x: float in [-2.42, 2.42]:
		part(alley, x, 1.58, 0, 0.16, 3.16, 0.25, frame)
		City.collider(alley, Vector3(x, 1.58, 0), Vector3(0.16, 3.16, 0.25))
	word(alley, "西廊 · 夜间通道", Vector3(0, 3.38, 0.138), 0.23, "d2f6ff")

	ScenicKit.add_ambient_particles(art, Vector3(0.0, 7.0, 6.0), Vector3(54.0, 6.0, 54.0), 44, "ffe0a6")
	ScenicKit.add_horizon_skyline(art, 157.0, 22, glass_sunset, facade_cool, "ffbf69")
	_build_reflection_plaza(plaza_stone, facade_cool)

func _build_reflection_plaza(paving: Material, shell: Material) -> void:
	var timber := Surfaces.pbr("wood", Color("edd0a5"), 0.29)
	part(art, 0, 0.018, 91, 80.0, 0.036, 37.0, paving, false)
	part(art, 0, 0.042, 92, 31.6, 0.041, 10.0, ScenicKit.make_water_material("adc3d8", "6b81a2"), false)
	for z: float in [86.5, 97.5]:
		City.railing(art, null, Vector3(0, 0.03, z), 32)
	for side: float in [-1, 1]:
		var x := side * 28.0
		solid_box(Vector3(x, 2.49, 94.5), Vector3(14, 0.32, 19), timber, false)
		add_ramp(Vector3(x, 0, 68), Vector3(x, 2.65, 85), 5.8, paving)
		City.railing(art, colliders, Vector3(x + side * 7.0, 2.65, 94.5), 19, PI * 0.5)
		City.railing(art, colliders, Vector3(x, 2.65, 104.0), 14)
		ScenicKit.add_plaza_cafe_cluster(art, Vector3(x, 2.65, 96.5), "f2d9c4")
		City.place(art, "sheltered_bench", Vector3(side * 21, 0.02, 82.1))
		ScenicKit.add_scenic_tree(art, Vector3(side * 41, 0.0, 100), "autumn", 1.28)
		solid_box(Vector3(x + side*5.3, 1.21, 100), Vector3(0.6, 2.43, 0.6), shell, false)
	add_word(art, "南街水景广场", Vector3(0, 2.9, 100.35), 0.33, "ffe9ce")

func _setup_receipt_stand() -> void:
	if not FileAccess.file_exists(RECEIPT_PATH):
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECEIPT_PATH))
	if not raw is Dictionary or not raw.get("pending") is Dictionary or not raw.get("routes") is Dictionary:
		return
	_receipt_config = raw
	var frame := material("40545c", 0.55, 0.25)
	var at := RECEIPT_STAND
	for dx: float in [-0.80, 0.80]:
		solid_box(at + Vector3(dx, 1.14, 0), Vector3(0.065, 2.28, 0.12), frame, false)
		piece(art, at + Vector3(dx, 0.045, 0.02), Vector3(0.26, 0.09, 0.48), frame, "box", false)
	solid_box(at + Vector3.UP * 1.93, Vector3(1.83, 0.64, 0.13), frame, false)
	_receipt_paper = StandardMaterial3D.new()
	_receipt_paper.roughness = 0.81
	piece(art, at + Vector3(0, 1.93, 0.084), Vector3(1.69, 0.52, 0.034), _receipt_paper, "box", false)
	_receipt_title = add_word(art, "", at + Vector3(0, 1.93, 0.11), 0.16, "263840")
	_receipt_title.outline_size = 0
	_receipt_title.no_depth_test = false
	# 保留室外步行通道。交接点和查阅点分开，避免登记前抢占 E 操作。
	_refresh_receipt()
	portals.append({"pos": RECEIPT_POINT, "prompt": "查看休息点回执", "callback": func() -> void:
		hub.open_notice(_receipt_title.text, _receipt_line)
	})
	hub.city_case_step_committed.connect(_on_receipt_step)

func _on_receipt_step(step_id: String) -> void:
	if _receipt_config["routes"].has(step_id):
		_refresh_receipt()

func _refresh_receipt() -> void:
	var choices: Dictionary = GameSession.city_case_progress.get("choices", {})
	var routes: Dictionary = _receipt_config["routes"]
	var record: Dictionary = _receipt_config["pending"]
	for step_id: String in routes:
		if choices.has(step_id):
			record = routes[step_id]
			break
	_receipt_title.text = str(record.get("title", "交接回执"))
	_receipt_paper.albedo_color = Color.from_string("#" + str(record.get("color", "")), Color("e3ebe5"))
	_receipt_line = str(record.get("line", ""))

func _populate_open_world() -> void:
	_setup_receipt_stand()
	add_rail_station_kiosk(Vector3(0.0, 0.0, 34.0), "钻石商业站")
	add_wind_turbine(Vector3(-74.0, 0.0, -68.0), 40.0, 0.65)
	add_wind_turbine(Vector3(74.0, 0.0, -64.0), 36.0, 0.80)
	add_wind_turbine(Vector3(78.0, 0.0, 58.0), 38.0, 0.58)

	# Teleport Anchors
	hub.add_anchor("d15_plaza", "钻石站前广场", Vector3(-6.5, 0.0, 26.0), true)
	hub.add_anchor("d15_diamond", "钻石塔观景廊", Vector3(0.0, 4.02, 8.0), false)
	hub.add_anchor("d15_skydeck", "西翼空中露台", Vector3(-20.0, 6.68, -42.0), false)
	hub.add_anchor("d15_reflections", "南街水景高台", Vector3(28, 2.65, 93))

	# Collectibles

	# Air-current jump pads & skydeck time trial

	# Ambient media drones & promenade cleaning bots
	hub.add_patrol_drone(Vector3(0.0, 0.0, -24.0), 26.0, 22.0, 14.0, 0.44, 0.4)
	hub.add_patrol_drone(Vector3(0.0, 0.0, 20.0), 34.0, 16.0, 10.5, 0.36, 2.2)
	hub.add_patrol_drone(Vector3(-34.0, 0.0, -10.0), 16.0, 24.0, 11.5, 0.48, 4.0)
	hub.add_cleaning_bot(Vector3(-10.0, 0.0, 46.0), Vector3(14.0, 0.0, 46.0), 1.6, 0.0)
	hub.add_cleaning_bot(Vector3(24.0, 4.02, -20.0), Vector3(24.0, 4.02, 10.0), 1.4, 0.6)
	hub.add_cleaning_bot(Vector3(-24.0, 4.02, -20.0), Vector3(-24.0, 4.02, 10.0), 1.4, 1.2)
