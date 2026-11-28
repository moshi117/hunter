extends Node3D

const Population := preload("res://world/street_population.gd")
const Catalog := preload("res://world/street_catalog.gd")
const Trade := preload("res://world/trade_manager.gd")
const Encounters := preload("res://world/city_encounters.gd")
const EventWriter := preload("res://world/city_event_writer.gd")
const Registry := preload("res://world/world_registry.gd")
const CityLife := preload("res://world/city_life.gd")
const Commissions := preload("res://world/street_commissions.gd")
const COMMISSION_DRAW_ODDS := 0.20
const RUNNER_SPEED := 2.75
const CITY_TOUCH_RADIUS := 2.35
const CITY_ACT_SECONDS := 72.0
const MIN_METERS := 35.0
const MAX_METERS := 75.0
const SEARCH_RETRY := 4.0

signal discovered(title: String)
signal resolved(pin_id: String, message: String)
signal conversation_requested(spec: Dictionary, subject: Node3D)

var sites: Array[Vector3] = []
var station_name := "电车站"
var district := 0
var world_root: Node3D
var rng := RandomNumberGenerator.new()
var seconds_until_event := 0.0
var current: Dictionary = {}
var last_site := Vector3.INF
var serial := 0
var actor: Node3D
var beacon: Label3D
var remaining := 0.0
var sparring_player: CharacterBody3D
var entry_health := 0
var figures: Dictionary = {}
var props: Dictionary = {}
var timing: Dictionary
var district_events: Array[Dictionary] = []
var market_time := "day"
var weather := "clear"
var challenge_active := false
var checkpoint := 0
var challenge_marker: Node3D
var blocked := false
var linger_after_reply: Node3D
var obstacle := BoxShape3D.new()
var clearance := PhysicsShapeQueryParameters3D.new()
var city_definitions: Array[Dictionary] = []
var writer: EventWriter
var city_partner: Node3D
var city_marker: Label3D
var city_phase := ""
var city_target_index := 0

func configure(parent_world: Node3D, district_id: int, station: String, authored_sites: Array[Vector3], ambient_life: Node3D) -> void:
	world_root = parent_world
	district = district_id
	station_name = station
	sites = authored_sites
	timing = Catalog.data()["timing"]
	for definition: Dictionary in Catalog.data()["events"]:
		if float(district_id) in definition["districts"]:
			district_events.append(definition)
	city_definitions = Encounters.definitions(district_id)
	writer = EventWriter.new()
	add_child(writer)
	rng.randomize()
	seconds_until_event = _delay("first")
	set_physics_process(false)
	for role: String in Catalog.data()["cast"]:
		figures[role] = Population.make_cast(role, &"Idle")
	figures["robot"] = ambient_life.make_cleaner(Color("ff8b66"))
	for figure: Node3D in figures.values():
		add_child(figure)
		_set_figure_active(figure, false)
	props["balloon"] = _make_prop(SphereMesh.new(), Vector3(0.28, 0.36, 0.28), Color("f3c98f"))
	props["beacon"] = _make_prop(CylinderMesh.new(), Vector3(0.19, 0.56, 0.19), Color("8befdc"))
	beacon = Label3D.new()
	beacon.text = "◆"
	beacon.font_size = 64
	beacon.pixel_size = 0.006
	beacon.outline_size = 7
	beacon.modulate = Color("dfb5ff")
	beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	beacon.visibility_range_end = 90.0
	beacon.hide()
	add_child(beacon)
	city_marker = Label3D.new()
	city_marker.font_size = 28
	city_marker.pixel_size = 0.004
	city_marker.outline_size = 6
	city_marker.modulate = Color("fce5bf")
	city_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	city_marker.visibility_range_end = 38.0
	city_marker.hide()
	add_child(city_marker)
	clearance.shape = obstacle
	clearance.collision_mask = 1

func _make_prop(mesh: PrimitiveMesh, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	var pigment := StandardMaterial3D.new()
	pigment.albedo_color = tint
	pigment.roughness = 0.82
	pigment.emission_enabled = true
	pigment.emission = tint
	pigment.emission_energy_multiplier = 0.44
	mark.mesh = mesh
	mark.scale = dimensions
	mark.material_override = pigment
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.hide()
	return mark

func _delay(key: String) -> float:
	var limits: Array = timing[key]
	return rng.randf_range(float(limits[0]), float(limits[1]))

func _set_figure_active(figure: Node3D, enabled: bool) -> void:
	figure.visible = enabled
	var animation := Population.player_of(figure)
	if animation != null:
		animation.active = enabled

func close_conversation() -> void:
	blocked = false
	if is_instance_valid(linger_after_reply):
		_set_figure_active(linger_after_reply, false)
		linger_after_reply = null

func tick_roam(delta: float, player_pos: Vector3) -> void:
	if current.is_empty():
		if GameSession.city_life_unlocked() and DisplayServer.get_name() != "headless":
			_prepare_online()
		seconds_until_event -= delta
		if seconds_until_event <= 0.0 and not spawn_near(player_pos):
			seconds_until_event = SEARCH_RETRY
		return
	if is_instance_valid(sparring_player) or blocked:
		return
	remaining -= delta
	if current["kind"] == "city":
		_tick_city(delta, player_pos)
		return
	if remaining <= 0.0:
		retire("挑战时间已到" if challenge_active else "街头事件已结束")
	elif not challenge_active and not eligible(current["definition"]):
		retire("现场活动已结束")
	elif challenge_active:
		_move_challenge_target()

func eligible(definition: Dictionary) -> bool:
	return Catalog.available(definition, district, market_time, weather, GameSession.public_story_day(), GameSession.city_calendar.day_offset)

func spawn_near(player_pos: Vector3, requested_id: String = "") -> bool:
	if not current.is_empty() or sites.is_empty():
		return false
	var queue: Array[Dictionary] = []
	var now := Time.get_ticks_msec()
	var candidates := district_events.duplicate()
	if GameSession.city_life_unlocked():
		candidates.append_array(city_definitions)
	for definition in candidates:
		var key: String = definition["id"]
		if key == "station_bag" and GameSession.street_outcome_today(district, key):
			continue
		if (requested_id.is_empty() or key == requested_id) and eligible(definition) and now >= int(GameSession.street_event_revisit.get(key, 0)):
			queue.append(definition)
	if queue.is_empty() and requested_id != ("commission_%d" % district):
		return false
	for index in range(queue.size() - 1, 0, -1):
		var swap := rng.randi_range(0, index)
		var entry := queue[index]
		queue[index] = queue[swap]
		queue[swap] = entry
	if GameSession.street_commission_available():
		var local := Commissions.local_offer(district, rng.randi_range(0, Commissions.stop(district).get("routes", [0]).size() - 1))
		if not local.is_empty() and now >= int(GameSession.street_event_revisit.get(local["id"], 0)) \
				and (requested_id == local["id"] or (requested_id.is_empty() and rng.randf() < COMMISSION_DRAW_ODDS)):
			queue.push_front(local)
	if requested_id.is_empty() and GameSession.city_life_unlocked():
		var online := writer.take(_context())
		if not online.is_empty() and (online["genre"] != "commission" or GameSession.street_commission_available()) \
				and not Encounters.is_repeat(online["title"], GameSession.recent_city_events):
			queue.push_front(_online_definition(online))
	for definition: Dictionary in queue:
		var spawn_sites: Array[Vector3] = sites
		if definition.has("sites"):
			spawn_sites = []
			for point: Array in definition["sites"]:
				spawn_sites.append(_city_point(point))
		var first := rng.randi_range(0, spawn_sites.size() - 1)
		for index in spawn_sites.size():
			var site := spawn_sites[(index + first) % spawn_sites.size()]
			var meters := player_pos.distance_to(site)
			if meters < MIN_METERS - 1.0 or meters > MAX_METERS + 1.0 or (site == last_site and requested_id.is_empty()):
				continue
			var radius := 3.2 if definition["kind"] == "spar" or definition.get("mode") == "moving" else 1.0
			var ground := _clear_ground(site, radius)
			var walk_dist := player_pos.distance_to(ground)
			if walk_dist < MIN_METERS or walk_dist > MAX_METERS:
				continue
			var targets: Array[Vector3] = []
			for offset: Array in definition.get("offsets", []):
				var point := ground + Vector3(float(offset[0]), float(offset[1]), float(offset[2]))
				var patrol := _clear_ground(point, 0.72)
				if patrol.is_finite():
					targets.append(patrol)
			if targets.size() != definition.get("offsets", []).size():
				continue
			if definition["kind"] == "city":
				targets = _city_targets(definition, ground)
				if targets.is_empty() and definition["genre"] in ["search", "delivery", "pursuit"]:
					continue
			last_site = site
			_spawn(definition, ground, player_pos, targets)
			return true
	last_site = Vector3.INF
	return false

func _spawn(definition: Dictionary, ground: Vector3, player_pos: Vector3, targets: Array[Vector3]) -> void:
	serial += 1
	GameSession.street_event_revisit[definition["id"]] = Time.get_ticks_msec() + roundi(float(timing["repeat"]) * 1000.0)
	current = {"id": "street_%02d_%d" % [district, serial], "kind": definition["kind"], "pos": ground, "definition": definition, "targets": targets}
	remaining = float(definition.get("lifetime", timing["lifetime"]))
	var direction := player_pos - ground
	actor = figures[definition["actor"]]
	actor.position = ground
	actor.rotation.y = atan2(direction.x, direction.z)
	actor.reset_physics_interpolation()
	_set_figure_active(actor, true)
	_place_beacon(ground, 2.05)
	if definition["kind"] == "city":
		GameSession.remember_city_event(definition["title"])
		_begin_city(definition, ground)
	discovered.emit(definition["title"])

func _place_beacon(origin: Vector3, height: float) -> void:
	beacon.position = origin + Vector3.UP * height
	beacon.reset_physics_interpolation()
	beacon.show()

func _clear_ground(site: Vector3, radius: float) -> Vector3:
	var physics := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(site + Vector3.UP * 1.7, site - Vector3.UP * 1.1, 1)
	var hit := physics.intersect_ray(ray)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.88:
		return Vector3.INF
	var pos: Vector3 = hit["position"]
	if absf(pos.y - site.y) > 0.62:
		return Vector3.INF
	obstacle.size = Vector3(radius * 2.0, 1.55, radius * 2.0)
	clearance.transform.origin = pos + Vector3.UP * 0.90
	return pos if physics.intersect_shape(clearance, 1).is_empty() else Vector3.INF

func map_pin() -> Dictionary:
	if current.is_empty() or is_instance_valid(sparring_player):
		return {}
	var at: Vector3 = challenge_marker.position if challenge_active else current["pos"]
	if city_phase in ["follow", "searching", "delivering"]:
		at = _city_destination()
	return {"id": current["id"], "kind": "street_event", "label": current["definition"]["title"], "pos": at}

func prompt_at(player_pos: Vector3) -> String:
	if current.is_empty() or is_instance_valid(sparring_player) or blocked:
		return ""
	if challenge_active:
		if player_pos.distance_squared_to(challenge_marker.position) > 4.0:
			return ""
		if not _can_touch_target():
			return "等待目标进入可操作范围"
		return "确认校准点" if current["definition"].get("mode") == "checkpoints" else "触及目标"
	if not city_phase.is_empty():
		var target_prompt := _city_target_prompt(player_pos)
		if not target_prompt.is_empty():
			return target_prompt
		if city_phase in ["searching", "delivering", "follow"]:
			return ""
	if player_pos.distance_squared_to(actor.position) > 7.3:
		return ""
	return current["definition"]["prompt"]

func challenge_status() -> String:
	if not challenge_active:
		return ""
	var data: Dictionary = current["definition"]
	var label: String = data["title"]
	if data.get("mode") == "checkpoints":
		label += "  ·  %d / %d" % [checkpoint, current["targets"].size()]
	return "%s  ·  %d 秒" % [label, ceili(remaining)]

func interact(player: CharacterBody3D) -> bool:
	if prompt_at(player.global_position).is_empty():
		return false
	if not city_phase.is_empty() and not _city_target_prompt(player.global_position).is_empty():
		_reach_city_target()
		return true
	if challenge_active:
		if _can_touch_target():
			_reach_target()
		return true
	var data: Dictionary = current["definition"]
	if not eligible(data):
		retire("现场活动已结束")
		return true
	var role: String = data["actor"] if data["actor"] != "robot" else "researcher"
	var options: Array = Encounters.options(data) if data["kind"] == "city" else data.get("options", []).duplicate()
	if options.is_empty():
		if data["kind"] == "sale":
			var offer: Dictionary = data["offer"]
			options = [{"label": "买入 %s · ¥%d" % [Trade.item(offer["item"])["name"], int(offer["price"])]}]
		else:
			options = [{"label": data["prompt"]}]
		options.append({"label": "稍后再来"})
	blocked = true
	var line: String = data["line"]
	if data.get("genre") == "commission":
		var route: Array = Commissions.stop(district)["routes"][int(data["plan"]["route"])]
		line += "\n路线 · %02d 区 → %02d 区" % [int(route[0]), int(route[1])]
	conversation_requested.emit({"title": data["title"], "speaker": Catalog.role(role)["name"], "portrait_id": role,
		"line": line, "options": options, "choose": select.bind(player, current["id"])}, actor)
	return true

func select(index: int, player: CharacterBody3D, pin: String) -> Dictionary:
	if current.get("id", "") != pin:
		return {"ok": false, "message": "现场活动已结束"}
	var data: Dictionary = current["definition"]
	if not eligible(data):
		retire("现场活动已结束")
		return {"ok": false, "message": "现场活动已结束"}
	var kind: String = data["kind"]
	if kind == "city":
		return _choose_city(index)
	if kind != "choice" and index > 0:
		return {}
	match kind:
		"choice":
			var option: Dictionary = data["options"][index]
			complete(data["done"], option["reward"])
			return {"reply": option["reply"]}
		"sale":
			var sale := GameSession.buy_street_offer(data["offer"])
			if not sale["ok"]:
				return sale
			complete(data["done"], data["reward"])
		"challenge":
			_start_challenge()
		"spar":
			if not _start_spar(player, data):
				return {"ok": false, "message": "附近正在演练，稍后再来。"}
		_:
			complete(data["done"].replace("{station}", station_name), data["reward"])
			return {"reply": data["reply"]}
	return {}

func _context() -> String:
	return "%d:%d:%s:%s" % [district, GameSession.city_calendar.day_offset, market_time, weather]

func _prepare_online() -> void:
	if seconds_until_event <= 0.0 or not writer.can_prepare(_context()):
		return
	var school: Dictionary = Registry.get_district(district)
	var bulletin := CityLife.bulletin_entry(GameSession.city_calendar)
	writer.prepare(_context(), str(school.get("name", station_name)), GameSession.city_calendar.date_label(GameSession.city_calendar.day_offset),
		Registry.get_time_label(market_time), Registry.weather_name(weather), city_definitions, {}, str(bulletin.get("title", "")),
		Commissions.route_context(district) if GameSession.street_commission_available() else "", GameSession.recent_city_events)

func _online_definition(recipe: Dictionary) -> Dictionary:
	return recipe.merged({"id": "city_generated", "kind": "city", "min_day": 2, "districts": [float(district)],
		"prompt": "听听发生了什么",
		"done": "街头小事已处理", "lifetime": 95.0, "source": "api"})

static func _city_point(coords: Array) -> Vector3:
	return Vector3(coords[0], coords[1], coords[2])

func _city_targets(definition: Dictionary, ground: Vector3) -> Array[Vector3]:
	var mode: String = definition["genre"]
	if mode in ["text", "choice", "commission"]:
		return []
	var goal: Array = definition.get("goal", [])
	if not goal.is_empty():
		return _walkable_city_path(ground, _city_point(goal))
	var heading := rng.randf_range(0.0, TAU)
	for direction in 8:
		var angle := heading + float(direction) * TAU / 8.0
		var reach := 15.0 if mode == "pursuit" else (10.0 if mode == "delivery" else 8.0)
		var path := _walkable_city_path(ground, ground + Vector3(sin(angle), 0.0, cos(angle)) * reach)
		if not path.is_empty():
			return path
	return []

func _walkable_city_path(start: Vector3, target: Vector3) -> Array[Vector3]:
	var path: Array[Vector3] = []
	var sections := maxi(2, ceili(start.distance_to(target) / 1.8))
	for index in range(1, sections + 1):
		var point := _clear_ground(start.lerp(target, float(index) / float(sections)), 0.5)
		if not point.is_finite():
			return []
		path.append(point)
	return path

func _begin_city(data: Dictionary, ground: Vector3) -> void:
	city_phase = "offer"
	city_target_index = 0
	if data["genre"] == "pursuit":
		var partner_role: String = data.get("partner", "student_female" if data["actor"] == "student_male" else "student_male")
		city_partner = figures[partner_role]
		city_partner.position = current["targets"][0]
		city_partner.reset_physics_interpolation()
		_set_figure_active(city_partner, true)
		city_target_index = 1
		city_marker.text = "有人在喊" if data["id"] == "station_bag" else "留意那边"
		city_marker.position = ground + Vector3.UP * 2.35
		city_marker.show()

func _tick_city(delta: float, player_pos: Vector3) -> void:
	var data: Dictionary = current["definition"]
	if remaining <= 0.0 or player_pos.distance_squared_to(current["pos"]) > 120.0 * 120.0:
		leave_district()
		return
	if data["genre"] == "pursuit":
		var points: Array = current["targets"]
		if city_target_index < points.size():
			var point: Vector3 = points[city_target_index]
			var offset := point - city_partner.position
			if offset.length_squared() <= 0.0144:
				city_target_index += 1
			else:
				city_partner.rotation.y = atan2(offset.x, offset.z)
				city_partner.position = city_partner.position.move_toward(point, RUNNER_SPEED * delta)
				Population.play(city_partner, &"Walk", 0.12)
		else:
			Population.play(city_partner, &"Idle", 0.18)
		if city_phase == "follow":
			_place_beacon(city_partner.position, 2.05)

func _city_destination() -> Vector3:
	if is_instance_valid(city_partner):
		return city_partner.position
	var targets: Array = current["targets"]
	return targets[city_target_index]

func _city_target_prompt(player_pos: Vector3) -> String:
	var data: Dictionary = current["definition"]
	var goal := ""
	if data["genre"] == "pursuit":
		goal = "拦住抢包的人" if data["id"] == "station_bag" else "叫住前面的人"
	elif city_phase == "searching":
		goal = "检查这里的线索"
	elif city_phase == "delivering":
		goal = "把东西交给接收人"
	if goal.is_empty() or player_pos.distance_squared_to(_city_destination()) > CITY_TOUCH_RADIUS * CITY_TOUCH_RADIUS:
		return ""
	return goal

func _choose_city(index: int) -> Dictionary:
	var data: Dictionary = current["definition"]
	var genre: String = data["genre"]
	var options := Encounters.options(data)
	if index < 0 or index >= options.size():
		return {}
	var reply: String = options[index].get("reply", "")
	match genre:
		"text":
			_settle_city("finished")
		"choice":
			_settle_city(["finished", "reported", "missed"][index])
		"pursuit":
			if index == 0:
				city_phase = "follow"
				city_marker.hide()
			else:
				_settle_city("reported" if index == 1 else "missed")
				if reply.is_empty() and index == 1 and data["id"] == "station_bag":
					reply = "我去找站务说清楚发生了什么。你愿意留这会儿，我已经安心多了。"
		"commission":
			if index == 0:
				var result := GameSession.accept_street_commission(data)
				if not result["ok"]:
					return result
				retire("已接下跨区委托 · 在学区导航查看路线")
				if reply.is_empty():
					reply = "我已把两站的交接信息给你，地图上可以看当前该去哪一站。"
		"search", "delivery":
			if index == 0:
				_start_city_task(genre)
	return {"reply": reply}

func _start_city_task(genre: String) -> void:
	city_phase = "searching" if genre == "search" else "delivering"
	remaining = CITY_ACT_SECONDS
	var targets: Array = current["targets"]
	city_target_index = maxi(0, (targets.size() >> 1) - 1) if genre == "search" else targets.size() - 1
	var at: Vector3 = targets[city_target_index]
	if genre == "delivery":
		var role: String = "volunteer" if current["definition"]["actor"] != "volunteer" else "shopkeeper"
		city_partner = figures[role]
		city_partner.position = at
		city_partner.reset_physics_interpolation()
		Population.play(city_partner, &"Idle")
		_set_figure_active(city_partner, true)
	else:
		props["beacon"].position = at + Vector3.UP * 0.23
		props["beacon"].show()
	_place_beacon(at, 1.9)

func _reach_city_target() -> void:
	var data: Dictionary = current["definition"]
	if city_phase == "searching" and city_target_index < current["targets"].size() - 1:
		city_target_index = current["targets"].size() - 1
		var destination := _city_destination()
		props["beacon"].position = destination + Vector3.UP * 0.23
		_place_beacon(destination, 1.9)
		return
	_settle_city("caught" if data["id"] == "station_bag" else "finished")

func _settle_city(outcome: String) -> void:
	var data: Dictionary = current["definition"]
	var local_outcomes: Dictionary = data.get("outcomes", Encounters.OUTCOMES)
	var follow_up: String = local_outcomes.get(outcome, Encounters.OUTCOMES["finished"])
	if outcome in ["finished", "caught"]:
		follow_up = data.get("follow_up", follow_up)
	var reward := {}
	if outcome == "caught":
		reward = {"points": 3}
	elif outcome == "finished" and data["genre"] != "text":
		reward = {"points": 2}
	elif outcome == "reported":
		reward = {"points": 1}
	var gains := GameSession.record_street_outcome(district, data["id"], follow_up, reward)
	var message: String = data["done"] if outcome in ["finished", "caught"] else ("线索已转达" if outcome == "reported" else "")
	retire(message if gains.is_empty() else message + "  ·  " + gains)

func _cleanup_city() -> void:
	if city_phase.is_empty():
		return
	city_phase = ""
	city_marker.hide()
	props["beacon"].hide()
	if is_instance_valid(city_partner):
		_set_figure_active(city_partner, false)
	city_partner = null

func leave_district() -> void:
	if current.get("kind") == "city":
		if current["definition"]["genre"] == "commission":
			retire("")
		else:
			_settle_city("missed")

func _start_challenge() -> void:
	var data: Dictionary = current["definition"]
	challenge_active = true
	remaining = float(data["limit"])
	checkpoint = 0
	var prop: String = data["prop"]
	challenge_marker = actor if prop == "cleaner" else props[prop]
	challenge_marker.show()
	_move_challenge_target()

func _move_challenge_target() -> void:
	var data: Dictionary = current["definition"]
	if data.get("mode") == "checkpoints":
		challenge_marker.position = current["targets"][checkpoint] + Vector3.UP * 0.3
	else:
		var phase := TAU * (float(data["limit"]) - remaining) / float(data["gate_seconds"])
		var ground: Vector3 = current["pos"]
		var h := 0.0 if data["prop"] == "cleaner" else 1.25 + sin(phase * 0.5) * 0.35
		challenge_marker.position = ground + Vector3(sin(phase) * 2.3, h, cos(phase) * 1.6)
	var height := 0.62 if data["prop"] != "cleaner" else 1.45
	_place_beacon(challenge_marker.position, height)
	beacon.modulate = Color("b4fae0") if _can_touch_target() else Color("dfb5ff")

func _can_touch_target() -> bool:
	var data: Dictionary = current["definition"]
	if data.get("mode") == "checkpoints":
		return true
	return fposmod(float(data["limit"]) - remaining, float(data["gate_seconds"])) >= float(data["gate_seconds"]) * 0.47

func _reach_target() -> void:
	checkpoint += 1
	if checkpoint < current["targets"].size():
		_move_challenge_target()
	else:
		var data: Dictionary = current["definition"]
		complete(data["done"], data["reward"], 2.5 if data["prop"] == "cleaner" else 0.0)

func _start_spar(player: CharacterBody3D, data: Dictionary) -> bool:
	entry_health = player.health
	if not world_root.start_street_spar(current["pos"], data["title"], int(data["health"]), data["actor"]):
		return false
	sparring_player = player
	remaining = float(data["limit"])
	_set_figure_active(actor, false)
	beacon.hide()
	set_physics_process(true)
	return true

func _physics_process(delta: float) -> void:
	if not is_instance_valid(sparring_player):
		set_physics_process(false)
		sparring_player = null
		if is_instance_valid(world_root) and is_instance_valid(world_root.puppet):
			world_root.cancel_street_spar()
		retire("街头切磋中止")
		return
	remaining -= delta
	if remaining <= 0.0 or sparring_player.global_position.distance_squared_to(current["pos"]) > 24.0 * 24.0:
		world_root.cancel_street_spar()

func finish_spar(cleared: bool) -> void:
	if not is_instance_valid(sparring_player):
		return
	sparring_player.health = entry_health
	sparring_player = null
	set_physics_process(false)
	if cleared:
		var data: Dictionary = current["definition"]
		complete(data["done"], data["reward"])
	else:
		retire("街头切磋中止")

func complete(message: String, reward: Dictionary, dwell: float = 0.0) -> void:
	if current.is_empty():
		return
	var rewards := GameSession.reward_street_event(reward)
	retire(message if rewards.is_empty() else message + "  ·  " + rewards, dwell)

func retire(message: String, dwell: float = 0.0) -> void:
	var id := str(current.get("id", ""))
	if id.is_empty():
		return
	current.clear()
	_cleanup_city()
	challenge_active = false
	if is_instance_valid(challenge_marker) and challenge_marker != actor:
		challenge_marker.hide()
	challenge_marker = null
	if dwell > 0.0:
		var stopped := actor
		get_tree().create_timer(dwell).timeout.connect(func() -> void:
			if is_instance_valid(stopped) and actor != stopped:
				_set_figure_active(stopped, false)
		)
	elif blocked:
		linger_after_reply = actor
	else:
		_set_figure_active(actor, false)
	actor = null
	beacon.hide()
	beacon.modulate = Color("dfb5ff")
	seconds_until_event = _delay("cooldown")
	resolved.emit(id, message)
