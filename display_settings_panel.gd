extends Control

const UI = preload("res://interface.gd")
const VSYNC_LABELS := [
	[0, "关闭"],
	[1, "开启"],
	[2, "自适应"],
]
const FPS_LABELS := [
	[0, "不限"],
	[60, "60"],
	[120, "120"],
	[144, "144"],
	[240, "240"],
]
const SCALE_LABELS := [
	[0.75, "75%"],
	[0.85, "85%"],
	[1.0, "100%"],
	[1.25, "125%"],
]
const SCREEN_LABELS := [
	[false, "窗口"],
	[true, "全屏"],
]
const RESOLUTION_LABELS := [
	[Vector2i(1280, 720), "1280×720"],
	[Vector2i(1920, 1080), "1920×1080"],
	[Vector2i(2560, 1440), "2560×1440"],
]
const DIALOGUE_LABELS := [[true, "3D 实景对话"], [false, "2D 动画背景"]]
const QUALITY_LABELS := [[0, "标准"], [1, "高"], [2, "极致"]]

signal closed

var vsync_buttons: Dictionary = {}
var fps_buttons: Dictionary = {}
var scale_buttons: Dictionary = {}
var screen_buttons: Dictionary = {}
var resolution_buttons: Dictionary = {}
var dialogue_buttons: Dictionary = {}
var quality_buttons: Dictionary = {}
var status_label: Label
var reset_button: Button
var back_button: Button
var settings_ref: Node
var focus_rows: Array[Array] = []
var display_page: Control
var audio_page: Control
var title_label: Label
var page_button: Button
var sliders: Dictionary = {}
var level_labels: Dictionary = {}
var audio_save: Timer
var audio_save_pending := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if theme == null:
		var body := SystemFont.new()
		body.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
		var fallback := Theme.new()
		fallback.default_font = body
		theme = fallback

	var shade := ColorRect.new()
	shade.color = Color("08131cc9")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := UI.panel(self, Rect2(290, 54, 700, 612))
	title_label = UI.label(card, "画面设置", Rect2(32, 20, 300, 44), 28)
	UI.label(card, "修改后立即生效并保存到本地配置", Rect2(34, 64, 480, 24), 14, UI.MUTED)
	page_button = UI.button(card, "音量设置", Rect2(518, 25, 150, 42), _toggle_page)

	settings_ref = _resolve_settings()
	if is_instance_valid(settings_ref) and not settings_ref.settings_changed.is_connected(_refresh):
		settings_ref.settings_changed.connect(_refresh)

	display_page = Control.new()
	card.add_child(display_page)
	display_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display_page.mouse_filter = MOUSE_FILTER_IGNORE
	focus_rows.clear()
	focus_rows.append([page_button])
	focus_rows.append(_build_row(display_page, "垂直同步", 106, VSYNC_LABELS, vsync_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_vsync_mode(int(val))
	))
	focus_rows.append(_build_row(display_page, "帧率上限", 161, FPS_LABELS, fps_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_fps_limit(int(val))
	))
	focus_rows.append(_build_row(display_page, "3D 渲染缩放", 216, SCALE_LABELS, scale_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_render_scale(float(val))
	))
	focus_rows.append(_build_row(display_page, "显示模式", 271, SCREEN_LABELS, screen_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_fullscreen(bool(val))
	))
	focus_rows.append(_build_row(display_page, "窗口分辨率", 326, RESOLUTION_LABELS, resolution_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref) and val is Vector2i:
			settings_ref.set_resolution(val)
	))
	focus_rows.append(_build_row(display_page, "对话演出", 381, DIALOGUE_LABELS, dialogue_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_live_dialogue(bool(val))
	))

	focus_rows.append(_build_row(display_page, "画质档位", 436, QUALITY_LABELS, quality_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_quality_tier(int(val))
	))
	status_label = UI.label(display_page, "", Rect2(32, 486, 636, 40), 13, UI.MINT)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_audio_page(card)
	reset_button = UI.button(card, "恢复默认", Rect2(32, 544, 150, 42), func() -> void:
		if is_instance_valid(settings_ref):
			settings_ref.reset_defaults()
			audio_save.stop()
			audio_save_pending = false
	)
	back_button = UI.button(card, "返回", Rect2(518, 544, 150, 42), close, true)
	focus_rows.append([reset_button, back_button])
	_wire_focus(focus_rows)
	_refresh()
	back_button.grab_focus()

func _exit_tree() -> void:
	if audio_save_pending:
		_save_audio()
	if is_instance_valid(settings_ref) and settings_ref.settings_changed.is_connected(_refresh):
		settings_ref.settings_changed.disconnect(_refresh)

func _build_audio_page(card: Control) -> void:
	audio_save = Timer.new()
	audio_save.one_shot = true
	audio_save.ignore_time_scale = true
	audio_save.process_mode = Node.PROCESS_MODE_ALWAYS
	audio_save.timeout.connect(_save_audio)
	add_child(audio_save)
	audio_page = Control.new()
	card.add_child(audio_page)
	audio_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	audio_page.mouse_filter = MOUSE_FILTER_IGNORE
	audio_page.hide()
	var y := 128.0
	for entry in [["Master", "总音量"], ["Music", "背景音乐"], ["SFX", "音效与界面"]]:
		var channel: String = entry[0]
		UI.label(audio_page, entry[1], Rect2(32, y, 146, 42), 18)
		var slider := HSlider.new()
		slider.position = Vector2(190, y)
		slider.size = Vector2(392, 42)
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.accessibility_name = entry[1]
		slider.value_changed.connect(_on_audio_level.bind(channel))
		audio_page.add_child(slider)
		sliders[channel] = slider
		level_labels[channel] = UI.label(audio_page, "", Rect2(600, y, 68, 42), 17, UI.MINT)
		y += 88.0

func _toggle_page() -> void:
	var show_audio := not audio_page.visible
	audio_page.visible = show_audio
	display_page.visible = not show_audio
	title_label.text = "音量设置" if show_audio else "画面设置"
	page_button.text = "画面设置" if show_audio else "音量设置"
	if show_audio:
		var rows: Array[Array] = [[page_button], [sliders["Master"]], [sliders["Music"]], [sliders["SFX"]], [reset_button, back_button]]
		_wire_focus(rows)
	else:
		_wire_focus(focus_rows)
	page_button.grab_focus()

func _on_audio_level(value: float, channel: String) -> void:
	if is_instance_valid(settings_ref):
		settings_ref.set_audio_level(channel, value * 0.01)
		audio_save_pending = true
		audio_save.start(0.20)

func _save_audio() -> void:
	audio_save_pending = false
	if is_instance_valid(settings_ref):
		settings_ref.save_settings()

func _resolve_settings() -> Node:
	if typeof(GameSession) != TYPE_NIL and is_instance_valid(GameSession):
		return GameSession.display_settings
	return null

func _build_row(card: Control, title: String, y: float, items: Array, target_map: Dictionary, on_pick: Callable) -> Array:
	UI.label(card, title, Rect2(32, y, 146, 42), 18, UI.TEXT)
	var x := 190.0
	var gap := 10.0
	var available := 478.0 - gap * float(items.size() - 1)
	var width := floorf(available / float(items.size()))
	var row_buttons: Array = []
	for entry in items:
		var value: Variant = entry[0]
		var caption: String = str(entry[1])
		var btn := UI.button(card, caption, Rect2(x, y, width, 42), on_pick.bind(value))
		btn.add_theme_font_size_override("font_size", 15)
		target_map[value] = btn
		row_buttons.append(btn)
		x += width + gap
	return row_buttons

func _wire_focus(rows: Array[Array]) -> void:
	for r in range(rows.size()):
		var row: Array = rows[r]
		var prev_row: Array = rows[(r - 1 + rows.size()) % rows.size()]
		var next_row: Array = rows[(r + 1) % rows.size()]
		for c in range(row.size()):
			var btn: Control = row[c]
			if btn is HSlider:
				btn.focus_neighbor_left = NodePath()
				btn.focus_neighbor_right = NodePath()
			elif row.size() > 1:
				btn.focus_neighbor_left = btn.get_path_to(row[(c - 1 + row.size()) % row.size()])
				btn.focus_neighbor_right = btn.get_path_to(row[(c + 1) % row.size()])
			else:
				btn.focus_neighbor_left = btn.get_path_to(btn)
				btn.focus_neighbor_right = btn.get_path_to(btn)
			var up_target: Control = prev_row[mini(c, prev_row.size() - 1)]
			var down_target: Control = next_row[mini(c, next_row.size() - 1)]
			btn.focus_neighbor_top = btn.get_path_to(up_target)
			btn.focus_neighbor_bottom = btn.get_path_to(down_target)

func _apply_button_active(btn: Button, active: bool) -> void:
	btn.add_theme_stylebox_override("normal", UI.style(Color("2f665e") if active else Color("20303d"), Color("8ed9b9") if active else UI.BORDER))
	btn.add_theme_color_override("font_color", UI.TEXT if active else UI.MUTED)

func _refresh() -> void:
	if not is_instance_valid(settings_ref):
		return
	for key in vsync_buttons:
		_apply_button_active(vsync_buttons[key], int(key) == settings_ref.vsync_mode)
	for key in fps_buttons:
		_apply_button_active(fps_buttons[key], int(key) == settings_ref.fps_limit)
	for key in scale_buttons:
		_apply_button_active(scale_buttons[key], absf(float(key) - settings_ref.render_scale) < 0.01)
	for key in screen_buttons:
		_apply_button_active(screen_buttons[key], bool(key) == settings_ref.fullscreen)
	for key in resolution_buttons:
		_apply_button_active(resolution_buttons[key], key == settings_ref.resolution)
	for key in dialogue_buttons:
		_apply_button_active(dialogue_buttons[key], bool(key) == settings_ref.live_dialogue)
	for key in quality_buttons:
		_apply_button_active(quality_buttons[key], int(key) == settings_ref.quality_tier)
	for channel in sliders:
		var percent := roundi(settings_ref.audio_levels[channel] * 100.0)
		sliders[channel].set_value_no_signal(percent)
		level_labels[channel].text = "%d%%" % percent
	var vsync_text := "关闭" if settings_ref.vsync_mode == 0 else ("开启" if settings_ref.vsync_mode == 1 else "自适应")
	var fps_text := "不限" if settings_ref.fps_limit == 0 else "%d FPS" % settings_ref.fps_limit
	var scale_text := "%d%%" % roundi(settings_ref.render_scale * 100.0)
	var screen_text := "全屏" if settings_ref.fullscreen else "窗口"
	var res_text := "%d×%d" % [settings_ref.resolution.x, settings_ref.resolution.y]
	status_label.text = "当前：垂直同步 %s  ·  帧率 %s  ·  3D 缩放 %s  ·  %s  ·  分辨率 %s" % [vsync_text, fps_text, scale_text, screen_text, res_text]

func close() -> void:
	closed.emit()
	queue_free()
