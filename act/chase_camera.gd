extends Camera3D

const DISTANCE := 4.85
const WALL_CLEARANCE := 0.12
const TELEPORT_DISTANCE := 4.0
var sweep := PhysicsShapeQueryParameters3D.new()
var sweep_result := 1.0
var boom_length := 0.0
var reference_point := Vector3.ZERO
var look_point := Vector3.ZERO
var initialized := false
var fov_kick := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = 64.0
	near = 0.16
	far = 420.0
	var radius := SphereShape3D.new()
	radius.radius = 0.25
	sweep.shape = radius
	sweep.collision_mask = 1 | 8
	sweep.margin = 0.035
	make_current()
	reset_physics_interpolation()

func offset(yaw: float, pitch: float) -> Vector3:
	return Vector3(0.47, 0.83 + tan(pitch) * DISTANCE, DISTANCE).rotated(Vector3.UP, yaw)

func sample_collision(body_focus: Vector3, yaw: float, pitch: float) -> void:
	var origin := reference_point if initialized and reference_point.distance_squared_to(body_focus) <= TELEPORT_DISTANCE * TELEPORT_DISTANCE else body_focus
	sweep.transform = Transform3D(Basis.IDENTITY, origin)
	sweep.motion = offset(yaw, pitch)
	var fractions := get_world_3d().direct_space_state.cast_motion(sweep)
	sweep_result = fractions[0] if not fractions.is_empty() else 1.0

func kick_fov(amount: float) -> void:
	fov_kick = clampf(fov_kick + amount, -8.0, 9.0)

func follow(body_focus: Vector3, aim_focus: Vector3, yaw: float, pitch: float, shake: float, delta: float) -> void:
	var teleported := not initialized or reference_point.distance_squared_to(body_focus) > TELEPORT_DISTANCE * TELEPORT_DISTANCE
	if teleported:
		reference_point = body_focus
		look_point = aim_focus
		boom_length = 0.0
		initialized = true
	reference_point = reference_point.lerp(body_focus, 1.0 - exp(-delta * 18.0))
	look_point = look_point.lerp(aim_focus, 1.0 - exp(-delta * 14.0))
	var arm := offset(yaw, pitch)
	var full := arm.length()
	var available := maxf(0.31, full * sweep_result - (WALL_CLEARANCE if sweep_result < 1.0 else 0.0))
	if boom_length <= 0.0 or boom_length > available:
		boom_length = available
	else:
		boom_length = lerpf(boom_length, available, 1.0 - exp(-delta * 7.0))
	fov_kick = lerpf(fov_kick, 0.0, 1.0 - exp(-delta * 10.5))
	var lens := clampf(lerpf(80.0, 64.0, smoothstep(0.75, 2.80, boom_length)) + fov_kick, 52.0, 88.0)
	if absf(fov - lens) > 0.05:
		fov = lens
	var tick := Time.get_ticks_msec() * 0.10
	var sway := Vector3(sin(tick), cos(tick * 1.17), 0.0) * shake * smoothstep(0.34, 1.12, boom_length)
	global_position = reference_point + arm * (boom_length / full) + sway
	if global_position.distance_squared_to(look_point) > 0.01:
		look_at(look_point)
	if teleported:
		reset_physics_interpolation()
