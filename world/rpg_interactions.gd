extends Node3D

const UI := preload("res://interface.gd")
const Appointments := preload("res://world/appointments.gd")
const CityLife := preload("res://world/city_life.gd")
const Trade := preload("res://world/trade_manager.gd")
const Bonds := preload("res://world/bond_manager.gd")
const TradePanel := preload("res://world/trade_panel.gd")
const BondPanel := preload("res://world/bond_panel.gd")
const ContactDialogue := preload("res://world/contact_dialogue.gd")
const People := preload("res://world/street_population.gd")
const RefinedCast := preload("res://refined_cast.gd")
const CastAvatarLoader := preload("res://world/cast_avatar_loader.gd")

signal ambush_requested(character_id: String, opener: String)

const SHOP_RADIUS_SQ := 1.35 * 1.35
const TALK_RADIUS_SQ := 2.4 * 2.4
const FIELD_STAGING_RADIUS_SQ := 10.0 * 10.0
const CONTACT_ROLES := {
	"misaka_mikoto": "student_female",
	"saten_ruiko": "student_female",
	"uiharu_kazari": "volunteer",
	"tsuchimikado_maika": "shopkeeper",
	"fukiyose_seiri": "volunteer",
}

var district_id: int
var hud: Control
var population: Node3D
var layer: Control
var shop_position := Vector3.INF
var shop_name := ""
var shop_pin: Dictionary = {}
var active_time_slot := "day"
var contacts: Array[Dictionary] = []
var pins: Array[Dictionary] = []
var panel: Panel
var contact_dialogue: Control
var field_cast: Array = []
var field_focus := Vector3.INF

func setup(district: int, hud_root: Control, street_cast: Node3D = null) -> void:
	district_id = district
	hud = hud_root
	population = street_cast
	var market := Trade.shop(district)
	if not market.is_empty():
		shop_position = _position(market["position"])
		shop_name = str(market["name"])
		_marker("¥ · " + shop_name, _position(market["fixture"]) + Vector3.UP * 0.30, Color("ffe1aa"))
		shop_pin = {"pos": shop_position, "kind": "merchant", "label": shop_name}
		pins.append(shop_pin)
	People.warm_cast()
	_spawn_catalog(district, Bonds.catalog()["people"], "day", Color("c2f7e4"))
	_spawn_catalog(district, Bonds.night_catalog().get("people", {}), "night", Color("d7c4ff"))
	apply_time_slot(active_time_slot)

func _spawn_catalog(district: int, people: Dictionary, default_schedule: String, default_tint: Color) -> void:
	for id: String in people:
		var profile: Dictionary = people[id]
		if int(profile.get("district", 0)) != district or not GameSession.bonds.contact_available(id, GameSession.public_story_day()):
			continue
		var at := _position(profile["position"])
		var schedule := str(profile.get("schedule", default_schedule))
		var faction := str(profile.get("faction", ""))
		var caption := "[%s] %s" % [faction, profile["name"]] if not faction.is_empty() else str(profile["name"])
		var tint := Color("b7e9ff") if schedule == "any" else default_tint
		var figure: Node3D = null
		if not bool(profile.get("reuse_actor", false)):
			figure = CastAvatarLoader.instantiate_avatar(id, &"Idle")
			if figure == null and id == "shiramine_shiori":
				var cast := RefinedCast.new()
				cast.captain = false
				figure = cast
			elif figure == null:
				var role := str(profile.get("role", CONTACT_ROLES.get(id, "student_female")))
				figure = People.make_cast(role, &"Idle")
			figure.position = at
			figure.rotation.y = -0.45
			add_child(figure)
		var marker := _marker(caption, at + Vector3.UP * 1.97, tint)
		var pin := {"id": "bond_" + id, "pos": at, "kind": "bond", "label": caption}
		contacts.append({
			"id": id,
			"pos": at,
			"home": at,
			"reuse_actor": bool(profile.get("reuse_actor", false)),
			"schedule": schedule,
			"active": true,
			"figure": figure,
			"marker": marker,
			"pin": pin,
		})
		pins.append(pin)

func apply_time_slot(time_id: String) -> void:
	active_time_slot = time_id if time_id in ["day", "evening", "night"] else "day"
	for entry in contacts:
		var schedule := str(entry.get("schedule", "day"))
		var is_active := true
		if schedule == "day":
			is_active = active_time_slot in ["day", "evening"]
		elif schedule == "night":
			is_active = active_time_slot == "night"
		var date_hold := CityLife.date_hold("contacts", entry["id"], GameSession.city_calendar.day_offset)
		is_active = is_active and date_hold.is_empty()
		var original: Vector3 = entry["home"]
		var target := original
		var spec := Appointments.contact(entry["id"])
		var booked: bool = not spec.is_empty() and GameSession.appointment_phase(entry["id"]) == "due"
		if booked and spec["scene"] == "street":
			target = Appointments.position(spec)
		var away: bool = booked and spec["scene"] == "cafe"
		if entry["reuse_actor"] and away != bool(entry.get("away", false)) and is_instance_valid(population):
			population.set_stop_active(original, not away)
		entry["away"] = away
		is_active = is_active and not away
		entry["active"] = is_active
		# 实地演出保留两位交谈者，附近站位和常驻名牌在结束后随原日程恢复。
		var on_field_stage := field_focus.is_finite() and target.distance_squared_to(field_focus) < FIELD_STAGING_RADIUS_SQ
		var staged_visible: bool = is_active and (not on_field_stage or entry["id"] in field_cast)
		var figure: Node3D = entry.get("figure")
		if is_instance_valid(figure):
			figure.visible = staged_visible
			figure.process_mode = Node.PROCESS_MODE_INHERIT if staged_visible else Node.PROCESS_MODE_DISABLED
		var marker: Label3D = entry.get("marker")
		if is_instance_valid(marker):
			marker.visible = is_active and not on_field_stage
		if target != entry["pos"]:
			entry["pos"] = target
			entry["pin"]["pos"] = target
			if is_instance_valid(figure):
				figure.position = target
				figure.reset_physics_interpolation()
			if is_instance_valid(marker):
				marker.position = target + Vector3.UP * 1.97
				marker.reset_physics_interpolation()

func stage_field_dialogue(cast_ids: Array, focus: Vector3 = Vector3.INF) -> void:
	field_cast = cast_ids
	field_focus = focus
	apply_time_slot(active_time_slot)

func active_pins() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not shop_pin.is_empty():
		result.append(shop_pin)
	for entry in contacts:
		if bool(entry.get("active", true)):
			result.append(entry["pin"])
	return result

static func _position(coords: Array) -> Vector3:
	return Vector3(float(coords[0]), float(coords[1]), float(coords[2]))

func _marker(caption: String, at: Vector3, tint: Color) -> Label3D:
	if DisplayServer.get_name() == "headless":
		return null
	var word := Label3D.new()
	word.text = caption
	word.position = at
	word.font = hud.get_theme_default_font()
	word.font_size = 34
	word.pixel_size = 0.0045
	word.outline_size = 5
	word.outline_modulate = Color("35535fc0")
	word.modulate = tint
	word.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	word.visibility_range_end = 13.0
	word.visibility_range_end_margin = 3.0
	add_child(word)
	return word

func nearby_contact(at: Vector3) -> String:
	var selected := ""
	var best := TALK_RADIUS_SQ
	for entry in contacts:
		if not bool(entry.get("active", true)):
			continue
		var distance := at.distance_squared_to(entry["pos"])
		if distance < best:
			best = distance
			selected = entry["id"]
	return selected

func prompt_at(at: Vector3) -> String:
	if shop_position.is_finite() and at.distance_squared_to(shop_position) < SHOP_RADIUS_SQ:
		return shop_name + "  ·  交易"
	var id := nearby_contact(at)
	return "和%s聊聊" % Bonds.person(id)["name"] if not id.is_empty() else ""

func interact(player: CharacterBody3D, time_id: String, weather_id: String) -> bool:
	var at := player.global_position
	if shop_position.is_finite() and at.distance_squared_to(shop_position) < SHOP_RADIUS_SQ:
		open_trade(time_id, weather_id)
		return true
	var id := nearby_contact(at)
	if id.is_empty():
		return false
	open_contact_dialogue(player, id, weather_id)
	return true

func is_open() -> bool:
	return is_instance_valid(layer) or is_instance_valid(contact_dialogue)

func handle_input(event: InputEvent, player: CharacterBody3D, can_open: bool) -> bool:
	if is_instance_valid(contact_dialogue):
		return contact_dialogue.handle_input(event)
	var shortcut: bool = event is InputEventKey and event.physical_keycode == KEY_B and event.pressed and not event.echo
	if is_open():
		var focused_edit := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		if focused_edit is LineEdit:
			if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
				focused_edit.release_focus()
				return true
			return false
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			if is_instance_valid(panel) and panel.has_method("handle_cancel") and panel.handle_cancel():
				return true
			close()
			return true
		if shortcut:
			if not (is_instance_valid(panel) and panel.has_method("has_sub_modal") and panel.has_sub_modal()):
				close()
			return true
		return true
	if shortcut and can_open:
		open_bonds(player)
		return true
	return false

func contact_figure(id: String) -> Node3D:
	for entry: Dictionary in contacts:
		if entry["id"] == id and entry.get("active", true):
			# 固定站位由街景日程持有，同一具名模型参与剧情和街谈。
			if entry["reuse_actor"] and is_instance_valid(population):
				return population.named_actor(id)
			return entry.get("figure")
	return null

func open_contact_dialogue(player: CharacterBody3D, id: String, weather_id: String = "clear") -> void:
	if is_open() or not CityLife.date_hold("contacts", id, GameSession.city_calendar.day_offset).is_empty():
		return
	var fig := contact_figure(id)
	if is_instance_valid(fig):
		var facing := player.global_position - fig.global_position
		if Vector2(facing.x, facing.z).length_squared() > 0.04:
			fig.rotation.y = atan2(facing.x, facing.z)
	# 对话可能在走路时打开。立即清掉漫游驱动，重力仍由角色处理。
	player.desire = Vector3.ZERO
	player.sprint_held = false
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dlg := ContactDialogue.new()
	contact_dialogue = dlg
	dlg.closed.connect(_on_contact_dialogue_closed)
	dlg.ambush_requested.connect(func(char_id: String, opener: String) -> void:
		close()
		ambush_requested.emit(char_id, opener)
	)
	dlg.weather_id = weather_id
	# 对话与漫游 HUD 同层挂载，收起地图、罗盘和底栏时卡片保持可见。
	dlg.setup(hud.get_parent(), id, close, hud.theme)
	hud.hide()

func _on_contact_dialogue_closed() -> void:
	contact_dialogue = null
	hud.show()

func open_bonds(player: CharacterBody3D, id: String = "") -> void:
	if is_open():
		return
	var page := BondPanel.new()
	page.ambush_requested.connect(func(char_id: String, opener: String) -> void:
		close()
		ambush_requested.emit(char_id, opener)
	)
	_mount(page, Rect2(82, 55, 1116, 610))
	var nearby := nearby_contact(player.global_position)
	page.setup(id if not id.is_empty() else nearby, nearby, close)

func open_trade(time_id: String, weather_id: String) -> void:
	if is_open():
		return
	var page := TradePanel.new()
	_mount(page, Rect2(128, 71, 1024, 578))
	page.setup(district_id, time_id, weather_id, close)

func _mount(page: Panel, area: Rect2) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	layer = UI.curtain(hud)
	layer.color = Color("203b5087")
	panel = page
	page.position = area.position
	page.size = area.size
	page.add_theme_stylebox_override("panel", UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 20, 1, 0.14))
	layer.add_child(page)
	UI.pop_in(page)

func close() -> void:
	if is_instance_valid(contact_dialogue):
		var dlg := contact_dialogue
		contact_dialogue = null
		dlg.close()
	if is_open():
		layer.hide()
		layer.queue_free()
		layer = null
		panel = null
