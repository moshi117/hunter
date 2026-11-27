extends Control

const ART = preload("res://art_library.gd")
const PORTRAIT_SIZE := Vector2(390, 515)
const PORTRAIT_POSITIONS := [Vector2(42, 140), Vector2(848, 140)]
const SPEAKING := Color.WHITE
const LISTENING := Color(0.60, 0.66, 0.74, 1.0)
const BLEND_TIME := 0.19

var portraits: Array[TextureRect] = []
var outgoing: Array[TextureRect] = []
var carriers: Array[Control] = []
var rests: Array[Vector2] = []
var focus_tweens: Array[Tween] = [null, null]
var blend_tweens: Array[Tween] = [null, null]
var motion_tweens: Array[Tween] = [null, null]
var side_speakers := ["", ""]
var breath_clock := 0.0

func setup(parent: Control, backdrop: Texture2D, areas: Array[Rect2] = [], wash: bool = true) -> void:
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
	if wash:
		var tint := ColorRect.new()
		tint.color = Color("14233120") if backdrop == null else Color("09131c58")
		tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tint)
		tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	for side in 2:
		var area := areas[side] if areas.size() == 2 else Rect2(PORTRAIT_POSITIONS[side], PORTRAIT_SIZE)
		var carrier := Control.new()
		carrier.mouse_filter = Control.MOUSE_FILTER_IGNORE
		carrier.position = area.position
		carrier.size = area.size
		carrier.modulate.a = 0.0
		add_child(carrier)
		carriers.append(carrier)
		rests.append(area.position)
		outgoing.append(_add_sprite(carrier))
		portraits.append(_add_sprite(carrier))

func _add_sprite(carrier: Control) -> TextureRect:
	var sprite := TextureRect.new()
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	carrier.add_child(sprite)
	sprite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sprite.pivot_offset = Vector2(carrier.size.x * 0.5, carrier.size.y)
	sprite.modulate.a = 0.0
	return sprite

func _process(delta: float) -> void:
	breath_clock += delta
	for side in carriers.size():
		if carriers[side].modulate.a < 0.01:
			continue
		var lift := sin(breath_clock * 1.72 + float(side) * 1.6) * 0.65
		var breath := Vector2(1.0, 1.0 + lift * 0.0019)
		portraits[side].scale = breath
		outgoing[side].scale = breath

func show_speaker(speaker: String, texture: Texture2D, emotion: String = "neutral", character_id: String = "", side_override: int = -1) -> void:
	var side := side_override if side_override in [0, 1] else (0 if ART.is_left_speaker(speaker, character_id) else 1)
	var identity := character_id if not character_id.is_empty() else speaker
	var entering: bool = side_speakers[side] != identity
	if texture == null:
		_focus(side, 0.0, SPEAKING)
	else:
		present(side, texture, 1.0, entering, emotion)
	side_speakers[side] = identity
	_focus(1 - side, 0.68, LISTENING)

func present(side: int, texture: Texture2D, alpha: float, entering: bool = false, emotion: String = "neutral") -> void:
	if texture == null:
		_focus(side, 0.0, SPEAKING)
		return
	var changed := portraits[side].texture != texture
	if changed:
		_swap_texture(side, texture)
	if changed or entering:
		_nudge(side, emotion, entering)
	_focus(side, alpha, SPEAKING if alpha >= 0.99 else LISTENING)

func _swap_texture(side: int, texture: Texture2D) -> void:
	_stop(blend_tweens[side])
	var front := portraits[side]
	var back := outgoing[side]
	if front.texture == null:
		front.texture = texture
		front.modulate.a = 1.0
		return
	# For rapidly skipped lines, keep the most visible layer as the outgoing image.
	if front.modulate.a >= back.modulate.a:
		back.texture = front.texture
	back.modulate.a = 1.0
	front.texture = texture
	front.modulate.a = 0.0
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(front, "modulate:a", 1.0, BLEND_TIME)
	fade.parallel().tween_property(back, "modulate:a", 0.0, BLEND_TIME)
	fade.tween_callback(_clear_layer.bind(back))
	blend_tweens[side] = fade

func _clear_layer(layer: TextureRect) -> void:
	layer.texture = null

func _focus(side: int, alpha: float, temperature: Color) -> void:
	if portraits[side].texture == null:
		return
	_stop(focus_tweens[side])
	temperature.a = alpha
	var focus := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	focus.tween_property(carriers[side], "modulate", temperature, 0.23)
	focus_tweens[side] = focus

func _nudge(side: int, emotion: String, entering: bool) -> void:
	_stop(motion_tweens[side])
	var carrier := carriers[side]
	if entering and carrier.modulate.a < 0.07:
		carrier.position = rests[side] + Vector2(-18.0 if side == 0 else 18.0, 3.0)
		var enter_tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		enter_tween.tween_property(carrier, "position", rests[side], 0.29)
		motion_tweens[side] = enter_tween
		return
	var base := rests[side]
	var movement := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	match emotion:
		"angry":
			carrier.position = base + Vector2(-5.0, 0.0)
			movement.tween_property(carrier, "position", base + Vector2(5.0, 0.0), 0.05)
			movement.tween_property(carrier, "position", base + Vector2(-3.0, 0.0), 0.05)
			movement.tween_property(carrier, "position", base, 0.08)
		"laugh":
			carrier.position = base
			movement.tween_property(carrier, "position", base + Vector2(0.0, -5.0), 0.08)
			movement.tween_property(carrier, "position", base, 0.08)
			movement.tween_property(carrier, "position", base + Vector2(0.0, -2.5), 0.07)
			movement.tween_property(carrier, "position", base, 0.08)
		"smug":
			carrier.position = base + Vector2(0.0, -3.5)
			movement.tween_property(carrier, "position", base, 0.24)
		"sweat":
			carrier.position = base + Vector2(0.0, 4.0)
			movement.tween_property(carrier, "position", base, 0.30)
		"surprise":
			carrier.position = base + Vector2(0.0, -4.5)
			movement.tween_property(carrier, "position", base, 0.26)
		"shy", "think", "serious":
			carrier.position = base + Vector2(0.0, 1.8)
			movement.tween_property(carrier, "position", base, 0.26)
		"smile":
			carrier.position = base + Vector2(0.0, -1.8)
			movement.tween_property(carrier, "position", base, 0.26)
		_:
			carrier.position = base
			movement.tween_property(carrier, "position", base, 0.16)
	motion_tweens[side] = movement

func _stop(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()

