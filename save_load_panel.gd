extends Control

const UI := preload("res://interface.gd")
const Registry := preload("res://world/world_registry.gd")

signal closed

var context: Dictionary = {}
var status_label: Label
var rows_box: VBoxContainer
var confirm_delete_slot := -1

static func open_in(parent: Control, open_ctx: Dictionary, on_close: Callable) -> Control:
	var modal: Control = (load("res://save_load_panel.gd") as GDScript).new()
	modal.context = open_ctx.duplicate(true)
	if on_close.is_valid():
		modal.closed.connect(on_close)
	parent.add_child(modal)
	return modal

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
	shade.color = Color("0c1822aa")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := UI.glass(self, Rect2(148, 66, 984, 588), true, 18)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.porcelain_label(card, "存档与读档", Rect2(28, 18, 380, 38), 27)
	var allow_save := bool(context.get("allow_save", false))
	var subtitle := "包含当前位置、学区时段、天色、学园币、背包与全部人物好感记录" if allow_save else "选择一个档案即可继续冒险（自动存档与 6 个独立手动档）"
	UI.porcelain_label(card, subtitle, Rect2(28, 56, 760, 22), 13, UI.SOFT_INK)
	UI.glass_button(card, "返回  Esc", Rect2(842, 22, 114, 36), close)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(28, 92)
	scroll.size = Vector2(928, 434)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	rows_box = VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 10)
	scroll.add_child(rows_box)

	status_label = UI.porcelain_label(card, "", Rect2(28, 540, 928, 28), 14, UI.INK)
	_rebuild_rows()
	UI.pop_in(card)

func _rebuild_rows() -> void:
	for child in rows_box.get_children():
		child.queue_free()
	var allow_save := bool(context.get("allow_save", false))
	var slots: Array[Dictionary] = GameSession.save_manager.list_slots()
	for info in slots:
		var slot_id := int(info["slot"])
		var empty := bool(info["empty"])
		var row := UI.glass(rows_box, Rect2(0, 0, 908, 62), true, 12)
		row.custom_minimum_size = Vector2(908, 62)
		row.mouse_filter = Control.MOUSE_FILTER_PASS

		UI.porcelain_label(row, str(info["title"]), Rect2(16, 8, 110, 24), 16)
		if empty:
			UI.porcelain_label(row, "空档案槽位", Rect2(138, 18, 420, 26), 14, UI.SOFT_INK)
		else:
			var dist_name: String = str(Registry.get_district(int(info["district"])).get("short", "第七学区"))
			var mode_str := ("%s · %s" % [dist_name, Registry.get_time_label(str(info["time_slot"]))]) if bool(info["open_world_mode"]) else str(info["label"])
			var progression: String = str(info.get("city_time", ""))
			if progression.is_empty():
				progression = "第 %d 日" % int(info["day"])
			var meta := "%s   |   %s   |   ¥%d" % [mode_str, progression, int(info["credits"])]
			UI.porcelain_label(row, meta, Rect2(138, 8, 470, 24), 15)
			UI.porcelain_label(row, "保存时间：" + str(info["saved_at"]), Rect2(138, 34, 470, 20), 12, UI.SOFT_INK)

		var x := 616.0
		if allow_save and slot_id > 0:
			var save_btn := UI.glass_button(row, "保存" if empty else "覆盖保存", Rect2(x, 14, 92, 34), _on_save_slot.bind(slot_id), true)
			save_btn.add_theme_font_size_override("font_size", 13)
		x += 100.0
		var load_btn := UI.glass_button(row, "读取", Rect2(x, 14, 82, 34), _on_load_slot.bind(slot_id), not allow_save and not empty)
		load_btn.disabled = empty
		load_btn.add_theme_font_size_override("font_size", 13)
		x += 90.0
		var del_text := "确认删除" if confirm_delete_slot == slot_id else "删除"
		var del_btn := UI.glass_button(row, del_text, Rect2(x, 14, 88, 34), _on_delete_slot.bind(slot_id))
		del_btn.disabled = empty
		del_btn.add_theme_font_size_override("font_size", 13)

func _on_save_slot(slot_id: int) -> void:
	confirm_delete_slot = -1
	var err: Error = GameSession.save_to_slot(
		slot_id,
		bool(context.get("open_world_mode", false)),
		int(context.get("district_id", context.get("open_world_district", -1))),
		context.get("player_pos", context.get("open_world_pos", Vector3.INF)),
		str(context.get("label", ""))
	)
	if err == OK:
		status_label.text = "已保存到档案 %d" % slot_id
	else:
		status_label.text = "保存失败（错误码 %d）" % err
	_rebuild_rows()

func _on_load_slot(slot_id: int) -> void:
	confirm_delete_slot = -1
	if not GameSession.load_from_slot(slot_id):
		status_label.text = "档案无法读取"
		return
	close()

func _on_delete_slot(slot_id: int) -> void:
	if confirm_delete_slot != slot_id:
		confirm_delete_slot = slot_id
		status_label.text = "再次点击“确认删除”以删除该槽位"
		_rebuild_rows()
		return
	confirm_delete_slot = -1
	GameSession.delete_slot(slot_id)
	status_label.text = "已清空档案槽位"
	_rebuild_rows()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()

func close() -> void:
	hide()
	queue_free()
	closed.emit()
