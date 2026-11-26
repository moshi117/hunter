class_name AttackTokenManager
extends RefCounted

var max_concurrent_tokens := 1
var reacquire_cooldown := 0.55

var _holders: Array = []
var _cooldowns: Dictionary = {}
var _reserved: Object = null

func _init(max_tokens: int = 1, safe_interval: float = 0.55) -> void:
	max_concurrent_tokens = maxi(1, max_tokens)
	reacquire_cooldown = maxf(0.0, safe_interval)

func _prune_holders() -> void:
	for i in range(_holders.size() - 1, -1, -1):
		var enemy: Variant = _holders[i]
		if not is_instance_valid(enemy) or not bool(enemy.get("active")) or not bool(enemy.get("engaged")) or bool(enemy.get("posture_broken")):
			_holders.remove_at(i)

func tick(delta: float) -> void:
	_prune_holders()
	var expired: Array = []
	for key in _cooldowns:
		var rem: float = float(_cooldowns[key]) - delta
		if rem <= 0.0:
			expired.append(key)
		else:
			_cooldowns[key] = rem
	for key in expired:
		_cooldowns.erase(key)
	_reserved = null

func has_token(enemy: Object) -> bool:
	_prune_holders()
	return enemy != null and is_instance_valid(enemy) and enemy in _holders

func active_token_count() -> int:
	_prune_holders()
	return _holders.size()

func get_holders() -> Array:
	_prune_holders()
	return _holders.duplicate()

func get_reacquire_cooldown(enemy: Object) -> float:
	if enemy == null or not is_instance_valid(enemy):
		return 0.0
	return float(_cooldowns.get(enemy.get_instance_id(), 0.0))

func arbitrate_candidates(candidates: Array) -> void:
	_prune_holders()
	_reserved = null
	if _holders.size() >= max_concurrent_tokens or candidates.is_empty():
		return
	var best: Object = null
	var best_score := -INF
	for entry in candidates:
		var enemy: Object = entry.get("enemy") if entry is Dictionary else entry
		var score: float = float(entry.get("priority", 0.0)) if entry is Dictionary else 0.0
		if enemy == null or not is_instance_valid(enemy):
			continue
		if not bool(enemy.get("active")) or not bool(enemy.get("engaged")) or bool(enemy.get("posture_broken")):
			continue
		if get_reacquire_cooldown(enemy) > 0.0:
			continue
		if score > best_score:
			best_score = score
			best = enemy
	_reserved = best

func request_token(enemy: Object, _priority: float = 0.0) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if not bool(enemy.get("active")) or not bool(enemy.get("engaged")) or bool(enemy.get("posture_broken")):
		return false
	_prune_holders()
	if enemy in _holders:
		return true
	if _holders.size() >= max_concurrent_tokens:
		return false
	if get_reacquire_cooldown(enemy) > 0.0:
		return false
	if _reserved != null and is_instance_valid(_reserved) and _reserved != enemy:
		return false
	_holders.append(enemy)
	if _reserved == enemy:
		_reserved = null
	return true

func release_token(enemy: Object, apply_cooldown: bool = true) -> void:
	if enemy == null:
		return
	_holders.erase(enemy)
	if _reserved == enemy:
		_reserved = null
	if apply_cooldown and is_instance_valid(enemy) and reacquire_cooldown > 0.0:
		_cooldowns[enemy.get_instance_id()] = reacquire_cooldown

func reset() -> void:
	_holders.clear()
	_cooldowns.clear()
	_reserved = null
