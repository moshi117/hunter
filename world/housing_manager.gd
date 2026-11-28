extends RefCounted

const Trade := preload("res://world/trade_manager.gd")
const CATALOG_PATH := "res://data/rpg/housing.json"

static var _catalog: Dictionary = {}

var bank: int = 0
var owned: Array[String] = []
var _storage: Dictionary = {}

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
		if data is Dictionary:
			_catalog = data
		else:
			push_error("Invalid housing catalog: " + CATALOG_PATH)
	return _catalog

static func property(id: String) -> Dictionary:
	for row: Dictionary in catalog().get("properties", []):
		if row["id"] == id:
			return row
	return {}

static func sanitize(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var initial_home := str(catalog()["initial_home"])
	var homes: Array[String] = [initial_home]
	var saved_homes: Variant = data.get("owned")
	if saved_homes is Array:
		for id in saved_homes:
			if id is String and id not in homes and not property(id).is_empty():
				homes.append(id)
	var saved_storage: Variant = data.get("storage")
	var storage := {}
	if saved_storage is Dictionary:
		for id in homes:
			var inventory: Dictionary = Trade.sanitize({"inventory": saved_storage.get(id)})["inventory"]
			if not inventory.is_empty():
				storage[id] = inventory
	var balance: int = Trade._number(data.get("bank", catalog()["start_bank"]), 0, Trade.MAX_CREDITS)
	return {"bank": balance, "owned": homes, "storage": storage}

func restore(raw: Variant) -> void:
	var clean := sanitize(raw)
	bank = clean["bank"]
	owned.assign(clean["owned"])
	_storage = clean["storage"]

func snapshot() -> Dictionary:
	return {"bank": bank, "owned": owned.duplicate(), "storage": _storage.duplicate(true)}

func owns(id: String) -> bool:
	return id in owned

func purchase(id: String) -> Error:
	var row := property(id)
	if row.is_empty():
		return ERR_DOES_NOT_EXIST
	if owns(id):
		return ERR_ALREADY_EXISTS
	var price: int = int(row["price"])
	if price <= 0 or price > bank:
		return ERR_UNAVAILABLE
	bank -= price
	owned.append(id)
	return OK

# 银行存款只通过主动转账流入零用钱包，旧商店与奖励数值沿用原系统。
func transfer_cash(wallet: Trade, amount: int, to_bank: bool) -> Error:
	if amount <= 0:
		return ERR_INVALID_PARAMETER
	var from_balance: int = wallet.credits if to_bank else bank
	var to_balance: int = bank if to_bank else wallet.credits
	if amount > from_balance or amount > Trade.MAX_CREDITS - to_balance:
		return ERR_UNAVAILABLE
	var delta: int = amount if to_bank else -amount
	bank += delta
	wallet.credits -= delta
	return OK

func stored_items(id: String) -> Dictionary:
	var items: Dictionary = _storage.get(id, {})
	return items.duplicate(true)

func transfer_item(wallet: Trade, id: String, item_id: String, amount: int, into_home: bool) -> Error:
	if not owns(id) or Trade.item(item_id).is_empty():
		return ERR_DOES_NOT_EXIST
	if amount <= 0:
		return ERR_INVALID_PARAMETER
	var stored: Dictionary = _storage.get(id, {})
	var source: Dictionary = wallet.inventory if into_home else stored
	var target: Dictionary = stored if into_home else wallet.inventory
	var row: Dictionary = source.get(item_id, {})
	var destination: Dictionary = target.get(item_id, {})
	var count: int = row.get("qty", 0)
	var target_count: int = destination.get("qty", 0)
	if amount > count or amount > Trade.MAX_STACK - target_count:
		return ERR_UNAVAILABLE
	var cost: int = row["cost"]
	var target_cost: int = destination.get("cost", 0)
	# 成本与数量一起移动，拆分的余数留在源方，避免反复存取改变卖出利润。
	var portion := cost if amount == count else floori(float(cost) * float(amount) / float(count))
	if portion > Trade.MAX_CREDITS - target_cost:
		return ERR_UNAVAILABLE
	if count == amount:
		source.erase(item_id)
	else:
		source[item_id] = {"qty": count - amount, "cost": cost - portion}
	target[item_id] = {"qty": target_count + amount, "cost": target_cost + portion}
	if stored.is_empty():
		_storage.erase(id)
	else:
		_storage[id] = stored
	return OK
