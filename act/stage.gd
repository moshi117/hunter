extends Node3D

const SPAWN := Vector3(-8.45, 0.045, 4.7)
const EXIT := Vector3(6.7, 0.05, -1.8)
const FLOOR := Color("394d5b")
const EDGE := Color("deb273")
var finish_marker: MeshInstance3D

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("172737")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b6c9e7")
	env.ambient_light_energy = 0.64
	env.fog_enabled = true
	env.fog_light_color = Color("263b4d")
	env.fog_density = 0.014
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, -26, 0)
	key.light_color = Color("ffdcb0")
	key.light_energy = 1.45
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 33.0
	add_child(key)
	box(Vector3(-9.6,-0.32,0),Vector3(15.0,0.64,17.0),FLOOR,true)
	box(Vector3(9.4,-0.32,0),Vector3(12.4,0.64,17.0),FLOOR,true)
	box(Vector3(0.55,-0.14,-1.8),Vector3(5.4,0.28,2.8),FLOOR,true)
	box(Vector3(0,-2.15,0),Vector3(36.0,0.10,19.0),Color("202d3a"))
	for x in [-2.19, 3.3]:
		box(Vector3(x,0.012,0),Vector3(0.13,0.025,16.9),EDGE)
	for x in [-16.9, 15.36]:
		box(Vector3(x,0.45,0),Vector3(0.32,0.9,17.0),Color("60717d"),true)
	for z in [-8.36, 8.36]:
		for x in [-9.6,9.4]:
			box(Vector3(x,0.45,z),Vector3(14.8 if x < 0 else 12.1,0.9,0.24),Color("60717d"),true)
	for column in range(-15,15,2):
		if column < -2 or column > 3:
			box(Vector3(column,0.009,0),Vector3(0.031,0.018,16.5),Color("586b78"))
	for row in range(-7,8,2):
		box(Vector3(-9.6,0.010,row),Vector3(14.8,0.020,0.030),Color("586b78"))
		box(Vector3(9.4,0.010,row),Vector3(12.1,0.020,0.030),Color("586b78"))
	for x in [-13.0,-5.5,6.2,12.2]:
		box(Vector3(x,3.16,-7.4),Vector3(0.12,6.3,0.17),Color("566973"),true,0.0,8)
		box(Vector3(x,5.84,-7.09),Vector3(0.76,0.12,0.47),EDGE,false,0.80)
		box(Vector3(x,1.04,-6.30),Vector3(1.60,2.08,1.74),Color("848376") if x > 0 else Color("9e7d63"),true)
	for line in range(9):
		box(Vector3(0.28,-1.80,7.8 - line * 1.82),Vector3(5.08,0.035,0.092),Color("57616c"))
	for x in [-1.2,2.25]:
		box(Vector3(x,-1.76,0),Vector3(0.09,0.082,17),Color("a19c89"))
	finish_marker = box(EXIT + Vector3(0,0.04,0),Vector3(2.25,0.065,2.20),Color("84d4b3"),false,0.50)
	finish_marker.hide()

func box(at: Vector3, size: Vector3, tone: Color, solid: bool = false, light: float = 0.0, collision_layer: int = 1) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = shape
	instance.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	if light > 0.0:
		material.emission_enabled = true
		material.emission = tone
		material.emission_energy_multiplier = light
	instance.material_override = material
	if not solid:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = collision_layer
		var collider := CollisionShape3D.new()
		var geometry := BoxShape3D.new()
		geometry.size = size
		collider.shape = geometry
		body.position = at
		body.add_child(collider)
		add_child(body)
	return instance
