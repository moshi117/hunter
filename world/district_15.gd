extends "res://world/open_district_base.gd"

const ArtLib = preload("res://art_library.gd")

func _configure_district() -> void:
	district_id = 15
	district_name = "第十五学区 · 钻石商业广场"
	district_short = "第十五学区（傍晚）"
	district_subtitle = "大霸星祭商业环廊  ·  黄昏漫游"
	spawn_point = Vector3(0.0, 0.04, 22.0)
	world_half_extent = 92.0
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
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world_env_node = we

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-22.0, -118.0, 0.0)
	sun.light_color = Color("ffc88c")
	sun.light_energy = 1.68
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 46.0
	add_child(sun)
	sun_light = sun

func _build_world_geometry() -> void:
	var plaza_stone := ArtLib.make_tiled_material("street_pavement_clean.png", Color("f2e2d2"), Vector3.ONE * 0.28, 0.80)
	var asphalt := CC0.make_pbr_material("asphalt", Color("6b7685"), Vector3.ONE * 0.22, 0.86)
	var facade_warm := CC0.make_pbr_material("plaster", Color("f2e4d5"), Vector3.ONE * 0.24, 0.78)
	var facade_cool := CC0.make_pbr_material("concrete", Color("c9d7e0"), Vector3.ONE * 0.24, 0.75)
	var glass_blue := material("4c8499", 0.18, 0.42)
	var neon_cyan := material("76ebff", 0.3, 0.0, 1.05)
	var neon_amber := material("ffbf69", 0.3, 0.0, 0.95)
	var trim_teal := material("3b6c7a", 0.48, 0.25)

	# Full 184m x 184m walkable ground + central promenade
	solid_box(Vector3(0.0, -0.35, 0.0), Vector3(184.0, 0.70, 184.0), asphalt, false)
	part(art, 0.0, 0.01, 0.0, 112.0, 0.02, 112.0, plaza_stone, false)

	# Central Diamondoid Media Tower centerpiece (z = -24)
	solid_box(Vector3(0.0, 2.0, -24.0), Vector3(16.0, 4.0, 16.0), facade_cool)
	part(art, 0.0, 19.0, -24.0, 12.0, 30.0, 12.0, glass_blue, false)
	part(art, 0.0, 36.5, -24.0, 8.2, 7.0, 8.2, facade_warm, false)
	part(art, 0.0, 4.4, -15.8, 13.4, 0.45, 0.35, neon_cyan, false)
	part(art, 0.0, 14.0, -17.8, 12.6, 0.38, 0.32, neon_amber, false)
	add_word(art, "第十五学区 · 钻石广场", Vector3(0.0, 5.4, -15.7), 0.56, "fff0cf")

	# Two-tier Commercial Shopping Promenade (East & West decks at y = 4.0m with ramps + connecting skybridge!)
	solid_box(Vector3(-28.0, 3.85, -4.0), Vector3(14.0, 0.34, 48.0), plaza_stone)
	solid_box(Vector3(28.0, 3.85, -4.0), Vector3(14.0, 0.34, 48.0), plaza_stone)
	solid_box(Vector3(0.0, 3.85, 8.0), Vector3(44.0, 0.34, 6.2), plaza_stone)
	part(art, 0.0, 4.45, 11.0, 44.0, 0.16, 0.16, neon_cyan, false)
	part(art, 0.0, 4.45, 5.0, 44.0, 0.16, 0.16, neon_cyan, false)

	# Walkable ramps up to the East & West upper decks
	add_ramp(Vector3(-28.0, 0.0, 28.0), Vector3(-28.0, 4.0, 19.0), 5.4, facade_cool)
	add_ramp(Vector3(28.0, 0.0, 28.0), Vector3(28.0, 4.0, 19.0), 5.4, facade_cool)

	# Rooftop Air-Burst Parkour platforms (West upper deck -> higher sky lounge at y = 6.6m)
	solid_box(Vector3(-34.0, 5.4, -34.0), Vector3(8.5, 0.36, 8.5), facade_warm)
	solid_box(Vector3(-20.0, 6.5, -42.0), Vector3(9.5, 0.36, 9.5), facade_warm)
	part(art, -20.0, 6.9, -37.2, 9.2, 0.12, 0.12, neon_amber, false)

	# Surrounding commercial blocks framing the 184m plaza
	for side: int in [-1, 1]:
		for i in range(6):
			var z := -62.0 + i * 24.0
			var x: float = float(side) * 56.0
			var h := 14.0 + float((i * 3 + (1 if side > 0 else 0)) % 4) * 5.5
			solid_box(Vector3(x, h * 0.5, z), Vector3(18.0, h, 18.0), facade_warm if i % 2 == 0 else facade_cool, false)
			part(art, x - float(side) * 9.15, 4.6, z, 0.25, 0.36, 16.0, neon_cyan if i % 2 == 0 else neon_amber, false)
			part(art, x - float(side) * 9.12, h * 0.55, z, 0.22, h * 0.45, 13.5, glass_blue, false)
	for i in range(5):
		var x := -52.0 + i * 26.0
		var h := 16.0 + float(i % 3) * 6.0
		solid_box(Vector3(x, h * 0.5, -72.0), Vector3(19.0, h, 16.0), facade_cool if i % 2 == 0 else facade_warm, false)
		part(art, x, 5.2, -63.8, 17.0, 0.36, 0.25, neon_amber, false)

	# Illuminated street lamps & planter benches along main promenade
	for sx: float in [-12.0, 12.0]:
		for z: float in [-44.0, -28.0, -12.0, 18.0, 34.0, 50.0]:
			piece(art, Vector3(sx, 2.4, z), Vector3(0.22, 4.8, 0.22), trim_teal, "column", false)
			part(art, sx, 4.85, z, 0.85, 0.16, 0.35, neon_amber, false)

func _populate_open_world() -> void:
	add_rail_station_kiosk(Vector3(0.0, 0.0, 34.0), "钻石商业站")
	add_wind_turbine(Vector3(-74.0, 0.0, -68.0), 40.0, 0.65)
	add_wind_turbine(Vector3(74.0, 0.0, -64.0), 36.0, 0.80)
	add_wind_turbine(Vector3(78.0, 0.0, 58.0), 38.0, 0.58)

	# Teleport Anchors
	hub.add_anchor("d15_plaza", "钻石站前广场", Vector3(-6.5, 0.0, 26.0), true)
	hub.add_anchor("d15_diamond", "钻石塔观景廊", Vector3(0.0, 4.02, 8.0), false)
	hub.add_anchor("d15_skydeck", "西翼空中露台", Vector3(-20.0, 6.68, -42.0), false)

	# Collectibles
	hub.add_collectible("d15_c1", "商业环廊试跑日志", Vector3(28.0, 4.02, -16.0))
	hub.add_collectible("d15_c2", "钻石塔广播频段", Vector3(-28.0, 4.02, -18.0))
	hub.add_collectible("d15_c3", "屋顶跃迁观测点", Vector3(-20.0, 6.68, -44.5))
	hub.add_collectible("d15_c4", "南街夕阳摄影位", Vector3(24.0, 0.0, 54.0))

	# Air-current jump pads & skydeck time trial
	hub.add_jump_pad(Vector3(-16.0, 0.0, 14.0), Vector3(-2.5, 12.6, 0.0), "西廊气浪风场")
	hub.add_jump_pad(Vector3(-28.0, 4.02, -24.0), Vector3(-2.0, 11.4, -3.5), "空中露台风场")
	var d15_rings: Array[Vector3] = [
		Vector3(-16.0, 3.0, 10.0),
		Vector3(0.0, 5.2, 8.0),
		Vector3(24.0, 5.2, 4.0),
		Vector3(28.0, 5.2, -16.0),
		Vector3(14.0, 2.2, -24.0),
	]
	hub.add_time_trial("d15_diamond_run", "钻石商业环廊试跑", Vector3(-12.0, 0.0, 20.0), d15_rings, 38.0)

	# Ambient media drones & promenade cleaning bots
	hub.add_patrol_drone(Vector3(0.0, 0.0, -24.0), 26.0, 22.0, 14.0, 0.44, 0.4)
	hub.add_patrol_drone(Vector3(0.0, 0.0, 20.0), 34.0, 16.0, 10.5, 0.36, 2.2)
	hub.add_patrol_drone(Vector3(-34.0, 0.0, -10.0), 16.0, 24.0, 11.5, 0.48, 4.0)
	hub.add_cleaning_bot(Vector3(-10.0, 0.0, 46.0), Vector3(14.0, 0.0, 46.0), 1.6, 0.0)
	hub.add_cleaning_bot(Vector3(24.0, 4.02, -20.0), Vector3(24.0, 4.02, 10.0), 1.4, 0.6)
	hub.add_cleaning_bot(Vector3(-24.0, 4.02, -20.0), Vector3(-24.0, 4.02, 10.0), 1.4, 1.2)

	# Open-world seamless combat zone (East Plaza evening sparring)
	add_combat_zone(
		"d15_sparring",
		"商业广场 · 傍晚体术切磋",
		Vector3(34.0, 1.1, 46.0),
		Vector3(6.0, 2.2, 6.0),
		Rect2(16.0, 30.0, 36.0, 32.0),
		[
			{"pos": Vector3(31.0, 0.06, 40.0), "behavior": Opponent.STRIKER, "heading": Vector3.BACK},
			{"pos": Vector3(37.0, 0.06, 40.0), "behavior": Opponent.GUARD, "heading": Vector3.BACK},
			{"pos": Vector3(34.0, 0.06, 36.0), "behavior": Opponent.RANGED, "heading": Vector3.BACK},
		]
	)
