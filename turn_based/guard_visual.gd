extends Node3D

const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")
const LandmarkMesh := preload("res://world/landmark_mesh.gd")
const AMBER := Color("ffaf55")
const STEEL := Color("698da5")
const PALE_STEEL := Color("90acb8")
const UNDERCARRIAGE := Color("354c5f")
const RUBBER := Color("242c37")

var _materials: Dictionary = {}

func _ready() -> void:
	name = "WarehouseGuard"
	_hull(Vector3(0, 0.18, 0), Vector3(0.94, 0.29, 0.76), 0.10, UNDERCARRIAGE)
	_hull(Vector3(0, 0.54, -0.035), Vector3(0.77, 0.62, 0.67), 0.13, STEEL)
	_hull(Vector3(0, 0.86, 0.025), Vector3(0.68, 0.21, 0.55), 0.075, PALE_STEEL)
	_hull(Vector3(0, 0.77, 0.27), Vector3(0.45, 0.20, 0.13), 0.035, RUBBER)
	_box(Vector3(0, 0.79, 0.342), Vector3(0.30, 0.044, 0.022), AMBER, 1.1)
	_box(Vector3(0, 0.72, 0.343), Vector3(0.14, 0.018, 0.018), PALE_STEEL)
	for side: float in [-1.0, 1.0]:
		_hull(Vector3(side * 0.38, 0.17, 0.015), Vector3(0.24, 0.34, 0.84), 0.075, RUBBER)
		_hull(Vector3(side * 0.51, 0.22, -0.02), Vector3(0.13, 0.14, 0.58), 0.035, STEEL)
		_box(Vector3(side * 0.38, 0.55, 0.04), Vector3(0.12, 0.45, 0.38), PALE_STEEL)
		for vent in 3:
			_box(Vector3(side * 0.175, 0.38 + vent * 0.05, 0.303), Vector3(0.092, 0.019, 0.028), RUBBER)
		_box(Vector3(side * 0.38, 0.194, 0.443), Vector3(0.09, 0.035, 0.02), AMBER, 0.6)
	_make_shield()

func _make_shield() -> void:
	var shield := Node3D.new()
	shield.position = Vector3(-0.49, 0.46, 0.33)
	shield.rotation.y = -0.28
	add_child(shield)
	shield.add_child(_hull(Vector3.ZERO, Vector3(0.45, 0.84, 0.17), 0.08, PALE_STEEL, false))
	shield.add_child(_hull(Vector3(0, 0, 0.092), Vector3(0.36, 0.70, 0.08), 0.038, UNDERCARRIAGE, false))
	shield.add_child(_hull(Vector3(0, 0, 0.138), Vector3(0.25, 0.54, 0.045), 0.022, STEEL, false))
	for y: float in [-0.23, 0.23]:
		shield.add_child(_box(Vector3(0, y, 0.166), Vector3(0.23, 0.024, 0.016), AMBER, 0.85, false))

func _hull(at: Vector3, size: Vector3, bevel: float, tint: Color, attach: bool = true) -> MeshInstance3D:
	var x := size.x * 0.5
	var y := size.y * 0.5
	var z := size.z * 0.5
	var cut := minf(bevel, minf(x, z) * 0.60)
	var lip := minf(cut * 0.60, y * 0.35)
	var mesh := LandmarkMesh.loft([
		LandmarkMesh.chamfered_section(x - lip, z - lip, -y, cut * 0.8),
		LandmarkMesh.chamfered_section(x, z, -y + lip, cut),
		LandmarkMesh.chamfered_section(x, z, y - lip, cut),
		LandmarkMesh.chamfered_section(x - lip, z - lip, y, cut * 0.8),
	])
	return _attach(mesh, at, tint, 0.0, attach)

func _box(at: Vector3, size: Vector3, tint: Color, glow: float = 0.0, attach: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _attach(mesh, at, tint, glow, attach)

func _attach(mesh: Mesh, at: Vector3, tint: Color, glow: float, attach: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	if glow > 0.0:
		var lit := StandardMaterial3D.new()
		lit.albedo_color = tint
		lit.emission_enabled = true
		lit.emission = tint
		lit.emission_energy_multiplier = glow
		part.material_override = lit
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		if not _materials.has(tint):
			var paint := ShaderMaterial.new()
			paint.shader = PmxMaterials.Toon
			paint.set_shader_parameter(&"pigment", tint)
			paint.set_shader_parameter(&"textured", false)
			paint.set_shader_parameter(&"surface_kind", PmxMaterials.Role.METAL)
			paint.next_pass = PmxMaterials.make_outline(0.64)
			_materials[tint] = paint
		part.material_override = _materials[tint]
		part.add_to_group(PmxMaterials.AMBIENT_GROUP)
	if attach:
		add_child(part)
	return part
