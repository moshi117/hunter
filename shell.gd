extends Node

const UI = preload("res://interface.gd")
const DisplaySettingsPanel = preload("res://display_settings_panel.gd")
var controls_layer: Control
var settings_panel: Control
var settings_button: Button

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--act-check" in args or "--act-benchmark" in args:
		GameSession.open_training()
		return
	for arg in ["--smoke", "--benchmark", "--district-benchmark", "--character-preview"]:
		if arg in args:
			GameSession.change(GameSession.DISTRICT)
			return
	var root := UI.create_layer(self)
	var background := TextureRect.new()
	background.texture = load("res://art/kuse-portrait.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.modulate = Color("b7c9cb")
	root.add_child(background)
	background.position = Vector2(626, 0)
	background.size = Vector2(654, 720)
	var black := ColorRect.new()
	black.color = Color("111e2a")
	black.size = Vector2(633, 720)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(black)
	UI.label(root, "学园都市 · 科学侧外传", Rect2(69, 64, 463, 32), 16, UI.MINT)
	UI.label(root, "HUNTER", Rect2(64, 98, 566, 93), 76)
	UI.label(root, "大霸星祭筹备期", Rect2(69, 202, 536, 30), 18, UI.MUTED)
	var training := UI.button(root, "动作训练", Rect2(70, 284, 398, 58), GameSession.open_training, true)
	UI.button(root, "进入序章", Rect2(70, 353, 398, 53), GameSession.change.bind(GameSession.CHAPTER))
	UI.button(root, "街区漫游", Rect2(70, 417, 194, 50), GameSession.change.bind(GameSession.DISTRICT))
	UI.button(root, "角色查看", Rect2(274, 417, 194, 50), GameSession.change.bind(GameSession.MODEL))
	UI.button(root, "操作说明", Rect2(70, 493, 125, 42), show_controls.bind(root))
	UI.button(root, "切换全屏", Rect2(206, 493, 125, 42), GameSession.toggle_fullscreen)
	UI.button(root, "退出游戏", Rect2(343, 493, 125, 42), get_tree().quit)
	settings_button = UI.button(root, "画面设置", Rect2(70, 548, 398, 44), show_display_settings.bind(root))
	UI.label(root, "久世律", Rect2(1000, 645, 225, 33), 21)
	training.grab_focus()

func show_controls(root: Control) -> void:
	if is_instance_valid(controls_layer) or is_instance_valid(settings_panel):
		return
	controls_layer = UI.curtain(root)
	var card := UI.panel(controls_layer, Rect2(342, 156, 596, 404))
	UI.label(card, "动作训练操作", Rect2(28, 24, 541, 48), 28)
	var commands := [
		"WASD 移动　右键转镜头　Q 锁定　Tab 换锁",
		"左键 / F 轻击　G 重击　轻击接 G 切换收招",
		"空中 F 追击　空中 G 下砸　空格 跳跃",
		"Shift 闪避 / 空中爆发　1 徒手　2 训练棍"
	]
	for i in range(commands.size()):
		UI.label(card, commands[i], Rect2(29, 91 + i * 43, 533, 31), 17, UI.MUTED)
	UI.button(card, "返回", Rect2(29, 323, 152, 50), close_controls, true).grab_focus()

func close_controls() -> void:
	if is_instance_valid(controls_layer):
		controls_layer.queue_free()
		controls_layer = null

func show_display_settings(root: Control) -> void:
	if is_instance_valid(settings_panel) or is_instance_valid(controls_layer):
		return
	settings_panel = DisplaySettingsPanel.new()
	settings_panel.closed.connect(func() -> void:
		settings_panel = null
		if is_instance_valid(settings_button):
			settings_button.grab_focus()
	)
	root.add_child(settings_panel)

func close_display_settings() -> void:
	if is_instance_valid(settings_panel):
		settings_panel.close()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if is_instance_valid(settings_panel):
				close_display_settings()
			else:
				close_controls()
		elif event.keycode == KEY_F11:
			GameSession.toggle_fullscreen()
