extends SceneTree

const UI := preload("res://interface.gd")

var chosen: Array[int] = []

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("RAIL_STATION_LIST_FAILED: " + detail)
		quit(1)
	return ok

func _settle() -> void:
	await process_frame
	await process_frame

func _press_down() -> void:
	var event := InputEventAction.new()
	event.action = &"ui_down"
	event.pressed = true
	root.push_input(event)
	await _settle()
	event.pressed = false
	root.push_input(event)

func _run() -> void:
	var stage := Control.new()
	root.add_child(stage)
	stage.size = Vector2(1280, 720)
	var hall := UI.glass(stage, Rect2(84, 46, 1112, 628), true, 20)
	UI.porcelain_label(hall, "学区导航 · 23 站测试", Rect2(28, 17, 460, 36), 25)
	var hub: Node = load("res://world/open_world_hub.gd").new()
	hub.district_id = 7
	hall.add_child(hub)
	var close := UI.glass_button(hall, "关闭导航", Rect2(878, 576, 206, 38), func() -> void: pass)
	var fixtures: Array[Dictionary] = []
	for district in range(1, 24):
		fixtures.append({
			"id": district,
			"code": "%02d" % district,
			"name": "站点 %02d" % district,
			"station": "航站楼" if district == 23 else "站台 %02d" % district,
			"playable": district != 22,
		})
	var first: Button = hub._build_station_list(hall, fixtures, close, func(id: int) -> void: chosen.append(id))
	var scroller := hall.get_node("RailStations") as ScrollContainer
	var rows := scroller.get_child(0) as VBoxContainer
	var search := hall.get_node("RailStationSearch") as LineEdit
	first.grab_focus()
	await _settle()
	if not expect(rows.get_child_count() == 23 and first.name == &"District1" and first.has_focus(), "23 rows exist and the first valid station has focus"):
		return
	var current := rows.get_child(6) as Button
	var closed := rows.get_child(21) as Button
	var last := rows.get_child(22) as Button
	if not expect(current.disabled and current.text.contains("当前") and closed.disabled and closed.text.contains("后续开放"), "current and closed stations retain their labels"):
		return
	for _i in range(20):
		await _press_down()
	if not expect(last.has_focus() and scroller.scroll_vertical > 0, "direction input skips disabled stations and scrolls to district 23 (%s, offset=%d)" % [root.gui_get_focus_owner(), scroller.scroll_vertical]):
		return
	last.pressed.emit()
	if not expect(chosen == [23], "the last button submits its own destination ID"):
		return
	search.grab_focus()
	search.text = "航站楼"
	search.text_changed.emit(search.text)
	await _settle()
	if not expect(last.visible and not first.visible and scroller.scroll_vertical == 0 and search.get_node(search.focus_neighbor_bottom) == last, "search filters by station name and resets the scroll and focus chain"):
		return
	search.text = "01"
	search.text_changed.emit(search.text)
	await _settle()
	if not expect(first.visible and not last.visible, "search filters by district code"):
		return
	search.text = "无匹配"
	search.text_changed.emit(search.text)
	await _settle()
	if not expect(not first.visible and not last.visible and search.get_node(search.focus_neighbor_bottom) == close, "an empty filter preserves a route to the close button"):
		return
	if "--capture-rail-list" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		search.text = ""
		search.text_changed.emit(search.text)
		await _settle()
		last.grab_focus()
		await RenderingServer.frame_post_draw
		if not expect(root.get_texture().get_image().save_png("user://rail-station-list.png") == OK, "preview saved"):
			return
	if DisplayServer.get_name() != "headless":
		var audio: Node = root.get_node("GameSession").audio
		audio.set_process(false)
		for player in audio.get_children():
			if player is AudioStreamPlayer or player is AudioStreamPlayer3D:
				player.stop()
				player.stream = null
		await create_timer(0.12).timeout
	print("RAIL_STATION_LIST_OK")
	quit()

