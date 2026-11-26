class_name LockOnController
extends RefCounted

const DEFAULT_RANGE := 19.0

var fighter: CharacterBody3D
var camera: Camera3D
var targets: Array[CharacterBody3D] = []
var locked: CharacterBody3D
var lock_distance_hold := false
var max_range := DEFAULT_RANGE

func configure(owner_fighter: CharacterBody3D, cam: Camera3D, target_list: Array[CharacterBody3D], lock_range: float = DEFAULT_RANGE) -> void:
	fighter = owner_fighter
	camera = cam
	targets = target_list
	max_range = lock_range

func closest() -> CharacterBody3D:
	if not is_instance_valid(fighter):
		return null
	var best: CharacterBody3D
	var best_score := max_range
	for guard in targets:
		if is_instance_valid(guard) and guard.active:
			var displacement := guard.global_position - fighter.global_position
			var dist := displacement.length()
			var dir := displacement / dist if dist > 0.0001 else Vector3.ZERO
			var score: float = dist - fighter.aim.dot(dir) * 0.85
			if score < best_score:
				best_score = score
				best = guard
	return best

func set_lock(target: CharacterBody3D) -> void:
	if is_instance_valid(locked) and is_instance_valid(locked.lock_indicator):
		locked.lock_indicator.hide()
	locked = target
	lock_distance_hold = false
	if is_instance_valid(fighter):
		fighter.target = locked
	if is_instance_valid(locked) and is_instance_valid(locked.lock_indicator):
		locked.lock_indicator.show()

func acquire_lock(camera_yaw: float = 0.0) -> CharacterBody3D:
	if not is_instance_valid(fighter):
		return null
	var best: CharacterBody3D
	var shortest := max_range
	var forward := Vector3.FORWARD.rotated(Vector3.UP, camera_yaw)
	for guard in targets:
		if not is_instance_valid(guard) or not guard.active:
			continue
		if is_instance_valid(camera) and not camera.is_position_in_frustum(guard.global_position + Vector3.UP):
			continue
		var offset := guard.global_position - fighter.global_position
		if offset.dot(forward) < -0.20:
			continue
		var gap := offset.length()
		if gap < shortest:
			best = guard
			shortest = gap
	return best if is_instance_valid(best) else closest()

func toggle_lock(camera_yaw: float = 0.0) -> void:
	set_lock(null if is_instance_valid(locked) else acquire_lock(camera_yaw))

func cycle_lock(camera_yaw: float = 0.0) -> void:
	if not is_instance_valid(fighter):
		return
	if not is_instance_valid(locked):
		set_lock(acquire_lock(camera_yaw))
		return
	var origin := fighter.global_position
	var from := locked.global_position - origin
	from.y = 0.0
	if from.length_squared() < 0.01:
		from = fighter.aim
	var best_angle := INF
	var next: CharacterBody3D
	for guard in targets:
		if not is_instance_valid(guard) or guard == locked or not guard.active:
			continue
		var relative := guard.global_position - origin
		if relative.length_squared() > max_range * max_range:
			continue
		relative.y = 0.0
		var angle := fposmod(from.signed_angle_to(relative, Vector3.UP), TAU)
		if angle < best_angle:
			best_angle = angle
			next = guard
	if is_instance_valid(next):
		set_lock(next)

func on_target_defeated(guard: CharacterBody3D) -> void:
	if guard == locked:
		set_lock(closest())

func update_camera_tracking(anchor: Vector3, fighter_origin: Vector3, camera_yaw: float, delta: float, snap: bool, manual_override: bool, use_interp: bool) -> Dictionary:
	var focus := anchor
	if is_instance_valid(locked) and not manual_override:
		var locked_origin := locked.get_global_transform_interpolated().origin if (not snap and use_interp) else locked.global_position
		var offset := locked_origin - fighter_origin
		var plan := Vector2(offset.x, offset.z)
		var release_distance := 1.30 if lock_distance_hold else 0.95
		lock_distance_hold = plan.length_squared() < release_distance * release_distance
		if not lock_distance_hold:
			var goal := atan2(-offset.x, -offset.z)
			var turn := wrapf(goal - camera_yaw, -PI, PI)
			camera_yaw = wrapf(camera_yaw + clampf(turn * (1.0 - exp(-delta * 6.2)), -3.8 * delta, 3.8 * delta), -PI, PI)
		focus += Vector3(plan.x, clampf(offset.y, -0.65, 1.65), plan.y).limit_length(5.0) * 0.16
	return {"yaw": camera_yaw, "focus": focus}
