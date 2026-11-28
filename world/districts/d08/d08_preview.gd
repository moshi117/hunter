extends Node3D

const Layout := preload("res://world/districts/d08/d08_layout.gd")
const Player := preload("res://act/player.tscn")
const PlayerLogic := preload("res://act/fighter.gd")
const Chase := preload("res://act/chase_camera.gd")
const Registry := preload("res://world/world_registry.gd")
const CC0 := preload("res://world/cc0_materials.gd")
const UI := preload("res://interface.gd")

const SITE_RADIUS := 2.6
const PREVIEW_SITES := [
	[Layout.STATION_SPAWN, "站前广场", "步行向前，在老街转角看看鲷鱼烧店。"],
	[Layout.SHOP_DOOR, "老字号鲷鱼烧", "店员将刚出炉的鲷鱼烧递到柜台，街对面的住户也常来这里。"],
	[Layout.RESIDENCE_DOOR, "教职员住宅门厅", "门厅入口预留给住宅系统。沿街向南可回到站口。"],
]

var puppet: CharacterBody3D
var camera: Chase
var yaw := 0.0
var pitch := 0.28
var _notice: Label
var _notice_left := 0.0
var _prompt: Label
var override_control := false

func _ready() -> void:
	var world_env := WorldEnvironment.new()
	world_env.environment = Environment.new()
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	add_child(sun)
	Registry.apply_time_atmosphere(world_env, sun, "day", CC0)
	world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.environment.ambient_light_color = Color("e6e4d8")
	world_env.environment.ambient_light_sky_contribution = 0.16
	world_env.environment.ambient_light_energy = 0.66
	world_env.environment.tonemap_exposure = 0.91
	sun.light_energy = 1.57
	puppet = Player.instantiate() as CharacterBody3D
	puppet.dark_outfit_override = 0
	puppet.allow_roam_traversal = true
	puppet.set_mode(PlayerLogic.Mode.ROAM)
	puppet.position = Layout.STATION_SPAWN
	add_child(puppet)
	camera = Chase.new()
	add_child(camera)
	_follow_camera(1.0)
	_build_hud()

func _build_hud() -> void:
	var hud := UI.create_layer(self)
	var pill := UI.glass(hud, Rect2(26, 24, 320, 58))
	UI.porcelain_label(pill, "第八学区 · 教职员老街", Rect2(14, 6, 284, 26), 20)
	UI.porcelain_label(pill, "站口  /  老街  /  教职员住宅", Rect2(14, 31, 284, 20), 13, UI.SOFT_INK)
	_notice = UI.porcelain_label(UI.glass(hud, Rect2(368, 66, 544, 36)), "", Rect2(13, 0, 518, 36), 14)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.get_parent().hide()
	var footer := UI.glass(hud, Rect2(28, 662, 530, 35))
	_prompt = UI.porcelain_label(footer, "", Rect2(14, 0, 500, 35), 14)

func _site() -> Array:
	for row: Array in PREVIEW_SITES:
		var at: Vector3 = row[0]
		if puppet.global_position.distance_squared_to(at) < SITE_RADIUS * SITE_RADIUS:
			return row
	return []

func _physics_process(delta: float) -> void:
	var anchor := puppet.global_position + Vector3.UP * 1.25
	camera.sample_collision(anchor, yaw, pitch)
	if override_control:
		return
	var aim := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	yaw = wrapf(yaw - aim.x * 2.5 * delta, -PI, PI)
	pitch = clampf(pitch + aim.y * 1.45 * delta, 0.18, 0.82)
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	puppet.desire = Vector3(move.x, 0.0, move.y).rotated(Vector3.UP, yaw)
	puppet.sprint_held = Input.is_action_pressed("dash")
	if puppet.global_position.y < -4.0:
		puppet.recover_platform(Layout.STATION_SPAWN)

func _process(delta: float) -> void:
	_follow_camera(delta)
	_notice_left = maxf(0.0, _notice_left - delta)
	_notice.get_parent().visible = _notice_left > 0.0
	var nearby := _site()
	_prompt.text = "WASD  漫游　　右键  运镜　　Esc  返回" if nearby.is_empty() else "E  查看%s　　WASD  漫游" % str(nearby[1])

func _follow_camera(delta: float) -> void:
	var body := puppet.get_global_transform_interpolated().origin + Vector3.UP * 1.25
	camera.follow(body, body, yaw, pitch, 0.0, delta)
	# 镜头靠墙缩回时隐藏近身网格，避免从角色背部看出去。
	puppet.figure.visible = camera.boom_length > 0.60

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.004
		pitch = clampf(pitch + event.relative.y * 0.003, 0.18, 0.82)
	elif event.is_action_pressed("interact"):
		var nearby := _site()
		if not nearby.is_empty():
			_notice.text = nearby[2]
			_notice_left = 3.0
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		GameSession.change("res://shell.tscn")
		get_viewport().set_input_as_handled()
