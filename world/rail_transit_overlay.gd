extends CanvasLayer

const UI = preload("res://interface.gd")
const CC0 = preload("res://world/cc0_materials.gd")
const ScenicKit = preload("res://world/scenic_kit.gd")
const WorldRegistry = preload("res://world/world_registry.gd")

var root: Control
var progress_bar: ProgressBar
var route_label: Label
var status_label: Label
var elapsed := 0.0
var duration := 1.45
var on_complete: Callable
var finished := false

var vp_container: SubViewportContainer
var world_vp: SubViewport
var track_scroller: Node3D
var cabin_cam: Camera3D
var rotor_nodes: Array[Node3D] = []

func configure(from_name: String, to_name: String, callback: Callable, instant: bool = false) -> void:
	layer = 90
	on_complete = callback
	var headless := DisplayServer.get_name() == "headless"
	duration = 0.02 if (instant or headless) else 1.45

	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	if not instant and not headless:
		_build_realtime_3d_railcar()
		GameSession.audio.begin_rail_transit()
	else:
		var bg := ColorRect.new()
		bg.color = Color("071019f0")
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(bg)

	# Sleek bottom transit HUD card over the live 3D moving train view
	var card := UI.panel(root, Rect2(220, 526, 840, 152), Color("0b1824dc"), Color("7ce8ccaa"))
	UI.label(card, "学园都市环线高架电车  ·  实时实景换乘", Rect2(28, 16, 780, 26), 14, UI.MINT)
	route_label = UI.label(card, "%s   ━━▶   %s" % [from_name, to_name], Rect2(28, 46, 780, 40), 24, UI.TEXT)
	status_label = UI.label(card, "列车高速驶过学园都市高架轨道，窗外街景实时渲染中……", Rect2(28, 92, 780, 22), 14, UI.MUTED)

	progress_bar = ProgressBar.new()
	progress_bar.position = Vector2(28, 124)
	progress_bar.size = Vector2(784, 10)
	progress_bar.max_value = 100.0
	progress_bar.value = 0.0
	progress_bar.show_percentage = false
	progress_bar.add_theme_stylebox_override("background", UI.style(Color("1c3140"), Color("1c3140"), 5, 0, 0.0))
	progress_bar.add_theme_stylebox_override("fill", UI.style(UI.MINT, UI.MINT, 5, 0, 0.0))
	card.add_child(progress_bar)
	UI.pop_in(card)

func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _build_realtime_3d_railcar() -> void:
	vp_container = SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vp_container)

	world_vp = SubViewport.new()
	world_vp.own_world_3d = true
	world_vp.size = Vector2i(1280, 720)
	world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp_container.add_child(world_vp)

	var scene_root := Node3D.new()
	world_vp.add_child(scene_root)

	var time_id: String = GameSession.open_world_time_slot if not GameSession.open_world_time_slot.is_empty() else "day"
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	scene_root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = false
	scene_root.add_child(sun)
	WorldRegistry.apply_time_atmosphere(we, sun, time_id, CC0)

	# Real-time 3D Train Cabin Interior framing the panoramic window
	var cabin := Node3D.new()
	scene_root.add_child(cabin)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("d8e3e8")
	wall_mat.roughness = 0.45
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("5b7382")
	floor_mat.roughness = 0.55
	var seat_mat := StandardMaterial3D.new()
	seat_mat.albedo_color = Color("2d6b82")
	seat_mat.roughness = 0.72
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color("a2b8c4")
	rail_mat.metallic = 0.65
	rail_mat.roughness = 0.25
	var light_mat := StandardMaterial3D.new()
	light_mat.albedo_color = Color("e8fbff")
	light_mat.emission_enabled = true
	light_mat.emission = Color("d4f6ff")
	light_mat.emission_energy_multiplier = 1.6

	_add_box(cabin, Vector3(0.0, 0.0, 0.0), Vector3(12.0, 0.16, 3.2), floor_mat)
	_add_box(cabin, Vector3(0.0, 2.75, 0.0), Vector3(12.0, 0.16, 3.2), wall_mat)
	_add_box(cabin, Vector3(0.0, 2.62, 0.0), Vector3(11.4, 0.06, 0.45), light_mat)
	# Window sill & header + sleek side window mullions looking out toward -Z
	_add_box(cabin, Vector3(0.0, 0.52, -1.52), Vector3(12.0, 0.92, 0.14), wall_mat)
	_add_box(cabin, Vector3(0.0, 2.52, -1.52), Vector3(12.0, 0.36, 0.14), wall_mat)
	for px: float in [-4.5, -1.5, 1.5, 4.5]:
		_add_box(cabin, Vector3(px, 1.66, -1.52), Vector3(0.24, 1.48, 0.16), wall_mat)
	# Bench seats & stainless hand straps rail
	_add_box(cabin, Vector3(0.0, 0.46, -1.16), Vector3(11.4, 0.14, 0.56), seat_mat)
	_add_box(cabin, Vector3(0.0, 0.84, -1.40), Vector3(11.4, 0.66, 0.12), seat_mat)
	_add_box(cabin, Vector3(0.0, 2.18, -0.75), Vector3(11.6, 0.05, 0.05), rail_mat)

	# Scrolling 3D Academy City Elevated Skyline outside the train window!
	track_scroller = Node3D.new()
	scene_root.add_child(track_scroller)
	var glass_mat := ScenicKit.make_curtain_wall("4d96b5", "dce8ee", "ffe29c", 1.2 if time_id == "night" else (0.65 if time_id == "evening" else 0.16))
	var concrete_mat := CC0.make_pbr_material("arch_panel", Color("dce3e8"), Vector3.ONE * 0.25, 0.78)
	var catenary_mat := StandardMaterial3D.new()
	catenary_mat.albedo_color = Color("526c7a")
	catenary_mat.metallic = 0.45

	# Overhead track masts rushing past close to the window
	for i in range(18):
		var x := -80.0 + float(i) * 16.0
		_add_box(track_scroller, Vector3(x, -2.0, -4.8), Vector3(0.32, 12.0, 0.32), catenary_mat)
		_add_box(track_scroller, Vector3(x, 3.8, -3.4), Vector3(0.26, 0.22, 3.2), catenary_mat)

	# Multi-depth Academy City skyscrapers & iconic rotating wind turbines
	var rng := RandomNumberGenerator.new()
	rng.seed = 23007
	for i in range(26):
		var x := -110.0 + float(i) * 14.5
		var z := rng.randf_range(-24.0, -68.0)
		var w := rng.randf_range(8.5, 16.0)
		var h := rng.randf_range(22.0, 56.0)
		_add_box(track_scroller, Vector3(x, h * 0.5 - 12.0, z), Vector3(w, h, w), glass_mat if i % 3 != 0 else concrete_mat)
		if i % 5 == 0:
			var turb_x := x + 6.0
			var turb_z := z - 12.0
			_add_box(track_scroller, Vector3(turb_x, 10.0, turb_z), Vector3(1.1, 34.0, 1.1), wall_mat)
			var rotor := Node3D.new()
			rotor.position = Vector3(turb_x, 27.0, turb_z + 1.0)
			track_scroller.add_child(rotor)
			for b in range(3):
				var piv := Node3D.new()
				piv.rotation.z = float(b) * TAU / 3.0
				rotor.add_child(piv)
				_add_box(piv, Vector3(0.0, 6.2, 0.0), Vector3(0.55, 12.4, 0.14), wall_mat)
			rotor_nodes.append(rotor)

	cabin_cam = Camera3D.new()
	# 独立车厢视口的镜头在渲染帧更新，不需要物理插值。
	cabin_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cabin_cam.fov = 62.0
	cabin_cam.far = 260.0
	cabin_cam.position = Vector3(0.0, 1.52, 0.95)
	scene_root.add_child(cabin_cam)
	cabin_cam.look_at(Vector3(1.4, 1.58, -12.0), Vector3.UP)
	cabin_cam.current = true

func _process(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	if is_instance_valid(track_scroller):
		track_scroller.position.x = -elapsed * 42.0
	for r in rotor_nodes:
		if is_instance_valid(r):
			r.rotation.z += delta * 1.1
	if is_instance_valid(cabin_cam):
		# Subtle gentle monorail sway
		cabin_cam.position.y = 1.52 + sin(elapsed * 9.5) * 0.012
	var t := clampf(elapsed / maxf(duration, 0.01), 0.0, 1.0)
	if is_instance_valid(progress_bar):
		progress_bar.value = t * 100.0
	if t >= 0.72 and is_instance_valid(status_label):
		status_label.text = "即将进站，准备下车……"
	if t >= 1.0:
		finished = true
		if on_complete.is_valid():
			on_complete.call()
		queue_free()
