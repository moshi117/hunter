extends Panel

const UI := preload("res://interface.gd")
const Trade := preload("res://world/trade_manager.gd")
const Registry := preload("res://world/world_registry.gd")

const TAKEOUT_ITEMS := [
	"strawberry_parfait",
	"matcha_pancake",
	"caramel_latte",
	"milk_roll",
	"citrus_tart",
	"ginger_tea",
]

const DINE_IN_SETS := [
	{
		"id": "pudding_parfait",
		"name": "焦糖布丁芭菲",
		"price": 65,
		"daily_point": true,
		"summary": "温润焦糖布丁配香草冰淇淋；恢复全部体力，每日首次小憩额外 +1 探索点。",
		"action": "dine",
	},
	{
		"id": "pour_over_set",
		"name": "现磨手冲咖啡套餐",
		"price": 80,
		"daily_point": false,
		"summary": "单品手冲搭配黄油烤吐司；恢复全部体力，可在窗边从容切换正午 / 黄昏 / 夜晚。",
		"action": "time",
	},
	{
		"id": "pancake_platter",
		"name": "学园风味松饼拼盘",
		"price": 95,
		"daily_point": false,
		"summary": "现烤双层厚松饼配季节水果；恢复全部体力，并听店员分享一段第七学区日常近况。",
		"action": "story",
	},
]

var time_slot := "day"
var active_tab := 0
var close_cb: Callable
var dine_cb: Callable
var time_cb: Callable

var subtitle_label: Label
var credit_label: Label
var feedback: Label
var tabs: Array[Button] = []
var scroll: ScrollContainer
var rows: VBoxContainer

func setup(p_time_slot: String, p_close_cb: Callable, p_dine_cb: Callable = Callable(), p_time_cb: Callable = Callable()) -> void:
	time_slot = p_time_slot if not p_time_slot.is_empty() else "day"
	close_cb = p_close_cb
	dine_cb = p_dine_cb
	time_cb = p_time_cb

	UI.porcelain_label(self, "第七学区 · 家庭餐厅菜单", Rect2(28, 18, 560, 38), 25)
	subtitle_label = UI.porcelain_label(self, "", Rect2(30, 58, 660, 24), 13, UI.SOFT_INK)
	credit_label = UI.porcelain_label(self, "", Rect2(560, 58, 226, 24), 17)
	credit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.glass_button(self, "关闭  Esc", Rect2(800, 20, 112, 34), close_cb)

	var group := ButtonGroup.new()
	var tab_titles := ["外带甜点与茶饮", "店内享用与小憩"]
	for index in range(2):
		var tab := UI.glass_button(self, tab_titles[index], Rect2(28 + index * 176, 98, 166, 34), _select_tab.bind(index))
		tab.toggle_mode = true
		tab.button_group = group
		tab.set_pressed_no_signal(index == 0)
		tabs.append(tab)

	scroll = ScrollContainer.new()
	scroll.position = Vector2(28, 146)
	scroll.size = Vector2(884, 352)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)

	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)

	feedback = UI.porcelain_label(self, "", Rect2(28, 508, 884, 28), 14, UI.SOFT_INK)
	_refresh()
	tabs[0].grab_focus()

func set_time_slot(slot_id: String) -> void:
	time_slot = slot_id
	_refresh()

func _select_tab(index: int) -> void:
	active_tab = index
	tabs[index].set_pressed_no_signal(true)
	tabs[index].grab_focus()
	feedback.text = ""
	scroll.scroll_vertical = 0
	_refresh()

func _refresh(retain_focus: String = "") -> void:
	var offset := scroll.scroll_vertical
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()

	var perk := GameSession.bonds.district_trade_perk(7)
	var perk_label := str(perk.get("label", ""))
	var perk_text := ("声望加成：%s" % perk_label) if not perk_label.is_empty() else "可外带赠礼或店内小憩"
	subtitle_label.text = "%s   /   %s" % [Registry.get_time_label(time_slot), perk_text]
	credit_label.text = "学园币  ¥%d" % GameSession.trade.credits

	if active_tab == 0:
		_build_takeout_rows(retain_focus)
	else:
		_build_dine_in_rows(retain_focus)

	scroll.set_deferred("scroll_vertical", offset)

func _build_takeout_rows(retain_focus: String) -> void:
	var tag_names: Dictionary = Trade.catalog().get("tags", {})
	for item_id: String in TAKEOUT_ITEMS:
		var product := Trade.item(item_id)
		if product.is_empty():
			continue
		var price := GameSession.cafe_takeout_price(item_id)
		var base_price := int(product.get("price", price))
		var held := GameSession.trade.quantity(item_id)

		var badge_parts := PackedStringArray()
		for tag: String in product.get("tags", []):
			badge_parts.append(str(tag_names.get(tag, tag)))
		var badge_text := " · ".join(badge_parts)

		var row := Panel.new()
		row.custom_minimum_size.y = 84.0
		row.add_theme_stylebox_override("panel", UI.style(Color("fbfffbc7"), Color("ffffffaf"), 11, 1, 0.0))
		rows.add_child(row)

		UI.porcelain_label(row, str(product["name"]), Rect2(16, 7, 360, 26), 17)
		if not badge_text.is_empty():
			UI.pill(row, badge_text, Rect2(382, 9, 130, 22), Color("d8f3eaee"), UI.INK)
		var desc := UI.porcelain_label(row, str(product["description"]), Rect2(16, 36, 496, 40), 12, UI.SOFT_INK)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

		var price_text := "¥%d（原 ¥%d）  持有 %d" % [price, base_price, held] if price < base_price else "¥%d    持有 %d" % [price, held]
		UI.porcelain_label(row, price_text, Rect2(526, 12, 220, 24), 15, Color("2d8f6f") if price < base_price else UI.INK)
		UI.porcelain_label(row, "外带加入背包，可赠予契合角色", Rect2(526, 40, 220, 24), 12, UI.SOFT_INK)

		var buy_btn := UI.glass_button(row, "外带买入", Rect2(758, 23, 108, 36), _buy_takeout.bind(item_id), true)
		buy_btn.disabled = price <= 0 or price > GameSession.trade.credits
		if item_id == retain_focus and not buy_btn.disabled:
			buy_btn.grab_focus()

func _build_dine_in_rows(retain_focus: String) -> void:
	for dish: Dictionary in DINE_IN_SETS:
		var dish_id := str(dish["id"])
		var dish_name := str(dish["name"])
		var price := int(dish["price"])
		var grant_point := bool(dish.get("daily_point", false))
		var action := str(dish.get("action", "dine"))

		var row := Panel.new()
		row.custom_minimum_size.y = 94.0 if action == "time" else 84.0
		row.add_theme_stylebox_override("panel", UI.style(Color("fbfffbc7"), Color("ffffffaf"), 11, 1, 0.0))
		rows.add_child(row)

		UI.porcelain_label(row, "%s  ·  ¥%d" % [dish_name, price], Rect2(16, 8, 520, 26), 17)
		var summary := UI.porcelain_label(row, str(dish["summary"]), Rect2(16, 36, 720, 34), 12, UI.SOFT_INK)
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

		if action == "time":
			var slots := [["day", "正午"], ["evening", "黄昏"], ["night", "夜晚"]]
			for i in range(slots.size()):
				var slot_id := str(slots[i][0])
				var caption: String = str(slots[i][1])
				if GameSession.city_life_unlocked():
					caption += " +%d 分" % GameSession.city_calendar.slot_delay(slot_id)
				var slot_btn := UI.glass_button(row, caption, Rect2(16 + i * 112, 62, 104, 24),
					_switch_time.bind(slot_id), time_slot == slot_id)
				slot_btn.add_theme_font_size_override("font_size", 12)

		var order_btn := UI.glass_button(row, "点单享用", Rect2(758, 23, 108, 36), _order_dine_in.bind(dish_id, dish_name, price, grant_point), true)
		order_btn.disabled = price > GameSession.trade.credits
		if dish_id == retain_focus and not order_btn.disabled:
			order_btn.grab_focus()

func _buy_takeout(item_id: String) -> void:
	var result := GameSession.buy_cafe_takeout(item_id)
	feedback.text = str(result.get("message", ""))
	_refresh(item_id)

func _order_dine_in(dish_id: String, dish_name: String, price: int, grant_daily_point: bool) -> void:
	var result := GameSession.order_cafe_dine_in(dish_name, price, grant_daily_point)
	feedback.text = str(result.get("message", ""))
	if bool(result.get("ok", false)) and dine_cb.is_valid():
		dine_cb.call(dish_id, result)
	_refresh(dish_id)

func _switch_time(slot_id: String) -> void:
	time_slot = slot_id
	if time_cb.is_valid():
		time_cb.call(slot_id)
	feedback.text = "窗外时刻 · " + GameSession.city_calendar.label()
	_refresh()
