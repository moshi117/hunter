extends SceneTree

const CastLoader := preload("res://world/cast_avatar_loader.gd")
const POSES := [&"Idle", &"Walk", &"Run", &"Punch1", &"AirBurst"]
const NATIVE_MORPHS := {&"Blink": &"まばたき", &"Speak": &"あ"}
const LIGHTS := [
	{"key": Color("fff2e7"), "strength": 1.22, "fill": Color("d0ddfa"), "fill_strength": 0.38, "angle": -30.0},
	{"key": Color("ffdfbd"), "strength": 1.07, "fill": Color("d1e2ff"), "fill_strength": 0.34, "angle": 28.0},
	{"key": Color("c3d3ff"), "strength": 0.78, "fill": Color("ffc587"), "fill_strength": 0.43, "angle": -58.0},
]
const TURN_SECONDS := 8.0

var figure: Node3D
var stage: Node3D
var camera: Camera3D
var key_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var yaw_angle := 0.0
var close_shot := false
var light_index := -1
var capture_folder := ""
var asset_path := ""
var baseline := false
var verified := false
var record := false
var record_clock := 0.0
var shooting := false
var pose_index := 0
var pose_pressed := false
var expression_meshes: Array[MeshInstance3D] = []
var firefly := false
var preview_poses: Array = POSES
var preview_name := "KUSE"
var firefly_eye := 0.0

func _initialize() -> void:
	firefly = "--render-firefly-preview" in OS.get_cmdline_user_args()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--kuse-capture="):
			capture_folder = argument.trim_prefix("--kuse-capture=")
		elif argument.begins_with("--kuse-local-glb="):
			asset_path = argument.trim_prefix("--kuse-local-glb=")
		elif argument == "--kuse-baseline":
			baseline = true
		elif argument == "--kuse-verify":
			verified = true
		elif argument == "--record-turntable":
			record = true
	call_deferred("_setup")

func _setup() -> void:
	stage = Node3D.new()
	stage.name = "KuseTurntable"
	root.add_child(stage)
	current_scene = stage
	_build_lighting()
	camera = Camera3D.new()
	camera.near = 0.04
	camera.far = 24.0
	stage.add_child(camera)
	camera.make_current()
	_frame_camera()
	# SceneTree 脚本先于 Autoload 编译，等预览场景就绪后再读角色脚本。
	var figure_script := load("res://kuse_character.gd") as GDScript
	figure = figure_script.new() as Node3D
	var constants := figure_script.get_script_constant_map()
	if firefly:
		preview_name = "FIREFLY"
		preview_poses = constants["FIREFLY_CLIPS"]
		firefly_eye = constants["FIREFLY_EYE_HEIGHT"]
		if DisplayServer.get_name() != "headless":
			root.msaa_3d = Viewport.MSAA_4X
	if firefly or (not baseline and not asset_path.is_empty()):
		var default_path := String(constants["FIREFLY_MODEL"])
		var path := asset_path if not asset_path.is_empty() else ProjectSettings.globalize_path("res://" + default_path)
		var model := CastLoader.load_external_gltf_scene(path)
		if model == null or not _has_pose_contract(model):
			if model != null:
				model.free()
			figure.free()
			_fail("local model load or animation contract failed (%s)" % path)
			return
		figure.set("_model", model)
		figure.set("firefly_model_loaded", firefly)
	stage.add_child(figure)
	var model: Node = figure.get("_model")
	if not _has_pose_contract(model):
		_fail("the turntable requires a rig, hand.R, and the preview motion set")
		return
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.get_blend_shape_count() > 0:
			expression_meshes.append(mesh)
	if firefly:
		var report: Dictionary = figure.get("pmx_material_report")
		if report.get("surfaces", 0) < 20 or ("--no-pmx-outline" not in OS.get_cmdline_user_args() and report.get("outlines", 0) < 3):
			_fail("PMX material and outline setup did not attach")
			return
		if "--no-bang-veil" not in OS.get_cmdline_user_args() and report.get("eyes_under_bangs", 0) < 1:
			_fail("PMX eye veil did not attach")
			return
		for target: StringName in NATIVE_MORPHS.values():
			if not expression_meshes.any(func(mesh: MeshInstance3D) -> bool: return mesh.find_blend_shape_by_name(target) >= 0):
				_fail("missing native blend shape " + String(target))
				return
	print(preview_name + "_TURNTABLE_READY")
	if verified:
		await _check_poses()
	elif not capture_folder.is_empty():
		await _capture_angles()
	elif not record:
		_add_controls()

func _has_pose_contract(model: Node) -> bool:
	var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var rig := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var count := preview_poses.size() if firefly else 32
	if anim == null or rig == null or rig.find_bone("hand.R") < 0 or anim.get_animation_list().size() != count:
		return false
	for pose in anim.get_animation_list():
		if anim.get_animation(pose).get_track_count() == 0:
			return false
	return preview_poses.all(func(pose: StringName) -> bool: return anim.has_animation(pose))

func _build_lighting() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("384556")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c4cfdd")
	env.ambient_light_energy = 0.37
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.environment = env
	stage.add_child(world)
	key_light = DirectionalLight3D.new()
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 12.0
	stage.add_child(key_light)
	fill_light = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-22.0, 154.0, 0.0)
	stage.add_child(fill_light)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("3d4959")
	mat.roughness = 0.92
	var plane := PlaneMesh.new()
	plane.size = Vector2(25.0, 25.0)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = plane
	floor_mesh.material_override = mat
	floor_mesh.position.y = -0.006
	stage.add_child(floor_mesh)
	_set_light(0)

func _set_light(index: int) -> void:
	if index == light_index:
		return
	light_index = index
	var profile: Dictionary = LIGHTS[index]
	key_light.rotation_degrees = Vector3(-35.0, float(profile["angle"]), 0.0)
	key_light.light_color = profile["key"]
	key_light.light_energy = profile["strength"]
	fill_light.light_color = profile["fill"]
	fill_light.light_energy = profile["fill_strength"]

func _frame_camera() -> void:
	var height := 1.655 if close_shot else 0.91
	var range_m := 0.92 if close_shot else 3.57
	if firefly:
		height = firefly_eye if close_shot else 0.805
		range_m = 0.69 if close_shot else 3.25
	camera.fov = 33.0 if close_shot else 35.0
	camera.position = Vector3(sin(yaw_angle) * range_m, height + (0.025 if close_shot else 0.25),
		cos(yaw_angle) * range_m)
	camera.look_at(Vector3(0.0, height, 0.0))

func _process(delta: float) -> bool:
	if not is_instance_valid(figure) or shooting or verified:
		return false
	if record:
		record_clock += delta
		yaw_angle = clampf((record_clock - 0.35) / TURN_SECONDS, 0.0, 1.0) * TAU
		_frame_camera()
		if record_clock >= TURN_SECONDS + 0.75:
			print(preview_name + "_TURNTABLE_RECORDED")
			quit(0)
		return false
	if Input.is_key_pressed(KEY_ESCAPE):
		quit(0)
	var pressed := Input.is_key_pressed(KEY_SPACE)
	if pressed and not pose_pressed:
		pose_index = (pose_index + 1) % (preview_poses.size() if firefly else 3)
		figure.play_motion(String(preview_poses[pose_index]), 1.0, 0.14)
	pose_pressed = pressed
	var steer := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
	yaw_angle += steer * delta * 1.55
	if Input.is_key_pressed(KEY_1):
		_set_light(0)
	elif Input.is_key_pressed(KEY_2):
		_set_light(1)
	elif Input.is_key_pressed(KEY_3):
		_set_light(2)
	if Input.is_key_pressed(KEY_4):
		close_shot = false
	elif Input.is_key_pressed(KEY_5):
		close_shot = true
	_set_expression(&"Blink", float(Input.is_key_pressed(KEY_B)))
	_set_expression(&"Speak", float(Input.is_key_pressed(KEY_T)))
	_frame_camera()
	return false

func _add_controls() -> void:
	var overlay := CanvasLayer.new()
	stage.add_child(overlay)
	var label := Label.new()
	label.text = "← / → 旋转    1–3 光照    4–5 景别    空格切动作    B 眨眼    T 口型    Esc 退出"
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei"])
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_outline_color", Color("233040"))
	label.add_theme_constant_override("outline_size", 5)
	overlay.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	label.position += Vector2(18, -15)

func _check_poses() -> void:
	for clip: StringName in preview_poses:
		figure.play_motion(String(clip), 1.0, 0.0)
		await process_frame
		if figure.animations.current_animation != clip:
			_fail("unexpected turntable animation: " + String(clip))
			return
	print(preview_name + "_TURNTABLE_OK")
	quit(0)

func _set_expression(expression: StringName, weight: float) -> void:
	var target: StringName = NATIVE_MORPHS.get(expression, expression) if firefly else expression
	for mesh in expression_meshes:
		var index := mesh.find_blend_shape_by_name(target)
		if index >= 0:
			mesh.set_blend_shape_value(index, weight)

func _capture_angles() -> void:
	shooting = true
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(capture_folder):
		_fail("camera capture needs a window and an existing output folder")
		return
	for i in range(26):
		await RenderingServer.frame_post_draw
	for index in range(8):
		await _shot("full-%03d" % (index * 45), float(index) * PI * 0.25, false)
	for angle: int in [0, 45, 90, 180, 270]:
		await _shot("head-%03d" % angle, deg_to_rad(angle), true)
	_set_light(1)
	await _shot("head-interior", PI * 0.25, true)
	_set_light(2)
	await _shot("head-night", PI * 0.25, true)
	_set_light(0)
	_set_expression(&"Blink", 1.0)
	await _shot("blink", PI * 0.14, true)
	_set_expression(&"Blink", 0.0)
	_set_expression(&"Speak", 0.83)
	await _shot("speak", PI * 0.14, true)
	_set_expression(&"Speak", 0.0)
	figure.play_motion("Run", 1.0, 0.0)
	figure.animations.advance(0.25)
	figure.animations.pause()
	await _shot("run", PI * 0.35, false)
	print(preview_name + "_TURNTABLE_OK")
	quit(0)

func _shot(name: String, angle: float, close: bool) -> void:
	yaw_angle = angle
	close_shot = close
	_frame_camera()
	for i in range(5):
		await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(capture_folder.path_join(name + ".png")) != OK:
		_fail("failed screenshot: " + name)

func _fail(message: String) -> void:
	printerr(preview_name + "_TURNTABLE_FAILED: " + message)
	quit(1)
