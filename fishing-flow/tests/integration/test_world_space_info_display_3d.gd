extends GutTest

const DISPLAY_PATH := "res://scripts/presentation/world_space_info_display_3d.gd"


func _display_script() -> Script:
	if not ResourceLoader.exists(DISPLAY_PATH):
		assert_true(false, "WorldSpaceInfoDisplay3D script must exist")
		return null
	return load(DISPLAY_PATH)


func _built_display() -> Dictionary:
	var script := _display_script()
	if script == null:
		return {}
	var display: Node3D = script.new()
	for node_name in ["Title", "Primary", "Secondary", "Card0", "Card1", "Card2"]:
		var label := Label3D.new()
		label.name = node_name
		display.add_child(label)
	display.title_path = NodePath("Title")
	display.primary_path = NodePath("Primary")
	display.secondary_path = NodePath("Secondary")
	var card_paths: Array[NodePath] = [
		NodePath("Card0"), NodePath("Card1"), NodePath("Card2"),
	]
	display.card_slot_paths = card_paths
	return {"display": display}


func test_applies_existing_symbols_and_clears_stale_slots() -> void:
	var built := _built_display()
	if built.is_empty():
		return
	var display: Node3D = built.display
	assert_true(display.apply_record({
		"identity": &"catfish", "title": "Catfish", "primary": "×2",
		"secondary": "", "cards": [&"hold", &"double"], "revealed": true,
	}).ok)
	assert_eq(display.get_node("Title").text, "Catfish")
	assert_eq(display.get_node("Primary").text, "×2")
	assert_eq(display.get_node("Card0").text, "▬")
	assert_eq(display.get_node("Card1").text, "●●")
	assert_eq(display.get_node("Card2").text, "")
	assert_true(display.apply_record({
		"identity": &"carp", "title": "Carp", "primary": "",
		"secondary": "", "cards": [&"rest"], "revealed": true,
	}).ok)
	assert_eq(display.get_node("Card0").text, "○")
	assert_eq(display.get_node("Card1").text, "")
	display.free()


func test_invalid_card_does_not_partially_replace_current_display() -> void:
	var built := _built_display()
	if built.is_empty():
		return
	var display: Node3D = built.display
	assert_true(display.apply_record({
		"identity": &"carp", "title": "Before", "primary": "×1",
		"secondary": "", "cards": [&"tap"], "revealed": true,
	}).ok)
	assert_eq(display.apply_record({
		"identity": &"carp", "title": "After", "primary": "×9",
		"secondary": "", "cards": [&"unknown"], "revealed": true,
	}), {"ok": false, "error": &"unknown_card"})
	assert_eq(display.get_node("Title").text, "Before")
	assert_eq(display.get_node("Card0").text, "●")
	display.free()


func test_editor_warnings_name_every_missing_reference() -> void:
	var script := _display_script()
	if script == null:
		return
	var display: Node3D = script.new()
	var warnings: PackedStringArray = display._get_configuration_warnings()
	assert_has(warnings, "Assign title_path to a Label3D.")
	assert_has(warnings, "Assign primary_path to a Label3D.")
	assert_has(warnings, "Assign secondary_path to a Label3D.")
	assert_has(warnings, "Assign at least one card_slot_paths Label3D.")
	display.free()
