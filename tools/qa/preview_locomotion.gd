extends SceneTree

const Loader := preload("res://world/cast_avatar_loader.gd")
const Identity := preload("res://protagonist_profile.gd")
const FireflyMotion := preload("res://data/characters/firefly_locomotion.json")
const Toon := preload("res://art/render/pmx_character_materials.gd")
const OLD := "local_appearance/firefly/before-sprint-style/firefly_layered.glb"
const RUN_WORLD_SPEED := 6.3
const SCREEN := Vector2i(1280, 720)
var clock := 0.0
var scene: Node3D
var profile: Dictionary

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = SCREEN
	root.msaa_3d = Viewport.MSAA_4X
	var figure_script: Script = load("res://kuse_character.gd")
	profile = figure_script.get_script_constant_map()
	scene = Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("293c54")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bacbdc")
	env.ambient_light_energy = 0.8
	var world := WorldEnvironment.new()
	world.environment = env
	scene.add_child(world)
	_add_light(Vector3(-43.0, -57.0, 0.0), Color("fff5eb"), 1.55)
	_add_light(Vector3(-38.0, 116.0, 0.0), Color("d4e6ff"), 0.75)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("596a7e")
	floor_mesh.material_override = material
	scene.add_child(floor_mesh)
	var left := _runner(ProjectSettings.globalize_path("res://" + OLD), .97, false)
	var right := _runner(Identity.model_path(), -.97, true)
	if not left or not right:
		printerr("LOCOMOTION_COMPARE_FAILED")
		quit(1)
		return
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.55
	scene.add_child(camera)
	camera.position = Vector3(6.7, 1.35, 0.5)
	camera.look_at(Vector3(0, 0.90, 0))
	camera.make_current()
	var overlay := CanvasLayer.new()
	scene.add_child(overlay)
	_label(overlay, "流萤 · 跑步动作", Vector2(43, 30), 32)
	_label(overlay, "改前", Vector2(335, 611), 27)
	_label(overlay, "改后", Vector2(898, 611), 27)
	_label(overlay, "Godot Forward+ · 同机位 / 同模型", Vector2(43, 668), 17)

func _runner(path: String, z: float, revised: bool) -> bool:
	var avatar := Loader.load_external_gltf_scene(path)
	if avatar == null:
		return false
	if revised:
		preload("res://kuse_character.gd")._install_firefly_motion(avatar)
	scene.add_child(avatar)
	avatar.position.z = z
	Toon.apply(avatar, {
		"hidden_layers": PackedStringArray(profile["FIREFLY_HIDDEN_LAYERS"]),
		"double_sided": PackedStringArray(["衣", "裙", "後腦勺"]),
		"outline_pixels": 0.72,
	})
	for layer: MeshInstance3D in avatar.find_children("ResearchCoat_*", "MeshInstance3D", true, false):
		layer.hide()
	var player := avatar.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(&"Run"):
		return false
	var clip := player.get_animation(&"Run")
	clip.loop_mode = Animation.LOOP_LINEAR
	player.play(&"Run")
	player.speed_scale = clip.length * RUN_WORLD_SPEED / (float(FireflyMotion.data["run_cycle_meters"]) if revised else 2.88)
	return true

func _add_light(rotation: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = rotation
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = energy > 1.0
	scene.add_child(light)

func _label(parent: Node, content: String, position: Vector2, size: int) -> void:
	var label := Label.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI"])
	label.text = content
	label.position = position
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("f1f7fd"))
	label.add_theme_color_override("font_outline_color", Color("172130"))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)

func _process(delta: float) -> bool:
	clock += delta
	if clock >= 4.0:
		print("LOCOMOTION_COMPARE_OK")
		quit(0)
	return false
