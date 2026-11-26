extends Node3D

const Population := preload("res://world/street_population.gd")
const MIN_METERS := 35.0
const MAX_METERS := 75.0
const SEARCH_RETRY := 4.0
const LIFETIME := 115.0
const EVENT_DATA := {
	"cleaner": {"title": "清扫机器人失控", "prompt": "按下机器人急停键", "points": 2},
	"directions": {"title": "迷路的学生", "prompt": "帮学生指路", "points": 2},
	"spar": {"title": "临时体术切磋", "prompt": "接受体术挑战", "points": 4},
}

signal discovered(title: String)
signal resolved(pin_id: String, message: String, points: int)

var sites: Array[Vector3] = []
var station_name := "电车站"
var district := 0
var world_root: Node3D
var rng := RandomNumberGenerator.new()
var seconds_until_event := 0.0
var current: Dictionary = {}
var last_kind := ""
var last_site := Vector3.INF
var serial := 0
var actor: Node3D
var beacon: Label3D
var remaining := 0.0
var sparring_player: CharacterBody3D
var entry_health := 0
var figures: Dictionary = {}

func configure(parent_world: Node3D, district_id: int, station: String, authored_sites: Array[Vector3], ambient_life: Node3D) -> void:
	world_root = parent_world
	district = district_id
	station_name = station
	sites = authored_sites
	rng.randomize()
	seconds_until_event = rng.randf_range(14.0, 22.0)
	set_physics_process(false)
	figures = {
		"cleaner": ambient_life.make_cleaner(Color("ff8b66")),
		"directions": Population.make_figure(Color("f0f4ff"), &"Idle"),
		"spar": Population.make_figure(Color("f0dfdb"), &"Idle"),
	}
	for figure: Node3D in figures.values():
		add_child(figure)
		_set_figure_active(figure, false)
	beacon = Label3D.new()
	beacon.text = "!"
	beacon.font_size = 90
	beacon.pixel_size = 0.006
	beacon.outline_size = 12
	beacon.modulate = Color("dfb5ff")
	beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	beacon.visibility_range_end = 90.0
	beacon.hide()
	add_child(beacon)

func _set_figure_active(figure: Node3D, enabled: bool) -> void:
	figure.visible = enabled
	var animation := figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation != null:
		animation.active = enabled

func tick_roam(delta: float, player_pos: Vector3) -> void:
	if current.is_empty():
		seconds_until_event -= delta
		if seconds_until_event <= 0.0 and not spawn_near(player_pos):
			seconds_until_event = SEARCH_RETRY
		return
	if sparring_player != null:
		return
	remaining -= delta
	if remaining <= 0.0:
		retire("街头事件已结束", 0)
	elif current["kind"] == "cleaner":
		var phase := remaining * 3.6
		var offset := Vector3(sin(phase) * 0.70, 0.0, cos(phase) * 0.55)
		actor.position = current["pos"] + offset
		actor.rotation.y = -phase

func spawn_near(player_pos: Vector3, requested_kind: String = "") -> bool:
	if not current.is_empty() or sites.is_empty():
		return false
	var kinds := EVENT_DATA.keys()
	kinds.erase(last_kind)
	var kind := requested_kind if not requested_kind.is_empty() else str(kinds[rng.randi_range(0, kinds.size() - 1)])
	if not EVENT_DATA.has(kind):
		return false
	var selected := Vector3.INF
	var first := rng.randi_range(0, sites.size() - 1)
	for index in range(sites.size()):
		var site := sites[(index + first) % sites.size()]
		var meters := player_pos.distance_to(site)
		if meters < MIN_METERS - 1.0 or meters > MAX_METERS + 1.0 or site == last_site:
			continue
		var ground := _clear_ground(site, 3.2 if kind == "spar" else 1.0)
		var walk_dist := player_pos.distance_to(ground)
		if walk_dist >= MIN_METERS and walk_dist <= MAX_METERS:
			selected = ground
			last_site = site
			break
	if not selected.is_finite():
		# At cul-de-sacs allow a previously used spot once it is far enough again.
		last_site = Vector3.INF
		return false
	serial += 1
	last_kind = kind
	current = {"id": "street_%02d_%d" % [district, serial], "kind": kind, "pos": selected}
	remaining = LIFETIME
	var face := player_pos - selected
	actor = figures[kind]
	actor.position = selected
	actor.rotation.y = atan2(face.x, face.z)
	actor.reset_physics_interpolation()
	_set_figure_active(actor, true)
	beacon.position = selected + Vector3.UP * 2.1
	beacon.reset_physics_interpolation()
	beacon.show()
	discovered.emit(str(EVENT_DATA[kind]["title"]))
	return true

func _clear_ground(site: Vector3, radius: float) -> Vector3:
	var physics := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(site + Vector3.UP * 1.7, site - Vector3.UP * 1.1, 1)
	var hit := physics.intersect_ray(ray)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.88:
		return Vector3.INF
	var pos: Vector3 = hit["position"]
	if absf(pos.y - site.y) > 0.62:
		return Vector3.INF
	var shape := BoxShape3D.new()
	shape.size = Vector3(radius * 2.0, 1.55, radius * 2.0)
	var volume := PhysicsShapeQueryParameters3D.new()
	volume.shape = shape
	volume.collision_mask = 1
	volume.transform.origin = pos + Vector3.UP * 0.90
	return pos if physics.intersect_shape(volume, 1).is_empty() else Vector3.INF

func map_pin() -> Dictionary:
	if current.is_empty() or sparring_player != null:
		return {}
	return {"id": current["id"], "kind": "street_event", "label": EVENT_DATA[current["kind"]]["title"], "pos": current["pos"]}

func prompt_at(player_pos: Vector3) -> String:
	if current.is_empty() or sparring_player != null or player_pos.distance_squared_to(actor.position) > 9.0:
		return ""
	return str(EVENT_DATA[current["kind"]]["prompt"])

func interact(player: CharacterBody3D) -> bool:
	if prompt_at(player.global_position).is_empty():
		return false
	var kind: String = current["kind"]
	if kind == "spar":
		entry_health = player.health
		if not world_root.start_street_spar(current["pos"]):
			return false
		sparring_player = player
		remaining = 60.0
		_set_figure_active(actor, false)
		beacon.hide()
		set_physics_process(true)
	elif kind == "cleaner":
		retire("急停完成 · 清扫机器人已断开驱动", EVENT_DATA[kind]["points"], 2.5)
	else:
		retire("指路完成 · 学生已前往" + station_name, EVENT_DATA[kind]["points"])
	return true

func _physics_process(delta: float) -> void:
	if not is_instance_valid(sparring_player):
		set_physics_process(false)
		sparring_player = null
		if is_instance_valid(world_root) and is_instance_valid(world_root.puppet):
			world_root.cancel_street_spar()
		retire("街头切磋中止", 0)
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
	retire("街头切磋获胜" if cleared else "街头切磋中止", EVENT_DATA["spar"]["points"] if cleared else 0)

func retire(message: String, points: int, dwell: float = 0.0) -> void:
	var id := str(current.get("id", ""))
	if id.is_empty():
		return
	current.clear()
	if dwell > 0.0:
		var stopped := actor
		get_tree().create_timer(dwell).timeout.connect(func() -> void:
			if is_instance_valid(stopped) and actor != stopped:
				_set_figure_active(stopped, false)
		)
	else:
		_set_figure_active(actor, false)
	actor = null
	beacon.hide()
	seconds_until_event = rng.randf_range(28.0, 48.0)
	resolved.emit(id, message, points)
