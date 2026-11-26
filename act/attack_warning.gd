extends MeshInstance3D

var fill: StandardMaterial3D
var hue: Color

func configure(reach: float, arc: float, color: Color) -> void:
	hue = color
	fill = material(0.15)
	var outline := material(0.88)
	var geometry := ImmediateMesh.new()
	var extent := acos(clampf(arc, -1.0, 1.0))
	var segments := maxi(12, ceili(extent * 16.0))
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES, fill)
	for i in range(segments):
		var left := rim(lerpf(-extent, extent, float(i) / segments), reach)
		var right := rim(lerpf(-extent, extent, float(i + 1) / segments), reach)
		geometry.surface_add_vertex(Vector3.ZERO)
		geometry.surface_add_vertex(left)
		geometry.surface_add_vertex(right)
	geometry.surface_end()
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES, outline)
	for i in range(segments):
		var a := lerpf(-extent, extent, float(i) / segments)
		var b := lerpf(-extent, extent, float(i + 1) / segments)
		quad(geometry, rim(a, reach), rim(b, reach), rim(b, reach - 0.055), rim(a, reach - 0.055))
	if extent < PI - 0.001:
		for angle in [-extent, extent]:
			var edge := rim(angle, reach)
			var thickness := Vector3(edge.z, 0, -edge.x).normalized() * 0.027
			quad(geometry, -thickness, edge - thickness, edge + thickness, thickness)
	geometry.surface_end()
	mesh = geometry
	position.y = 0.065
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func rim(angle: float, radius: float) -> Vector3:
	return Vector3(sin(angle) * radius, 0.0, cos(angle) * radius)

func quad(geometry: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, b, c, a, c, d]:
		geometry.surface_add_vertex(point + Vector3.UP * 0.004)

func material(alpha: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	result.albedo_color = Color(hue, alpha)
	return result

func set_charge(fraction: float) -> void:
	fill.albedo_color = Color(hue, lerpf(0.13, 0.43, clampf(fraction, 0.0, 1.0)))
