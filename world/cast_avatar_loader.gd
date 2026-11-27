extends Node3D

const CAST_DIR := "res://art/characters/cast/"
const DEFAULT_IDLE := &"Idle"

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
	var scene_root := _load_model_root(character_id)
	if scene_root == null:
		return null
	var wrapper: Node3D = load("res://world/cast_avatar_loader.gd").new()
	wrapper.name = "Cast_" + character_id
	wrapper._attach_model(scene_root, initial_clip)
	return wrapper

static func load_external_gltf_scene(abs_path: String) -> Node3D:
	if not FileAccess.file_exists(abs_path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(abs_path, state)
	if err != OK:
		return null
	var generated := doc.generate_scene(state)
	return generated as Node3D

static func _load_model_root(character_id: String) -> Node3D:
	_refresh_external_index()
	if _external_paths.has(character_id):
		var ext_path := str(_external_paths[character_id])
		return load_external_gltf_scene(ext_path)
	var res_path := CAST_DIR + character_id + ".glb"
	if not _packed_cache.has(res_path):
		if not ResourceLoader.exists(res_path):
			return null
		_packed_cache[res_path] = load(res_path)
	var packed := _packed_cache[res_path] as PackedScene
	return packed.instantiate() as Node3D if packed != null else null

func _attach_model(root_node: Node3D, initial_clip: StringName) -> void:
	model_root = root_node
	add_child(model_root)
	_base_root_y = model_root.position.y
	animations = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_tune_materials(model_root)

	if animations != null:
		for clip in [&"Idle", &"Walk", &"Talk"]:
			if animations.has_animation(clip):
				animations.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		if animations.has_animation(initial_clip):
			play_motion(String(initial_clip), 1.0, 0.0)
			return
	_use_breathing = true

func _tune_materials(root_node: Node) -> void:
	for mesh_inst: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		if mesh_inst.mesh == null:
			continue
		for s in mesh_inst.mesh.get_surface_count():
			var mat := mesh_inst.get_active_material(s)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.42
				bm.cull_mode = BaseMaterial3D.CULL_DISABLED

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
