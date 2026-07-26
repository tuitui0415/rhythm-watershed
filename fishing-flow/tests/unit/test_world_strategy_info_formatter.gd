extends GutTest

const FORMATTER_PATH := "res://scripts/presentation/world_strategy_info_formatter.gd"


func _formatter() -> Script:
	if not ResourceLoader.exists(FORMATTER_PATH):
		assert_true(false, "WorldStrategyInfoFormatter script must exist")
		return null
	return load(FORMATTER_PATH)


func test_map_hides_unknown_identity_and_reveals_only_discovered_fish() -> void:
	var formatter := _formatter()
	if formatter == null:
		return
	var hidden := {"environment_id": &"lake", "fish_id": &"crucian_carp",
		"discovered": false}
	var before: Dictionary = hidden.duplicate(true)
	assert_eq(formatter.format_map_entry(hidden), {"ok": true, "value": {
		"identity": &"", "title": "Unknown Fish", "primary": "",
		"secondary": "", "cards": [], "revealed": false,
	}})
	assert_eq(hidden, before)
	var revealed := hidden.duplicate(true)
	revealed.discovered = true
	assert_eq(formatter.format_map_entry(revealed).value.title, "Crucian Carp")
	assert_eq(formatter.format_map_entry(revealed).value.identity, &"crucian_carp")


func test_warehouse_shop_and_rod_records_keep_exact_strategy_meaning() -> void:
	var formatter := _formatter()
	if formatter == null:
		return
	var warehouse := {"fish_id": &"catfish", "count": 2,
		"preferred_cards": [&"hold", &"double"]}
	var shop := {"catch_uid": 7, "fish_id": &"stream_trout",
		"weight": 1.2, "sale_price": 1}
	var rod := {"rod_id": &"responsive",
		"specialist_cards": [&"double", &"triple"],
		"damage_multiplier": 1.55, "price": 1, "owned": false}
	var sources := [warehouse.duplicate(true), shop.duplicate(true), rod.duplicate(true)]
	assert_eq(formatter.format_warehouse_entry(warehouse).value, {
		"identity": &"catfish", "title": "Catfish", "primary": "×2",
		"secondary": "", "cards": [&"hold", &"double"], "revealed": true,
	})
	assert_eq(formatter.format_shop_fish_entry(shop).value, {
		"identity": &"stream_trout", "title": "Stream Trout",
		"primary": "1.20 kg", "secondary": "1 coin", "cards": [],
		"revealed": true,
	})
	assert_eq(formatter.format_rod_entry(rod).value, {
		"identity": &"responsive", "title": "Responsive",
		"primary": "×1.55", "secondary": "1 coin",
		"cards": [&"double", &"triple"], "revealed": true,
	})
	assert_eq(warehouse, sources[0])
	assert_eq(shop, sources[1])
	assert_eq(rod, sources[2])
	rod.owned = true
	assert_eq(formatter.format_rod_entry(rod).value.secondary, "Owned")


func test_invalid_records_return_stable_errors() -> void:
	var formatter := _formatter()
	if formatter == null:
		return
	assert_eq(formatter.format_map_entry({}),
		{"ok": false, "error": &"invalid_map_entry"})
	assert_eq(formatter.format_warehouse_entry({"fish_id": &"catfish"}),
		{"ok": false, "error": &"invalid_warehouse_entry"})
	assert_eq(formatter.format_shop_fish_entry({"fish_id": &"catfish"}),
		{"ok": false, "error": &"invalid_shop_fish_entry"})
	assert_eq(formatter.format_rod_entry({"rod_id": &"steady"}),
		{"ok": false, "error": &"invalid_rod_entry"})
