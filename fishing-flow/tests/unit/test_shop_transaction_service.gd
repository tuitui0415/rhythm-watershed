extends GutTest

const Store = preload("res://scripts/application/session_progress_store.gd")
const Shop = preload("res://scripts/application/shop_transaction_service.gd")


func test_sell_removes_only_the_selected_fish_and_credits_exact_price() -> void:
	var store := Store.new([&"steady"])
	store.accept_catch({"fish_id": &"catfish", "weight": 2.0, "sale_price": 2})
	store.accept_catch({"fish_id": &"catfish", "weight": 3.0, "sale_price": 5})
	var shop := Shop.new(store, {&"responsive": 1})
	var sold: Dictionary = shop.sell_fish(2)
	assert_true(sold.ok)
	assert_eq(sold.value.weight, 3.0)
	assert_eq(sold.coins, 5)
	assert_eq(store.snapshot().inventory_fish.map(
		func(value: Dictionary) -> int: return value.catch_uid), [1])
	assert_eq(store.snapshot().discovered_fish_ids, [&"catfish"])


func test_unknown_sale_is_atomic() -> void:
	var store := Store.new([&"steady"])
	store.accept_catch({"fish_id": &"crucian_carp", "weight": 1.0, "sale_price": 1})
	var shop := Shop.new(store, {&"responsive": 1})
	var baseline: Dictionary = store.snapshot()
	assert_eq(shop.sell_fish(99), {"ok": false, "error": &"unknown_catch"})
	assert_eq(store.snapshot(), baseline)


func test_purchase_validates_catalog_funds_and_ownership_without_auto_equip() -> void:
	var store := Store.new([&"steady"])
	var shop := Shop.new(store, {&"responsive": 1})
	assert_eq(shop.buy_rod(&"missing"), {"ok": false, "error": &"unknown_rod"})
	assert_eq(shop.buy_rod(&"responsive"), {"ok": false, "error": &"insufficient_coins"})
	store.credit_coins(1)
	assert_eq(shop.buy_rod(&"responsive"),
		{"ok": true, "rod_id": &"responsive", "coins": 0})
	assert_true(store.owns_rod(&"responsive"))
	assert_eq(shop.buy_rod(&"responsive"), {"ok": false, "error": &"already_owned"})
