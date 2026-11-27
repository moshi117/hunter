extends Node

const World = preload("res://live_world.gd")
const Actors = preload("res://actors.gd")
const StoryRuntime = preload("res://story_runtime.gd")
const TransitMap = preload("res://transit_map.gd")
const RebindPanel = preload("res://rebind_panel.gd")
const SaveLoadPanel = preload("res://save_load_panel.gd")
const ArtLib = preload("res://art_library.gd")
const DialogueStage = preload("res://dialogue_stage.gd")
const UI = preload("res://interface.gd")
const BG = Color("111b20")
const SURFACE = Color("1c292f")
const BORDER = Color("3d5355")
const WHITE = Color("ecede0")
const MUTED = Color("b0c0b8")
const MINT = Color("a1dfc7")
const AMBER = Color("e9bc82")
const STAGE_SIZE = Vector2(1280, 720)
const STAGE_SCALE = STAGE_SIZE / Vector2(920, 515)
const STAGE_RECT = Rect2(Vector2.ZERO, STAGE_SIZE)
const INTERACT_DISTANCE := 76.0

var story := StoryRuntime.new()
var world: Node3D
var scene_view: SubViewport
var actors: Node2D
var root: Control
var hud: Control
var main_font: SystemFont
var hud_title_label: Label
var hud_subtitle_label: Label
var place_label: Label
var time_label: Label
var goal_title: Label
var goal_body: Label
var location_hint: Label
var status_label: Label
var action_button: Button
var map_button: Button
var quest_button: Button
var fullscreen_button: Button
var menu_button: Button
var controls_hint: Label
var overlay: Control
var rebind_panel: Control
var save_panel: Control
var dialogue_button: Button
var dialogue_stage: Control
var dialogue_speaker: Label
var dialogue_line: Label
var map_close_button: Button

var scene := "city"
var location := Vector2(378, 426)
var movement_target := Vector2.INF
var pending_action := ""
var facing := Vector2.DOWN
var step_time := 0.0
var key_dialogue := false
var markers: Array = []
var transition := false
var quick_action_target := ""
var dialogue_data: Array = []
var dialogue_index := 0
var dialogue_done: Callable
var current_route := 0
var selected_district := 7
var map_route_label: Label
var map_travel_button: Button
var map_buttons: Array[Button] = []
var chapter_start_usec := 0
var summary_open := false
var quest_board_open := false

var day: int:
	get: return int(story.get_flag("day", 1))
	set(value): story.set_flag("day", value)

var lesson_done: bool:
	get: return bool(story.get_flag("lesson_done", false))
	set(value): story.set_flag("lesson_done", value)

var bridge_answer_done: bool:
	get: return bool(story.get_flag("bridge_answer_done", false))
	set(value): story.set_flag("bridge_answer_done", value)

var cafe_seen: int:
	get: return int(story.get_flag("cafe_seen", 0))
	set(value): story.set_flag("cafe_seen", value)

var cafe_followed: bool:
	get: return bool(story.get_flag("cafe_followed", false))
	set(value): story.set_flag("cafe_followed", value)

var market_task: int:
	get: return int(story.get_flag("market_task", 0))
	set(value): story.set_flag("market_task", value)

func _ready() -> void:
	chapter_start_usec = Time.get_ticks_usec()
	main_font = SystemFont.new()
	main_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	scene_view = SubViewport.new()
	scene_view.size = Vector2i(STAGE_SIZE)
	scene_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	scene_view.own_world_3d = true
	add_child(scene_view)
	GameSession.apply_viewport_settings(scene_view)
	world = World.new()
	world.font = main_font
	scene_view.add_child(world)
	var frame := TextureRect.new()
	frame.texture = scene_view.get_texture()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.size = STAGE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	get_window().size_changed.connect(resize_render_target)
	resize_render_target()
	actors = Actors.new()
	actors.font = main_font
	actors.scale = STAGE_SCALE
	add_child(actors)
	configure_hud()
	GameSession.bond_feedback.connect(_show_bond_feedback)
	var start_override: String = GameSession.pending_chapter_scene
	GameSession.pending_chapter_scene = ""
	if not start_override.is_empty():
		go_scene(start_override)
	elif GameSession.chapter_state.is_empty():
		go_scene("city")
	else:
		restore_chapter()
	var args := OS.get_cmdline_user_args()
	if "--benchmark" in args or "--smoke" in args:
		var probe: Node = load("res://validation.gd").new()
		probe.game = self
		probe.mode = "benchmark" if "--benchmark" in args else "smoke"
		add_child(probe)

func resize_render_target() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var size := Vector2(DisplayServer.window_get_size())
	var ratio := minf(size.x / STAGE_SIZE.x, size.y / STAGE_SIZE.y)
	if ratio > 0.0:
		scene_view.size = Vector2i((STAGE_SIZE * ratio).round())

func configure_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel(Rect2(20, 19, 395, 82), Color("142127ed"), BORDER)
	hud_title_label = label("", Rect2(36, 25, 156, 44), 18, WHITE, false, true)
	hud_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud_title_label.clip_text = true
	place_label = label("", Rect2(197, 28, 209, 29), 15, WHITE)
	time_label = label("", Rect2(198, 59, 204, 24), 12, MINT)
	hud_subtitle_label = label("", Rect2(38, 69, 154, 17), 12, MUTED)
	panel(Rect2(991, 88, 269, 316), Color("19272def"), BORDER)
	label("行程", Rect2(1009, 103, 229, 24), 13, MINT)
	goal_title = label("", Rect2(1008, 134, 233, 35), 23, WHITE)
	goal_body = label("", Rect2(1009, 179, 232, 75), 15, MUTED, true)
	status_label = label("", Rect2(1009, 256, 232, 27), 13, AMBER, true)
	action_button = button("", Rect2(1008, 288, 235, 38), func() -> void: quick_action())
	map_button = button("", Rect2(1008, 332, 235, 27), func() -> void: open_map(0))
	style_button(map_button, false)
	quest_button = button("事件簿  ·  J", Rect2(1008, 365, 235, 27), open_quest_board)
	style_button(quest_button, false)
	panel(Rect2(20, 665, 1240, 35), Color("15242be9"), BORDER)
	location_hint = label("", Rect2(37, 667, 760, 27), 13, MUTED)
	controls_hint = label("", Rect2(810, 668, 434, 25), 13, MINT)
	controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fullscreen_button = button("", Rect2(1160, 19, 100, 33), toggle_fullscreen)
	style_button(fullscreen_button, false)
	fullscreen_button.add_theme_font_size_override("font_size", 13)
	menu_button = button("主菜单", Rect2(1069, 19, 83, 33), return_to_menu)
	style_button(menu_button, false)
	menu_button.add_theme_font_size_override("font_size", 13)
	GameSession.input.device_changed.connect(_on_input_changed)
	GameSession.input.bindings_changed.connect(refresh_hints)
	refresh_hints()

func _on_input_changed(_mode: String) -> void:
	refresh_hints()

func _interact_prompt_key() -> String:
	var key: String = GameSession.input.get_action_hint("interact", "", true)
	return "%s / A" % key if GameSession.input.is_gamepad() else key

func refresh_hints() -> void:
	var ic: Node = GameSession.input
	if is_instance_valid(map_button):
		map_button.text = "城市地图  ·  %s" % ic.get_action_hint("open_map", "", true)
	if is_instance_valid(fullscreen_button):
		var fs: String = ic.get_action_hint("toggle_fullscreen", "keyboard", true)
		fullscreen_button.text = "全屏" if fs == "未绑定" else ("全屏  " + fs)
	if is_instance_valid(controls_hint):
		controls_hint.text = "%s 移动　　%s 交互　　%s 地图　　J 事件簿" % [
			ic.get_move_hint(),
			_interact_prompt_key(),
			ic.get_action_hint("open_map", "", true),
		]
	if is_instance_valid(dialogue_button):
		var next := "结束" if dialogue_index == dialogue_data.size() - 1 else "继续"
		var adv: String = _interact_prompt_key() if ic.is_gamepad() else "Enter"
		dialogue_button.text = "%s  ·  %s" % [next, adv]
	if is_instance_valid(map_close_button):
		var cancel_hint: String = ic.get_action_hint("ui_cancel", "", true) if ic.is_gamepad() else ic.get_action_hint("pause", "keyboard", true)
		map_close_button.text = "关闭  " + ("B" if ic.is_gamepad() else cancel_hint)

func update_hud_identity(classified_active: bool = false) -> void:
	if not is_instance_valid(hud_title_label):
		return
	var identity := story.get_hud_identity(scene, classified_active)
	hud_title_label.text = str(identity["title"])
	hud_subtitle_label.text = str(identity["subtitle"])
	var is_classified := bool(identity["is_classified"])
	hud_title_label.add_theme_font_size_override("font_size", 31 if is_classified else 18)
	hud_title_label.add_theme_constant_override("outline_size", 2 if is_classified else 1)

func chapter_snapshot() -> Dictionary:
	return {
		"scene": scene,
		"location": [location.x, location.y],
		"flags": story.export_flags()
	}

func _scene_checkpoint_label(scene_id: String) -> String:
	var cfg := story.get_scene_config(scene_id)
	var title := str(cfg.get("place_title", scene_id))
	return title if not title.is_empty() else scene_id

func _pool_checkpoint_label(pool: String) -> String:
	match pool:
		"cafe":
			return "第七学区 · 家庭餐厅事件"
		"market_friend", "market_bench":
			return "第十五学区 · 佐天支线阶段 %d" % market_task
	return _scene_checkpoint_label(scene)

func save_checkpoint(checkpoint_id: String, checkpoint_label: String) -> void:
	if scene == "railcar":
		return
	if typeof(GameSession) == TYPE_NIL or not is_instance_valid(GameSession):
		return
	GameSession.save_chapter_checkpoint(chapter_snapshot(), checkpoint_id, checkpoint_label)

func restore_chapter() -> void:
	var snapshot := GameSession.chapter_state
	if snapshot.has("flags") and snapshot["flags"] is Dictionary:
		story.import_flags(snapshot["flags"])
	if GameSession.mission_complete:
		GameSession.mission_complete = false
		GameSession.pending_load_save = {}
		var mission_cfg: Dictionary = story.get_scene_config("depot").get("mission_confirm", {})
		day = int(mission_cfg.get("post_mission_day", 2))
		story.set_flag("time_slot", "afternoon")
		go_scene("depot", "", false)
		save_checkpoint("depot_post_mission", "第十一学区 · 行动完成")
		var post_ids: Array = mission_cfg.get("post_mission_dialogues", [])
		var post_status := str(mission_cfg.get("post_mission_status", ""))
		speak_dialogue_ids(post_ids, func() -> void:
			status_label.text = post_status
			save_checkpoint("depot_delivered", "第十一学区 · 交付完成")
		)
	else:
		var from_save := not GameSession.pending_load_save.is_empty()
		var target_scene := str(snapshot.get("scene", "city"))
		if target_scene.is_empty() or target_scene == "railcar":
			target_scene = "city"
		go_scene(target_scene, "", false)
		var raw_loc: Variant = snapshot.get("location", null)
		if raw_loc is Array and raw_loc.size() >= 2:
			location = constrain(Vector2(float(raw_loc[0]), float(raw_loc[1])))
			actors.player = location
			world.update_people(location, facing, false, 0.0, actors.people, [])
			actors.queue_redraw()
		GameSession.pending_load_save = {}
		if not from_save:
			save_checkpoint("scene_" + target_scene, _scene_checkpoint_label(target_scene))

func return_to_menu() -> void:
	if transition or is_instance_valid(overlay):
		return
	GameSession.chapter_state = chapter_snapshot()
	save_checkpoint("menu_return_" + scene, _scene_checkpoint_label(scene))
	GameSession.change(GameSession.SHELL)

func make_style(fill: Color, border: Color, radius: int = 9) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style

func panel(area: Rect2, fill: Color, border: Color, parent: Control = null) -> Panel:
	var node := Panel.new()
	node.position = area.position
	node.size = area.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", make_style(fill, border))
	(hud if parent == null else parent).add_child(node)
	return node

func label(content: String, area: Rect2, size: int, tint: Color, wrap: bool = false, tracked: bool = false, parent: Control = null) -> Label:
	var node := Label.new()
	node.text = content
	node.position = area.position
	node.size = area.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", main_font)
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", tint)
	if tracked:
		node.add_theme_constant_override("outline_size", 2)
		node.add_theme_color_override("font_outline_color", tint)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(hud if parent == null else parent).add_child(node)
	return node

func button(content: String, area: Rect2, callback: Callable, parent: Control = null, allow_focus: bool = false) -> Button:
	var node := Button.new()
	node.text = content
	node.position = area.position
	node.size = area.size
	node.focus_mode = Control.FOCUS_ALL if allow_focus else Control.FOCUS_NONE
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_override("font", main_font)
	node.add_theme_font_size_override("font_size", 16)
	style_button(node, true)
	node.pressed.connect(callback)
	(hud if parent == null else parent).add_child(node)
	return node

func style_button(node: Button, primary: bool) -> void:
	var base := Color("a8e2cc") if primary else Color("24363b")
	var ink := Color("19342e") if primary else WHITE
	for state in ["normal", "hover", "pressed"]:
		node.add_theme_stylebox_override(state, make_style(base if state == "normal" else base.lightened(0.14), base.lightened(0.12) if primary else BORDER, 7))
	var focus_style := make_style(base.lightened(0.10), MINT, 7)
	focus_style.set_border_width_all(2)
	node.add_theme_stylebox_override("focus", focus_style)
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		node.add_theme_color_override(name, ink)
	node.add_theme_stylebox_override("disabled", make_style(Color("253238"), BORDER, 7))
	node.add_theme_color_override("font_disabled_color", Color("8fa19c"))

func stop_player() -> void:
	movement_target = Vector2.INF
	pending_action = ""

func go_scene(next: String, from_marker: String = "", save_checkpoint_now: bool = true) -> void:
	scene = next
	GameSession.audio.set_story_music(scene)
	stop_player()
	var cfg := story.get_scene_config(scene)
	world.lesson_answer = 30 if lesson_done else 0
	world.paper_lesson = scene == "school" and day > 1
	world.set_time_slot(str(story.get_flag("time_slot", "afternoon")))
	world.show_scene(scene)
	actors.people = []
	for npc in cfg.get("npcs", []):
		if not npc is Dictionary:
			continue
		var pt: Array = npc.get("p", [0, 0])
		var item := {"p": Vector2(float(pt[0]), float(pt[1])), "color": Color(str(npc.get("color", "698187"))), "character_id": str(npc.get("character_id", ""))}
		if npc.has("hair"):
			item["hair"] = str(npc["hair"])
		actors.people.append(item)
	var crowd_count := int(cfg.get("crowd_count", 0))
	for i in range(crowd_count):
		var x := float(29 + (i * 171) % 860)
		var y := float(307 + (i * 51) % 110)
		actors.people.append({"p": Vector2(x, y), "color": Color("566865").lightened((i % 5) * 0.08)})
	location = story.get_spawn(scene, from_marker)
	actors.player = location
	update_goals()
	actors.queue_redraw()
	if save_checkpoint_now and scene != "railcar":
		save_checkpoint("scene_" + scene, _scene_checkpoint_label(scene))

func _route_marker_for_scene(target_scene: String) -> Dictionary:
	if target_scene == scene:
		return {}
	if scene == "city":
		if target_scene == "school":
			return {"target": "school", "label": "前往常盘台"}
		if target_scene == "cafe":
			return {"target": "cafe", "label": "前往家庭餐厅"}
		return {"target": "rail", "label": "前往二日站乘车"}
	if scene == "school":
		return {"target": "exit", "label": "先返回公共街区"}
	if scene == "cafe":
		return {"target": "exit_cafe", "label": "先返回公共街区"}
	if scene == "market" or scene == "depot":
		return {"target": "rail", "label": "前往车站乘车"}
	return {}

func update_goals() -> void:
	var cfg := story.get_scene_config(scene)
	map_button.disabled = not bool(cfg.get("map_enabled", true))
	if is_instance_valid(quest_button):
		quest_button.disabled = scene == "railcar"
		var active_total := 0
		for q in story.get_quest_board_entries():
			if str(q["status"]) == "active":
				active_total += 1
		quest_button.text = "事件 / 任务簿（%d） ·  J" % active_total
	place_label.text = str(cfg.get("place_title", ""))
	time_label.text = story.format_time(scene)
	markers = story.get_hotspots(scene)
	var tracked := story.get_tracked_quest()
	if not tracked.is_empty():
		var t_scene := str(tracked.get("scene", ""))
		goal_title.text = str(tracked.get("title", ""))
		if t_scene == scene:
			goal_body.text = str(tracked.get("summary", ""))
			action_button.text = str(tracked.get("action_label", "前往目标"))
			quick_action_target = str(tracked.get("target_marker", ""))
		else:
			goal_body.text = "[%s] %s" % [str(tracked.get("location_label", "")), str(tracked.get("summary", ""))]
			var route := _route_marker_for_scene(t_scene)
			action_button.text = str(route.get("label", "前往目标学区"))
			quick_action_target = str(route.get("target", ""))
		status_label.text = "正在追踪自选事件"
	else:
		var quest := story.get_quest_for_scene(scene)
		goal_title.text = str(quest.get("title", ""))
		goal_body.text = str(quest.get("details", ""))
		action_button.text = str(quest.get("action_label", ""))
		quick_action_target = str(quest.get("action_target", ""))
		status_label.text = ""
	location_hint.text = str(cfg.get("guide", ""))
	action_button.disabled = quick_action_target.is_empty()
	update_hud_identity(false)
	actors.points = markers
	actors.queue_redraw()

func quick_action() -> void:
	if transition or is_instance_valid(overlay) or quick_action_target.is_empty():
		return
	move_to_marker(quick_action_target)

func move_to_marker(id: String) -> void:
	for item in markers:
		if item["id"] == id:
			if location.distance_to(item["p"]) < 47.0:
				interact(id)
			else:
				movement_target = item["p"]
				pending_action = id
			return

func nearest_marker() -> Dictionary:
	var nearest: Dictionary = {}
	var best := INTERACT_DISTANCE
	for item in markers:
		var span := location.distance_to(item["p"])
		if span < best:
			best = span
			nearest = item
	return nearest

func interact(id: String) -> void:
	if transition or is_instance_valid(overlay):
		return
	stop_player()
	var interaction := {}
	for item in markers:
		if item["id"] == id:
			interaction = item.get("interaction", {})
			break
	if interaction.is_empty():
		return
	match str(interaction.get("type", "")):
		"goto_scene":
			go_scene(str(interaction.get("scene", "city")), str(interaction.get("spawn_key", "")))
		"open_map":
			open_map(station_here())
		"start_lesson":
			start_lesson()
		"trigger_pool":
			trigger_pool_dialogue(str(interaction.get("pool", "")))
		"depot_mission":
			var mission_cfg: Dictionary = story.get_scene_config(scene).get("mission_confirm", {})
			if not mission_cfg.is_empty() and story.matches_conditions(mission_cfg.get("conditions", {})):
				confirm_mission(mission_cfg)
			else:
				trigger_pool_dialogue("depot_mission")

func draw_overlay(dim_color: Color = Color("0a1319ba")) -> Control:
	close_overlay()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if dim_color.a > 0.0:
		var dim := ColorRect.new()
		dim.color = dim_color
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(dim)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stop_player()
	return overlay

func close_overlay() -> void:
	if is_instance_valid(overlay):
		overlay.hide()
		overlay.queue_free()
		overlay = null
	dialogue_button = null
	dialogue_stage = null
	map_close_button = null
	if key_dialogue:
		hud.show()
		actors.show()
		world.set_dialogue_focus(false)
	key_dialogue = false
	summary_open = false
	quest_board_open = false
	update_hud_identity(false)

func speak(lines: Array, on_done: Callable = Callable()) -> void:
	if lines.is_empty():
		if on_done.is_valid():
			on_done.call()
		return
	if key_dialogue:
		close_overlay()
	dialogue_data = lines
	dialogue_index = 0
	dialogue_done = on_done
	draw_dialogue()

func speak_dialogue_ids(ids: Array, on_done: Callable = Callable()) -> void:
	var combined: Array = []
	for raw_id in ids:
		var entry := story.trigger_dialogue_by_id(str(raw_id))
		for line in entry.get("lines", []):
			combined.append(line)
	if not combined.is_empty():
		speak(combined, on_done)
	elif on_done.is_valid():
		on_done.call()

func trigger_pool_dialogue(pool: String, on_done: Callable = Callable()) -> void:
	var entry := story.pick_and_trigger_pool(pool)
	if entry.is_empty():
		return
	update_goals()
	var fx: Variant = entry.get("effects", {})
	var has_effects := fx is Dictionary and not (fx as Dictionary).is_empty()
	if has_effects or pool in ["cafe", "market_friend", "market_bench", "city_bulletin", "notebook_start", "notebook_return", "depot_patrol"]:
		var cp_label := str(entry.get("checkpoint_label", _pool_checkpoint_label(pool)))
		save_checkpoint("event_" + pool + "_" + str(entry.get("id", "")), cp_label)
	speak(entry.get("lines", []), on_done)

func draw_dialogue() -> void:
	var use_live: bool = GameSession.display_settings.live_dialogue
	if not key_dialogue:
		var layer := draw_overlay(Color.TRANSPARENT)
		key_dialogue = true
		hud.hide()
		actors.hide()
		dialogue_stage = DialogueStage.new()
		dialogue_stage.setup(layer, null if use_live else ArtLib.get_scene_backdrop(scene))
		panel(Rect2(148, 518, 984, 174), Color("10202af0"), Color("7ce8cc88"), layer)
		dialogue_speaker = label("", Rect2(174, 533, 710, 29), 20, MINT, false, false, layer)
		dialogue_line = label("", Rect2(174, 569, 906, 72), 22, WHITE, true, false, layer)
		dialogue_button = button("", Rect2(954, 638, 148, 39), next_dialogue, layer, true)
		dialogue_button.grab_focus()
	var entry: Variant = dialogue_data[dialogue_index]
	var speaker_text := ""
	var line_text := ""
	var line_vis := "public"
	var character_id := ""
	var emotion := "neutral"
	var portrait: Texture2D
	if entry is Dictionary:
		speaker_text = str(entry.get("speaker", ""))
		line_text = str(entry.get("text", ""))
		line_vis = str(entry.get("visibility", "public"))
		character_id = str(entry.get("character_id", ""))
		emotion = ArtLib.line_emotion(entry)
		portrait = ArtLib.portrait_for_entry(entry, scene)
	elif entry is Array and entry.size() >= 2:
		speaker_text = str(entry[0])
		line_text = str(entry[1])
		portrait = ArtLib.get_portrait_for_line(speaker_text, line_text, false, scene)
	update_hud_identity(line_vis == "classified")
	var focus := location
	if use_live and not character_id.is_empty():
		for person: Dictionary in actors.people:
			if person.get("character_id", "") == character_id:
				focus = location.lerp(person["p"], 0.65)
				break
	world.set_dialogue_focus(use_live, focus)
	dialogue_stage.show_speaker(speaker_text, portrait, emotion, character_id)
	dialogue_speaker.text = speaker_text
	dialogue_line.text = line_text
	refresh_hints()

func next_dialogue() -> void:
	if not key_dialogue:
		return
	dialogue_index += 1
	if dialogue_index < dialogue_data.size():
		draw_dialogue()
		return
	var complete := dialogue_done
	GameSession.record_public_conversation(dialogue_data, day)
	close_overlay()
	if complete.is_valid():
		complete.call()

func _show_bond_feedback(message: String) -> void:
	var plate := UI.glass(root, Rect2(403, 89, 474, 36))
	plate.z_index = 4
	var note := UI.porcelain_label(plate, message, Rect2(10, 0, 454, 36), 14)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.pop_in(plate)
	var fade := plate.create_tween()
	fade.tween_interval(2.2)
	fade.tween_property(plate, "modulate:a", 0.0, 0.2)
	fade.tween_callback(plate.queue_free)

func start_lesson() -> void:
	var exp := story.get_active_experiment(scene)
	if exp.is_empty():
		return
	var done_flag := str(exp.get("done_flag", ""))
	if not done_flag.is_empty() and bool(story.get_flag(done_flag, false)):
		speak_dialogue_ids([str(exp.get("already_done_dialogue_id", ""))])
	else:
		speak_dialogue_ids([str(exp.get("open_dialogue_id", ""))], func() -> void: experiment(exp))

func experiment(exp: Dictionary, feedback: String = "") -> void:
	var layer := draw_overlay()
	panel(Rect2(267, 203, 746, 300), SURFACE, BORDER, layer)
	label(str(exp.get("title", "")), Rect2(294, 226, 676, 42), 28, WHITE, false, false, layer)
	label(str(exp.get("prompt", "")), Rect2(296, 277, 668, 69), 19, MUTED, true, false, layer)
	label(feedback, Rect2(296, 353, 657, 34), 16, AMBER, false, false, layer)
	var options: Array = exp.get("options", [])
	var opt_btns: Array[Button] = []
	for i in range(options.size()):
		opt_btns.append(button(str(options[i]), Rect2(295 + i * 228, 409, 208, 51), choose_experiment.bind(exp, i), layer, true))
	if opt_btns.size() > 1:
		for i in range(opt_btns.size()):
			opt_btns[i].focus_neighbor_left = opt_btns[i].get_path_to(opt_btns[(i - 1 + opt_btns.size()) % opt_btns.size()])
			opt_btns[i].focus_neighbor_right = opt_btns[i].get_path_to(opt_btns[(i + 1) % opt_btns.size()])
	if not opt_btns.is_empty():
		opt_btns[0].grab_focus()

func choose_experiment(exp: Dictionary, index: int) -> void:
	if index != int(exp.get("correct_index", 0)):
		experiment(exp, str(exp.get("wrong_feedback", "")))
		return
	var done_flag := str(exp.get("done_flag", ""))
	if not done_flag.is_empty():
		story.set_flag(done_flag, true)
	if done_flag == "lesson_done" or done_flag == "bridge_answer_done":
		story.set_flag("time_slot", "evening")
		if is_instance_valid(world):
			world.set_time_slot("evening")
	var world_answer := int(exp.get("world_answer", 0))
	if world_answer > 0:
		world.lesson_answer = world_answer
		world.queue_redraw()
	update_goals()
	save_checkpoint("experiment_" + str(exp.get("id", done_flag)), str(exp.get("title", "实验完成")))
	speak_dialogue_ids([str(exp.get("done_dialogue_id", ""))])

func open_cafe() -> void:
	trigger_pool_dialogue("cafe")

func confirm_mission(mission_cfg: Dictionary = {}) -> void:
	var cfg := mission_cfg
	if cfg.is_empty():
		cfg = story.get_scene_config("depot").get("mission_confirm", {})
	var layer := draw_overlay()
	update_hud_identity(str(cfg.get("visibility", "classified")) == "classified")
	panel(Rect2(305, 204, 670, 293), SURFACE, BORDER, layer)
	label(str(cfg.get("title", "")), Rect2(333, 227, 604, 38), 29, WHITE, false, false, layer)
	label(str(cfg.get("body", "")), Rect2(334, 288, 602, 69), 21, MUTED, true, false, layer)
	var go_btn := button(str(cfg.get("confirm_label", "开始行动")), Rect2(334, 395, 290, 53), func() -> void:
		transition = true
		close_overlay()
		GameSession.open_mission(chapter_snapshot())
	, layer, true)
	var back := button(str(cfg.get("cancel_label", "稍后")), Rect2(645, 395, 296, 53), close_overlay, layer, true)
	style_button(back, false)
	go_btn.focus_neighbor_right = go_btn.get_path_to(back)
	go_btn.focus_neighbor_left = go_btn.get_path_to(back)
	back.focus_neighbor_left = back.get_path_to(go_btn)
	back.focus_neighbor_right = back.get_path_to(go_btn)
	go_btn.grab_focus()

func open_map(from: int) -> void:
	if not bool(story.get_scene_config(scene).get("map_enabled", true)) or transition:
		return
	current_route = from
	var layer := draw_overlay()
	panel(Rect2(102, 77, 1076, 572), SURFACE, BORDER, layer)
	label("学园都市", Rect2(131, 99, 490, 48), 34, WHITE, false, false, layer)
	label("23 个学区  ·  交通示意", Rect2(134, 151, 744, 27), 15, MINT, false, false, layer)
	var cancel_hint: String = "B" if GameSession.input.is_gamepad() else GameSession.input.get_action_hint("pause", "keyboard", true)
	map_close_button = button("关闭  " + cancel_hint, Rect2(1022, 103, 123, 42), close_overlay, layer, true)
	style_button(map_close_button, false)
	panel(Rect2(130, 199, 695, 356), Color("142229"), BORDER, layer)
	var diagram: Control = TransitMap.new()
	diagram.position = Vector2(130, 199)
	diagram.size = Vector2(695, 356)
	diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(diagram)
	map_buttons = []
	for i in range(story.districts.size()):
		var number := i + 1
		var station: Vector2 = TransitMap.STOPS[i] + diagram.position
		var has_ev := not story.get_active_quests_for_district(number).is_empty()
		var caption_txt := ("%02d★" % number) if has_ev else ("%02d" % number)
		var node := button(caption_txt, Rect2(station - Vector2(24, 17), Vector2(48, 34)), select_district.bind(number), layer, true)
		map_buttons.append(node)
	map_route_label = label("", Rect2(851, 218, 295, 231), 19, WHITE, true, false, layer)
	map_travel_button = button("", Rect2(849, 479, 296, 54), travel_selected, layer, true)
	label("试玩通车站点  ·  二日站 / 物流区站 / 商业街站", Rect2(132, 576, 815, 36), 15, MUTED, false, false, layer)
	var initial := 11 if from == 7 else 7
	select_district(initial)
	if initial >= 1 and initial <= map_buttons.size():
		map_buttons[initial - 1].grab_focus()

func select_district(number: int) -> void:
	selected_district = number
	for i in range(map_buttons.size()):
		style_button(map_buttons[i], i == number - 1)
	var opened := story.stations.has(number)
	var station_info: Dictionary = story.stations.get(number, {})
	var notice := "%s · %s" % [station_info.get("station_name", ""), station_info.get("summary", "")] if opened else "已列入全城总图"
	var district_name := story.districts[number - 1] if number - 1 < story.districts.size() else ""
	var active_qs := story.get_active_quests_for_district(number)
	var ev_block := ""
	if not active_qs.is_empty():
		var lines: Array[String] = []
		for q in active_qs:
			var tag := "主线" if str(q["kind"]) == "main" else ("支线" if str(q["kind"]) == "side" else "事件")
			lines.append("· [%s] %s" % [tag, str(q["title"])])
		ev_block = "\n\n进行中事件：\n" + "\n".join(lines)
	map_route_label.text = "第 %02d 学区\n%s\n\n%s%s" % [number, district_name, notice, ev_block]
	map_travel_button.disabled = current_route == 0 or current_route == number or not opened
	map_travel_button.text = "乘车前往" if not map_travel_button.disabled else ("前往车站乘车" if opened and current_route == 0 else ("当前车站" if current_route == number else "试作暂未通车"))

func travel_selected() -> void:
	if not is_instance_valid(overlay) or map_travel_button.disabled or transition:
		return
	var destination: Dictionary = story.stations[selected_district]
	var dest_scene := str(destination.get("scene", "city"))
	var dest_station := str(destination.get("station_name", ""))
	close_overlay()
	transition = true
	go_scene("railcar")
	var ride := draw_overlay()
	ride.get_child(0).color = Color("101b2020")
	var rail_tex := ArtLib.get_scene_backdrop("railcar")
	if rail_tex != null:
		var cabin := TextureRect.new()
		cabin.texture = rail_tex
		cabin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cabin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		cabin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cabin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ride.add_child(cabin)
	UI.panel(ride, Rect2(410, 566, 460, 75), Color("0d1b26f0"), Color("7ce8cc99"))
	label("下一站  ·  " + dest_station, Rect2(438, 580, 420, 44), 24, MINT, false, false, ride)
	await get_tree().create_timer(2.05).timeout
	go_scene(dest_scene, "rail_arrival")
	close_overlay()
	transition = false

func station_here() -> int:
	return int(story.get_scene_config(scene).get("station_here", 0))

func open_quest_board() -> void:
	if transition or scene == "railcar":
		return
	var layer := draw_overlay()
	quest_board_open = true
	panel(Rect2(138, 72, 1004, 576), SURFACE, BORDER, layer)
	label("事件与任务簿（自由推进）", Rect2(168, 94, 560, 42), 30, WHITE, false, false, layer)
	label("各学区的主线、支线与街区事件可按任意顺序推进；选中任意项可固定追踪。", Rect2(170, 140, 740, 24), 14, MINT, false, false, layer)
	var close_btn := button("关闭", Rect2(1008, 98, 106, 38), close_overlay, layer, true)
	style_button(close_btn, false)

	var entries := story.get_quest_board_entries()
	var active_list: Array[Dictionary] = []
	var done_list: Array[Dictionary] = []
	for item in entries:
		if str(item["status"]) == "active":
			active_list.append(item)
		else:
			done_list.append(item)

	var focus_btns: Array[Button] = []
	label("进行中（%d）" % active_list.size(), Rect2(170, 178, 320, 26), 16, AMBER, false, false, layer)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(168, 208)
	scroll.size = Vector2(952, 304)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layer.add_child(scroll)
	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(list_box)
	for item in active_list:
		var qid := str(item["id"])
		var is_tracked := bool(item["tracked"])
		var ow_dist := int(item.get("open_world_district", 0))
		var tag := "主线" if str(item["kind"]) == "main" else ("支线" if str(item["kind"]) == "side" else "事件")
		var row_panel := Panel.new()
		row_panel.custom_minimum_size = Vector2(928, 58)
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		row_panel.add_theme_stylebox_override("panel", make_style(Color("16242b"), MINT if is_tracked else BORDER))
		list_box.add_child(row_panel)
		var text_w := 644 if ow_dist > 0 else 736
		label("[%s · 第%02d学区] %s" % [tag, int(item["district"]), str(item["title"])], Rect2(16, 6, text_w, 24), 16, MINT if is_tracked else WHITE, false, false, row_panel)
		label(str(item["summary"]), Rect2(16, 30, text_w, 22), 13, MUTED, false, false, row_panel)
		if ow_dist > 0:
			var ow_btn := button("3D实景", Rect2(672, 11, 90, 36), func() -> void:
				close_overlay()
				GameSession.chapter_state = chapter_snapshot()
				save_checkpoint("open_world_jump_%02d" % ow_dist, _scene_checkpoint_label(scene))
				GameSession.open_district(ow_dist)
			, row_panel, true)
			style_button(ow_btn, false)
			ow_btn.add_theme_font_size_override("font_size", 13)
		var track_btn := button("取消追踪" if is_tracked else "追踪", Rect2(770, 11, 142, 36), func() -> void:
			story.set_tracked_quest("" if is_tracked else qid)
			update_goals()
			save_checkpoint("track_" + (qid if not is_tracked else "auto"), _scene_checkpoint_label(scene))
			open_quest_board()
		, row_panel, true)
		style_button(track_btn, not is_tracked)
		focus_btns.append(track_btn)

	var done_y := 524
	var done_titles: Array[String] = []
	for item in done_list:
		done_titles.append(str(item["title"]))
	var done_summary := "已完成（%d）：%s" % [done_list.size(), " / ".join(done_titles) if not done_titles.is_empty() else "暂无"]
	label(done_summary, Rect2(170, done_y, 940, 96), 14, MUTED, true, false, layer)

	focus_btns.append(close_btn)
	for i in range(focus_btns.size()):
		focus_btns[i].focus_neighbor_top = focus_btns[i].get_path_to(focus_btns[(i - 1 + focus_btns.size()) % focus_btns.size()])
		focus_btns[i].focus_neighbor_bottom = focus_btns[i].get_path_to(focus_btns[(i + 1) % focus_btns.size()])
	focus_btns[0].grab_focus()

func open_chapter_summary() -> void:
	var layer := draw_overlay()
	summary_open = true
	save_checkpoint("chapter1_complete", "第一章 · 交付前夜结算完成")
	panel(Rect2(256, 118, 768, 484), SURFACE, BORDER, layer)
	label("第一章「交付前夜」 · 章节结算", Rect2(292, 146, 696, 44), 30, WHITE, false, false, layer)
	label("学园都市 · 第七学区 / 第十一学区", Rect2(294, 194, 680, 26), 15, MINT, false, false, layer)

	var stats: Dictionary = GameSession.last_mission_stats
	var elapsed_total := snappedf((Time.get_ticks_usec() - chapter_start_usec) / 1000000.0, 0.1)
	var mission_sec := float(stats.get("elapsed_sec", 0.0))
	var hits_taken := int(stats.get("hits_taken", 0))
	var takedowns := int(stats.get("takedowns", 0))
	var moves_arr: Array = stats.get("moves_used", [])
	var moves_text := "、".join(moves_arr) if not moves_arr.is_empty() else "基础体术"
	var optional_done := 0
	if cafe_seen >= 1:
		optional_done += 1
	if cafe_followed:
		optional_done += 1
	if market_task >= 3:
		optional_done += 1

	var rows := [
		"本段行程用时：%.1f 秒（仓库行动 %.1f 秒）" % [elapsed_total, mission_sec],
		"战斗受击次数：%d 次　　压制技处决：%d 次" % [hits_taken, takedowns],
		"记录招式（%d 项）：%s" % [moves_arr.size(), moves_text],
		"实验授课：杠杆平衡 %s　·　纸桥承重 %s" % ["已完成" if lesson_done else "未完成", "已完成" if bridge_answer_done else "未完成"],
		"可选日常进度：%d / 3（餐厅传闻 %d 场 · 后续 %s · 佐天支线 %s）" % [
			optional_done,
			cafe_seen,
			"已看" if cafe_followed else "未看",
			"已完成" if market_task >= 3 else "进行中",
		],
		"已自动保存至进度存档（已解锁仓库战区训练挑战）。",
	]
	for idx in range(rows.size()):
		label(rows[idx], Rect2(296, 238 + idx * 44, 688, 36), 17, WHITE if idx < 3 else MUTED, true, false, layer)

	var stay_btn := button("继续自由漫游", Rect2(296, 522, 324, 48), close_overlay, layer, true)
	var menu_btn := button("返回主菜单", Rect2(660, 522, 324, 48), func() -> void:
		close_overlay()
		return_to_menu()
	, layer, true)
	style_button(menu_btn, false)
	stay_btn.focus_neighbor_left = stay_btn.get_path_to(menu_btn)
	stay_btn.focus_neighbor_right = stay_btn.get_path_to(menu_btn)
	menu_btn.focus_neighbor_left = menu_btn.get_path_to(stay_btn)
	menu_btn.focus_neighbor_right = menu_btn.get_path_to(stay_btn)
	stay_btn.grab_focus()

func advance_time_slot() -> String:
	var order := ["afternoon", "evening", "night"]
	var cur := str(story.get_flag("time_slot", "afternoon"))
	var idx := order.find(cur)
	var next_slot: String = order[(idx + 1) % order.size()]
	story.set_flag("time_slot", next_slot)
	if is_instance_valid(world):
		world.set_time_slot(next_slot)
	update_goals()
	save_checkpoint("time_" + next_slot, _scene_checkpoint_label(scene))
	return next_slot

func open_pause_menu() -> void:
	if transition or is_instance_valid(overlay) or scene == "railcar":
		return
	var layer := draw_overlay()
	var can_summary := day > 1 and bridge_answer_done
	var card_h := 604 if can_summary else 552
	var card_y := (STAGE_SIZE.y - card_h) * 0.5
	panel(Rect2(420, card_y, 440, card_h), SURFACE, BORDER, layer)
	label("行程菜单", Rect2(448, card_y + 22, 384, 42), 28, WHITE, false, false, layer)
	var items: Array[Button] = []
	var y_cursor := card_y + 78
	var resume_btn := button("继续行程", Rect2(448, y_cursor, 384, 44), close_overlay, layer, true)
	items.append(resume_btn)
	y_cursor += 54
	var save_btn := button("存档 / 读档", Rect2(448, y_cursor, 384, 42), func() -> void:
		if not is_instance_valid(save_panel):
			save_panel = SaveLoadPanel.open_in(root, {
				"allow_save": true,
				"open_world_mode": false,
				"district_id": GameSession.current_open_district,
			}, func() -> void:
				save_panel = null
				if is_instance_valid(resume_btn):
					resume_btn.grab_focus()
			)
	, layer, true)
	items.append(save_btn)
	y_cursor += 52
	var quick_btn := button("前往当前目标", Rect2(448, y_cursor, 384, 42), func() -> void:
		close_overlay()
		quick_action()
	, layer, true)
	items.append(quick_btn)
	y_cursor += 52
	var slot_btn := button("切换时段（午后 / 傍晚 / 深夜）", Rect2(448, y_cursor, 384, 42), func() -> void:
		close_overlay()
		advance_time_slot()
	, layer, true)
	items.append(slot_btn)
	y_cursor += 52
	if can_summary:
		var sum_btn := button("查看第一章结算", Rect2(448, y_cursor, 384, 42), func() -> void:
			open_chapter_summary()
		, layer, true)
		items.append(sum_btn)
		y_cursor += 52
	var map_m := button("城市地图", Rect2(448, y_cursor, 384, 42), func() -> void:
		close_overlay()
		var spot := nearest_marker()
		open_map(station_here() if spot.get("id", "") == "rail" else 0)
	, layer, true)
	items.append(map_m)
	y_cursor += 52
	var rebind_m := button("按键设置", Rect2(448, y_cursor, 384, 42), func() -> void:
		if not is_instance_valid(rebind_panel):
			rebind_panel = RebindPanel.open_in(root, func() -> void:
				rebind_panel = null
				if is_instance_valid(resume_btn):
					resume_btn.grab_focus()
			)
	, layer, true)
	items.append(rebind_m)
	y_cursor += 52
	var settings := GameSession.display_settings
	var mode_btn := button(settings.dialogue_mode_label(), Rect2(448, y_cursor, 384, 42), settings.toggle_dialogue_presentation, layer, true)
	mode_btn.pressed.connect(func() -> void: mode_btn.text = settings.dialogue_mode_label())
	items.append(mode_btn)
	y_cursor += 52
	var menu_m := button("返回主菜单", Rect2(448, y_cursor, 384, 42), func() -> void:
		close_overlay()
		return_to_menu()
	, layer, true)
	items.append(menu_m)
	for i in range(1, items.size()):
		style_button(items[i], false)
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	resume_btn.grab_focus()

func toggle_fullscreen() -> void:
	GameSession.toggle_fullscreen()

func _unhandled_input(event: InputEvent) -> void:
	if transition or is_instance_valid(rebind_panel) or is_instance_valid(save_panel):
		return
	if event.is_action_pressed("toggle_fullscreen"):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if key_dialogue:
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			next_dialogue()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(overlay):
		if quest_board_open and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_J:
			close_overlay()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(map_travel_button) and map_travel_button.get_parent() == overlay and event.is_action_pressed("open_map"):
			close_overlay()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			close_overlay()
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_J:
		open_quest_board()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("open_map"):
		var spot := nearest_marker()
		open_map(station_here() if spot.get("id", "") == "rail" else 0)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
		var spot := nearest_marker()
		if not spot.is_empty():
			interact(spot["id"])
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		open_pause_menu()
		get_viewport().set_input_as_handled()
		return

	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed or not STAGE_RECT.has_point(event.position):
		return
	var position: Vector2 = event.position / STAGE_SCALE
	for item in markers:
		var p: Vector2 = item["p"]
		if position.distance_to(p) < 33.0 or Rect2(p - Vector2(64, 56), Vector2(128, 32)).has_point(position):
			move_to_marker(item["id"])
			return
	movement_target = constrain(position)
	pending_action = ""

func constrain(p: Vector2) -> Vector2:
	var min_y := float(story.get_scene_config(scene).get("walk_min_y", 251.0))
	return Vector2(clampf(p.x, 23.0, 896.0), clampf(p.y, min_y, 480.0))

func directional_input() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")

func _process(delta: float) -> void:
	var dt := minf(delta, 0.04)
	var moving := false
	if not is_instance_valid(overlay) and not transition:
		var direction := directional_input()
		if direction.length_squared() > 0.0:
			stop_player()
		elif movement_target != Vector2.INF:
			direction = movement_target - location
			if direction.length() <= 202.0 * dt + 1.0:
				location = movement_target
				var next := pending_action
				stop_player()
				if not next.is_empty():
					interact(next)
				direction = Vector2.ZERO
		if direction.length_squared() > 0.0:
			facing = direction.normalized()
			location = constrain(location + facing * 202.0 * dt)
			moving = true
	step_time += dt * 18.0
	var cfg := story.get_scene_config(scene)
	if int(cfg.get("crowd_count", 0)) > 0:
		var npcs: Array = cfg.get("npcs", [])
		var first := npcs.size()
		for i in range(first, actors.people.size()):
			var pivot := float(29 + (i * 171) % 860)
			var stride := sin(step_time * 0.049 + i * 1.64) * 17.0
			actors.people[i]["p"].x = clampf(pivot + stride, 23.0, 896.0)
	actors.player = location
	world.update_people(location, facing, moving, 0.0, actors.people, [])
	actors.queue_redraw()
