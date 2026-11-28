extends "res://world/housing/station_residence.gd"

const Housing := preload("res://world/housing_manager.gd")
const TEA_BREAK_MINUTES := 20
const FACULTY_INTERACTIONS := [
	[&"entry", ^"Entry", "返回老街", ""],
	[&"concierge", ^"Concierge", "邻居 · 河合", "门廊的邮件槽刚刷过漆。横街上那家店下午才烤第二炉，闻着香就知道开火了。"],
	[&"listing", ^"Listing", "查看房产资料", ""],
	[&"desk", ^"Desk", "窗边书桌", ""],
	[&"cook", ^"Cook", "泡茶休息", ""],
	[&"storage", ^"Storage", "衣物收纳柜", ""],
	[&"rest", ^"Rest", "窗边床铺", ""],
	[&"guest", ^"Guest", "客厅矮桌", "从这里望出去，能看见隔街楼顶的一排窗。"],
]

var purchase_button: Button

func _interaction_points() -> Array:
	return FACULTY_INTERACTIONS

func _residence_title() -> String:
	return "第八学区 · 教职员住宅"

func _residence_status() -> String:
	return "自家住宅　·　老街" if GameSession.housing.owns(property_id) else "开放看房　·　老街"

func _populate_landing() -> void:
	StreetPopulation.warm_cast()
	_add_resident("researcher", $ResidentSpots/Concierge, PI * -0.68)

func interact(id: StringName) -> void:
	match id:
		&"entry":
			GameSession.leave_home(int(Housing.property(property_id)["district"]))
		&"listing":
			_open_listing()
		&"storage", &"rest", &"cook":
			if not GameSession.housing.owns(property_id):
				_notice("看房期间可参观。交割后即可使用屋内设施。")
				return
			if id == &"cook":
				GameSession.advance_city_time(TEA_BREAK_MINUTES)
				_notice("泡好了茶，歇了 20 分钟。　" + GameSession.city_calendar.label())
			else:
				super(id)
		_:
			super(id)

func _listing_detail() -> String:
	return "一层住宅　·　独立厨房、卧室与窗边书桌"

func _open_listing() -> void:
	var panel := _open_modal(Rect2(345, 175, 590, 365))
	if panel == null:
		return
	var home := Housing.property(property_id)
	var price := int(home["price"])
	var available: int = GameSession.housing.bank
	var owned: bool = GameSession.housing.owns(property_id)
	UI.porcelain_label(panel, str(home["name"]), Rect2(27, 20, 535, 39), 24)
	UI.porcelain_label(panel, _listing_detail(), Rect2(28, 72, 530, 29), 16, UI.SOFT_INK)
	UI.porcelain_label(panel, "售价　¥%d" % price, Rect2(28, 124, 534, 32), 19)
	UI.porcelain_label(panel, "银行存款　¥%d" % available, Rect2(28, 164, 534, 32), 19)
	var detail := "已交割　·　当前产权归你所有。"
	if not owned:
		detail = "交割后余额　¥%d" % (available - price) if available >= price else "银行余额不足，仍可继续看房。"
	UI.porcelain_label(panel, detail, Rect2(28, 216, 534, 32), 17)
	var back := UI.glass_button(panel, "关闭" if owned else "继续看房", Rect2(28, 286, 230, 46), _close_storage)
	if not owned:
		purchase_button = UI.glass_button(panel, "确认购置", Rect2(320, 286, 242, 46), _complete_purchase, true)
		purchase_button.disabled = available < price or not GameSession.city_life_unlocked()
	back.grab_focus()

func _complete_purchase() -> void:
	if not is_instance_valid(storage_ui) or not GameSession.city_life_unlocked():
		return
	var result: Error = GameSession.purchase_home(property_id)
	_close_storage()
	if result == OK:
		_notice("产权已登记　·　现在可以在这里休息和收纳。")
	else:
		_notice("未完成交割。请查看产权与银行余额。")
