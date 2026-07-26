extends GutTest

const Coordinator = preload("res://scripts/application/fishing_session_coordinator.gd")
const CONTENT := preload("res://data/demo_strategy_catalog.tres")

class FakeWorld:
	extends Node
	@warning_ignore("unused_signal")
	signal catch_ready(result: Dictionary)


func configured() -> Dictionary:
	var root := Node.new()
	add_child_autofree(root)
	var world := FakeWorld.new()
	world.name = "World"
	root.add_child(world)
	var coordinator := Coordinator.new()
	coordinator.name = "Coordinator"
	coordinator.world_controller_path = NodePath("../World")
	coordinator.strategy_catalog = CONTENT
	root.add_child(coordinator)
	assert_true(coordinator.resolve_references())
	coordinator.reset_session_for_test()
	return {"world": world, "coordinator": coordinator}


func test_only_catch_ready_ingests_and_publishes_deep_copied_session() -> void:
	var built := configured()
	var changes: Array[Dictionary] = []
	built.coordinator.session_changed.connect(
		func(value: Dictionary) -> void: changes.append(value.duplicate(true)))
	built.world.catch_ready.emit({
		"fish_id": &"crucian_carp", "weight": 1.2, "sale_price": 1})
	assert_eq(built.coordinator.session_snapshot().inventory_fish.size(), 1)
	assert_eq(built.coordinator.session_snapshot().discovered_fish_ids,
		[&"crucian_carp"])
	assert_eq(changes.size(), 1)
	changes[0].coins = 99
	assert_eq(built.coordinator.session_snapshot().coins, 0)


func test_coordinator_exposes_exact_sale_purchase_and_strategy_views() -> void:
	var built := configured()
	built.world.catch_ready.emit({
		"fish_id": &"snakehead", "weight": 3.2, "sale_price": 3})
	assert_eq(built.coordinator.warehouse_entries().entries[0].count, 1)
	assert_eq(built.coordinator.shop_fish_entries().entries[0].weight, 3.2)
	assert_eq(built.coordinator.map_entries().entries.map(
		func(value: Dictionary) -> StringName: return value.fish_id),
		[&"crucian_carp", &"snakehead"])
	var uid: int = built.coordinator.session_snapshot().inventory_fish[0].catch_uid
	assert_true(built.coordinator.sell_fish(uid).ok)
	assert_eq(built.coordinator.session_snapshot().coins, 3)
	assert_true(built.coordinator.buy_rod(&"responsive").ok)
	assert_true(&"responsive" in built.coordinator.session_snapshot().owned_rod_ids)
	var rods: Array = built.coordinator.rod_entries().entries
	var responsive: Dictionary = rods.filter(
		func(value: Dictionary) -> bool: return value.rod_id == &"responsive")[0]
	assert_true(responsive.owned)


func test_session_initializes_without_world_and_survives_detach() -> void:
	var coordinator := Coordinator.new()
	coordinator.strategy_catalog = CONTENT
	assert_true(coordinator.initialize_session().ok)
	var first := FakeWorld.new()
	add_child_autofree(first)
	assert_true(coordinator.attach_world(first).ok)
	first.catch_ready.emit({
		"fish_id": &"catfish", "weight": 2.4, "sale_price": 2})
	assert_eq(coordinator.session_snapshot().inventory_fish.size(), 1)
	assert_true(coordinator.detach_world(first).ok)
	assert_null(coordinator.active_world())
	assert_eq(coordinator.session_snapshot().inventory_fish.size(), 1)
	coordinator.free()


func test_duplicate_attach_and_refresh_never_duplicate_a_catch() -> void:
	var coordinator := Coordinator.new()
	coordinator.strategy_catalog = CONTENT
	assert_true(coordinator.initialize_session().ok)
	var world := FakeWorld.new()
	add_child_autofree(world)
	assert_true(coordinator.attach_world(world).ok)
	assert_true(coordinator.attach_world(world).ok)
	world.catch_ready.emit({
		"fish_id": &"stream_trout", "weight": 1.1, "sale_price": 1})
	assert_eq(coordinator.session_snapshot().inventory_fish.size(), 1)
	coordinator.free()


func test_second_world_keeps_first_world_catch_but_old_world_is_detached() -> void:
	var coordinator := Coordinator.new()
	coordinator.strategy_catalog = CONTENT
	assert_true(coordinator.initialize_session().ok)
	var first := FakeWorld.new()
	var second := FakeWorld.new()
	add_child_autofree(first)
	add_child_autofree(second)
	assert_true(coordinator.attach_world(first).ok)
	first.catch_ready.emit({
		"fish_id": &"crucian_carp", "weight": 1.0, "sale_price": 1})
	assert_true(coordinator.detach_world(first).ok)
	assert_true(coordinator.attach_world(second).ok)
	first.catch_ready.emit({
		"fish_id": &"snakehead", "weight": 3.0, "sale_price": 3})
	second.catch_ready.emit({
		"fish_id": &"snakehead", "weight": 3.0, "sale_price": 3})
	assert_eq(coordinator.session_snapshot().inventory_fish.size(), 2)
	coordinator.free()


func test_empty_world_path_is_valid_but_invalid_strategy_leaves_no_partial_progress() -> void:
	var coordinator := Coordinator.new()
	coordinator.strategy_catalog = CONTENT
	assert_true(coordinator.initialize_session().ok)
	assert_eq(coordinator._get_configuration_warnings(), PackedStringArray())
	coordinator.strategy_catalog = Resource.new()
	assert_false(coordinator.initialize_session().ok)
	assert_eq(coordinator.session_snapshot(), {})
	coordinator.free()
