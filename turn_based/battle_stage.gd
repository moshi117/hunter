extends Node

const Figure := preload("res://kuse_character.gd")
const Captain := preload("res://refined_cast.gd")
const Guard := preload("res://turn_based/guard_visual.gd")
const Population := preload("res://world/street_population.gd")
const CastAvatarLoader := preload("res://world/cast_avatar_loader.gd")
const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")
const LandmarkMesh := preload("res://world/landmark_mesh.gd")
const FLOOR := preload("res://art/textures/warehouse_floor_concrete.png")
const MINT := Color("77ead6")
const AMBER := Color("ffbd73")
const PLAYER_POINT := Vector3(-2.32, 0.0, 0.31)
const ENEMY_POINTS := [Vector3(0.85, 0.0, 0.67), Vector3(2.43, 0.0, -0.40)]
const SOLO_ENEMY_POINT := Vector3(1.76, 0.0, 0.22)

var _world: Node3D
var _hero: Node3D
var _sam: Node3D
var _targets: Array[Node3D] = []
var _rings: Array[MeshInstance3D] = []
var _armor_selected := false

func setup(parent: Control, frame: Rect2, enemies: Array[Dictionary], armor_available: bool, time_slot: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var container := SubViewportContainer.new()
	container.position = frame.position
	container.size = frame.size
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(frame.size)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	_world = Node3D.new()
	viewport.add_child(_world)

	var env_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b8cbff")
	environment.ambient_light_energy = 0.32 if time_slot.is_empty() else 0.46
	env_node.environment = environment
	_world.add_child(env_node)
	var outdoor_day := time_slot == "day"
	_directional(Vector3(-46.0, -67.0, 0.0), Color("fff0db" if outdoor_day else "dbe9ff"), 1.45 if outdoor_day else 1.25, true)
	_directional(Vector3(-22.0, 151.0, 0.0), Color("81d9e6"), 0.36, false)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.98
	camera.far = 24.0
	_world.add_child(camera)
	camera.position = Vector3(0.0, 4.6, 8.8)
	camera.look_at(Vector3(0.0, 0.62, 0.0))
	camera.make_current()
	_make_platform()

	_hero = _make_player(false)
	if armor_available:
		_sam = _make_player(true)
		_sam.hide()
	_ring(PLAYER_POINT, 0.54, MINT)
	for index in enemies.size():
		var point: Vector3 = SOLO_ENEMY_POINT if enemies.size() == 1 else ENEMY_POINTS[index]
		var enemy := _make_enemy(enemies[index])
		_world.add_child(enemy)
		enemy.position = point
		enemy.rotation.y = -0.55
		_targets.append(enemy)
		_rings.append(_ring(point, 0.60, AMBER))
	PmxMaterials.set_ambient(_world, PmxMaterials.OUTDOOR_AMBIENT.get(time_slot, PmxMaterials.WAREHOUSE_AMBIENT))

func _make_enemy(definition: Dictionary) -> Node3D:
	var named := CastAvatarLoader.instantiate_avatar(str(definition.get("cast_id", "")))
	if named != null:
		return named
	var role := str(definition.get("role", ""))
	if definition["id"] == "guard" or role == "robot":
		return Guard.new()
	if role in Population.BODY_PROFILES:
		return Population.make_cast(role, &"Idle")
	var captain := Node3D.new()
	captain.set_script(Captain)
	captain.set("captain", true)
	captain.scale = Vector3.ONE * 0.95
	return captain

func sync(armored: bool, selection: int, alive: Array[bool]) -> void:
	_armor_selected = armored
	if _world == null:
		return
	_hero.visible = not armored
	if is_instance_valid(_sam):
		_sam.visible = armored
	for index in _targets.size():
		_targets[index].visible = alive[index]
		_rings[index].visible = alive[index]
		_rings[index].scale = Vector3.ONE * (1.06 if index == selection else 0.86)
		var paint := _rings[index].material_override as StandardMaterial3D
		paint.emission_energy_multiplier = 1.26 if index == selection else 0.30

func show_player(report: Dictionary) -> void:
	if _world == null:
		return
	var actor := _sam if _armor_selected else _hero
	match str(report["command"]):
		"guard", "transform":
			var burst := _ring(PLAYER_POINT, 0.61, Color("ff8c5e") if _armor_selected else MINT)
			var wave := create_tween().set_parallel(true)
			wave.tween_property(burst, "scale", Vector3.ONE * 1.95, 0.28)
			wave.tween_property(burst, "transparency", 1.0, 0.28)
			await wave.finished
			burst.queue_free()
		_:
			var hit_color := Color("ff9261") if _armor_selected else MINT
			for hit: Dictionary in report["hits"]:
				var target := _targets[int(hit["index"])]
				_pulse(actor.position, target.position, hit_color)
				_nudge(target, Vector3(0.13, 0.04, 0.0), 0.19)
			await _nudge(actor, Vector3(0.34, 0.06, 0.0), 0.25)

func show_enemy(report: Dictionary) -> void:
	if _world == null:
		return
	var actor := _targets[int(report["index"])]
	if report["stagger"]:
		await _nudge(actor, Vector3(0.13, 0.04, 0.0), 0.18)
	else:
		_pulse(actor.position, PLAYER_POINT, AMBER)
		_nudge(_sam if _armor_selected else _hero, Vector3(-0.13, 0.04, 0.0), 0.18)
		await _nudge(actor, Vector3(-0.26, 0.04, 0.0), 0.22)

func _make_player(armor: bool) -> Node3D:
	var node := Node3D.new()
	node.set_script(Figure)
	node.set("use_warehouse_armor", armor)
	_world.add_child(node)
	node.position = PLAYER_POINT
	node.rotation.y = 0.76
	node.scale = Vector3.ONE * (0.94 if armor else 1.06)
	return node

func _make_platform() -> void:
	var edge := MeshInstance3D.new()
	var center := Vector2(0.0, 0.21)
	edge.mesh = LandmarkMesh.loft([
		LandmarkMesh.chamfered_section(3.71, 1.17, -0.27, 0.29, center),
		LandmarkMesh.chamfered_section(3.91, 1.39, -0.17, 0.25, center),
		LandmarkMesh.chamfered_section(3.91, 1.39, -0.09, 0.25, center),
		LandmarkMesh.chamfered_section(3.84, 1.31, -0.01, 0.22, center),
	])
	var alloy := _paint(Color("3f5565"), false)
	alloy.metallic = 0.34
	edge.material_override = alloy
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(edge)
	var upper := _box(_world, Vector3(7.34, 0.04, 2.44), Vector3(0, -0.02, 0.21), Color("82919d"))
	# 舞台面接收人物阴影，边框和薄面层不参与投射，避免板层互相遮暗。
	upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := upper.material_override as StandardMaterial3D
	paint.albedo_texture = FLOOR
	paint.uv1_scale = Vector3(2.05, 1.05, 1.0)
	paint.roughness = 0.87
	for rail: float in [-1.05, 1.47]:
		_box(_world, Vector3(7.34, 0.012, 0.024), Vector3(0, -0.003, rail), Color("86a7ad")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x: float in [-2.9, 0.0, 2.9]:
		_box(_world, Vector3(0.38, 0.034, 0.027), Vector3(x, -0.128, 1.603), Color("6a919e")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for index in 8:
		_box(_world, Vector3(0.08, 0.016, 0.24), Vector3(-3.64 + index * 0.158, 0.007, 1.02), Color("e8aa69")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _directional(rotation: Vector3, tint: Color, energy: float, shadows: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = rotation
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 16.0
	light.shadow_normal_bias = 0.08
	light.shadow_bias = 0.015
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_split_1 = 0.75
	light.directional_shadow_blend_splits = true
	_world.add_child(light)

func _ring(point: Vector3, radius: float, tint: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.024
	mesh.outer_radius = radius
	mesh.rings = 24
	mesh.ring_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Vector3(point.x, 0.016, point.z)
	node.material_override = _paint(tint, true)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(node)
	return node

func _box(parent: Node3D, extent: Vector3, point: Vector3, tint: Color, glow: bool = false) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = extent
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = point
	node.material_override = _paint(tint, glow)
	parent.add_child(node)
	return node

func _paint(tint: Color, glow: bool) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.roughness = 0.69
	paint.emission_enabled = glow
	paint.emission = tint
	paint.emission_energy_multiplier = 0.9
	return paint

func _pulse(origin: Vector3, goal: Vector3, tint: Color) -> void:
	var start := origin + Vector3(0.0, 0.72, 0.0)
	var end := goal + Vector3(0.0, 0.68, 0.0)
	var bolt := _box(_world, Vector3(0.045, 0.045, start.distance_to(end)), (start + end) * 0.5, tint, true)
	bolt.look_at(end)
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flash := create_tween()
	flash.tween_property(bolt, "transparency", 1.0, 0.16)
	flash.tween_callback(bolt.queue_free)

func _nudge(actor: Node3D, offset: Vector3, duration: float) -> void:
	var origin := actor.position
	var movement := create_tween().set_trans(Tween.TRANS_QUAD)
	movement.tween_property(actor, "position", origin + offset, duration * 0.34).set_ease(Tween.EASE_OUT)
	movement.tween_property(actor, "position", origin, duration * 0.66).set_ease(Tween.EASE_IN_OUT)
	await movement.finished
