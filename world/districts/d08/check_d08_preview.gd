extends SceneTree

const Layout := preload("res://world/districts/d08/d08_layout.gd")
const WALK_STEP_LIMIT := 960
const WAYPOINT_RADIUS := 0.38

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var preview := load("res://world/districts/d08/d08_preview.tscn") as PackedScene
	var stage := preview.instantiate() as Node3D
	root.add_child(stage)
	current_scene = stage
	stage.override_control = true
	var player: CharacterBody3D = stage.puppet
	await physics_frame
	if not _verify(stage.get_node("District08Layout/DistrictMeshes").get_node_or_null("taiyaki_corner") != null, "连到 Blender 老店"):
		return
	var photos := OS.get_cmdline_user_args()
	var capture_path := ""
	for arg in photos:
		if arg.begins_with("--screenshots="):
			capture_path = arg.trim_prefix("--screenshots=")
	if not capture_path.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_path)
		await _capture(capture_path, "01-station", 0.12, stage)
	player.sprint_held = true
	for index in range(1, Layout.LOOP.size()):
		var next: Vector3 = Layout.LOOP[index]
		if not await _walk(player, next):
			_verify(false, "步行未抵达检查点 %d，位置 %s" % [index, player.position])
			return
		if index == 2:
			if not _verify(str(stage._site()[1]) == "老字号鲷鱼烧", "商店交互点"):
				return
			var event := InputEventAction.new()
			event.action = &"interact"
			event.pressed = true
			stage._unhandled_input(event)
			var notice: Label = stage.get("_notice")
			if not _verify(notice.text.contains("刚出炉"), "店铺告示"):
				return
			if not capture_path.is_empty():
				await _capture(capture_path, "02-taiyaki", 1.32, stage)
		if index == 6:
			if not _verify(str(stage._site()[1]) == "教职员住宅门厅", "住宅入口"):
				return
			if not capture_path.is_empty():
				await _capture(capture_path, "03-residence", -1.41, stage)
			# 沿门厅方向持续输入，确认胶囊体不会穿过独立楼体的外壳碰撞。
			player.desire = Vector3.RIGHT
			for frame in 80:
				await physics_frame
			if not _verify(player.position.x < 9.97 and player.position.x > 9.45, "住宅外墙碰撞"):
				return
			player.desire = Vector3.ZERO
	if _verify(player.position.distance_to(Layout.STATION_SPAWN) < 0.60, "步行环返回原站点"):
		print("D08_PREVIEW_OK")
	if not capture_path.is_empty():
		var session := root.get_node("GameSession")
		session.audio.set_process(false)
		for voice in session.audio.get_children():
			if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
				voice.stop()
				voice.stream = null
		await create_timer(0.55).timeout
	quit(0)

func _walk(player: CharacterBody3D, destination: Vector3) -> bool:
	for frame in WALK_STEP_LIMIT:
		var delta := destination - player.position
		delta.y = 0.0
		if delta.length() < WAYPOINT_RADIUS:
			player.desire = Vector3.ZERO
			return true
		player.desire = delta.normalized()
		await physics_frame
	return false

func _capture(path: String, basename: String, heading: float, stage: Node3D) -> void:
	stage.yaw = heading
	stage.pitch = 0.145
	for frame in 24:
		await process_frame
	await RenderingServer.frame_post_draw
	var output := path.path_join(basename + ".png")
	var result := root.get_texture().get_image().save_png(output)
	if result == OK:
		print("D08_CAPTURE " + output)
	else:
		push_error("D08_CAPTURE_FAILED: " + output)

func _verify(ok: bool, description: String) -> bool:
	if not ok:
		printerr("D08_PREVIEW_FAILED: " + description)
		quit(1)
	return ok
