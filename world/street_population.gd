extends Node3D

const CastAvatarLoader := preload("res://world/cast_avatar_loader.gd")
const Catalog := preload("res://world/street_catalog.gd")
const Bonds := preload("res://world/bond_manager.gd")
const CULL_METERS := 52.0
const CULL_INTERVAL := 0.28
const BODY_PROFILES := {
	"student_female": {"bodies": ["fukiyose_seiri", "hanano_choubi"], "cloth": Color("d2deee"), "hair": Color("a79388")},
	"student_male": {"bodies": ["hamazura_shiage", "yobou_banka"], "cloth": Color("d2e4ee"), "hair": Color("a89986")},
	"researcher": {"bodies": ["kihara_gensei", "aihara"], "cloth": Color("e5e5ed"), "hair": Color("aab9cf")},
	"shopkeeper": {"bodies": ["hanano_choubi", "takitsubo_rikou"], "cloth": Color("f4dcb9"), "hair": Color("c2a88e")},
	"iwase": {"bodies": ["yobou_banka"], "cloth": Color("b4c7c5"), "hair": Color("c28b75")},
	"volunteer": {"bodies": ["tessou_tsuzuri", "hokaze_junko"], "cloth": Color("cddceb"), "hair": Color("c4b19e")},
	"port_engineer": {"bodies": ["saku_tatsuhiko", "professor_member"], "cloth": Color("c6dbda"), "hair": Color("b1afa4")},
}
const ROUTINE_STOPS := {"head_home": 1.5, "browse": 5.5, "wait": 9.0, "shift": 3.5, "inspect": 7.0}
const ROUTINE_LINES := {
	"head_home": "今天下课晚了一点。我去车站看看，还赶得上这一班。",
	"browse": "趁人还少，我想顺着这边的店铺慢慢逛一圈。",
	"shift": "快到交班时间了。我去看一眼外面的交接点，再回来把记录给下一班。",
	"inspect": "我在巡一圈公开过道。等客人都到了，就按现在标出来的路线走。",
	"wait": "我在等下一班车。你先走吧，我还想吹一会儿风。",
	"shelter": "我在这儿等雨小一点。雨棚里面还有位置。",
}

var routes: Array[Dictionary] = []
var cull_timer := 0.0
var dialogue_focus := Vector3.INF
var dialogue_camera := Vector3.INF
var dialogue_actor: Node3D
static var _paint_profiles: Dictionary = {}

static func warm_cast() -> void:
	var district := _current_district()
	for role: String in BODY_PROFILES:
		CastAvatarLoader.builtin_scene(_civilian_body(BODY_PROFILES[role], district))

static func make_cast(role: String, gait: StringName) -> Node3D:
	var profile: Dictionary = BODY_PROFILES[role]
	var body := _civilian_body(profile, _current_district())
	var key := role + "/" + body
	# 同一槽位与素体共用着色材质。骨架、播放状态与昼夜补光仍属于各个实例。
	if not _paint_profiles.has(key):
		_paint_profiles[key] = {"vroid": true, "outline_pixels": 0.82, "shared_materials": {},
			"palette": {&"cloth": profile["cloth"], &"hair": profile["hair"]}}
	return CastAvatarLoader.instantiate_pedestrian(CastAvatarLoader.builtin_scene(body), role, gait, _paint_profiles[key], CULL_METERS + 8.0)

static func _civilian_body(profile: Dictionary, district: int) -> String:
	var bodies: Array = profile["bodies"]
	var primary := str(bodies[0])
	var home := int(Bonds.person(primary).get("district", -1))
	return str(bodies[1]) if bodies.size() > 1 and home == district else primary

static func _current_district() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var session := tree.root.get_node_or_null("GameSession") if tree != null else null
	return int(session.get("current_open_district")) if session != null else 7

static func player_of(actor: Node3D) -> AnimationPlayer:
	return actor.find_child("AnimationPlayer", true, false) as AnimationPlayer

static func play(actor: Node3D, gait: StringName, blend: float = 0.0) -> void:
	var animation := player_of(actor)
	if animation != null and animation.has_animation(gait):
		if gait in [&"Idle", &"Walk"]:
			animation.get_animation(gait).loop_mode = Animation.LOOP_LINEAR
		if animation.current_animation != gait:
			animation.play(gait, blend)

func add_route(a: Vector3, b: Vector3, role: String, yaw: float = 0.0, chat: bool = true, routine: Dictionary = {}, cast_id: String = "") -> void:
	var index := routes.size()
	var stationary := a.is_equal_approx(b)
	var speed := 0.0 if stationary else 0.91 + float(index % 4) * 0.11
	var phase := fposmod(float(index) * 0.53, 2.0)
	var gait := &"Idle" if stationary else &"Walk"
	var figure := CastAvatarLoader.instantiate_avatar(cast_id, gait)
	if figure == null:
		figure = make_cast(role, gait)
	figure.position = _route_position(a, b, phase)
	figure.rotation.y = yaw
	var animation := player_of(figure)
	animation.speed_scale = 1.0 if stationary else speed / 1.13
	animation.active = false
	figure.hide()
	add_child(figure)
	routes.append({"a": a, "b": b, "rate": speed / maxf(a.distance_to(b), 0.1), "phase": phase, "cast_id": cast_id,
		"figure": figure, "animation": animation, "nearby": false, "role": role, "talk_index": index,
		"stationary": stationary, "chat": chat, "routine": routine, "wait": 0.0,
		"routine_pos": figure.position, "activity": ""})

func named_actor(cast_id: String) -> Node3D:
	for route: Dictionary in routes:
		if route["cast_id"] == cast_id:
			return route["figure"]
	return null

func set_stop_active(at: Vector3, enabled: bool) -> void:
	for route: Dictionary in routes:
		if route["stationary"] and route["a"] == at:
			route["unavailable"] = not enabled
			if not enabled:
				route["figure"].hide()
				route["animation"].active = false
			cull_timer = 0.0
			return

func nearby(at: Vector3) -> Dictionary:
	var closest := 2.35 * 2.35
	var result := {}
	for route in routes:
		var actor: Node3D = route["figure"]
		var distance := at.distance_squared_to(actor.global_position)
		if route["chat"] and actor.visible and distance < closest:
			closest = distance
			result = route
	return result

func talk_name(route: Dictionary) -> String:
	return route["routine"].get("name", Catalog.role(route["role"])["name"])

func talk_line(route: Dictionary, district_id: int, follow_up: String = "") -> String:
	if not follow_up.is_empty() and (route["routine"].has("name") or (district_id != 7 and int(route["talk_index"]) % 3 == 0)):
		route["talk_index"] = int(route["talk_index"]) + 1
		return follow_up
	var activity: String = route["activity"]
	if ROUTINE_LINES.has(activity):
		return ROUTINE_LINES[activity]
	var lines: Dictionary = Catalog.role(route["role"])["lines"]
	var local: Array = lines.get(str(district_id), lines.values()[0])
	var index: int = route["talk_index"]
	route["talk_index"] = index + 1
	return local[index % local.size()]

static func _route_position(a: Vector3, b: Vector3, phase: float) -> Vector3:
	return a.lerp(b, phase if phase <= 1.0 else 2.0 - phase)

func tick(delta: float, player_pos: Vector3, minute: int = 810, weather: String = "clear", roaming: bool = false) -> void:
	cull_timer -= delta
	var update_cull := cull_timer <= 0.0
	if update_cull:
		cull_timer = CULL_INTERVAL
	for route in routes:
		if route.get("unavailable", false):
			continue
		var figure: Node3D = route["figure"]
		var animation: AnimationPlayer = route["animation"]
		if not route["routine"].is_empty():
			_tick_routine(route, player_pos, minute, weather, roaming, delta, update_cull)
			continue
		var a: Vector3 = route["a"]
		var b: Vector3 = route["b"]
		var cycle: float = route["phase"]
		var speaking := figure == dialogue_actor
		var paused := speaking or (dialogue_focus.is_finite() and _route_position(a, b, cycle).distance_squared_to(dialogue_focus) <= 16.0)
		if not paused:
			cycle = fposmod(cycle + delta * float(route["rate"]), 2.0)
		var desired := _route_position(a, b, cycle)
		if dialogue_focus.is_finite() and desired.distance_squared_to(dialogue_focus) <= 16.0:
			paused = true
			cycle = route["phase"]
			desired = _route_position(a, b, cycle)
		route["phase"] = cycle
		if update_cull:
			route["nearby"] = player_pos.distance_squared_to(desired) < CULL_METERS * CULL_METERS
		var visible_now: bool = speaking or (route["nearby"] and not (paused and _blocks_dialogue(desired)))
		if figure.visible != visible_now:
			figure.visible = visible_now
			if visible_now:
				figure.position = desired
				figure.reset_physics_interpolation()
		animation.active = figure.visible and (speaking or not paused)
		if speaking:
			play(figure, &"Idle", 0.18)
		if figure.visible and not paused and not route["stationary"]:
			play(figure, &"Walk", 0.18)
			figure.position = desired
			var direction := (b - a) if cycle <= 1.0 else (a - b)
			figure.rotation.y = lerp_angle(figure.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 9.0))

func _tick_routine(route: Dictionary, player_pos: Vector3, minute: int, weather: String, roaming: bool, delta: float, update_cull: bool) -> void:
	var profile: Dictionary = route["routine"]
	var hours: Array = profile["hours"]
	var scheduled: bool = roaming and posmod(minute - int(hours[0]), 1440) < posmod(int(hours[1]) - int(hours[0]), 1440)
	var figure: Node3D = route["figure"]
	var animation: AnimationPlayer = route["animation"]
	var speaking := figure == dialogue_actor
	if not scheduled and not speaking:
		figure.hide()
		animation.active = false
		return
	var at: Vector3 = route["routine_pos"]
	var paused := speaking or (dialogue_focus.is_finite() and at.distance_squared_to(dialogue_focus) <= 16.0)
	var shelter: Array = profile.get("rain", [])
	var sheltering := weather == "rain" and not shelter.is_empty()
	var a: Vector3 = route["a"]
	var b: Vector3 = route["b"]
	var phase: float = route["phase"]
	var destination: Vector3 = b if phase < 1.0 else a
	var activity: String = profile["activity"]
	if sheltering:
		destination = Vector3(shelter[0], shelter[1], shelter[2])
		activity = "shelter"
	var offset := destination - at
	var distance := offset.length()
	var moving: bool = not paused and distance > 0.05 and (sheltering or route["wait"] <= 0.0)
	if moving:
		# 切换天气时保留当前位置，沿人行道走向雨棚。
		at = at.move_toward(destination, delta * float(route["rate"]) * a.distance_to(b))
	elif not paused and not sheltering:
		if distance <= 0.05 and route["wait"] <= 0.0:
			route["phase"] = 1.0 if phase < 1.0 else 0.0
			route["wait"] = ROUTINE_STOPS[activity]
		else:
			route["wait"] = maxf(0.0, float(route["wait"]) - delta)
	route["activity"] = activity
	route["routine_pos"] = at
	if update_cull:
		route["nearby"] = player_pos.distance_squared_to(at) < CULL_METERS * CULL_METERS
	var visible_now: bool = speaking or (route["nearby"] and not (paused and _blocks_dialogue(at)))
	var newly_visible := visible_now and not figure.visible
	figure.visible = visible_now
	animation.active = visible_now
	if not visible_now:
		return
	figure.position = at
	play(figure, &"Walk" if moving else &"Idle", 0.18)
	if newly_visible:
		figure.reset_physics_interpolation()
	if moving:
		figure.rotation.y = lerp_angle(figure.rotation.y, atan2(offset.x, offset.z), 1.0 - exp(-delta * 9.0))

func _blocks_dialogue(at: Vector3) -> bool:
	if not dialogue_camera.is_finite():
		return false
	var feet := Vector3(at.x, 0.0, at.z)
	var eye := Vector3(dialogue_camera.x, 0.0, dialogue_camera.z)
	var subject := Vector3(dialogue_focus.x, 0.0, dialogue_focus.z)
	return feet.distance_squared_to(Geometry3D.get_closest_point_to_segment(feet, eye, subject)) < 1.22 * 1.22
