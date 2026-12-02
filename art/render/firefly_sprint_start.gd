extends SkeletonModifier3D

const LEAN_IN := 0.075
const FIRST_PUSH := 0.18
const RECOVER := 0.42
const CANCEL_RATE := 7.0
const BONE_NAMES := [&"spine", &"chest", &"neck", &"head"]
const PITCH_DEGREES := [10.0, 12.0, -12.0, -5.0]

var _bones := PackedInt32Array()
var _axes := PackedVector3Array()
var _elapsed := 0.0
var _amount := 0.0
var _previous_amount := 0.0
var _sprinting := false

func configure() -> void:
	var skeleton := get_skeleton()
	for bone_name in BONE_NAMES:
		var bone := skeleton.find_bone(bone_name)
		_bones.append(bone)
		_axes.append(skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse() * Vector3.RIGHT
				if bone >= 0 else Vector3.RIGHT)

func update_start(sprinting: bool, delta: float) -> void:
	_previous_amount = _amount
	if sprinting:
		if not _sprinting:
			_elapsed = 0.0
		_elapsed += delta
		_amount = smoothstep(0.0, LEAN_IN, _elapsed) * (1.0 - smoothstep(FIRST_PUSH, RECOVER, _elapsed))
	else:
		_amount = move_toward(_amount, 0.0, CANCEL_RATE * delta)
	_sprinting = sprinting
	active = _amount > 0.0 or _previous_amount > 0.0

func reset_start() -> void:
	_sprinting = false
	_elapsed = 0.0
	_amount = 0.0
	_previous_amount = 0.0
	active = false

func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var amount := lerpf(_previous_amount, _amount, Engine.get_physics_interpolation_fraction())
	# 先把胸肩送出去，头颈回正视线，脚和骨盆继续由原步态承重。
	for index in _bones.size():
		var bone := _bones[index]
		if bone < 0:
			continue
		var lean := Quaternion(_axes[index], deg_to_rad(PITCH_DEGREES[index]) * amount)
		var pose := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, (pose * lean).normalized())
