extends Node3D

const WALKER := preload("res://art/characters/street_pedestrian.glb")
const CULL_METERS := 52.0
const CULL_INTERVAL := 0.28

const TINTS: Array[Color] = [Color("fffcfc"), Color("e8f1ff"), Color("fff0de"), Color("e6f6ee")]
var routes: Array[Dictionary] = []
var cull_timer := 0.0
var dialogue_focus := Vector3.INF
var dialogue_camera := Vector3.INF
static var walker_materials: Dictionary = {}

func add_route(a: Vector3, b: Vector3) -> void:
	var index := routes.size()
	var variant := index % TINTS.size()
	var speed := 1.05 + float(variant) * 0.13
	var phase := fposmod(float(index) * 0.53, 2.0)
	var figure := make_figure(TINTS[variant], &"Walk")
	figure.scale = Vector3.ONE * (0.97 + float(variant) * 0.032)
	figure.position = _route_position(a, b, phase)
	var animation := figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
	animation.speed_scale = speed / 1.13
	animation.active = false
	figure.hide()
	add_child(figure)
	routes.append({"a": a, "b": b, "rate": speed / maxf(a.distance_to(b), 0.1), "phase": phase,
		"figure": figure, "animation": animation, "nearby": false})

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
		var figure: Node3D = route["figure"]
		var animation: AnimationPlayer = route["animation"]
		var a: Vector3 = route["a"]
		var b: Vector3 = route["b"]
		var cycle: float = route["phase"]
		var paused := dialogue_focus.is_finite() and _route_position(a, b, cycle).distance_squared_to(dialogue_focus) <= 16.0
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
		var visible_now: bool = route["nearby"] and not (paused and _blocks_dialogue(desired))
		if figure.visible != visible_now:
			figure.visible = visible_now
			if visible_now:
				figure.position = desired
				figure.reset_physics_interpolation()
		animation.active = figure.visible and not paused
		if figure.visible and not paused:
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
