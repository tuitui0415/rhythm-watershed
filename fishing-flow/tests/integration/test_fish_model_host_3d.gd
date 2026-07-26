extends GutTest

const HOST_PATH := "res://scripts/presentation/fish_model_host_3d.gd"
const CATALOG_PATH := "res://data/demo_fish_presentation_catalog.tres"


func _host_script() -> Script:
	if not ResourceLoader.exists(HOST_PATH):
		assert_true(false, "FishModelHost3D script must exist")
		return null
	return load(HOST_PATH)


func _built_host() -> Dictionary:
	var script := _host_script()
	if script == null:
		return {}
	var host: Node3D = script.new()
	var container := Node3D.new()
	container.name = "ModelRoot"
	host.add_child(container)
	host.catalog = load(CATALOG_PATH)
	host.model_container_path = NodePath("ModelRoot")
	return {"host": host, "container": container}


func test_undiscovered_uses_anonymous_silhouette_then_reveals_procedural_species() -> void:
	var built := _built_host()
	if built.is_empty():
		return
	var host: Node3D = built.host
	assert_true(host.present(&"catfish", false).ok)
	assert_true(built.container.get_child(0).get_meta("silhouette"))
	assert_false(built.container.get_child(0).has_meta("fish_id"))
	assert_true(host.present(&"catfish", true).ok)
	assert_eq(built.container.get_child_count(), 1)
	assert_eq(built.container.get_child(0).get_meta("fish_id"), &"catfish")
	assert_not_null(built.container.get_child(0).get_node_or_null(
		"SpeciesDetails/BarbelLeft"))
	host.free()


func test_valid_replacement_scene_takes_priority() -> void:
	var built := _built_host()
	if built.is_empty():
		return
	var replacement_root := Node3D.new()
	replacement_root.name = "ReplacementFish"
	var packed := PackedScene.new()
	assert_eq(packed.pack(replacement_root), OK)
	replacement_root.free()
	var catalog: Resource = built.host.catalog.duplicate(true)
	for record in catalog.fish_records:
		if record.fish_id == &"catfish":
			record.replacement_scene = packed
	built.host.catalog = catalog
	assert_true(built.host.present(&"catfish", true).ok)
	assert_eq(built.container.get_child(0).name, "ReplacementFish")
	assert_true(built.container.get_child(0).get_meta("replacement_scene"))
	built.host.free()


func test_unknown_or_invalid_replacement_falls_back_and_reports_once() -> void:
	var built := _built_host()
	if built.is_empty():
		return
	assert_false(built.host.present(&"missing", true).ok)
	assert_true(built.container.get_child(0).get_meta("silhouette"))
	assert_eq(built.host.diagnostics(), PackedStringArray(["unknown_fish_id"]))
	assert_false(built.host.refresh_model().ok)
	assert_eq(built.host.diagnostics(), PackedStringArray(["unknown_fish_id"]))

	var catalog: Resource = built.host.catalog.duplicate(true)
	for record in catalog.fish_records:
		if record.fish_id == &"catfish":
			var packed := PackedScene.new()
			var wrong_root := Node.new()
			assert_eq(packed.pack(wrong_root), OK)
			wrong_root.free()
			record.replacement_scene = packed
	built.host.catalog = catalog
	assert_false(built.host.present(&"catfish", true).ok)
	assert_true(built.container.get_child(0).get_meta("silhouette"))
	assert_eq(built.host.diagnostics(),
		PackedStringArray(["unknown_fish_id", "replacement_root_not_node3d"]))
	built.host.free()


func test_editor_warnings_name_missing_catalog_and_container() -> void:
	var script := _host_script()
	if script == null:
		return
	var host: Node3D = script.new()
	var warnings: PackedStringArray = host._get_configuration_warnings()
	assert_has(warnings, "Assign a FishPresentationCatalog resource.")
	assert_has(warnings, "Assign model_container_path to a Node3D.")
	host.free()
