extends Node

const UI = preload("res://interface.gd")
const CC0 = preload("res://world/cc0_materials.gd")
const WorldRegistry = preload("res://world/world_registry.gd")
const D7RenderLook := preload("res://world/d7_render_look.gd")
const MinimapWidget = preload("res://world/minimap_widget.gd")
const CompassBar = preload("res://world/compass_bar.gd")
const DistrictMapCanvas = preload("res://world/district_map_canvas.gd")
const RailTransitOverlay = preload("res://world/rail_transit_overlay.gd")
const JumpPadScript = preload("res://world/jump_pad.gd")
const AmbientLifeScript = preload("res://world/ambient_life.gd")
const TimeTrialScript = preload("res://world/time_trial.gd")
const ScenicKit = preload("res://world/scenic_kit.gd")
const StreetPopulation = preload("res://world/street_population.gd")
const StreetEvents = preload("res://world/street_events.gd")
const Commissions := preload("res://world/street_commissions.gd")
const Weather = preload("res://world/weather_controller.gd")
const RpgInteractions := preload("res://world/rpg_interactions.gd")
const StreetCatalog := preload("res://world/street_catalog.gd")
const StreetDialogue := preload("res://world/street_dialogue.gd")
const ConversationTopics := preload("res://world/conversation_topics.gd")
const StreetSpar := preload("res://world/street_spar_partner.gd")
const CityLife := preload("res://world/city_life.gd")
const HousingCatalog := preload("res://world/housing_manager.gd")
const CityJournal := preload("res://world/city_journal.gd")
const Appointments := preload("res://world/appointments.gd")
const SampleCase := preload("res://world/sample_case.gd")
const CityCase := preload("res://world/city_case.gd")
const CityStory := preload("res://story_runtime.gd")
const CityLifeDesk := preload("res://world/city_life_desk.tscn")
const CITY_DESK_OFFSET := Vector3(0.0, 0.0, -1.13)
const StreetLens := preload("res://dialogue_camera.gd")
const StreetArt := preload("res://art_library.gd")
const HostilityDirectorScript := preload("res://world/hostility_director.gd")
const SaveLoadPanelScript := preload("res://save_load_panel.gd")

const DRINK_PRICE := 1
const DRINK_HEAL := 32
const DRINKS := [
	["学园柚子汽水", "今日实验，气泡合格"],
	["电解质柠檬水", "本机通过了口渴测试"],
	["薄荷乌龙", "请勿将茶水倒入量筒"],
]

signal fast_traveled(anchor_id: String, target_pos: Vector3)
signal time_of_day_changed(time_id: String)
signal city_case_step_committed(step_id: String)

var district_id := 7
var district_title := "第七学区"
var half_extent := 118.0
var current_time_slot := "day"
var weather: Weather
var rpg: RpgInteractions
var atmosphere_label: Label
var forecast_label: Label
var controls_idle := 0.0
var world_root: Node3D
var ui_parent: Control
var world_env_ref: WorldEnvironment
var sun_ref: DirectionalLight3D
var font: SystemFont

var anchors: Array[Dictionary] = []
var collectibles: Array[Dictionary] = []
var static_pois: Array[Dictionary] = []
var jump_pads: Array[Area3D] = []
var trials: Array[Node3D] = []
var rotors: Array[Dictionary] = []
var ambient_life: Node3D
var street_population: StreetPopulation
var street_events: StreetEvents
var vending_points: Array[Vector3] = []
var street_spar: StreetSpar
var street_dialogue: StreetDialogue
var street_target := Vector3.INF
var street_blend := 0.0
var street_lens: CameraAttributesPractical
var street_camera_ray := PhysicsRayQueryParameters3D.new()
var street_challenge_label: Label

var minimap: Control
var compass: Control
var waypoint_marker: Control
var waypoint_label: Label
var explore_pill: Panel
var explore_label: Label
var point_label: Label
var trial_banner: Panel
var trial_label: Label
var toast_panel: Panel
var toast_label: Label
var toast_timer := 0.0
var _sample_markers: Dictionary = {}
var _sample_pins: Array[Dictionary] = []
var _preferred_case := ""
var _show_appointments := false
var _show_journal := false
var _show_residences := false
var _selected_appointment := ""
var _appointment_minute := -1
var _show_itinerary := false
var map_layer: Control
var save_panel: Control
var hostility: Node
var transit_in_progress := false
var _city_activity_id: String = ""
var _city_marker: Label3D
var _city_readout: Label3D
var _commission_actor: Node3D
var _commission_pin: Dictionary = {}
var _commission_marker: Label3D
var _case_marker: Label3D
var _case_pin: Dictionary = {}
var _case_calendar_day := -1
var _beacon_clock := 0.0
var _radar_clock := 0.0

var tracked_pin_id := ""
var tracked_pin_label := ""
var tracked_pin_pos := Vector3.INF
var _last_player_pos := Vector3.ZERO
var _last_player_yaw := 0.0

func setup(parent_world: Node3D, hud_root: Control, dist_id: int, dist_short: String, world_scale_px: float = 0.82) -> void:
	world_root = parent_world
	ui_parent = hud_root
	district_id = dist_id
	district_title = dist_short
	var reg := WorldRegistry.get_district(dist_id)
	half_extent = float(reg.get("half_extent", 118.0))
	current_time_slot = GameSession.open_world_time_slot if not GameSession.open_world_time_slot.is_empty() else str(reg.get("default_time", "day"))

	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])

	ambient_life = AmbientLifeScript.new()
	ambient_life.name = "AmbientLife"
	world_root.add_child(ambient_life)

	# Top-center horizontal compass bar
	compass = CompassBar.new()
	compass.configure(Rect2(480, 23, 320, 27))
	ui_parent.add_child(compass)

	waypoint_marker = UI.glass(ui_parent, Rect2(1033, 499, 221, 33), true, 16)
	waypoint_label = UI.porcelain_label(waypoint_marker, "", Rect2(12, 0, 197, 33), 12)
	waypoint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waypoint_marker.hide()

	minimap = MinimapWidget.new()
	minimap.configure(Rect2(1113, 544, 139, 139), world_scale_px, "")
	ui_parent.add_child(minimap)

	explore_pill = UI.glass(ui_parent, Rect2(26, 24, 242, 83))
	UI.porcelain_label(explore_pill, dist_short.get_slice("（", 0), Rect2(15, 8, 210, 25), 19)
	atmosphere_label = UI.porcelain_label(explore_pill, "", Rect2(15, 34, 211, 20), 13)
	explore_label = UI.porcelain_label(explore_pill, "探索 0/0", Rect2(15, 56, 118, 19), 12, UI.SOFT_INK)
	point_label = UI.porcelain_label(explore_pill, "", Rect2(98, 56, 129, 19), 12, UI.SOFT_INK)
	point_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_refresh_points()

	trial_banner = UI.glass(ui_parent, Rect2(440, 62, 400, 42), false)
	trial_label = UI.label(trial_banner, "", Rect2(14, 4, 372, 32), 16, Color("ffe38a"))
	trial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trial_banner.hide()
	var challenge := UI.glass(ui_parent, Rect2(440, 62, 400, 37), false, 17)
	street_challenge_label = UI.label(challenge, "", Rect2(12, 1, 376, 35), 15, UI.MINT)
	street_challenge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	challenge.hide()

	toast_panel = UI.glass(ui_parent, Rect2(398, 111, 484, 36))
	toast_label = UI.porcelain_label(toast_panel, "", Rect2(12, 0, 460, 36), 14)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.z_index = 3
	toast_panel.hide()
	_setup_street(reg)
	_refresh_commission_contact()
	_city_activity_id = CityLife.at_district(district_id, GameSession.city_calendar, GameSession.city_completed)
	_setup_city_life_point()
	_refresh_city_case()
	rpg = RpgInteractions.new()
	world_root.add_child(rpg)
	rpg.setup(district_id, ui_parent, street_population)
	rpg.apply_time_slot(current_time_slot)
	hostility = HostilityDirectorScript.new()
	hostility.name = "HostilityDirector"
	world_root.add_child(hostility)
	hostility.configure(world_root, self, district_id)
	rpg.ambush_requested.connect(func(char_id: String, opener: String) -> void:
		hostility.trigger_ambush(char_id, opener)
	)
	if not GameSession.audio.track_changed.is_connected(_on_track_changed):
		GameSession.audio.track_changed.connect(_on_track_changed)
	GameSession.bond_feedback.connect(show_toast)
	GameSession.trade_updated.connect(_refresh_points)

func _setup_street(reg: Dictionary) -> void:
	var street: Dictionary = reg.get("street", {})
	StreetPopulation.warm_cast()
	for portrait: String in StreetArt.STREET_PORTRAITS.values():
		StreetArt.get_portrait_by_name(portrait)
	street_population = StreetPopulation.new()
	street_population.name = "StreetPopulation"
	world_root.add_child(street_population)
	var walkers: Array = street["walkers"]
	var cast: Array = street["walker_cast"]
	for index in walkers.size():
		var route: Array = walkers[index]
		street_population.add_route(_street_point(route[0]), _street_point(route[1]), cast[index % cast.size()])
	for routine: Dictionary in street.get("routines", []):
		var points: Array = routine["route"]
		street_population.add_route(_street_point(points[0]), _street_point(points[1]), routine["role"], 0.0, true, routine)
	for standing: Dictionary in street.get("standers", []):
		var at := _street_point(standing["pos"])
		street_population.add_route(at, at, standing["role"], float(standing["yaw"]), bool(standing.get("chat", true)))
	var sites: Array[Vector3] = []
	for coordinates in street.get("event_sites", []):
		sites.append(_street_point(coordinates))
	street_events = StreetEvents.new()
	street_events.name = "StreetEvents"
	world_root.add_child(street_events)
	street_events.configure(world_root, district_id, str(reg.get("station", "电车站")), sites, ambient_life)
	street_events.discovered.connect(func(title: String) -> void:
		if street_events.current["definition"].get("genre") != "pursuit":
			show_toast("附近突发事件 · " + title)
	)
	street_events.resolved.connect(_resolve_street_event)
	street_events.conversation_requested.connect(_open_street_dialogue)
	street_spar = StreetSpar.new()
	street_spar.behavior = StreetSpar.STRIKER
	world_root.add_child(street_spar)
	street_spar.warm(district_id)
	street_camera_ray.collision_mask = 1
	for vending in street.get("vending", []):
		var origin := _street_point(vending["pos"])
		var yaw := float(vending.get("yaw", 0.0))
		if bool(vending.get("build", false)):
			ScenicKit.add_vending_and_kiosk(world_root, world_root.get_node_or_null("DistrictColliders"), origin, yaw)
		vending_points.append(origin + Vector3(-0.68, 0, 1.15).rotated(Vector3.UP, yaw))

static func _street_point(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

func _refresh_points() -> void:
	point_label.text = "¥%d  ·  %d 点" % [GameSession.trade.credits, GameSession.exploration_points]

func _resolve_street_event(id: String, text: String) -> void:
	if tracked_pin_id == id:
		clear_waypoint()
	if not text.is_empty():
		show_toast(text, 3.4)

func _vending_at(player_pos: Vector3) -> int:
	for index in range(vending_points.size()):
		if player_pos.distance_squared_to(vending_points[index]) < 2.25 * 2.25:
			return index
	return -1

func _setup_city_life_point() -> void:
	if _city_activity_id.is_empty():
		return
	var spec: Dictionary = CityLife.activity(_city_activity_id)
	var location: Vector3 = CityLife.position(spec)
	if GameSession.city_life_unlocked() or not _city_point_title().is_empty():
		var desk: StaticBody3D = CityLifeDesk.instantiate() as StaticBody3D
		desk.position = location + CITY_DESK_OFFSET
		world_root.add_child(desk)
	_city_marker = Label3D.new()
	_city_marker.name = "CityLifeNotice"
	_city_marker.position = location + CITY_DESK_OFFSET + Vector3.UP * 1.42
	_city_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_city_marker.font = font
	_city_marker.font_size = 28
	_city_marker.pixel_size = 0.007
	_city_marker.outline_size = 7
	_city_marker.modulate = Color("fff0ad")
	_city_marker.visibility_range_end = 28.0
	world_root.add_child(_city_marker)
	_city_readout = Label3D.new()
	_city_readout.name = "CityActivityReadout"
	_city_readout.position = location + CITY_DESK_OFFSET + Vector3.UP * 1.12
	_city_readout.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_city_readout.font = font
	_city_readout.font_size = 22
	_city_readout.pixel_size = 0.005
	_city_readout.outline_size = 6
	_city_readout.modulate = Color("cff9ed")
	_city_readout.visibility_range_end = 12.0
	world_root.add_child(_city_readout)
	_refresh_city_life_point()

func _refresh_commission_contact() -> void:
	var point := Commissions.point(GameSession.active_street_commission())
	if not point.is_empty() and int(point["district"]) != district_id:
		point = {}
	if point == _commission_pin:
		return
	_commission_pin = point
	if _commission_pin.is_empty():
		if is_instance_valid(_commission_actor):
			_commission_actor.hide()
			StreetPopulation.player_of(_commission_actor).active = false
			_commission_marker.hide()
		if tracked_pin_id == Commissions.PIN_ID:
			clear_waypoint()
		return
	# 每个学区复用一个已加载的职业模型，交接完成后仅隐藏。
	if not is_instance_valid(_commission_actor):
		_commission_actor = StreetPopulation.make_cast(point["role"], &"Idle")
		world_root.add_child(_commission_actor)
		_commission_marker = Label3D.new()
		_commission_marker.text = "◆ 委托联系人"
		_commission_marker.font = font
		_commission_marker.font_size = 26
		_commission_marker.pixel_size = 0.005
		_commission_marker.outline_size = 6
		_commission_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_commission_marker.modulate = Color("dfb5ff")
		_commission_marker.visibility_range_end = 36.0
		_commission_actor.add_child(_commission_marker)
		_commission_marker.position = Vector3.UP * 2.02
	_commission_actor.position = point["pos"]
	_commission_actor.reset_physics_interpolation()
	StreetPopulation.player_of(_commission_actor).active = true
	_commission_actor.show()
	_commission_marker.show()

func _commission_near(at: Vector3) -> bool:
	return not _commission_pin.is_empty() and at.distance_squared_to(_commission_pin["pos"]) <= Commissions.REACH_SQUARED

func _open_commission_contact() -> void:
	var active: Dictionary = GameSession.active_street_commission().duplicate(true)
	if active.is_empty():
		return
	var role: String = _commission_pin["role"]
	var labels: Array = Commissions.FIRST_OPTIONS[active["plan"]["method"]]
	var options: Array = [{"label": labels[0]}, {"label": labels[1]}, {"label": "稍后再来"}]
	if active["stage"] == 1:
		options = [{"label": Commissions.STEP_LABELS[active["plan"]["method"]][1]}, {"label": "稍后再来"}]
	var player: CharacterBody3D = world_root.puppet
	_open_street_dialogue({"title": active["title"], "speaker": _commission_pin["place"], "portrait_id": role,
		"line": _commission_pin["line"], "options": options,
		"choose": func(index: int) -> Dictionary:
			if index == options.size() - 1:
				return {}
			return GameSession.advance_street_commission(active, player.global_position, index == 0),
	}, _commission_actor)

func _open_commission_route() -> void:
	var active: Dictionary = GameSession.active_street_commission()
	if active.is_empty():
		return
	var point := Commissions.point(active)
	var destination: int = point["district"]
	var nearby := destination == district_id
	var next := "在地图上追踪" if nearby else "乘车去 %02d 区" % destination
	var line := "第 %d / 2 站 · %02d 区%s\n%s" % [int(active["stage"]) + 1, destination, point["place"], point["label"].get_slice(" · ", 0)]
	close_map()
	_open_street_dialogue({"title": active["title"], "speaker": "街头委托", "line": line,
		"options": [{"label": next}, {"label": "返回街区"}],
		"choose": func(index: int) -> Dictionary:
			if index == 0:
				if nearby:
					set_waypoint(Commissions.PIN_ID, point["label"], point["pos"])
				else:
					travel_to_district(destination)
			return {},
	}, null, false)

func _city_point_title() -> String:
	if _city_activity_id.is_empty():
		return ""
	if GameSession.city_life_unlocked():
		var activity := CityLife.activity(_city_activity_id)
		if int(activity.get("start_day", 0)) > GameSession.city_calendar.day_offset:
			return ""
		if activity.has("start_day") and GameSession.city_activity_status(_city_activity_id)["code"] not in ["available", "closed"]:
			return ""
		return activity["title"]
	if district_id == 7 and not GameSession.prologue_lesson_done():
		return CityLife.catalog()["prologue"]["title"]
	return ""

func _refresh_city_life_point() -> void:
	if is_instance_valid(_city_marker):
		var previous_id := _city_activity_id
		_city_activity_id = CityLife.at_district(district_id, GameSession.city_calendar, GameSession.city_completed)
		if previous_id != _city_activity_id and tracked_pin_id == "city_life_" + previous_id:
			clear_waypoint()
		_city_marker.text = _city_point_title()
		_city_marker.visible = not _city_marker.text.is_empty()
		if is_instance_valid(_city_readout):
			_city_readout.text = str(CityLife.activity(_city_activity_id).get("readout", ""))
			_city_readout.visible = _city_marker.visible and not _city_readout.text.is_empty()
		if not _city_marker.visible and tracked_pin_id == "city_life_" + _city_activity_id:
			clear_waypoint()

func _city_point_near(at: Vector3) -> bool:
	return not _city_point_title().is_empty() and at.distance_squared_to(
		CityLife.position(CityLife.activity(_city_activity_id))) <= CityLife.INTERACT_RADIUS_SQUARED

func _city_point_pin() -> Dictionary:
	var title: String = _city_point_title()
	if title.is_empty():
		return {}
	return {"id": "city_life_" + _city_activity_id, "kind": "daily",
		"pos": CityLife.position(CityLife.activity(_city_activity_id)), "label": title}

func _open_city_life_point() -> void:
	if not GameSession.city_life_unlocked():
		var lesson: Dictionary = CityLife.catalog()["prologue"]
		var entry: Dictionary = CityStory.new().get_dialogue_by_id(str(lesson["dialogue"]))
		var options: Array[Dictionary] = []
		for answer in lesson["choices"]:
			options.append({"label": "%d 厘米" % int(answer)})
		var prologue_dialogue: Dictionary = {
			"speaker": lesson["speaker"], "title": lesson["location"],
			"line": entry["lines"][0]["text"], "options": options,
			"choose": func(index: int) -> Dictionary:
				var result: Dictionary = GameSession.complete_prologue_lesson(int(lesson["choices"][index]))
				_refresh_city_life_point()
				return result,
		}
		_open_street_dialogue(prologue_dialogue, _city_marker, false)
		return

	_open_city_activity(_city_activity_id)

func _open_city_activity(id: String) -> void:
	var activity: Dictionary = CityLife.activity(id)
	var status: Dictionary = GameSession.city_activity_status(id)
	var live_weather: String = weather.current if is_instance_valid(weather) else "clear"
	var line: String = activity.get("weather_lines", {}).get(live_weather, activity["line"])
	if activity.has("readout"):
		line += "\n" + str(activity["readout"])
	var spec: Dictionary = {
		"speaker": activity["speaker"], "portrait_id": activity["portrait_id"],
		"title": "%s · %s" % [activity["title"], CityLife.window_label(activity)],
		"line": line if status["code"] == "available" else status["label"],
	}
	var options: Array[Dictionary] = []
	if status["code"] == "available":
		for option: Dictionary in activity["options"]:
			var error: String = GameSession.city_activity_option_error(activity, option, live_weather)
			var detail := "%d 分钟" % int(option["minutes"])
			if int(option["credits"]) > 0:
				detail += " · ¥%d" % int(option["credits"])
			if not error.is_empty():
				detail = error
			options.append({"label": "%s（%s）" % [option["label"], detail], "disabled": not error.is_empty()})
	var service_count := options.size()
	var shared := CityLife.shared_activities(id)
	if id == "research":
		shared.append("teaching")
	var available: Array[String] = []
	for shared_id: String in shared:
		if GameSession.city_activity_status(shared_id)["code"] == "available":
			available.append(shared_id)
			options.append({"label": "去上公开实验课" if shared_id == "teaching" else CityLife.activity(shared_id)["title"]})
	spec["options"] = options
	spec["choose"] = func(index: int) -> Dictionary:
		if index >= service_count:
			# 先关闭当前对话，再在同一服务台切换活动。
			_open_city_activity.call_deferred(available[index - service_count])
			return {"ok": true}
		var current_weather: String = weather.current if is_instance_valid(weather) else "clear"
		return GameSession.complete_city_activity(id, index, current_weather)
	_open_street_dialogue(spec, _city_marker, false)

func _local_appointment_pins() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var bookings: Dictionary = GameSession.appointments.get("bookings", {})
	for id: String in bookings:
		var spec := Appointments.contact(id)
		if int(spec["district"]) == district_id and GameSession.appointment_phase(id) in ["upcoming", "due"]:
			result.append({"id": Appointments.PIN_PREFIX + id, "kind": "daily",
				"label": "赴约 · " + str(spec["name"]), "pos": Appointments.position(spec, "map_position")})
	return result

func _appointment_at(point: Vector3) -> String:
	var bookings: Dictionary = GameSession.appointments.get("bookings", {})
	for id: String in bookings:
		var spec := Appointments.contact(id)
		if spec["scene"] == "street" and int(spec["district"]) == district_id \
				and GameSession.appointment_phase(id) == "due" \
				and point.distance_squared_to(Appointments.position(spec)) <= Appointments.REACH_METERS * Appointments.REACH_METERS:
			return id
	return ""

func _open_appointment_edit(id: String) -> void:
	var slots: Array[Dictionary] = GameSession.appointment_options(id)
	var choose := func(index: int) -> Dictionary:
		return GameSession.schedule_appointment(id, slots[index]["day"], slots[index]["minute"])
	_open_street_dialogue(Appointments.booking_dialogue(GameSession.appointments, id, slots, choose), null, false)

func _map_appointments(card: Control) -> void:
	var bookings: Dictionary = GameSession.appointments.get("bookings", {})
	if bookings.is_empty():
		UI.porcelain_label(card, "约定", Rect2(540, 468, 370, 17), 14, UI.INK)
		UI.porcelain_label(card, "在第七学区和相原或白峰栞交谈，可约个时间再见。", Rect2(540, 486, 545, 18), 13, UI.SOFT_INK)
		return
	var ids: Array = bookings.keys()
	var picker := OptionButton.new()
	picker.name = "AppointmentContacts"
	picker.position = Vector2(540, 468)
	picker.size = Vector2(122, 31)
	picker.add_theme_stylebox_override("normal", UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 15, 1, 0.07))
	picker.add_theme_color_override("font_color", UI.INK)
	picker.add_theme_font_size_override("font_size", 14)
	card.add_child(picker)
	for id: String in ids:
		picker.add_item(Appointments.contact(id)["name"])
	picker.select(maxi(0, ids.find(_selected_appointment)))
	var time := UI.porcelain_label(card, "", Rect2(674, 468, 229, 17), 14, UI.INK)
	var place := UI.porcelain_label(card, "", Rect2(674, 486, 229, 17), 13, UI.SOFT_INK)
	place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place.mouse_filter = Control.MOUSE_FILTER_PASS
	var track := UI.glass_button(card, "追踪", Rect2(912, 468, 82, 31), func() -> void:
		var id: String = ids[picker.selected]
		var spec := Appointments.contact(id)
		var destination: int = int(spec["district"])
		if destination != district_id:
			travel_to_district(destination)
		else:
			set_waypoint(Appointments.PIN_PREFIX + id, "赴约 · " + str(spec["name"]), Appointments.position(spec, "map_position"))
			close_map()
	)
	UI.glass_button(card, "改期", Rect2(1000, 468, 80, 31), func() -> void:
		var id: String = ids[picker.selected]
		close_map()
		_open_appointment_edit(id)
	)
	var refresh := func(index: int) -> void:
		var id: String = ids[index]
		_selected_appointment = id
		var spec := Appointments.contact(id)
		var phase: String = GameSession.appointment_phase(id)
		var phase_text: String = {"upcoming": "", "due": "可赴约 · ", "missed": "已错过 · "}.get(phase, "")
		time.text = phase_text + Appointments.label(spec, bookings[id])
		place.text = spec["location"]
		place.tooltip_text = place.text
		track.disabled = phase == "missed"
		track.text = "追踪" if int(spec["district"]) == district_id else "去 %02d 区" % int(spec["district"])
	picker.item_selected.connect(refresh)
	refresh.call(picker.selected)

func _journal_target(entry: Dictionary) -> Dictionary:
	var target: Dictionary = entry["target"]
	var activity_id := str(target.get("activity", ""))
	if entry["id"] == "work" and district_id == 7:
		activity_id = "research"
	if entry["id"] == "delivery":
		if GameSession.trade.quantity("ceramic_lens") > 0:
			activity_id = "observatory"
		elif GameSession.trade.quantity("chilled_fruit_box") > 0 or GameSession.trade.quantity("precision_parts") > 0:
			activity_id = "supply"
	if not activity_id.is_empty():
		var activity := CityLife.activity(activity_id)
		return {"district": int(activity["district"]), "id": "city_life_" + activity_id,
			"pos": CityLife.position(activity), "name": activity["title"]}
	var home: bool = target.get("home", false)
	if home:
		return {"district": 7, "id": CityJournal.PIN_ID, "pos": GameSession.HOME_ENTRANCE, "name": "二日庭公寓"}
	if target.has("contact"):
		var profile := preload("res://world/bond_manager.gd").person(target["contact"])
		return {"district": int(profile["district"]), "id": "bond_" + str(target["contact"]),
			"pos": CityLife.position(profile), "name": profile["name"]}
	for item: Dictionary in collectibles:
		if item["id"] == target.get("poi"):
			return {"district": district_id, "id": item["id"], "pos": item["pos"], "name": item["title"]}
	return {"district": target["district"]}

func _add_journal_navigation(card: Control, target: Dictionary, area: Rect2) -> void:
	var destination: int = target["district"]
	var action := "追踪" if destination == district_id else "去 %02d 区" % destination
	UI.glass_button(card, action, area, func() -> void:
		if destination != district_id:
			travel_to_district(destination)
		elif target.has("pos"):
			set_waypoint(target["id"], target["name"], target["pos"])
			close_map()
	)

func _map_residences(card: Control) -> void:
	UI.porcelain_label(card, "住宅", Rect2(28, 93, 476, 29), 19, UI.INK)
	UI.porcelain_label(card, "银行余额  ¥%d" % GameSession.housing.bank, Rect2(28, 125, 476, 25), 14, UI.SOFT_INK)
	var index := 0
	for property: Dictionary in HousingCatalog.catalog()["properties"]:
		if not property.has("position"):
			continue
		var owned: bool = GameSession.housing.owns(property["id"])
		var y := 165.0 + 94.0 * index
		var row := UI.glass(card, Rect2(28, y, 476, 78), true, 13)
		UI.porcelain_label(row, property["name"], Rect2(16, 12, 345, 25), 16, UI.INK)
		var destination := int(property["district"])
		var state := "已拥有" if owned else "看房价  ¥%d" % int(property["price"])
		UI.porcelain_label(row, "%02d 区  ·  %s" % [destination, state], Rect2(16, 45, 335, 20), 13, UI.SOFT_INK)
		var key := "追踪入口" if district_id == destination else "去 %02d 区" % destination
		var point := CityLife.position(property)
		var pin_id := "home_" + str(property["id"])
		UI.glass_button(row, key, Rect2(352, 24, 108, 31), func() -> void:
			if destination != district_id:
				travel_to_district(destination)
			else:
				set_waypoint(pin_id, property["name"], point)
				close_map()
		)
		index += 1

func _map_journal_content(card: Control) -> void:
	var data := CityJournal.data()
	var completed := CityJournal.completed_entries(GameSession)
	var threshold: int = int(data["threshold"])
	var archived: bool = GameSession.journal_archive >= 0
	var header := "%s · %d/%d 类已记录" % [data["title"], completed.size(), data["entries"].size()]
	UI.porcelain_label(card, header, Rect2(28, 92, 476, 28), 17, UI.INK)
	for index in data["entries"].size():
		var entry: Dictionary = data["entries"][index]
		var done: bool = completed.has(entry["id"])
		var y: float = 128.0 + index * 58.0
		var row := UI.glass(card, Rect2(28, y, 476, 52), true, 10)
		row.add_theme_stylebox_override("panel", UI.style(Color("dff3ee") if done else Color("ecf5f5"), UI.GLASS_EDGE, 10, 1, 0.03))
		UI.porcelain_label(row, ("✓　" if done else "") + str(entry["title"]), Rect2(12, 5, 374, 19), 15, UI.INK)
		var hint := UI.porcelain_label(row, entry["hint"], Rect2(12, 26, 369, 18), 12, UI.SOFT_INK)
		hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hint.mouse_filter = Control.MOUSE_FILTER_PASS
		hint.tooltip_text = entry["hint"]
		if not done:
			_add_journal_navigation(row, _journal_target(entry), Rect2(382, 11, 84, 30))
	var detail: String = data["done"] if archived else (data["ready"] if completed.size() >= threshold else data["intro"])
	var text := UI.porcelain_label(card, detail, Rect2(28, 492, 476, 56), 14, UI.INK)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not archived and completed.size() >= threshold:
		_add_journal_navigation(card, _journal_target({"id": "", "target": {"district": 7, "home": true}}), Rect2(32, 557, 112, 33))

func _map_city_itinerary(card: Control, player: CharacterBody3D, id: String) -> void:
	var itinerary: Dictionary = CityLife.catalog()["itinerary"]
	if id.is_empty():
		UI.porcelain_label(card, itinerary["title"], Rect2(540, 468, 402, 16), 14, UI.INK)
		UI.porcelain_label(card, "纪念章已领取", Rect2(540, 484, 402, 17), 13, UI.SOFT_INK)
		return
	var activity := CityLife.activity(id)
	var destination: int = int(activity["district"])
	var status: Dictionary = GameSession.city_activity_status(id)
	var current: int = itinerary["steps"].find(id) + 1
	UI.porcelain_label(card, "%d/%d  %02d区 · %s" % [current, itinerary["steps"].size(), destination, activity["title"]],
		Rect2(540, 468, 402, 17), 14, UI.INK)
	var line: String = status["label"]
	if status["code"] == "available":
		line = "%s · %s" % [activity["location"], CityLife.window_label(activity)]
	var detail := UI.porcelain_label(card, line, Rect2(540, 485, 402, 18), 13, UI.SOFT_INK)
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.mouse_filter = Control.MOUSE_FILTER_PASS
	detail.tooltip_text = line
	if status["code"] == "closed" and destination == district_id:
		var wait: int = int(status.get("wait", 0))
		if wait > 0 and wait <= CityLife.MAX_WAIT_MINUTES:
			UI.glass_button(card, "等候 +%d 分" % wait, Rect2(950, 469, 130, 31), func() -> void:
				GameSession.advance_city_time(wait)
				_sync_city_clock()
				close_map()
				open_map(player)
			)
		return
	if status["code"] not in ["available", "closed"]:
		return
	var caption := "追踪观展点" if destination == district_id else "乘车去 %02d 区" % destination
	UI.glass_button(card, caption, Rect2(950, 469, 130, 31), func() -> void:
		if destination != district_id:
			travel_to_district(destination)
		else:
			set_waypoint("city_life_" + str(activity.get("shared_desk", id)), activity["location"], CityLife.position(activity))
			close_map()
	)

func _map_city_schedule(card: Control, player: CharacterBody3D) -> void:
	if not GameSession.city_life_unlocked():
		var next: String = "乘电车去第十一学区物流港交接" if GameSession.prologue_lesson_done() \
			else "第七学区外围实验栋 · 完成首日外聘课"
		UI.porcelain_label(card, next, Rect2(540, 518, 535, 24), 14, UI.INK)
		var pin: Dictionary = _city_point_pin()
		if not pin.is_empty():
			UI.glass_button(card, "追踪外聘课", Rect2(953, 510, 130, 33), func() -> void:
				set_waypoint(str(pin["id"]), str(pin["label"]), pin["pos"])
				close_map()
			)
		return
	if _city_point_title().is_empty():
		UI.porcelain_label(card, "生活日程 · 07 研究　15 补货　11 港口", Rect2(540, 518, 535, 24), 14, UI.INK)
		return
	var activity: Dictionary = CityLife.activity(_city_activity_id)
	var status: Dictionary = GameSession.city_activity_status(_city_activity_id)
	UI.porcelain_label(card, "%s · %s" % [activity["title"], CityLife.window_label(activity)],
		Rect2(540, 508, 392, 25), 15, UI.INK)
	UI.porcelain_label(card, str(status["label"]), Rect2(540, 538, 415, 25), 13, UI.SOFT_INK)
	if _city_activity_id == "research":
		var teaching: Dictionary = CityLife.activity("teaching")
		var lesson_status: Dictionary = GameSession.city_activity_status("teaching")
		var lesson_line := "%s %s · %s" % [teaching["title"], teaching["weekday_label"], lesson_status["label"]]
		UI.porcelain_label(card, lesson_line, Rect2(540, 558, 540, 17), 12, UI.SOFT_INK)
	var waypoint: Dictionary = _city_point_pin()
	UI.glass_button(card, "追踪日程", Rect2(950, 502, 130, 31), func() -> void:
		set_waypoint(str(waypoint["id"]), str(waypoint["label"]), waypoint["pos"])
		close_map()
	)
	var wait: int = int(status.get("wait", 0))
	if wait > 0:
		UI.glass_button(card, "等候 +%d 分" % wait, Rect2(950, 536, 130, 31), func() -> void:
			GameSession.advance_city_time(wait)
			_sync_city_clock()
			close_map()
			open_map(player)
		)

func _refresh_city_case() -> void:
	_refresh_sample_case()
	var actual_day: int = GameSession.city_calendar.day_offset
	if _case_calendar_day != actual_day:
		_case_calendar_day = actual_day
		_refresh_contact_roster(current_time_slot)
		_refresh_trial_schedules()
	var status: Dictionary = GameSession.city_case_status()
	var local_target: bool = not status.is_empty() and status["ready"] and status["district"] == district_id
	if not local_target:
		_case_pin.clear()
		if is_instance_valid(_case_marker):
			_case_marker.hide()
	else:
		var id: String = CityCase.PIN_PREFIX + status["id"]
		if _case_pin.get("id") != id:
			var spot: Vector3 = status["position"]
			_case_pin = {"id": id, "kind": "daily", "pos": spot, "label": status["step"]["objective"]}
			if not is_instance_valid(_case_marker):
				_case_marker = Label3D.new()
				_case_marker.name = "CityCaseNotice"
				_case_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				_case_marker.font = font
				_case_marker.font_size = 28
				_case_marker.pixel_size = 0.007
				_case_marker.outline_size = 7
				_case_marker.modulate = Color("fff0ad")
				_case_marker.visibility_range_end = 28.0
				world_root.add_child(_case_marker)
			_case_marker.position = spot + Vector3.UP * 1.85
			_case_marker.text = status["step"]["speaker"]
			_case_marker.show()
	if tracked_pin_id.begins_with(CityCase.PIN_PREFIX) and tracked_pin_id != _case_pin.get("id"):
		clear_waypoint()

func _refresh_sample_case() -> void:
	var targets: Array = GameSession.sample_case_targets()
	for id: String in _sample_markers:
		_sample_markers[id].visible = targets.has(id)
	_sample_pins.clear()
	for id: String in targets:
		var point := SampleCase.point(id)
		if int(point["district"]) != district_id:
			continue
		if not _sample_markers.has(id):
			var marker := Label3D.new()
			marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			marker.font = font
			marker.font_size = 28
			marker.pixel_size = 0.007
			marker.outline_size = 7
			marker.modulate = Color("fff0ad")
			marker.visibility_range_end = 28.0
			world_root.add_child(marker)
			marker.position = point["pos"] + Vector3.UP * 1.85
			marker.text = point["speaker"]
			_sample_markers[id] = marker
		point["id"] = SampleCase.PREFIX + id
		point["kind"] = "daily"
		_sample_pins.append(point)
	if tracked_pin_id.begins_with(SampleCase.PREFIX) and not targets.has(tracked_pin_id.trim_prefix(SampleCase.PREFIX)):
		clear_waypoint()

func _near_sample_point(player_pos: Vector3) -> Dictionary:
	for point: Dictionary in _sample_pins:
		if player_pos.distance_squared_to(point["pos"]) <= CityLife.INTERACT_RADIUS_SQUARED:
			return point
	return {}

func _open_sample_case(point: Dictionary) -> void:
	var options: Array[Dictionary] = []
	for label: String in point["options"]:
		options.append({"label": label})
	var id: String = point["id"].trim_prefix(SampleCase.PREFIX)
	var subject: Node3D
	if point["portrait_id"] == "shiramine_shiori":
		subject = rpg.contact_figure("shiramine_shiori")
	_open_street_dialogue({
		"title": SampleCase.catalog()["title"], "speaker": point["speaker"],
		"portrait_id": point["portrait_id"], "line": point["line"], "options": options,
		"choose": _submit_sample_step.bind(id),
	}, subject, is_instance_valid(subject))

func _submit_sample_step(index: int, id: String) -> Dictionary:
	if _near_sample_point(world_root.puppet.global_position).get("id") != SampleCase.PREFIX + id:
		return {"ok": false, "message": "请回到交接点。"}
	var result: Dictionary = GameSession.submit_sample_step(id, index)
	if result["ok"]:
		_preferred_case = "sample"
		_refresh_sample_case()
	return result

func _map_sample_case(card: Control) -> void:
	var targets: Array = GameSession.sample_case_targets()
	var title := str(SampleCase.catalog()["title"])
	if targets.is_empty():
		var detail := SampleCase.waiting_text(GameSession.sample_case_progress, GameSession.city_calendar.day_offset, GameSession.city_calendar.minute)
		UI.porcelain_label(card, title, Rect2(540, 468, 402, 16), 14, UI.INK)
		UI.porcelain_label(card, detail if not detail.is_empty() else "外围实验栋回访已完成", Rect2(540, 484, 532, 17), 13, UI.SOFT_INK)
		return
	var destinations := OptionButton.new()
	destinations.name = "SampleCaseDestinations"
	destinations.position = Vector2(635, 469)
	destinations.size = Vector2(307, 31)
	destinations.clip_text = true
	destinations.fit_to_longest_item = false
	destinations.add_theme_font_size_override("font_size", 14)
	destinations.add_theme_stylebox_override("normal", UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 15, 1, 0.07))
	destinations.add_theme_stylebox_override("hover", UI.style(Color("d7f9edfa"), Color.WHITE, 15, 1, 0.12))
	destinations.add_theme_stylebox_override("pressed", UI.style(Color("9ddbc6ee"), UI.GLASS_EDGE, 15, 1, 0.06))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		destinations.add_theme_color_override(key, UI.INK)
	var menu := destinations.get_popup()
	menu.add_theme_stylebox_override("panel", UI.style(Color("eef7f5"), UI.GLASS_EDGE, 11, 1, 0.14))
	menu.add_theme_stylebox_override("hover", UI.style(Color("d7f9ed"), Color.TRANSPARENT, 7))
	menu.add_theme_color_override("font_color", UI.INK)
	menu.add_theme_color_override("font_hover_color", UI.INK)
	card.add_child(destinations)
	UI.porcelain_label(card, title, Rect2(540, 469, 95, 31), 14, UI.INK)
	var current_index := 0
	for index in targets.size():
		var point := SampleCase.point(targets[index])
		destinations.add_item("%02d区 · %s" % [point["district"], point["label"]])
		if int(point["district"]) == district_id and int(SampleCase.point(targets[current_index])["district"]) != district_id:
			current_index = index
	destinations.select(current_index)
	var action := UI.glass_button(card, "", Rect2(950, 469, 130, 31), func() -> void:
		var point := SampleCase.point(targets[destinations.selected])
		var destination := int(point["district"])
		if destination != district_id:
			travel_to_district(destination)
		else:
			set_waypoint(SampleCase.PREFIX + point["id"], point["label"], point["pos"])
			close_map()
	)
	var update_action := func(index: int) -> void:
		var destination := int(SampleCase.point(targets[index])["district"])
		action.text = "追踪目标" if destination == district_id else "乘车去 %02d 区" % destination
	destinations.item_selected.connect(update_action)
	update_action.call(current_index)

func _city_case_near(player_pos: Vector3) -> bool:
	return not _case_pin.is_empty() and player_pos.distance_squared_to(_case_pin["pos"]) <= CityLife.INTERACT_RADIUS_SQUARED

func _open_city_case() -> void:
	var status: Dictionary = GameSession.city_case_status()
	var step: Dictionary = status["step"]
	var options: Array[Dictionary] = []
	for choice: Dictionary in step["choices"]:
		var minutes: int = int(choice["minutes"])
		var label: String = choice["label"]
		var suffix := " · %d 分钟" % minutes
		if minutes > 0 and not label.ends_with(suffix):
			label += suffix
		options.append({"label": label})
	_open_street_dialogue({
		"title": status["title"], "speaker": step["speaker"], "portrait_id": step["portrait_id"],
		"line": step["line"], "options": options,
		"choose": _submit_city_case.bind(status["id"]),
	}, null, false)

func _submit_city_case(index: int, step_id: String) -> Dictionary:
	var result: Dictionary = GameSession.submit_city_case_step(step_id, index)
	if result.get("ok", false):
		_sync_city_clock()
		city_case_step_committed.emit(step_id)
	return result

func _map_city_case(card: Control, player: CharacterBody3D) -> void:
	var status: Dictionary = GameSession.city_case_status()
	if status.is_empty():
		return
	var destination: int = status["district"]
	var title := "%s · %02d区" % [status["title"], destination]
	var detail: String = status["step"]["objective"]
	if not status["ready"]:
		detail = "%s 可办 · %s" % [CityLife.Calendar.date_label(status["available_day"]), detail]
	UI.porcelain_label(card, title, Rect2(540, 468, 402, 16), 14, UI.INK)
	var label := UI.porcelain_label(card, detail, Rect2(540, 484, 402, 17), 13, UI.SOFT_INK)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = detail
	if not status["ready"]:
		UI.glass_button(card, "等到回访日", Rect2(950, 469, 130, 31), func() -> void:
			var delay: int = (int(status["available_day"]) - GameSession.city_calendar.day_offset) \
				* CityLife.Calendar.MINUTES_PER_DAY - GameSession.city_calendar.minute
			GameSession.advance_city_time(delay)
			_sync_city_clock()
			close_map()
			open_map(player)
		)
	elif destination != district_id:
		UI.glass_button(card, "乘车去 %02d 区" % destination, Rect2(950, 469, 130, 31),
			func() -> void: travel_to_district(destination))
	else:
		var pin := _case_pin.duplicate()
		UI.glass_button(card, "追踪补给交接", Rect2(950, 469, 130, 31), func() -> void:
			set_waypoint(pin["id"], pin["label"], pin["pos"])
			close_map()
		)



func street_prompt(player_pos: Vector3) -> String:
	if transit_in_progress or is_instance_valid(active_trial()):
		return ""
	var id := _appointment_at(player_pos)
	if not id.is_empty():
		return "赴约 · " + str(Appointments.contact(id)["name"])
	var sample_point := _near_sample_point(player_pos)
	if not sample_point.is_empty():
		return sample_point["label"]
	if _city_case_near(player_pos):
		return _case_pin["label"]
	if _commission_near(player_pos):
		return _commission_pin["label"]
	if _city_point_near(player_pos):
		return _city_point_title()
	var event_prompt := street_events.prompt_at(player_pos)
	if not event_prompt.is_empty():
		return event_prompt
	var shop_prompt := rpg.prompt_at(player_pos)
	if not shop_prompt.is_empty():
		return shop_prompt
	if _vending_at(player_pos) >= 0:
		return "购买饮料 · 1 探索点"
	var route := street_population.nearby(player_pos)
	return "和%s聊聊" % street_population.talk_name(route) if not route.is_empty() else ""

func interact_street(player: CharacterBody3D) -> bool:
	if transit_in_progress or is_modal_open() or is_instance_valid(active_trial()):
		return false
	if _case_calendar_day != GameSession.city_calendar.day_offset:
		_refresh_city_case()
	var preferred := _appointment_at(player.global_position)
	if not preferred.is_empty():
		var subject: Node3D = rpg.contact_figure(preferred)
		_open_street_dialogue(Appointments.meeting_dialogue(preferred, GameSession.complete_appointment.bind(preferred)), subject, is_instance_valid(subject))
		return true
	var sample_point := _near_sample_point(player.global_position)
	if not sample_point.is_empty():
		_open_sample_case(sample_point)
		return true
	if _city_case_near(player.global_position):
		_open_city_case()
		return true
	if _commission_near(player.global_position):
		_open_commission_contact()
		return true
	if _city_point_near(player.global_position):
		_open_city_life_point()
		return true
	street_events.market_time = current_time_slot
	street_events.weather = weather.current
	if street_events.interact(player):
		return true
	if rpg.interact(player, current_time_slot, weather.current):
		return true
	var index := _vending_at(player.global_position)
	if index < 0:
		var route := street_population.nearby(player.global_position)
		if route.is_empty():
			return false
		var role: String = route["role"]
		var line: String = street_population.talk_line(route, district_id, GameSession.street_follow_up(district_id))
		var topics := ConversationTopics.available(role, district_id, GameSession.city_calendar.day_offset, weather.current, current_time_slot)
		var spec := ConversationTopics.street_menu(topics, line)
		spec.merge({"speaker": street_population.talk_name(route), "portrait_id": role})
		_open_street_dialogue(spec, route["figure"])
		return true
	var heal := mini(DRINK_HEAL, player.MAX_HEALTH - player.health)
	if heal <= 0:
		show_toast("生命值已满 · 贩卖机：请保持这个状态")
	elif not GameSession.spend_exploration_points(DRINK_PRICE):
		show_toast("探索点不足 · 街头事件和情报终端可获得探索点")
	else:
		player.health += heal
		var drink: Array = DRINKS[(district_id + index) % DRINKS.size()]
		show_toast("%s +%d HP · %s" % [drink[0], heal, drink[1]], 3.4)
		_refresh_points()
	return true

func open_notice(title: String, details: String, speaker: String = "休息点登记") -> void:
	_open_street_dialogue({"title": title, "speaker": speaker, "line": details}, null, false)

func open_ambient_interaction(title: String, details: String, options: Array[Dictionary], choose: Callable) -> StreetDialogue:
	if is_modal_open() or transit_in_progress:
		return null
	_open_street_dialogue({"title": title, "speaker": "休息角", "line": details, "options": options,
		"choose": choose, "ambient": true}, null, false)
	return street_dialogue

func _open_street_dialogue(spec: Dictionary, subject: Node3D, live_focus: bool = true) -> void:
	if is_instance_valid(street_dialogue):
		return
	if live_focus:
		street_target = subject.global_position
		street_population.dialogue_focus = street_target
		street_population.dialogue_actor = subject
		var facing: Vector3 = world_root.puppet.global_position - street_target
		if Vector2(facing.x, facing.z).length_squared() > 0.04:
			subject.rotation.y = atan2(facing.x, facing.z)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var backdrop: Texture2D
	if not spec.get("ambient", false) and not GameSession.display_settings.live_dialogue:
		backdrop = StreetArt.get_scene_backdrop("depot" if district_id == 11 else "city")
	street_dialogue = StreetDialogue.new()
	street_dialogue.setup(ui_parent.get_parent(), ui_parent.theme, spec, backdrop)
	street_dialogue.closed.connect(_close_street_dialogue)
	ui_parent.hide()

func _close_street_dialogue() -> void:
	street_dialogue = null
	street_events.close_conversation()
	_refresh_commission_contact()
	street_population.dialogue_focus = Vector3.INF
	street_population.dialogue_actor = null
	ui_parent.show()
	_sync_city_clock()

func handle_street_dialogue_input(event: InputEvent) -> bool:
	if not is_instance_valid(street_dialogue):
		return false
	street_dialogue.handle_input(event)
	return true

func update_street_camera(camera: Camera3D, origin: Vector3, roam_focus: Vector3, delta: float) -> bool:
	var playing: bool = is_instance_valid(street_dialogue) and is_instance_valid(street_population.dialogue_actor) \
		and GameSession.display_settings.live_dialogue
	if not playing and street_blend <= 0.0:
		return false
	if street_lens == null:
		street_lens = camera.attributes as CameraAttributesPractical
		if street_lens == null:
			street_lens = StreetLens.attach(camera, 3.6)
	street_blend = lerpf(street_blend, 1.0 if playing else 0.0, 1.0 - exp(-delta * 8.0))
	if not playing and street_blend <= 0.01:
		street_blend = 0.0
		StreetLens.update(street_lens, camera, roam_focus, 0.0, 0.7)
		street_population.dialogue_camera = Vector3.INF
		return false
	var focus := street_target.lerp(origin, 0.26) + Vector3.UP * 1.27
	var heading := street_target - origin
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 0.04 else Vector3.BACK
	var side := heading.cross(Vector3.UP)
	if side.dot(camera.global_position - focus) < 0.0:
		side = -side
	var shot := focus + side * 2.55 - heading * 0.58 + Vector3.UP * 0.27
	street_camera_ray.from = focus
	street_camera_ray.to = shot
	var obstacle := camera.get_world_3d().direct_space_state.intersect_ray(street_camera_ray)
	if not obstacle.is_empty():
		var wall: Vector3 = obstacle["position"]
		shot = wall.move_toward(focus, 0.19)
	camera.global_position = camera.global_position.lerp(shot, street_blend)
	camera.look_at(roam_focus.lerp(focus, street_blend), Vector3.UP)
	StreetLens.update(street_lens, camera, street_target + Vector3.UP * 1.32, street_blend, 0.55)
	street_population.dialogue_camera = camera.global_position if playing else Vector3.INF
	return true

func register_atmosphere(world_env: WorldEnvironment, sun: DirectionalLight3D) -> void:
	world_env_ref = world_env
	sun_ref = sun
	GameSession.display_settings.quality_changed.connect(_refresh_quality)
	if not GameSession.open_world_time_slot.is_empty():
		set_time_of_day(GameSession.open_world_time_slot, false, false)
	else:
		GameSession.city_calendar.preview_slot(current_time_slot)
		GameSession.audio.set_open_world_time(world_root, current_time_slot)
	_apply_d7_render_look()
	weather = Weather.new()
	weather.name = "WeatherController"
	world_root.add_child(weather)
	weather.configure(world_env, sun)
	weather.register_scene_geometry.call_deferred(world_root.get_node("DistrictMeshes"))
	weather.changed.connect(_on_weather_changed)
	var saved: String = GameSession.district_weather.get(str(district_id), "")
	weather.set_weather(saved if not saved.is_empty() else "clear", not saved.is_empty(), true)

func _refresh_quality() -> void:
	if is_instance_valid(weather):
		weather.restore_atmosphere()
	if is_instance_valid(world_env_ref):
		WorldRegistry.apply_realtime_quality(world_env_ref.environment, current_time_slot)
	WorldRegistry.apply_sun_quality(sun_ref)
	_apply_d7_render_look()
	_rebase_weather()

func _refresh_contact_roster(time_id: String) -> void:
	if not is_instance_valid(rpg):
		return
	rpg.apply_time_slot(time_id)
	if tracked_pin_id.begins_with("bond_") and not rpg.active_pins().any(func(pin: Dictionary) -> bool: return pin.get("id") == tracked_pin_id):
		clear_waypoint()

func _refresh_trial_schedules() -> void:
	for trial: Node3D in trials:
		if not is_instance_valid(trial):
			continue
		trial.apply_suspension(CityLife.date_hold("trials", trial.trial_id, GameSession.city_calendar.day_offset))
		if not trial.suspension.is_empty() and tracked_pin_id == "trial_" + trial.trial_id:
			clear_waypoint()

func set_time_of_day(time_id: String, show_notice: bool = true, update_clock: bool = true) -> void:
	if not (time_id in ["day", "evening", "night"]):
		return
	if update_clock:
		GameSession.choose_city_time_slot(time_id)
	current_time_slot = time_id
	if is_instance_valid(weather):
		weather.restore_atmosphere()
	WorldRegistry.apply_time_atmosphere(world_env_ref, sun_ref, time_id, CC0)
	_apply_d7_render_look()
	_rebase_weather()
	_refresh_atmosphere_label()
	if _case_calendar_day != GameSession.city_calendar.day_offset:
		_refresh_city_case()
	else:
		_refresh_contact_roster(time_id)
	GameSession.audio.set_open_world_time(world_root, time_id)
	time_of_day_changed.emit(time_id)
	if show_notice:
		show_toast("学区时段已切换 · " + WorldRegistry.get_time_label(time_id))

func _apply_d7_render_look() -> void:
	if district_id == 7 and is_instance_valid(world_env_ref):
		D7RenderLook.apply_street(world_env_ref.environment, sun_ref, current_time_slot)
		D7RenderLook.apply_street_fixtures(world_root, current_time_slot)

func _rebase_weather() -> void:
	if is_instance_valid(weather):
		weather.capture_atmosphere()
		weather.refresh_budget()
		weather.refresh_look(true)

func set_weather(weather_id: String, persist: bool = true) -> void:
	if weather_id.is_empty():
		weather.set_weather(weather.current, false)
	elif weather_id in WorldRegistry.WEATHER_IDS:
		weather.set_weather(weather_id, true)
	else:
		return
	if persist:
		GameSession.set_district_weather(district_id, weather_id)

func _on_weather_changed(weather_id: String) -> void:
	_refresh_atmosphere_label()
	_refresh_forecast()
	GameSession.audio.set_weather_ambience(world_root, weather_id)

func _sync_city_clock() -> void:
	_refresh_commission_contact()
	_appointment_minute = GameSession.city_calendar.minute
	if tracked_pin_id.begins_with(Appointments.PIN_PREFIX):
		var id := tracked_pin_id.trim_prefix(Appointments.PIN_PREFIX)
		if GameSession.appointment_phase(id) not in ["upcoming", "due"]:
			clear_waypoint()
	_refresh_city_case()
	_refresh_city_life_point()
	var slot: String = GameSession.open_world_time_slot
	if not slot.is_empty() and slot != current_time_slot:
		set_time_of_day(slot, false, false)
	else:
		_refresh_atmosphere_label()
		if district_id == 7:
			_refresh_contact_roster(current_time_slot)

func _refresh_atmosphere_label() -> void:
	var current: String = weather.current if is_instance_valid(weather) else "clear"
	atmosphere_label.text = "%s  /  %s" % [GameSession.city_calendar.label(), WorldRegistry.weather_name(current)]

func _on_track_changed(title: String) -> void:
	show_toast("♪ 正在播放 · " + title, 3.0)

func handle_walkman_input(event: InputEvent) -> bool:
	if is_modal_open() or transit_in_progress:
		return false
	var focus_owner := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if focus_owner is LineEdit:
		return false
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_N:
		if event.shift_pressed:
			GameSession.audio.toggle_walkman_mode()
			show_toast("随身听模式：" + ("开启（全区自选歌单）" if GameSession.audio.is_walkman_mode() else "关闭（学区情景配乐）"), 2.8)
		else:
			if GameSession.audio.has_custom_tracks():
				GameSession.audio.next_custom_track()
			else:
				show_toast("未检测到自定义音乐 · 可在 custom_bgm 放入 mp3/ogg/wav", 3.4)
		return true
	return false

func note_input(event: InputEvent) -> void:
	if event.is_pressed() or (event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		controls_idle = 0.0

func update_exploration_ui(delta: float, moving: bool, footer: Control, prompt: Control, caption: Label, text: String, key: String) -> void:
	controls_idle = 0.0 if moving else minf(controls_idle + delta, 4.2)
	footer.modulate.a = lerpf(footer.modulate.a, 1.0 if controls_idle < 4.0 else 0.20, 1.0 - exp(-delta * 7.0))
	if text.is_empty():
		prompt.hide()
	elif not prompt.visible:
		caption.text = "%s   %s" % [key, text]
		prompt.show()
		prompt.scale = Vector2.ONE * 0.93
		UI.pop_in(prompt)
		prompt.create_tween().tween_property(prompt, "scale", Vector2.ONE, 0.17).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if controls_idle > 0.0 or moving:
			GameSession.audio.play_interaction_hint()
	else:
		caption.text = "%s   %s" % [key, text]

func register_rotor(node: Node3D, speed: float = 0.72) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rotors.append({"node": node, "speed": speed})

func add_patrol_drone(center: Vector3, rx: float, rz: float, alt: float, speed: float = 0.45, phase: float = 0.0) -> void:
	if is_instance_valid(ambient_life):
		ambient_life.add_patrol_drone(center, rx, rz, alt, speed, phase)

func add_cleaning_bot(point_a: Vector3, point_b: Vector3, speed: float = 1.65, phase: float = 0.0) -> void:
	if is_instance_valid(ambient_life):
		ambient_life.add_cleaning_bot(point_a, point_b, speed, phase)

func add_static_poi(pos: Vector3, kind: String, label_text: String) -> void:
	static_pois.append({"id": "poi_%d_%s" % [static_pois.size(), kind], "pos": pos, "kind": kind, "label": label_text})

func add_jump_pad(pos: Vector3, launch_vel: Vector3 = Vector3(0.0, 12.8, 0.0), label_text: String = "气浪风场") -> Area3D:
	var pad := JumpPadScript.new()
	pad.configure(pos, launch_vel, label_text)
	world_root.add_child(pad)
	jump_pads.append(pad)
	static_pois.append({"id": "pad_%d" % jump_pads.size(), "pos": pos, "kind": "jump_pad", "label": label_text})
	return pad

func add_time_trial(trial_id: String, title: String, origin: Vector3, rings: Array[Vector3], limit_sec: float = 36.0) -> Node3D:
	var trial := TimeTrialScript.new()
	trial.name = "TimeTrial_" + trial_id
	trial.configure(trial_id, title, origin, rings, limit_sec)
	trial.trial_started.connect(func(_id: String, t: String) -> void:
		show_toast("限时试跑开始 · " + t)
		if is_instance_valid(trial_banner):
			trial_banner.show()
	)
	trial.trial_progress.connect(func(passed: int, total: int, left: float) -> void:
		if is_instance_valid(trial_label):
			trial_label.text = "限时试跑  %d / %d  ·  剩余 %.1fs" % [passed, total, left]
	)
	trial.trial_finished.connect(func(_id: String, t: String, passed: bool, sec: float) -> void:
		if is_instance_valid(trial_banner):
			trial_banner.hide()
		if passed:
			show_toast("试跑达成 · %s（%.1fs）" % [t, sec], 3.4)
			_refresh_explore_counter()
		else:
			var reason := CityLife.date_hold("trials", trial_id, GameSession.city_calendar.day_offset)
			show_toast("试跑超时 · 返回起点可再次挑战" if reason.is_empty() else reason)
	)
	world_root.add_child(trial)
	trials.append(trial)
	trial.apply_suspension(CityLife.date_hold("trials", trial_id, GameSession.city_calendar.day_offset))
	_refresh_explore_counter()
	return trial

func nearby_trial_start(player_pos: Vector3) -> Node3D:
	for t in trials:
		if is_instance_valid(t) and t.is_player_near_start(player_pos):
			return t
	return null

func active_trial() -> Node3D:
	for t in trials:
		if is_instance_valid(t) and t.active:
			return t
	return null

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
	base.visibility_range_end = 180.0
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
	spire.visibility_range_end = 180.0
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
	crystal.visibility_range_end = 180.0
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
	beam.visibility_range_end = 220.0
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
	lbl.visibility_range_end = 110.0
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
	orb.visibility_range_end = 140.0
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
	ring.visibility_range_end = 140.0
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
	lbl.visibility_range_end = 90.0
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
	var total := anchors.size() + collectibles.size() + trials.size()
	for a in anchors:
		if GameSession.is_anchor_unlocked(str(a["id"])):
			got += 1
	for c in collectibles:
		if GameSession.is_world_node_collected(str(c["id"])):
			got += 1
	for t in trials:
		if is_instance_valid(t) and GameSession.is_trial_cleared(str(t.trial_id)):
			got += 1
	explore_label.text = "探索 %d/%d" % [got, total]

func show_toast(msg: String, duration: float = 2.6) -> void:
	if not is_instance_valid(toast_panel) or not is_instance_valid(toast_label):
		return
	toast_label.text = msg
	toast_panel.show()
	toast_timer = duration

func set_waypoint(pin_id: String, label_text: String, world_pos: Vector3) -> void:
	tracked_pin_id = pin_id
	tracked_pin_label = label_text
	tracked_pin_pos = world_pos
	show_toast("已标记导航目标 · " + label_text)

func clear_waypoint() -> void:
	tracked_pin_id = ""
	tracked_pin_label = ""
	tracked_pin_pos = Vector3.INF
	if is_instance_valid(waypoint_marker):
		waypoint_marker.hide()

func physics_tick(player: CharacterBody3D, sound_node: Node = null, cam: Camera3D = null, delta: float = 0.0) -> void:
	if not is_instance_valid(player):
		return
	for pad in jump_pads:
		if is_instance_valid(pad) and pad.try_launch(player):
			if is_instance_valid(sound_node) and sound_node.has_method("play_effect"):
				sound_node.play_effect("wind_field", pad.global_position)
			if is_instance_valid(cam) and cam.has_method("kick_fov"):
				cam.kick_fov(4.5)
			show_toast("气浪跃迁！空中按 Shift 衔接空气爆发", 1.8)
	if not transit_in_progress and not is_instance_valid(active_trial()) and not is_modal_open():
		street_events.market_time = current_time_slot
		street_events.weather = weather.current
		street_events.tick_roam(delta, player.global_position)
		if is_instance_valid(hostility):
			hostility.tick_roam(delta, player, current_time_slot, false, is_modal_open())
		var status: String = street_events.challenge_status()
		if status != street_challenge_label.text:
			street_challenge_label.text = status
			var badge := street_challenge_label.get_parent() as Control
			badge.visible = not status.is_empty()

func tick(delta: float, player_pos: Vector3, player_yaw: float, sound_node: Node = null, cam: Camera3D = null, roaming: bool = true) -> void:
	_beacon_clock += delta
	var clock_ticked: bool = roaming and not is_modal_open() and not transit_in_progress and GameSession.tick_city_clock(delta)
	var slot: String = GameSession.open_world_time_slot
	if clock_ticked or _case_calendar_day != GameSession.city_calendar.day_offset \
			or (district_id == 7 and _appointment_minute != GameSession.city_calendar.minute) \
			or (not slot.is_empty() and slot != current_time_slot):
		_sync_city_clock()
	_last_player_pos = player_pos
	_last_player_yaw = player_yaw
	street_population.tick(delta, player_pos, GameSession.city_calendar.minute, weather.current, GameSession.city_life_unlocked())
	if is_instance_valid(weather):
		weather.tick(delta, player_pos, cam, ui_parent.is_visible_in_tree() and not is_modal_open() and not transit_in_progress)

	for r in rotors:
		var n: Node3D = r["node"]
		if is_instance_valid(n):
			n.rotation.z += float(r["speed"]) * delta

	if toast_timer > 0.0 and not is_instance_valid(street_dialogue):
		toast_timer = maxf(0.0, toast_timer - delta)
		if toast_timer <= 0.0 and is_instance_valid(toast_panel):
			toast_panel.hide()

	var pois: Array[Dictionary] = []
	if not _case_pin.is_empty():
		pois.append(_case_pin)
	pois.append_array(_sample_pins)
	pois.append_array(_local_appointment_pins())
	var daily_pin: Dictionary = _city_point_pin()
	if not daily_pin.is_empty():
		pois.append(daily_pin)
	if not _commission_pin.is_empty():
		pois.append(_commission_pin)
	var event_pin := street_events.map_pin()
	if not event_pin.is_empty():
		pois.append(event_pin)
		if tracked_pin_id == event_pin["id"]:
			tracked_pin_pos = event_pin["pos"]
	for sp in static_pois:
		pois.append(sp)
	if is_instance_valid(rpg):
		for pin in rpg.active_pins():
			pois.append(pin)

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
				sound_node.play_effect("anchor", a["pos"])
			show_toast("已激活联络锚点 · " + str(a["title"]))
			if tracked_pin_id == aid:
				clear_waypoint()
			_refresh_explore_counter()
		pois.append({"id": aid, "pos": a["pos"], "kind": "anchor", "unlocked": unlocked, "label": str(a["title"])})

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
			pois.append({"id": cid, "pos": c["pos"], "kind": "collectible", "label": str(c["title"])})

	for t in trials:
		if not is_instance_valid(t) or not t.suspension.is_empty():
			continue
		t.tick_trial(delta, player_pos)
		pois.append({"id": "trial_" + str(t.trial_id), "pos": t.start_pos, "kind": "trial", "label": "试跑 · " + str(t.trial_title)})

	# Auto-clear manual waypoint once reached
	if tracked_pin_pos.is_finite() and player_pos.distance_to(tracked_pin_pos) < 3.5:
		clear_waypoint()

	# Choose active navigation target (active Time Trial ring overrides manual waypoint)
	var nav_pos := tracked_pin_pos
	var nav_label := tracked_pin_label
	var running_trial := active_trial()
	if is_instance_valid(running_trial):
		nav_pos = running_trial.get_active_ring_pos()
		nav_label = "试跑光环 %d/%d" % [running_trial.current_ring + 1, running_trial.ring_points.size()]

	_radar_clock += delta
	if _radar_clock >= 0.05:
		_radar_clock = 0.0
		waypoint_marker.visible = nav_pos.is_finite()
		if waypoint_marker.visible:
			waypoint_label.text = "%s · %dm" % [nav_label, roundi(player_pos.distance_to(nav_pos))]
		if is_instance_valid(minimap):
			minimap.update_radar(player_pos, player_yaw, pois)
		if is_instance_valid(compass):
			compass.update_compass(player_pos, player_yaw, pois, nav_pos, nav_label)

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
			GameSession.award_exploration_points(1)
			_refresh_points()
			show_toast("已回收街头情报 · " + str(c["title"]) + " · 探索点 +1")
			if tracked_pin_id == node_id:
				clear_waypoint()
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
	var target_info := WorldRegistry.get_district(target_district_id)
	var current_info := WorldRegistry.get_district(district_id)
	if target_info.is_empty() or not bool(target_info.get("playable", false)):
		return false
	if target_district_id == district_id:
		close_map()
		show_toast("当前已在 " + str(target_info["short"]))
		return true
	transit_in_progress = true
	street_events.leave_district()
	close_map()
	var from_label := str(current_info.get("station", district_title))
	var to_label := "%s %s" % [str(target_info["short"]), str(target_info["station"])]
	GameSession.current_open_district = target_district_id
	var overlay := RailTransitOverlay.new()
	world_root.get_tree().root.add_child(overlay)
	overlay.configure(from_label, to_label, func() -> void:
		GameSession.advance_city_time(CityLife.RAIL_MINUTES)
		GameSession.open_district(target_district_id)
	, instant)
	return true

func is_map_open() -> bool:
	return is_instance_valid(map_layer)

func is_modal_open() -> bool:
	return is_map_open() or is_instance_valid(street_dialogue) or (is_instance_valid(rpg) and rpg.is_open()) or is_instance_valid(save_panel)

func _build_map_pins() -> Array[Dictionary]:
	var pins: Array[Dictionary] = []
	if not _case_pin.is_empty():
		pins.append(_case_pin)
	pins.append_array(_sample_pins)
	pins.append_array(_local_appointment_pins())
	var daily_pin: Dictionary = _city_point_pin()
	if not daily_pin.is_empty():
		pins.append(daily_pin)
	if not _commission_pin.is_empty():
		pins.append(_commission_pin)
	var event_pin := street_events.map_pin()
	if not event_pin.is_empty():
		pins.append(event_pin)
	for sp in static_pois:
		pins.append(sp)
	if is_instance_valid(rpg):
		for pin in rpg.active_pins():
			pins.append(pin)
	for a in anchors:
		var aid := str(a["id"])
		pins.append({
			"id": aid,
			"pos": a["pos"],
			"kind": "anchor",
			"unlocked": GameSession.is_anchor_unlocked(aid),
			"label": str(a["title"]),
		})
	for c in collectibles:
		var cid := str(c["id"])
		if not GameSession.is_world_node_collected(cid):
			pins.append({"id": cid, "pos": c["pos"], "kind": "collectible", "label": "情报 · " + str(c["title"])})
	for t in trials:
		if is_instance_valid(t) and t.suspension.is_empty():
			pins.append({"id": "trial_" + str(t.trial_id), "pos": t.start_pos, "kind": "trial", "label": "限时试跑 · " + str(t.trial_title)})
	return pins

func open_map(player: CharacterBody3D) -> void:
	if is_instance_valid(map_layer) or transit_in_progress:
		return
	_refresh_city_case()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	map_layer = UI.curtain(ui_parent)
	map_layer.color = Color("203b5087")
	var card := UI.glass(map_layer, Rect2(84, 46, 1112, 628), true, 20)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.porcelain_label(card, "学区导航", Rect2(28, 17, 460, 36), 25)
	var help := UI.porcelain_label(card, "%s   /   点击锚点传送，点击其他标记追踪" % district_title.get_slice("（", 0), Rect2(28, 56, 268, 22), 13, UI.SOFT_INK)
	help.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if GameSession.city_life_unlocked():
		UI.glass_button(card, "返回地图" if _show_journal else "城市手记", Rect2(302, 54, 91, 27), func() -> void:
			_show_journal = not _show_journal
			_show_residences = false
			close_map()
			open_map(player)
		, _show_journal)
		UI.glass_button(card, "约定", Rect2(399, 54, 104, 27), func() -> void:
			_show_appointments = not _show_appointments
			_show_itinerary = false
			close_map()
			open_map(player)
		, _show_appointments)
	if district_id == 7 and GameSession.city_life_unlocked() and GameSession.housing.owns(GameSession.STATION_HOME):
		UI.glass_button(card, "追踪住所", Rect2(370, 20, 134, 35), func() -> void:
			set_waypoint("home_07", "二日庭公寓", GameSession.HOME_ENTRANCE)
			close_map()
		)
	var track_now: String = GameSession.audio.current_track_title()
	var walkman_text := "♪ " + (track_now if not track_now.is_empty() else "未播放")
	if walkman_text.length() > 14:
		walkman_text = walkman_text.substr(0, 13) + "…"
	UI.porcelain_label(card, "%s · %s" % [walkman_text, "随身听开" if GameSession.audio.is_walkman_mode() else "学区配乐"], Rect2(540, 56, 540, 22), 13, UI.SOFT_INK)
	UI.glass_button(card, "切歌 N", Rect2(536, 21, 126, 35), func() -> void:
		if GameSession.audio.has_custom_tracks():
			GameSession.audio.next_custom_track()
			close_map()
			open_map(player)
		else:
			show_toast("尚未在 custom_bgm 放入音频", 3.2)
	)
	UI.glass_button(card, "随身听" + ("·开" if GameSession.audio.is_walkman_mode() else "·关"), Rect2(670, 21, 110, 35), func() -> void:
		GameSession.audio.toggle_walkman_mode()
		close_map()
		open_map(player)
	)
	UI.glass_button(card, "人物百科  B", Rect2(788, 21, 136, 35), func() -> void:
		close_map()
		rpg.open_bonds(player)
	)
	UI.glass_button(card, "存档 / 读档", Rect2(932, 21, 152, 35), func() -> void:
		close_map()
		open_save_panel(player)
	)

	if _show_residences:
		_map_residences(card)
	elif _show_journal:
		_map_journal_content(card)
	else:
		_map_canvas_and_anchors(card, player)
	if GameSession.city_life_unlocked():
		UI.glass_button(card, "返回地图" if _show_residences else "住宅", Rect2(28, 602, 142, 24), func() -> void:
			_show_residences = not _show_residences
			_show_journal = false
			close_map()
			open_map(player)
		, _show_residences)

	var street_job: Dictionary = GameSession.active_street_commission()
	if not street_job.is_empty():
		UI.glass_button(card, "街头委托 · %d / 2" % (int(street_job["stage"]) + 1), Rect2(187, 602, 167, 24), _open_commission_route, true)
	UI.porcelain_label(card, "城市时间  " + GameSession.city_calendar.label(), Rect2(540, 91, 245, 23), 16)
	var bulletin := CityLife.bulletin_entry(GameSession.city_calendar)
	if not bulletin.is_empty():
		UI.glass_button(card, bulletin["title"], Rect2(798, 85, 282, 29), func() -> void:
			close_map()
			_open_street_dialogue({"speaker": "学区公告", "title": bulletin["title"], "line": bulletin["detail"]}, null, false)
		)
	var slots := WorldRegistry.get_time_slots()
	for i in range(slots.size()):
		var slot: Dictionary = slots[i]
		var sid := str(slot["id"])
		var active_slot := sid == current_time_slot
		var label_text: String = "%s %s" % [str(slot["label"]), str(slot["clock"])]
		if GameSession.city_life_unlocked():
			var wait: int = GameSession.city_calendar.slot_delay(sid)
			label_text = "%s%s · +%d 分" % ["明日 " if GameSession.city_calendar.minute + wait >= CityLife.Calendar.MINUTES_PER_DAY else "", slot["clock"], wait]
		var t_btn := UI.glass_button(card, label_text, Rect2(540 + i * 182, 117, 174, 34), func() -> void:
			set_time_of_day(sid, true)
			close_map()
			open_map(player)
		, active_slot)
		t_btn.add_theme_font_size_override("font_size", 14)

	UI.porcelain_label(card, "学区天气调节", Rect2(540, 172, 280, 22), 16)
	var weather_group := ButtonGroup.new()
	for i in WorldRegistry.WEATHER_IDS.size():
		var id: String = WorldRegistry.WEATHER_IDS[i]
		var option := UI.glass_button(card, WorldRegistry.weather_name(id), Rect2(540 + i * 109, 198, 101, 34), set_weather.bind(id))
		option.toggle_mode = true
		option.button_group = weather_group
		option.set_pressed_no_signal(weather.manual and weather.current == id)
	var auto := UI.glass_button(card, "自动", Rect2(976, 198, 96, 34), set_weather.bind(""))
	auto.toggle_mode = true
	auto.button_group = weather_group
	auto.set_pressed_no_signal(not weather.manual)
	forecast_label = UI.porcelain_label(card, "", Rect2(540, 236, 532, 26), 13, UI.SOFT_INK)
	_refresh_forecast()

	var train_title: String = "环线电车 · 单程 %d 分钟" % CityLife.RAIL_MINUTES if GameSession.city_life_unlocked() else "环线电车"
	var case_clock: RefCounted = GameSession.city_calendar
	var progress: Dictionary = GameSession.sample_case_progress
	var has_sample: bool = GameSession.city_life_unlocked() and (case_clock.day_offset == int(SampleCase.catalog()["first_day"])
		or not GameSession.sample_case_targets().is_empty() or (not progress.is_empty() and not progress.get("followup", false)))
	var has_delivery: bool = not GameSession.city_case_status().is_empty()
	var show_sample := has_sample and (not has_delivery or _preferred_case == "sample" or (_preferred_case.is_empty() and not progress.is_empty()))
	var itinerary_step := CityLife.itinerary_step(GameSession.city_completed)
	var itinerary: Dictionary = CityLife.catalog()["itinerary"]
	var first_itinerary_step := CityLife.activity(itinerary["steps"][0])
	var on_opening_day: bool = case_clock.day_offset == int(first_itinerary_step["start_day"])
	var itinerary_available: bool = GameSession.city_life_unlocked() and (on_opening_day \
		or (not itinerary_step.is_empty() and GameSession.city_activity_status(itinerary_step)["code"] in ["available", "closed"] \
			and int(CityLife.activity(itinerary_step).get("start_day", 0)) <= case_clock.day_offset))
	var show_itinerary := itinerary_available and _show_itinerary
	if itinerary_available:
		UI.glass_button(card, "观展" if not show_itinerary else "观展 ✓", Rect2(144, 20, 76, 35), func() -> void:
			_show_itinerary = not _show_itinerary
			_show_appointments = false
			close_map()
			open_map(player)
		)
	if has_sample and has_delivery:
		UI.glass_button(card, "补给交接" if show_sample else "失温样本", Rect2(229, 20, 132, 35), func() -> void:
			_preferred_case = "delivery" if show_sample else "sample"
			_show_itinerary = false
			_show_appointments = false
			close_map()
			open_map(player)
		)
	if _show_appointments:
		_map_appointments(card)
	elif show_itinerary:
		_map_city_itinerary(card, player, itinerary_step)
	elif show_sample:
		_map_sample_case(card)
	else:
		_map_city_case(card, player)
	_map_city_schedule(card, player)
	UI.glass_button(card, "重载歌单", Rect2(540, 576, 134, 38), func() -> void:
		var count: int = GameSession.audio.reload_custom_bgm()
		show_toast("已重新扫描自定义音乐 · 共 %d 首" % count, 3.0)
		close_map()
		open_map(player)
	)
	var clear_pin_btn := UI.glass_button(card, "清除追踪标记", Rect2(686, 576, 176, 38), func() -> void:
		clear_waypoint()
		close_map()
	)
	clear_pin_btn.disabled = tracked_pin_id.is_empty()
	var close_btn := UI.glass_button(card, "关闭导航   M / Esc", Rect2(878, 576, 206, 38), close_map)
	var first_btn := _build_station_list(card, WorldRegistry.get_all_districts(), close_btn, travel_to_district, train_title, Rect2(540, 294, 534, 174), 30.0)
	if is_instance_valid(first_btn):
		first_btn.grab_focus()
	else:
		close_btn.grab_focus()
	UI.pop_in(card)

func _map_canvas_and_anchors(card: Control, player: CharacterBody3D) -> void:
	# Left column: Interactive 2D Spatial District Map Canvas
	var canvas := DistrictMapCanvas.new()
	canvas.setup_map(Rect2(28, 92, 476, 404), half_extent, player.global_position, _last_player_yaw, _build_map_pins(), tracked_pin_id)
	canvas.pin_clicked.connect(func(pin: Dictionary) -> void:
		if str(pin.get("kind", "")) == "anchor" and bool(pin.get("unlocked", false)):
			fast_travel_to(str(pin["id"]), player)
		else:
			set_waypoint(str(pin.get("id", "")), str(pin.get("label", "目标")), pin["pos"])
			close_map()
	)
	card.add_child(canvas)

	# Map legend + quick anchor bar under canvas
	UI.porcelain_label(card, "青 锚点  蓝 电车  金 日程/情报  橙 切磋  紫 事件  ¥ 商户  白 羁绊", Rect2(28, 502, 495, 22), 12, UI.SOFT_INK)
	for index in mini(anchors.size(), 6):
		var a: Dictionary = anchors[index]
		var aid := str(a["id"])
		var unlocked := GameSession.is_anchor_unlocked(aid)
		var x := 28.0 + float(index % 3) * 160.0
		var y := 530.0 + floorf(float(index) / 3.0) * 38.0
		var btn := UI.glass_button(card, ("✦ " if unlocked else "◇ ") + str(a["title"]), Rect2(x, y, 154, 34), func() -> void:
			if unlocked:
				fast_travel_to(aid, player)
			else:
				set_waypoint(aid, str(a["title"]), a["pos"])
				close_map()
		)
		btn.add_theme_font_size_override("font_size", 12)

func _build_station_list(card: Control, districts: Array[Dictionary], close_btn: Button, on_destination: Callable,
		heading: String = "环线电车", window: Rect2 = Rect2(540, 306, 534, 256), row_height: float = 36.0) -> Button:
	var header_y := window.position.y - 28.0
	UI.porcelain_label(card, heading, Rect2(window.position.x, header_y, 268, 24), 16)
	var scroll := ScrollContainer.new()
	scroll.name = "RailStations"
	scroll.position = window.position
	scroll.size = window.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	card.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row_spacing := 8 if row_height >= 36.0 else 4
	list.add_theme_constant_override("separation", row_spacing)
	scroll.add_child(list)

	var buttons: Array[Button] = []
	var first: Button
	for district in districts:
		var destination := int(district["id"])
		var playable := bool(district.get("playable", false))
		var at_station := destination == district_id
		var enabled := playable and not at_station
		var suffix := "（当前）" if at_station else ("" if playable else "（后续开放）")
		var caption := "%s区 · %s%s" % [str(district["code"]), str(district["name"]), suffix]
		var row := UI.glass_button(list, caption, Rect2(0, 0, 0, row_height), on_destination.bind(destination), enabled and first == null)
		row.name = "District%d" % destination
		row.custom_minimum_size.y = row_height
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.tooltip_text = str(district.get("station", ""))
		row.disabled = not enabled
		buttons.append(row)
		if enabled and first == null:
			first = row

	var search: LineEdit
	var list_height := (row_height + row_spacing) * districts.size() - row_spacing
	if list_height > window.size.y:
		search = LineEdit.new()
		search.name = "RailStationSearch"
		search.position = Vector2(window.end.x - 264.0, window.position.y - 35.0)
		search.size = Vector2(264, 31)
		search.placeholder_text = "输入学区编号或站名"
		search.clear_button_enabled = true
		search.add_theme_font_size_override("font_size", 14)
		var field := UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 12, 1, 0.0)
		field.content_margin_left = 11
		field.content_margin_right = 7
		search.add_theme_stylebox_override("normal", field)
		search.add_theme_stylebox_override("focus", UI.style(Color.TRANSPARENT, Color("4b9a87"), 12, 2, 0.0))
		search.add_theme_color_override("font_color", UI.INK)
		search.add_theme_color_override("font_placeholder_color", UI.SOFT_INK)
		search.add_theme_color_override("caret_color", UI.INK)
		card.add_child(search)
		var empty := UI.porcelain_label(card, "没有符合条件的站点", Rect2(window.position + Vector2(8, 11), Vector2(window.size.x - 16.0, 30)), 14, UI.SOFT_INK)
		empty.hide()
		search.text_changed.connect(func(query: String) -> void:
			var key := query.strip_edges().to_lower()
			for row in buttons:
				row.visible = key.is_empty() or key in (row.text + " " + row.tooltip_text).to_lower()
			empty.visible = not buttons.any(func(row: Button) -> bool: return row.visible)
			scroll.set_deferred("scroll_vertical", 0)
			_set_station_focus(buttons, search, close_btn)
		)
	_set_station_focus(buttons, search, close_btn)
	return first

func _set_station_focus(buttons: Array[Button], search: LineEdit, close_btn: Button) -> void:
	# 方向键与手柄共用纵向焦点链，跳过当前站和关闭的站点。
	var controls: Array[Control] = []
	if is_instance_valid(search):
		controls.append(search)
	for row in buttons:
		if row.visible and not row.disabled:
			controls.append(row)
	controls.append(close_btn)
	for index in controls.size():
		var item := controls[index]
		item.focus_neighbor_top = item.get_path_to(controls[posmod(index - 1, controls.size())])
		item.focus_neighbor_bottom = item.get_path_to(controls[(index + 1) % controls.size()])

func _refresh_forecast() -> void:
	if not is_instance_valid(forecast_label):
		return
	var current := WorldRegistry.weather_name(weather.current)
	if weather.manual:
		forecast_label.text = "当前 %s   /   已锁定 · 选择自动可恢复预报" % current
	else:
		forecast_label.text = "当前 %s   /   约 %d 分钟后 %s" % [current, ceili(weather.seconds_left / 60.0), WorldRegistry.weather_name(weather.next_weather())]

func close_map() -> void:
	if is_instance_valid(map_layer):
		map_layer.hide()
		map_layer.queue_free()
		map_layer = null
		forecast_label = null

func open_save_panel(player: CharacterBody3D = null, on_closed: Callable = Callable()) -> void:
	if is_instance_valid(save_panel):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var ctx := {
		"allow_save": true,
		"open_world_mode": true,
		"district_id": district_id,
		"player_pos": player.global_position if is_instance_valid(player) else Vector3.INF,
	}
	save_panel = SaveLoadPanelScript.open_in(ui_parent, ctx, func() -> void:
		save_panel = null
		if on_closed.is_valid():
			on_closed.call()
	)
