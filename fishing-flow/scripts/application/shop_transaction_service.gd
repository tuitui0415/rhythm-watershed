class_name ShopTransactionService
extends RefCounted

var _store: RefCounted
var _rod_prices: Dictionary


func _init(store: RefCounted, rod_prices: Dictionary) -> void:
	_store = store
	_rod_prices = rod_prices.duplicate(true)


func sell_fish(catch_uid: int) -> Dictionary:
	var found: Dictionary = _store.fish_by_uid(catch_uid)
	if not found.get("ok", false):
		return found
	var price: int = int(found.value.sale_price)
	var removed: Dictionary = _store.remove_fish(catch_uid)
	if not removed.get("ok", false):
		return removed
	_store.credit_coins(price)
	return {"ok": true, "value": removed.value.duplicate(true),
		"coins": int(_store.snapshot().coins)}


func buy_rod(rod_id: StringName) -> Dictionary:
	if not _rod_prices.has(rod_id):
		return {"ok": false, "error": &"unknown_rod"}
	if _store.owns_rod(rod_id):
		return {"ok": false, "error": &"already_owned"}
	var price: int = int(_rod_prices[rod_id])
	if price < 0:
		return {"ok": false, "error": &"invalid_rod_price"}
	if int(_store.snapshot().coins) < price:
		return {"ok": false, "error": &"insufficient_coins"}
	if not _store.spend_coins(price) or not _store.add_owned_rod(rod_id):
		return {"ok": false, "error": &"transaction_failed"}
	return {"ok": true, "rod_id": rod_id, "coins": int(_store.snapshot().coins)}
