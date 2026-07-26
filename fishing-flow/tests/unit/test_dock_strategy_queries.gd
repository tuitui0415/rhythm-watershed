extends GutTest

const Queries = preload("res://scripts/application/dock_strategy_queries.gd")
const Fish = preload("res://scripts/fishing/fish_definition.gd")
const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")
const Rod = preload("res://scripts/fishing/fishing_rod.gd")


func fish(id: StringName, temperament: float, gentle: Array, aggressive: Array) -> RefCounted:
	return Fish.create(id, 0.5, temperament, Vector2(10, 20), Vector2(1, 2),
		Vector2(1, 2), 1, Vector2i(1, 2), gentle, aggressive).value


func test_map_requires_one_unique_maximum_and_uses_discovery_only_for_reveal() -> void:
	var lake: RefCounted = FishingEnvironmentScript.create(
		&"lake", 30, 4, &"tap", 10_000_000, 25_000_000,
		1, 0.2, 0.1, 0.0, {&"carp": 0.6, &"trout": 0.4}).value
	assert_eq(Queries.common_fish(lake, []),
		{"ok": true, "environment_id": &"lake", "fish_id": &"carp", "discovered": false})
	assert_true(Queries.common_fish(lake, [&"carp"]).discovered)
	var tie: RefCounted = FishingEnvironmentScript.create(
		&"tie", 30, 4, &"tap", 10_000_000, 25_000_000,
		1, 0.2, 0.1, 0.0, {&"carp": 0.5, &"trout": 0.5}).value
	assert_eq(Queries.common_fish(tie, []),
		{"ok": false, "error": &"ambiguous_common_fish"})


func test_warehouse_groups_owned_count_and_derives_dominant_preferences() -> void:
	var session := {
		"coins": 0,
		"discovered_fish_ids": [&"catfish", &"trout"],
		"inventory_fish": [
			{"catch_uid": 1, "fish_id": &"catfish", "weight": 2.0, "sale_price": 2},
			{"catch_uid": 2, "fish_id": &"catfish", "weight": 3.0, "sale_price": 3},
		],
		"owned_rod_ids": [&"steady"],
	}
	var catalog := {
		&"catfish": fish(&"catfish", 0.8, [&"rest", &"tap"], [&"hold", &"double"]),
		&"trout": fish(&"trout", 0.2, [&"tap", &"rest"], [&"double", &"hold"]),
	}
	var result: Dictionary = Queries.warehouse_entries(session, catalog)
	assert_true(result.ok)
	assert_eq(result.entries, [
		{"fish_id": &"catfish", "count": 2, "preferred_cards": [&"hold", &"double"]},
		{"fish_id": &"trout", "count": 0, "preferred_cards": [&"tap", &"rest"]},
	])


func test_shop_keeps_individual_weights_prices_and_projects_rod_multiplier() -> void:
	var session := {"coins": 2, "discovered_fish_ids": [],
		"inventory_fish": [
			{"catch_uid": 2, "fish_id": &"carp", "weight": 1.8, "sale_price": 2},
			{"catch_uid": 1, "fish_id": &"carp", "weight": 1.2, "sale_price": 1},
		], "owned_rod_ids": [&"steady"]}
	assert_eq(Queries.shop_fish_entries(session).entries, [
		{"catch_uid": 1, "fish_id": &"carp", "weight": 1.2, "sale_price": 1},
		{"catch_uid": 2, "fish_id": &"carp", "weight": 1.8, "sale_price": 2},
	])
	var steady: RefCounted = Rod.create(&"steady", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap", &"hold"], 1.35).value
	var responsive: RefCounted = Rod.create(&"responsive", [&"tap", &"double", &"triple", &"rest"],
		[&"triple", &"double", &"tap", &"hold"], [&"double", &"triple"], 1.55).value
	assert_eq(Queries.rod_entries(session,
		{&"steady": steady, &"responsive": responsive},
		{&"steady": 0, &"responsive": 1}).entries, [
			{"rod_id": &"responsive", "specialist_cards": [&"double", &"triple"],
				"damage_multiplier": 1.55, "price": 1, "owned": false},
			{"rod_id": &"steady", "specialist_cards": [&"tap", &"hold"],
				"damage_multiplier": 1.35, "price": 0, "owned": true},
		])
