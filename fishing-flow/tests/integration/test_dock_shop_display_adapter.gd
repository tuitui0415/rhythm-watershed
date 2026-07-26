extends GutTest

const ADAPTER_PATH := "res://scripts/dock/dock_shop_display_adapter.gd"
const CATALOG_PATH := "res://data/demo_strategy_catalog.tres"


func _adapter_script() -> Script:
	if not ResourceLoader.exists(ADAPTER_PATH):
		assert_true(false, "DockShopDisplayAdapter script must exist")
		return null
	return load(ADAPTER_PATH)


func test_refresh_displays_copied_demo_prices_without_mutating_source() -> void:
	var script := _adapter_script()
	if script == null:
		return
	var source: Resource = load(CATALOG_PATH)
	var source_before: Array = source.get("rod_records").duplicate(true)
	var adapter: Node = script.new()
	var steady_label := Label3D.new()
	steady_label.name = "SteadyLabel"
	adapter.add_child(steady_label)
	var responsive_label := Label3D.new()
	responsive_label.name = "ResponsiveLabel"
	adapter.add_child(responsive_label)
	adapter.record_source = source
	adapter.steady_label_path = ^"SteadyLabel"
	adapter.responsive_label_path = ^"ResponsiveLabel"

	assert_true(adapter.refresh().ok)
	assert_eq(steady_label.text, "Steady\n0 coin")
	assert_eq(responsive_label.text, "Responsive\n1 coin")
	assert_eq(adapter.display_records(), [
		{"rod_id": &"responsive", "price": 1},
		{"rod_id": &"steady", "price": 0},
	])
	var returned_records: Array[Dictionary] = adapter.display_records()
	returned_records[0].price = 99
	assert_eq(adapter.display_records()[0].price, 1)
	assert_eq(source.get("rod_records"), source_before)
	adapter.free()
