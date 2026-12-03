extends Node

const Protagonist := preload("res://protagonist_profile.gd")

const UI = preload("res://interface.gd")
const ArtLib = preload("res://art_library.gd")
const DisplaySettingsPanel = preload("res://display_settings_panel.gd")
const RebindPanel = preload("res://rebind_panel.gd")
const SaveLoadPanel = preload("res://save_load_panel.gd")
const AiSettingsPanel = preload("res://world/ai_settings_panel.gd")
const WorldRegistry = preload("res://world/world_registry.gd")
var root: Control
var controls_layer: Control
var controls_rows_parent: Control
var controls_back_btn: Button
var rebind_panel: Control
var rebind_btn: Button
var controls_btn: Button
var settings_panel: Control
var settings_button: Button
var save_panel: Control
var save_menu_btn: Button
var ai_panel: Control
var ai_menu_btn: Button
var fullscreen_btn: Button
var system_layer: Control
var system_menu_btn: Button
var continue_button: Button
var chapter_button: Button
var model_btn: Button
var save_hint_label: Label

func _check_packaged_portraits(args: PackedStringArray) -> bool:
	var requested := PackedStringArray(Protagonist.PORTRAIT_VARIANTS.keys())
	for arg: String in args:
		if arg.begins_with("--firefly-portraits="):
			requested = arg.trim_prefix("--firefly-portraits=").split(",", false)
	# 逐一对照包内声明复制的文件，避免白大褂回退掩盖差分缺失。
	for emotion: String in requested:
		var filename: String = Protagonist.PORTRAIT_VARIANTS.get(emotion, "")
		var path := Protagonist.asset_path(filename)
		var source := Image.load_from_file(path) if not filename.is_empty() and FileAccess.file_exists(path) else null
		var displayed := Protagonist.portrait(emotion)
		if source == null or source.is_empty() or displayed == null or source.get_data() != displayed.get_image().get_data():
			printerr("FIREFLY_PACKAGE_FAILED: portrait " + emotion)
			return false
	return true

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--visual-street" in args:
		GameSession.start_new_chapter(false)
		GameSession.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
			"visual_preview", "二日站与家庭餐厅")
		GameSession.city_calendar.restore({"day": 6, "minute": 842})
		GameSession.open_world_time_slot = "day"
		GameSession.appointments = {"bookings": {"aihara": {"day": 6, "minute": 840}}, "memories": {}}
		GameSession.pending_open_world_pos = Vector3(7.25, 0.075, -14.80)
		GameSession.open_district(7)
		return
	if "--warehouse-armor-check" in args:
		GameSession.open_armor_rehearsal()
		return
	if "--act-check" in args or "--act-benchmark" in args:
		GameSession.open_training()
		return
	if "--firefly-package-check" in args and not _check_packaged_portraits(args):
		get_tree().quit(1)
		return
	for arg in ["--smoke", "--benchmark", "--district-benchmark", "--character-preview", "--firefly-package-check"]:
		if arg in args:
			GameSession.change(GameSession.DISTRICT)
			return
	root = UI.create_layer(self)
	var backdrop := TextureRect.new()
	var sky_tex := ArtLib.get_scene_backdrop("market")
	if sky_tex != null:
		backdrop.texture = sky_tex
		backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.modulate = Color("adc6d0")
		backdrop.position = Vector2(540, 0)
		backdrop.size = Vector2(740, 720)
		root.add_child(backdrop)
	var background := TextureRect.new()
	background.texture = Protagonist.portrait()
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(background)
	background.position = Vector2(624, 3)
	background.size = Vector2(656, 732)
	var black := ColorRect.new()
	black.color = Color("0d1822f5")
	black.size = Vector2(633, 720)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(black)
	var accent_line := ColorRect.new()
	accent_line.color = Color("7ce8cc66")
	accent_line.position = Vector2(633, 0)
	accent_line.size = Vector2(2, 720)
	accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(accent_line)

	UI.label(root, "学园都市 · 科学侧外传", Rect2(69, 64, 463, 32), 16, UI.MINT)
	UI.label(root, "HUNTER", Rect2(64, 98, 566, 93), 76)
	UI.label(root, "大霸星祭筹备期 · 3D 开放学区", Rect2(69, 202, 536, 30), 18, UI.MUTED)

	var save_preview: Dictionary = GameSession.save_manager.load_from() if is_instance_valid(GameSession.save_manager) else {}
	var has_save := not save_preview.is_empty()
	var row1: Array = []
	var primary_focus_btn: Button
	if has_save:
		save_hint_label = UI.label(root, _format_save_hint(save_preview), Rect2(69, 244, 524, 26), 14, UI.MINT)
		continue_button = UI.button(root, "继续游戏", Rect2(70, 282, 256, 56), GameSession.continue_from_save, true)
		chapter_button = UI.button(root, "新游戏", Rect2(338, 282, 256, 56), GameSession.start_new_chapter)
		row1 = [continue_button, chapter_button]
		primary_focus_btn = continue_button
	else:
		save_hint_label = null
		continue_button = null
		chapter_button = UI.button(root, "开始游戏", Rect2(70, 282, 524, 56), GameSession.start_new_chapter, true)
		row1 = [chapter_button]
		primary_focus_btn = chapter_button

	save_menu_btn = UI.button(root, "读取存档", Rect2(70, 352, 524, 48), show_save_panel.bind(root))
	model_btn = UI.button(root, "角色图鉴", Rect2(70, 414, 256, 48), GameSession.open_model_viewer.bind(GameSession.SHELL))
	system_menu_btn = UI.button(root, "系统设置", Rect2(338, 414, 256, 48), show_system_settings.bind(root))
	var quit_btn := UI.button(root, "退出游戏", Rect2(70, 476, 524, 46), get_tree().quit)
	UI.label(root, Protagonist.display_name(), Rect2(1000, 645, 225, 33), 21)

	_wire_menu_focus([
		row1,
		[save_menu_btn],
		[model_btn, system_menu_btn],
		[quit_btn],
	])
	primary_focus_btn.grab_focus()
	GameSession.input.bindings_changed.connect(_refresh_controls_text)

func _format_save_hint(save_data: Dictionary) -> String:
	var dist_id := int(save_data.get("open_world_district", 0))
	var label := str(WorldRegistry.get_district(dist_id).get("short", "")) if dist_id > 0 else ""
	if label.is_empty():
		label = str(save_data.get("checkpoint_label", save_data.get("scene", "第七学区")))
	var flags: Variant = save_data.get("flags", {})
	var day_num := int(flags.get("day", 1)) if flags is Dictionary else 1
	return "存档：%s  ·  第 %d 日" % [label, day_num]

func _wire_menu_focus(rows: Array[Array]) -> void:
	for r in range(rows.size()):
		var row: Array = rows[r]
		var prev_row: Array = rows[(r - 1 + rows.size()) % rows.size()]
		var next_row: Array = rows[(r + 1) % rows.size()]
		for c in range(row.size()):
			var btn: Button = row[c]
			if row.size() > 1:
				btn.focus_neighbor_left = btn.get_path_to(row[(c - 1 + row.size()) % row.size()])
				btn.focus_neighbor_right = btn.get_path_to(row[(c + 1) % row.size()])
			else:
				btn.focus_neighbor_left = btn.get_path_to(btn)
				btn.focus_neighbor_right = btn.get_path_to(btn)
			var up_target: Button = prev_row[mini(c, prev_row.size() - 1)]
			var down_target: Button = next_row[mini(c, next_row.size() - 1)]
			btn.focus_neighbor_top = btn.get_path_to(up_target)
			btn.focus_neighbor_bottom = btn.get_path_to(down_target)

func show_system_settings(target_root: Control) -> void:
	if is_instance_valid(system_layer) or is_instance_valid(save_panel):
		return
	system_layer = UI.curtain(target_root)
	var card := UI.panel(system_layer, Rect2(400, 140, 480, 440))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "系统设置", Rect2(28, 20, 424, 42), 28)
	settings_button = UI.button(card, "画面设置", Rect2(28, 82, 424, 46), show_display_settings.bind(target_root), true)
	rebind_btn = UI.button(card, "按键设置", Rect2(28, 138, 424, 46), open_rebind.bind(target_root))
	controls_btn = UI.button(card, "操作说明", Rect2(28, 194, 424, 46), show_controls.bind(target_root))
	ai_menu_btn = UI.button(card, "AI 接口设置", Rect2(28, 250, 424, 46), show_ai_settings.bind(target_root))
	fullscreen_btn = UI.button(card, "切换全屏", Rect2(28, 306, 424, 46), GameSession.toggle_fullscreen)
	var back_btn := UI.button(card, "返回", Rect2(28, 366, 424, 46), close_system_settings)
	_wire_menu_focus([
		[settings_button],
		[rebind_btn],
		[controls_btn],
		[ai_menu_btn],
		[fullscreen_btn],
		[back_btn],
	])
	settings_button.grab_focus()

func close_system_settings() -> void:
	if is_instance_valid(system_layer):
		system_layer.queue_free()
		system_layer = null
		settings_button = null
		rebind_btn = null
		controls_btn = null
		ai_menu_btn = null
		fullscreen_btn = null
		if is_instance_valid(system_menu_btn):
			system_menu_btn.grab_focus()

func open_rebind(target_root: Control) -> void:
	if is_instance_valid(rebind_panel):
		return
	rebind_panel = RebindPanel.open_in(target_root, func() -> void:
		rebind_panel = null
		if is_instance_valid(controls_layer) and is_instance_valid(controls_back_btn):
			controls_back_btn.grab_focus()
		elif is_instance_valid(rebind_btn):
			rebind_btn.grab_focus()
		elif is_instance_valid(system_menu_btn):
			system_menu_btn.grab_focus()
	)

func show_controls(target_root: Control) -> void:
	if is_instance_valid(controls_layer) or is_instance_valid(settings_panel):
		return
	controls_layer = UI.curtain(target_root)
	var card := UI.panel(controls_layer, Rect2(190, 108, 900, 504))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "操作说明（当前键位）", Rect2(28, 22, 540, 44), 28)
	UI.label(card, "键鼠操作", Rect2(32, 76, 400, 28), 16, UI.MINT)
	UI.label(card, "手柄操作", Rect2(468, 76, 400, 28), 16, UI.MINT)
	controls_rows_parent = Control.new()
	controls_rows_parent.position = Vector2(0, 108)
	controls_rows_parent.size = Vector2(900, 316)
	controls_rows_parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(controls_rows_parent)
	_refresh_controls_text()

	var to_rebind := UI.button(card, "按键设置", Rect2(28, 434, 176, 46), func() -> void: open_rebind(target_root))
	controls_back_btn = UI.button(card, "返回", Rect2(696, 434, 176, 46), close_controls, true)
	to_rebind.focus_neighbor_left = to_rebind.get_path_to(controls_back_btn)
	to_rebind.focus_neighbor_right = to_rebind.get_path_to(controls_back_btn)
	controls_back_btn.focus_neighbor_left = controls_back_btn.get_path_to(to_rebind)
	controls_back_btn.focus_neighbor_right = controls_back_btn.get_path_to(to_rebind)
	controls_back_btn.grab_focus()

func _refresh_controls_text() -> void:
	if not is_instance_valid(controls_rows_parent):
		return
	for child in controls_rows_parent.get_children():
		child.queue_free()
	var ic: Node = GameSession.input
	var kb_lines := _roaming_controls(ic, "keyboard")
	var gp_lines := _roaming_controls(ic, "gamepad")
	for i in range(kb_lines.size()):
		UI.label(controls_rows_parent, kb_lines[i], Rect2(32, i * 48, 412, 34), 15, UI.MUTED)
		UI.label(controls_rows_parent, gp_lines[i], Rect2(468, i * 48, 406, 34), 15, UI.MUTED)

func _roaming_controls(input: Node, device: String) -> PackedStringArray:
	return PackedStringArray([
		"%s 移动　%s 奔跑" % [input.get_move_hint(device), input.get_action_hint("dash", device, true)],
		"%s 转镜头　%s 跳跃" % [input.get_camera_hint(device), input.get_action_hint("jump", device, true)],
		"%s 交互　%s 地图" % [input.get_action_hint("interact", device, true), input.get_action_hint("open_map", device, true)],
		"%s 暂停" % input.get_action_hint("pause", device, true),
		"回合制交锋 · 选择目标后下达指令",
	])

func close_controls() -> void:
	if is_instance_valid(controls_layer):
		controls_layer.queue_free()
		controls_layer = null
		controls_rows_parent = null
		controls_back_btn = null
		if is_instance_valid(controls_btn):
			controls_btn.grab_focus()
		elif is_instance_valid(system_menu_btn):
			system_menu_btn.grab_focus()

func show_display_settings(target_root: Control) -> void:
	if is_instance_valid(settings_panel) or is_instance_valid(controls_layer):
		return
	settings_panel = DisplaySettingsPanel.new()
	settings_panel.closed.connect(func() -> void:
		settings_panel = null
		if is_instance_valid(settings_button):
			settings_button.grab_focus()
		elif is_instance_valid(system_menu_btn):
			system_menu_btn.grab_focus()
	)
	target_root.add_child(settings_panel)

func close_display_settings() -> void:
	if is_instance_valid(settings_panel):
		settings_panel.close()

func show_save_panel(target_root: Control) -> void:
	if is_instance_valid(save_panel) or is_instance_valid(ai_panel) or is_instance_valid(settings_panel) or is_instance_valid(controls_layer):
		return
	save_panel = SaveLoadPanel.open_in(target_root, {"allow_save": false}, func() -> void:
		save_panel = null
		if is_instance_valid(save_menu_btn):
			save_menu_btn.grab_focus()
	)

func show_ai_settings(target_root: Control) -> void:
	if is_instance_valid(ai_panel) or is_instance_valid(save_panel) or is_instance_valid(settings_panel) or is_instance_valid(controls_layer):
		return
	ai_panel = AiSettingsPanel.open_in(target_root, func() -> void:
		ai_panel = null
		if is_instance_valid(ai_menu_btn):
			ai_menu_btn.grab_focus()
		elif is_instance_valid(system_menu_btn):
			system_menu_btn.grab_focus()
	)

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(rebind_panel):
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		if is_instance_valid(settings_panel):
			close_display_settings()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(controls_layer):
			close_controls()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(ai_panel):
			ai_panel.queue_free()
			ai_panel = null
			if is_instance_valid(ai_menu_btn):
				ai_menu_btn.grab_focus()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(save_panel):
			save_panel.queue_free()
			save_panel = null
			if is_instance_valid(save_menu_btn):
				save_menu_btn.grab_focus()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(system_layer):
			close_system_settings()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_fullscreen"):
		GameSession.toggle_fullscreen()
		get_viewport().set_input_as_handled()
