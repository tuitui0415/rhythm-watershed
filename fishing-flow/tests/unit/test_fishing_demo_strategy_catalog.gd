extends GutTest

const PATH := "res://data/demo_strategy_catalog.tres"
const Queries = preload("res://scripts/application/dock_strategy_queries.gd")


func test_strategy_catalog_script_runs_as_a_real_editor_tool_resource() -> void:
	var catalog := load(PATH)
	assert_not_null(catalog)
	if catalog == null:
		return
	var catalog_script := catalog.get_script() as Script
	assert_not_null(catalog_script)
	if catalog_script == null:
		return
	assert_true(catalog_script.is_tool(),
		"Editor-time consumers must not receive a placeholder catalog")


func test_demo_strategy_resource_has_exact_approved_content() -> void:
	var content: Resource = load(PATH)
	assert_not_null(content)
	assert_true(content.validate().ok)
	assert_eq(content.fish_catalog().keys(), [
		&"catfish", &"crucian_carp", &"snakehead", &"stream_trout"])
	assert_eq(content.rods().keys(), [&"responsive", &"steady"])
	assert_eq(content.rod_prices(), {&"responsive": 1, &"steady": 0})
	assert_eq(content.environments().keys(), [&"lake", &"river"])
	assert_eq(Queries.common_fish(content.environments().lake, []).fish_id,
		&"crucian_carp")
	assert_eq(Queries.common_fish(content.environments().river, []).fish_id,
		&"snakehead")
	assert_eq(content.rods().steady.specialist_cards, [&"tap", &"hold"])
	assert_eq(content.rods().steady.damage_multiplier, 1.35)
	assert_eq(content.rods().responsive.specialist_cards, [&"double", &"triple"])
	assert_eq(content.rods().responsive.damage_multiplier, 1.55)


func test_every_environment_weight_and_preference_resolves_to_real_content() -> void:
	var content: Resource = load(PATH)
	var fish_catalog: Dictionary = content.fish_catalog()
	for environment in content.environments().values():
		for fish_id in environment.fish_weights:
			assert_true(fish_catalog.has(fish_id))
	var session := {"coins": 0,
		"discovered_fish_ids": fish_catalog.keys(),
		"inventory_fish": [], "owned_rod_ids": [&"steady"]}
	var warehouse: Dictionary = Queries.warehouse_entries(session, fish_catalog)
	assert_true(warehouse.ok)
	assert_eq(warehouse.entries.map(
		func(value: Dictionary) -> Array: return value.preferred_cards), [
			[&"hold", &"double"], [&"rest", &"tap"],
			[&"double", &"triple"], [&"tap", &"rest"]])
