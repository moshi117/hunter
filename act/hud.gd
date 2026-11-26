extends Node

const UI = preload("res://interface.gd")
const DisplaySettingsPanel = preload("res://display_settings_panel.gd")
const StyleBook = preload("moves.gd")
signal restart
signal leave
signal resume
var ui: Control
var title: Label
var objective: Label
var health: ProgressBar
var numbers: Label
var style_label: Label
var combo_label: Label
var flash_label: Label
var follow_label: Label
var target_name: Label
var target_health: ProgressBar
var modal: Control
var modal_primary_button: Button
var settings_panel: Control
var shown_style := -1
var shown_count := -1
var shown_hp := -1
var shown_target_id := 0

func _ready() -> void:
	ui = UI.create_layer(self)
	UI.panel(ui, Rect2(24, 24, 468, 91), Color("142431e8"))
	title = UI.label(ui, "", Rect2(42, 36, 420, 30), 17, UI.MINT)
	objective = UI.label(ui, "", Rect2(42, 73, 428, 29), 18)
	UI.panel(ui, Rect2(926, 25, 328, 91), Color("142431e8"))
	target_name = UI.label(ui, "", Rect2(944, 38, 282, 24), 15, UI.MUTED)
	target_health = make_bar(Rect2(944, 77, 292, 11), UI.AMBER)
	target_health.hide()
	UI.panel(ui, Rect2(24, 575, 330, 96), Color("142431e8"))
	UI.label(ui, "久世律", Rect2(44, 587, 113, 26), 18)
	numbers = UI.label(ui, "", Rect2(230, 586, 109, 27), 14, UI.MUTED)
	health = make_bar(Rect2(43, 624, 292, 16), UI.MINT)
	UI.panel(ui, Rect2(933, 574, 323, 97), Color("142431e8"))
	style_label = UI.label(ui, "", Rect2(953, 587, 273, 30), 19, UI.MINT)
	combo_label = UI.label(ui, "", Rect2(953, 627, 280, 24), 14, UI.MUTED)
	flash_label = UI.label(ui, "", Rect2(426, 588, 428, 40), 21, UI.AMBER)
	flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	follow_label = UI.label(ui, "", Rect2(426, 629, 428, 27), 16, UI.MINT)
	follow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.panel(ui, Rect2(24, 680, 1232, 31), Color("142431e8"))
	UI.label(ui, "WASD 移动　右键 镜头　左键 / F 轻击　G 重击　Q 锁定　Tab 换锁　Shift 闪避 / 空中爆发　空格 跳跃　1 / 2 流派　Esc 暂停", Rect2(43, 681, 1168, 27), 13, UI.MUTED)
	target_name.text = "Q  锁定镜头内的目标"

func make_bar(area: Rect2, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = area.position
	bar.size = area.size
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UI.style(Color("2e3e4a"), Color("2e3e4a"), 4))
	bar.add_theme_stylebox_override("fill", UI.style(color, color, 4))
	ui.add_child(bar)
	return bar

func update_fighter(player: CharacterBody3D, target: CharacterBody3D, count: int) -> void:
	if shown_hp != player.health:
		shown_hp = player.health
		health.max_value = player.MAX_HEALTH
		health.value = shown_hp
		numbers.text = "%d / %d" % [shown_hp, player.MAX_HEALTH]
	if shown_style != player.style or shown_count != count:
		shown_style = player.style
		shown_count = count
		style_label.text = "流派   " + StyleBook.STYLES[shown_style]
		combo_label.text = ("命中 %d 连" % count) if count > 0 else ("短距离快连击" if shown_style == 0 else "大范围打断")
	var action: String = player.follow_up_hint()
	if follow_label.text != action:
		follow_label.text = action
	var target_id := target.get_instance_id() if is_instance_valid(target) else 0
	if target_id != shown_target_id:
		shown_target_id = target_id
		target_health.visible = target_id != 0
		target_name.text = ("锁定  /  " + ("重型护卫" if target.behavior == target.GUARD else "机动护卫")) if target_id != 0 else "Q  锁定镜头内的目标"
	if target_id != 0:
		target_health.max_value = target.maximum
		target_health.value = target.health

func show_modal(heading: String, body: String, can_resume: bool, passed: bool = false) -> void:
	if is_instance_valid(modal):
		return
	modal = UI.curtain(ui)
	var card := UI.panel(modal, Rect2(387, 177, 506, 366) if can_resume else Rect2(387, 203, 506, 311))
	UI.label(card, heading, Rect2(29, 25, 432, 55), 32)
	UI.label(card, body, Rect2(29, 93, 438, 36), 17, UI.MUTED)
	var main := UI.button(card, "继续战斗" if can_resume else ("继续" if passed else "重试"), Rect2(29, 167, 446, 53), resume.emit if can_resume else (leave.emit if passed else restart.emit), true)
	modal_primary_button = main
	if can_resume:
		UI.button(card, "重试", Rect2(29, 234, 214, 43), restart.emit)
		UI.button(card, "离开", Rect2(259, 234, 216, 43), leave.emit)
		UI.button(card, "画面设置", Rect2(29, 291, 446, 43), open_display_settings)
	elif passed:
		UI.button(card, "再打一场", Rect2(29, 234, 446, 43), restart.emit)
	else:
		UI.button(card, "离开", Rect2(29, 234, 446, 43), leave.emit)
	main.grab_focus()

func open_display_settings() -> void:
	if is_instance_valid(settings_panel) or not is_instance_valid(ui):
		return
	settings_panel = DisplaySettingsPanel.new()
	settings_panel.closed.connect(func() -> void:
		settings_panel = null
		if is_instance_valid(modal_primary_button):
			modal_primary_button.grab_focus()
	)
	ui.add_child(settings_panel)

func close_settings() -> void:
	if is_instance_valid(settings_panel):
		settings_panel.close()

func hide_modal() -> void:
	close_settings()
	modal_primary_button = null
	if is_instance_valid(modal):
		modal.queue_free()
		modal = null
