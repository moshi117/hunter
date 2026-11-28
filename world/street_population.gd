extends Node3D

const WALKER := preload("res://art/characters/street_pedestrian.glb")
const CEL := preload("res://world/street_cast.gdshader")
const Catalog := preload("res://world/street_catalog.gd")
const CULL_METERS := 52.0
const CULL_INTERVAL := 0.28

var routes: Array[Dictionary] = []
var cull_timer := 0.0
var dialogue_focus := Vector3.INF
var dialogue_camera := Vector3.INF
var dialogue_actor: Node3D
static var walker_materials: Dictionary = {}
static var cast_models: Dictionary = {}
static var cel_material: ShaderMaterial

static func warm_cast() -> void:
	for id: String in Catalog.data()["cast"]:
		if not cast_models.has(id):
			cast_models[id] = load("res://art/characters/npc_%s.glb" % id)

static func make_cast(role: String, gait: StringName) -> Node3D:
	var actor := (cast_models[role] as PackedScene).instantiate() as Node3D
	actor.name = "Street_" + role
	if cel_material == null:
		cel_material = ShaderMaterial.new()
		cel_material.shader = CEL
	for piece: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
		piece.material_override = cel_material
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = CULL_METERS + 8.0
	play(actor, gait)
	return actor

static func player_of(actor: Node3D) -> AnimationPlayer:
	return actor.find_child("AnimationPlayer", true, false) as AnimationPlayer

static func play(actor: Node3D, gait: StringName, blend: float = 0.0) -> void:
	var animation := player_of(actor)
	if animation != null and animation.has_animation(gait):
		if gait in [&"Idle", &"Walk"]:
			animation.get_animation(gait).loop_mode = Animation.LOOP_LINEAR
		if animation.current_animation != gait:
			animation.play(gait, blend)

func add_route(a: Vector3, b: Vector3, role: String, yaw: float = 0.0, chat: bool = true) -> void:
	var index := routes.size()
	var stationary := a.is_equal_approx(b)
	var speed := 0.0 if stationary else 0.91 + float(index % 4) * 0.11
	var phase := fposmod(float(index) * 0.53, 2.0)
	var figure := make_cast(role, &"Idle" if stationary else &"Walk")
	figure.position = _route_position(a, b, phase)
	figure.rotation.y = yaw
	var animation := player_of(figure)
	animation.speed_scale = 1.0 if stationary else speed / 1.13
	animation.active = false
	figure.hide()
	add_child(figure)
	routes.append({"a": a, "b": b, "rate": speed / maxf(a.distance_to(b), 0.1), "phase": phase,
		"figure": figure, "animation": animation, "nearby": false, "role": role, "talk_index": index,
		"stationary": stationary, "chat": chat})

func set_stop_active(at: Vector3, enabled: bool) -> void:
	for route: Dictionary in routes:
		if route["stationary"] and route["a"] == at:
			route["unavailable"] = not enabled
			if not enabled:
				route["figure"].hide()
				route["animation"].active = false
			cull_timer = 0.0
			return

func nearby(at: Vector3) -> Dictionary:
	var closest := 2.35 * 2.35
	var result := {}
	for route in routes:
		var actor: Node3D = route["figure"]
		var distance := at.distance_squared_to(actor.global_position)
		if route["chat"] and actor.visible and distance < closest:
			closest = distance
			result = route
	return result

func talk_line(route: Dictionary, district_id: int) -> String:
	var lines: Dictionary = Catalog.role(route["role"])["lines"]
	var local: Array = lines.get(str(district_id), lines.values()[0])
	var index: int = route["talk_index"]
	route["talk_index"] = index + 1
	return local[index % local.size()]

static func make_figure(tint: Color, gait: StringName) -> Node3D:
	var visual := WALKER.instantiate() as Node3D
	if not walker_materials.has(tint):
		var colors := StandardMaterial3D.new()
		colors.vertex_color_use_as_albedo = true
		colors.albedo_color = tint
		colors.roughness = 0.91
		walker_materials[tint] = colors
	for piece: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		piece.material_override = walker_materials[tint]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = 70.0
	var animation := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	animation.get_animation(gait).loop_mode = Animation.LOOP_LINEAR
	animation.play(gait)
	return visual

static func _route_position(a: Vector3, b: Vector3, phase: float) -> Vector3:
	return a.lerp(b, phase if phase <= 1.0 else 2.0 - phase)

func tick(delta: float, player_pos: Vector3) -> void:
	cull_timer -= delta
	var update_cull := cull_timer <= 0.0
	if update_cull:
		cull_timer = CULL_INTERVAL
	for route in routes:
		if route.get("unavailable", false):
			continue
		var figure: Node3D = route["figure"]
		var animation: AnimationPlayer = route["animation"]
		var a: Vector3 = route["a"]
		var b: Vector3 = route["b"]
		var cycle: float = route["phase"]
		var speaking := figure == dialogue_actor
		var paused := speaking or (dialogue_focus.is_finite() and _route_position(a, b, cycle).distance_squared_to(dialogue_focus) <= 16.0)
		if not paused:
			cycle = fposmod(cycle + delta * float(route["rate"]), 2.0)
		var desired := _route_position(a, b, cycle)
		if dialogue_focus.is_finite() and desired.distance_squared_to(dialogue_focus) <= 16.0:
			paused = true
			cycle = route["phase"]
			desired = _route_position(a, b, cycle)
		route["phase"] = cycle
		if update_cull:
			route["nearby"] = player_pos.distance_squared_to(desired) < CULL_METERS * CULL_METERS
		var visible_now: bool = speaking or (route["nearby"] and not (paused and _blocks_dialogue(desired)))
		if figure.visible != visible_now:
			figure.visible = visible_now
			if visible_now:
				figure.position = desired
				figure.reset_physics_interpolation()
		animation.active = figure.visible and (speaking or not paused)
		if speaking:
			play(figure, &"Idle", 0.18)
		if figure.visible and not paused and not route["stationary"]:
			play(figure, &"Walk", 0.18)
			figure.position = desired
			var direction := (b - a) if cycle <= 1.0 else (a - b)
			figure.rotation.y = lerp_angle(figure.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 9.0))

func _blocks_dialogue(at: Vector3) -> bool:
	if not dialogue_camera.is_finite():
		return false
	var feet := Vector3(at.x, 0.0, at.z)
	var eye := Vector3(dialogue_camera.x, 0.0, dialogue_camera.z)
	var subject := Vector3(dialogue_focus.x, 0.0, dialogue_focus.z)
	return feet.distance_squared_to(Geometry3D.get_closest_point_to_segment(feet, eye, subject)) < 1.22 * 1.22
