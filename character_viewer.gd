extends Node3D

const Protagonist := preload("res://protagonist_profile.gd")

const Character = preload("res://kuse_character.gd")
const RefinedCast = preload("res://refined_cast.gd")
const CastAvatarLoader = preload("res://world/cast_avatar_loader.gd")
const Bonds = preload("res://world/bond_manager.gd")
const VRM_SPECS_PATH := "res://docs/VRM_CHARACTER_SPECS.json"
const DISTRICT = "res://district.tscn"
const MOTIONS := ["Idle", "Walk", "Run"]
const TITLES := [Protagonist.FIREFLY_NAME, Protagonist.SAM_NAME, "白峰栞", "黑崎"]
const COSTUMES := ["日常造型", "战术装甲", "校园制服", "护卫队长战术护甲"]
const STATURES := [1.61, 2.20, 1.61, 1.88]
const PLAYER_VARIANTS := 2
const MoveBook = preload("res://act/moves.gd")
const CLIP_LABELS := {
	"Idle": "待机", "Walk": "行走", "Run": "奔跑",
	"Punch1": "徒手一段", "Punch2": "徒手二段", "Punch3": "徒手三段",
	"Staff1": "训练棍一段", "Staff2": "训练棍二段", "Staff3": "训练棍三段",
	"JumpRise": "起跳", "JumpFall": "下落", "Land": "落地缓冲",
	"DodgeForward": "前闪", "DodgeBack": "后闪", "DodgeLeft": "左闪", "DodgeRight": "右闪",
	"Stagger": "受击", "DiveElbowLand": "肘击落地", "StaffPlungeLand": "砸棍落地",
	"Talk": "交谈", "ExperimentInspect": "观察实验", "ReactSurprise": "惊讶",
	"Windup": "蓄力", "Strike": "挥击", "GuardHold": "警戒", "LaunchAir": "浮空", "Knockdown": "倒地",
}
const INK := Color("e4ece5")
var hero: Node3D
var camera: Camera3D
var font: SystemFont
var ui: Control
var status: Label
var action_picker: OptionButton
var model_title: Label
var model_subtitle: Label
var model_picker: OptionButton
var model_index := 0
var staff: MeshInstance3D
var pose := 0
var angle := -0.23
var distance := 2.45
var framing := 0.95
var cast_titles: Array[String] = []
var cast_costumes: Array[String] = []
var cast_statures: Array[float] = []
var cast_vrm_ids: Array[String] = []

func _build_model_catalog() -> void:
	cast_titles.assign(TITLES)
	cast_costumes.assign(COSTUMES)
	cast_statures.assign(STATURES)
	cast_vrm_ids = ["", "", "", ""]

	var vrm_specs := {}
	if FileAccess.file_exists(VRM_SPECS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VRM_SPECS_PATH))
		if parsed is Dictionary:
			vrm_specs = parsed.get("characters", {})
	for cid in CastAvatarLoader.list_available_cast_ids():
		var spec: Dictionary = vrm_specs.get(cid, {})
		var bp: Dictionary = Bonds.person(cid) if spec.is_empty() else {}
		var display_name := str(spec.get("name", bp.get("name", cid)))
		var faction := str(bp.get("faction", ""))
		var subtitle := ("%s · VRM 角色模组" % faction) if not faction.is_empty() else "VRM / VRoid 角色模组"
		cast_titles.append(display_name)
		cast_costumes.append(subtitle)
		cast_statures.append(float(spec.get("height_m", 1.61)))
		cast_vrm_ids.append(cid)

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_model_catalog()
	_spawn_model(0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("2b444c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bfd6e1")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	light(Vector3(-27, -26, 0), Color("fff5eb"), 1.72)
	light(Vector3(-17, 146, 0), Color("86bcdf"), 0.92)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(camera)
	set_framing(false)
	make_interface()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model-capture="):
			capture_samples(arg.trim_prefix("--model-capture="))

func light(tilt: Vector3, hue: Color, energy: float) -> void:
	var source := DirectionalLight3D.new()
	source.rotation_degrees = tilt
	source.light_color = hue
	source.light_energy = energy
	add_child(source)

func set_framing(close: bool) -> void:
	var h := cast_statures[model_index] if model_index < cast_statures.size() else 1.61
	framing = h * (0.885 if close else 0.51)
	distance = 0.52 if close else maxf(2.22, h + 0.62)
	place_camera()

func place_camera() -> void:
	hero.position.x = lerpf(0.115, 0.37, clampf((distance - 0.52) / 1.7, 0.0, 1.0))
	camera.size = distance
	var offset := 0.25 if distance > 1.2 else 0.058
	camera.position = Vector3(offset, framing + 0.07, 4.4)
	camera.look_at(Vector3(offset, framing, 0))

func make_interface() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption("H U N T E R", Rect2(49, 56, 275, 32), 20, Color("a9cbbd"))
	model_title = caption(cast_titles[model_index], Rect2(48, 106, 318, 61), 44)
	model_subtitle = caption(cast_costumes[model_index], Rect2(51, 190, 318, 32), 17, Color("c0d2c8"))
	model_picker = OptionButton.new()
	model_picker.position = Vector2(50, 237)
	model_picker.size = Vector2(285, 42)
	model_picker.add_theme_font_override("font", font)
	model_picker.get_popup().add_theme_font_override("font", font)
	for index in cast_costumes.size():
		model_picker.add_item(cast_titles[index] + " · " + cast_costumes[index])
	model_picker.item_selected.connect(choose_model)
	ui.add_child(model_picker)
	status = caption("本机外观未安装" if _appearance_missing() else "待机", Rect2(51, 299, 299, 27), 15, Color("b2c8bf"))
	bind_button("1  待机", Rect2(50, 337, 82, 37), select_pose.bind(0))
	bind_button("2  行走", Rect2(140, 337, 82, 37), select_pose.bind(1))
	var run := bind_button("3  奔跑", Rect2(230, 337, 82, 37), select_pose.bind(2))
	model_picker.item_selected.connect(func(_index: int) -> void: run.disabled = _appearance_missing() or not hero.animations.has_animation("Run"))
	run.disabled = _appearance_missing()
	make_action_picker()
	bind_button("重播", Rect2(260, 391, 79, 38), replay)
	bind_button("F  全身 / 近景", Rect2(50, 449, 133, 38), toggle_framing)
	bind_button("返回", Rect2(196, 449, 143, 38), leave)
	caption("拖动右键旋转　滚轮缩放", Rect2(51, 640, 310, 27), 14, Color("b8cdc6"))

func caption(title: String, area: Rect2, size: int, color: Color = INK) -> Label:
	var label := Label.new()
	label.position = area.position
	label.size = area.size
	label.text = title
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(label)
	return label

func bind_button(title: String, area: Rect2, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.position = area.position
	button.size = area.size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 15)
	var shape := StyleBoxFlat.new()
	shape.bg_color = Color("264047")
	shape.border_color = Color("78928c")
	shape.set_border_width_all(1)
	shape.set_corner_radius_all(8)
	button.add_theme_stylebox_override("normal", shape)
	var hover := shape.duplicate() as StyleBoxFlat
	hover.bg_color = Color("567d7d")
	button.add_theme_stylebox_override("hover", hover)
	button.pressed.connect(callback)
	ui.add_child(button)
	return button

func _spawn_model(index: int) -> void:
	if is_instance_valid(hero):
		hero.hide()
		hero.queue_free()
	staff = null
	model_index = index
	if index < PLAYER_VARIANTS:
		hero = Character.new()
		hero.use_warehouse_armor = index == 1
		add_child(hero)
		if not hero.appearance_missing and index == 0:
			staff = hero.attach_staff()
	elif index < PLAYER_VARIANTS + 2:
		hero = RefinedCast.new()
		hero.captain = index == PLAYER_VARIANTS + 1
		add_child(hero)
	else:
		hero = CastAvatarLoader.instantiate_avatar(cast_vrm_ids[index], &"Idle")
		add_child(hero)
	hero.position.x = 0.37
	hero.rotation.y = angle

func choose_model(index: int) -> void:
	var close := distance <= 1.2
	_spawn_model(index)
	set_framing(close)
	model_title.text = cast_titles[index]
	model_subtitle.text = cast_costumes[index]
	model_picker.select(index)
	_fill_actions()
	replay()

func select_pose(index: int) -> void:
	pose = index
	var clip: String = MOTIONS[index]
	if _appearance_missing() or hero.animations == null or not hero.animations.has_animation(clip):
		return
	for i in range(action_picker.item_count):
		if action_picker.get_item_metadata(i) == clip:
			action_picker.select(i)
			break
	replay()

func make_action_picker() -> void:
	action_picker = OptionButton.new()
	action_picker.position = Vector2(50, 391)
	action_picker.size = Vector2(199, 38)
	action_picker.add_theme_font_override("font", font)
	action_picker.add_theme_font_size_override("font_size", 15)
	action_picker.get_popup().add_theme_font_override("font", font)
	action_picker.get_popup().max_size.y = 450
	action_picker.item_selected.connect(func(_index: int) -> void: replay())
	ui.add_child(action_picker)
	_fill_actions()

func _appearance_missing() -> bool:
	return model_index < PLAYER_VARIANTS and hero.appearance_missing

func _fill_actions() -> void:
	action_picker.clear()
	var labels := CLIP_LABELS.duplicate()
	for group in MoveBook.SPECIAL:
		for entry in group.values():
			labels[entry["clip"]] = entry["label"]
	if hero.animations != null and not _appearance_missing():
		for id in labels:
			if hero.animations.has_animation(id):
				var slot := action_picker.item_count
				action_picker.add_item(labels[id])
				action_picker.set_item_metadata(slot, id)
	if action_picker.item_count == 0:
		action_picker.add_item("本机外观未安装" if _appearance_missing() else "默认呼吸待机")
		action_picker.set_item_metadata(0, "")
	action_picker.select(0)

func replay() -> void:
	var index := action_picker.selected
	var clip: String = str(action_picker.get_item_metadata(index))
	if is_instance_valid(staff):
		staff.visible = clip.contains("Staff") or clip == "LowSweep"
	if not clip.is_empty() and hero.animations != null:
		hero.play_motion(clip, 1.0, 0.09)
		hero.animations.play(clip)
		hero.animations.seek(0.0, true)
	status.text = action_picker.get_item_text(index)

func toggle_framing() -> void:
	set_framing(distance > 1.2)

func leave() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var target: String = GameSession.viewer_return_scene if not GameSession.viewer_return_scene.is_empty() else GameSession.SHELL
	get_tree().change_scene_to_file(target)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: select_pose(0)
			KEY_2: select_pose(1)
			KEY_3: select_pose(2)
			KEY_F: toggle_framing()
			KEY_ESCAPE: leave()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			distance = clampf(distance * (0.85 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.18), 0.40, 3.0)
			var h := cast_statures[model_index] if model_index < cast_statures.size() else 1.61
			framing = h * lerpf(0.885, 0.51, clampf((distance - 0.52) / 1.7, 0.0, 1.0))
			place_camera()
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		angle += event.relative.x * 0.012
		hero.rotation.y = angle

func capture_frame(directory: String, key: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(directory.path_join(key + ".png"))

func capture_samples(directory: String) -> void:
	if "--sample-shiori" in OS.get_cmdline_user_args():
		choose_model(PLAYER_VARIANTS)
		set_framing(false)
		await get_tree().create_timer(0.6).timeout
		await capture_frame(directory, "Shiori-Full")
		set_framing(true)
		hero.rotation.y = -0.32
		await capture_frame(directory, "Shiori-Face")
		set_framing(false)
		hero.rotation.y = PI
		await capture_frame(directory, "Shiori-Back")
		hero.rotation.y = 0.66
		hero.play_motion("Walk", 1.0, 0.0)
		await get_tree().create_timer(0.32).timeout
		await capture_frame(directory, "Shiori-Walk")
		if hero.animations.has_animation("Run"):
			hero.play_motion("Run", 1.0, 0.0)
			await get_tree().create_timer(0.14).timeout
			await capture_frame(directory, "Shiori-Run")
		print("SHIORI_SAMPLE_OK")
		get_tree().quit()
		return
	await get_tree().create_timer(1.7).timeout
	await capture_frame(directory, "Firefly-Full")
	set_framing(true)
	hero.rotation.y = -0.29
	hero.position.x = 0.115
	await capture_frame(directory, "Firefly-Face")
	hero.rotation.y = 1.38
	await capture_frame(directory, "Firefly-Profile")
	set_framing(false)
	hero.position.x = 0.37
	hero.rotation.y = -0.85
	select_pose(2)
	await get_tree().create_timer(0.31).timeout
	await capture_frame(directory, "Firefly-Run")
	print("MODEL_PREVIEW_OK: " + str(hero.animations.get_animation_list()))
	get_tree().quit()
