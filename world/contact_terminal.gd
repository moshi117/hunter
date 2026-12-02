extends Control

const UI := preload("res://interface.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Calendar := preload("res://world/city_calendar.gd")
const Threads := preload("res://world/terminal_threads.gd")
const LIST_WIDTH := 320

signal closed

var scroll: ScrollContainer
var list: VBoxContainer
var detail: Control
var status: Label
var counter: Label
var selected_id := ""
var tab := "inbox"
var _message_buttons: Dictionary = {}
var _inbox: Button
var _operations: Button

func setup(parent: Node, inherited_theme: Theme) -> void:
	parent.add_child(self)
	theme = inherited_theme
	z_index = 15
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color("11212c9c")
	add_child(dim)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := UI.glass(self, Rect2(124, 80, 1032, 560), true, 20)
	card.add_theme_stylebox_override("panel", UI.style(Color("eff7f5"), Color("b6d2cd"), 20, 1, 0.22))
	UI.porcelain_label(card, "个人终端", Rect2(28, 17, 316, 42), 27)
	_inbox = UI.glass_button(card, "联络收件箱", Rect2(374, 22, 136, 34), _set_tab.bind("inbox"))
	_operations = UI.glass_button(card, "后台人情调度", Rect2(520, 22, 158, 34), _set_tab.bind("operations"))
	_inbox.toggle_mode = true
	_operations.toggle_mode = true
	UI.glass_button(card, "关闭  Esc", Rect2(873, 22, 132, 34), close)
	counter = UI.porcelain_label(card, "", Rect2(30, 72, LIST_WIDTH, 27), 14, UI.SOFT_INK)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(28, 111)
	scroll.size = Vector2(LIST_WIDTH, 403)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	var pane := UI.glass(card, Rect2(374, 72, 632, 442), true, 14)
	pane.add_theme_stylebox_override("panel", UI.style(Color("fcfefd"), Color("c4d8d5"), 14, 1, 0.0))
	detail = Control.new()
	detail.mouse_filter = MOUSE_FILTER_IGNORE
	pane.add_child(detail)
	status = UI.porcelain_label(card, "", Rect2(28, 521, 976, 30), 14, UI.SOFT_INK)
	_refresh_list()
	if not GameSession.terminal_threads.messages.is_empty():
		selected_id = GameSession.terminal_threads.messages.back()["id"]
	_refresh_detail()
	_inbox.grab_focus()

func _set_tab(next: String) -> void:
	tab = next
	status.text = ""
	_refresh_detail()

func _refresh_list() -> void:
	var threads: Threads = GameSession.terminal_threads
	counter.text = "收件箱　%d 封未读" % threads.unread_count()
	for id in _message_buttons.keys():
		if threads.message(id).is_empty():
			var old: Button = _message_buttons[id]
			list.remove_child(old)
			old.queue_free()
			_message_buttons.erase(id)
	for index in range(threads.messages.size() - 1, -1, -1):
		var entry: Dictionary = threads.messages[index]
		var id: String = entry["id"]
		var button: Button = _message_buttons.get(id)
		if not is_instance_valid(button):
			button = UI.glass_button(list, "", Rect2(0, 0, LIST_WIDTH - 8, 57), _select_message.bind(id))
			button.custom_minimum_size.y = 57
			button.add_theme_font_size_override("font_size", 13)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			list.move_child(button, threads.messages.size() - 1 - index)
			_message_buttons[id] = button
		var title := "　%s　%s  ·  %s" % ["　" if entry["read"] else "●", _name(entry), Calendar.date_label(entry["day"])]
		var line: String = entry["line"]
		var preview := line.substr(0, 18) + ("…" if line.length() > 18 else "")
		button.text = title + ("　回执" if entry["receipt"] else "") + "\n　　" + preview
		button.add_theme_color_override("font_color", UI.INK if entry["read"] else Color("a13f4b"))

func _select_message(id: String) -> void:
	selected_id = id
	tab = "inbox"
	status.text = ""
	GameSession.tavern.mark_read(id)
	_refresh_list()
	_refresh_detail()

func _name(entry: Dictionary) -> String:
	return str(Bonds.person(entry["character"])["name"])

func _refresh_detail() -> void:
	_inbox.set_pressed_no_signal(tab == "inbox")
	_operations.set_pressed_no_signal(tab == "operations")
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	if tab == "operations":
		_show_operations()
	else:
		_show_message()

func _show_message() -> void:
	var entry: Dictionary = GameSession.terminal_threads.message(selected_id)
	if entry.is_empty():
		UI.porcelain_label(detail, "收件箱暂无短讯", Rect2(24, 16, 576, 40), 22)
		return
	UI.porcelain_label(detail, _name(entry), Rect2(24, 15, 576, 40), 23)
	UI.porcelain_label(detail, "%s  ·  %s" % [Calendar.date_label(entry["day"]), "回执" if entry["receipt"] else "私密联络"], Rect2(24, 60, 576, 27), 14, UI.SOFT_INK)
	_wrapped(entry["line"], Rect2(24, 99, 584, 101), 20)
	var choices: Array = Threads.catalog()["replies"]
	if entry["receipt"] or entry["choice"] >= 0:
		if entry["choice"] >= 0:
			_wrapped("已回复  ·  「%s」" % choices[entry["choice"]]["label"], Rect2(24, 230, 584, 72), 16)
		return
	for i in choices.size():
		UI.glass_button(detail, choices[i]["label"], Rect2(24, 215 + 57 * i, 584, 44), _reply.bind(i), i == 0)

func _show_operations() -> void:
	UI.porcelain_label(detail, "高权限信道", Rect2(24, 14, 584, 37), 20)
	var specs: Dictionary = Threads.catalog()["operations"]
	var i := 0
	for id: String in specs:
		var spec: Dictionary = specs[id]
		var y := 59 + i * 123
		UI.porcelain_label(detail, spec["label"], Rect2(24, y, 400, 30), 18)
		_wrapped(spec["detail"], Rect2(24, y + 36, 420, 66), 15)
		var used: bool = GameSession.terminal_threads.operation_used(id, GameSession.city_calendar.day_offset)
		var caption := ("今日已执行" if spec.get("daily", false) else "已执行") if used else "执行"
		var action := UI.glass_button(detail, caption, Rect2(474, y + 10, 134, 36), _operate.bind(id), not used)
		action.disabled = used or not GameSession.city_life_unlocked()
		i += 1

func _wrapped(line: String, rect: Rect2, font_size: int) -> void:
	var label := UI.porcelain_label(detail, line, rect, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

func _reply(index: int) -> void:
	var result: Dictionary = GameSession.tavern.reply_to(selected_id, index)
	status.text = result.get("reply", result.get("message", ""))
	_refresh_list()
	_refresh_detail()
	_inbox.grab_focus()

func _operate(id: String) -> void:
	var result: Dictionary = GameSession.tavern.run_operation(id)
	status.text = result.get("reply", result.get("message", ""))
	_refresh_list()
	_refresh_detail()
	_operations.grab_focus()

func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"open_terminal"):
		close()
	return true

func close() -> void:
	hide()
	queue_free()
	closed.emit()
