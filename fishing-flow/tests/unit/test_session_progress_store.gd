extends GutTest

const Store = preload("res://scripts/application/session_progress_store.gd")


func caught(id: StringName, weight: float, price: int) -> Dictionary:
	return {"fish_id": id, "weight": weight, "sale_price": price,
		"nested": {"cards": [&"tap"]}}


func test_initial_state_and_catches_are_independent_deep_copies() -> void:
	var store := Store.new([&"steady"])
	assert_eq(store.snapshot(), {
		"coins": 0,
		"discovered_fish_ids": [],
		"inventory_fish": [],
		"owned_rod_ids": [&"steady"],
	})
	var source := caught(&"crucian_carp", 1.25, 1)
	var accepted: Dictionary = store.accept_catch(source)
	assert_eq(accepted, {"ok": true, "catch_uid": 1})
	source.nested.cards[0] = &"triple"
	var first: Dictionary = store.snapshot()
	assert_eq(first.discovered_fish_ids, [&"crucian_carp"])
	assert_eq(first.inventory_fish[0].catch_uid, 1)
	assert_eq(first.inventory_fish[0].nested.cards, [&"tap"])
	first.inventory_fish[0].weight = 99.0
	assert_eq(store.snapshot().inventory_fish[0].weight, 1.25)


func test_discovery_is_unique_but_every_catch_gets_a_monotonic_uid() -> void:
	var store := Store.new([&"steady"])
	assert_true(store.accept_catch(caught(&"catfish", 2.0, 2)).ok)
	assert_true(store.accept_catch(caught(&"catfish", 3.0, 3)).ok)
	assert_eq(store.snapshot().discovered_fish_ids, [&"catfish"])
	assert_eq(store.snapshot().inventory_fish.map(
		func(value: Dictionary) -> int: return value.catch_uid), [1, 2])


func test_invalid_catches_and_invalid_coin_or_rod_mutations_are_noops() -> void:
	var store := Store.new([&"steady"])
	var baseline: Dictionary = store.snapshot()
	for invalid in [{}, {"fish_id": &"", "weight": 1.0, "sale_price": 1},
			{"fish_id": &"fish", "weight": 0.0, "sale_price": 1},
			{"fish_id": &"fish", "weight": 1.0, "sale_price": 0}]:
		assert_false(store.accept_catch(invalid).ok)
		assert_eq(store.snapshot(), baseline)
	assert_false(store.credit_coins(0))
	assert_false(store.spend_coins(1))
	assert_false(store.add_owned_rod(&""))
	assert_false(store.add_owned_rod(&"steady"))
	assert_eq(store.snapshot(), baseline)


func test_remove_returns_the_exact_individual_without_erasing_discovery() -> void:
	var store := Store.new([&"steady"])
	store.accept_catch(caught(&"stream_trout", 1.1, 2))
	store.accept_catch(caught(&"stream_trout", 1.8, 3))
	var removed: Dictionary = store.remove_fish(2)
	assert_true(removed.ok)
	assert_eq(removed.value.weight, 1.8)
	assert_eq(store.snapshot().inventory_fish.size(), 1)
	store.remove_fish(1)
	assert_eq(store.snapshot().inventory_fish, [])
	assert_eq(store.snapshot().discovered_fish_ids, [&"stream_trout"])
	assert_eq(store.remove_fish(999), {"ok": false, "error": &"unknown_catch"})
