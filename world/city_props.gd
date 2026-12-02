extends RefCounted

const ROOT := "res://art/city/"
const PIGMENT := preload("res://world/city_pigment.gdshader")
const TILE := 28.0
const SHADOW_PROPS := ["shop_awning", "cafe_set", "station_shelter", "vending", "bench", "sheltered_bench", "flowerbed", "arcade_arch", "bridge_truss"]
const AWNING_PANEL_SPAN := 4.32
const AWNING_PANEL_CENTER := 0.18
const AWNING_SEAM_OVERLAP := 0.018
const RANGES := {
	"hedge": 88.0, "flowerbed": 90.0, "lamp": 112.0, "signal": 112.0, "bench": 82.0,
	"sheltered_bench": 104.0, "station_shelter": 135.0, "bike_rack": 83.0, "vending": 108.0,
	"shop_awning": 114.0, "glass_rail": 114.0, "bridge_truss": 165.0,
	"arcade_arch": 147.0, "clockface": 185.0, "campus_bay": 185.0, "cafe_set": 114.0,
}
const META := &"city_prop_batches"
static var _meshes: Dictionary = {}
static var _matte: ShaderMaterial
static var _glazing: StandardMaterial3D

static func mesh_for(asset: String) -> Mesh:
	if not _meshes.has(asset):
		var packed := load(ROOT + asset + ".glb") as PackedScene
		if packed == null:
			return null
		var source := packed.instantiate()
		var geometry := source as MeshInstance3D
		if geometry == null:
			geometry = source.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
		var mesh := geometry.mesh as ArrayMesh
		if _matte == null:
			_matte = ShaderMaterial.new()
			_matte.shader = PIGMENT
			_glazing = StandardMaterial3D.new()
			_glazing.albedo_color = Color(0.55, 0.75, 0.84, 0.40)
			_glazing.vertex_color_use_as_albedo = true
			_glazing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_glazing.cull_mode = BaseMaterial3D.CULL_DISABLED
			_glazing.roughness = 0.24
		for slot in mesh.get_surface_count():
			var material := mesh.surface_get_material(slot)
			mesh.surface_set_material(slot, _glazing if material.resource_name == "City_Laminated_Glass" else _matte)
		_meshes[asset] = mesh
		source.free()
	return _meshes[asset]

static func place(art: Node3D, asset: String, pos: Vector3, yaw: float = 0.0, size: Vector3 = Vector3.ONE) -> void:
	var queue: Dictionary = art.get_meta(META, {})
	var tile := Vector2i(floori(pos.x / TILE), floori(pos.z / TILE))
	var key := "%s_%d_%d" % [asset, tile.x, tile.y]
	if not queue.has(key):
		queue[key] = {"id": asset, "center": Vector3((tile.x + 0.5) * TILE, 0, (tile.y + 0.5) * TILE), "items": []}
	var entry: Dictionary = queue[key]
	entry["items"].append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), pos - entry["center"]))
	art.set_meta(META, queue)

static func flush(art: Node3D) -> void:
	var queue: Dictionary = art.get_meta(META, {})
	for key: String in queue:
		var entry: Dictionary = queue[key]
		var asset: String = entry["id"]
		var mesh := mesh_for(asset)
		if mesh == null:
			continue
		var transforms: Array = entry["items"]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = mesh
		instances.instance_count = transforms.size()
		for index in transforms.size():
			instances.set_instance_transform(index, transforms[index])
		var batch := MultiMeshInstance3D.new()
		batch.name = "City_" + key
		batch.position = entry["center"]
		batch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		batch.multimesh = instances
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if asset in SHADOW_PROPS else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = RANGES[asset]
		batch.visibility_range_end_margin = 8.0
		batch.lod_bias = 0.72
		art.add_child(batch)
	if art.has_meta(META):
		art.remove_meta(META)

static func span(art: Node3D, asset: String, center: Vector3, length: float, yaw: float = 0.0, width: float = 1.0) -> void:
	var step := 5.0 if asset in ["bridge_truss", "arcade_arch", "campus_bay"] else 3.0
	if asset == "shop_awning":
		step = AWNING_PANEL_SPAN
	var n := maxi(1, roundi(length / step))
	var interval := length / float(n)
	for i in n:
		var segment_center := (i + 0.5) * interval - length * 0.5
		var x_scale := interval / step
		if asset == "shop_awning":
			# 源网格的帆布偏右，接缝留重叠以免露出背后的阴影。
			x_scale = (interval + AWNING_SEAM_OVERLAP) / step
			segment_center -= AWNING_PANEL_CENTER * x_scale
		var offset := Vector3(segment_center, 0, 0).rotated(Vector3.UP, yaw)
		place(art, asset, center + offset, yaw, Vector3(x_scale, 1.0, width))

static func collider(parent: Node3D, center: Vector3, dimensions: Vector3, yaw: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 0
	var occupied := BoxShape3D.new()
	occupied.size = dimensions
	var shape := CollisionShape3D.new()
	shape.shape = occupied
	body.add_child(shape)
	parent.add_child(body)

static func railing(art: Node3D, colliders: Node3D, pos: Vector3, length: float, yaw: float = 0.0) -> void:
	span(art, "glass_rail", pos, length, yaw)
	if colliders != null:
		collider(colliders, pos + Vector3.UP * 0.57, Vector3(length, 1.14, 0.12), yaw)
