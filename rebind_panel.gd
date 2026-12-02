extends Control

const UI = preload("res://interface.gd")
const LEGACY_COMBAT_ACTIONS := ["attack_light", "attack_heavy", "lock_on", "cycle_lock", "style_unarmed", "style_staff"]

signal closed()

var listening := false
var listen_action := ""
var listen_device := ""
var listen_slot := 0
var listen_button: Button
var listen_arm_frame := -1

var card: Panel
var subtitle_label: Label
var status_label: Label
var reset_button: Button
var close_button: Button
var slot_buttons: Array[Dictionary] = []

static func open_in(parent: Control, on_closed: Callable = Callable()) -> Control:
	var panel_script := load("res://rebind_panel.gd")
	var panel: Control = panel_script.new()
	parent.add_child(panel)
	if on_closed.is_valid():
		panel.closed.connect(on_closed)
	return panel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	GameSession.input.device_changed.connect(_on_device_changed)
	GameSession.input.bindings_changed.connect(refresh_rows)
	refresh_rows()

func _build_ui() -> void:
	UI.curtain(self)
	card = UI.panel(self, Rect2(170, 56, 940, 608))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.label(card, "按键设置", Rect2(28, 18, 320, 40), 28)
	subtitle_label = UI.label(card, "", Rect2(320, 24, 590, 28), 14, UI.MINT)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	UI.label(card, "动作", Rect2(32, 68, 220, 28), 14, UI.MUTED)
	UI.label(card, "键鼠主绑定", Rect2(266, 68, 190, 28), 14, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(card, "键鼠辅绑定", Rect2(470, 68, 190, 28), 14, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.label(card, "手柄绑定", Rect2(674, 68, 190, 28), 14, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24, 98)
	scroll.size = Vector2(892, 412)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	var actions: Array[String] = GameSession.input.get_action_order()
	var rows: Array[Array] = []
	for action_id in actions:
		if action_id in LEGACY_COMBAT_ACTIONS:
			continue
		var row := Control.new()
		row.custom_minimum_size = Vector2(868, 38)
		list.add_child(row)
		UI.panel(row, Rect2(0, 0, 868, 38), Color("162634e6"), Color("334857"))
		UI.label(row, GameSession.input.get_action_label(action_id), Rect2(14, 4, 220, 30), 15, UI.TEXT)

		var kb0 := _make_slot_button(row, Rect2(242, 4, 190, 30), action_id, "keyboard", 0)
		var kb1 := _make_slot_button(row, Rect2(446, 4, 190, 30), action_id, "keyboard", 1)
		var gp0 := _make_slot_button(row, Rect2(650, 4, 190, 30), action_id, "gamepad", 0)
		rows.append([kb0, kb1, gp0])

	status_label = UI.label(card, "点击任意槽位开始改键；监听时按 Esc 取消，同设备冲突会自动交换。", Rect2(28, 520, 884, 26), 14, UI.AMBER)
	reset_button = UI.button(card, "恢复默认", Rect2(28, 550, 176, 42), _on_reset_pressed)
	close_button = UI.button(card, "返回", Rect2(736, 550, 176, 42), close, true)

	_wire_focus(rows)
	if not rows.is_empty():
		rows[0][0].grab_focus()
	else:
		close_button.grab_focus()
	_update_subtitle()

func _make_slot_button(parent: Control, rect: Rect2, action_id: String, device: String, slot: int) -> Button:
	var btn := UI.button(parent, "", rect, _begin_listen.bind(action_id, device, slot))
	btn.add_theme_font_size_override("font_size", 14)
	slot_buttons.append({
		"button": btn,
		"action": action_id,
		"device": device,
		"slot": slot,
	})
	return btn

func _wire_focus(rows: Array[Array]) -> void:
	var count := rows.size()
	for r in range(count):
		for c in range(3):
			var btn: Button = rows[r][c]
			var prev_c := (c + 2) % 3
			var next_c := (c + 1) % 3
			btn.focus_neighbor_left = btn.get_path_to(rows[r][prev_c])
			btn.focus_neighbor_right = btn.get_path_to(rows[r][next_c])
			if r > 0:
				btn.focus_neighbor_top = btn.get_path_to(rows[r - 1][c])
			else:
				btn.focus_neighbor_top = btn.get_path_to(reset_button if c < 2 else close_button)
			if r < count - 1:
				btn.focus_neighbor_bottom = btn.get_path_to(rows[r + 1][c])
			else:
				btn.focus_neighbor_bottom = btn.get_path_to(reset_button if c < 2 else close_button)
	reset_button.focus_neighbor_left = reset_button.get_path_to(close_button)
	reset_button.focus_neighbor_right = reset_button.get_path_to(close_button)
	close_button.focus_neighbor_left = close_button.get_path_to(reset_button)
	close_button.focus_neighbor_right = close_button.get_path_to(reset_button)
	if count > 0:
		reset_button.focus_neighbor_top = reset_button.get_path_to(rows[count - 1][0])
		reset_button.focus_neighbor_bottom = reset_button.get_path_to(rows[0][0])
		close_button.focus_neighbor_top = close_button.get_path_to(rows[count - 1][2])
		close_button.focus_neighbor_bottom = close_button.get_path_to(rows[0][2])

func _on_device_changed(_mode: String) -> void:
	_update_subtitle()

func _update_subtitle() -> void:
	if not is_instance_valid(subtitle_label):
		return
	var dev_text := "手柄" if GameSession.input.is_gamepad() else "键鼠"
	subtitle_label.text = "当前设备：%s · 点击槽位改键 · Esc 取消" % dev_text

func _style_slot(btn: Button, is_listening: bool) -> void:
	if is_listening:
		btn.add_theme_stylebox_override("normal", UI.style(Color("453a24"), UI.AMBER, 8, 2))
		btn.add_theme_stylebox_override("focus", UI.style(Color("453a24"), UI.AMBER, 8, 2))
	else:
		btn.add_theme_stylebox_override("normal", UI.style(Color("20303d"), UI.BORDER, 8, 1))
		btn.add_theme_stylebox_override("focus", UI.style(Color("263b4b"), UI.MINT, 8, 2))

func refresh_rows() -> void:
	for entry in slot_buttons:
		var btn: Button = entry["button"]
		var is_target := listening and btn == listen_button
		_style_slot(btn, is_target)
		if is_target:
			btn.text = "等待按键..."
		else:
			btn.text = GameSession.input.get_slot_text(entry["action"], entry["device"], entry["slot"])

func _find_slot_button(action_id: String, device: String, slot: int) -> Button:
	for entry in slot_buttons:
		if entry["action"] == action_id and entry["device"] == device and entry["slot"] == slot:
			return entry["button"]
	return null

func _begin_listen(action_id: String, device: String, slot: int) -> void:
	listening = true
	listen_action = action_id
	listen_device = device
	listen_slot = slot
	listen_button = _find_slot_button(action_id, device, slot)
	listen_arm_frame = Engine.get_process_frames()
	var dev_label := "键盘或鼠标" if device == "keyboard" else "手柄按键或摇杆"
	status_label.text = "正在监听「%s」(%s)... 按 Esc 取消" % [GameSession.input.get_action_label(action_id), dev_label]
	refresh_rows()

func cancel_listen() -> void:
	if not listening:
		return
	listening = false
	status_label.text = "已取消改键。"
	refresh_rows()
	if is_instance_valid(listen_button):
		listen_button.grab_focus()

func _on_reset_pressed() -> void:
	listening = false
	GameSession.input.reset_to_defaults(true)
	status_label.text = "已恢复默认键位并保存。"
	refresh_rows()

func close() -> void:
	listening = false
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if not listening:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			close()
		return

	get_viewport().set_input_as_handled()
	if Engine.get_process_frames() == listen_arm_frame:
		return
	if event is InputEventMouseMotion:
		return
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return
		if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
			cancel_listen()
			return
	elif event is InputEventMouseButton or event is InputEventJoypadButton:
		if not event.pressed:
			return
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) < GameSession.input.REBIND_AXIS_THRESHOLD:
			return
	else:
		return

	var result: Dictionary = GameSession.input.rebind_slot(listen_action, listen_device, listen_slot, event, true)
	if not result.get("ok", false):
		var need := "键盘或鼠标" if listen_device == "keyboard" else "手柄按键或摇杆"
		status_label.text = "当前槽位仅支持%s输入，请重试（Esc 取消）。" % need
		return

	var act_label: String = GameSession.input.get_action_label(listen_action)
	var key_label: String = str(result.get("label", ""))
	var swapped: String = str(result.get("swapped_with", ""))
	var replaced: String = str(result.get("replaced_from", ""))
	listening = false
	refresh_rows()
	if not swapped.is_empty():
		status_label.text = "已将「%s」设为 %s（与「%s」冲突已自动交换并保存）" % [act_label, key_label, swapped]
	elif not replaced.is_empty():
		status_label.text = "已将「%s」设为 %s（已替换原「%s」绑定并保存）" % [act_label, key_label, replaced]
	else:
		status_label.text = "已将「%s」设为 %s 并保存" % [act_label, key_label]
	if is_instance_valid(listen_button):
		listen_button.grab_focus()
