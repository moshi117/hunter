extends "res://world/open_district_base.gd"

const Registry := preload("res://world/world_registry.gd")
const Scenic := preload("res://world/scenic_kit.gd")
const City := preload("res://world/city_props.gd")
const Surfaces := preload("res://world/city_surfaces.gd")
const Storefront := preload("res://world/d7_bookstore.gd")

const Residences := preload("res://world/housing_manager.gd")
const Appointments := preload("res://world/appointments.gd")
const Calendar := preload("res://world/city_calendar.gd")
const REST_HOST := "shokuhou_misaki"
const WORKSHOP_HOME := "d18_workshop_flat"
const WORKSHOP_DOOR := Vector3(-27, 0, 77)

const COURT := 3.60
const BRIDGE := 7.55
const REST_EYE_OFFSET := Vector3(0.0, 1.18, 0.12)
var rest_camera: Camera3D
var rest_avatar_visible := true

func _configure_district() -> void:
	district_id = 18
	district_name = "第十八学区 · 综合实验校舍群"
	district_short = "第十八学区（实验校舍）"
	district_subtitle = "钟楼中庭 · 玻璃实验连廊"
	spawn_point = Vector3(0, 0.06, 70)
	rng.seed = 18018

func _build_environment() -> void:
	world_env_node = WorldEnvironment.new()
	world_env_node.environment = Environment.new()
	add_child(world_env_node)
	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	add_child(sun_light)
	Registry.apply_time_atmosphere(world_env_node, sun_light, "day", CC0)

func _build_world_geometry() -> void:
	var paving := Surfaces.pbr("paver", Color("fff4e4"), 0.31)
	var porcelain := Surfaces.pbr("concrete", Color("eae7dd"), 0.23)
	var stone := material("e5d4bc", 0.83)
	var brick := material("ad7267", 0.87)
	var roof := material("476d74", 0.63, 0.12)
	var grass := CC0.make_pbr_material("grass", Color("8cb698"), Vector3.ONE * 0.24, 0.88)
	var glass := Scenic.make_curtain_wall("6398b3", "e8e6df", "f2d498", 0.16)
	var side := world_half_extent * 2.0
	solid_box(Vector3(0, -0.33, 0), Vector3(side, 0.66, side), paving, false)
	for x: float in [-63, 63]:
		part(art, x, 0.018, 4, 38, 0.036, 120, grass, false)
	for x: float in [-22, 22]:
		part(art, x, 0.017, 78, 26, 0.032, 26, grass, false)

	# Campus slope from the station promenade into the raised clock court.
	solid_box(Vector3(0, (COURT - 0.10) * 0.5, -9), Vector3(80, COURT + 0.10, 72), porcelain)
	for x: float in [-13, 13]:
		add_ramp(Vector3(x, 0, 55), Vector3(x, COURT, 27), 8.0, paving)
		City.place(art, "arcade_arch", Vector3(x, COURT, 21), 0.0, Vector3(1.40, 1, 1))
		for z: float in [38, 59, 72]:
			City.place(art, "lamp", Vector3(x * 1.43, 0, z))
	for x: float in [-29, 29]:
		City.railing(art, colliders, Vector3(x, COURT, 27.03), 17.8)
		for z: float in [-26, 0, 18]:
			City.place(art, "flowerbed", Vector3(x, COURT, z), PI * 0.5, Vector3(2.0, 1, 1.05))
	for z: float in [-33, -13, 8]:
		City.railing(art, colliders, Vector3(-40.04, COURT, z), 17.6, PI * 0.5)
		City.railing(art, colliders, Vector3(40.04, COURT, z), 17.6, PI * 0.5)
	for x: float in [-20, 20]:
		Scenic.add_scenic_tree(art, Vector3(x, COURT, 17), "sakura", 1.10)
		Scenic.add_scenic_tree(art, Vector3(x, COURT, -15), "emerald", 1.17)
	part(art, 0, COURT + 0.011, 3.8, 12.0, 0.022, 42.0, paving, false)
	var timber := Surfaces.pbr("wood", Color("f0d3b1"), 0.31)
	for x: float in [-23.5, 23.5]:
		part(art, x, COURT + 0.013, 2.9, 17.0, 0.026, 22.0, timber, false)
		Scenic.add_plaza_cafe_cluster(art, Vector3(x - 4.0, COURT + 0.024, 2.6))
		Scenic.add_plaza_cafe_cluster(art, Vector3(x + 4.0, COURT + 0.024, 7.8))
		City.place(art, "hedge", Vector3(x, COURT + 0.024, 13.8), 0, Vector3(3.4, 1, 1))
	City.span(art, "arcade_arch", Vector3(0, COURT, -26), 23.0)
	Scenic.add_scenic_fountain(art, colliders, Vector3(0, COURT, 9), 4.5)

	for sign_x: float in [-1, 1]:
		var x := sign_x * 41.0
		_teaching_wing(Vector3(x, 0, -66), 25, 17, brick, porcelain, roof, true)
		_teaching_wing(Vector3(sign_x * 70, 0, -20), 24, 18, brick, porcelain, roof)
		_teaching_wing(Vector3(sign_x * 71, 0, 48), 28, 16, brick, porcelain, roof)
		add_ramp(Vector3(sign_x * 32, COURT, 3), Vector3(sign_x * 32, BRIDGE, -29), 6.2, paving)
		solid_box(Vector3(sign_x * 32, BRIDGE - 0.18, -36), Vector3(6.2, 0.36, 14), porcelain)
		City.railing(art, colliders, Vector3(sign_x * 35.1, BRIDGE, -36), 14, PI * 0.5)
		for z: float in [49, 66]:
			Scenic.add_scenic_tree(art, Vector3(sign_x * 29, 0, z), "sakura", 1.16)
			City.place(art, "sheltered_bench", Vector3(sign_x * 24, 0, z), PI * 0.5 * sign_x)
		for z: float in [-50, -39]:
			Scenic.add_scenic_tree(art, Vector3(x - sign_x * 7.3, 0, z), "emerald", 1.12)
			City.place(art, "lamp", Vector3(x + sign_x * 7.3, 0, z), PI * 0.5 * sign_x)
		City.place(art, "bike_rack", Vector3(sign_x * 7.8, 0, 85.0))
		City.place(art, "hedge", Vector3(sign_x * 18.0, 0.0, 88), 0.0, Vector3(2.2,1,1))
		var water := Scenic.make_water_material("7da9ad", "3c777f")
		part(art, sign_x * 21.5, COURT + 0.018, -4.5, 8.0, 0.036, 2.9, water, false)
		for z: float in [-6.08, -2.92]:
			part(art, sign_x * 21.5, COURT + 0.13, z, 8.2, 0.26, 0.22, stone, false)

	# Usable bridge deck and an independent ground-level passage below.
	solid_box(Vector3(0, BRIDGE - 0.18, -41.5), Vector3(70, 0.36, 5.1), porcelain)
	City.span(art, "bridge_truss", Vector3(0, BRIDGE, -41.5), 70.0, 0.0, 1.10)
	City.collider(colliders, Vector3(0, BRIDGE + 3.32, -41.5), Vector3(70, 0.22, 5.1))
	for z: float in [-44.02, -38.98]:
		City.collider(colliders, Vector3(0, BRIDGE + 0.56, z), Vector3(70, 1.12, 0.13))
	for x: float in [-25, 25]:
		solid_box(Vector3(x, COURT + 1.91, -43.1), Vector3(0.73, 3.82, 0.85), stone)
	_clock_tower(brick, porcelain, roof)
	_build_workshop_residence(brick, porcelain, roof)
	var glass_tint := material("5d8792")
	for x: float in [-95, 95]:
		Scenic.add_anime_tower(art, colliders, Vector3(x, 0, -74), 19, 19, 31, glass, porcelain)
		Scenic.add_anime_tower(art, colliders, Vector3(x, 0, 9), 18, 20, 18, glass, glass_tint)
	Scenic.add_horizon_skyline(art, 184, 24, glass, porcelain, "9fcbd4", 0.74)

func _teaching_wing(at: Vector3, width: float, depth: float, brick: Material, porcelain: Material, roof: Material, lab_display: bool = false) -> void:
	if lab_display:
		# 保留教学楼碰撞边界，底层临街三米让给玻璃后的陈列进深。
		const BAY_WIDTH := 11.6
		const RECESS := 2.85
		const DISPLAY_HEIGHT := 3.58
		var frontage := depth * 0.5
		City.collider(colliders, at + Vector3(0, 4.18, 0), Vector3(width, 8.36, depth))
		piece(art, at + Vector3(0, (8.36 + DISPLAY_HEIGHT) * 0.5, 0), Vector3(width, 8.36 - DISPLAY_HEIGHT, depth), brick)
		piece(art, at + Vector3(0, DISPLAY_HEIGHT * 0.5, -RECESS * 0.5), Vector3(width, DISPLAY_HEIGHT, depth - RECESS), brick)
		var pier_width := (width - BAY_WIDTH) * 0.5
		for side: float in [-1, 1]:
			piece(art, at + Vector3(side * (BAY_WIDTH + pier_width) * 0.5, DISPLAY_HEIGHT * 0.5, frontage - RECESS * 0.5),
				Vector3(pier_width, DISPLAY_HEIGHT, RECESS), brick)
		var lab := node_at(art, at + Vector3(0, 0.02, frontage + 0.13))
		lab.name = "LabStorefrontWest" if at.x < 0.0 else "LabStorefrontEast"
		Storefront.build(lab, self, BAY_WIDTH, porcelain, "实验器材陈列室", true)
	else:
		solid_box(at + Vector3(0, 4.18, 0), Vector3(width, 8.36, depth), brick, true)
	for floor_index in 2:
		var y := 0.10 + floor_index * 4.16
		if not lab_display or floor_index != 0:
			City.span(art, "campus_bay", at + Vector3(0, y, depth * 0.5 + 0.11), width)
		City.span(art, "campus_bay", at + Vector3(0, y, -depth * 0.5 - 0.11), width, PI)
		for lhs: float in [-1,1]:
			City.span(art, "campus_bay", at + Vector3(lhs * (width * 0.5 + 0.11), y, 0), depth, lhs * PI * 0.5)
	part(art, at.x, 8.46, at.z, width + 0.83, 0.28, depth + 0.86, porcelain, false)
	part(art, at.x, 8.76, at.z, width - 0.42, 0.38, depth - 0.42, roof, false)
	for x: float in [-1, 1]:
		part(art, at.x + x * (width * 0.5 - 0.48), 9.01, at.z, 0.25, 0.46, depth - 0.7, porcelain, false)

func _clock_tower(brick: Material, stone: Material, roof: Material) -> void:
	var xz := Vector3(0, 0, -55)
	solid_box(xz + Vector3.UP * 7.8, Vector3(9.0, 15.6, 8.0), brick)
	for h: float in [4.18, 8.37, 12.56]:
		for yaw: float in [0, PI*0.5, PI, -PI*0.5]:
			var face := Vector3(0, h, 4.66 if absf(sin(yaw)) > 0.5 else 4.11).rotated(Vector3.UP, yaw)
			City.span(art, "campus_bay", xz + face, 8.1, yaw)
	part(art, 0, 15.73, -55, 9.65, 0.37, 8.7, stone, false)
	for yaw: float in [0, PI*0.5, PI, -PI*0.5]:
		var face := Vector3(0, 14.1, 4.95 if absf(sin(yaw)) > 0.5 else 4.4).rotated(Vector3.UP, yaw)
		City.place(art, "clockface", xz + face, yaw)
	var crown := CylinderMesh.new()
	crown.top_radius = 0.65
	crown.bottom_radius = 5.50
	crown.height = 5.4
	crown.radial_segments = 8
	var spire := MeshInstance3D.new()
	spire.mesh = crown
	spire.material_override = roof
	spire.position = xz + Vector3.UP * 18.55
	spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(spire)
	part(art, 0, 22.2, -55, 0.18, 2.1, 0.18, stone, false)
	add_word(art, "综合实验校舍群", Vector3(0, 5.04, -50.59), 0.39, "fff1da")

func _build_workshop_residence(brick: Material, trim: Material, roof: Material) -> void:
	var facade := WORKSHOP_DOOR + Vector3(0, 0, -1.15)
	_teaching_wing(facade - Vector3(0, 0, 5.8), 17.0, 11.6, brick, trim, roof)
	part(art, facade.x, 1.38, facade.z + 0.20, 1.84, 2.74, 0.14, roof, false)
	part(art, facade.x, 2.82, facade.z + 0.37, 3.35, 0.18, 1.64, trim, false)
	part(art, facade.x + 0.54, 1.22, facade.z + 0.31, 0.12, 0.23, 0.07, trim, false)
	add_word(art, "坡道工作间公寓", facade + Vector3(0, 3.35, 0.21), 0.24, "fff4d8")

func _visit_workshop() -> void:
	if not GameSession.city_life_unlocked():
		hub.show_toast("完成首日交接后，可来了解这套住宅。")
		return
	GameSession.visit_home(Residences.property(WORKSHOP_HOME), WORKSHOP_DOOR + Vector3(0, 0.05, 1.45))

func _build_east_rest_corner() -> void:
	var layout: Dictionary = Appointments.contact(REST_HOST)["public_rest"]
	var outcome := Appointments.meeting_outcome(GameSession.appointments, REST_HOST)
	var center := Appointments.position(layout)
	var title: String = layout["name"]
	var sign_text: String = outcome.get("rest_notice", layout["notice"])
	var details: String = outcome.get("rest_details", layout["details"])

	var props := Node3D.new()
	props.name = "EastRestCorner"
	art.add_child(props)
	var solids := Node3D.new()
	solids.name = "EastRestSolids"
	colliders.add_child(solids)
	var wood := Surfaces.pbr("wood", Color("f3dabb"), 0.42)
	piece(props, center + Vector3(0, 0.014, -0.68), Vector3(8.8, 0.028, 6.35), wood, "box", false)

	# 两把前排长椅靠两侧，留出直行道。转向后的碰撞沿用同一个角度。
	var west := center + Vector3(-2.42, 0.028, -0.72)
	var east := center + Vector3(2.65, 0.028, -0.72)
	var sheltered := center + Vector3(0, 0.028, -2.98)
	var east_yaw := deg_to_rad(float(outcome.get("rest_bench_yaw", 0.0)))
	_rest_bench(props, solids, west, 0.0)
	_rest_bench(props, solids, east, east_yaw)
	City.place(props, "sheltered_bench", sheltered)
	City.collider(solids, center + Vector3(0, 0.34, -2.94), Vector3(2.45, 0.68, 0.70))
	City.railing(props, solids, center + Vector3(4.05, 0.028, -1.33), 2.7, PI * 0.5)
	var flowers := center + Vector3(3.05, 0.028, 1.56)
	City.place(props, "flowerbed", flowers, 0.0, Vector3(0.63, 0.68, 0.73))
	City.collider(solids, flowers + Vector3.UP * 0.10, Vector3(1.50, 0.20, 0.61))

	var board := center + Vector3(-3.12, 1.32, 1.54)
	var trim := material("497477", 0.67)
	piece(props, board - Vector3.UP * 0.61, Vector3(0.09, 1.42, 0.09), trim, "box", false)
	piece(props, board, Vector3(1.58, 0.83, 0.11), trim, "box", false)
	piece(props, board + Vector3(0, -0.05, 0.063), Vector3(1.47, 0.61, 0.012), material("f6eee0"), "box", false)
	City.collider(solids, board - Vector3.UP * 0.61, Vector3(0.10, 1.42, 0.10))
	City.collider(solids, board, Vector3(1.58, 0.83, 0.12))
	var heading := add_word(props, title, board + Vector3(0, 0.32, 0.075), 0.096, "f2fffa")
	heading.outline_size = 0
	var notice := add_word(props, sign_text, board + Vector3(0, -0.04, 0.073), 0.114, "254448")
	notice.name = "RestNotice"
	notice.outline_size = 0
	City.flush(props)

	var entry := center + Vector3(0, 0, 2.12)
	# 复用街区交互提示，无须额外布置发光踏板。
	var seats: Array[Dictionary] = [
		{"label": "左侧长椅", "pos": west, "yaw": 0.0, "line": "左侧长椅面向公共步道，能看见从东站散步过来的人。"},
		{"label": "东侧长椅", "pos": east, "yaw": east_yaw,
			"line": "挡风窗把步道的声音隔远了一点。" if not is_zero_approx(east_yaw) else "东侧长椅朝向步道，前面有一块花坛。"},
		{"label": "棚下长椅", "pos": sheltered, "yaw": 0.0, "line": "棚下这排靠后，抬眼可以看见两条分开的步道。"},
	]
	portals.append({"pos": entry, "label": title, "prompt": "休息角 · 看告示或选座",
		"callback": _open_east_rest.bind(title, details, seats, layout["wait_minutes"])})
	hub.add_static_poi(entry, "daily", title)

func _open_east_rest(title: String, details: String, seats: Array[Dictionary], durations: Array) -> void:
	if not GameSession.city_life_unlocked():
		hub.open_notice(title, details, "现场告示")
		return
	var options: Array[Dictionary] = []
	for seat: Dictionary in seats:
		options.append({"label": seat["label"]})
	rest_avatar_visible = puppet.visible
	var dialogue: Control = hub.open_ambient_interaction(title, details, options, _select_rest_seat.bind(seats, durations))
	if is_instance_valid(dialogue):
		dialogue.closed.connect(_leave_rest_view)

func _select_rest_seat(index: int, seats: Array[Dictionary], durations: Array) -> Dictionary:
	var seat: Dictionary = seats[index]
	var heading := Vector3.BACK.rotated(Vector3.UP, float(seat["yaw"]))
	if not is_instance_valid(rest_camera):
		rest_camera = Camera3D.new()
		rest_camera.name = "EastRestView"
		rest_camera.near = 0.085
		rest_camera.far = camera.far
		rest_camera.fov = 63.0
		add_child(rest_camera)
	rest_camera.position = seat["pos"] + REST_EYE_OFFSET.rotated(Vector3.UP, float(seat["yaw"]))
	rest_camera.look_at(rest_camera.global_position + heading * 6.0 + Vector3.UP * 0.13)
	# 单独用座位视角取景。角色站位与碰撞体保留给探索模式。
	puppet.hide()
	rest_camera.make_current()

	var calendar := GameSession.city_calendar
	var next := calendar.minutes_until_next_slot()
	var limit := (Calendar.MAX_DAY - calendar.day_offset) * Calendar.MINUTES_PER_DAY + Calendar.MINUTES_PER_DAY - 1 - calendar.minute
	var options: Array[Dictionary] = []
	for duration: Variant in durations:
		options.append({"label": "小憩 %d 分钟" % int(duration), "disabled": int(duration) > limit})
	var minute := calendar.minute + next
	var day := mini(calendar.day_offset + floori(float(minute) / Calendar.MINUTES_PER_DAY), Calendar.MAX_DAY)
	options.append({"label": "等到 %s %s" % [Calendar.date_label(day), Calendar.clock_label(minute % Calendar.MINUTES_PER_DAY)],
		"disabled": next > limit})
	options.append({"label": "离开座位"})
	return {"turn": {"line": "%s\n现在是 %s。" % [seat["line"], calendar.label()], "options": options,
		"choose": func(choice: int) -> Dictionary:
			if choice > durations.size():
				return {}
			return GameSession.wait_at_public_rest(int(durations[choice]) if choice < durations.size() else next)
	}}

func _leave_rest_view() -> void:
	if not is_instance_valid(rest_camera):
		return
	camera.make_current()
	puppet.visible = rest_avatar_visible

func _rest_bench(props: Node3D, solids: Node3D, at: Vector3, yaw: float) -> void:
	City.place(props, "bench", at, yaw)
	var center := at + Vector3(0, 0.36, 0.0)
	City.collider(solids, center, Vector3(2.35, 0.72, 0.68), yaw)

func _populate_open_world() -> void:
	var label := "坡道工作间公寓"
	var prompt := "回家 · " + label if GameSession.housing.owns(WORKSHOP_HOME) else "看房 · " + label
	add_portal(WORKSHOP_DOOR, label, prompt, _visit_workshop, "d9ad75")
	_build_east_rest_corner()
	add_rail_station_kiosk(Vector3(0, 0, 84), "十八区东站")
	hub.add_anchor("d18_station", "东站前庭", Vector3(-5.0, 0, 73), true)
	hub.add_anchor("d18_clock", "钟楼中庭", Vector3(0, COURT, -19))
	hub.add_anchor("d18_bridge", "高空实验廊桥", Vector3(-8, BRIDGE, -41.5))
	hub.add_patrol_drone(Vector3(-20, 0, -32), 23, 15, 13, 0.36, 0.4)
	hub.add_patrol_drone(Vector3(23, 0, 47), 24, 16, 12, 0.29, 2.0)
	hub.add_cleaning_bot(Vector3(-12, 0, 65), Vector3(12, 0, 65), 1.34, 0.4)
