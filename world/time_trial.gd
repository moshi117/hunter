extends Node3D

signal trial_started(trial_id: String, title: String)
signal trial_progress(passed: int, total: int, time_left: float)
signal trial_finished(trial_id: String, title: String, passed: bool, elapsed_sec: float)

var trial_id := ""
var trial_title := ""
var start_pos := Vector3.ZERO
var ring_points: Array[Vector3] = []
var time_limit := 36.0

var active := false
var suspension := ""
var start_label: Label3D
var current_ring := 0
var time_left := 0.0
var elapsed := 0.0
var start_beacon: Node3D
var ring_nodes: Array[Node3D] = []
var clock := 0.0

func configure(id: String, title: String, origin: Vector3, points: Array[Vector3], limit_sec: float = 36.0) -> void:
	trial_id = id
	trial_title = title
	start_pos = origin
	ring_points = points
	time_limit = limit_sec
	_build_visuals()

func _build_visuals() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])

	start_beacon = Node3D.new()
	start_beacon.position = start_pos
	add_child(start_beacon)

	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.45
	cyl.bottom_radius = 0.62
	cyl.height = 1.35
	ped.mesh = cyl
	ped.position = Vector3(0.0, 0.68, 0.0)
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color("365664")
	ped_mat.metallic = 0.35
	ped_mat.roughness = 0.46
	ped.material_override = ped_mat
	start_beacon.add_child(ped)

	var orb := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.48, 0.48, 0.48)
	orb.mesh = sm
	orb.position = Vector3(0.0, 1.85, 0.0)
	orb.rotation = Vector3(0.6, 0.6, 0.4)
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color("ffcf5c")
	orb_mat.emission_enabled = true
	orb_mat.emission = Color("ffbf47")
	orb_mat.emission_energy_multiplier = 1.45
	orb.material_override = orb_mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	start_beacon.add_child(orb)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = "限时试跑 · " + trial_title
	lbl.font_size = 30
	lbl.pixel_size = 0.0048
	lbl.outline_size = 4
	lbl.modulate = Color("ffe699")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 2.55, 0.0)
	lbl.visibility_range_end = 95.0
	start_beacon.add_child(lbl)
	start_label = lbl

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.45
	ring_mesh.outer_radius = 1.68
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("ffdf6b")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("ffc847")
	ring_mat.emission_energy_multiplier = 1.5

	for i in range(ring_points.size()):
		var rnode := Node3D.new()
		rnode.position = ring_points[i]
		rnode.visible = false
		rnode.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(rnode)
		var mi := MeshInstance3D.new()
		mi.mesh = ring_mesh
		mi.material_override = ring_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rnode.add_child(mi)
		ring_nodes.append(rnode)

func apply_suspension(reason: String) -> void:
	if suspension == reason:
		return
	suspension = reason
	if not suspension.is_empty() and active:
		cancel_trial()
	start_label.text = ("限时试跑 · " + trial_title) if suspension.is_empty() else suspension
	start_label.modulate = Color("ffe699") if suspension.is_empty() else Color("c7d2d9")

func is_player_near_start(player_pos: Vector3) -> bool:
	return suspension.is_empty() and not active and player_pos.distance_to(start_pos) < 3.4

func start_trial() -> void:
	if not suspension.is_empty() or active or ring_points.is_empty():
		return
	active = true
	current_ring = 0
	time_left = time_limit
	elapsed = 0.0
	_sync_rings()
	trial_started.emit(trial_id, trial_title)

func cancel_trial() -> void:
	if not active:
		return
	active = false
	for r in ring_nodes:
		r.hide()
	trial_finished.emit(trial_id, trial_title, false, elapsed)

func _sync_rings() -> void:
	for i in range(ring_nodes.size()):
		var show_it := active and i >= current_ring and i <= current_ring + 1
		ring_nodes[i].visible = show_it
		ring_nodes[i].scale = Vector3.ONE if i == current_ring else Vector3(0.74, 0.74, 0.74)

func get_active_ring_pos() -> Vector3:
	if active and current_ring < ring_points.size():
		return ring_points[current_ring]
	return Vector3.INF

func tick_trial(delta: float, player_pos: Vector3) -> void:
	clock += delta
	if not active:
		return
	elapsed += delta
	time_left = maxf(0.0, time_left - delta)
	if current_ring < ring_nodes.size():
		ring_nodes[current_ring].rotation.y += delta * 2.2
	var target := ring_points[current_ring]
	if player_pos.distance_to(target) < 2.65:
		current_ring += 1
		if current_ring >= ring_points.size():
			active = false
			for r in ring_nodes:
				r.hide()
			GameSession.record_trial_clear(trial_id, elapsed)
			trial_finished.emit(trial_id, trial_title, true, elapsed)
			return
		_sync_rings()
	if time_left <= 0.0:
		active = false
		for r in ring_nodes:
			r.hide()
		trial_finished.emit(trial_id, trial_title, false, elapsed)
		return
	trial_progress.emit(current_ring, ring_points.size(), time_left)
