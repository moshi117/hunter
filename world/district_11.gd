extends "res://world/open_district_base.gd"

const ArtLib = preload("res://art_library.gd")
const ScenicKit = preload("res://world/scenic_kit.gd")
const WorldRegistry = preload("res://world/world_registry.gd")
const City := preload("res://world/city_props.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const Storefront := preload("res://world/d7_bookstore.gd")
const ShopDisplay := preload("res://world/d7_shop_display.gd")

func _configure_district() -> void:
	district_id = 11
	district_name = "第十一学区 · 夜间物流港"
	district_short = "第十一学区（夜）"
	district_subtitle = "货运调度与夜间巡航  ·  开放漫游"
	spawn_point = Vector3(0.0, 0.04, 24.0)
	rng.seed = 11011

func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = CC0.make_sky_material("night", 0.58)
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("86a8cc")
	env.ambient_light_energy = 0.54
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 3.8
	env.glow_enabled = true
	env.glow_bloom = 0.09
	env.glow_intensity = 0.38
	env.fog_enabled = true
	env.fog_light_color = Color("18293b")
	env.fog_light_energy = 0.7
	env.fog_density = 0.0030
	env.fog_sky_affect = 0.22
	WorldRegistry.apply_realtime_quality(env, "night")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world_env_node = we

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-40.0, -48.0, 0.0)
	moon.light_color = Color("c8e0ff")
	moon.light_energy = 1.22
	moon.shadow_enabled = true
	moon.directional_shadow_blend_splits = true
	add_child(moon)
	sun_light = moon
	_update_port_shadows()
	GameSession.display_settings.quality_changed.connect(_update_port_shadows)

func _update_port_shadows() -> void:
	WorldRegistry.apply_sun_quality(sun_light)

func _build_world_geometry() -> void:
	var concrete := ArtLib.make_tiled_material("warehouse_floor_concrete.png", Color("a8bcc9"), Vector3.ONE * 0.24, 0.86)
	var asphalt := CC0.make_pbr_material("asphalt", Color("404f5c"), Vector3.ONE * 0.22, 0.88)
	var steel_dark := ArtLib.make_tiled_material("warehouse_catwalk_metal.png", Color("8ca4b5"), Vector3.ONE * 0.36, 0.62, 0.36)
	var container_teal := ArtLib.make_tiled_material("warehouse_crate_teal.png", Color("dceef2"), Vector3.ONE * 0.34, 0.70, 0.18)
	var container_amber := ArtLib.make_tiled_material("warehouse_crate_amber.png", Color("f0e0d0"), Vector3.ONE * 0.34, 0.72, 0.14)
	var container_slate := ArtLib.make_tiled_material("warehouse_wall_corrugated.png", Color("8ea6b8"), Vector3.ONE * 0.32, 0.72, 0.22)
	var lamp_sodium := material("ffd385", 0.35, 0.0, 1.15)
	var beacon_mint := material("76f0c8", 0.32, 0.0, 1.05)

	# Ground berth extends beyond the original logistics apron.
	var width := world_half_extent * 2.0
	solid_box(Vector3(0.0, -0.35, 0.0), Vector3(width, 0.70, width), asphalt, false)
	part(art, 0.0, 0.01, -12.0, 128.0, 0.02, 118.0, concrete, false)

	# Warehouse Complex Exterior Landmark (North-East sector, leading to Warehouse A-D mission!)
	solid_box(Vector3(46.0, 5.5, -42.0), Vector3(38.0, 11.0, 26.0), ArtLib.make_tiled_material("warehouse_wall_corrugated.png", Color("a8bcc8"), Vector3.ONE * 0.22, 0.80, 0.20))
	part(art, 46.0, 8.6, -28.8, 34.0, 0.28, 0.24, beacon_mint, false)
	add_word(art, "第十一学区 · 7号货运仓库", Vector3(46.0, 7.2, -28.7), 0.52, "d9fff0")

	# Stacked Container Yard (West & Central-North) with climbable ramps & elevated crane walkway
	var cont_mats := [container_teal, container_amber, container_slate]
	for row in range(4):
		for col in range(3):
			var cx := -48.0 + col * 14.0
			var cz := -48.0 + row * 18.0
			var stacked := (row + col) % 2 == 0
			solid_box(Vector3(cx, 1.45, cz), Vector3(9.8, 2.9, 3.8), cont_mats[(row + col) % 3], false)
			if stacked:
				solid_box(Vector3(cx, 4.35, cz), Vector3(9.8, 2.9, 3.8), cont_mats[(row + col + 1) % 3], false)

	# Elevated Gantry Crane Catwalk (y = 4.6m spanning x: -24..+24 at z = -14)
	solid_box(Vector3(0.0, 4.45, -14.0), Vector3(48.0, 0.34, 5.2), steel_dark)
	for px: float in [-22.0, 0.0, 22.0]:
		solid_box(Vector3(px, 2.2, -16.2), Vector3(0.8, 4.4, 0.8), steel_dark)
		solid_box(Vector3(px, 2.2, -11.8), Vector3(0.8, 4.4, 0.8), steel_dark)
	ScenicKit.add_dock_crane(art, Vector3(0.0, 0.0, -14.0), container_amber, steel_dark, lamp_sodium)
	part(art, 0.0, 4.9, -11.4, 48.0, 0.14, 0.14, lamp_sodium, false)
	add_ramp(Vector3(24.0, 0.0, -2.0), Vector3(24.0, 4.6, -11.4), 4.4, steel_dark)
	add_ramp(Vector3(-24.0, 0.0, -2.0), Vector3(-24.0, 4.6, -11.4), 4.4, steel_dark)

	# The twelve distant mast heads use emissive meshes. Moonlight supplies the port's real-time shadows.
	for mx: float in [-58.0, -18.0, 18.0, 58.0]:
		for mz: float in [-62.0, 8.0, 48.0]:
			piece(art, Vector3(mx, 5.5, mz), Vector3(0.32, 11.0, 0.32), steel_dark, "column", false)
			part(art, mx, 11.1, mz, 1.8, 0.24, 0.65, lamp_sodium, false)

	# Moonlit North Harbor Canal Water, Safety Lane Lines, Solid Cargo Pallets & Illuminated Night Skyline
	for lx: float in [-10.0, 10.0]:
		part(art, lx, 0.03, 12.0, 0.22, 0.02, 46.0, lamp_sodium, false)
	for cx: float in [-18.5, 18.5]:
		solid_box(Vector3(cx, 0.65, 14.0), Vector3(2.2, 1.3, 1.8), container_amber, false)
		solid_box(Vector3(cx + (2.4 if cx > 0.0 else -2.4), 0.45, 14.2), Vector3(1.6, 0.9, 1.6), container_teal, false)
	var night_water := ScenicKit.make_water_material("2d7f9e", "0d2f4a")
	part(art, 0.0, -0.22, -153.0, 290.0, 0.14, 66.0, night_water, false)
	ScenicKit.add_mooring_quay(art, Vector3(0.0, 0.04, -89.5), steel_dark, beacon_mint)
	for tx: float in [-32.0, -16.0, 16.0, 32.0]:
		ScenicKit.add_scenic_tree(art, Vector3(tx, 0.0, 54.0), "emerald", 1.05)

	var night_glass := ScenicKit.make_curtain_wall("2b5a75", "526c7c", "ffe29c", 1.25)
	var night_wall := CC0.make_pbr_material("arch_panel", Color("506575"), Vector3.ONE * 0.24, 0.78)
	ScenicKit.add_ambient_particles(art, Vector3(0.0, 6.5, 0.0), Vector3(52.0, 5.5, 52.0), 44, "a8e8ff")
	ScenicKit.add_horizon_skyline(art, 167.0, 29, night_glass, night_wall, "76f0c8")
	_build_outer_berth(concrete, steel_dark, lamp_sodium)
	_build_dispatch_booth(steel_dark, beacon_mint)
	for at: Vector3 in [Vector3(41, 0, -26.5), Vector3(51, 0, -26.5), Vector3(-4, 0, 38),
			Vector3(4, 0, 38), Vector3(28.9, 0, -57.0), Vector3(17.5, 0, -62), Vector3(6, 0, -99)]:
		City.place(art, "lamp", at)

func _build_dispatch_booth(metal: Material, beacon: Material) -> void:
	var booth := node_at(art, Vector3(21.8, 0.02, -58.2))
	booth.name = "HarborDispatchBooth"
	var shell := material("5c7780", 0.62, 0.22)
	var trim := material("253e48", 0.55, 0.25)
	var lamp := material("ffe0a7", 0.4, 0.0, 1.45)
	# 值班窗前方保留货箱通道，靠仓库侧设带把手的值班门。
	part(booth, 0, 1.48, -2.80, 5.8, 2.96, 0.25, shell)
	part(booth, 0, 0.075, -1.33, 5.8, 0.15, 3.14, metal)
	part(booth, 0, 2.94, -1.15, 6.2, 0.23, 3.53, trim)
	part(booth, 0, 3.13, 0.51, 5.57, 0.42, 0.26, shell)
	part(booth, 0, 2.88, 0.54, 5.32, 0.048, 0.13, beacon, false)
	part(booth, 0, 2.78, -0.58, 4.87, 0.05, 0.12, lamp, false)
	for side: float in [-1, 1]:
		part(booth, side * 2.79, 1.47, -1.33, 0.21, 2.94, 3.0, shell)
	part(booth, -0.84, 0.57, 0.10, 3.87, 1.14, 0.24, shell)
	var glass := part(booth, -0.84, 1.99, 0.18, 3.84, 1.61, 0.026, Storefront.window_glass(), false)
	glass.name = "DispatchWindowGlass"
	for x: float in [-2.75, -0.84, 1.09, 2.77]:
		part(booth, x, 2.01, 0.21, 0.08, 1.75, 0.09, trim)
	part(booth, 1.95, 1.43, 0.12, 1.53, 2.84, 0.18, trim)
	part(booth, 1.95, 1.67, 0.22, 1.29, 2.11, 0.03, shell)
	part(booth, 2.35, 1.15, 0.26, 0.085, 0.23, 0.06, metal)
	for x: float in [-1.79, 0.06]:
		ShopDisplay.place(booth, self, "counter", x, 1, trim)
	Storefront.add_display_light(booth, -0.80, Color("ffdaa2"), 4.6)
	word(booth, "北泊位 · 港湾调度", Vector3(0, 3.15, 0.647), 0.29, "fff1d6", 6)
	City.collider(booth, Vector3(0, 1.5, -1.35), Vector3(5.8, 3.0, 3.0))

func _build_outer_berth(concrete: Material, metal: Material, beacon: Material) -> void:
	var timber := Surfaces.pbr("wood", Color("c8cec3"), 0.31)
	solid_box(Vector3(-63, 2.48, -103), Vector3(32, 0.48, 9.2), timber, true)
	add_ramp(Vector3(-41, 0, -88), Vector3(-47, 2.72, -101), 5.5, metal)
	City.railing(art, colliders, Vector3(-63, 2.72, -107.6), 32)
	City.railing(art, colliders, Vector3(-79, 2.72, -103), 9.2, PI * 0.5)
	solid_box(Vector3(-64, 1.15, -103), Vector3(2.8, 2.30, 4.0), concrete, false)
	for x: float in [-73, -59, -49]:
		City.place(art, "lamp", Vector3(x, 2.72, -106.3), PI)
		part(art, x, 3.04, -107.4, 0.68, 0.15, 0.16, beacon, false)
	for x: float in [-22, 0, 22, 44]:
		City.place(art, "sheltered_bench", Vector3(x, 0, -110.0), PI)
		City.place(art, "signal", Vector3(x + 6, 0, -98.0), PI)
	City.railing(art, colliders, Vector3(0, 0, -117.1), 82)
	add_word(art, "北泊位观测台", Vector3(-60, 4.18, -103), 0.33, "ffe0af")

func _populate_open_world() -> void:
	add_rail_station_kiosk(Vector3(0.0, 0.0, 38.0), "物流港站")
	add_wind_turbine(Vector3(-76.0, 0.0, -72.0), 42.0, 0.52)
	add_wind_turbine(Vector3(76.0, 0.0, -70.0), 38.0, 0.64)
	hub.add_anchor("d11_outer_berth", "北泊位观测台", Vector3(-64, 2.72, -103))

	# Teleport Anchors
	hub.add_anchor("d11_port", "物流港电车站前", Vector3(-6.8, 0.0, 30.0), true)
	hub.add_anchor("d11_crane", "高架起重栈道", Vector3(0.0, 4.62, -14.0), false)
	hub.add_anchor("d11_depot_gate", "7号仓库装卸口", Vector3(36.0, 0.0, -24.0), false)

	# Collectibles

	# Air-current jump pads & crane catwalk night sprint

	# Night logistics patrol drones & automated port sweepers
	hub.add_patrol_drone(Vector3(0.0, 0.0, -14.0), 32.0, 18.0, 12.8, 0.40, 0.0)
	hub.add_patrol_drone(Vector3(38.0, 0.0, -34.0), 18.0, 16.0, 13.5, 0.35, 1.9)
	hub.add_patrol_drone(Vector3(-36.0, 0.0, -26.0), 22.0, 22.0, 11.2, 0.46, 3.8)
	hub.add_cleaning_bot(Vector3(-18.0, 0.0, 26.0), Vector3(18.0, 0.0, 26.0), 1.5, 0.2)
	hub.add_cleaning_bot(Vector3(24.0, 0.0, -24.0), Vector3(24.0, 0.0, 14.0), 1.6, 0.9)

	if not GameSession.city_life_unlocked():
		add_portal(
			Vector3(46.0, 0.0, -26.5),
			"7 号仓库入口",
			"进入仓库接应测定技师",
			func() -> void:
				if GameSession.prologue_lesson_done():
					GameSession.start_warehouse_battle()
				else:
					hub.show_toast("请先到第七学区外围实验栋完成首日外聘课。", 4.2)
		)
