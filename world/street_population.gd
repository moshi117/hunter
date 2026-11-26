extends Node3D

const WALKER := preload("res://art/characters/street_pedestrian.glb")
const CULL_METERS := 52.0
const CULL_INTERVAL := 0.28

const TINTS: Array[Color] = [Color("fffcfc"), Color("e8f1ff"), Color("fff0de"), Color("e6f6ee")]
var routes: Array[Dictionary] = []
var clock := 0.0
var cull_timer := 0.0

func add_route(a: Vector3, b: Vector3) -> void:
	var index := routes.size()
	var variant := index % TINTS.size()
	routes.append({"a": a, "b": b, "span": a.distance_to(b), "phase": float(index) * 0.53,
		"speed": 1.05 + float(variant) * 0.13, "variant": variant, "figure": null, "animation": null})

static func make_figure(tint: Color, gait: StringName) -> Node3D:
	var visual := WALKER.instantiate() as Node3D
	var colors := StandardMaterial3D.new()
	colors.vertex_color_use_as_albedo = true
	colors.albedo_color = tint
	colors.roughness = 0.91
	for piece: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		piece.material_override = colors
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = 70.0
	var animation := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	animation.get_animation(gait).loop_mode = Animation.LOOP_LINEAR
	animation.play(gait)
	return visual

func tick(delta: float, player_pos: Vector3) -> void:
	clock += delta
	cull_timer -= delta
	var update_cull := cull_timer <= 0.0
	if update_cull:
		cull_timer = CULL_INTERVAL
	for route in routes:
		var figure: Node3D = route["figure"]
		if not update_cull and (figure == null or not figure.visible):
			continue
		var cycle := fposmod(float(route["phase"]) + clock * float(route["speed"]) / maxf(float(route["span"]), 0.1), 2.0)
		var a: Vector3 = route["a"]
		var b: Vector3 = route["b"]
		var desired := a.lerp(b, cycle if cycle <= 1.0 else 2.0 - cycle)
		if update_cull:
			var nearby := player_pos.distance_squared_to(desired) < CULL_METERS * CULL_METERS
			if figure == null and nearby:
				var variant := int(route["variant"])
				figure = make_figure(TINTS[variant], &"Walk")
				figure.scale = Vector3.ONE * (0.97 + float(variant) * 0.032)
				figure.position = desired
				add_child(figure)
				var animation := figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
				animation.speed_scale = float(route["speed"]) / 1.13
				route["figure"] = figure
				route["animation"] = animation
			if figure != null and figure.visible != nearby:
				figure.visible = nearby
				route["animation"].active = nearby
				if nearby:
					figure.position = desired
					figure.reset_physics_interpolation()
		if figure != null and figure.visible:
			figure.position = desired
			var direction := (b - a) if cycle <= 1.0 else (a - b)
			figure.rotation.y = lerp_angle(figure.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 9.0))
