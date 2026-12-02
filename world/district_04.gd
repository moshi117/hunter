extends "res://world/open_district_base.gd"

const ColdChainHall := preload("res://art/districts/d04/cold_chain_hall.glb")
const City := preload("res://world/city_props.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const Scenic := preload("res://world/scenic_kit.gd")
const Storefront := preload("res://world/d7_bookstore.gd")
const CANAL_WEST := 29.0
const CANAL_EAST := 34.0
const CANAL_NORTH := -39.0
const CANAL_SOUTH := 36.0
const STATION := Vector3(0, 0, 44)
const LOADING_HALL := Vector3(-13, 0, -22)

func _ready() -> void:
	super._ready()
	var tree_light := get_node_or_null("CanalWalk") as OmniLight3D
	if tree_light != null:
		tree_light.shadow_enabled = true
		tree_light.distance_fade_shadow = 28.0

func _configure_district() -> void:
	district_id = 4
	district_name = "第四学区 · 食品批发街"
	district_short = "第四学区"
	district_subtitle = "站前食品街 · 冷库验收场"
	spawn_point = STATION + Vector3(0, 0.07, -4.25)
	rng.seed = 4404

func _build_environment() -> void:
	world_env_node = WorldEnvironment.new()
	world_env_node.environment = Environment.new()
	add_child(world_env_node)
	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 62.0
	add_child(sun_light)
	RegistryBase.apply_time_atmosphere(world_env_node, sun_light, "day", CC0)

func _build_world_geometry() -> void:
	var asphalt := Surfaces.pbr("asphalt", Color("8c9ba1"), 0.33)
	var paver := Surfaces.pbr("paver", Color("e6dfcf"), 0.34)
	var green := CC0.make_pbr_material("grass", Color("a1ba84"), Vector3.ONE * 0.22, 0.89)
	var walls := Surfaces.pbr("concrete", Color("e4e9de"), 0.45)
	var cold := material("4b887d", 0.61)
	var metal := material("495f68", 0.52, 0.20)
	var paint := material("f1e9d3", 0.92)
	_build_canal(green, paver, metal)
	solid_box(Vector3(0, -0.09, 4), Vector3(14, 0.12, 93), asphalt, false)
	solid_box(Vector3(-18, -0.09, -11), Vector3(38, 0.12, 31), asphalt, false)
	solid_box(Vector3(14, -0.14, 5), Vector3(14, 0.28, 52), paver, false)
	solid_box(Vector3(-27, -0.14, 14), Vector3(40, 0.28, 18), paver, false)
	solid_box(Vector3(0, -0.14, 38), Vector3(34, 0.28, 14), paver, false)
	for z in range(-35, 31, 5):
		part(art, 0.0, -0.025, float(z), 0.12, 0.009, 2.55, paint, false)
	for x in range(-6, 7):
		part(art, float(x), -0.024, 28.82, 0.63, 0.009, 2.7, paint, false)

	var hall := ColdChainHall.instantiate() as Node3D
	hall.position = LOADING_HALL
	art.add_child(hall)
	add_word(art, "低温验收 · A", LOADING_HALL + Vector3(-12.4, 4.47, 4.97), 0.20, "f6fffb")
	add_word(art, "低温验收 · B", LOADING_HALL + Vector3(-4.16, 4.47, 4.97), 0.20, "f6fffb")
	add_ramp(Vector3(-30.1, 0, -15.0), Vector3(-27.2, 0.64, -19.7), 1.7, paver)
	for x: float in [-28, -19.6, -11.2, -2.8]:
		for z: float in [-14.1, -9.2]:
			part(art, x, -0.023, z, 0.11, 0.011, 4.9, paint, false)
	for x: float in [-23.5, -18.7]:
		_stack_bins(Vector3(x, 0, -4.75), cold, paint, metal)

	_build_market(walls, cold, metal)
	for z: float in [26, 15, 3, -9, -20, -33]:
		City.place(art, "lamp", Vector3(6.28, 0, z))
	for z: float in [29, 18, 5, -10]:
		var tree_at := Vector3(26.1, 0, z)
		Scenic.add_scenic_tree(art, tree_at, "emerald", 0.89)
		City.collider(colliders, tree_at + Vector3.UP * 0.17, Vector3(1.58, 0.34, 1.58))
	City.place(art, "sheltered_bench", Vector3(-12.0, 0, 39))
	var glass := Scenic.make_curtain_wall("5e919c", "e1e7dc", "efcca0", 0.12)
	for z: float in [-44, -20, 5, 27]:
		Scenic.add_anime_tower(art, colliders, Vector3(48, 0, z), 15, 15, 14.5 + rng.randf() * 7.5, glass, walls)
	Scenic.add_horizon_skyline(art, 103, 15, glass, walls, "b2d5cd", 0.60)

func _build_canal(lawn: Material, paving: Material, rim: Material) -> void:
	var canal_x := (CANAL_EAST + CANAL_WEST) * 0.5
	var canal_z := (CANAL_SOUTH + CANAL_NORTH) * 0.5
	var width := CANAL_EAST - CANAL_WEST
	var length := CANAL_SOUTH - CANAL_NORTH
	var edge := world_half_extent
	# 地基在渠口断开，渠底仍有浅水回收面，过桥路线保持连通。
	for band: Vector2 in [Vector2(-edge, CANAL_WEST), Vector2(CANAL_EAST, edge)]:
		solid_box(Vector3((band.x + band.y) * 0.5, -0.26, 0), Vector3(band.y - band.x, 0.44, 2 * edge), lawn, false)
	for band: Vector2 in [Vector2(-edge, CANAL_NORTH), Vector2(CANAL_SOUTH, edge)]:
		solid_box(Vector3(canal_x, -0.26, (band.x + band.y) * 0.5), Vector3(width, 0.44, band.y - band.x), lawn, false)
	solid_box(Vector3(canal_x, -0.34, canal_z), Vector3(width, 0.16, length), paving, false)
	var water := Scenic.make_water_material("729d9b", "385e73")
	var ribbon := part(art, canal_x, -0.16, canal_z, width, 0.024, length, water, false)
	ribbon.name = "MarketCanalWater"
	for x: float in [26.5, 36.5]:
		solid_box(Vector3(x, -0.13, canal_z), Vector3(5, 0.30, length), paving, false)
	for x: float in [CANAL_WEST, CANAL_EAST]:
		for band: Vector2 in [Vector2(CANAL_NORTH, -22.2), Vector2(-17.8, 21.5), Vector2(26.5, CANAL_SOUTH)]:
			City.railing(art, colliders, Vector3(x, 0.02, (band.x + band.y) * 0.5), band.y - band.x, PI * 0.5)
	for z: float in [-20, 24]:
		solid_box(Vector3(canal_x, -0.05, z), Vector3(width + 0.25, 0.17, 4.35), paving, false)
		for side: float in [-1, 1]:
			part(art, canal_x, 0.084, z + side * 2.07, width + 0.25, 0.05, 0.11, rim, false)
	for z: float in [-27, -13, 10, 32]:
		City.place(art, "lamp", Vector3(28.45, 0.02, z), -PI * 0.5)

func _build_market(walls: Material, cold: Material, metal: Material) -> void:
	# 由橱窗自己的碰撞围住展示空间，主楼从陈列间后方封闭。
	solid_box(Vector3(21.27, 2.28, 1), Vector3(4.64, 4.56, 33), walls)
	solid_box(Vector3(17.68, 4.08, 1), Vector3(2.56, 0.96, 33), walls)
	for index in 3:
		var z := -10.0 + index * 11.0
		var storefront := node_at(art, Vector3(16.35, 0, z), -PI * 0.5)
		storefront.name = "MarketStorefront%d" % index
		var caption: String = ["駅前ベーカリー", "杏糖甜品铺", "駅前ベーカリー"][index]
		Storefront.build(storefront, self, 10.9, walls, caption, true)
	# 保留檐下步行空间，雨棚和柱子单独处理碰撞。
	solid_box(Vector3(13.70, 3.52, 1.0), Vector3(5.45, 0.26, 34.8), cold)
	for z: float in [-15.95, -8.0, 0.0, 8.0, 17.85]:
		solid_box(Vector3(10.98, 1.67, z), Vector3(0.25, 3.34, 0.25), metal, false)
	part(art, 10.91, 3.41, 1, 0.17, 0.13, 34.8, metal, false)
	add_word(art, "站前食品批发", Vector3(10.9, 3.6, 15.0), 0.39, "ffffea").rotation.y = -PI * 0.5


func _stack_bins(at: Vector3, shell: Material, trim: Material, dark: Material) -> void:
	solid_box(at + Vector3.UP * 0.12, Vector3(2.1, 0.24, 1.2), dark, false)
	for layer in range(3):
		var y := 0.38 + layer * 0.36
		for x: float in [-0.49, 0.49]:
			part(art, at.x + x, y, at.z, 0.88, 0.32, 1.05, shell, false)
			part(art, at.x + x, y + 0.145, at.z, 0.92, 0.07, 1.10, trim, false)
			part(art, at.x + x, y + 0.04, at.z + 0.532, 0.30, 0.045, 0.021, dark, false)
	City.collider(colliders, at + Vector3.UP * 0.72, Vector3(1.9, 1.08, 1.10))

func _populate_open_world() -> void:
	add_rail_station_kiosk(STATION, "食品街站")
	hub.add_anchor("d04_station", "批发街站前", Vector3(-5.4, 0.05, 36), true)
	hub.add_anchor("d04_loading", "低温验收场", Vector3(-12, 0.05, -10))
	hub.add_cleaning_bot(Vector3(-8, 0, 33), Vector3(7.8, 0, 33), 1.05)
