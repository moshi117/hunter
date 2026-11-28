extends Node3D

const WarehouseArmor = preload("res://act/warehouse_armor.gd")
const Model = preload("res://art/characters/kuse_ritsu_refined.glb")
const Toon = preload("res://character_toon.gdshader")
const Outline = preload("res://character_outline.gdshader")
const VisualToon := preload("res://art/render/visual_character.gdshader")
const CharacterCel := preload("res://art/render/character_cel.gdshader")
const PaperFigure := preload("res://art/render/kuse_paper.gd")
const PAPER_ATLAS := "res://art/render/kuse_paper.png"
const PAPER_HEIGHT_PX := 950.0
const PAPER_FOOT_ROW := 961.0
const VisualOutline := preload("res://art/render/visual_outline.gdshader")
const ShowWay := preload("res://art/render/kuse_show_way.tres")
const Exploration := preload("res://art/render/kuse_exploration.tres")
const ROAM_LIBRARY := &"Exploration"
# 与精修脚本中两次落脚的位移一致。
const ROAM_WALK_CYCLE_METERS := 2.10
const ROAM_RUN_CYCLE_METERS := 3.16
const ROAM_MOVING_SPEED := 0.2236068
const ROAM_WALK_ENTRY_PHASE := 0.24
const ROAM_RUN_ENTRY_PHASE := 0.16
const VISUAL_MODEL := "res://art/characters/kuse_ritsu_visual.glb"
static var material_cache: Dictionary = {}
static var visual_material_cache: Dictionary = {}
static var visual_sample := "--render-baseline" not in OS.get_cmdline_user_args()
static var cel_preview := "--render-cel-preview" in OS.get_cmdline_user_args()
static var paper_preview := "--render-paper-preview" in OS.get_cmdline_user_args()
static var use_original_mesh := "--render-original-model" in OS.get_cmdline_user_args()

var animations: AnimationPlayer
var current := ""
var moves := PackedStringArray(["Idle", "Walk", "Run"])
var dark_outfit := false
var use_warehouse_armor := false
var warehouse_armor_model_loaded := false
var _model: Node3D
var _paper_figure: Sprite3D
var _refined_roam := false
var _playing_roam := false
var staff: MeshInstance3D
var _head_surfaces: Array[MeshInstance3D] = []
var _face_skeleton: Skeleton3D
var _head_bone := -1

func _ready() -> void:
	if use_warehouse_armor:
		_model = WarehouseArmor.load_local_model()
	warehouse_armor_model_loaded = _model != null
	if _model == null:
		var asset := Model
		if visual_sample and not use_original_mesh and ResourceLoader.exists(VISUAL_MODEL):
			asset = load(VISUAL_MODEL) as PackedScene
			_refined_roam = not use_warehouse_armor
		_model = asset.instantiate() as Node3D
	add_child(_model)
	animations = _model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in moves:
		animations.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if not warehouse_armor_model_loaded:
		style_meshes(_model)
	if visual_sample and not warehouse_armor_model_loaded:
		_face_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
		if _face_skeleton != null:
			_head_bone = _face_skeleton.find_bone("head")
	set_process(_head_bone >= 0 and not _head_surfaces.is_empty())
	play_motion("Idle")

func _process(_delta: float) -> void:
	var head := _face_skeleton.global_transform * _face_skeleton.get_bone_global_pose(_head_bone)
	var forward := head.basis.z.normalized()
	var right := head.basis.x.normalized()
	var up := head.basis.y.normalized()
	for surface in _head_surfaces:
		surface.set_instance_shader_parameter(&"head_forward", forward)
		surface.set_instance_shader_parameter(&"head_right", right)
		surface.set_instance_shader_parameter(&"head_up", up)
		surface.set_instance_shader_parameter(&"head_center", head.origin)

func set_roam_visual(roaming: bool) -> void:
	if not paper_preview or _model == null:
		return
	var show_paper := roaming and not dark_outfit and not use_warehouse_armor
	if show_paper and _paper_figure == null:
		var atlas := load(PAPER_ATLAS) as Texture2D
		if atlas == null:
			return
		var paper := PaperFigure.new()
		paper.name = "PaperFigure"
		paper.configure(atlas, PAPER_HEIGHT_PX, PAPER_FOOT_ROW)
		add_child(paper)
		_paper_figure = paper
	if _paper_figure != null:
		_paper_figure.visible = show_paper
		_paper_figure.set_process(show_paper)
		_model.visible = not show_paper

func play_show_way() -> bool:
	if animations == null or current != "Idle" or not visual_sample or warehouse_armor_model_loaded:
		return false
	if not animations.has_animation_library(&"Dialogue"):
		var library := AnimationLibrary.new()
		library.add_animation(&"ShowWay", ShowWay)
		animations.add_animation_library(&"Dialogue", library)
	current = "ShowWay"
	animations.play(&"Dialogue/ShowWay", 0.10)
	return true

func play_motion(clip: String, speed: float = 1.0, blend: float = 0.21) -> void:
	# 普通移动可即时打断手势；静止帧保持到收势，避免闲置动画抢占。
	if clip == "Idle" and current == "ShowWay" and animations.is_playing():
		return
	if current != clip or _playing_roam:
		_playing_roam = false
		current = clip
		var available_clip: String = clip
		if warehouse_armor_model_loaded and not animations.has_animation(clip):
			available_clip = WarehouseArmor.OPTIONAL_ALIASES.get(clip, "Idle")
		if warehouse_armor_model_loaded and animations.current_animation == available_clip:
			animations.seek(0.0, true)
		animations.play(available_clip, blend)
	animations.speed_scale = speed

func roam_step_distance(sprinting: bool) -> float:
	if not _refined_roam:
		return 0.0
	return 0.5 * (ROAM_RUN_CYCLE_METERS if sprinting else ROAM_WALK_CYCLE_METERS)

func roam_entry_phase(sprinting: bool) -> float:
	return ROAM_RUN_ENTRY_PHASE if sprinting else ROAM_WALK_ENTRY_PHASE

func play_roam_locomotion(sprinting: bool, speed: float) -> void:
	var clip := "Run" if sprinting else "Walk"
	if speed <= ROAM_MOVING_SPEED:
		play_motion("Idle", 1.0, 0.16 if _playing_roam and current == "Run" else 0.15)
		return
	if not _refined_roam:
		play_motion(clip, 1.0, 0.15)
		return

	if not animations.has_animation_library(ROAM_LIBRARY):
		animations.add_animation_library(ROAM_LIBRARY, Exploration)
	var key := StringName("%s/%s" % [ROAM_LIBRARY, clip])
	var duration := animations.get_animation(key).length
	if not _playing_roam or current != clip:
		var phase := roam_entry_phase(sprinting)
		if _playing_roam:
			# 双周期的左右落脚相位一致，切换速度时沿用当前的支撑脚。
			phase = fposmod(animations.current_animation_position / animations.current_animation_length, 1.0)
		current = clip
		_playing_roam = true
		animations.play(key, 0.12)
		animations.seek(phase * duration)
	animations.speed_scale = speed * duration / (2.0 * roam_step_distance(sprinting))

func attach_staff() -> MeshInstance3D:
	if is_instance_valid(staff):
		return staff
	var skeleton: Skeleton3D = WarehouseArmor.find_staff_skeleton(_model)
	if skeleton == null:
		return null
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = "hand.R"
	skeleton.add_child(attachment)
	staff = MeshInstance3D.new()
	var bar := CylinderMesh.new()
	bar.bottom_radius = 0.036
	bar.top_radius = 0.034
	bar.height = 1.22
	staff.mesh = bar
	staff.rotation.x = PI * 0.48
	staff.position = Vector3(0.0, -0.09, 0.33)
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color("9bbcc4")
	grip.metallic = 0.44
	staff.material_override = grip
	attachment.add_child(staff)
	staff.hide()
	return staff

func style_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var model := node as MeshInstance3D
		var part := String(model.name)
		if part.begins_with("Day_") or part.begins_with("Night_"):
			model.visible = dark_outfit == part.begins_with("Night_")
		if not model.visible:
			return
		for index in range(model.mesh.get_surface_count()):
			var source := model.mesh.surface_get_material(index) as StandardMaterial3D
			if source == null:
				continue
			var outline_kind := 2 if part == "Face" else int(part.replace(" ", "_").contains("Hair_foundation") or part.contains("Sleeve"))
			if visual_sample:
				var kind := _visual_surface_kind(part, source.resource_name)
				if cel_preview and source.resource_name in ["Trousers", "Night_Jacket"]:
					outline_kind = maxi(outline_kind, 1)
				var visual_key := Vector3i(source.get_instance_id(), outline_kind, kind)
				if not visual_material_cache.has(visual_key):
					visual_material_cache[visual_key] = _make_visual_shade(source, kind, outline_kind)
				model.set_surface_override_material(index, visual_material_cache[visual_key])
				if (kind == 1 or (cel_preview and kind in [2, 4])) and not _head_surfaces.has(model):
					_head_surfaces.append(model)
			else:
				var key := Vector2i(source.get_instance_id(), outline_kind)
				if not material_cache.has(key):
					material_cache[key] = _make_shade(source, outline_kind)
				model.set_surface_override_material(index, material_cache[key])
			if source.resource_name in ["Ear folds", "Lash", "Lips", "Coat stitching", "Knit rib", "Coat lining"]:
				model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		style_meshes(child)

func _visual_surface_kind(part: String, id: String) -> int:
	if part == "Face":
		return 1
	if part.begins_with("Hair") and (cel_preview or not part.replace(" ", "_").contains("foundation")):
		return 2
	if id.begins_with("Coat") or id.begins_with("Night_") or id.begins_with("Knit") or (cel_preview and id == "Trousers"):
		return 3
	if part == "Eyes":
		return 4
	return 0

func _make_visual_shade(source: StandardMaterial3D, kind: int, outline_kind: int) -> ShaderMaterial:
	var shade := ShaderMaterial.new()
	shade.shader = CharacterCel if cel_preview else VisualToon
	var tone := source.albedo_color
	var id := source.resource_name
	var shadow := Color("8f9bbb")
	var edge := 0.41
	if id.begins_with("Skin"):
		shadow = Color("c191a5")
		tone = tone.lerp(Color("edc4b3"), 0.30 if kind == 1 else 0.13)
		edge = 0.42
	elif id.begins_with("Hair"):
		shadow = Color("7583a8")
		tone = tone.lerp(Color("3a465d"), 0.22)
		edge = 0.37
	elif id.begins_with("Coat"):
		shadow = Color("a1aecc")
		edge = 0.49
	elif kind == 4:
		edge = 0.29
	if cel_preview:
		match kind:
			1:
				shadow = Color("bf9ab5")
			2:
				shadow = Color("7785a6")
				shade.set_shader_parameter(&"strand_tint", Color("4d5e80"))
			3:
				shadow = Color("939fc9")
			4:
				const EYE_LAYERS := {"Iris deep": 1, "Iris blue": 1, "Pupil": 2, "Eye highlight": 3}
				shade.set_shader_parameter(&"eye_layer", int(EYE_LAYERS.get(id, 0)))
	shade.set_shader_parameter(&"pigment", tone)
	shade.set_shader_parameter(&"shade_tint", shadow)
	shade.set_shader_parameter(&"light_cut", edge)
	shade.set_shader_parameter(&"surface_kind", kind)
	if source.albedo_texture != null:
		shade.set_shader_parameter(&"textured", true)
		shade.set_shader_parameter(&"pigment_map", source.albedo_texture)
	if outline_kind > 0:
		var ink := ShaderMaterial.new()
		ink.shader = VisualOutline
		var width := 0.85 if outline_kind == 2 else 1.1
		ink.set_shader_parameter(&"stroke_pixels", width + (0.15 if cel_preview else 0.0))
		ink.set_shader_parameter(&"ink", Color("55414a") if outline_kind == 2 else Color("283243"))
		shade.next_pass = ink
	return shade

func _make_shade(source: StandardMaterial3D, outline_kind: int) -> ShaderMaterial:
	var shade := ShaderMaterial.new()
	shade.shader = Toon
	var id := source.resource_name
	var pigment := source.albedo_color
	shade.set_shader_parameter("base_tone", pigment)
	if id.begins_with("Skin"):
		shade.set_shader_parameter("shadow_tone", Color("d4a9b5"))
		shade.set_shader_parameter("shadow_cut", 0.35)
		shade.set_shader_parameter("softness", 0.14)
		shade.set_shader_parameter("rim_strength", 0.018)
	elif id.begins_with("Hair"):
		shade.set_shader_parameter("shadow_tone", Color("8092b2"))
		shade.set_shader_parameter("sheen", 0.006)
		shade.set_shader_parameter("rim_strength", 0.009)
	elif id.begins_with("Coat") or id.begins_with("Night_"):
		shade.set_shader_parameter("shadow_tone", Color("96a4c2"))
		shade.set_shader_parameter("shadow_cut", 0.43)
	elif id in ["Eye white", "Iris blue", "Eye highlight"]:
		shade.set_shader_parameter("shadow_tone", Color("cbd5e4"))
		shade.set_shader_parameter("softness", 0.17)
	if outline_kind > 0:
		var ink := ShaderMaterial.new()
		ink.shader = Outline
		ink.set_shader_parameter("stroke_width", 0.0007 if outline_kind == 2 else 0.0010)
		ink.set_shader_parameter("ink", Color("564650") if outline_kind == 2 else Color("293645"))
		shade.next_pass = ink
	return shade
