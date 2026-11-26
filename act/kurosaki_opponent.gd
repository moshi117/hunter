extends "res://act/opponent.gd"

const Cast = preload("res://refined_cast.gd")

var visual: Cast
var strike_window := 0.0

func _build_body() -> void:
	body = Node3D.new()
	body.scale = spec.get("body_scale", Vector3.ONE)
	add_child(body)
	# The base pose driver still updates these arm transforms and the hit indicators.
	for i in range(2):
		var socket := MeshInstance3D.new()
		body.add_child(socket)
		arms.append(socket)
	armor_glow_mesh = part(Vector3(0, 0.96, 0.36), Vector3(0.46, 0.06, 0.04), tint(Color("ffba52"), 2.2))
	armor_glow_mesh.hide()
	feedback = part(Vector3(0, 1.064, 0.302), Vector3(0.79, 0.54, 0.02), tint(Color("d9fff1"), 1.1))
	feedback.hide()
	visual = Cast.new()
	visual.captain = true
	visual.manual_pose = true
	visual.position.y = -0.045
	add_child(visual)

func reset_state(at: Vector3, start_heading: Vector3 = Vector3.BACK) -> void:
	super(at, start_heading)
	strike_window = 0.0
	if is_instance_valid(visual):
		visual.play_motion("Idle", 1.0, 0.0)

func _physics_process(delta: float) -> void:
	super(delta)
	if not is_instance_valid(visual):
		return
	visual.rotation.y = body.rotation.y
	if not active:
		visual.play_motion("Knockdown")
	elif not is_on_floor():
		visual.play_motion("LaunchAir")
	elif stagger > 0.0 or posture_broken:
		strike_window = 0.0
		visual.play_motion("Stagger")
	elif prep > 0.0:
		visual.play_motion("Windup", 1.0, 0.0)
		var progress := 1.0 - prep / maxf(float(pattern.get("windup", 0.01)), 0.01)
		visual.animations.seek(visual.animations.current_animation_length * clampf(progress, 0.0, 1.0), true)
		return
	elif strike_pose > 0.0 or strike_window > 0.0:
		if visual.current != "Strike":
			strike_window = visual.animations.get_animation("Strike").length
		visual.play_motion("Strike")
		strike_window = maxf(0.0, strike_window - delta)
	elif Vector2(velocity.x, velocity.z).length_squared() > 0.07:
		visual.play_motion("Walk")
	else:
		visual.play_motion("GuardHold")
	visual.animations.advance(delta)
