extends Node3D

const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")
const LOCAL_SHIORI := "local_appearance/shiori/shiramine_shiori.glb"

const CAST_DIR := "res://art/characters/cast/"
const DEFAULT_IDLE := &"Idle"
const IDLE_ARM_DROP := deg_to_rad(26.0)
const IDLE_ARM_RESTORED := &"cast_idle_arms_restored"
const TOKIWADAI_SLEEVE_CAST := ["wannai_kinuho", "awatsuki_maaya", "hokaze_junko"]
const CAST_PAINT := {"vroid": true, "outline_pixels": 0.91, "outline_ink": Color("263044")}

static var _packed_cache: Dictionary = {}
static var _external_index_built := false
static var _external_paths: Dictionary = {}

var animations: AnimationPlayer
var skeleton: Skeleton3D
var current := ""
var model_root: Node3D
var _use_breathing := false
var _breath_clock := 0.0
var _base_root_y := 0.0
var _paint_profile: Dictionary = CAST_PAINT
var _render_range := 0.0

static func _scan_external_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var exe_dir := OS.get_executable_path().get_base_dir().path_join("custom_vrm")
	if DirAccess.dir_exists_absolute(exe_dir):
		dirs.append(exe_dir)
	var proj_dir := ProjectSettings.globalize_path("res://custom_vrm")
	if DirAccess.dir_exists_absolute(proj_dir) and not dirs.has(proj_dir):
		dirs.append(proj_dir)
	return dirs

static func _refresh_external_index(force: bool = false) -> void:
	if _external_index_built and not force:
		return
	_external_index_built = true
	_external_paths.clear()
	for dir_path in _scan_external_dirs():
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir():
				var ext := fname.get_extension().to_lower()
				if ext in ["glb", "vrm"]:
					var cid := fname.get_basename()
					if not _external_paths.has(cid) or ext == "glb":
						_external_paths[cid] = dir_path.path_join(fname)
			fname = dir.get_next()

static func reload_external_index() -> void:
	_packed_cache.clear()
	_refresh_external_index(true)

static func has_avatar(character_id: String) -> bool:
	if character_id.is_empty():
		return false
	_refresh_external_index()
	if _external_paths.has(character_id):
		return true
	return ResourceLoader.exists(CAST_DIR + character_id + ".glb")

static func list_available_cast_ids() -> Array[String]:
	_refresh_external_index()
	var ids: Array[String] = []
	for cid: String in _external_paths:
		ids.append(cid)
	var entries: PackedStringArray = PackedStringArray()
	var dir := DirAccess.open(CAST_DIR)
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir():
				entries.append(fname)
			fname = dir.get_next()
	if ResourceLoader.has_method("list_directory"):
		for rname: String in ResourceLoader.list_directory(CAST_DIR):
			if not entries.has(rname):
				entries.append(rname)
	for raw_name: String in entries:
		var clean := raw_name.trim_suffix(".remap") if raw_name.to_lower().ends_with(".glb.remap") else raw_name
		if clean.get_extension().to_lower() == "glb":
			var cid := clean.get_basename()
			if not ids.has(cid) and ResourceLoader.exists(CAST_DIR + clean):
				ids.append(cid)
	ids.sort()
	return ids

static func instantiate_avatar(character_id: String, initial_clip: StringName = DEFAULT_IDLE) -> Node3D:
	if not has_avatar(character_id):
		return null
	var fit_idle_sleeves := character_id in TOKIWADAI_SLEEVE_CAST and not _external_paths.has(character_id)
	return _wrap(_load_model_root(character_id), "Cast_" + character_id, initial_clip, CAST_PAINT, 0.0, fit_idle_sleeves)

static func instantiate_pedestrian(model: PackedScene, role: String, gait: StringName, paint: Dictionary, render_range: float) -> Node3D:
	return _wrap(model.instantiate() as Node3D, "Street_" + role, gait, paint, render_range)

static func _wrap(scene_root: Node3D, label: String, initial_clip: StringName, paint: Dictionary = CAST_PAINT, render_range: float = 0.0, fit_idle_sleeves: bool = false) -> Node3D:
	if scene_root == null:
		return null
	var wrapper: Node3D = load("res://world/cast_avatar_loader.gd").new()
	wrapper.name = label
	wrapper._paint_profile = paint
	wrapper._render_range = render_range
	wrapper._attach_model(scene_root, initial_clip, fit_idle_sleeves)
	return wrapper

static func local_shiori_path() -> String:
	var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	return base.path_join(LOCAL_SHIORI)

static func has_local_shiori() -> bool:
	return "--render-baseline" not in OS.get_cmdline_user_args() and FileAccess.file_exists(local_shiori_path())

static func load_external_gltf_scene(abs_path: String, animation_fps: float = 30.0) -> Node3D:
	if not FileAccess.file_exists(abs_path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(abs_path, state)
	if err != OK:
		return null
	var generated := doc.generate_scene(state, animation_fps)
	return generated as Node3D

static func _load_model_root(character_id: String) -> Node3D:
	_refresh_external_index()
	if _external_paths.has(character_id):
		var ext_path := str(_external_paths[character_id])
		return load_external_gltf_scene(ext_path)
	var packed := builtin_scene(character_id)
	return packed.instantiate() as Node3D if packed != null else null

static func builtin_scene(character_id: String) -> PackedScene:
	var res_path := CAST_DIR + character_id + ".glb"
	if not _packed_cache.has(res_path):
		if not ResourceLoader.exists(res_path):
			return null
		_packed_cache[res_path] = load(res_path)
	return _packed_cache[res_path] as PackedScene

func _attach_model(root_node: Node3D, initial_clip: StringName, fit_idle_sleeves: bool) -> void:
	model_root = root_node
	# 场景就绪时绑定各表面的实例材质，预加载但未入树的模型不占用渲染实例参数。
	model_root.ready.connect(_style_model, CONNECT_ONE_SHOT)
	add_child(model_root)
	_base_root_y = model_root.position.y
	animations = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if animations != null:
		if skeleton != null and model_root.scene_file_path.begins_with(CAST_DIR) and animations.has_animation(DEFAULT_IDLE):
			_relax_builtin_idle(animations.get_animation(DEFAULT_IDLE), fit_idle_sleeves)
		for clip in [&"Idle", &"Walk", &"Run", &"Talk"]:
			if animations.has_animation(clip):
				animations.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		if animations.has_animation(initial_clip):
			play_motion(String(initial_clip), 1.0, 0.0)
			return
	_use_breathing = true

func _style_model() -> void:
	# VRoid 的原生眉睫和眼部贴图自行处理遮挡，保留 PMX 刘海模板给专用模型。
	PmxMaterials.apply(model_root, _paint_profile)
	if _render_range > 0.0:
		for geometry: MeshInstance3D in model_root.find_children("*", "MeshInstance3D", true, false):
			geometry.visibility_range_end = _render_range

func _relax_builtin_idle(idle: Animation, fit_idle_sleeves: bool) -> void:
	if idle.has_meta(IDLE_ARM_RESTORED):
		return
	for side: String in ["L", "R"]:
		var upper_name := "J_Bip_%s_UpperArm" % side
		var lower := skeleton.find_bone("J_Bip_%s_LowerArm" % side)
		var upper := skeleton.find_bone(upper_name)
		if upper < 0 or lower < 0:
			continue
		var arm := skeleton.get_bone_global_rest(upper).basis * skeleton.get_bone_rest(lower).origin
		var down_axis := arm.cross(Vector3.DOWN).normalized()
		var parent_basis := skeleton.get_bone_global_rest(skeleton.get_bone_parent(upper)).basis
		var correction := Quaternion((parent_basis.inverse() * down_axis).normalized(), IDLE_ARM_DROP)
		# 只降低内置待机的外展角，保留原动画中的呼吸、转身和手肘变化。
		for track in idle.get_track_count():
			if idle.track_get_type(track) != Animation.TYPE_ROTATION_3D or idle.track_get_path(track).get_concatenated_subnames() != upper_name:
				continue
			for key in idle.track_get_key_count(track):
				var rotation: Quaternion = idle.track_get_key_value(track, key)
				idle.track_set_key_value(track, key, (correction * rotation).normalized())
			if fit_idle_sleeves:
				_follow_idle_upper_arm(idle, track, upper, "J_Aim_%s_TopsUpperArm" % side)
				_follow_idle_upper_arm(idle, track, upper, "J_Aim_%s_Shoulder" % side)
			break
	idle.set_meta(IDLE_ARM_RESTORED, true)

func _follow_idle_upper_arm(idle: Animation, arm_track: int, upper: int, helper_name: String) -> void:
	var helper := skeleton.find_bone(helper_name)
	if helper < 0 or skeleton.get_bone_parent(helper) != skeleton.get_bone_parent(upper):
		return
	var helper_path := NodePath("%s:%s" % [idle.track_get_path(arm_track).get_concatenated_names(), helper_name])
	var helper_track := idle.find_track(helper_path, Animation.TYPE_ROTATION_3D)
	if helper_track < 0:
		# GLB 导入会整理掉不变轨道，给受影响的 Idle 补齐袖骨旋转。
		helper_track = idle.add_track(Animation.TYPE_ROTATION_3D)
		idle.track_set_path(helper_track, helper_path)
	var arm_rest := skeleton.get_bone_rest(upper).basis.get_rotation_quaternion()
	var helper_rest := skeleton.get_bone_rest(helper).basis.get_rotation_quaternion()
	# 袖口和上臂皮肤分别绑定到两根同级辅助骨。两者都随上臂旋转，避免布料与皮肤分离。
	for key in idle.track_get_key_count(arm_track):
		var at := idle.track_get_key_time(arm_track, key)
		var arm_pose: Quaternion = idle.track_get_key_value(arm_track, key)
		idle.rotation_track_insert_key(helper_track, at, (arm_pose * arm_rest.inverse() * helper_rest).normalized())

func play_motion(clip: String, speed: float = 1.0, blend: float = 0.14) -> void:
	if animations == null:
		return
	if current != clip and animations.has_animation(clip):
		current = clip
		animations.play(clip, blend)
	animations.speed_scale = speed

func _process(delta: float) -> void:
	if not _use_breathing or not is_instance_valid(model_root):
		return
	_breath_clock += delta * 2.4
	model_root.position.y = _base_root_y + sin(_breath_clock) * 0.008
