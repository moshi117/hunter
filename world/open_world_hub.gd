extends Node

const UI = preload("res://interface.gd")
const MinimapWidget = preload("res://world/minimap_widget.gd")
const RailTransitOverlay = preload("res://world/rail_transit_overlay.gd")

signal fast_traveled(anchor_id: String, target_pos: Vector3)

const OPEN_DISTRICTS := [
	{
		"id": 7,
		"code": "07",
		"name": "第七学区 · 二日站与风车公园",
		"short": "第七学区（昼）",
		"station": "二日站",
		"scene": "res://district.tscn",
		"desc": "多层级核心学区：主街商业道、高架人行连廊、学舍之园外墙广场与西区风车公园。",
	},
	{
		"id": 15,
		"code": "15",
		"name": "第十五学区 · 钻石商业广场",
		"short": "第十五学区（傍晚）",
		"station": "钻石广场站",
		"scene": "res://world/district_15.tscn",
		"desc": "黄昏商业与媒体中心：双层露天商业环廊、钻石塔广场、屋顶跳跃平台与街头演练场。",
	},
	{
		"id": 11,
		"code": "11",
		"name": "第十一学区 · 夜间物流港",
		"short": "第十一学区（夜）",
		"station": "物流港站",
		"scene": "res://world/district_11.tscn",
		"desc": "夜间货运集散区：大型集装箱堆场、高架起重栈道、夜间巡逻切磋场与仓库区直达入口。",
	},
]

var district_id := 7
var district_title := "第七学区"
var world_root: Node3D
var ui_parent: Control
var font: SystemFont

var anchors: Array[Dictionary] = []
var collectibles: Array[Dictionary] = []
var static_pois: Array[Dictionary] = []
var rotors: Array[Dictionary] = []

var minimap: Control
var explore_pill: Panel
var explore_label: Label
var toast_panel: Panel
var toast_label: Label
var toast_timer := 0.0
var map_layer: Control
var transit_in_progress := false
var _beacon_clock := 0.0
var _radar_clock := 0.0

func setup(parent_world: Node3D, hud_root: Control, dist_id: int, dist_short: String, world_scale_px: float = 0.82) -> void:
	world_root = parent_world
	ui_parent = hud_root
	district_id = dist_id
	district_title = dist_short
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])

	minimap = MinimapWidget.new()
	minimap.configure(Rect2(1108, 126, 152, 164), world_scale_px, dist_short)
	ui_parent.add_child(minimap)

	explore_pill = UI.panel(ui_parent, Rect2(1108, 296, 152, 34), Color("0d1c27df"), Color("7ce8cc66"))
	explore_label = UI.label(explore_pill, "探索 0 / 0", Rect2(8, 3, 136, 26), 13, UI.MINT)
	explore_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	toast_panel = UI.panel(ui_parent, Rect2(430, 126, 420, 44), Color("0c1c28ee"), Color("7ef5c6aa"))
	toast_label = UI.label(toast_panel, "", Rect2(16, 4, 388, 34), 16, UI.MINT)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.hide()

func register_rotor(node: Node3D, speed: float = 0.72) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rotors.append({"node": node, "speed": speed})

func add_static_poi(pos: Vector3, kind: String, label_text: String) -> void:
	static_pois.append({"pos": pos, "kind": kind, "label": label_text})

func add_anchor(anchor_id: String, title: String, pos: Vector3, start_unlocked: bool = false) -> void:
	if start_unlocked:
		GameSession.unlock_anchor(anchor_id)
	var unlocked: bool = GameSession.is_anchor_unlocked(anchor_id)
	var root := Node3D.new()
	root.name = "Anchor_" + anchor_id
	root.position = pos
	world_root.add_child(root)

	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.52
	cyl.bottom_radius = 0.66
	cyl.height = 0.24
	base.mesh = cyl
	base.position = Vector3(0.0, 0.12, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("3a515d")
	base_mat.roughness = 0.55
	base_mat.metallic = 0.35
	base.material_override = base_mat
	root.add_child(base)

	var spire := MeshInstance3D.new()
	var spire_mesh := BoxMesh.new()
	spire_mesh.size = Vector3(0.28, 2.35, 0.28)
	spire.mesh = spire_mesh
	spire.position = Vector3(0.0, 1.35, 0.0)
	var spire_mat := StandardMaterial3D.new()
	spire_mat.albedo_color = Color("dce8ec")
	spire_mat.roughness = 0.42
	spire_mat.metallic = 0.28
	spire.material_override = spire_mat
	root.add_child(spire)

	var crystal := MeshInstance3D.new()
	var crystal_mesh := BoxMesh.new()
	crystal_mesh.size = Vector3(0.42, 0.42, 0.42)
	crystal.mesh = crystal_mesh
	crystal.position = Vector3(0.0, 2.88, 0.0)
	crystal.rotation = Vector3(0.6, 0.4, 0.6)
	crystal.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color("7ef5c6") if unlocked else Color("9db2be")
	glow_mat.emission_enabled = true
	glow_mat.emission = Color("7ef5c6") if unlocked else Color("7c95a6")
	glow_mat.emission_energy_multiplier = 1.4 if unlocked else 0.35
	crystal.material_override = glow_mat
	crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crystal)

	var beam := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.16
	beam_mesh.bottom_radius = 0.28
	beam_mesh.height = 14.0
	beam.mesh = beam_mesh
	beam.position = Vector3(0.0, 7.2, 0.0)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.48, 0.96, 0.78, 0.16) if unlocked else Color(0.75, 0.85, 0.92, 0.08)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.emission_enabled = true
	beam_mat.emission = Color("7ef5c6") if unlocked else Color("a8bfcc")
	beam_mat.emission_energy_multiplier = 0.65 if unlocked else 0.18
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = ("联络锚点 · " + title) if unlocked else ("未激活锚点 · " + title)
	lbl.font_size = 32
	lbl.pixel_size = 0.0052
	lbl.outline_size = 4
	lbl.modulate = Color("9ef5d4") if unlocked else Color("c9d7de")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 3.55, 0.0)
	root.add_child(lbl)

	anchors.append({
		"id": anchor_id,
		"title": title,
		"pos": pos,
		"spawn": pos + Vector3(0.0, 0.08, 1.85),
		"root": root,
		"crystal": crystal,
		"glow_mat": glow_mat,
		"beam_mat": beam_mat,
		"label": lbl,
	})
	_refresh_explore_counter()

func add_collectible(node_id: String, title: String, pos: Vector3) -> void:
	var collected: bool = GameSession.is_world_node_collected(node_id)
	var root := Node3D.new()
	root.name = "Collectible_" + node_id
	root.position = pos
	root.visible = not collected
	world_root.add_child(root)

	var orb := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.46, 0.46, 0.46)
	orb.mesh = mesh
	orb.position = Vector3(0.0, 1.05, 0.0)
	orb.rotation = Vector3(0.7, 0.5, 0.7)
	orb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ffe078")
	mat.emission_enabled = true
	mat.emission = Color("ffd25a")
	mat.emission_energy_multiplier = 1.6
	orb.material_override = mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(orb)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.44
	torus.outer_radius = 0.52
	ring.mesh = torus
	ring.position = Vector3(0.0, 1.05, 0.0)
	ring.rotation.x = PI * 0.5
	ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("80f0ff")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("72e8ff")
	ring_mat.emission_energy_multiplier = 1.1
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = "情报终端 · " + title
	lbl.font_size = 28
	lbl.pixel_size = 0.0046
	lbl.outline_size = 3
	lbl.modulate = Color("ffe799")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 1.95, 0.0)
	root.add_child(lbl)

	collectibles.append({
		"id": node_id,
		"title": title,
		"pos": pos,
		"root": root,
		"orb": orb,
		"ring": ring,
	})
	_refresh_explore_counter()

func _refresh_explore_counter() -> void:
	if not is_instance_valid(explore_label):
		return
	var got := 0
	var total := anchors.size() + collectibles.size()
	for a in anchors:
		if GameSession.is_anchor_unlocked(str(a["id"])):
			got += 1
	for c in collectibles:
		if GameSession.is_world_node_collected(str(c["id"])):
			got += 1
	explore_label.text = "探索 %d / %d" % [got, total]

func show_toast(msg: String, duration: float = 2.6) -> void:
	if not is_instance_valid(toast_panel) or not is_instance_valid(toast_label):
		return
	toast_label.text = msg
	toast_panel.show()
	toast_timer = duration

func tick(delta: float, player_pos: Vector3, player_yaw: float, sound_node: Node = null) -> void:
	_beacon_clock += delta
	for r in rotors:
		var n: Node3D = r["node"]
		if is_instance_valid(n):
			n.rotation.z += float(r["speed"]) * delta

	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
		if toast_timer <= 0.0 and is_instance_valid(toast_panel):
			toast_panel.hide()

	var pois: Array[Dictionary] = []
	for sp in static_pois:
		pois.append(sp)

	for a in anchors:
		var aid := str(a["id"])
		var crystal: MeshInstance3D = a["crystal"]
		if is_instance_valid(crystal):
			crystal.rotation.y += delta * 1.45
			crystal.position.y = 2.88 + sin(_beacon_clock * 2.4) * 0.10
		var unlocked: bool = GameSession.is_anchor_unlocked(aid)
		if not unlocked and player_pos.distance_to(a["pos"]) < 4.5:
			GameSession.unlock_anchor(aid)
			unlocked = true
			var glow_mat: StandardMaterial3D = a["glow_mat"]
			glow_mat.albedo_color = Color("7ef5c6")
			glow_mat.emission = Color("7ef5c6")
			glow_mat.emission_energy_multiplier = 1.5
			var beam_mat: StandardMaterial3D = a["beam_mat"]
			beam_mat.albedo_color = Color(0.48, 0.96, 0.78, 0.16)
			beam_mat.emission = Color("7ef5c6")
			beam_mat.emission_energy_multiplier = 0.7
			var lbl: Label3D = a["label"]
			lbl.text = "联络锚点 · " + str(a["title"])
			lbl.modulate = Color("9ef5d4")
			if is_instance_valid(sound_node) and sound_node.has_method("play_effect"):
				sound_node.play_effect("air", a["pos"])
			show_toast("已激活联络锚点 · " + str(a["title"]))
			_refresh_explore_counter()
		pois.append({"pos": a["pos"], "kind": "anchor", "unlocked": unlocked})

	for c in collectibles:
		var cid := str(c["id"])
		if GameSession.is_world_node_collected(cid):
			continue
		var orb: MeshInstance3D = c["orb"]
		var ring: MeshInstance3D = c["ring"]
		if is_instance_valid(orb):
			orb.rotation.y += delta * 1.9
			orb.position.y = 1.05 + sin(_beacon_clock * 3.1 + float(cid.hash() % 11)) * 0.14
		if is_instance_valid(ring):
			ring.rotation.z += delta * 1.4
		if player_pos.distance_to(c["pos"]) < 2.4:
			collect_node(cid, sound_node)
		else:
			pois.append({"pos": c["pos"], "kind": "collectible"})

	_radar_clock += delta
	if is_instance_valid(minimap) and _radar_clock >= 0.05:
		_radar_clock = 0.0
		minimap.update_radar(player_pos, player_yaw, pois)

func collect_node(node_id: String, sound_node: Node = null) -> bool:
	if GameSession.is_world_node_collected(node_id):
		return false
	for c in collectibles:
		if str(c["id"]) == node_id:
			GameSession.collect_world_node(node_id)
			var root: Node3D = c["root"]
			if is_instance_valid(root):
				root.hide()
			if is_instance_valid(sound_node) and sound_node.has_method("play_effect"):
				sound_node.play_effect("light", c["pos"])
			show_toast("已回收街头情报 · " + str(c["title"]))
			_refresh_explore_counter()
			return true
	return false

func fast_travel_to(anchor_id: String, player: CharacterBody3D) -> bool:
	if not GameSession.is_anchor_unlocked(anchor_id):
		return false
	for a in anchors:
		if str(a["id"]) == anchor_id:
			var dest: Vector3 = a["spawn"]
			player.global_position = dest
			player.velocity = Vector3.ZERO
			player.reset_physics_interpolation()
			close_map()
			show_toast("已传送至 · " + str(a["title"]))
			fast_traveled.emit(anchor_id, dest)
			return true
	return false

func travel_to_district(target_district_id: int, instant: bool = false) -> bool:
	if transit_in_progress:
		return false
	var target_info := {}
	var current_info := {}
	for d in OPEN_DISTRICTS:
		if int(d["id"]) == target_district_id:
			target_info = d
		if int(d["id"]) == district_id:
			current_info = d
	if target_info.is_empty():
		return false
	if target_district_id == district_id:
		close_map()
		show_toast("当前已在 " + str(target_info["short"]))
		return true
	transit_in_progress = true
	close_map()
	var from_label := str(current_info.get("station", district_title))
	var to_label := "%s %s" % [str(target_info["short"]), str(target_info["station"])]
	var scene_path := str(target_info["scene"])
	GameSession.current_open_district = target_district_id
	var overlay := RailTransitOverlay.new()
	world_root.get_tree().root.add_child(overlay)
	overlay.configure(from_label, to_label, func() -> void:
		GameSession.change(scene_path)
	, instant)
	return true

func is_map_open() -> bool:
	return is_instance_valid(map_layer)

func open_map(player: CharacterBody3D) -> void:
	if is_instance_valid(map_layer) or transit_in_progress:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	map_layer = UI.curtain(ui_parent)
	var card := UI.panel(map_layer, Rect2(118, 68, 1044, 584), Color("0c1824f4"), Color("7be8cc88"))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "学园都市导航  ·  锚点传送与电车换乘", Rect2(30, 20, 680, 38), 25, UI.TEXT)
	UI.label(card, "当前位置：%s   |   同区锚点可瞬时传送，跨学区通过环线电车切换" % district_title, Rect2(30, 62, 920, 24), 14, UI.MUTED)

	# Left column: Current district teleport anchors
	UI.panel(card, Rect2(28, 100, 480, 412), Color("112331cc"), Color("6ca8b044"))
	UI.label(card, "本区联络锚点（靠近自动解锁）", Rect2(46, 114, 440, 26), 16, UI.MINT)
	var first_btn: Button = null
	for i in range(anchors.size()):
		var a: Dictionary = anchors[i]
		var aid := str(a["id"])
		var unlocked := GameSession.is_anchor_unlocked(aid)
		var label_str := ("✦ " + str(a["title"]) + "（点击传送）") if unlocked else ("◇ " + str(a["title"]) + "（未探索）")
		var btn := UI.button(card, label_str, Rect2(46, 152 + i * 64, 444, 52), func() -> void:
			fast_travel_to(aid, player)
		, unlocked and first_btn == null)
		btn.disabled = not unlocked
		if unlocked and first_btn == null:
			first_btn = btn

	# Right column: Cross-district railcar switching
	UI.panel(card, Rect2(528, 100, 488, 412), Color("112331cc"), Color("6ca8b044"))
	UI.label(card, "学区电车环线（选择目的地发车）", Rect2(546, 114, 450, 26), 16, Color("86e4ff"))
	for i in range(OPEN_DISTRICTS.size()):
		var d: Dictionary = OPEN_DISTRICTS[i]
		var did := int(d["id"])
		var is_here := did == district_id
		var title_line := "%s区 · %s%s" % [str(d["code"]), str(d["name"]), "（当前）" if is_here else ""]
		var btn := UI.button(card, title_line, Rect2(546, 152 + i * 112, 452, 50), func() -> void:
			travel_to_district(did)
		, not is_here and first_btn == null)
		btn.disabled = is_here
		if not is_here and first_btn == null:
			first_btn = btn
		var desc_lbl := UI.label(card, str(d["desc"]), Rect2(552, 206 + i * 112, 442, 44), 13, UI.MUTED)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var close_btn := UI.button(card, "关闭导航 (M / Esc)", Rect2(812, 524, 204, 42), close_map)
	if is_instance_valid(first_btn):
		first_btn.grab_focus()
	else:
		close_btn.grab_focus()
	UI.pop_in(card)

func close_map() -> void:
	if is_instance_valid(map_layer):
		map_layer.queue_free()
		map_layer = null
