extends Node3D

const PlayerScene = preload("res://act/player.tscn")
const PlayerScript = preload("res://act/fighter.gd")
const Opponent = preload("res://act/opponent.gd")
const LockOn = preload("res://act/lock_on_controller.gd")
const ChaseCamera = preload("res://act/chase_camera.gd")
const Sound = preload("res://act/sound.gd")
const Fx = preload("res://act/impact_fx.gd")
const DamageNumbersScript = preload("res://act/damage_numbers.gd")
const StyleBook = preload("res://act/moves.gd")
const UI = preload("res://interface.gd")
const DisplaySettingsPanel = preload("res://display_settings_panel.gd")
const RebindPanel = preload("res://rebind_panel.gd")
const AiSettingsPanel = preload("res://world/ai_settings_panel.gd")
const CC0 = preload("res://world/cc0_materials.gd")
const OpenWorldHub = preload("res://world/open_world_hub.gd")
const RegistryBase := preload("res://world/world_registry.gd")
const CityProps := preload("res://world/city_props.gd")

var district_id := 15
var district_name := "第十五学区 · 钻石商业广场"
var district_short := "第十五学区（傍晚）"
var district_subtitle := "大霸星祭筹备期  ·  开放漫游"
var spawn_point := Vector3(0.0, 0.08, 12.0)
var station_point := Vector3(0.0, 0.0, 18.0)
var world_half_extent := 95.0

var art: Node3D
var colliders: Node3D
var world_env_node: WorldEnvironment
var sun_light: DirectionalLight3D
var puppet: CharacterBody3D
var pivot: Node3D
var camera: Camera3D
var sound: Node3D
var effects: Node3D
var damage_numbers: CanvasLayer
var hub: Node
var font: SystemFont
var panels: Control
var detail_label: Label
var footer_hint: Label
var footer_plate: Panel
var prompt_panel: Panel
var prompt_label: Label
var menu_layer: Control
var settings_sub_layer: Control
var settings_panel: Control
var rebind_panel: Control
var ai_settings_panel: Control

var meshes := {}
var colors := {}
var rng := RandomNumberGenerator.new()
var yaw := 0.0
var pitch := 0.30
var elapsed := 0.0
var shake := 0.0
var manual_camera := false
var override_control := false

var lock_controller := LockOn.new()
var combat_opponents: Array[CharacterBody3D] = []
var combat_zones: Array[Dictionary] = []
var active_zone: Dictionary = {}
var combat_active := false
var hit_count := 0
var hit_clock := 0.0
var combat_message_time := 0.0
var perfect_dodge_active := false
var perfect_dodge_timer := 0.0
var terrain_trace := PhysicsRayQueryParameters3D.new()
var portals: Array[Dictionary] = []

var combat_hud: Control
var combat_objective_label: Label
var combat_target_label: Label
var combat_target_bar: ProgressBar
var combat_hp_bar: ProgressBar
var combat_hp_label: Label
var combat_style_label: Label
var combat_combo_label: Label
var combat_flash_label: Label
var combat_follow_label: Label

func _ready() -> void:
	_configure_district()
	world_half_extent = float(RegistryBase.get_district(district_id)["half_extent"])
	GameSession.current_open_district = district_id
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	terrain_trace.collision_mask = 1
	art = Node3D.new()
	art.name = "DistrictMeshes"
	add_child(art)
	colliders = Node3D.new()
	colliders.name = "DistrictColliders"
	add_child(colliders)

	_build_environment()
	_build_world_geometry()
	_build_perimeter_walls()
	_make_player()
	_make_interface()
	_populate_open_world()
	_apply_pending_spawn()
	_batch_static_meshes()
	CityProps.flush(art)

func _apply_pending_spawn() -> void:
	if GameSession.pending_open_world_pos.is_finite():
		puppet.global_position = GameSession.pending_open_world_pos
		GameSession.pending_open_world_pos = Vector3.INF
		puppet.reset_physics_interpolation()
		update_camera(0.0, true)

func _exit_tree() -> void:
	if perfect_dodge_active:
		perfect_dodge_active = false
		Engine.time_scale = 1.0

func _configure_district() -> void:
	pass

func _build_environment() -> void:
	pass

func _build_world_geometry() -> void:
	pass

func _populate_open_world() -> void:
	pass

func material(hex: String, rough: float = 0.8, metal: float = 0.0, flame: float = 0.0) -> StandardMaterial3D:
	var id := "%s:%s:%s:%s" % [hex, rough, metal, flame]
	if not colors.has(id):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(hex)
		mat.roughness = rough
		mat.metallic = metal
		if flame > 0.0:
			mat.emission_enabled = true
			mat.emission = Color(hex)
			mat.emission_energy_multiplier = flame
		colors[id] = mat
	return colors[id]

func primitive(form: String) -> PrimitiveMesh:
	if not meshes.has(form):
		var mesh: PrimitiveMesh
		match form:
			"sphere":
				var sphere := SphereMesh.new()
				sphere.radius = 0.5
				sphere.height = 1.0
				sphere.radial_segments = 16
				sphere.rings = 8
				mesh = sphere
			"column", "cone":
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.0 if form == "cone" else 0.5
				cyl.bottom_radius = 0.5
				cyl.height = 1.0
				cyl.radial_segments = 10
				cyl.rings = 1
				mesh = cyl
			_:
				mesh = BoxMesh.new()
		meshes[form] = mesh
	return meshes[form]

func piece(parent: Node3D, point: Vector3, dimensions: Vector3, mat: Material, form: String = "box", shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = primitive(form)
	node.position = point
	node.scale = dimensions
	node.material_override = mat
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func part(parent: Node3D, x: float, y: float, z: float, w: float, h: float, d: float, mat: Material, shadow: bool = true) -> MeshInstance3D:
	return piece(parent, Vector3(x, y, z), Vector3(w, h, d), mat, "box", shadow)

func solid_box(center: Vector3, size: Vector3, mat: Material, shadow: bool = true, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.rotation = rot
	if mat is StandardMaterial3D and is_instance_valid(mat.albedo_texture):
		var texture_path: String = mat.albedo_texture.resource_path
		if texture_path.ends_with("/warehouse_catwalk_metal.png"):
			body.set_meta("footstep_surface", "metal")
		elif texture_path.ends_with("/anime_park_grass.png"):
			body.set_meta("footstep_surface", "grass")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	colliders.add_child(body)

	var mesh := piece(art, center, size, mat, "box", shadow)
	mesh.rotation = rot
	return body

func add_ramp(start_pos: Vector3, end_pos: Vector3, width: float, mat: Material) -> void:
	var delta := end_pos - start_pos
	var horiz := Vector2(delta.x, delta.z).length()
	var length := delta.length()
	var mid := (start_pos + end_pos) * 0.5 - Vector3(0.0, 0.14, 0.0)
	var yaw_angle := atan2(delta.x, delta.z)
	var pitch_angle := -atan2(delta.y, maxf(horiz, 0.01))
	solid_box(mid, Vector3(width, 0.28, length + 0.4), mat, true, Vector3(pitch_angle, yaw_angle, 0.0))

func add_word(parent: Node3D, caption: String, p: Vector3, width: float, hex: String) -> Label3D:
	var text := Label3D.new()
	text.font = font
	text.text = caption
	text.font_size = 76
	text.pixel_size = width / 76.0
	text.outline_size = 4
	text.modulate = Color(hex)
	text.position = p
	parent.add_child(text)
	return text

func add_wind_turbine(pos: Vector3, tower_h: float = 34.0, speed: float = 0.72) -> void:
	var tower_mat := material("e4ecf0", 0.52, 0.18)
	var accent_mat := material("5da8a2", 0.45, 0.25)
	piece(art, pos + Vector3(0.0, tower_h * 0.5, 0.0), Vector3(1.45, tower_h, 1.45), tower_mat, "column", false)
	piece(art, pos + Vector3(0.0, 0.65, 0.0), Vector3(2.8, 1.3, 2.8), accent_mat, "column", false)
	var nacelle := part(art, pos.x, pos.y + tower_h + 0.4, pos.z, 1.5, 1.5, 3.1, tower_mat, false)
	nacelle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var rotor := Node3D.new()
	rotor.name = "WindRotor"
	rotor.position = pos + Vector3(0.0, tower_h + 0.4, 1.75)
	add_child(rotor)
	piece(rotor, Vector3.ZERO, Vector3(1.15, 1.15, 1.15), accent_mat, "sphere", false)
	var blade_len := tower_h * 0.42
	for i in range(3):
		var pivot_b := Node3D.new()
		pivot_b.rotation.z = i * TAU / 3.0
		rotor.add_child(pivot_b)
		part(pivot_b, 0.0, blade_len * 0.5, 0.0, 0.65, blade_len, 0.16, tower_mat, false)
	if is_instance_valid(hub):
		hub.register_rotor(rotor, speed)

func add_rail_station_kiosk(pos: Vector3, station_title: String) -> void:
	station_point = pos
	CityProps.place(art, "station_shelter", pos)
	CityProps.collider(colliders, pos + Vector3(0, 3.26, 0), Vector3(6.12, 0.22, 3.12))
	CityProps.collider(colliders, pos + Vector3(0, 1.45, -1.22), Vector3(5.64, 2.40, 0.15))
	add_word(art, station_title, pos + Vector3(0, 3.77, 1.1), 0.28, "ddf7ef")
	if is_instance_valid(hub):
		hub.add_static_poi(pos, "station", station_title)

func add_portal(pos: Vector3, label_text: String, prompt_text: String, callback: Callable, accent_hex: String = "7ce8cc") -> void:
	var pad := piece(art, pos + Vector3(0.0, 0.06, 0.0), Vector3(3.2, 0.12, 3.2), material(accent_hex, 0.35, 0.1, 0.75), "box", false)
	var lbl := add_word(art, label_text, pos + Vector3(0.0, 2.2, 0.0), 0.28, "e6fff4")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	portals.append({"pos": pos, "label": label_text, "prompt": prompt_text, "callback": callback, "pad": pad})
	if is_instance_valid(hub):
		hub.add_static_poi(pos, "portal", label_text)

func add_combat_zone(zone_id: String, title: String, center: Vector3, size: Vector3, bounds: Rect2, specs: Array[Dictionary]) -> void:
	var trigger := Area3D.new()
	trigger.name = "CombatZone_" + zone_id
	trigger.collision_layer = 0
	trigger.collision_mask = 2
	trigger.monitoring = true
	trigger.monitorable = false
	trigger.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	trigger.add_child(shape)
	add_child(trigger)

	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(size.x, 0.04, size.z)
	pad.mesh = pm
	pad.position = Vector3(center.x, center.y - size.y * 0.5 + 0.04, center.z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.56, 0.40, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("ff8e6b")
	mat.emission_energy_multiplier = 0.55
	pad.material_override = mat
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = title
	lbl.font_size = 34
	lbl.pixel_size = 0.0052
	lbl.outline_size = 4
	lbl.modulate = Color("ffd5c4")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 2.0, 0.0)
	pad.add_child(lbl)

	combat_zones.append({
		"id": zone_id,
		"title": title,
		"trigger": trigger,
		"marker": pad,
		"bounds": bounds,
		"specs": specs,
		"rearm": false,
	})
	if is_instance_valid(hub):
		hub.add_static_poi(center, "combat", title)

func _build_perimeter_walls() -> void:
	var e := world_half_extent + 1.0
	var span := world_half_extent * 2.0 + 4.0
	for spec in [
		[Vector3(0.0, 3.0, -e), Vector3(span, 8.0, 1.5)],
		[Vector3(0.0, 3.0, e), Vector3(span, 8.0, 1.5)],
		[Vector3(-e, 3.0, 0.0), Vector3(1.5, 8.0, span)],
		[Vector3(e, 3.0, 0.0), Vector3(1.5, 8.0, span)],
	]:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = spec[0]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[1]
		shape.shape = box
		body.add_child(shape)
		colliders.add_child(body)

func _batch_static_meshes() -> void:
	var batches := {}
	for child in art.get_children():
		if child is MeshInstance3D:
			var m := child as MeshInstance3D
			if m.scale.x > 16.0 or m.scale.z > 16.0 or m.material_override == null:
				continue
			var tile := Vector2i(floori(m.global_position.x / 24.0), floori(m.global_position.z / 24.0))
			var key := "%s/%s/%s/%s" % [tile, m.mesh.get_instance_id(), m.material_override.get_instance_id(), m.cast_shadow]
			if not batches.has(key):
				batches[key] = []
			batches[key].append(m)
	for copies: Array in batches.values():
		if copies.size() < 4:
			continue
		var ref: MeshInstance3D = copies[0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ref.mesh
		mm.instance_count = copies.size()
		var inst := MultiMeshInstance3D.new()
		inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		inst.multimesh = mm
		inst.material_override = ref.material_override
		inst.cast_shadow = ref.cast_shadow
		art.add_child(inst)
		for i in range(copies.size()):
			mm.set_instance_transform(i, copies[i].global_transform)
			copies[i].free()

func _make_player() -> void:
	puppet = PlayerScene.instantiate() as CharacterBody3D
	puppet.dark_outfit_override = 0
	puppet.allow_roam_traversal = true
	puppet.set_mode(PlayerScript.Mode.ROAM)
	puppet.position = spawn_point
	puppet.swing_hit.connect(_resolve_swing)
	puppet.dashed.connect(_dash_effect)
	puppet.hit_taken.connect(_player_hit)
	puppet.move_started.connect(show_combat_message)
	puppet.input_hint.connect(show_combat_message)
	add_child(puppet)
	puppet.reset_physics_interpolation()

	sound = Sound.new()
	add_child(sound)
	effects = Fx.new()
	add_child(effects)
	damage_numbers = DamageNumbersScript.new()
	add_child(damage_numbers)

	pivot = Node3D.new()
	pivot.position = puppet.position + Vector3(0.0, 1.07, 0.0)
	add_child(pivot)
	camera = ChaseCamera.new()
	add_child(camera)
	lock_controller.configure(puppet, camera, combat_opponents)
	update_camera(1.0, true)

func _make_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panels = Control.new()
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(panels)

	UI.glass_button(panels, "百科 B", Rect2(998, 24, 80, 32), func() -> void:
		if is_instance_valid(hub) and not combat_active and not hub.is_modal_open():
			hub.rpg.open_bonds(puppet)
	)
	UI.glass_button(panels, "地图 M", Rect2(1086, 24, 80, 32), func() -> void:
		if is_instance_valid(hub) and not combat_active:
			hub.open_map(puppet)
	)
	UI.glass_button(panels, "菜单 Esc", Rect2(1174, 24, 80, 32), func() -> void:
		open_district_menu()
	)

	footer_plate = UI.glass(panels, Rect2(26, 658, 690, 32), false, 16)
	footer_hint = UI.label(footer_plate, "", Rect2(13, 0, 664, 32), 12)
	prompt_panel = UI.interaction_prompt(panels)
	prompt_label = UI.porcelain_label(prompt_panel, "", Rect2(13, 0, 414, 42), 15)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	hub = OpenWorldHub.new()
	add_child(hub)
	hub.setup(self, panels, district_id, district_short, 0.72)
	detail_label = hub.atmosphere_label
	hub.register_atmosphere(world_env_node, sun_light)
	refresh_hints()

func refresh_hints() -> void:
	if not is_instance_valid(footer_hint):
		return
	var ic: Node = GameSession.input
	if combat_active:
		footer_hint.text = "%s 轻击　%s 重击　%s 锁定　%s 闪避　%s 跳跃　%s 流派" % [
			ic.get_action_hint("attack_light"),
			ic.get_action_hint("attack_heavy", "", true),
			ic.get_action_hint("lock_on", "", true),
			ic.get_action_hint("dash", "", true),
			ic.get_action_hint("jump", "", true),
			ic.get_style_hint(),
		]
	else:
		footer_hint.text = "%s 移动　%s 奔跑 / 空中爆发　%s 跳跃　B 百科　%s 地图/电车　右键转镜头　%s 菜单" % [
			ic.get_move_hint(),
			ic.get_action_hint("dash", "", true),
			ic.get_action_hint("jump", "", true),
			ic.get_action_hint("open_map", "", true),
			ic.get_action_hint("pause", "", true),
		]

func _build_combat_hud(title_text: String) -> void:
	_destroy_combat_hud()
	combat_hud = Control.new()
	combat_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panels.add_child(combat_hud)

	var top := UI.panel(combat_hud, Rect2(436, 24, 408, 92), Color("0d1822eb"), Color("ff9f7688"))
	UI.label(top, title_text, Rect2(16, 10, 210, 24), 16, UI.AMBER)
	combat_objective_label = UI.label(top, "", Rect2(226, 10, 166, 24), 14, UI.TEXT)
	combat_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combat_target_label = UI.label(top, "", Rect2(16, 38, 376, 22), 14, UI.MUTED)
	combat_target_bar = ProgressBar.new()
	combat_target_bar.position = Vector2(452, 92)
	combat_target_bar.size = Vector2(376, 10)
	combat_target_bar.show_percentage = false
	combat_target_bar.add_theme_stylebox_override("background", UI.style(Color("243542"), Color("243542"), 4, 0, 0.0))
	combat_target_bar.add_theme_stylebox_override("fill", UI.style(UI.AMBER, UI.AMBER, 4, 0, 0.0))
	combat_hud.add_child(combat_target_bar)
	combat_target_bar.hide()

	var self_card := UI.panel(combat_hud, Rect2(24, 558, 290, 96), Color("0d1822eb"), Color("7ce8cc66"))
	UI.label(self_card, "久世律", Rect2(16, 10, 100, 24), 16, UI.TEXT)
	combat_hp_label = UI.label(self_card, "", Rect2(150, 10, 124, 24), 13, UI.MUTED)
	combat_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combat_hp_bar = ProgressBar.new()
	combat_hp_bar.position = Vector2(40, 600)
	combat_hp_bar.size = Vector2(258, 13)
	combat_hp_bar.show_percentage = false
	combat_hp_bar.add_theme_stylebox_override("background", UI.style(Color("243542"), Color("243542"), 4, 0, 0.0))
	combat_hp_bar.add_theme_stylebox_override("fill", UI.style(UI.MINT, UI.MINT, 4, 0, 0.0))
	combat_hud.add_child(combat_hp_bar)
	combat_style_label = UI.label(self_card, "", Rect2(16, 62, 140, 22), 14, UI.MINT)
	combat_combo_label = UI.label(self_card, "", Rect2(160, 62, 114, 22), 13, UI.MUTED)
	combat_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	combat_flash_label = UI.label(combat_hud, "", Rect2(416, 560, 448, 34), 20, UI.AMBER)
	combat_flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combat_follow_label = UI.label(combat_hud, "", Rect2(416, 598, 448, 26), 15, UI.MINT)
	combat_follow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _destroy_combat_hud() -> void:
	if is_instance_valid(combat_hud):
		combat_hud.queue_free()
		combat_hud = null

func show_combat_message(text: String) -> void:
	if is_instance_valid(combat_flash_label):
		combat_flash_label.text = text
		combat_message_time = 1.3

func _start_zone_combat(zone: Dictionary) -> void:
	if combat_active:
		return
	combat_active = true
	GameSession.audio.set_combat(self, true)
	active_zone = zone
	hit_count = 0
	hit_clock = 0.0
	puppet.health = puppet.MAX_HEALTH
	puppet.sprint_held = false
	puppet.set_mode(PlayerScript.Mode.COMBAT)
	var marker: MeshInstance3D = zone["marker"]
	if is_instance_valid(marker):
		marker.hide()

	var bounds: Rect2 = zone["bounds"]
	for spec in zone["specs"]:
		if spec.has("street_role"):
			var pooled: CharacterBody3D = hub.street_spar
			if not pooled.attack_landed.is_connected(_enemy_strike):
				pooled.attack_landed.connect(_enemy_strike)
				pooled.defeated.connect(_enemy_down)
			pooled.activate(spec["pos"], spec["heading"], spec["health"], spec["street_role"], puppet, bounds, str(spec.get("custom_name", "")))
			combat_opponents.append(pooled)
			continue
		var guard := Opponent.new()
		guard.position = spec["pos"]
		guard.behavior = int(spec["behavior"])
		guard.custom_max_health = int(spec.get("health", 0))
		guard.heading = spec.get("heading", Vector3.BACK)
		guard.destination = puppet
		guard.engaged = true
		guard.fall_y_threshold = -4.0
		guard.configure_bounds(true, bounds)
		guard.attack_landed.connect(_enemy_strike)
		guard.defeated.connect(_enemy_down)
		add_child(guard)
		guard.reset_physics_interpolation()
		combat_opponents.append(guard)

	lock_controller.configure(puppet, camera, combat_opponents)
	lock_controller.set_lock(null)
	_build_combat_hud(str(zone["title"]))
	refresh_hints()
	show_combat_message(str(zone["title"]) + " 开始")

func _end_zone_combat(cleared: bool) -> void:
	if not combat_active:
		return
	combat_active = false
	GameSession.audio.set_combat(self, false)
	var street_spar := str(active_zone.get("id", "")) == "street_event"
	var is_ambush := str(active_zone.get("id", "")) == "hostile_ambush"
	var pooled_fight := street_spar or is_ambush
	if not active_zone.is_empty():
		active_zone["rearm"] = true
		var marker: MeshInstance3D = active_zone.get("marker", null)
		if is_instance_valid(marker):
			marker.show()
	active_zone = {}
	if perfect_dodge_active:
		perfect_dodge_active = false
		Engine.time_scale = 1.0
	lock_controller.set_lock(null)
	for g in combat_opponents:
		if is_instance_valid(g):
			if pooled_fight:
				hub.street_spar.recycle()
			else:
				g.queue_free()
	combat_opponents.clear()
	lock_controller.targets = combat_opponents
	_destroy_combat_hud()
	if is_ambush and is_instance_valid(hub) and is_instance_valid(hub.hostility):
		hub.hostility.finish_ambush(cleared, puppet)
	puppet.controls_enabled = true
	puppet.health = puppet.MAX_HEALTH
	puppet.set_mode(PlayerScript.Mode.ROAM)
	refresh_hints()
	if is_instance_valid(hub):
		if street_spar:
			hub.street_events.finish_spar(cleared)
		elif not is_ambush:
			hub.show_toast("街头切磋完成 · 已恢复开放漫游" if cleared else "切磋中止 · 已恢复状态")

func start_street_spar(location: Vector3, title: String, health: int, role: String) -> bool:
	if combat_active:
		return false
	var facing := puppet.global_position - location
	facing.y = 0.0
	_start_zone_combat({
		"id": "street_event", "title": title, "marker": null,
		"bounds": Rect2(Vector2(location.x, location.z) - Vector2(3, 3), Vector2(6, 6)),
		"specs": [{"pos": location + Vector3.UP * 0.06, "behavior": Opponent.STRIKER,
			"heading": facing.normalized() if facing.length_squared() > 0.01 else Vector3.BACK, "health": health, "street_role": role}],
	})
	return true

func start_hostile_ambush(location: Vector3, title: String, health: int, role: String, enemy_name: String = "") -> bool:
	if combat_active:
		return false
	var facing := puppet.global_position - location
	facing.y = 0.0
	var half := world_half_extent - 4.0
	_start_zone_combat({
		"id": "hostile_ambush", "title": title, "marker": null,
		"bounds": Rect2(-half, -half, half * 2.0, half * 2.0),
		"specs": [{"pos": location + Vector3.UP * 0.06, "behavior": Opponent.STRIKER,
			"heading": facing.normalized() if facing.length_squared() > 0.01 else Vector3.BACK, "health": health, "street_role": role, "custom_name": enemy_name}],
	})
	return combat_active

func cancel_street_spar() -> void:
	if str(active_zone.get("id", "")) == "street_event":
		_end_zone_combat(false)

func _active_enemy_count() -> int:
	var n := 0
	for g in combat_opponents:
		if is_instance_valid(g) and g.active:
			n += 1
	return n

func _terrain_blocks(from: Vector3, to: Vector3) -> bool:
	terrain_trace.from = from + Vector3.UP * 0.87
	terrain_trace.to = to + Vector3.UP * 0.87
	return not get_world_3d().direct_space_state.intersect_ray(terrain_trace).is_empty()

func _resolve_swing(move: Dictionary, direction: Vector3) -> void:
	if not combat_active:
		return
	var center := puppet.global_position
	var hit := 0
	for guard in combat_opponents:
		if not is_instance_valid(guard) or not guard.active:
			continue
		var offset := guard.global_position - center
		if absf(offset.y) > 1.65:
			continue
		offset.y = 0.0
		var dist := offset.length()
		if dist <= float(move["reach"]) and (dist < 0.48 or direction.dot(offset.normalized()) >= float(move["arc"])):
			if _terrain_blocks(center, guard.global_position):
				continue
			var hit_move := move
			if puppet.perfect_counter_ready:
				puppet.perfect_counter_ready = false
				hit_move = move.duplicate(true)
				hit_move["damage"] = int(round(float(move["damage"]) * 1.4))
				hit_move["posture"] = float(move.get("posture", 16.0)) + 25.0
			var hp_pre: int = guard.health
			guard.hurt(hit_move, direction)
			sound.play_impact_outcome(guard.last_hit_outcome, guard.global_position + Vector3.UP)
			var dealt: int = maxi(0, hp_pre - guard.health)
			hit += 1
			effects.pulse(guard.global_position + Vector3.UP, "contact", 0.40 if float(move["push"]) > 2.0 else 0.24)
			if is_instance_valid(damage_numbers):
				damage_numbers.spawn(guard.global_position + Vector3.UP * 1.45, "-%d" % dealt, "break" if float(move["push"]) > 2.0 else "normal")
	if hit > 0:
		if move.get("jump_cancel", false):
			puppet.offer_jump_cancel()
		hit_count += hit
		hit_clock = 1.6
		puppet.hitstop = float(move["stop"])
		shake = 0.12 if float(move["push"]) > 2.0 else 0.06
		if is_instance_valid(camera) and float(move["push"]) > 2.0:
			camera.kick_fov(3.0)
		sound.play_effect("heavy" if shake > 0.10 else "light", center + direction)
	effects.slash(center, direction, float(move["reach"]), hit > 0)

func _enemy_strike(guard: CharacterBody3D, damage: int) -> void:
	if not combat_active or not is_instance_valid(guard):
		return
	if not guard.warns_at(puppet.global_position) or _terrain_blocks(guard.global_position, puppet.global_position):
		return
	var offset := puppet.global_position - guard.global_position
	offset.y = 0.0
	if not puppet.take_damage(damage, offset.normalized()) and puppet.is_evading():
		puppet.perfect_counter_ready = true
		if not override_control:
			perfect_dodge_active = true
			perfect_dodge_timer = 0.24
			Engine.time_scale = 0.38
		GameSession.audio.play_perfect_dodge()
		if is_instance_valid(camera):
			camera.kick_fov(-4.8)
		if is_instance_valid(damage_numbers):
			damage_numbers.spawn(puppet.global_position + Vector3.UP * 1.6, "极限闪避！", "perfect")
		show_combat_message("闪避成功")

func _player_hit(damage: int) -> void:
	if not combat_active:
		return
	shake = 0.13
	hit_count = 0
	sound.play_effect("hurt", puppet.global_position)
	if is_instance_valid(damage_numbers):
		damage_numbers.spawn(puppet.global_position + Vector3.UP * 1.45, "-%d" % damage, "hurt")
	if puppet.health <= 0:
		_end_zone_combat(false)

func _enemy_down(guard: CharacterBody3D) -> void:
	if not combat_active:
		return
	lock_controller.on_target_defeated(guard)
	if _active_enemy_count() == 0:
		_end_zone_combat(true)

func _dash_effect(direction: Vector3, airborne: bool) -> void:
	sound.play_effect("air", puppet.global_position)
	if combat_active:
		show_combat_message("空气爆发" if airborne else "闪避")
	for i in range(4 if airborne else 2):
		var trail := puppet.global_position - direction * i * 0.38
		trail.y += 0.8 - i * 0.082
		effects.pulse(trail, "air" if airborne else "dash", 0.44 - i * 0.078)

func open_district_menu() -> void:
	if is_instance_valid(menu_layer):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer = UI.curtain(panels)
	var card := UI.panel(menu_layer, Rect2(420, 100, 440, 520))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "开放学区菜单", Rect2(28, 22, 384, 42), 28)
	var resume_btn := UI.button(card, "继续探索", Rect2(28, 82, 384, 46), close_district_menu, true)
	var save_m := UI.button(card, "存档 / 读档", Rect2(28, 140, 384, 46), func() -> void:
		if is_instance_valid(hub):
			hub.open_save_panel(puppet, func() -> void:
				if is_instance_valid(menu_layer) and is_instance_valid(resume_btn):
					resume_btn.grab_focus()
			)
	)
	var encyc_m := UI.button(card, "学园人物百科 (B)", Rect2(28, 198, 384, 46), func() -> void:
		close_district_menu()
		if is_instance_valid(hub) and not combat_active:
			hub.rpg.open_bonds(puppet)
	)
	var map_btn := UI.button(card, "地图与跨区电车 (M)", Rect2(28, 256, 384, 46), func() -> void:
		close_district_menu()
		if is_instance_valid(hub) and not combat_active:
			hub.open_map(puppet)
	)
	var model_m := UI.button(card, "角色图鉴", Rect2(28, 314, 384, 46), func() -> void:
		close_district_menu()
		GameSession.open_model_viewer(scene_file_path)
	)
	var sys_m := UI.button(card, "系统设置", Rect2(28, 372, 384, 46), open_settings_sub_menu)
	var main_m := UI.button(card, "返回主菜单", Rect2(28, 430, 384, 46), func() -> void:
		close_district_menu()
		GameSession.change(GameSession.SHELL)
	)
	var items := [resume_btn, save_m, encyc_m, map_btn, model_m, sys_m, main_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	resume_btn.grab_focus()

func open_settings_sub_menu() -> void:
	if is_instance_valid(settings_sub_layer):
		return
	settings_sub_layer = UI.curtain(panels)
	var card := UI.panel(settings_sub_layer, Rect2(410, 148, 460, 424))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "系统设置", Rect2(28, 20, 404, 42), 28)
	var disp_m := UI.button(card, "画面与音频设置", Rect2(28, 82, 404, 44), func() -> void:
		if not is_instance_valid(settings_panel):
			settings_panel = DisplaySettingsPanel.new()
			settings_panel.closed.connect(func() -> void:
				settings_panel = null
			)
			panels.add_child(settings_panel)
	, true)
	var rebind_m := UI.button(card, "按键设置", Rect2(28, 136, 404, 44), func() -> void:
		if not is_instance_valid(rebind_panel):
			rebind_panel = RebindPanel.open_in(panels, func() -> void:
				rebind_panel = null
			)
	)
	var ai_m := UI.button(card, "AI 接口设置", Rect2(28, 190, 404, 44), func() -> void:
		if not is_instance_valid(ai_settings_panel):
			ai_settings_panel = AiSettingsPanel.open_in(panels, func() -> void:
				ai_settings_panel = null
			)
	)
	var full_m := UI.button(card, "切换全屏", Rect2(28, 244, 404, 44), GameSession.toggle_fullscreen)
	var settings := GameSession.display_settings
	var mode_m := UI.button(card, settings.dialogue_mode_label(), Rect2(28, 298, 404, 44), settings.toggle_dialogue_presentation)
	mode_m.pressed.connect(func() -> void: mode_m.text = settings.dialogue_mode_label())
	var back_m := UI.button(card, "返回", Rect2(28, 356, 404, 44), close_settings_sub_menu)
	var items := [disp_m, rebind_m, ai_m, full_m, mode_m, back_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	disp_m.grab_focus()

func close_settings_sub_menu() -> void:
	if is_instance_valid(settings_sub_layer):
		settings_sub_layer.queue_free()
		settings_sub_layer = null

func close_district_menu() -> void:
	close_settings_sub_menu()
	if is_instance_valid(settings_panel):
		settings_panel.close()
		settings_panel = null
	if is_instance_valid(menu_layer):
		menu_layer.queue_free()
		menu_layer = null

func _nearby_portal() -> Dictionary:
	for p in portals:
		if puppet.global_position.distance_to(p["pos"]) < 3.4:
			return p
	return {}

func _near_station() -> bool:
	return puppet.global_position.distance_to(station_point) < 4.8

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(hub):
		hub.note_input(event)
		if hub.handle_walkman_input(event):
			get_viewport().set_input_as_handled()
			return
		if hub.handle_street_dialogue_input(event):
			get_viewport().set_input_as_handled()
			return
		if hub.rpg.handle_input(event, puppet, not combat_active and not is_instance_valid(menu_layer) and not hub.is_map_open() and not is_instance_valid(hub.save_panel) and not is_instance_valid(ai_settings_panel)):
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(rebind_panel) or is_instance_valid(ai_settings_panel) or (is_instance_valid(hub) and is_instance_valid(hub.save_panel)):
		return
	if is_instance_valid(settings_panel):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			settings_panel.close()
			settings_panel = null
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(settings_sub_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close_settings_sub_menu()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		var blocked_ui: bool = is_instance_valid(menu_layer) or (is_instance_valid(hub) and bool(hub.is_modal_open()))
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed and not blocked_ui else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_instance_valid(menu_layer):
		yaw = wrapf(yaw - event.relative.x * 0.004, -PI, PI)
		pitch = clampf(pitch + event.relative.y * 0.0024, 0.18, 0.88)

	if event.is_action_pressed("toggle_fullscreen"):
		GameSession.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(hub) and hub.is_map_open():
		if event.is_action_pressed("open_map") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			hub.close_map()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(menu_layer):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close_district_menu()
			get_viewport().set_input_as_handled()
		return

	if not combat_active and event.is_action_pressed("open_map"):
		if is_instance_valid(hub):
			hub.open_map(puppet)
		get_viewport().set_input_as_handled()
		return

	if combat_active:
		if event.is_action_pressed("attack_light"):
			puppet.request_attack(false)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("attack_heavy"):
			puppet.request_attack(true)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("lock_on"):
			lock_controller.toggle_lock(yaw)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("cycle_lock"):
			lock_controller.cycle_lock(yaw)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("dash"):
			puppet.request_dash()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("jump"):
			puppet.request_jump()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("style_unarmed"):
			puppet.switch_style(0)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("style_staff"):
			puppet.switch_style(1)
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("jump"):
		puppet.request_jump()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dash") and not puppet.is_on_floor():
		puppet.request_dash()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		var trial_node: Node3D = hub.nearby_trial_start(puppet.global_position) if is_instance_valid(hub) else null
		var portal := _nearby_portal()
		if is_instance_valid(trial_node):
			trial_node.start_trial()
		elif not portal.is_empty():
			var cb: Callable = portal["callback"]
			if cb.is_valid():
				cb.call()
		elif _near_station() and is_instance_valid(hub):
			hub.open_map(puppet)
		elif is_instance_valid(hub):
			hub.interact_street(puppet)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("open_model_viewer"):
		GameSession.open_model_viewer(scene_file_path)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			open_district_menu()
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(puppet) or not is_instance_valid(camera):
		return
	camera.sample_collision(puppet.global_position + Vector3.UP * 1.25, yaw, pitch)
	var blocked_ui: bool = is_instance_valid(menu_layer) or (is_instance_valid(hub) and bool(hub.is_modal_open()))
	if blocked_ui:
		puppet.desire = Vector3.ZERO
		puppet.sprint_held = false
	elif not override_control:
		var move_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		puppet.desire = Vector3(move_vec.x, 0.0, move_vec.y).rotated(Vector3.UP, yaw)
		puppet.sprint_held = Input.is_action_pressed("dash") and not combat_active

	if not combat_active and not blocked_ui:
		if is_instance_valid(hub):
			hub.physics_tick(puppet, sound, camera, _delta)
		for zone in combat_zones:
			var trig: Area3D = zone["trigger"]
			if not is_instance_valid(trig):
				continue
			var inside := trig.overlaps_body(puppet)
			if bool(zone["rearm"]):
				if not inside:
					zone["rearm"] = false
			elif inside:
				_start_zone_combat(zone)
				break

	if combat_active:
		var preparing := false
		for guard in combat_opponents:
			if is_instance_valid(guard) and guard.active and guard.engaged and guard.prep > 0.0:
				preparing = true
		for guard in combat_opponents:
			if is_instance_valid(guard):
				guard.can_start = guard.engaged and (not preparing or guard.prep > 0.0)

	if puppet.global_position.y < -12.0:
		puppet.recover_platform(spawn_point)

func update_camera(delta: float, snap: bool = false) -> void:
	var fighter_origin := puppet.global_position if snap else puppet.get_global_transform_interpolated().origin
	var anchor := fighter_origin + Vector3.UP * 1.25
	var focus := anchor
	if combat_active:
		var cam_track := lock_controller.update_camera_tracking(
			anchor, fighter_origin, yaw, delta, snap,
			Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or manual_camera, true
		)
		yaw = cam_track["yaw"]
		focus = cam_track["focus"]
	shake = maxf(0.0, shake - delta * 1.9)
	camera.follow(anchor, focus, yaw, pitch, shake, delta)
	if is_instance_valid(hub):
		hub.update_street_camera(camera, fighter_origin, focus, delta)

func _process(delta: float) -> void:
	elapsed += delta
	if perfect_dodge_active:
		var real_dt := delta / maxf(Engine.time_scale, 0.05)
		perfect_dodge_timer = maxf(0.0, perfect_dodge_timer - real_dt)
		if perfect_dodge_timer <= 0.0:
			perfect_dodge_active = false
			Engine.time_scale = 1.0
	var cam_vec := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	manual_camera = cam_vec.length_squared() > 0.01
	var blocked_ui: bool = is_instance_valid(menu_layer) or (is_instance_valid(hub) and bool(hub.is_modal_open()))
	if not blocked_ui and cam_vec.length_squared() > 0.0:
		yaw = wrapf(yaw - cam_vec.x * 2.5 * delta, -PI, PI)
		pitch = clampf(pitch + cam_vec.y * 1.45 * delta, 0.18, 0.88)
	update_camera(delta)
	pivot.position = puppet.position + Vector3(0.0, 1.07, 0.0)
	pivot.rotation.y = yaw

	if is_instance_valid(hub):
		hub.tick(delta, puppet.global_position, yaw, sound, camera, not blocked_ui and not combat_active)

	if combat_active and is_instance_valid(combat_hud):
		hit_clock = maxf(0.0, hit_clock - delta)
		combat_message_time = maxf(0.0, combat_message_time - delta)
		if hit_clock == 0.0:
			hit_count = 0
		if combat_message_time == 0.0 and is_instance_valid(combat_flash_label):
			combat_flash_label.text = ""
		combat_objective_label.text = "剩余目标 %d 名" % _active_enemy_count()
		combat_hp_bar.max_value = puppet.MAX_HEALTH
		combat_hp_bar.value = puppet.health
		combat_hp_label.text = "%d / %d" % [puppet.health, puppet.MAX_HEALTH]
		combat_style_label.text = "流派  " + StyleBook.STYLES[puppet.style]
		combat_combo_label.text = ("命中 %d 连" % hit_count) if hit_count > 0 else "开放切磋"
		combat_follow_label.text = puppet.follow_up_hint()
		var cur_lock := lock_controller.locked
		combat_target_bar.visible = is_instance_valid(cur_lock)
		if is_instance_valid(cur_lock):
			combat_target_label.text = "锁定  /  " + cur_lock.get_display_name()
			combat_target_bar.max_value = cur_lock.maximum
			combat_target_bar.value = cur_lock.health
		else:
			combat_target_label.text = "%s  锁定目标" % GameSession.input.get_action_hint("lock_on", "", true)

	var prompt_text := ""
	if not combat_active and not blocked_ui:
		var portal := _nearby_portal()
		var near_trial: Node3D = hub.nearby_trial_start(puppet.global_position)
		if is_instance_valid(near_trial):
			prompt_text = "开启限时试跑 · " + str(near_trial.trial_title)
		elif not portal.is_empty():
			prompt_text = str(portal["prompt"])
		elif _near_station():
			prompt_text = "电车换乘与锚点"
		else:
			prompt_text = hub.street_prompt(puppet.global_position)
	var key_hint: String = GameSession.input.get_action_hint("interact", "", true) if not prompt_text.is_empty() else ""
	hub.update_exploration_ui(delta, puppet.desire.length_squared() > 0.01 or manual_camera, footer_plate, prompt_panel, prompt_label, prompt_text, key_hint)
