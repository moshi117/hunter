extends Node3D

const UI := preload("res://interface.gd")
const Trade := preload("res://world/trade_manager.gd")
const Bonds := preload("res://world/bond_manager.gd")
const TradePanel := preload("res://world/trade_panel.gd")
const BondPanel := preload("res://world/bond_panel.gd")
const People := preload("res://world/street_population.gd")
const RefinedCast := preload("res://refined_cast.gd")
const SHOP_RADIUS_SQ := 1.35 * 1.35
const TALK_RADIUS_SQ := 2.4 * 2.4
const CONTACT_ROLES := {
	"misaka_mikoto": "student_female",
	"saten_ruiko": "student_female",
	"uiharu_kazari": "volunteer",
	"tsuchimikado_maika": "shopkeeper",
	"fukiyose_seiri": "volunteer",
}

var district_id: int
var hud: Control
var layer: Control
var shop_position := Vector3.INF
var shop_name := ""
var contacts: Array[Dictionary] = []
var pins: Array[Dictionary] = []
var panel: Panel

func setup(district: int, hud_root: Control) -> void:
	district_id = district
	hud = hud_root
	var market := Trade.shop(district)
	if not market.is_empty():
		shop_position = _position(market["position"])
		shop_name = str(market["name"])
		_marker("¥ · " + shop_name, _position(market["fixture"]) + Vector3.UP * 0.30, Color("ffe1aa"))
		pins.append({"pos": shop_position, "kind": "merchant", "label": shop_name})
	People.warm_cast()
	for id: String in Bonds.catalog()["people"]:
		var profile := Bonds.person(id)
		if int(profile["district"]) != district or not GameSession.bonds.contact_available(id, GameSession.public_story_day()):
			continue
		var at := _position(profile["position"])
		contacts.append({"id": id, "pos": at})
		pins.append({"pos": at, "kind": "bond", "label": profile["name"]})
		if not bool(profile.get("reuse_actor", false)):
			var figure: Node3D
			if id == "shiramine_shiori":
				var cast := RefinedCast.new()
				cast.captain = false
				figure = cast
			else:
				figure = People.make_cast(CONTACT_ROLES.get(id, "student_female"), &"Idle")
			figure.position = at
			figure.rotation.y = -0.45
			add_child(figure)
		_marker(profile["name"], at + Vector3.UP * 1.97, Color("c2f7e4"))

static func _position(coords: Array) -> Vector3:
	return Vector3(float(coords[0]), float(coords[1]), float(coords[2]))

func _marker(caption: String, at: Vector3, tint: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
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

func nearby_contact(at: Vector3) -> String:
	var selected := ""
	var best := TALK_RADIUS_SQ
	for entry in contacts:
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
	open_bonds(player, id)
	return true

func is_open() -> bool:
	return is_instance_valid(layer)

func handle_input(event: InputEvent, player: CharacterBody3D, can_open: bool) -> bool:
	var shortcut: bool = event is InputEventKey and event.physical_keycode == KEY_B and event.pressed and not event.echo
	if is_open():
		if shortcut or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close()
		return true
	if shortcut and can_open:
		open_bonds(player)
		return true
	return false

func open_bonds(player: CharacterBody3D, id: String = "") -> void:
	if is_open():
		return
	var page := BondPanel.new()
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
	if is_open():
		layer.hide()
		layer.queue_free()
		layer = null
		panel = null
