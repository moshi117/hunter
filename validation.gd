extends Node

var game: Node
var mode := "smoke"

func _ready() -> void:
	if mode == "smoke":
		await smoke()
	else:
		await benchmark()

func check(condition: bool, message: String) -> bool:
	if condition:
		return true
	printerr("VALIDATION_FAILED: " + message)
	get_tree().quit(1)
	return false

func wait_until(predicate: Callable, description: String, seconds: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not predicate.call():
		if Time.get_ticks_msec() > deadline:
			return check(false, description)
		await get_tree().process_frame
	return true

func dialogue() -> void:
	while game.key_dialogue:
		game.next_dialogue()

func option(prefix: String) -> Button:
	if not is_instance_valid(game.overlay):
		return null
	for node in game.overlay.get_children():
		if node is Button and node.text.begins_with(prefix):
			return node
	return null

func press(prefix: String) -> bool:
	var choice := option(prefix)
	if not check(choice != null and not choice.disabled, "button " + prefix):
		return false
	choice.pressed.emit()
	return true

func capture(tag: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.save_png(arg.trim_prefix("--capture-dir=").path_join(tag + ".png"))

func smoke() -> void:
	await get_tree().process_frame
	if game.day > 1:
		await smoke_after_action()
		return
	await capture("01-city")
	game.open_map(0)
	if not check(game.map_buttons.size() == 23, "all 23 districts shown"):
		return
	game.select_district(23)
	if not check(game.map_travel_button.disabled and game.map_route_label.text.contains("国际机场"), "district 23 preview"):
		return
	await capture("02-map")
	game.close_overlay()
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.scene == "school", "arrival at classroom"):
		return
	await capture("03-school")
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "class dialogue"):
		return
	dialogue()
	if not press("20 厘米") or not check(not game.lesson_done, "incorrect lever answer stays in class") or not press("30 厘米"):
		return
	dialogue()
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.scene == "city", "leave campus"):
		return
	game.move_to_marker("cafe")
	if not await wait_until(func() -> bool: return game.scene == "cafe", "cafe interior"):
		return
	await capture("04-cafe")
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "eligible street dialogue"):
		return
	if not check(game.cafe_seen == 1, "one cafe encounter consumed"):
		return
	dialogue()
	game.move_to_marker("exit_cafe")
	if not await wait_until(func() -> bool: return game.scene == "city", "return to public street"):
		return
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return is_instance_valid(option("乘车前往")), "outbound train" ):
		return
	if not press("乘车前往") or not check(game.scene == "railcar", "enter rendered rail car"):
		return
	await capture("05-train")
	if not await wait_until(func() -> bool: return game.scene == "depot", "arrival at district 11"):
		return
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return is_instance_valid(option("开始行动")), "mission offer") or not press("开始行动"):
		return
	check(GameSession.mission, "warehouse launch enters the 3D combat scene")

func smoke_after_action() -> void:
	dialogue()
	if not check(game.scene == "depot" and game.day == 2, "case completion advances day"):
		return
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return is_instance_valid(option("乘车前往")), "return train") or not press("乘车前往"):
		return
	if not await wait_until(func() -> bool: return game.scene == "city", "return to district 7"):
		return
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.scene == "school", "second campus visit"):
		return
	game.action_button.pressed.emit()
	if not await wait_until(func() -> bool: return game.key_dialogue, "second lesson dialogue"):
		return
	dialogue()
	if not press("两桥跨距相同"):
		return
	dialogue()
	if not check(game.bridge_answer_done, "second ordinary science lesson complete"):
		return
	await capture("07-paper")
	game.move_to_marker("exit")
	if not await wait_until(func() -> bool: return game.scene == "city", "leave second class"):
		return
	game.move_to_marker("rail")
	if not await wait_until(func() -> bool: return is_instance_valid(option("乘车前往")), "third destination from district 7"):
		return
	game.select_district(15)
	if not press("乘车前往") or not await wait_until(func() -> bool: return game.scene == "market", "arrival at district 15"):
		return
	await capture("08-market")
	for target_stage in [1, 2, 3]:
		game.action_button.pressed.emit()
		if not await wait_until(func() -> bool: return game.key_dialogue, "market event step %d" % target_stage):
			return
		if not check(game.market_task == target_stage, "market order %d" % target_stage):
			return
		dialogue()
	print("SMOKE_OK: 23-district map, two lessons, cafe, railcar, ACT mission handoff, extraction, commercial side quest")
	get_tree().quit()

func summarize(frames: Array[float]) -> Dictionary:
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for milliseconds in frames:
		total += milliseconds
	var p95 := int(ceil(sorted.size() * 0.95)) - 1
	var p99 := int(ceil(sorted.size() * 0.99)) - 1
	return {
		"frames": frames.size(), "fps": snappedf(frames.size() * 1000.0 / total, 0.01),
		"p95_ms": snappedf(sorted[p95], 0.001), "p99_ms": snappedf(sorted[p99], 0.001),
		"max_ms": snappedf(sorted[sorted.size() - 1], 0.001)
	}

func frame_sample(seconds: float) -> Array[float]:
	var frames: Array[float] = []
	var start := Time.get_ticks_usec()
	var previous := start
	while Time.get_ticks_usec() - start < int(seconds * 1000000.0):
		await get_tree().process_frame
		var current := Time.get_ticks_usec()
		frames.append((current - previous) / 1000.0)
		previous = current
	return frames

func benchmark() -> void:
	var synchronized := "--synced" in OS.get_cmdline_user_args()
	if not synchronized:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await get_tree().create_timer(1.8).timeout
	var size := DisplayServer.window_get_size()
	await RenderingServer.frame_post_draw
	var rendered := get_viewport().get_texture().get_image().get_size()
	var scene_size: Vector2i = game.scene_view.get_texture().get_image().get_size()
	var info := {"width": size.x, "height": size.y, "rendered_width": rendered.x, "rendered_height": rendered.y, "scene_width": scene_size.x, "scene_height": scene_size.y, "synchronized": synchronized, "gpu": RenderingServer.get_video_adapter_name()}
	await get_tree().create_timer(0.22).timeout
	game.movement_target = Vector2(752, 438)
	var frames := await frame_sample(5.0)
	info["district_7"] = summarize(frames)
	game.close_overlay()
	game.open_map(7)
	game.select_district(11)
	game.travel_selected()
	await get_tree().create_timer(0.36).timeout
	frames = await frame_sample(1.4)
	info["railcar"] = summarize(frames)
	await get_tree().create_timer(0.4).timeout
	game.go_scene("market")
	await get_tree().create_timer(0.8).timeout
	game.movement_target = Vector2(243, 359)
	frames = await frame_sample(5.0)
	info["district_15"] = summarize(frames)
	print("BENCHMARK " + JSON.stringify(info))
	get_tree().quit()
