extends RefCounted

enum Phase { PLAYER, ENEMY, WON, LOST }

var phase := Phase.PLAYER
var round_number := 1
var hp: int
var max_hp: int
var energy: int
var barrier := 0
var armored := false
var guarded := false
var enemies: Array[Dictionary] = []
var _next_enemy := 0
var _rules: Dictionary
var _commands: Dictionary

func setup(config: Dictionary) -> void:
	_rules = config["rules"]
	_commands = config["commands"]
	var player: Dictionary = config["player"]
	max_hp = int(player["hp"])
	hp = max_hp
	energy = int(player["energy"])
	barrier = 0
	armored = false
	guarded = false
	phase = Phase.PLAYER
	round_number = 1
	_next_enemy = 0
	enemies.clear()
	for definition: Dictionary in config["enemies"]:
		var enemy := definition.duplicate(true)
		enemy["max_hp"] = int(enemy["hp"])
		enemy["max_shield"] = int(enemy["shield"])
		enemy["broken"] = false
		enemy["move_index"] = 0
		enemies.append(enemy)

func energy_limit() -> int:
	return int(_rules["energy_max"])

func is_alive(index: int) -> bool:
	return index >= 0 and index < enemies.size() and int(enemies[index]["hp"]) > 0

func forecast(index: int) -> Dictionary:
	var enemy := enemies[index]
	var moves: Array = enemy["moves"]
	return moves[int(enemy["move_index"])] if is_alive(index) else {}

func command(id: String) -> Dictionary:
	return _commands.get(id, {})

func can_use(id: String, target: int) -> bool:
	var action := command(id)
	if phase != Phase.PLAYER or action.is_empty():
		return false
	if energy + int(action["energy"]) < 0:
		return false
	match id:
		"strike", "break":
			return not armored and is_alive(target)
		"guard":
			return true
		"transform":
			return not armored
		"overload", "ram":
			return armored and is_alive(target)
	return false

func commit(id: String, target: int) -> Dictionary:
	if not can_use(id, target):
		return {}
	var action := command(id)
	if not armored:
		energy = clampi(energy + int(action["energy"]), 0, energy_limit())
	var report := {"command": id, "name": action["label"], "target": target, "hits": []}
	match id:
		"transform":
			armored = true
			barrier = int(_rules["armor_barrier"])
			return report
		"guard":
			guarded = true
			if armored:
				barrier = mini(int(_rules["armor_barrier"]), barrier + int(_rules["armor_guard_recharge"]))
		"strike", "break", "overload", "ram":
			report["hits"].append(_hit_enemy(target, int(action["hp"]), int(action["shield"])))
			if id == "overload":
				for other in enemies.size():
					if other != target and is_alive(other):
						report["hits"].append(_hit_enemy(other, int(action["splash_hp"]), int(action["splash_shield"])))
	if _alive_count() == 0:
		phase = Phase.WON
	else:
		_next_enemy = 0
		phase = Phase.ENEMY
	return report

func step_enemy() -> Dictionary:
	if phase != Phase.ENEMY:
		return {}
	while _next_enemy < enemies.size():
		var index := _next_enemy
		_next_enemy += 1
		if not is_alive(index):
			continue
		var enemy := enemies[index]
		var move := forecast(index)
		enemy["move_index"] = (int(enemy["move_index"]) + 1) % enemy["moves"].size()
		if enemy["broken"]:
			enemy["broken"] = false
			return {"index": index, "name": move["name"], "stagger": true, "damage": 0, "absorbed": 0}
		var damage := int(move["damage"])
		if guarded:
			damage = roundi(damage * (1.0 - float(_rules["guard_reduction"])))
		if armored:
			damage = roundi(damage * (1.0 - float(_rules["armor_reduction"])))
		var absorbed := mini(barrier, damage)
		barrier -= absorbed
		var hp_loss := mini(hp, damage - absorbed)
		hp -= hp_loss
		if hp <= 0:
			phase = Phase.LOST
		return {"index": index, "name": move["name"], "stagger": false, "damage": hp_loss, "absorbed": absorbed}
	guarded = false
	round_number += 1
	phase = Phase.PLAYER
	return {}

func _hit_enemy(index: int, damage: int, shield_power: int) -> Dictionary:
	var enemy := enemies[index]
	var shield_before := int(enemy["shield"])
	var shield_loss := mini(shield_before, shield_power)
	enemy["shield"] = shield_before - shield_loss
	var broke := shield_before > 0 and int(enemy["shield"]) == 0
	# 护盾优先承受伤害，打破它的指令可以同时削减生命。
	var hp_loss := 0
	if shield_before == 0 or broke:
		hp_loss = mini(int(enemy["hp"]), damage)
		enemy["hp"] = int(enemy["hp"]) - hp_loss
	if broke:
		enemy["broken"] = true
	return {"index": index, "damage": hp_loss, "shield": shield_loss, "broke": broke}

func _alive_count() -> int:
	var count := 0
	for index in enemies.size():
		if is_alive(index):
			count += 1
	return count
