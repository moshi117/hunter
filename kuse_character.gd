extends Node3D

const WarehouseArmor = preload("res://act/warehouse_armor.gd")
const Model = preload("res://art/characters/kuse_ritsu_refined.glb")
const Toon = preload("res://character_toon.gdshader")
const Outline = preload("res://character_outline.gdshader")
static var material_cache: Dictionary = {}

var animations: AnimationPlayer
var current := ""
var moves := PackedStringArray(["Idle", "Walk", "Run"])
var dark_outfit := false
var use_warehouse_armor := false
var warehouse_armor_model_loaded := false
var _model: Node3D
var staff: MeshInstance3D

func _ready() -> void:
	if use_warehouse_armor:
		_model = WarehouseArmor.load_local_model()
	warehouse_armor_model_loaded = _model != null
	if _model == null:
		_model = Model.instantiate() as Node3D
	add_child(_model)
	animations = _model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in moves:
		animations.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if not warehouse_armor_model_loaded:
		style_meshes(_model)
	play_motion("Idle")

func play_motion(clip: String, speed: float = 1.0, blend: float = 0.21) -> void:
	if current != clip:
		current = clip
		var available_clip: String = clip
		if warehouse_armor_model_loaded and not animations.has_animation(clip):
			available_clip = WarehouseArmor.OPTIONAL_ALIASES.get(clip, "Idle")
		if warehouse_armor_model_loaded and animations.current_animation == available_clip:
			animations.seek(0.0, true)
		animations.play(available_clip, blend)
	animations.speed_scale = speed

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
			var outline_kind := 2 if part == "Face" else int(part.contains("Hair_foundation") or part.contains("Sleeve"))
			var key := Vector2i(source.get_instance_id(), outline_kind)
			if not material_cache.has(key):
				material_cache[key] = _make_shade(source, outline_kind)
			model.set_surface_override_material(index, material_cache[key])
			if source.resource_name in ["Ear folds", "Lash", "Lips", "Coat stitching", "Knit rib", "Coat lining"]:
				model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		style_meshes(child)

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
