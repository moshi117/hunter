extends Node3D

const City := preload("res://world/city_props.gd")
const Scenic := preload("res://world/scenic_kit.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const CC0 := preload("res://world/cc0_materials.gd")
const Storefront := preload("res://world/d7_bookstore.gd")
const ShopDisplay := preload("res://world/d7_shop_display.gd")
const COMMUNITY_FRONT_X := 14.0
const COMMUNITY_WIDTH := 9.2
const ROOT := "res://art/districts/d08/"
const HALF_EXTENT := Vector2(64.0, 72.0)
const STATION_SPAWN := Vector3(0.0, 0.09, 43.0)
const SHOP_DOOR := Vector3(-5.1, 0.08, 10.0)
const RESIDENCE_DOOR := Vector3(9.25, 0.08, -12.3)
const LOOP: Array[Vector3] = [
	STATION_SPAWN, Vector3(-5.25, 0.0, 36.0), SHOP_DOOR,
	Vector3(-5.25, 0.0, -31.0), Vector3(5.25, 0.0, -31.0),
	Vector3(5.25, 0.0, -12.3), RESIDENCE_DOOR,
	Vector3(5.25, 0.0, -12.3), Vector3(5.25, 0.0, 36.0), STATION_SPAWN,
]
const BUILDINGS := [
	["taiyaki_corner", Vector3(-11.5, 0, 12), Vector3(9.2, 6.5, 6.8), PI * 0.5, 88.0],
	["old_street_shop", Vector3(-11.2, 0, 23), Vector3(7.4, 5.7, 6.8), PI * 0.5, 82.0],
	["old_street_shop", Vector3(-11.4, 0, 1), Vector3(7.4, 5.7, 6.8), PI * 0.5, 82.0],
	["old_street_shop", Vector3(-11.3, 0, -10), Vector3(7.4, 5.7, 6.8), PI * 0.5, 82.0],
	["old_street_shop", Vector3(-11.8, 0, -21), Vector3(7.4, 5.7, 6.8), PI * 0.5, 82.0],
	["faculty_residence", Vector3(15.9, 0, -14.3), Vector3(16.4, 13.1, 11.7), -PI * 0.5, 135.0],
	["station_apartment", Vector3(15.5, 0, 9.8), Vector3(13.8, 16.4, 10.0), -PI * 0.5, 136.0],
	["faculty_residence", Vector3(32.7, 0, 3.0), Vector3(16.4, 13.1, 11.7), 0.0, 135.0],
	["station_apartment", Vector3(45.8, 0, -27), Vector3(13.8, 16.4, 10.0), 0.0, 136.0],
	["station_apartment", Vector3(-31.0, 0, -35.0), Vector3(13.8, 16.4, 10.0), PI * 0.5, 132.0],
	["faculty_residence", Vector3(-39.0, 0, 18), Vector3(16.4, 13.1, 11.7), 0.0, 129.0],
]
const ROAD_EDGE := 3.95
const WALK_WIDTH := 3.95
const ABUTMENT_HEIGHT := 2.77

@onready var art: Node3D = $DistrictMeshes
@onready var colliders: Node3D = $DistrictColliders
var _paint: StandardMaterial3D
var _paving: StandardMaterial3D

func _ready() -> void:
	_paint = StandardMaterial3D.new()
	_paint.albedo_color = Color("f4ebda")
	_paint.roughness = 0.95
	_paving = Surfaces.pbr("paver", Color("f1dfc9"), 0.35)
	_build_public_space()
	_build_architecture()
	_place_street_furniture()
	Scenic.add_horizon_skyline(art, 108, 16, Scenic.make_curtain_wall("7697a6"), _paving, "8fa7ad", 0.47)
	City.flush(art)

func _build_public_space() -> void:
	var lawn := CC0.make_pbr_material("grass", Color("86a88d"), Vector3.ONE * 0.22, 0.88)
	var asphalt := Surfaces.pbr("asphalt", Color("879399"), 0.27)
	_box(Vector3(0, -0.23, 0), Vector3(HALF_EXTENT.x * 2, 0.46, HALF_EXTENT.y * 2), lawn, true)
	_box(Vector3(0, 0.014, -1.0), Vector3(ROAD_EDGE * 2.0, 0.028, 76), asphalt)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (ROAD_EDGE + WALK_WIDTH * 0.5), 0.027, 1.5), Vector3(WALK_WIDTH, 0.054, 79), _paving)
		_box(Vector3(side * ROAD_EDGE, 0.041, 1.5), Vector3(0.17, 0.036, 79), _paint)
		for line in 10:
			var z := -25.0 + line * 5.8
			_box(Vector3(side * 2.78, 0.032, z), Vector3(0.09, 0.007, 4.05), _paint)
	for z: float in [-31.0, 35.5]:
		for line in 9:
			var x := -3.40 + line * 0.85
			_box(Vector3(x, 0.034, z), Vector3(0.48, 0.008, 2.7), _paint)
	_box(Vector3(0, 0.027, 43.5), Vector3(27, 0.054, 14.2), _paving)
	_box(Vector3(15.0, 0.027, -13.6), Vector3(17.1, 0.054, 10.5), _paving)
	_box(Vector3(22.0, 0.025, -32.0), Vector3(31.0, 0.05, 3.4), _paving)
	_box(Vector3(-11.3, 0.021, 0.8), Vector3(13.9, 0.042, 58.0), _paving)
	# 区界使用低矮绿篱和通行边界，保留街口远眺。
	for side: float in [-1.0, 1.0]:
		City.collider(colliders, Vector3(side * HALF_EXTENT.x, 0.5, 0), Vector3(0.22, 1.4, HALF_EXTENT.y * 2))
		City.collider(colliders, Vector3(0, 0.5, side * HALF_EXTENT.y), Vector3(HALF_EXTENT.x * 2, 1.4, 0.22))
		for z: float in [-48, -37, -26, -15, -4, 7, 18, 29, 40, 51]:
			City.place(art, "hedge", Vector3(side * 61.4, 0.0, z), PI * 0.5, Vector3(3.8, 1.12, 1.3))
		for x: float in [-51, -39, -27, -15, 15, 27, 39, 51]:
			City.place(art, "hedge", Vector3(x, 0.0, side * 69.4), 0.0, Vector3(3.8, 1.12, 1.3))

func _build_architecture() -> void:
	for definition: Array in BUILDINGS:
		var asset_name: String = definition[0]
		var at: Vector3 = definition[1]
		var extent: Vector3 = definition[2]
		var yaw: float = definition[3]
		var far_distance: float = definition[4]
		var packed := load(ROOT + asset_name + ".glb") as PackedScene
		var building := packed.instantiate() as Node3D
		building.name = asset_name
		building.position = at
		building.rotation.y = yaw
		for node: Node in building.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			mesh.visibility_range_end = far_distance
			mesh.visibility_range_end_margin = 10.0
		art.add_child(building, true)
		City.collider(colliders, at + Vector3.UP * extent.y * 0.5, extent, yaw)
		if asset_name in ["taiyaki_corner", "old_street_shop"]:
			var eave_center := Vector3(0.0, ABUTMENT_HEIGHT, 4.4).rotated(Vector3.UP, yaw)
			City.collider(colliders, at + eave_center, Vector3(extent.x + 0.40, 0.17, 1.91), yaw)
	# 温暖店招对应原作老字号，具体招牌字号和位置为项目美术设定。
	var sign_face := StandardMaterial3D.new()
	sign_face.albedo_color = Color("33514a")
	_box(Vector3(8.48, 1.88, -15.8), Vector3(0.08, 0.41, 1.68), sign_face)
	var shop_sign := Label3D.new()
	shop_sign.text = "鲷鱼烧"
	shop_sign.font_size = 54
	shop_sign.pixel_size = 0.012
	shop_sign.modulate = Color("ffe5b2")
	shop_sign.outline_modulate = Color("723921")
	shop_sign.rotation.y = PI * 0.5
	shop_sign.position = Vector3(-7.67, 3.36, 12.0)
	art.add_child(shop_sign)
	_site_sign("教职员住宅", Vector3(8.50, 1.85, -15.8), -PI * 0.5)
	_site_sign("第八学区站口", Vector3(6.4, 2.64, 41.2), PI)

func build_community_frontage(district: Node) -> void:
	var plaster := Surfaces.pbr("concrete", Color("e4dbcd"), 0.38)
	var trim: Material = district.material("536c61", 0.57)
	var wood := Surfaces.pbr("wood", Color("b98b64"), 0.46)
	var glass := Storefront.window_glass()
	var warm: Material = district.material("ffe0ab", 0.43, 0.0, 0.93)
	for index in 2:
		var z := 23.0 + index * COMMUNITY_WIDTH
		var unit: Node3D = district.node_at(district.art, Vector3(COMMUNITY_FRONT_X, 0, z), -PI * 0.5)
		unit.name = "CommunityShop" if index == 0 else "CommunityRoom"
		Storefront.build_room(unit, district, COMMUNITY_WIDTH, plaster, wood, wood, true)
		City.collider(unit, Vector3(0, 1.54, -2.69), Vector3(COMMUNITY_WIDTH, 3.08, 0.32))
		district.part(unit, 0, 3.15, -1.35, COMMUNITY_WIDTH, 0.18, 2.82, plaster)
		district.part(unit, 0, 0.22, 0.14, COMMUNITY_WIDTH, 0.44, 0.42, trim)
		district.part(unit, 0, 2.70, 0.18, COMMUNITY_WIDTH, 0.14, 0.42, trim)
		for bay in 4:
			var x := (bay - 1.5) * 2.22
			district.part(unit, x, 1.56, 0.25, 2.15, 2.16, 0.024, glass, false)
			district.part(unit, x + 1.105, 1.55, 0.25, 0.14, 2.87, 0.33, trim)
			district.part(unit, x, 2.89, -0.54, 1.69, 0.043, 0.093, warm, false)
			ShopDisplay.place(unit, district, "community_goods" if index == 0 else "community_room", x, bay, trim)
		City.collider(unit, Vector3(0, 1.48, 0.12), Vector3(COMMUNITY_WIDTH, 2.96, 0.27))
		Storefront.add_display_light(unit, -1.85, Color("ffd5a0"), 4.2)
		Storefront.add_display_light(unit, 1.85, Color("ffe2b1"), 4.2)
		district.part(unit, 0, 2.90, 1.01, COMMUNITY_WIDTH, 0.15, 1.46, trim)
		district.part(unit, 0, 2.79, 1.20, COMMUNITY_WIDTH, 0.04, 0.07, warm, false)
		City.collider(unit, Vector3(0, 2.90, 1.01), Vector3(COMMUNITY_WIDTH, 0.15, 1.46))
		district.part(unit, 0, 3.30, 0.22, 3.78, 0.48, 0.14, trim)
		district.word(unit, "社区便民店" if index == 0 else "社区活动室", Vector3(0, 3.31, 0.30), 0.29, "fff0d1", 9)
	# 店前步道与住宅出入口分开，树池不占用原来的返家路线。
	district.solid_box(Vector3(12.2, -0.11, 27.6), Vector3(3.8, 0.27, 20.6), _paving, false)

func _site_sign(value: String, at: Vector3, yaw: float) -> void:
	var sign := Label3D.new()
	sign.text = value
	sign.font_size = 42
	sign.pixel_size = 0.009
	sign.outline_size = 8
	sign.modulate = Color("f7f1d9")
	sign.outline_modulate = Color("243b3d")
	sign.rotation.y = yaw
	sign.position = at
	art.add_child(sign)

func _place_street_furniture() -> void:
	City.place(art, "station_shelter", Vector3(7.0, 0.054, 42.4), PI)
	City.place(art, "bike_rack", Vector3(11.1, 0.054, 40.3), PI * 0.5)
	City.place(art, "vending", Vector3(-10.0, 0.054, 47.8), PI)
	for z: float in [-27, -14, 0, 15, 28]:
		City.place(art, "lamp", Vector3(7.18, 0, z), -PI * 0.5)
		City.place(art, "lamp", Vector3(-4.42, 0, z - 1.4), PI * 0.5)
	for z: float in [-27, -5, 19, 30]:
		Scenic.add_scenic_tree(art, Vector3(9.45, 0.01, z), "emerald", 0.79)
		City.collider(colliders, Vector3(9.45, 0.17, z), Vector3(1.48, 0.34, 1.48))
	for x: float in [-14, -24, 19, 28]:
		Scenic.add_scenic_tree(art, Vector3(x, 0.0, 39), "sakura", 0.93)
	for x: float in [8.9, 16.4, 24.7, 34.5]:
		Scenic.add_scenic_tree(art, Vector3(x, 0.0, -36.7), "emerald", 0.90)
	City.place(art, "bench", Vector3(9.4, 0.055, -25.0), -PI * 0.5)
	City.place(art, "bench", Vector3(9.4, 0.055, 31.3), -PI * 0.5)
	City.place(art, "bike_rack", Vector3(12.7, 0.055, -24.4), 0.0)
	City.place(art, "flowerbed", Vector3(-7.4, 0.04, 16.8), PI * 0.5)

func _box(at: Vector3, extent: Vector3, surface: Material, solid: bool = false) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = extent
	node.mesh = box
	node.material_override = surface
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(node)
	if solid:
		City.collider(colliders, at, extent)
