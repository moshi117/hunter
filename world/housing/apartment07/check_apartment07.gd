extends SceneTree

const APARTMENT := "res://world/housing/apartment07/apartment07.tscn"
const STEP_METERS := 0.25
const ROUTE := [
	Vector3(0, 0, 5.57), Vector3(-5.48, 0, 5.57), Vector3(-5.48, 3.2, -2.02),
	Vector3(-3.13, 3.2, -2.02), Vector3(-3.13, 3.2, -0.1), Vector3(3.0, 3.2, -0.10),
	Vector3(3.0, 3.2, -2.77), Vector3(2.30, 3.2, -3.31), Vector3(1.38, 3.2, -3.23),
	Vector3(-0.21, 3.2, -3.22),
]
const MARKERS: Array[StringName] = [
	&"spawn", &"entry", &"public_lobby", &"landing", &"residence_entry", &"rest",
	&"cook", &"desk", &"storage", &"guest", &"parcel", &"concierge", &"neighbor_day",
	&"neighbor_evening", &"lift_up", &"lift_down",
]

var apartment: Node3D
var player: CharacterBody3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	apartment = (load(APARTMENT) as PackedScene).instantiate()
	root.add_child(apartment)
	apartment.set_physics_process(false)
	player = apartment.puppet
	for id in MARKERS:
		if not _require(apartment.get_marker(id) != null, "missing interaction marker %s" % id):
			return
	if not _require(apartment.get_node(^"ResidentSpots").get_children().all(
			func(spot: Node) -> bool: return spot.get_child_count() == 1), "three residents are available"):
		return
	for _i in range(9):
		await physics_frame
	for destination in ROUTE:
		if not _require(await _walk_to(destination), "walkability to %s from %s" % [destination, player.position]):
			return
	player.desire = Vector3.ZERO
	var events: Array[StringName] = []
	apartment.interaction_requested.connect(func(id: StringName) -> void: events.append(id))
	apartment.interact(&"lift_down")
	if not _require(player.position.distance_to(apartment.get_marker(&"lift_up").position) < STEP_METERS, "lift reaches lobby"):
		return
	apartment.interact(&"lift_up")
	if not _require(player.position.distance_to(apartment.get_marker(&"lift_down").position) < STEP_METERS, "lift returns to upper hallway"):
		return
	apartment.interact(&"guest")
	if not _require(events == [&"lift_down", &"lift_up", &"guest"], "signal ids are stable"):
		return
	print("APARTMENT07_OK: walkable exterior, reception, stairs, upper hallway and bedroom; both lift directions; 16 markers and 3 residents")
	quit()

func _walk_to(target: Vector3) -> bool:
	for _step in range(240):
		var delta := target - player.position
		var flat := delta.slide(Vector3.UP)
		if flat.length() < STEP_METERS and absf(delta.y) < 0.32:
			return true
		player.desire = flat.normalized() * clampf(flat.length() * 1.6, 0.0, 1.0)
		await physics_frame
	return false

func _require(condition: bool, what: String) -> bool:
	if not condition:
		push_error("APARTMENT07_FAILED: " + what)
		quit(1)
	return condition

