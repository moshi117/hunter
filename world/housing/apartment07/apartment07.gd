extends Node3D

## 独立住宅样板。场景宿主可关闭预览控制并绑定门口和家具交互信号。
signal interaction_requested(id: StringName)

const UI = preload("res://interface.gd")
const WorldRegistry = preload("res://world/world_registry.gd")
class IndoorCamera extends "res://act/chase_camera.gd":
	const ROOM_DISTANCE := 2.85

	func offset(yaw: float, pitch: float) -> Vector3:
		return Vector3(0.38, 0.45 + tan(pitch) * ROOM_DISTANCE, ROOM_DISTANCE).rotated(Vector3.UP, yaw)
const PlayerScene = preload("res://act/player.tscn")
const StreetPopulation := preload("res://world/street_population.gd")

const INTERACTION_RADIUS := 1.22
const CAMERA_FOCUS := Vector3(0.0, 1.12, 0.0)
const PREVIEW_INTERACTIONS := [
	[&"entry", ^"Entry", "楼门", "二日站在外面，家在二楼。"],
	[&"concierge", ^"Concierge", "物业 · 岩濑", "久世先生，下午好。寄到的实验书我放在配送柜了。"],
	[&"parcel", ^"Parcel", "配送柜", "配送柜提醒：有一个写给二楼住户的包裹。"],
	[&"lift_up", ^"LiftUp", "电梯 · 前往二楼", ""],
	[&"lift_down", ^"LiftDown", "电梯 · 返回大堂", ""],
	[&"neighbor_day", ^"NeighborDay", "邻居 · 藤原", "楼梯扶手昨天换好了。你要出门的话，正门那边有伞架。"],
	[&"neighbor_evening", ^"NeighborEvening", "邻居 · 小野", "我刚从物流港回来，明天早班车见。"],
	[&"desk", ^"Desk", "工作台", "备课纸和观测日志都摊在桌上。"],
	[&"cook", ^"Cook", "厨房", "台面已收拾好，可以准备食物或泡茶。"],
	[&"storage", ^"Storage", "收纳柜", "柜内留出一格放教材和器材。"],
	[&"rest", ^"Rest", "床铺", "街区安静下来了。床边的窗帘已经拉好。"],
	[&"guest", ^"Guest", "会客区", "沙发旁有两只杯子，可以招待来访者。"],
]

@export var standalone_preview := true

@onready var markers: Node3D = $Points
var puppet: CharacterBody3D
var _camera: Camera3D
var _prompt: Label
var _hint: Label
var _message: Label
var _message_until := 0.0
var _yaw := 0.0
var _pitch := 0.16

func _ready() -> void:
	var local_env := $WorldEnvironment.environment as Environment
	WorldRegistry.apply_realtime_quality(local_env)
	_populate_landing()
	if standalone_preview:
		_make_preview()

func _interaction_points() -> Array:
	return PREVIEW_INTERACTIONS

func _residence_title() -> String:
	return "第七学区 · 二日庭公寓"

func _residence_status() -> String:
	return "住宅样板　·　%s" % ("二楼 / 住户楼层" if puppet.global_position.y > 2.8 else "大堂")

func get_marker(id: StringName) -> Marker3D:
	for data in _interaction_points():
		if data[0] == id:
			return markers.get_node(data[1]) as Marker3D
	match id:
		&"spawn": return $Points/Spawn
		&"public_lobby": return $Points/PublicLobby
		&"landing": return $Points/Landing
		&"residence_entry": return $Points/ResidenceEntry
	return null

func _populate_landing() -> void:
	StreetPopulation.warm_cast()
	_add_resident("shopkeeper", $ResidentSpots/Concierge, 0.0)
	_add_resident("researcher", $ResidentSpots/NeighborDay, PI * 0.5)
	_add_resident("port_engineer", $ResidentSpots/NeighborEvening, PI * -0.5)

func _add_resident(role: String, anchor: Marker3D, facing: float) -> void:
	var resident := StreetPopulation.make_cast(role, &"Idle")
	anchor.add_child(resident)
	resident.rotation.y = facing


func _make_preview() -> void:
	puppet = PlayerScene.instantiate() as CharacterBody3D
	puppet.dark_outfit_override = 0
	puppet.set_mode(0)
	add_child(puppet)
	puppet.recover_platform($Points/Spawn.position)
	puppet.aim = Vector3.FORWARD
	puppet.figure.rotation.y = PI

	_camera = IndoorCamera.new()
	add_child(_camera)
	add_child(AudioListener3D.new())
	var anchor := puppet.global_position + CAMERA_FOCUS
	_camera.follow(anchor, anchor, _yaw, _pitch, 0.0, 1.0)

	var ui := UI.create_layer(self)
	var glass := UI.glass(ui, Rect2(26, 23, 264, 67))
	UI.porcelain_label(glass, _residence_title(), Rect2(15, 7, 237, 27), 19)
	_hint = UI.porcelain_label(glass, _residence_status(), Rect2(15, 34, 237, 23), 12, UI.SOFT_INK)
	_prompt = UI.label(ui, "", Rect2(438, 613, 404, 35), 19, Color("ffffff"))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message = UI.label(ui, "", Rect2(300, 105, 680, 34), 18, Color("f5fff6"))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_color_override("font_shadow_color", Color("182320"))
	_message.add_theme_constant_override("shadow_offset_x", 1)
	_message.add_theme_constant_override("shadow_offset_y", 2)

func _physics_process(_delta: float) -> void:
	if puppet == null:
		return
	var move := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	puppet.desire = Vector3(move.x, 0.0, move.y).rotated(Vector3.UP, _yaw)
	if puppet.global_position.y < -2.0:
		puppet.recover_platform($Points/Spawn.global_position)
	var anchor := puppet.global_position + CAMERA_FOCUS
	_camera.sample_collision(anchor, _yaw, _pitch)

func _process(delta: float) -> void:
	if puppet == null:
		return
	var camera_input := Input.get_vector(&"cam_left", &"cam_right", &"cam_up", &"cam_down")
	_yaw = wrapf(_yaw - camera_input.x * 2.0 * delta, -PI, PI)
	_pitch = clampf(_pitch + camera_input.y * 1.45 * delta, 0.05, 0.40)
	var anchor := puppet.get_global_transform_interpolated().origin + CAMERA_FOCUS
	_camera.follow(anchor, anchor, _yaw, _pitch, 0.0, delta)
	var point := _nearest_interaction()
	_prompt.text = "%s　%s" % [GameSession.input.get_action_hint("interact", "", true), point[2]] if not point.is_empty() else ""
	_hint.text = _residence_status()
	_message_until = maxf(0.0, _message_until - delta)
	_message.visible = _message_until > 0.0

func _nearest_interaction() -> Array:
	var range_squared := INTERACTION_RADIUS * INTERACTION_RADIUS
	var closest: Array = []
	for point in _interaction_points():
		var marker := markers.get_node(point[1]) as Marker3D
		if absf(marker.global_position.y - puppet.global_position.y) > 0.65:
			continue
		var distance := marker.global_position.distance_squared_to(puppet.global_position)
		if distance < range_squared:
			range_squared = distance
			closest = point
	return closest

func _unhandled_input(event: InputEvent) -> void:
	if puppet == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.004
		_pitch = clampf(_pitch + event.relative.y * 0.0024, 0.05, 0.40)
	elif event.is_action_pressed(&"interact") and not event.is_echo():
		var point := _nearest_interaction()
		if not point.is_empty():
			interact(point[0])
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func interact(id: StringName) -> void:
	interaction_requested.emit(id)
	if puppet == null:
		return
	match id:
		&"lift_up":
			puppet.recover_platform($Points/LiftDown.global_position)
			_notice("电梯到达二楼。")
		&"lift_down":
			puppet.recover_platform($Points/LiftUp.global_position)
			_notice("电梯到达一楼。")
		_:
			for data in _interaction_points():
				if data[0] == id:
					_notice(data[3])
					return

func _notice(line: String) -> void:
	_message.text = line
	_message_until = 4.0

