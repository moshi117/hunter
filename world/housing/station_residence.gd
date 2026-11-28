extends "res://world/housing/apartment07/apartment07.gd"

const Trade := preload("res://world/trade_manager.gd")
const Calendar := preload("res://world/city_calendar.gd")

var storage_ui: Control
var storage_list: ItemList
var stow_button: Button
var take_button: Button

func _physics_process(delta: float) -> void:
	if is_instance_valid(storage_ui):
		puppet.desire = Vector3.ZERO
		return
	super(delta)

func _process(delta: float) -> void:
	super(delta)
	if is_instance_valid(_hint):
		_hint.text = "自家公寓　·　%s" % ("二楼" if puppet.global_position.y > 2.8 else "大堂")
	if is_instance_valid(storage_ui):
		_prompt.text = ""

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(storage_ui):
		if event.is_action_pressed(&"pause"):
			_close_storage()
		get_viewport().set_input_as_handled()
		return
	super(event)

func interact(id: StringName) -> void:
	match id:
		&"entry":
			GameSession.exit_station_residence()
		&"desk":
			_notice("%s　·　零钱 ¥%d　·　存款 ¥%d" % [GameSession.city_calendar.label(), GameSession.trade.credits, GameSession.housing.bank])
		&"rest":
			if not GameSession.city_life_unlocked():
				_notice("完成首日交接后，可以在家休息到明早。")
				return
			var until_morning := posmod(420 - GameSession.city_calendar.minute, Calendar.MINUTES_PER_DAY)
			GameSession.advance_city_time(until_morning if until_morning > 0 else Calendar.MINUTES_PER_DAY)
			_notice("休息好了　·　" + GameSession.city_calendar.label())
		&"storage":
			_open_storage()
		_:
			super(id)

func _open_storage() -> void:
	if is_instance_valid(storage_ui):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	puppet.controls_enabled = false
	storage_ui = UI.create_layer(self)
	var panel := UI.glass(storage_ui, Rect2(330, 144, 620, 430))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.porcelain_label(panel, "二楼收纳柜", Rect2(22, 13, 400, 31), 24)
	UI.glass_button(panel, "关闭", Rect2(497, 15, 101, 34), _close_storage)
	UI.porcelain_label(panel, "选中一件物品，存入或取出 1 份。", Rect2(24, 55, 572, 26), 16)
	storage_list = ItemList.new()
	storage_list.position = Vector2(24, 94)
	storage_list.size = Vector2(572, 253)
	storage_list.add_theme_font_size_override("font_size", 17)
	panel.add_child(storage_list)
	storage_list.item_selected.connect(_update_storage_buttons)
	stow_button = UI.glass_button(panel, "存入 1 份", Rect2(24, 365, 220, 42), func() -> void: _transfer_item(true))
	take_button = UI.glass_button(panel, "取出 1 份", Rect2(256, 365, 220, 42), func() -> void: _transfer_item(false))
	_refresh_storage()
	storage_list.grab_focus()

func _refresh_storage(keep_id: String = "") -> void:
	storage_list.clear()
	var items := GameSession.housing.stored_items(GameSession.STATION_HOME)
	var ids := items.keys()
	for id in GameSession.trade.inventory.keys():
		if not id in ids:
			ids.append(id)
	ids.sort()
	var keep_index := -1
	for id: String in ids:
		var row := storage_list.add_item("%s　·　背包 %d　/　柜内 %d" % [Trade.item(id).get("name", id), _quantity(id, true), _quantity(id, false)])
		storage_list.set_item_metadata(row, id)
		if id == keep_id:
			keep_index = row
	if ids.is_empty():
		storage_list.add_item("背包和收纳柜都是空的。", null, false)
	elif keep_index >= 0:
		storage_list.select(keep_index)
	_update_storage_buttons(keep_index)

func _quantity(id: String, carrying: bool) -> int:
	var items := GameSession.trade.inventory if carrying else GameSession.housing.stored_items(GameSession.STATION_HOME)
	return int(items.get(id, {}).get("qty", 0))

func _update_storage_buttons(index: int) -> void:
	var id := str(storage_list.get_item_metadata(index)) if index >= 0 else ""
	stow_button.disabled = _quantity(id, true) == 0
	take_button.disabled = _quantity(id, false) == 0

func _transfer_item(into_home: bool) -> void:
	var selected := storage_list.get_selected_items()
	if selected.is_empty():
		return
	var id := str(storage_list.get_item_metadata(selected[0]))
	if GameSession.transfer_housing_item(GameSession.STATION_HOME, id, 1, into_home) == OK:
		_refresh_storage(id)

func _close_storage() -> void:
	storage_ui.get_parent().queue_free()
	storage_ui = null
	puppet.controls_enabled = true
