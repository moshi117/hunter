extends Node3D

const TONES := {
	"contact": Color("fff1ab"), "strike": Color("ffcd80"), "miss": Color("79aab7"),
	"air": Color("a6f5ff"), "dash": Color("9cccb9"),
}
var pigments := {}
var flashes: Array[MeshInstance3D] = []
var arcs: Array[MeshInstance3D] = []
var index_flash := 0
var index_arc := 0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 1.25
	ball.radial_segments = 10
	ball.rings = 4
	var stroke := ImmediateMesh.new()
	stroke.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(18):
		var u := float(i) / 17.0
		var angle := lerpf(-1.12, 1.12, u)
		var offset := Vector3.FORWARD.rotated(Vector3.UP, angle) * 0.64
		var y := 0.20 * (u - 0.5)
		stroke.surface_add_vertex(offset + Vector3.UP * (y - 0.045))
		stroke.surface_add_vertex(offset * (1.0 - 0.12 * sin(u * PI)) + Vector3.UP * (y + 0.075))
	stroke.surface_end()
	for name in TONES:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = TONES[name]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pigments[name] = mat
	for i in range(12):
		flashes.append(visual(ball))
	for i in range(5):
		arcs.append(visual(stroke))

func visual(mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.hide()
	return instance

func pulse(at: Vector3, id: String, span: float) -> void:
	var instance := flashes[index_flash]
	index_flash = (index_flash + 1) % flashes.size()
	instance.global_position = at
	instance.material_override = pigments[id]
	play(instance, Vector3.ONE * span, Vector3.ONE * 0.005, 0.145)

func slash(at: Vector3, direction: Vector3, reach: float, hit: bool) -> void:
	var instance := arcs[index_arc]
	index_arc = (index_arc + 1) % arcs.size()
	instance.global_position = at + Vector3.UP * 1.05
	instance.rotation.y = atan2(-direction.x, -direction.z)
	instance.material_override = pigments["strike" if hit else "miss"]
	play(instance, Vector3(reach, 1.0, reach), Vector3(reach * 1.26, 0.45, reach * 1.26), 0.108)

func play(instance: MeshInstance3D, full: Vector3, last: Vector3, duration: float) -> void:
	var previous: Tween = instance.get_meta("animation") if instance.has_meta("animation") else null
	if is_instance_valid(previous):
		previous.kill()
	instance.scale = full
	instance.show()
	var animation := create_tween()
	instance.set_meta("animation", animation)
	animation.tween_property(instance, "scale", last, duration)
	animation.tween_callback(instance.hide)
