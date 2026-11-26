extends RefCounted

const MAX_BLUR := 0.13

static func attach(camera: Camera3D, transition: float) -> CameraAttributesPractical:
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_amount = 0.0
	lens.dof_blur_far_transition = transition
	camera.attributes = lens
	return lens

static func update(lens: CameraAttributesPractical, camera: Camera3D, focus: Vector3, weight: float, focus_margin: float) -> void:
	if weight <= 0.01:
		if lens.dof_blur_far_enabled:
			lens.dof_blur_far_enabled = false
			lens.dof_blur_amount = 0.0
		return
	var far_start := maxf(camera.near, -camera.to_local(focus).z + focus_margin)
	var amount := MAX_BLUR * smoothstep(0.01, 1.0, weight)
	if absf(lens.dof_blur_far_distance - far_start) > 0.02:
		lens.dof_blur_far_distance = far_start
	if absf(lens.dof_blur_amount - amount) > 0.0004:
		lens.dof_blur_amount = amount
	if not lens.dof_blur_far_enabled:
		lens.dof_blur_far_enabled = true
