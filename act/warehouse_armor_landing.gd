extends RefCounted
## 单脚着地用世界空间脚点反解腿部，膝部折叠和髋部下沉时脚掌仍停在撞击点。

const SOLE_DEPTH := 0.194
const PLANT_FORWARD := 0.22
const TRAIL_BACK := 0.29
const TRAIL_LIFT := 0.43
const TRAIL_CONTACT := 0.43
const RELEASE := 0.70

var rig: Skeleton3D
var _left: PackedInt32Array
var _right: PackedInt32Array
var _left_bind: Transform3D
var _right_bind: Transform3D
var _left_sole: Vector3
var _right_sole: Vector3
var _forward := Vector3.RIGHT

func configure(skeleton: Skeleton3D, landing_point: Vector3, forward: Vector3) -> bool:
	if skeleton == null:
		return false
	_left = _indices(skeleton, ".L")
	_right = _indices(skeleton, ".R")
	if _left.has(-1) or _right.has(-1):
		return false
	rig = skeleton
	_forward = forward
	_left_bind = rig.get_bone_global_rest(_left[2])
	_right_bind = rig.get_bone_global_rest(_right[2])
	_left_sole = _place_foot(_left_bind, landing_point) + forward * PLANT_FORWARD
	_right_sole = _place_foot(_right_bind, landing_point) - forward * TRAIL_BACK
	return true

func _indices(skeleton: Skeleton3D, side: String) -> PackedInt32Array:
	return PackedInt32Array([
		skeleton.find_bone("thigh" + side), skeleton.find_bone("shin" + side), skeleton.find_bone("foot" + side),
	])

func _place_foot(bind: Transform3D, ground: Vector3) -> Vector3:
	var rest := rig.to_global(bind.origin)
	var separation := rest - ground
	separation.y = 0.0
	separation -= _forward * separation.dot(_forward)
	return ground + separation + Vector3.UP * SOLE_DEPTH

func left_foot_point() -> Vector3:
	return _left_sole - Vector3.UP * SOLE_DEPTH

func apply_pose(altitude: float, fall: float, landing_age: float) -> void:
	if rig == null:
		return
	var blend := smoothstep(0.25, 0.83, fall) * (1.0 - smoothstep(TRAIL_CONTACT, RELEASE, landing_age))
	if blend <= 0.001:
		return
	var off_ground := TRAIL_LIFT * (1.0 - smoothstep(0.16, TRAIL_CONTACT, landing_age))
	var trail := _right_sole + Vector3.UP * (altitude + off_ground)
	trail -= _forward * (off_ground * 0.37)
	var anchor := _left_sole + Vector3.UP * altitude
	var pole := (rig.global_basis.inverse() * _forward).normalized()
	_solve_leg(_left, _left_bind, anchor, pole, blend)
	_solve_leg(_right, _right_bind, trail, pole, blend)

func _solve_leg(leg: PackedInt32Array, bind: Transform3D, planted: Vector3, forward: Vector3, weight: float) -> void:
	var thigh := rig.get_bone_global_pose(leg[0])
	var shin := rig.get_bone_global_pose(leg[1])
	var boot := rig.get_bone_global_pose(leg[2])
	var goal := boot.origin.lerp(rig.to_local(planted), weight)
	var upper := shin.origin - thigh.origin
	var lower := boot.origin - shin.origin
	var upper_len := upper.length()
	var lower_len := lower.length()
	var reach := goal - thigh.origin
	var along := reach.normalized()
	var distance := clampf(reach.length(), absf(upper_len - lower_len) + 0.001, upper_len + lower_len - 0.001)
	var projection := (upper_len * upper_len + distance * distance - lower_len * lower_len) / (2.0 * distance)
	var bend_direction := (forward - along * forward.dot(along)).normalized()
	var height := sqrt(maxf(upper_len * upper_len - projection * projection, 0.0))
	var knee := thigh.origin + along * projection + bend_direction * height
	var ankle := thigh.origin + along * distance
	var upper_turn := Quaternion(upper.normalized(), (knee - thigh.origin).normalized())
	var lower_turn := Quaternion(lower.normalized(), (ankle - knee).normalized())
	rig.set_bone_global_pose(leg[0], Transform3D(Basis(upper_turn) * thigh.basis, thigh.origin))
	rig.set_bone_global_pose(leg[1], Transform3D(Basis(lower_turn) * shin.basis, knee))
	rig.set_bone_global_pose(leg[2], Transform3D(boot.basis.orthonormalized().slerp(bind.basis.orthonormalized(), weight), ankle))
