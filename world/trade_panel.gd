extends Panel

const UI := preload("res://interface.gd")
const Trade := preload("res://world/trade_manager.gd")
const Registry := preload("res://world/world_registry.gd")

var district_id: int
var time_id: String
var weather_id: String
var buying := true
var credit_label: Label
var feedback: Label
var tabs: Array[Button] = []
var scroll: ScrollContainer
var rows: VBoxContainer

func setup(district: int, time: String, weather: String, close: Callable) -> void:
	district_id = district
	time_id = time
	weather_id = weather
	var market := Trade.shop(district)
	UI.porcelain_label(self, market["name"], Rect2(30, 20, 640, 40), 26)
	UI.porcelain_label(self, "%s   /   %s   /   %s" % [market["area"], Registry.get_time_label(time), Registry.weather_name(weather)], Rect2(32, 63, 750, 24), 13, UI.SOFT_INK)
	credit_label = UI.porcelain_label(self, "", Rect2(750, 66, 238, 24), 17)
	credit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.glass_button(self, "关闭  Esc", Rect2(875, 22, 113, 34), close)
	var group := ButtonGroup.new()
	for index in range(2):
		var tab := UI.glass_button(self, "本站商品" if index == 0 else "背包与转售", Rect2(30 + index * 142, 102, 134, 34), _select_tab.bind(index == 0))
		tab.toggle_mode = true
		tab.button_group = group
		tab.set_pressed_no_signal(index == 0)
		tabs.append(tab)
	var perk := GameSession.bonds.district_trade_perk(district_id)
	var perk_label := str(perk.get("label", ""))
	var buy_mult := float(perk.get("buy_mult", 1.0))
	var sell_mult := float(perk.get("sell_mult", 1.0))
	var hint_text := ("声望加成：%s" % perk_label) if not perk_label.is_empty() else "按当前时段与天气报价 · 每次交易一件"
	UI.porcelain_label(self, hint_text, Rect2(448, 106, 530, 24), 13, Color("2d8f6f") if not perk_label.is_empty() else UI.SOFT_INK).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scroll = ScrollContainer.new()
	scroll.position = Vector2(30, 150)
	scroll.size = Vector2(958, 374)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 7)
	scroll.add_child(rows)
	feedback = UI.porcelain_label(self, "", Rect2(31, 539, 957, 26), 14, UI.SOFT_INK)
	_refresh()
	tabs[0].grab_focus()

func _select_tab(is_buying: bool) -> void:
	buying = is_buying
	var tab := tabs[0 if buying else 1]
	tab.set_pressed_no_signal(true)
	tab.grab_focus()
	feedback.text = ""
	scroll.scroll_vertical = 0
	_refresh()

func _refresh(retain_focus: String = "") -> void:
	var offset := scroll.scroll_vertical
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()
	credit_label.text = "学园币  ¥%d" % GameSession.trade.credits
	var ids: Array = Trade.shop(district_id)["stock"] if buying else GameSession.trade.inventory.keys()
	if ids.is_empty():
		var empty := Label.new()
		empty.text = "背包还是空的。买入商品后可在这里比较收购报价。"
		empty.add_theme_color_override("font_color", UI.SOFT_INK)
		rows.add_child(empty)
		tabs[1].grab_focus()
	var perk := GameSession.bonds.district_trade_perk(district_id)
	var buy_mult := float(perk.get("buy_mult", 1.0))
	var sell_mult := float(perk.get("sell_mult", 1.0))
	for id: String in ids:
		var product := Trade.item(id)
		var quote := Trade.quote(district_id, id, time_id, weather_id, buy_mult, sell_mult)
		var price: int = quote["buy" if buying else "sell"]
		var change: int = quote["buy_change" if buying else "sell_change"]
		var row := Panel.new()
		row.custom_minimum_size.y = 80.0
		row.add_theme_stylebox_override("panel", UI.style(Color("fbfffbc7"), Color("ffffffaf"), 11, 1, 0.0))
		rows.add_child(row)
		UI.porcelain_label(row, product["name"], Rect2(15, 7, 425, 26), 17)
		UI.porcelain_label(row, product["description"], Rect2(15, 35, 420, 34), 12, UI.SOFT_INK)
		var timing := _best_route(id, price) if buying else "均摊成本 ¥%d   /   预计净收益 %s" % [GameSession.trade.unit_cost(id), Trade.signed_credits(price - GameSession.trade.unit_cost(id))]
		var trend := "涨 %d" % change if change > 0 else ("跌 %d" % -change if change < 0 else "平稳")
		var held := GameSession.trade.quantity(id)
		UI.porcelain_label(row, "¥%d    %s    持有 %d" % [price, trend, held], Rect2(452, 8, 310, 25), 16, Color("854c29") if change > 0 else UI.INK)
		UI.porcelain_label(row, timing, Rect2(452, 37, 360, 31), 12, UI.SOFT_INK)
		var action := UI.glass_button(row, "买入" if buying else "售出", Rect2(826, 22, 103, 35), _exchange.bind(id), true)
		action.disabled = buying and price > GameSession.trade.credits
		if id == retain_focus and not action.disabled:
			action.grab_focus()
	scroll.set_deferred("scroll_vertical", offset)

func _best_route(item_id: String, cost: int) -> String:
	var best_profit := -Trade.MAX_CREDITS
	var best_name := ""
	for district in Registry.get_playable_districts():
		var id := int(district["id"])
		if id == district_id or Trade.shop(id).is_empty():
			continue
		var slot: String = GameSession.open_world_time_slot
		if slot.is_empty():
			slot = district["default_time"]
		var weather: String = GameSession.district_weather.get(str(id), "clear")
		var perk := GameSession.bonds.district_trade_perk(id)
		var profit := int(Trade.quote(id, item_id, slot, weather, float(perk.get("buy_mult", 1.0)), float(perk.get("sell_mult", 1.0)))["sell"]) - cost
		if profit > best_profit:
			best_profit = profit
			best_name = district["short"]
	return "%s预估 %s" % [best_name, Trade.signed_credits(best_profit)] if not best_name.is_empty() else "到站后可核对收购价"

func _exchange(id: String) -> void:
	var result := GameSession.exchange_goods(district_id, id, time_id, weather_id, buying)
	feedback.text = result["message"]
	_refresh(id)
