extends RefCounted

## Builds closed architectural shells from ordered cross-sections. The render mesh
## is independent of the simpler physics footprint, including across LOD changes.
static func loft(sections: Array, smooth: bool = false) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = sections[0].size()
	for layer in range(sections.size() - 1):
		var lower: PackedVector3Array = sections[layer]
		var upper: PackedVector3Array = sections[layer + 1]
		for i in range(sides):
			var j := (i + 1) % sides
			surface.set_smooth_group(i if smooth else -1)
			_emit(surface, lower[i], lower[j], upper[j], Vector2(0, layer), Vector2(1, layer), Vector2(1, layer + 1))
			_emit(surface, lower[i], upper[j], upper[i], Vector2(0, layer), Vector2(1, layer + 1), Vector2(0, layer + 1))
	surface.set_smooth_group(-1)
	var first: PackedVector3Array = sections.front()
	var last: PackedVector3Array = sections.back()
	for i in range(1, sides - 1):
		_emit(surface, first[0], first[i + 1], first[i], Vector2.ZERO, Vector2.ONE, Vector2.RIGHT)
		_emit(surface, last[0], last[i], last[i + 1], Vector2.ZERO, Vector2.RIGHT, Vector2.ONE)
	surface.generate_normals()
	surface.index()
	return surface.commit()

static func _emit(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2) -> void:
	surface.set_uv(uv_a)
	surface.add_vertex(a)
	surface.set_uv(uv_b)
	surface.add_vertex(b)
	surface.set_uv(uv_c)
	surface.add_vertex(c)

static func chamfered_section(x: float, z: float, y: float, cut: float, drift: Vector2 = Vector2.ZERO) -> PackedVector3Array:
	var outline := PackedVector2Array([
		Vector2(-x + cut, -z), Vector2(x - cut, -z), Vector2(x, -z + cut), Vector2(x, z - cut),
		Vector2(x - cut, z), Vector2(-x + cut, z), Vector2(-x, z - cut), Vector2(-x, -z + cut),
	])
	var section := PackedVector3Array()
	for point in outline:
		section.append(Vector3(point.x + drift.x, y, point.y + drift.y))
	return section

static func arch(radius: Vector2, thickness: float, depth: float, steps: int) -> ArrayMesh:
	var sections: Array[PackedVector3Array] = []
	for i in range(steps + 1):
		var angle := PI * float(i) / steps
		var local := Vector2(cos(angle), sin(angle))
		var center := radius * local
		var normal := Vector2(local.x / radius.x, local.y / radius.y).normalized()
		var ring := PackedVector3Array()
		for corner: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
			var xy := center + normal * thickness * corner.x * 0.5
			ring.append(Vector3(xy.x, xy.y, depth * corner.y * 0.5))
		sections.append(ring)
	return loft(sections)

static func foil(length: float, steps: int) -> ArrayMesh:
	var sections: Array[PackedVector3Array] = []
	for i in range(steps + 1):
		var t := float(i) / steps
		var chord := lerpf(0.84, 0.13, t) + sin(t * PI) * 0.54
		var shift := t * t * 0.67
		var twist := lerpf(0.39, -0.29, t)
		var ring := PackedVector3Array()
		for k in range(10):
			var theta := TAU * float(k) / 10.0
			var profile := Vector2(chord * cos(theta) * 0.5, chord * sin(theta) * (0.16 + 0.08 * cos(theta))).rotated(twist)
			ring.append(Vector3(profile.x + shift, 0.48 + length * t, profile.y))
		sections.append(ring)
	return loft(sections, true)
