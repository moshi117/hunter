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

signal closed

var vsync_buttons: Dictionary = {}
var fps_buttons: Dictionary = {}
var scale_buttons: Dictionary = {}
var screen_buttons: Dictionary = {}
var status_label: Label
var back_button: Button
var settings_ref: Node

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

	var card := UI.panel(self, Rect2(290, 120, 700, 480))
	UI.label(card, "画面设置", Rect2(32, 24, 300, 44), 28)
	UI.label(card, "修改后立即生效并保存到本地配置", Rect2(34, 70, 480, 24), 14, UI.MUTED)

	settings_ref = _resolve_settings()
	if is_instance_valid(settings_ref) and not settings_ref.settings_changed.is_connected(_refresh):
		settings_ref.settings_changed.connect(_refresh)

	_build_row(card, "垂直同步", 118, VSYNC_LABELS, vsync_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_vsync_mode(int(val))
	)
	_build_row(card, "帧率上限", 190, FPS_LABELS, fps_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_fps_limit(int(val))
	)
	_build_row(card, "3D 渲染缩放", 262, SCALE_LABELS, scale_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_render_scale(float(val))
	)
	_build_row(card, "显示模式", 334, SCREEN_LABELS, screen_buttons, func(val: Variant) -> void:
		if is_instance_valid(settings_ref):
			settings_ref.set_fullscreen(bool(val))
	)

	status_label = UI.label(card, "", Rect2(32, 392, 636, 24), 13, UI.MINT)
	UI.button(card, "恢复默认", Rect2(32, 420, 150, 42), func() -> void:
		if is_instance_valid(settings_ref):
			settings_ref.reset_defaults()
	)
	back_button = UI.button(card, "返回", Rect2(518, 420, 150, 42), close, true)
	_refresh()
	back_button.grab_focus()

func _exit_tree() -> void:
	if is_instance_valid(settings_ref) and settings_ref.settings_changed.is_connected(_refresh):
		settings_ref.settings_changed.disconnect(_refresh)

func _resolve_settings() -> Node:
	if typeof(GameSession) != TYPE_NIL and is_instance_valid(GameSession):
		return GameSession.display_settings
	return null

func _build_row(card: Control, title: String, y: float, items: Array, target_map: Dictionary, on_pick: Callable) -> void:
	UI.label(card, title, Rect2(32, y, 146, 44), 18, UI.TEXT)
	var x := 190.0
	var gap := 10.0
	var available := 478.0 - gap * float(items.size() - 1)
	var width := floorf(available / float(items.size()))
	for entry in items:
		var value: Variant = entry[0]
		var caption: String = str(entry[1])
		var btn := UI.button(card, caption, Rect2(x, y, width, 44), on_pick.bind(value))
		btn.add_theme_font_size_override("font_size", 15)
		target_map[value] = btn
		x += width + gap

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
	var vsync_text := "关闭" if settings_ref.vsync_mode == 0 else ("开启" if settings_ref.vsync_mode == 1 else "自适应")
	var fps_text := "不限" if settings_ref.fps_limit == 0 else "%d FPS" % settings_ref.fps_limit
	var scale_text := "%d%%" % roundi(settings_ref.render_scale * 100.0)
	var screen_text := "全屏" if settings_ref.fullscreen else "窗口"
	status_label.text = "当前：垂直同步 %s  ·  帧率 %s  ·  3D 缩放 %s  ·  %s" % [vsync_text, fps_text, scale_text, screen_text]

func close() -> void:
	closed.emit()
	queue_free()
