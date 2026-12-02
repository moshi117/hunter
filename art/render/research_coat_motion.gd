extends SkeletonModifier3D

const SPRING_RATE := 13.0
const ACCEL_TO_BEND := 0.0075
const MAX_BEND := 0.115
const MAX_SAMPLE_ACCEL := 31.0

var _hem_ids: PackedInt32Array
var _bone_axes: Array[Basis] = []
var _panel_weights: PackedFloat32Array
var _skirt_parents: PackedInt32Array
var _skirt_rest: Array[Quaternion] = []
var _skirt_pressure: PackedFloat32Array
var _previous := Vector2.ZERO
var _has_velocity := false
var _bend := Vector2.ZERO
var _rate := Vector2.ZERO

func configure(hem_ids: PackedInt32Array) -> void:
	_hem_ids = hem_ids
	var skeleton := get_skeleton()
	var waist_center := Vector2.ZERO
	for id in _hem_ids:
		var origin := skeleton.get_bone_global_rest(skeleton.get_bone_parent(id)).origin
		waist_center += Vector2(origin.x, origin.z)
	waist_center /= _hem_ids.size()
	for id in _hem_ids:
		var rest := skeleton.get_bone_global_rest(id)
		_bone_axes.append(rest.basis.orthonormalized().inverse())
		_panel_weights.append(lerpf(0.42, 1.0, clampf((0.07 - rest.origin.z) / 0.15, 0.0, 1.0)))
		var skirt := skeleton.get_bone_parent(id)
		var origin := skeleton.get_bone_global_rest(skirt).origin
		var outward := (Vector2(origin.x, origin.z) - waist_center).normalized()
		_skirt_parents.append(skirt)
		_skirt_rest.append(skeleton.get_bone_rest(skirt).basis.get_rotation_quaternion())
		_skirt_pressure.append(0.66 * smoothstep(-0.34, 0.80, -outward.y))

func reset_motion() -> void:
	_has_velocity = false
	_bend = Vector2.ZERO
	_rate = Vector2.ZERO

func track_wearer(world_velocity: Vector3, delta: float) -> void:
	if not active or delta <= 0.0:
		return
	var local := global_basis.orthonormalized().inverse() * world_velocity
	var planar := Vector2(local.x, local.z)
	if not _has_velocity:
		_previous = planar
		_has_velocity = true
	var acceleration := ((planar - _previous) / delta).limit_length(MAX_SAMPLE_ACCEL)
	_previous = planar
	var goal := (acceleration * -ACCEL_TO_BEND).limit_length(MAX_BEND)
	# 用临界阻尼的解析更新处理转向、减速与停步，布料可以比双脚迟一步收势。
	var difference := _bend - goal
	var change := _rate + difference * SPRING_RATE
	var decay := exp(-SPRING_RATE * delta)
	_bend = goal + (difference + change * delta) * decay
	_rate = (_rate - change * SPRING_RATE * delta) * decay

func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	# 穿白衣时两侧和背面的短裙受上层布料约束，正面仍留出迈腿空间。
	for index in _skirt_parents.size():
		var id := _skirt_parents[index]
		var pose := skeleton.get_bone_pose_rotation(id)
		skeleton.set_bone_pose_rotation(id, pose.slerp(_skirt_rest[index], _skirt_pressure[index]).normalized())
	if _bend.length_squared() < 0.000001:
		return
	var angle := _bend.length()
	var axis := Vector3(-_bend.y, 0.0, _bend.x) / angle
	for index in _hem_ids.size():
		var id := _hem_ids[index]
		var offset := Quaternion(_bone_axes[index] * axis, angle * _panel_weights[index])
		skeleton.set_bone_pose_rotation(id, (skeleton.get_bone_pose_rotation(id) * offset).normalized())
