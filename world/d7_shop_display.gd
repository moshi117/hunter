extends RefCounted

const CC0 := preload("res://world/cc0_materials.gd")
const PAINTINGS := [["e0c6a1", "6a8895", "b97960"], ["b2a4bf", "506b81", "e7c093"], ["b4c5ac", "607975", "d0a177"]]
const PASTRIES := ["b37743", "d19b59", "b88a55"]

static func place(unit: Node3D, district: Node, theme: String, x: float, bay: int, trim: Material) -> void:
	var display: Node3D = district.node_at(unit, Vector3(x, 0, 0))
	match theme:
		"lab": _lab(display, district, bay, trim)
		"bakery": _bakery(display, district, bay, trim)
		"dessert": _dessert(display, district, bay, trim)
		"gallery": _gallery(display, district, bay, trim)
		"counter", "information": _counter(display, district, bay, theme == "information", trim)
		"cafe": _cafe(display, district, bay, trim)
		"community_goods": _community_goods(display, district, bay, trim)
		"community_room": _community_room(display, district, bay, trim)

static func _community_goods(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var timber := CC0.make_pbr_material("wood", Color("b98d67"), Vector3.ONE * 0.65, 0.68)
	var packages := [district.material("d8bc86"), district.material("94b4ab"), district.material("c58975")]
	for x: float in [-0.91, 0.91]:
		district.part(display, x, 1.28, -1.74, 0.065, 2.18, 0.49, trim)
	district.part(display, 0, 0.46, -0.65, 1.68, 0.91, 0.49, trim)
	district.part(display, 0, 0.94, -0.65, 1.73, 0.082, 0.56, timber)
	for shelf in 3:
		var height := 0.76 + shelf * 0.59
		district.part(display, 0, height, -1.74, 1.82, 0.060, 0.49, timber)
		for item in 5:
			var x := (item - 2) * 0.30
			var size := 0.17 + 0.051 * ((bay + shelf + item) % 3)
			district.part(display, x, height + size * 0.5 + 0.033, -1.62, 0.23, size, 0.18, packages[(bay + shelf + item) % 3], false)
	if bay % 2 == 0:
		district.piece(display, Vector3(-0.39, 1.10, -0.56), Vector3(0.25, 0.19, 0.25), packages[0], "column", false)
	else:
		district.part(display, 0.31, 1.04, -0.59, 0.32, 0.15, 0.19, packages[1], false)

static func _community_room(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var timber := CC0.make_pbr_material("wood", Color("c69872"), Vector3.ONE * 0.65, 0.68)
	var paper: Material = district.material("f0e6cd")
	var padding: Material = district.material("9ea984")
	district.part(display, 0.13, 1.76, -2.47, 1.66, 0.94, 0.075, trim)
	district.part(display, 0.13, 1.76, -2.419, 1.53, 0.82, 0.033, timber)
	for sheet in 3:
		district.part(display, -0.40 + sheet * 0.52, 1.77, -2.393, 0.28, 0.34 + 0.09 * ((sheet + bay) % 3), 0.025, paper, false)
	district.part(display, 0.13, 0.73, -1.07, 1.28, 0.082, 0.80, timber)
	for x: float in [-0.41, 0.66]:
		district.part(display, x, 0.36, -1.07, 0.073, 0.72, 0.73, trim)
	for x: float in [-0.58, 0.65]:
		district.part(display, x, 0.25, -1.72, 0.36, 0.50, 0.39, trim)
		district.part(display, x, 0.48, -1.72, 0.42, 0.080, 0.45, padding)
	district.part(display, 0.10, 0.794, -0.99, 0.40, 0.045, 0.28, paper, false)

static func _lab(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var worktop: Material = district.material("b1c3c8", 0.57, 0.18)
	for side: float in [-0.92, 0.92]:
		district.part(display, side, 1.37, -1.91, 0.078, 2.26, 0.36, trim)
	for y: float in [0.48, 1.21, 1.94]:
		district.part(display, 0, y, -1.87, 1.93, 0.063, 0.44, worktop)
	district.part(display, 0, 0.43, -0.59, 1.44, 0.86, 0.51, trim)
	district.part(display, 0, 0.88, -0.59, 1.52, 0.072, 0.58, worktop)
	match bay:
		0:
			for col in 3:
				_flask(display, district, -0.47 + col * 0.45, 0.93, -0.52, col)
			_instrument(display, district, Vector3(-0.32, 1.46, -1.70), worktop)
		1:
			_instrument(display, district, Vector3(0.12, 1.17, -0.59), worktop)
			for col in 3:
				_flask(display, district, -0.57 + col * 0.50, 1.24, -1.85, 2 - col)
		_:
			var base: Material = district.material("d0d9da")
			var cap: Material = district.material("4d5a63", 0.42, 0.38)
			district.part(display, 0.04, 0.95, -0.57, 0.53, 0.08, 0.39, base)
			district.part(display, 0.15, 1.21, -0.75, 0.11, 0.49, 0.14, base)
			district.part(display, 0.03, 1.32, -0.64, 0.31, 0.08, 0.20, cap)
			var optics: MeshInstance3D = district.piece(display, Vector3(-0.12, 1.52, -0.57), Vector3(0.13, 0.32, 0.13), cap, "column")
			optics.rotation.z = 0.39
			for col in 2:
				_instrument(display, district, Vector3(-0.46 + col * 0.86, 2.16, -1.71), worktop)

static func _instrument(display: Node3D, district: Node, at: Vector3, case: Material) -> void:
	var scope: Node3D = district.node_at(display, at)
	var dark: Material = district.material("233844", 0.62)
	var led: Material = district.material("7cdfbb", 0.44, 0.0, 0.78)
	district.part(scope, 0, 0, 0, 0.76, 0.45, 0.40, case)
	district.part(scope, -0.08, 0.025, 0.207, 0.47, 0.32, 0.025, dark)
	for line in 4:
		var position := Vector3(-0.26 + line * 0.10, 0.025 + sin(float(line) * 1.8) * 0.054, 0.223)
		var trace: MeshInstance3D = district.piece(scope, position, Vector3(0.116, 0.016, 0.012), led, "box", false)
		trace.rotation.z = cos(float(line) * 1.8) * 0.55
	for y: float in [-0.085, 0.08]:
		var knob: MeshInstance3D = district.piece(scope, Vector3(0.255, y, 0.223), Vector3(0.081, 0.059, 0.081), dark, "column", false)
		knob.rotation.x = PI * 0.5

static func _flask(display: Node3D, district: Node, x: float, bottom: float, z: float, sample: int) -> void:
	var tint: Material = district.material(["59b0bd", "c49b67", "72ab92"][sample], 0.31, 0.16)
	var glass: Material = district.material("bacfce", 0.35)
	district.piece(display, Vector3(x, bottom + 0.13, z), Vector3(0.25, 0.26, 0.23), tint, "sphere", false)
	district.piece(display, Vector3(x, bottom + 0.29, z), Vector3(0.105, 0.17, 0.11), glass, "column", false)
	district.piece(display, Vector3(x, bottom + 0.372, z), Vector3(0.14, 0.037, 0.14), glass, "column", false)

static func _bakery(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var wood := CC0.make_pbr_material("wood", Color("c39870"), Vector3.ONE * 0.65, 0.66)
	var tray: Material = district.material("b5a391", 0.62, 0.18)
	district.part(display, 0, 0.46, -0.66, 1.76, 0.92, 0.68, trim)
	for shelf in 2:
		var y := 0.94 + shelf * 0.35
		var z := -0.57 - shelf * 0.19
		district.part(display, 0, y, z, 1.85, 0.066, 0.67, wood)
		for col in 3:
			var x := (col - 1) * 0.55
			district.part(display, x, y + 0.042, z, 0.48, 0.026, 0.46, tray, false)
			var bread: Material = district.material(PASTRIES[(bay + col + shelf) % 3])
			for i in 2:
				var crust := Vector3(x + (i - 0.5) * 0.22, y + 0.137, z)
				district.piece(display, crust, Vector3(0.20, 0.16, 0.34 - bay * 0.048), bread, "sphere", false)
				district.part(display, crust.x, crust.y + 0.078, crust.z - 0.014, 0.10, 0.012, 0.022, wood, false)
	district.part(display, 0, 1.94, -2.54, 1.56, 0.57, 0.055, trim)
	for i in 3:
		district.part(display, -0.35, 2.09 - i * 0.15, -2.496, 0.62 - i * 0.08, 0.026, 0.026, tray, false)

static func _dessert(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var brass: Material = district.material("bf9568", 0.39, 0.4)
	var porcelain: Material = district.material("f7e4d9", 0.49)
	district.part(display, 0, 0.48, -0.72, 1.82, 0.96, 0.72, trim)
	district.part(display, 0, 0.97, -0.72, 1.91, 0.065, 0.78, porcelain)
	for shelf in 2:
		var y := 1.04 + shelf * 0.55
		var z := -0.66 - shelf * 0.82
		var icing: Material = district.material(["e39b9a", "efcd91", "b7cfab"][(bay + shelf) % 3])
		district.part(display, 0, y, z, 1.73, 0.048, 0.59, brass, false)
		for col in 3:
			var x := (col - 1) * 0.52
			district.piece(display, Vector3(x, y + 0.036, z), Vector3(0.43, 0.028, 0.43), porcelain, "column", false)
			district.piece(display, Vector3(x, y + 0.13, z), Vector3(0.30, 0.16, 0.30), icing, "column", false)
			district.piece(display, Vector3(x, y + 0.23, z), Vector3(0.072, 0.070, 0.072), brass, "sphere", false)

static func _gallery(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var palette: Array = PAINTINGS[bay]
	var canvas: Material = district.material(palette[0])
	var ink: Material = district.material(palette[1])
	var warm: Material = district.material(palette[2])
	district.part(display, -0.12, 1.84, -2.49, 1.57, 1.24, 0.11, trim)
	district.part(display, -0.12, 1.84, -2.42, 1.42, 1.10, 0.034, canvas)
	var circle: MeshInstance3D = district.piece(display, Vector3(0.06, 1.99, -2.39), Vector3(0.73, 0.026, 0.73), ink, "column", false)
	circle.rotation.x = PI * 0.5
	var band: MeshInstance3D = district.part(display, -0.33, 1.66, -2.365, 0.64, 0.19, 0.026, warm, false)
	band.rotation.z = [-0.36, 0.43, 0.16][bay]
	district.part(display, 0.25, 0.43, -0.69, 0.72, 0.86, 0.62, trim)
	district.part(display, 0.25, 0.88, -0.69, 0.77, 0.07, 0.68, canvas)
	district.piece(display, Vector3(0.25, 1.12, -0.69), Vector3(0.27, 0.43, 0.26), ink, "sphere", false)
	district.piece(display, Vector3(0.34, 1.27, -0.60), Vector3(0.16, 0.21, 0.18), warm, "sphere", false)

static func _counter(display: Node3D, district: Node, bay: int, information: bool, trim: Material) -> void:
	var worktop: Material = district.material("aebeb8" if information else "b4c7d7")
	var paper: Material = district.material("e7dfc8")
	district.part(display, 0, 0.53, -0.59, 1.78, 1.06, 0.68, trim)
	district.part(display, 0, 1.09, -0.59, 1.85, 0.086, 0.73, worktop)
	district.part(display, 0, 1.94, -2.51, 1.77, 0.98, 0.13, trim)
	district.part(display, 0, 1.94, -2.428, 1.61, 0.84, 0.039, worktop)
	for i in 3:
		var height := 0.43 if i != bay else 0.62
		district.part(display, -0.53 + i * 0.52, 2.02, -2.396, 0.37, height, 0.022, paper, false)
		for line in 3:
			district.part(display, -0.53 + i * 0.52, 2.11 - line * 0.074, -2.375, 0.23, 0.014, 0.013, trim, false)
	if bay == 1:
		district.part(display, 0.22, 1.26, -0.52, 0.38, 0.23, 0.25, worktop, false)
	else:
		district.part(display, -0.39, 1.15, -0.47, 0.42, 0.058, 0.33, paper, false)

static func _cafe(display: Node3D, district: Node, bay: int, trim: Material) -> void:
	var wood := CC0.make_pbr_material("wood", Color("be946c"), Vector3.ONE * 0.60, 0.68)
	var seat: Material = district.material("9b694e")
	var ceramic: Material = district.material("e0e5dc", 0.41)
	var table_x := -0.28 if bay % 2 == 0 else 0.24
	for side: float in [-1, 1]:
		district.part(display, table_x + side * 0.32, 0.36, -0.83, 0.076, 0.72, 0.53, trim)
		district.part(display, side * 0.82, 0.44, -1.48, 0.42, 0.17, 0.70, seat)
		district.part(display, side * 0.82, 0.85, -1.79, 0.42, 0.72, 0.083, trim)
	district.part(display, table_x, 0.75, -0.83, 0.83, 0.075, 0.64, wood)
	for cup in 2:
		district.piece(display, Vector3(table_x - 0.15 + cup * 0.28, 0.82, -0.78), Vector3(0.125, 0.092, 0.125), ceramic, "column", false)
	district.part(display, 0, 1.63, -2.53, 1.48, 0.064, 0.23, wood)
	for jar in 4:
		district.piece(display, Vector3(-0.47 + jar * 0.28, 1.77, -2.45), Vector3(0.15, 0.22, 0.15), ceramic, "column", false)
