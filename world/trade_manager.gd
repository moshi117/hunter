extends RefCounted

const DATA := "res://data/rpg/trade.json"
const MAX_CREDITS := 999999999
const MAX_STACK := 9999
static var _catalog: Dictionary = {}

var credits := 0
var inventory: Dictionary = {}

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if data is Dictionary:
			_catalog = data
		else:
			push_error("Invalid trade data: " + DATA)
	return _catalog

static func shop(district: int) -> Dictionary:
	return catalog()["shops"].get(str(district), {})

static func item(item_id: String) -> Dictionary:
	return catalog()["items"].get(item_id, {})

static func _number(value: Variant, fallback: int, upper: int) -> int:
	if (value is int or value is float) and is_finite(float(value)):
		return int(clampf(float(value), 0.0, float(upper)))
	return fallback

static func sanitize(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var balance := _number(data.get("credits"), int(catalog()["initial_credits"]), MAX_CREDITS)
	var bag := {}
	var saved: Variant = data.get("inventory")
	if saved is Dictionary:
		for id in saved:
			var row: Variant = saved[id]
			if not row is Dictionary or item(str(id)).is_empty():
				continue
			var qty := _number(row.get("qty"), 0, MAX_STACK)
			if qty > 0:
				bag[id] = {"qty": qty, "cost": _number(row.get("cost"), 0, MAX_CREDITS)}
	return {"credits": balance, "inventory": bag}

func restore(raw: Variant) -> void:
	var clean := sanitize(raw)
	credits = clean["credits"]
	inventory = clean["inventory"]

func snapshot() -> Dictionary:
	return {"credits": credits, "inventory": inventory.duplicate(true)}

static func has_matching_tag(tags: Array, accepted: Array) -> bool:
	for tag in tags:
		if tag in accepted:
			return true
	return false

static func quote(district: int, item_id: String, time_id: String, weather_id: String, buy_mult: float = 1.0, sell_mult: float = 1.0) -> Dictionary:
	var market := shop(district)
	var product := item(item_id)
	if market.is_empty() or product.is_empty():
		return {}
	var demand := 1.0
	for tag in product["tags"]:
		demand = maxf(demand, float(market.get("demand", {}).get(tag, 1.0)))
	var price := float(product["price"])
	var bid := float(catalog()["bid_ratio"]) * price * demand
	var buy_factor := buy_mult
	var sell_factor := sell_mult
	for rule: Dictionary in catalog()["modifiers"]:
		if rule["districts"].any(func(code: Variant) -> bool: return int(code) == district) and time_id == rule.get("time", time_id) and weather_id == rule.get("weather", weather_id) and has_matching_tag(product["tags"], rule["tags"]):
			buy_factor *= float(rule.get("buy", 1.0))
			sell_factor *= float(rule.get("sell", 1.0))
	var stocked: bool = item_id in market["stock"]
	var ask := maxi(2, roundi(price * buy_factor))
	var offer := maxi(1, roundi(bid * sell_factor))
	var neutral_bid := maxi(1, roundi(bid))
	if stocked:
		offer = mini(ask - 1, offer)
		neutral_bid = mini(roundi(price) - 1, neutral_bid)
	return {"buy": ask if stocked else 0, "sell": offer, "buy_change": ask - roundi(price), "sell_change": offer - neutral_bid}

func quantity(item_id: String) -> int:
	return int(inventory.get(item_id, {}).get("qty", 0))

func unit_cost(item_id: String) -> int:
	var row: Dictionary = inventory.get(item_id, {})
	return floori(float(row["cost"]) / float(row["qty"])) if not row.is_empty() else 0

func buy(district: int, item_id: String, time_id: String, weather_id: String, buy_mult: float = 1.0) -> Dictionary:
	var offer := quote(district, item_id, time_id, weather_id, buy_mult, 1.0)
	var price := int(offer.get("buy", 0))
	return purchase(item_id, price)

func purchase(item_id: String, price: int) -> Dictionary:
	if price <= 0 or item(item_id).is_empty():
		return {"ok": false, "message": "本站暂无此货"}
	if price > credits:
		return {"ok": false, "message": "学园币不足"}
	var qty := quantity(item_id)
	var row: Dictionary = inventory.get(item_id, {})
	var cost := int(row.get("cost", 0))
	if qty >= MAX_STACK or cost + price > MAX_CREDITS:
		return {"ok": false, "message": "背包已达该商品的容量上限"}
	credits -= price
	inventory[item_id] = {"qty": qty + 1, "cost": cost + price}
	return {"ok": true, "price": price, "message": "已买入 %s · ¥%d" % [item(item_id)["name"], price]}

func gift_item(item_id: String) -> bool:
	var qty := quantity(item_id)
	if item(item_id).is_empty() or qty >= MAX_STACK:
		return false
	var row: Dictionary = inventory.get(item_id, {})
	inventory[item_id] = {"qty": qty + 1, "cost": int(row.get("cost", 0))}
	return true

func sell(district: int, item_id: String, time_id: String, weather_id: String, sell_mult: float = 1.0) -> Dictionary:
	var offer := quote(district, item_id, time_id, weather_id, 1.0, sell_mult)
	if offer.is_empty() or quantity(item_id) == 0:
		return {"ok": false, "message": "背包中没有这件商品"}
	var price: int = offer["sell"]
	if credits + price > MAX_CREDITS:
		return {"ok": false, "message": "学园币已达容量上限"}
	var profit := price - unit_cost(item_id)
	remove_one(item_id)
	credits += price
	return {"ok": true, "price": price, "profit": profit, "message": "已售出 %s · ¥%d · 净收益 %s" % [item(item_id)["name"], price, signed_credits(profit)]}

func remove_one(item_id: String) -> bool:
	if not inventory.has(item_id):
		return false
	var row: Dictionary = inventory[item_id]
	if row["qty"] == 1:
		inventory.erase(item_id)
	else:
		row["cost"] -= unit_cost(item_id)
		row["qty"] -= 1
	return true

static func signed_credits(amount: int) -> String:
	return "%s¥%d" % ["−" if amount < 0 else "+", absi(amount)]
