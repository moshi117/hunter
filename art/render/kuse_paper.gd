extends Sprite3D

const FIGURE_HEIGHT := 1.82
const FRONT := 0
const PROFILE := 1
const BACK := 2
const FACING_CUTOFF := 0.67

var _sole_offset := 0.0
var _lift := 0.0
var _stride_phase := 0.0
@onready var _figure: Node3D = get_parent()

func configure(atlas: Texture2D, art_height: float, sole_row: float) -> void:
	texture = atlas
	hframes = 3
	pixel_size = FIGURE_HEIGHT / art_height
	_sole_offset = (sole_row - atlas.get_height() * 0.5) * pixel_size
	position.y = _sole_offset
	billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	shaded = false
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	alpha_scissor_threshold = 0.38
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

func _process(delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	var from_figure := eye.global_position - global_position
	from_figure.y = 0.0
	var forward := _figure.global_basis.z
	var facing := from_figure.normalized().dot(forward)
	frame = FRONT if facing > FACING_CUTOFF else (BACK if facing < -FACING_CUTOFF else PROFILE)
	flip_h = frame == PROFILE and forward.dot(eye.global_basis.x) < 0.0

	var motion: String = _figure.current
	var bounce := 0.0
	if motion == "Walk" or motion == "Run":
		var cycle := 3.6 if motion == "Walk" else 4.0
		_stride_phase = fposmod(_stride_phase + delta * TAU * cycle, TAU)
		bounce = (0.015 if motion == "Walk" else 0.027) * (1.0 - cos(_stride_phase)) * 0.5
	_lift = lerpf(_lift, bounce, 1.0 - exp(-delta * 24.0))
	position.y = _sole_offset + _lift

	var tint := Color.WHITE
	match GameSession.open_world_time_slot:
		"evening":
			tint = Color("f9e4db")
		"night":
			tint = Color("afbddc")
	modulate = modulate.lerp(tint, 1.0 - exp(-delta * 7.0))
