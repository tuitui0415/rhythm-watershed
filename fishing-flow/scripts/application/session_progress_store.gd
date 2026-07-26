class_name SessionProgressStore
extends RefCounted

var _coins := 0
var _discovered: Array[StringName] = []
var _inventory: Array[Dictionary] = []
var _owned_rods: Array[StringName] = []
var _next_catch_uid := 1


func _init(initial_rod_ids: Array[StringName] = [&"steady"]) -> void:
	for rod_id in initial_rod_ids:
		if not rod_id.is_empty() and rod_id not in _owned_rods:
			_owned_rods.append(rod_id)


func accept_catch(catch_result: Dictionary) -> Dictionary:
	if not _valid_catch(catch_result):
		return {"ok": false, "error": &"invalid_catch_result"}
	var stored := catch_result.duplicate(true)
	stored["catch_uid"] = _next_catch_uid
	_next_catch_uid += 1
	_inventory.append(stored)
	var fish_id: StringName = stored.fish_id
	if fish_id not in _discovered:
		_discovered.append(fish_id)
		_discovered.sort_custom(func(left: StringName, right: StringName) -> bool:
			return String(left) < String(right))
	return {"ok": true, "catch_uid": stored.catch_uid}


func snapshot() -> Dictionary:
	return {
		"coins": _coins,
		"discovered_fish_ids": _discovered.duplicate(),
		"inventory_fish": _inventory.duplicate(true),
		"owned_rod_ids": _owned_rods.duplicate(),
	}


func fish_by_uid(catch_uid: int) -> Dictionary:
	for fish in _inventory:
		if int(fish.catch_uid) == catch_uid:
			return {"ok": true, "value": fish.duplicate(true)}
	return {"ok": false, "error": &"unknown_catch"}


func remove_fish(catch_uid: int) -> Dictionary:
	for index in _inventory.size():
		if int(_inventory[index].catch_uid) == catch_uid:
			return {"ok": true, "value": _inventory.pop_at(index).duplicate(true)}
	return {"ok": false, "error": &"unknown_catch"}


func credit_coins(amount: int) -> bool:
	if amount <= 0:
		return false
	_coins += amount
	return true


func spend_coins(amount: int) -> bool:
	if amount < 0 or amount > _coins:
		return false
	_coins -= amount
	return true


func owns_rod(rod_id: StringName) -> bool:
	return rod_id in _owned_rods


func add_owned_rod(rod_id: StringName) -> bool:
	if rod_id.is_empty() or owns_rod(rod_id):
		return false
	_owned_rods.append(rod_id)
	_owned_rods.sort_custom(func(left: StringName, right: StringName) -> bool:
		return String(left) < String(right))
	return true


func _valid_catch(value: Dictionary) -> bool:
	return value.get("fish_id", &"") is StringName \
		and not (value.get("fish_id", &"") as StringName).is_empty() \
		and (value.get("weight", 0) is int or value.get("weight", 0) is float) \
		and is_finite(float(value.get("weight", 0))) and float(value.get("weight", 0)) > 0.0 \
		and value.get("sale_price", 0) is int and int(value.get("sale_price", 0)) >= 1
