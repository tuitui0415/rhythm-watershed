extends GutTest

const FACTORY_PATH := \
	"res://scripts/editor/fish_presentation_preview_tree_factory.gd"
const CONTROLLER_PATH := \
	"res://scripts/editor/fish_presentation_preview_controller.gd"
const BUILDER_PATH := \
	"res://scripts/editor/fish_presentation_preview_builder.gd"


func _factory() -> Script:
	for path in [FACTORY_PATH, CONTROLLER_PATH, BUILDER_PATH]:
		if not ResourceLoader.exists(path):
			assert_true(false, "%s must exist" % path)
			return null
	return load(FACTORY_PATH)


func test_preview_builds_four_visible_fish_and_clean_reusable_components() -> void:
	var factory := _factory()
	if factory == null:
		return
	var built: Dictionary = factory.build()
	assert_true(built.ok)
	if not built.ok:
		return
	var root: Node3D = built.root
	add_child_autofree(root)
	assert_eq(root.scene_file_path, "")
	for path in [
		"PreviewCamera", "KeyLight", "CameraTransition", "PreviewController",
		"Displays/Catfish", "Displays/CrucianCarp", "Displays/Snakehead",
		"Displays/StreamTrout", "ReturnObject",
	]:
		assert_not_null(root.get_node_or_null(path), path)
	var expected_ids := [
		&"catfish", &"crucian_carp", &"snakehead", &"stream_trout",
	]
	for index in expected_ids.size():
		var entry: Node3D = root.get_node("Displays").get_child(index)
		var model: Node3D = entry.get_node("VisualRoot/FishHost/ModelRoot").get_child(0)
		assert_eq(model.get_meta("fish_id"), expected_ids[index])
		assert_false(model.get_meta("silhouette", false))
		assert_not_null(entry.get_node_or_null("InteractionArea/CollisionShape3D"))
	for critical in built.critical_nodes:
		assert_eq(critical._get_configuration_warnings(), PackedStringArray(),
			critical.name)


func test_preview_selection_reveals_focuses_and_returns_by_virtual_time() -> void:
	var factory := _factory()
	if factory == null:
		return
	var built: Dictionary = factory.build()
	assert_true(built.ok)
	if not built.ok:
		return
	var root: Node3D = built.root
	add_child_autofree(root)
	var controller: Node = root.get_node("PreviewController")
	var camera_controller: Node = root.get_node("CameraTransition")
	var camera: Camera3D = root.get_node("PreviewCamera")
	var overview := camera.transform
	assert_true(controller.select_fish(1).ok)
	assert_true(camera_controller.is_interaction_locked())
	assert_eq(controller.select_fish(2),
		{"ok": false, "error": &"interaction_locked"})
	camera_controller.advance_virtual(0.6)
	assert_eq(camera.transform, controller.focus_transforms[1])
	assert_true(controller.return_to_overview().ok)
	camera_controller.advance_virtual(0.6)
	assert_eq(camera.transform, overview)


func test_preview_controller_exposes_editor_buttons_without_running_the_scene() -> void:
	var factory := _factory()
	if factory == null:
		return
	var built: Dictionary = factory.build()
	assert_true(built.ok)
	if not built.ok:
		return
	var controller: Node = built.root.get_node("PreviewController")
	var property_names: Array = controller.get_property_list().map(
		func(property: Dictionary) -> StringName: return property.name)
	for property_name in [
		&"focus_catfish", &"focus_crucian_carp", &"focus_snakehead",
		&"focus_stream_trout", &"return_overview",
	]:
		assert_has(property_names, property_name)
	built.root.free()


func test_catalog_script_runs_as_a_real_resource_inside_editor_tools() -> void:
	var catalog := load("res://data/demo_fish_presentation_catalog.tres")
	assert_not_null(catalog)
	if catalog == null:
		return
	var catalog_script := catalog.get_script() as Script
	assert_not_null(catalog_script)
	if catalog_script == null:
		return
	assert_true(catalog_script.is_tool(),
		"EditorScript dependencies must opt into tool mode to avoid placeholders")


func test_editor_entry_uses_the_47_singleton_and_defensive_dictionary_reads() -> void:
	var source := FileAccess.get_file_as_string(BUILDER_PATH)
	assert_false(source.is_empty())
	assert_false(source.contains("get_editor_interface()"))
	assert_true(source.contains("var editor := EditorInterface"))
	assert_true(source.contains("built.get(\"ok\", false)"))
	assert_true(source.contains("\"error\", &\"build_failed\")"))


func test_preview_sources_never_save_pack_or_mutate_project_settings() -> void:
	if _factory() == null:
		return
	for path in [FACTORY_PATH, CONTROLLER_PATH, BUILDER_PATH]:
		var source := FileAccess.get_file_as_string(path)
		assert_false(source.is_empty(), path)
		for forbidden in [
			"PackedScene.pack", "ResourceSaver.save", "save_scene",
			"ProjectSettings.set_setting", "change_scene_to",
		]:
			assert_false(source.contains(forbidden), "%s: %s" % [path, forbidden])
