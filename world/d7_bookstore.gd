extends RefCounted

const City := preload("res://world/city_props.gd")
const CC0 := preload("res://world/cc0_materials.gd")
const WindowGlass := preload("res://world/d7_bookstore_glass.gdshader")
const Displays := preload("res://world/d7_shop_display.gd")
const ROOM_HEIGHT := 3.08
const ROOM_DEPTH := 2.55
const BOOK_COLORS := ["a8604a", "d6ad65", "436e70", "759692", "e2d0a6", "695c75", "854e52"]
const THEMES := {
	"白栞书店": {"display": "books", "trim": "3c514b", "awning": "579883", "sign": "wood", "light": "ffd39d"},
	"理科器材": {"display": "lab", "trim": "315569", "awning": "568ba1", "sign": "345f71", "light": "d5ecfa"},
	"駅前ベーカリー": {"display": "bakery", "trim": "744a3c", "awning": "b77455", "sign": "875046", "light": "ffc382"},
	"展覧室": {"display": "gallery", "trim": "595369", "awning": "8d82ab", "sign": "675b83", "light": "fff1d4"},
	"交番": {"display": "counter", "trim": "344458", "awning": "556f90", "sign": "283d5b", "light": "dce9ff"},
	"第七学区": {"display": "information", "trim": "43605c", "awning": "708f7a", "sign": "47685e", "light": "e6efcf"},
	"杏糖甜品铺": {"display": "dessert", "trim": "61454b", "awning": "b27379", "sign": "784652", "light": "ffd3a1"},
	"橱窗展览室": {"display": "gallery", "trim": "394d61", "awning": "648b9f", "sign": "3b6074", "light": "ffe8c9"},
	"实验器材陈列室": {"display": "lab", "trim": "395565", "awning": "709a9b", "sign": "395c61", "light": "ffeacb"},
}
static var _glass: ShaderMaterial

static func build(unit: Node3D, district: Node, width: float, shell: Material, caption: String, embedded: bool = false) -> void:
	var theme: Dictionary = THEMES[caption]
	var display := str(theme["display"])
	var trim: Material = district.material(theme["trim"], 0.55)
	var brass: Material = district.material("b99057", 0.38, 0.42)
	var wood := CC0.make_pbr_material("wood", Color("c49467"), Vector3.ONE * 0.65, 0.70)
	var floor := CC0.make_pbr_material("wood", Color("9d7957"), Vector3.ONE * 0.45, 0.78)
	var wall: Material = district.material("cdb499")
	var lamp: Material = district.material(theme["light"], 0.42, 0.0, 1.10)
	var glass := window_glass()

	build_room(unit, district, width, shell, wall, floor, embedded)
	district.part(unit, 0, 2.97, 0.10, width, 0.22, 0.20, trim)
	for side: float in [-1.0, 1.0]:
		var x := side * (width * 0.5 - 0.23)
		district.part(unit, x, 1.48, 0.12, 0.43, 2.95, 0.38, trim)
		City.collider(unit, Vector3(x, 1.48, 0.12), Vector3(0.43, 2.95, 0.38))
	var span := (width - 0.80) / 4.0
	for index in 4:
		var x := (index - 1.5) * span
		var opening := span - 0.18
		if index == 3:
			if embedded:
				_window(unit, district, x, opening, trim, brass, glass)
				Displays.place(unit, district, display, x, 0, trim)
			else:
				_entry(unit, district, x, opening, trim, brass, glass)
		else:
			_window(unit, district, x, opening, trim, brass, glass)
			if display == "books":
				_books(unit, district, x, index, trim, wood)
			else:
				Displays.place(unit, district, display, x, index, trim)
		if index < 3:
			district.part(unit, x + span * 0.5, 1.48, 0.145, 0.16, 2.96, 0.33, trim)
		district.part(unit, x, 2.91, -0.58, opening - 0.24, 0.045, 0.085, lamp, false)
		if display == "books" or index % 2 == 0:
			var light_x := x if display == "books" else x + span * 0.5
			add_display_light(unit, light_x, Color(theme["light"]), 3.15 if display == "books" else 4.15)

	district.part(unit, 0, 3.42, 0.17, width - 0.27, 0.57, 0.34, trim)
	if display != "books":
		district.part(unit, 0, 3.05, 0.175, width - 0.27, 0.19, 0.32, trim)
	var sign: Material = wood if theme["sign"] == "wood" else district.material(theme["sign"], 0.69)
	var sign_width := maxf(3.55, caption.length() * 0.42 + 0.54)
	district.part(unit, 0, 3.44, 0.355, sign_width, 0.49, 0.06, sign)
	district.part(unit, 0, 3.23, 0.396, sign_width - 0.13, 0.022, 0.014, brass, false)
	district.word(unit, caption, Vector3(0, 3.45, 0.403), 0.35, "fff2d7", 9)
	_awning(unit, district, width - 0.42, trim, theme["awning"])
	if embedded:
		district.part(unit, 0, 2.56, 0.72, width - 0.48, 0.035, 0.095, lamp, false)

static func build_room(unit: Node3D, district: Node, width: float, shell: Material, wall: Material, floor: Material, embedded: bool = false) -> void:
	# 独立侧墙、后墙与窗框承担碰撞，门厅前保留进出通道。
	district.part(unit, 0, ROOM_HEIGHT * 0.5, -ROOM_DEPTH - 0.16, width, ROOM_HEIGHT, 0.32, wall)
	if not embedded:
		district.part(unit, 0, ROOM_HEIGHT * 0.5, -5.035, width, ROOM_HEIGHT, 4.33, shell)
		City.collider(unit, Vector3(0, ROOM_HEIGHT * 0.5, -5.035), Vector3(width, ROOM_HEIGHT, 4.97))
	district.part(unit, 0, 0.018, -1.18, width, 0.08, 2.70, floor)
	district.part(unit, 0, ROOM_HEIGHT - 0.035, -1.18, width, 0.07, 2.70, wall)
	for side: float in [-1.0, 1.0]:
		var x := side * (width * 0.5 - 0.18)
		district.part(unit, x, 1.54, -1.18, 0.36, ROOM_HEIGHT, 2.75, shell)
		City.collider(unit, Vector3(x, 1.54, -1.18), Vector3(0.32, ROOM_HEIGHT, 2.75))

static func build_cafe(unit: Node3D, district: Node, width: float, shell: Material) -> void:
	var wood := CC0.make_pbr_material("wood", Color("ab825e"), Vector3.ONE * 0.45, 0.78)
	var trim: Material = district.material("40544c")
	build_room(unit, district, width, shell, district.material("ba9c82"), wood)
	# 沿旧门面四个窗格放置桌椅，中央仍接原有的餐厅传送入口。
	var pane_centers: Array[float] = [-5.32, -2.70, 2.70, 5.32]
	for index in pane_centers.size():
		var x := pane_centers[index]
		Displays.place(unit, district, "cafe", x, index, trim)
		City.collider(unit, Vector3(x, 1.46, 0.21), Vector3(2.55, 2.92, 0.24))
	for x: float in [-4.04, 4.04]:
		add_display_light(unit, x, Color("ffd7a6"), 4.0)

static func glaze_cafe(facade: Node3D) -> void:
	var geometry := facade as MeshInstance3D
	if geometry == null:
		var meshes := facade.find_children("*", "MeshInstance3D", true, false)
		geometry = meshes.front() as MeshInstance3D if not meshes.is_empty() else null
	if geometry == null or geometry.mesh == null:
		return
	for surface in geometry.mesh.get_surface_count():
		var original := geometry.mesh.surface_get_material(surface)
		if original != null and original.resource_name == "Recess shadow":
			geometry.set_surface_override_material(surface, window_glass())

static func add_display_light(unit: Node3D, x: float, tint: Color, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = Vector3(x, 2.71, -1.02)
	light.light_color = tint
	light.light_energy = 0.90
	light.omni_range = reach
	light.omni_attenuation = 1.12
	light.distance_fade_enabled = true
	light.distance_fade_begin = 28.0
	light.distance_fade_length = 9.0
	unit.add_child(light)

static func window_glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = WindowGlass
	return _glass

static func _awning(unit: Node3D, district: Node, width: float, trim: Material, canvas: String) -> void:
	var colors: Array[Material] = [district.material(canvas, 0.86), district.material("eadabd", 0.86)]
	district.part(unit, 0, 2.89, 0.37, width, 0.17, 0.19, trim)
	district.part(unit, 0, 2.880, 0.472, width - 0.12, 0.031, 0.02, colors[1], false)
	# 整条顶梁与前沿共享同一条分段基准，帆布之间连续。
	var stripe_count := maxi(2, roundi(width / 0.71) * 2)
	var step := width / stripe_count
	for stripe in stripe_count:
		var x := (stripe + 0.5) * step - width * 0.5
		var paint := colors[stripe % colors.size()]
		var panel: MeshInstance3D = district.part(unit, x, 2.60, 0.946, step, 0.04, 1.23, paint)
		panel.rotation.x = 0.354
		district.part(unit, x, 2.35, 1.524, step, 0.095, 0.057, paint)
	for position: float in [-0.48, -0.16, 0.16, 0.48]:
		var bracket: MeshInstance3D = district.part(unit, width * position, 2.15, 0.92, 0.065, 0.071, 1.26, trim)
		bracket.rotation.x = -0.31

static func _window(unit: Node3D, district: Node, x: float, width: float, trim: Material, brass: Material, glass: Material) -> void:
	district.part(unit, x, 0.23, 0.16, width, 0.46, 0.28, trim)
	district.part(unit, x, 0.47, 0.20, width, 0.052, 0.30, brass)
	district.part(unit, x, 2.68, 0.15, width, 0.085, 0.25, trim)
	district.part(unit, x, 1.57, 0.218, width - 0.05, 2.15, 0.024, glass, false)
	district.part(unit, x, 1.58, 0.251, 0.031, 2.18, 0.044, trim, false)
	City.collider(unit, Vector3(x, 1.51, 0.15), Vector3(width + 0.16, 3.02, 0.26))

static func _books(unit: Node3D, district: Node, x: float, index: int, trim: Material, wood: Material) -> void:
	var shelf_width := float([1.91, 1.52, 2.02][index])
	var shelf_x := x + float([0.15, -0.29, 0.07][index])
	var shelves := int([4, 3, 4][index])
	for side: float in [-1.0, 1.0]:
		district.part(unit, shelf_x + side * shelf_width * 0.5, 1.31, -1.99, 0.075, 2.33, 0.42, wood)
	for row in shelves + 1:
		var y := 0.21 + row * 0.54
		district.part(unit, shelf_x, y, -1.99, shelf_width, 0.065, 0.42, wood)
		if row < shelves:
			for book in 11:
				if (book + index * 2 + row) % 8 == 0:
					continue
				var h := 0.21 + (book * 3 + row + index * 2) % 5 * 0.052
				var spine: Material = district.material(BOOK_COLORS[(book + row * 2 + index * 3) % BOOK_COLORS.size()])
				var bx := shelf_x + (float(book) / 11.0 - 0.46) * shelf_width
				district.part(unit, bx, y + 0.033 + h * 0.5, -1.93, 0.105, h, 0.22, spine, false)

	var plinth_x := x + float([-0.30, 0.34, -0.21][index])
	var plinth_y := float([0.61, 0.94, 0.51][index])
	district.part(unit, plinth_x, plinth_y * 0.5, -0.51, 0.98, plinth_y, 0.56, trim)
	district.part(unit, plinth_x, plinth_y, -0.51, 1.05, 0.07, 0.62, wood)
	for book in index + 2:
		var volume: MeshInstance3D = district.part(unit, plinth_x - 0.32 + book * 0.21, plinth_y + 0.19, -0.43,
			0.16, 0.30, 0.065, district.material(BOOK_COLORS[(index * 2 + book) % BOOK_COLORS.size()]), false)
		volume.rotation.x = -0.16 - book * 0.03
	if index == 1:
		district.part(unit, x - 0.69, 0.44, -0.64, 0.42, 0.83, 0.39, wood)
		district.part(unit, x - 0.69, 0.88, -0.64, 0.38, 0.12, 0.34, district.material("c18665"))

static func _entry(unit: Node3D, district: Node, x: float, width: float, trim: Material, brass: Material, glass: Material) -> void:
	district.part(unit, x, 0.048, 0.06, width, 0.10, 0.70, brass)
	district.part(unit, x, 2.62, 0.13, width, 0.14, 0.42, trim)
	district.part(unit, x, 2.82, 0.137, width, 0.23, 0.09, glass, false)
	district.part(unit, x, 1.27, -2.39, 1.22, 1.16, 0.19, trim)
	district.part(unit, x, 1.27, -2.285, 1.04, 0.98, 0.026, district.material("b58f65"))
	for strip in 3:
		district.part(unit, x - 0.16, 1.46 - strip * 0.16, -2.262, 0.49 - strip * 0.06, 0.028, 0.021, brass, false)
	# 门扇向内开启，玩家可以走过门槛进入有实体后墙的门厅。
	for side: float in [-1.0, 1.0]:
		var post_x := x + side * (width * 0.5 - 0.08)
		district.part(unit, post_x, 1.34, 0.13, 0.15, 2.69, 0.32, trim)
		City.collider(unit, Vector3(post_x, 1.34, 0.13), Vector3(0.15, 2.69, 0.32))
		var leaf: Node3D = district.node_at(unit, Vector3(post_x, 0.08, 0.08), -side * 1.10)
		var center := -side * 0.50
		district.part(leaf, center, 1.28, 0, 0.98, 2.37, 0.035, glass, false)
		for end: float in [0.04, 0.96]:
			district.part(leaf, -side * end, 1.27, 0, 0.06, 2.47, 0.062, trim)
		for y: float in [0.065, 2.48]:
			district.part(leaf, center, y, 0, 1.0, 0.085, 0.062, trim)
		district.part(leaf, -side * 0.86, 1.03, 0.058, 0.032, 0.29, 0.045, brass)
