extends Node3D

const Threads := preload("res://world/terminal_threads.gd")
const Bonds := preload("res://world/bond_manager.gd")
const AiChat := preload("res://world/ai_chat_client.gd")
const TALK_DISTANCE_SQ := 3.0 * 3.0
const MARKER_RANGE := 48.0
const PIN_PREFIX := "field_event_"

var hub: Node
var interactions: Node3D
var operation_id := ""
var config: Dictionary
var scene: Dictionary
var subject: Node3D
var marker: Node3D
var showing_dialogue := false
var clearance_docket: BoneAttachment3D

func setup(owner_hub: Node, rpg: Node3D, district_id: int) -> void:
	hub = owner_hub
	interactions = rpg
	for id: String in Threads.catalog()["field_events"]:
		var event: Dictionary = Threads.catalog()["field_events"][id]
		var encounter: Dictionary = event["encounters"].get(str(district_id), {})
		if not encounter.is_empty():
			operation_id = id
			config = event
			scene = encounter
			_build_marker()
			break
	refresh()

func refresh() -> void:
	if not is_instance_valid(marker):
		return
	var pending := GameSession.terminal_threads.field_event_pending(operation_id, GameSession.city_calendar.day_offset)
	var time_matches: bool = not config.get("night", false) or hub.current_time_slot == "night"
	subject = interactions.contact_figure(scene["cast"][0]) if pending and time_matches else null
	marker.visible = is_instance_valid(subject) and not showing_dialogue
	if marker.visible:
		marker.global_position = subject.global_position
		marker.reset_physics_interpolation()
	elif hub.tracked_pin_id == PIN_PREFIX + operation_id:
		hub.clear_waypoint()

func map_pin() -> Dictionary:
	if not is_instance_valid(marker) or not marker.visible:
		return {}
	return {"id": PIN_PREFIX + operation_id, "pos": marker.global_position,
		"kind": "street_event", "label": config["title"]}

func prompt_at(at: Vector3) -> String:
	if is_instance_valid(marker) and marker.visible and at.distance_squared_to(marker.global_position) < TALK_DISTANCE_SQ:
		return "终端联动 · " + str(config["title"])
	return ""

func interact(player: CharacterBody3D) -> bool:
	if prompt_at(player.global_position).is_empty():
		return false
	showing_dialogue = true
	refresh()
	interactions.stage_field_dialogue(scene["cast"], subject.global_position)
	var companion: Node3D = interactions.contact_figure(scene["cast"][1]) if scene["cast"].size() > 1 else null
	if is_instance_valid(companion):
		var facing := player.global_position - companion.global_position
		companion.rotation.y = atan2(facing.x, facing.z)
	hub._open_street_dialogue(_turn(0), subject)
	if not is_instance_valid(hub.street_dialogue):
		_dialogue_closed()
		return false
	if operation_id == "restore_clearance":
		_attach_clearance_docket()
	hub.street_dialogue.closed.connect(_dialogue_closed)
	return true

func _build_marker() -> void:
	marker = Node3D.new()
	marker.name = "FieldEventMarker"
	add_child(marker)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffc979")
	gold.emission_enabled = true
	gold.emission = Color("ffd393")
	gold.emission_energy_multiplier = 1.3
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.66
	ring_mesh.outer_radius = 0.72
	ring.mesh = ring_mesh
	ring.material_override = gold
	ring.position.y = 0.063
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visibility_range_end = MARKER_RANGE
	marker.add_child(ring)
	var indicator := Label3D.new()
	indicator.font = hub.font
	indicator.text = "◆  " + str(config["title"])
	indicator.position.y = 2.45
	indicator.modulate = Color("ffdc9a")
	indicator.outline_modulate = Color("172739")
	indicator.font_size = 44
	indicator.outline_size = 10
	indicator.pixel_size = 0.0062
	indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	indicator.visibility_range_end = MARKER_RANGE
	marker.add_child(indicator)

func _attach_clearance_docket() -> void:
	var skeleton: Skeleton3D = subject.get("skeleton")
	if skeleton == null or skeleton.find_bone("J_Bip_R_Hand") < 0:
		return
	clearance_docket = BoneAttachment3D.new()
	clearance_docket.name = "ClearanceDocket"
	clearance_docket.bone_name = "J_Bip_R_Hand"
	skeleton.add_child(clearance_docket)
	var world: Node3D = hub.world_root
	var paper: Node3D = world.node_at(clearance_docket, Vector3(0.032, -0.023, 0.048))
	paper.rotation_degrees = Vector3(-10.0, -18.0, -18.0)
	world.part(paper, 0, 0.015, 0, 0.137, 0.197, 0.006, world.material("e5d5ae", 0.85, 0, 0.17), false)
	var ink: Material = world.material("758487")
	for row in 3:
		world.part(paper, -0.008, 0.066 - row * 0.028, 0.004, 0.087, 0.005, 0.002, ink, false)
	world.part(paper, 0.037, -0.041, 0.004, 0.024, 0.024, 0.002, world.material("b26b55"), false)

func _turn(index: int) -> Dictionary:
	var line: Dictionary = scene["turns"][index]
	var result := {"title": config["title"], "speaker": Bonds.person(scene["cast"][line["actor"]])["name"],
		"line": line["line"], "ambient": true, "roomy": true}
	if index + 1 < scene["turns"].size():
		result["options"] = [{"label": "继续"}]
		result["choose"] = func(_choice: int) -> Dictionary: return {"turn": _turn(index + 1)}
	else:
		result["options"] = config["routes"]
		result["choose"] = _choose
	return result

func _choose(index: int) -> Dictionary:
	var route: Dictionary = config["routes"][index]
	var response: Dictionary = scene["responses"][index]
	if route.get("battle", false):
		# 先让街谈退场、恢复界面，再用同一次选择进入战斗覆盖层。
		return {"after_close": _start_battle.bind(route, response)}
	return GameSession.tavern.resolve_field_event(operation_id, scene["cast"], config["title"], route, response)

func _dialogue_closed() -> void:
	if is_instance_valid(clearance_docket):
		clearance_docket.queue_free()
		clearance_docket = null
	interactions.stage_field_dialogue([])
	showing_dialogue = false
	refresh()

func _start_battle(route: Dictionary, response: Dictionary) -> void:
	var id: String = scene["cast"][0]
	var profile := AiChat.persona(id)
	var enemy := {"cast_id": id, "name": Bonds.person(id)["name"],
		"hp": int(profile.get("ambush_hp", 95)), "role": profile.get("ambush_role", "student_female")}
	if is_instance_valid(marker):
		marker.hide()
	if not hub.open_turn_battle(config["title"], enemy, _finish_battle.bind(route, response)):
		refresh()

func _finish_battle(outcome: String, route: Dictionary, response: Dictionary) -> void:
	if outcome == "victory":
		var result: Dictionary = GameSession.tavern.resolve_field_event(operation_id, scene["cast"], config["title"], route, response)
		hub.show_toast(result["reply"] if result["ok"] else result["message"], 4.2)
	refresh()
