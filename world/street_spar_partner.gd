extends "res://act/opponent.gd"

const Population := preload("res://world/street_population.gd")
const Catalog := preload("res://world/street_catalog.gd")

var costumes: Dictionary = {}
var costume: Node3D
var opponent_name := ""

func warm(district_id: int) -> void:
	for entry: Dictionary in Catalog.data()["events"]:
		if entry["kind"] != "spar" or not float(district_id) in entry["districts"] or costumes.has(entry["actor"]):
			continue
		var role: String = entry["actor"]
		var person := Population.make_cast(role, &"Idle")
		person.hide()
		Population.player_of(person).active = false
		body.add_child(person)
		costumes[role] = person
	recycle()

func _ready() -> void:
	super()
	for item in body.get_children():
		if item is Node3D:
			item.hide()

func activate(at: Vector3, facing: Vector3, count: int, role: String, player: CharacterBody3D, bounds: Rect2, custom_name: String = "") -> void:
	maximum = count
	destination = player
	engaged = true
	collision_layer = 4
	collision_mask = 1
	configure_bounds(true, bounds)
	reset_state(at, facing)
	if not costumes.has(role):
		var person := Population.make_cast(role, &"Idle")
		person.hide()
		Population.player_of(person).active = false
		body.add_child(person)
		costumes[role] = person
	costume = costumes[role]
	costume.rotation = Vector3.ZERO
	costume.show()
	Population.player_of(costume).active = true
	Population.play(costume, &"Idle")
	opponent_name = custom_name if not custom_name.is_empty() else Catalog.role(role)["name"]
	show()

func recycle() -> void:
	hide()
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	destination = null
	if is_instance_valid(costume):
		costume.hide()
		Population.player_of(costume).active = false

func _physics_process(delta: float) -> void:
	super(delta)
	if not active or not visible:
		return
	var animation := Population.player_of(costume)
	var gait := &"Idle"
	if prep > 0.0 or strike_pose > 0.0:
		gait = &"Punch1"
	elif stagger > 0.0:
		gait = &"Stagger"
	elif Vector2(velocity.x, velocity.z).length_squared() > 0.4:
		gait = &"Walk"
	if animation.has_animation(gait):
		Population.play(costume, gait, 0.13)
	else:
		costume.rotation.x = lerpf(costume.rotation.x, -0.13 if gait == &"Punch1" else 0.07, minf(1.0, delta * 7.0))

func get_display_name() -> String:
	return opponent_name
