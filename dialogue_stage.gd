extends Control

const ART = preload("res://art_library.gd")
const PORTRAIT_SIZE := Vector2(390, 515)
const PORTRAIT_POSITIONS := [Vector2(42, 140), Vector2(848, 140)]

var portraits: Array[TextureRect] = []
var motions: Array[Tween] = [null, null]
var side_targets := [0.0, 0.0]
var side_speakers := ["", ""]

func setup(parent: Control, backdrop: Texture2D) -> void:
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if backdrop != null:
		var background := TextureRect.new()
		background.texture = backdrop
		background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(background)
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tint := ColorRect.new()
	tint.color = Color("14233120") if backdrop == null else Color("09131c58")
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	for home: Vector2 in PORTRAIT_POSITIONS:
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.position = home
		portrait.size = PORTRAIT_SIZE
		portrait.modulate.a = 0.0
		add_child(portrait)
		portraits.append(portrait)

func show_speaker(speaker: String, texture: Texture2D) -> void:
	var side := 0 if ART.is_left_speaker(speaker) else 1
	if texture == null:
		# An unillustrated speaker must not inherit the previous speaker's portrait.
		_animate_side(side, 0.0)
	else:
		present(side, texture, 1.0, side_speakers[side] != speaker)
		side_speakers[side] = speaker
	_animate_side(1 - side, 0.62)

func present(side: int, texture: Texture2D, alpha: float, entering: bool = false) -> void:
	if texture == null:
		return
	var portrait := portraits[side]
	if portrait.texture == null or entering:
		portrait.position = PORTRAIT_POSITIONS[side] + Vector2(-44.0 if side == 0 else 44.0, 7.0)
		portrait.modulate.a = 0.0
		side_targets[side] = 0.0
	portrait.texture = texture
	_animate_side(side, alpha)

func _animate_side(side: int, alpha: float) -> void:
	var portrait := portraits[side]
	if portrait.texture == null or is_equal_approx(side_targets[side], alpha):
		return
	side_targets[side] = alpha
	if motions[side] != null and motions[side].is_valid():
		motions[side].kill()
	var motion := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_property(portrait, "position", PORTRAIT_POSITIONS[side], 0.30)
	motion.tween_property(portrait, "modulate:a", alpha, 0.24)
	motions[side] = motion
