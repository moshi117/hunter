extends Node3D

const CastLoader := preload("res://world/cast_avatar_loader.gd")
const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")
const STUDENT := preload("res://art/characters/shiramine_shiori_refined.glb")
const CAPTAIN := preload("res://art/characters/kurosaki_captain_refined.glb")
const TOON := preload("res://character_toon.gdshader")
const FABRIC := preload("res://character_fabric_toon.gdshader")
const OUTLINE := preload("res://character_outline.gdshader")
const STUDENT_TINTS := {
	"Uniform_Vest": Color("505c7a"),
	"Uniform_Vest_Rib": Color("475570"),
	"Uniform_Neckerchief": Color("65a09b"),
	"Socks": Color("444c66"),
	"Socks_Rib": Color("40495e"),
	"Hair_Main": Color("807671"),
	"Hair_Lit": Color("807671"),
	"Hair_Ink": Color("463e41"),
}

static var styles: Dictionary = {}
static var ink_passes: Dictionary = {}

var captain := false
var manual_pose := false
var animations: AnimationPlayer
var skeleton: Skeleton3D
var current := ""

func _ready() -> void:
	var model: Node3D
	var local_shiori := not captain and CastLoader.has_local_shiori()
	if local_shiori:
		model = CastLoader.load_external_gltf_scene(CastLoader.local_shiori_path())
		local_shiori = model != null
	if model == null:
		model = (CAPTAIN if captain else STUDENT).instantiate()
	add_child(model)
	animations = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if manual_pose:
		animations.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in [&"Idle", &"Walk", &"Run", &"Talk", &"GuardHold"]:
		if animations.has_animation(clip):
			animations.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if local_shiori:
		var styled := PmxMaterials.apply(model, {"outline_pixels": 0.66})
		if "--sample-shiori" in OS.get_cmdline_user_args():
			print("SHIORI_CEL_SURFACES ", styled["surfaces"])
	else:
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			_style(part)
	play_motion("Idle")

func play_motion(clip: String, speed: float = 1.0, blend: float = 0.12) -> void:
	if current != clip and animations.has_animation(clip):
		current = clip
		animations.play(clip, blend)
	animations.speed_scale = speed

func _style(part: MeshInstance3D) -> void:
	var part_name := String(part.name)
	var face := part_name in ["Face", "Character_Face"]
	var outlines := 2 if face else int(part_name.contains("Hair_foundation") or part_name.begins_with("Sleeve_") or part_name.begins_with("Armor_Shoulder"))
	for slot in part.mesh.get_surface_count():
		var source := part.mesh.surface_get_material(slot) as StandardMaterial3D
		if source == null:
			continue
		var id := source.resource_name
		if source.emission_enabled and id.begins_with("Visor_Glow"):
			continue
		var key := Vector2i(source.get_instance_id(), outlines)
		if not styles.has(key):
			styles[key] = _surface(source, outlines)
		part.set_surface_override_material(slot, styles[key])
		if id in ["Lash", "Eye highlight", "Eye white", "Iris brown", "Ear folds"] or id.begins_with("Lips") or part_name == "Eyebrows":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _surface(source: StandardMaterial3D, outlines: int) -> ShaderMaterial:
	var id := source.resource_name
	var shade := ShaderMaterial.new()
	var tint: Color = STUDENT_TINTS.get(id, source.albedo_color)
	var skin := id.begins_with("Skin")
	shade.shader = FABRIC if source.albedo_texture != null else TOON
	shade.set_shader_parameter("base_tone", tint)
	shade.set_shader_parameter("shadow_tone", Color("d4afb7") if skin else Color("a9b7d0"))
	shade.set_shader_parameter("shadow_cut", 0.33 if skin else 0.45)
	shade.set_shader_parameter("softness", 0.12 if skin else 0.07)
	if source.albedo_texture != null:
		shade.set_shader_parameter("pigment_map", source.albedo_texture)
		shade.set_shader_parameter("recolor_pattern", STUDENT_TINTS.has(id))
	if outlines > 0:
		if not ink_passes.has(outlines):
			var ink := ShaderMaterial.new()
			ink.shader = OUTLINE
			ink.set_shader_parameter("stroke_width", 0.00055 if outlines == 2 else 0.00094)
			ink.set_shader_parameter("ink", Color("5a4650") if outlines == 2 else Color("253044"))
			ink_passes[outlines] = ink
		shade.next_pass = ink_passes[outlines]
	return shade
