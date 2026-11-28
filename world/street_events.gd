extends Node3D

const Population := preload("res://world/street_population.gd")
const Catalog := preload("res://world/street_catalog.gd")
const Trade := preload("res://world/trade_manager.gd")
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

func configure(parent_world: Node3D, district_id: int, station: String, authored_sites: Array[Vector3], ambient_life: Node3D) -> void:
	world_root = parent_world
	district = district_id
	station_name = station
	sites = authored_sites
	timing = Catalog.data()["timing"]
	for definition: Dictionary in Catalog.data()["events"]:
		if float(district_id) in definition["districts"]:
			district_events.append(definition)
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
		seconds_until_event -= delta
		if seconds_until_event <= 0.0 and not spawn_near(player_pos):
			seconds_until_event = SEARCH_RETRY
		return
	if is_instance_valid(sparring_player) or blocked:
		return
	remaining -= delta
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
	for definition in district_events:
		var key: String = definition["id"]
		if (requested_id.is_empty() or key == requested_id) and eligible(definition) and now >= int(GameSession.street_event_revisit.get(key, 0)):
			queue.append(definition)
	if queue.is_empty():
		return false
	var pick := rng.randi_range(0, queue.size() - 1)
	var first := rng.randi_range(0, sites.size() - 1)
	for roll in queue.size():
		var definition := queue[(pick + roll) % queue.size()]
		for index in sites.size():
			var site := sites[(index + first) % sites.size()]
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
	if challenge_active:
		if _can_touch_target():
			_reach_target()
		return true
	var data: Dictionary = current["definition"]
	if not eligible(data):
		retire("现场活动已结束")
		return true
	var role: String = data["actor"] if data["actor"] != "robot" else "researcher"
	var options: Array = data.get("options", [])
	if options.is_empty():
		if data["kind"] == "sale":
			var offer: Dictionary = data["offer"]
			options = [{"label": "买入 %s · ¥%d" % [Trade.item(offer["item"])["name"], int(offer["price"])]}]
		else:
			options = [{"label": data["prompt"]}]
		options.append({"label": "稍后再来"})
	blocked = true
	conversation_requested.emit({"title": data["title"], "speaker": Catalog.role(role)["name"], "portrait_id": role,
		"line": data["line"], "options": options, "choose": select.bind(player, current["id"])}, actor)
	return true

func select(index: int, player: CharacterBody3D, pin: String) -> Dictionary:
	if current.get("id", "") != pin:
		return {"ok": false, "message": "现场活动已结束"}
	var data: Dictionary = current["definition"]
	if not eligible(data):
		retire("现场活动已结束")
		return {"ok": false, "message": "现场活动已结束"}
	var kind: String = data["kind"]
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
