extends Node

const World = preload("res://live_world.gd")
const Actors = preload("res://actors.gd")
const Story = preload("res://story.gd")
const TransitMap = preload("res://transit_map.gd")
const RebindPanel = preload("res://rebind_panel.gd")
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
const STATIONS := {7: ["city", "二日站", "常盘台、公共街区"], 11: ["depot", "物流区站", "仓库街、任务入口"], 15: ["market", "商业街站", "商业街、跑道试装摊位"]}

var world: Node3D
var scene_view: SubViewport
var actors: Node2D
var root: Control
var main_font: SystemFont
var place_label: Label
var time_label: Label
var goal_title: Label
var goal_body: Label
var location_hint: Label
var status_label: Label
var action_button: Button
var map_button: Button
var fullscreen_button: Button
var menu_button: Button
var controls_hint: Label
var overlay: Control
var rebind_panel: Control
var dialogue_button: Button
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
var lesson_done := false
var bridge_answer_done := false
var day := 1
var cafe_events: Array[String] = ["rumor", "sweets"]
var cafe_seen := 0
var cafe_followed := false
var market_task := 0
var dialogue_data: Array = []
var dialogue_index := 0
var dialogue_done: Callable
var current_route := 0
var selected_district := 7
var map_route_label: Label
var map_travel_button: Button
var map_buttons: Array[Button] = []

func _ready() -> void:
	main_font = SystemFont.new()
	main_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	scene_view = SubViewport.new()
	scene_view.size = Vector2i(STAGE_SIZE)
	scene_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	scene_view.own_world_3d = true
	add_child(scene_view)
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
	cafe_events.shuffle()
	if GameSession.chapter_state.is_empty():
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
	panel(Rect2(20, 19, 395, 82), Color("142127ed"), BORDER)
	label("HUNTER", Rect2(36, 25, 153, 47), 33, WHITE, false, true)
	place_label = label("", Rect2(197, 28, 209, 29), 15, WHITE)
	time_label = label("", Rect2(198, 59, 204, 24), 12, MINT)
	label("科学侧外传", Rect2(39, 69, 133, 17), 12, MUTED)
	panel(Rect2(991, 88, 269, 282), Color("19272def"), BORDER)
	label("行程", Rect2(1009, 103, 229, 24), 13, MINT)
	goal_title = label("", Rect2(1008, 134, 233, 35), 23, WHITE)
	goal_body = label("", Rect2(1009, 179, 232, 75), 15, MUTED, true)
	status_label = label("", Rect2(1009, 256, 232, 27), 13, AMBER, true)
	action_button = button("", Rect2(1008, 288, 235, 38), func() -> void: quick_action())
	map_button = button("", Rect2(1008, 332, 235, 27), func() -> void: open_map(0))
	style_button(map_button, false)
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
		controls_hint.text = "%s 移动　　%s 交互　　%s 地图" % [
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

func chapter_snapshot() -> Dictionary:
	return {
		"scene": scene, "day": day, "lesson": lesson_done, "paper": bridge_answer_done,
		"cafe_events": cafe_events.duplicate(), "cafe_seen": cafe_seen,
		"cafe_followed": cafe_followed, "market_task": market_task
	}

func restore_chapter() -> void:
	var snapshot := GameSession.chapter_state
	day = int(snapshot["day"])
	lesson_done = bool(snapshot["lesson"])
	bridge_answer_done = bool(snapshot["paper"])
	cafe_events.assign(snapshot["cafe_events"])
	cafe_seen = int(snapshot["cafe_seen"])
	cafe_followed = bool(snapshot["cafe_followed"])
	market_task = int(snapshot["market_task"])
	if GameSession.mission_complete:
		GameSession.mission_complete = false
		day = 2
		go_scene("depot")
		speak(Story.RETRIEVAL + Story.DELIVERED, func() -> void:
			status_label.text = "行动完成 · 证人和档案均已移交"
		)
	else:
		go_scene(snapshot["scene"])

func return_to_menu() -> void:
	if transition or is_instance_valid(overlay):
		return
	GameSession.chapter_state = chapter_snapshot()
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
	(root if parent == null else parent).add_child(node)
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
	(root if parent == null else parent).add_child(node)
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
	(root if parent == null else parent).add_child(node)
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

func go_scene(next: String) -> void:
	scene = next
	stop_player()
	world.paper_lesson = scene == "school" and day > 1
	world.show_scene(scene)
	actors.people = []
	match scene:
		"city", "market":
			location = Vector2(762, 391) if day > 1 else Vector2(430, 394)
			if scene == "market":
				location = Vector2(752, 391)
				actors.people.append({"p": Vector2(243, 359), "color": Color("a7766e"), "hair": "34374a"})
			for i in range(12):
				var x := float(29 + (i * 171) % 860)
				var y := float(307 + (i * 51) % 110)
				actors.people.append({"p": Vector2(x, y), "color": Color("566865").lightened((i % 5) * 0.08)})
		"school":
			location = Vector2(117, 422)
			actors.people = [{"p":Vector2(386,312),"color":Color("b29a78"),"hair":"725347"},{"p":Vector2(560,304),"color":Color("4d5f68"),"hair":"36343b"},{"p":Vector2(246,307),"color":Color("aa987b"),"hair":"876254"}]
		"cafe":
			location = Vector2(118, 422)
			actors.people = [{"p":Vector2(434,292),"color":Color("6c7889"),"hair":"2d3442"},{"p":Vector2(503,295),"color":Color("b29a78"),"hair":"725347"},{"p":Vector2(502,367),"color":Color("757b95"),"hair":"3a3d4c"}]
		"railcar":
			location = Vector2(474, 325)
			actors.people = [{"p":Vector2(236,287),"color":Color("698187")},{"p":Vector2(707,301),"color":Color("99756c")}]
		"depot": location = Vector2(118, 392)
	actors.player = location
	update_goals()
	actors.queue_redraw()

func marker(id: String, title: String, at: Vector2) -> Dictionary:
	return {"id": id, "name": title, "p": at}

func update_goals() -> void:
	markers = []
	map_button.disabled = scene == "railcar"
	var title := ""
	var details := ""
	var guide := "点地面可行走。点场景标签可前往设施。"
	var action := ""
	status_label.text = ""
	match scene:
		"city":
			place_label.text = "第七学区  /  公共街区"
			time_label.text = "大霸星祭筹备期  ·  第 %d 日午后" % day
			markers = [marker("cafe", "家庭餐厅", Vector2(145, 328)),marker("school", "常盘台·授课入口", Vector2(454, 331)),marker("rail", "二日站", Vector2(754, 330))]
			if day > 1:
				title = "今天还有一堂课"
				details = "原始档案已封存。回常盘台做纸桥实验，或在街上看看学生们在聊什么。"
				action = "前往常盘台"
				if bridge_answer_done:
					title = "学园都市的午后"
					details = "两堂课与交付前夜已完成。可以继续逛街、乘车，或在餐厅看看后续。"
					action = "前往家庭餐厅"
			elif lesson_done:
				title = "放学后的行程"
				details = "课已上完。去餐厅坐坐，或者从二日站乘电车前往第十一学区。"
				action = "前往二日站"
			else:
				title = "今天的理科实验"
				details = "久世律，常盘台外聘理科老师。公开档案登记为 Lv.0。今天带学生做杠杆实验。"
				action = "前往常盘台"
		"school":
			place_label.text = "第七学区  /  常盘台实验教室"
			time_label.text = "大霸星祭筹备期  ·  第 %d 日午后" % day
			var done := bridge_answer_done if day > 1 else lesson_done
			markers = [marker("lesson", "纸桥实验" if day > 1 else "实验台", Vector2(464, 297)),marker("exit", "离校", Vector2(83, 444))]
			title = "下课了" if done else ("普通理科 · 纸桥" if day > 1 else "普通理科 · 杠杆")
			details = "实验记录已收齐。" if done else "御坂美琴和其他学生已经到齐。靠近实验台，带她们做完今天的实验。"
			action = "返回公共街区" if done else "前往实验台"
		"cafe":
			place_label.text = "第七学区  /  家庭餐厅"
			time_label.text = "第 %d 日  ·  放学后" % day
			markers = [marker("table", "靠窗的桌子", Vector2(462, 325)), marker("exit_cafe", "返回街区", Vector2(84, 444))]
			title = "靠窗留了个位置"
			details = "佐天、初春和御坂在窗边。最近附近的商店正忙着筹备大霸星祭。"
			action = "去窗边坐坐"
		"market":
			place_label.text = "第十五学区  /  商业街"
			time_label.text = "第 %d 日  ·  傍晚" % day
			markers = [marker("rail", "商业街站", Vector2(754, 330)), marker("market_friend", "佐天泪子", Vector2(243, 359))]
			if market_task == 1:
				markers.append(marker("market_bench", "站前长椅", Vector2(829, 405)))
			title = ["试跑之前", "找回号码夹", "物归原主", "商业街的傍晚"][market_task]
			details = ["佐天在等摊位开张，好像有什么东西落下了。", "她在车站等过人，去站前长椅看看蓝色夹子还在不在。", "号码夹已经找到，拿回给佐天。", "号码夹已经归还。商家还在布置今晚的试跑摊位。"][market_task]
			action = ["和佐天聊聊", "前往长椅", "归还号码夹", "前往车站"][market_task]
		"railcar":
			place_label.text = "学园都市  /  通勤电车"
			time_label.text = "列车运行中"
			title = "前往下一站"
			details = "列车即将到站。"
		"depot":
			place_label.text = "第十一学区  /  仓库街站口"
			time_label.text = "大霸星祭筹备期  ·  第 %d 日" % day
			markers = [marker("rail", "物流区站", Vector2(119, 345)),marker("mission", "装卸区入口", Vector2(750, 410))]
			title = "交付前夜" if day == 1 else "仓库街"
			details = "理事长指令要求带回被替换的测定报告。行动开始后，任务现场转入夜间。" if day == 1 else "昨晚的仓库已经恢复交接。站台可以乘车返回第七学区。"
			action = "前往装卸区" if day == 1 else "返回车站"
	goal_title.text = title
	goal_body.text = details
	location_hint.text = guide
	action_button.text = action
	action_button.disabled = scene == "railcar"
	actors.points = markers
	actors.queue_redraw()

func quick_action() -> void:
	if transition or is_instance_valid(overlay):
		return
	match scene:
		"city": move_to_marker("cafe" if bridge_answer_done else ("rail" if lesson_done and day == 1 else "school"))
		"school": move_to_marker("exit" if (bridge_answer_done if day > 1 else lesson_done) else "lesson")
		"cafe": move_to_marker("table")
		"market": move_to_marker(["market_friend", "market_bench", "market_friend", "rail"][market_task])
		"depot": move_to_marker("mission" if day == 1 else "rail")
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
	match id:
		"school": go_scene("school")
		"exit": go_scene("city")
		"exit_cafe":
			go_scene("city")
			location = Vector2(145, 373)
		"lesson": start_lesson()
		"cafe": go_scene("cafe")
		"table": open_cafe()
		"rail": open_map(station_here())
		"market_friend": meet_saten()
		"market_bench":
			market_task = 2
			update_goals()
			speak([["久世律", "蓝色夹子，写着三号。长椅下边卡着一张报名单。"]])
		"mission":
			if day > 1:
				speak([["装卸员", "今晚的交接单都核对过了。车站在前面。"]])
			elif not lesson_done:
				speak([["日程提醒", "今天的理科实验还没上完。交付任务将在晚间启动。"]])
			else:
				confirm_mission()
func draw_overlay() -> Control:
	close_overlay()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color("0a1319ba")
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
	map_close_button = null
	key_dialogue = false

func speak(lines: Array, on_done: Callable = Callable()) -> void:
	dialogue_data = lines
	dialogue_index = 0
	dialogue_done = on_done
	draw_dialogue()

func draw_dialogue() -> void:
	var layer := draw_overlay()
	key_dialogue = true
	panel(Rect2(151, 507, 968, 184), Color("1a2b31"), Color("5e7770"), layer)
	var words: Array = dialogue_data[dialogue_index]
	label(words[0], Rect2(174, 527, 710, 27), 19, MINT, false, false, layer)
	label(words[1], Rect2(174, 563, 903, 76), 22, WHITE, true, false, layer)
	var next := "结束" if dialogue_index == dialogue_data.size() - 1 else "继续"
	var adv := _interact_prompt_key() if GameSession.input.is_gamepad() else "Enter"
	dialogue_button = button("%s  ·  %s" % [next, adv], Rect2(949, 637, 147, 39), next_dialogue, layer, true)
	dialogue_button.grab_focus()

func next_dialogue() -> void:
	if not key_dialogue:
		return
	dialogue_index += 1
	if dialogue_index < dialogue_data.size():
		draw_dialogue()
		return
	var complete := dialogue_done
	close_overlay()
	if complete.is_valid():
		complete.call()

func start_lesson() -> void:
	if day > 1:
		if bridge_answer_done:
			speak([["御坂美琴", "实验表我放桌上了。下回再换个桥型试试。"]])
		else:
			speak([["久世律", "两组都用一张纸。想比桥的结构，先想想哪项条件得一样。"],["御坂美琴", "那我先把隔壁桌的砝码借来。她们桥垮了还不让我看。"]], func() -> void: experiment(true))
	elif lesson_done:
		speak([["御坂美琴", "结果都记好了。下次我想换一组砝码再试。"]])
	else:
		speak(Story.LESSON_OPEN, func() -> void: experiment(false))

func experiment(paper: bool, feedback: String = "") -> void:
	var layer := draw_overlay()
	panel(Rect2(267, 203, 746, 300), SURFACE, BORDER, layer)
	label("纸桥承重" if paper else "让杠杆保持水平", Rect2(294, 226, 676, 42), 28, WHITE, false, false, layer)
	label("两组用同样的一张纸。比较不同桥型时，应怎样摆支座？" if paper else "左侧有 3 个等重砝码，离支点 20 厘米。把右侧的 2 个砝码放在哪里？", Rect2(296, 277, 668, 69), 19, MUTED, true, false, layer)
	label(feedback, Rect2(296, 353, 657, 34), 16, AMBER, false, false, layer)
	var options: Array = ["两桥跨距相同", "让结实的桥更短", "随便摆"] if paper else ["20 厘米", "30 厘米", "40 厘米"]
	var opt_btns: Array[Button] = []
	for i in range(3):
		opt_btns.append(button(options[i], Rect2(295 + i * 228, 409, 208, 51), choose_experiment.bind(paper, i), layer, true))
	for i in range(3):
		opt_btns[i].focus_neighbor_left = opt_btns[i].get_path_to(opt_btns[(i - 1 + 3) % 3])
		opt_btns[i].focus_neighbor_right = opt_btns[i].get_path_to(opt_btns[(i + 1) % 3])
	opt_btns[0].grab_focus()

func choose_experiment(paper: bool, index: int) -> void:
	if (paper and index != 0) or (not paper and index != 1):
		experiment(paper, "先把两座桥的跨距对齐，再比较承重。" if paper else "左侧是 3 × 20。试着让右侧的砝码数乘距离得到同一个数。")
		return
	if paper:
		bridge_answer_done = true
		update_goals()
		speak([["久世律", "支座在同一组刻度上了。现在一块一块加。"],["御坂美琴", "这次大家都看见了吧？等着，我去拿记录表。"]])
	else:
		lesson_done = true
		world.lesson_answer = 30
		world.queue_redraw()
		update_goals()
		speak(Story.LESSON_END)

func open_cafe() -> void:
	if day > 1 and not cafe_followed:
		cafe_followed = true
		speak(Story.CAFE_FOLLOWUP)
		return
	if cafe_seen < cafe_events.size():
		var event := cafe_events[cafe_seen]
		cafe_seen += 1
		speak(Story.CAFE_RUMOR if event == "rumor" else Story.CAFE_SWEETS)
	else:
		speak([["店员", "靠窗的位置空着。今天的菜单还在桌上。"]])

func meet_saten() -> void:
	match market_task:
		0:
			market_task = 1
			update_goals()
			speak([["佐天泪子", "老师，您从车站过来的吗？我刚才在那儿坐了一会儿，三号的蓝色号码夹就不见了。"],
				["久世律", "你先在这里等。长椅是哪张？"],
				["佐天泪子", "顺着车站往前走，靠橱窗那张。说起来，我还没报上名呢。"]])
		1:
			speak([["佐天泪子", "靠橱窗的那张长椅。我出门太急，夹得只剩一个角了。"]])
		2:
			market_task = 3
			update_goals()
			speak([["久世律", "两样都在。把报名单折一下，再用这个夹住。"],
				["佐天泪子", "谢谢！刚好轮到三号。等试跑完我去给初春买芭菲。"]])
		3:
			speak([["佐天泪子", "我给初春发了消息，说我今天连号码夹都追得回来。她让我跑完再吹牛。"]])

func confirm_mission() -> void:
	var layer := draw_overlay()
	panel(Rect2(305, 204, 670, 293), SURFACE, BORDER, layer)
	label("交付前夜", Rect2(333, 227, 604, 38), 29, WHITE, false, false, layer)
	label("HUNTER，追回原始测定报告，确认技师安全。现场尚无我方人员。", Rect2(334, 288, 602, 69), 21, MUTED, true, false, layer)
	var go_btn := button("开始行动", Rect2(334, 395, 290, 53), func() -> void:
		transition = true
		close_overlay()
		GameSession.open_mission(chapter_snapshot())
	, layer, true)
	var back := button("稍后", Rect2(645, 395, 296, 53), close_overlay, layer, true)
	style_button(back, false)
	go_btn.focus_neighbor_right = go_btn.get_path_to(back)
	go_btn.focus_neighbor_left = go_btn.get_path_to(back)
	back.focus_neighbor_left = back.get_path_to(go_btn)
	back.focus_neighbor_right = back.get_path_to(go_btn)
	go_btn.grab_focus()

func open_map(from: int) -> void:
	if scene == "railcar" or transition:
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
	for i in range(23):
		var number := i + 1
		var station: Vector2 = TransitMap.STOPS[i] + diagram.position
		var node := button("%02d" % number, Rect2(station - Vector2(22, 17), Vector2(44, 34)), select_district.bind(number), layer, true)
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
	var opened := STATIONS.has(number)
	var notice := "%s · %s" % [STATIONS[number][1], STATIONS[number][2]] if opened else "已列入全城总图"
	map_route_label.text = "第 %02d 学区\n%s\n\n%s" % [number, Story.DISTRICTS[number - 1], notice]
	map_travel_button.disabled = current_route == 0 or current_route == number or not opened
	map_travel_button.text = "乘车前往" if not map_travel_button.disabled else ("前往车站乘车" if opened and current_route == 0 else ("当前车站" if current_route == number else "试作暂未通车"))

func travel_selected() -> void:
	if not is_instance_valid(overlay) or map_travel_button.disabled or transition:
		return
	var destination: Array = STATIONS[selected_district]
	close_overlay()
	transition = true
	go_scene("railcar")
	var ride := draw_overlay()
	ride.get_child(0).color = Color("101b2020")
	panel(Rect2(410, 566, 460, 75), Color("1a2d33ef"), Color("5b766e"), ride)
	label("下一站  ·  " + destination[1], Rect2(438, 580, 420, 44), 24, MINT, false, false, ride)
	await get_tree().create_timer(2.05).timeout
	go_scene(destination[0])
	if destination[0] == "city":
		location = Vector2(758, 391)
	close_overlay()
	transition = false

func station_here() -> int:
	match scene:
		"city": return 7
		"depot": return 11
		"market": return 15
	return 0

func open_pause_menu() -> void:
	if transition or is_instance_valid(overlay) or scene == "railcar":
		return
	var layer := draw_overlay()
	panel(Rect2(420, 162, 440, 396), SURFACE, BORDER, layer)
	label("行程菜单", Rect2(448, 184, 384, 42), 28, WHITE, false, false, layer)
	var resume_btn := button("继续行程", Rect2(448, 240, 384, 44), close_overlay, layer, true)
	var quick_btn := button("前往当前目标", Rect2(448, 294, 384, 42), func() -> void:
		close_overlay()
		quick_action()
	, layer, true)
	var map_m := button("城市地图", Rect2(448, 346, 384, 42), func() -> void:
		close_overlay()
		var spot := nearest_marker()
		open_map(station_here() if spot.get("id", "") == "rail" else 0)
	, layer, true)
	var rebind_m := button("按键设置", Rect2(448, 398, 384, 42), func() -> void:
		if not is_instance_valid(rebind_panel):
			rebind_panel = RebindPanel.open_in(root, func() -> void:
				rebind_panel = null
				if is_instance_valid(resume_btn):
					resume_btn.grab_focus()
			)
	, layer, true)
	var menu_m := button("返回主菜单", Rect2(448, 450, 384, 42), func() -> void:
		close_overlay()
		return_to_menu()
	, layer, true)
	for b in [quick_btn, map_m, rebind_m, menu_m]:
		style_button(b, false)
	var items := [resume_btn, quick_btn, map_m, rebind_m, menu_m]
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[i].get_path_to(items[(i - 1 + items.size()) % items.size()])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])
	resume_btn.grab_focus()

func toggle_fullscreen() -> void:
	GameSession.toggle_fullscreen()

func _unhandled_input(event: InputEvent) -> void:
	if transition or is_instance_valid(rebind_panel):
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
		if is_instance_valid(map_travel_button) and map_travel_button.get_parent() == overlay and event.is_action_pressed("open_map"):
			close_overlay()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			close_overlay()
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
	var min_y := 293.0 if scene in ["city", "school", "market", "cafe"] else 251.0
	var result := Vector2(clampf(p.x, 23.0, 896.0), clampf(p.y, min_y, 480.0))
	return result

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
	if scene in ["city", "market"]:
		var first := 1 if scene == "market" else 0
		for i in range(first, actors.people.size()):
			var pivot := float(29 + (i * 171) % 860)
			var stride := sin(step_time * 0.049 + i * 1.64) * 17.0
			actors.people[i]["p"].x = clampf(pivot + stride, 23.0, 896.0)
	actors.player = location
	var gait := sin(step_time) * 3.2 if moving else 0.0
	world.update_people(location, facing, gait, 0.0, actors.people, [])
	actors.queue_redraw()
