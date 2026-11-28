extends "res://world/housing/faculty_home.gd"

const WorkshopSurfaces := preload("res://world/city_surfaces.gd")
const ACTIVITY_ID := "home_optics"
const WORKSHOP_POINTS := [
	[&"entry", ^"Entry", "返回坡道", ""],
	[&"concierge", ^"Concierge", "邻居 · 宫田", ""],
	[&"listing", ^"Listing", "查看房产资料", ""],
	[&"desk", ^"Desk", "标定工作台", ""],
	[&"cook", ^"Cook", "煮茶休息", ""],
	[&"storage", ^"Storage", "器材柜", ""],
	[&"rest", ^"Rest", "窗侧床铺", ""],
	[&"guest", ^"Guest", "望向钟楼", "坡道上又来了几个人。侧窗能看见钟楼和通往车站的岔路。"],
]

func _ready() -> void:
	_build_room()
	super()

func _interaction_points() -> Array:
	return WORKSHOP_POINTS

func _residence_title() -> String:
	return "第十八学区 · 坡道公寓"

func _residence_status() -> String:
	return "自家住宅　·　工作间" if GameSession.housing.owns(property_id) else "开放看房　·　坡道住宅"

func _listing_detail() -> String:
	return "独立工作间　·　标定台、厨区与窗侧卧室"

func interact(id: StringName) -> void:
	if is_instance_valid(parcel_dialogue) or is_instance_valid(storage_ui):
		return
	match id:
		&"desk":
			if is_at_owned_home_service(property_id, id):
				_open_home_activity(ACTIVITY_ID)
			else:
				_notice("交割后可用自己的台面煮茶、备料和校准。")
		&"concierge":
			var line := "我叫宫田，住隔壁。工作台就靠北边那扇窗。三学区的验收台收白瓷托座那一款，去之前看好开放时间。"
			if GameSession.city_completed.has(ACTIVITY_ID):
				line = "看你给镜座装了盒。带着它去三学区，箱子从车站斜坡过就不用上楼梯。"
			_show_parcel_dialogue({"title": "坡道上的邻居", "speaker": "宫田", "portrait_id": "researcher", "line": line})
		_:
			super(id)

func _build_room() -> void:
	var floor := WorkshopSurfaces.pbr("wood", Color("d5b58f"), 0.5)
	var ivory := _material("e6e9dc")
	var wood := _material("956c52")
	var mint := _material("4b736b")
	var steel := _material("526468")
	var blanket := _material("a3c8bc")
	var window := _material("a2d4e9", true)
	_box(Vector3(0, -0.15, 0), Vector3(11, 0.30, 10), floor)
	_box(Vector3(0, 3.25, 0), Vector3(11, 0.22, 10), ivory)
	_box(Vector3(0, 1.57, -4.94), Vector3(11, 3.14, 0.18), ivory)
	_box(Vector3(0, 1.57, 4.94), Vector3(11, 3.14, 0.18), ivory)
	_box(Vector3(-5.43, 1.57, 0), Vector3(0.18, 3.14, 9.8), ivory)
	_box(Vector3(5.43, 1.57, 0), Vector3(0.18, 3.14, 9.8), ivory)
	# 窗台两侧留墙面，窗内用平面和框条表现坡道天空。
	for x: float in [-3.0, 2.8]:
		_box(Vector3(x, 1.95, -4.83), Vector3(2.4, 1.53, 0.025), window, false)
		for edge: float in [-1.22, 0.0, 1.22]:
			_box(Vector3(x + edge, 1.95, -4.80), Vector3(0.06, 1.59, 0.06), wood, false)
		for y: float in [1.16, 2.73]:
			_box(Vector3(x, y, -4.79), Vector3(2.50, 0.07, 0.12), wood, false)
	# 东侧工作台和工具墙。
	_box(Vector3(2.55, 0.48, -3.0), Vector3(3.25, 0.96, 1.10), mint)
	_box(Vector3(2.55, 0.97, -3.0), Vector3(3.45, 0.09, 1.20), wood, false)
	_box(Vector3(2.64, 1.03, -3.00), Vector3(1.36, 0.035, 0.56), steel, false)
	_box(Vector3(2.65, 1.13, -3.02), Vector3(0.32, 0.20, 0.27), ivory, false)
	_box(Vector3(3.74, 1.82, -4.57), Vector3(1.56, 1.05, 0.11), mint, false)
	for x: float in [3.18, 3.46, 3.81, 4.12]:
		_box(Vector3(x, 1.81, -4.48), Vector3(0.08, 0.42, 0.07), steel, false)
	_box(Vector3(4.82, 1.14, 0.45), Vector3(0.86, 2.28, 2.00), mint)
	for z: float in [-0.12, 0.95]:
		_box(Vector3(4.34, 1.35, z), Vector3(0.10, 0.25, 0.12), steel, false)
	# 西半间留作睡眠和起居。
	_box(Vector3(-3.44, 0.30, -2.65), Vector3(2.48, 0.60, 1.44), wood)
	_box(Vector3(-3.44, 0.65, -2.65), Vector3(2.38, 0.18, 1.36), blanket, false)
	_box(Vector3(-4.25, 0.76, -2.65), Vector3(0.47, 0.12, 1.20), ivory, false)
	_box(Vector3(-4.85, 0.46, 1.67), Vector3(0.98, 0.92, 2.21), mint)
	_box(Vector3(-4.85, 0.95, 1.67), Vector3(1.03, 0.07, 2.27), wood, false)
	_box(Vector3(-4.92, 1.04, 2.04), Vector3(0.57, 0.12, 0.54), steel, false)
	_box(Vector3(-2.1, 0.24, 2.95), Vector3(1.2, 0.48, 0.84), wood)
	_box(Vector3(-2.1, 0.49, 2.95), Vector3(1.23, 0.07, 0.87), blanket, false)
	# 室内门面和其前方的交互引导。
	_box(Vector3(-0.95, 1.1, 4.81), Vector3(1.09, 2.20, 0.08), wood, false)
	_box(Vector3(-0.58, 1.04, 4.72), Vector3(0.06, 0.11, 0.12), steel, false)
	_box(Vector3(-0.95, 0.013, 4.05), Vector3(1.30, 0.024, 0.84), blanket, false)

func _material(hex: String, emissive: bool = false) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color(hex)
	surface.roughness = 0.80
	if emissive:
		surface.emission_enabled = true
		surface.emission = surface.albedo_color
		surface.emission_energy_multiplier = 0.24
	return surface

func _box(at: Vector3, dimensions: Vector3, material: Material, collidable: bool = true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if collidable else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	if collidable:
		var body := StaticBody3D.new()
		body.position = at
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = dimensions
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		add_child(body)
