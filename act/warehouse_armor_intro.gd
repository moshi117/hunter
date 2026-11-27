extends Node3D
## 7 号仓库着装演出。先标定冲击点，随后由真实装甲自画外俯冲入场。

const UI = preload("res://interface.gd")
const LandingMarker = preload("res://act/warehouse_armor_marker.gdshader")
const Fire = preload("res://act/warehouse_armor_fire.gdshader")
const Scorch = preload("res://act/warehouse_armor_scorch.gdshader")
const OneFootLanding = preload("res://act/warehouse_armor_landing.gd")
const Armor = preload("res://act/warehouse_armor.gd")

const DURATION := 2.76
const DESCENT := 0.55
const IMPACT := 1.18
const RECOVER := 1.71
const HANDOFF := 2.02
const DROP_HEIGHT := 7.2
const EMBER_COUNT := 34
const FIRE_COUNT := 12
const HEAT_COLOR := Color("ff4a28")
const FIRELIGHT := Color("ff7d43")

signal completed

var elapsed := 0.0
var active := false
var _fighter: CharacterBody3D
var _chase: Camera3D
var _view: Camera3D
var _hud: Control
var _sfx: Node3D
var _fx: Node3D
var _lamp: OmniLight3D
var _shell: Node3D
var _skip_hint: Control
var _marker: MeshInstance3D
var _marker_material: ShaderMaterial
var _scorch: MeshInstance3D
var _scorch_material: ShaderMaterial
var _landing := OneFootLanding.new()
var _anim: AnimationPlayer
var _animation_callback := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
var _center := Vector3.ZERO
var _uses_foot_lock := false
var _ember_material: StandardMaterial3D
var _embers: Array[MeshInstance3D] = []
var _flames: Array[MeshInstance3D] = []
var _flame_materials: Array[ShaderMaterial] = []
var _phase := 0
var _origin := Vector3.ZERO

func start(fighter: CharacterBody3D, camera: Camera3D, hud: Control, sound: Node3D, fx: Node3D) -> void:
	_fighter = fighter
	_chase = camera
	_hud = hud
	_sfx = sound
	_fx = fx
	_shell = fighter.figure
	_origin = fighter.global_position
	_center = _origin
	_anim = _shell.animations
	_uses_foot_lock = _landing.configure(Armor.find_staff_skeleton(_shell), _origin - Vector3.UP * 0.045, fighter.aim)
	if _uses_foot_lock:
		_center = _landing.left_foot_point()
		_animation_callback = _anim.callback_mode_process
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_fighter.controls_enabled = false
	_shell.hide()
	_hud.hide()
	active = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_construct_scene()
	_draw_frame()
	_sfx.play_effect("air", _origin)

func _construct_scene() -> void:
	_view = Camera3D.new()
	_view.near = 0.09
	_view.far = _chase.far
	add_child(_view)
	_view.make_current()
	_lamp = OmniLight3D.new()
	_lamp.omni_range = 6.8
	_lamp.light_color = FIRELIGHT
	_lamp.light_energy = 0.0
	add_child(_lamp)
	_lamp.global_position = _origin + Vector3.UP * 0.66
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 3.72
	_marker_material = ShaderMaterial.new()
	_marker_material.shader = LandingMarker
	_marker = _visual(plane, _marker_material)
	_marker.global_position = _center + Vector3.UP * 0.019
	_marker.rotation.y = PI * 0.5
	var lava_plane := PlaneMesh.new()
	lava_plane.size = Vector2.ONE * 10.1
	_scorch_material = ShaderMaterial.new()
	_scorch_material.shader = Scorch
	_scorch = _visual(lava_plane, _scorch_material)
	_scorch.global_position = _center + Vector3.UP * 0.017

	var sprite := QuadMesh.new()
	sprite.size = Vector2.ONE
	# 火焰层在受击点外沿朝外扩散，前两片作为俯冲时的拖尾。
	for index in FIRE_COUNT:
		var shade := ShaderMaterial.new()
		shade.shader = Fire
		shade.set_shader_parameter("seed", float(index) * 0.71)
		_flame_materials.append(shade)
		_flames.append(_visual(sprite, shade))

	_ember_material = StandardMaterial3D.new()
	_ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ember_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var shard := CylinderMesh.new()
	shard.height = 1.0
	shard.top_radius = 0.010
	shard.bottom_radius = 0.002
	shard.radial_segments = 5
	shard.rings = 0
	for _i in EMBER_COUNT:
		_embers.append(_visual(shard, _ember_material))

	_skip_hint = UI.create_layer(self)
	var label := UI.label(_skip_hint, "%s  跳过" % GameSession.input.get_action_hint("interact", "", true),
			Rect2(1008, 655, 212, 31), 17, Color("f5e7e2"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _visual(mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = material
	add_child(instance)
	return instance

func _process(delta: float) -> void:
	if not active:
		return
	elapsed = minf(elapsed + delta, DURATION)
	_advance_beats()
	_draw_frame()
	if elapsed >= DURATION:
		finish()

func _advance_beats() -> void:
	if _phase == 0 and elapsed >= DESCENT:
		_phase = 1
		_shell.show()
		_shell.play_motion("DiveElbow", 0.75, 0.0)
		_sfx.play_effect("air", _origin + Vector3.UP * 3.5)
	if _phase == 1 and elapsed >= IMPACT:
		_phase = 2
		_shell.play_motion("DiveElbowLand", 0.80, 0.0 if _uses_foot_lock else 0.02)
		_fx.pressure_ring(_center + Vector3.UP * 0.05, 5.4, Color(1.0, 0.17, 0.05, 0.75))
		_sfx.play_effect("heavy", _center)
		_sfx.play_effect("shield_break", _center)
	if _phase == 2 and elapsed >= RECOVER:
		_phase = 3
		_shell.play_motion("Idle", 1.0, 0.0 if _uses_foot_lock else 0.18)

func _draw_frame() -> void:
	var fall := clampf((elapsed - DESCENT) / (IMPACT - DESCENT), 0.0, 1.0)
	var aftershock := maxf(elapsed - IMPACT, 0.0)
	var hit := (1.0 - smoothstep(0.0, 0.39, aftershock)) if _phase >= 2 else 0.0
	var altitude := DROP_HEIGHT * (1.0 - fall * fall) if _phase == 1 else 0.0
	# 落地后先压髋吸收冲击，随后重心回到双脚之间。
	var weighted := smoothstep(0.0, 0.11, aftershock) * (1.0 - smoothstep(0.16, 0.61, aftershock))
	_shell.position = Vector3(0.0, altitude - 0.27 * weighted - hit * 0.035, 0.0)
	_shell.position += (_center - _origin).slide(Vector3.UP) * weighted * 0.29
	_shell.rotation.x = weighted * 0.22
	if _uses_foot_lock and _phase >= 1:
		_sample_landing_pose(fall, aftershock)

	var charge := clampf(elapsed / DESCENT, 0.0, 1.0)
	_marker_material.set_shader_parameter("charge", charge)
	_marker_material.set_shader_parameter("impact", clampf(aftershock / 0.19, 0.0, 1.0))
	_marker_material.set_shader_parameter("fade", 1.0 - smoothstep(0.01, 0.30, aftershock))
	_marker.visible = elapsed < IMPACT + 0.17
	_scorch.visible = _phase >= 2 and aftershock < 1.26
	_scorch_material.set_shader_parameter("age", clampf(aftershock / 1.26, 0.0, 1.0))
	_lamp.light_energy = charge * (1.0 - smoothstep(0.0, 0.33, aftershock)) + hit * 8.1

	var sweep := smoothstep(0.0, RECOVER, elapsed)
	var handoff := smoothstep(HANDOFF, DURATION, elapsed)
	var angle := lerpf(-0.70, 0.47, sweep)
	var radius := lerpf(5.4, 3.64, sweep) + hit * 0.48
	var focus := _origin + Vector3.UP * lerpf(0.35, 1.15, smoothstep(DESCENT, IMPACT + 0.47, elapsed))
	var follow_drop := smoothstep(0.30, 0.75, fall) * (1.0 - smoothstep(0.82, 1.0, fall))
	focus.y += follow_drop * 1.40
	var eye_height := lerpf(3.65, 1.40, sweep) + follow_drop * 0.30
	var eye := _origin + Vector3(cos(angle) * radius, eye_height, sin(angle) * radius)
	var camera_kick := Vector3(0.0, sin(aftershock * 68.0), cos(aftershock * 59.0)) * hit * 0.15
	_view.global_position = (eye + camera_kick).lerp(_chase.global_position, handoff)
	_view.look_at(focus.lerp(_chase.look_point, handoff))
	_view.fov = lerpf(43.0 + 10.0 * hit, _chase.fov, handoff)

	_draw_fire(altitude, aftershock)
	_draw_embers(aftershock)

func _sample_landing_pose(fall: float, aftershock: float) -> void:
	var clip_time: float
	if _phase == 1:
		clip_time = lerpf(0.035, 0.24, fall)
	elif _phase == 2:
		clip_time = lerpf(0.03, 0.22, smoothstep(0.04, 0.65, aftershock))
	else:
		clip_time = elapsed - RECOVER
	_anim.seek(minf(clip_time, _anim.current_animation_length), true)
	_anim.advance(0.0)
	_landing.apply_pose(_shell.position.y if _phase == 1 else 0.0, fall, aftershock)

func _draw_fire(altitude: float, aftershock: float) -> void:
	var flame_power := 1.0 - smoothstep(0.10, 0.63, aftershock)
	var wave := clampf(aftershock / 0.43, 0.0, 1.0)
	for index in FIRE_COUNT:
		var flame := _flames[index]
		var falling := _phase == 1 and index < 2
		var erupting := _phase >= 2 and flame_power > 0.015
		flame.visible = falling or erupting
		if not flame.visible:
			continue
		var scatter := fmod(float(index) * 0.37, 1.0)
		var spin := float(index) / float(FIRE_COUNT) * TAU
		var outward := Vector3(cos(spin), 0.0, sin(spin))
		var fire_at := Vector3.ZERO
		var height := 2.3
		var width := 0.86
		if falling:
			fire_at = _origin + Vector3.UP * (altitude + 2.04) + Vector3.BACK * (float(index) - 0.5) * 0.46
			height = 3.1
		else:
			height = (1.1 + scatter * 1.5) * (0.28 + 0.72 * sin(wave * PI * 0.72)) * (1.0 - 0.55 * wave)
			width = lerpf(0.94, 1.68, wave)
			var expansion := lerpf(0.42 + scatter * 0.48, 3.2 + scatter, wave)
			fire_at = _center + outward * expansion + Vector3.UP * height * 0.51
		flame.global_position = fire_at
		flame.look_at(Vector3(_view.global_position.x, fire_at.y, _view.global_position.z))
		flame.scale = Vector3(width, height, 1.0)
		_flame_materials[index].set_shader_parameter("intensity", 0.93 if falling else flame_power * 0.91)
		_flame_materials[index].set_shader_parameter("clock_s", elapsed)

func _draw_embers(aftershock: float) -> void:
	var fired := _phase >= 2
	var flight := clampf(aftershock / 0.76, 0.0, 1.0)
	var color := HEAT_COLOR.lerp(Color("ffe2ac"), 0.58)
	color.a = (1.0 - smoothstep(0.18, 0.76, aftershock)) * 0.96 if fired else 0.0
	_ember_material.albedo_color = color
	for index in EMBER_COUNT:
		var spark := _embers[index]
		spark.visible = color.a > 0.012
		if not spark.visible:
			continue
		var turn := float(index) * 2.399963
		var direction := Vector3(cos(turn), 0.0, sin(turn))
		var scatter := fmod(float(index) * 0.37, 1.0)
		var lift := (0.60 + scatter * 2.10) * sin(flight * PI)
		var spread := lerpf(0.35, 3.15 + 2.10 * scatter, flight)
		spark.global_position = _center + direction * spread + Vector3.UP * (0.05 + lift)
		spark.quaternion = Quaternion(Vector3.UP, (direction + Vector3.UP * (0.9 - flight)).normalized())
		spark.scale.y = lerpf(0.52 + scatter * 0.22, 0.12, flight)

func finish() -> void:
	if not active:
		return
	active = false
	_shell.position = Vector3.ZERO
	_shell.rotation.x = 0.0
	if _uses_foot_lock:
		_anim.callback_mode_process = _animation_callback
	_shell.show()
	_shell.play_motion("Idle", 1.0, 0.12)
	_chase.make_current()
	_hud.show()
	_fighter.controls_enabled = true
	hide()
	completed.emit()
	queue_free()
