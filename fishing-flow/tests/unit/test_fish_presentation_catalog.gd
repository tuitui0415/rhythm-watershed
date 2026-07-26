extends GutTest

const CATALOG_PATH := "res://data/demo_fish_presentation_catalog.tres"
const SCRIPT_PATH := "res://scripts/content/fish_presentation_catalog.gd"


func _catalog() -> Resource:
	if not ResourceLoader.exists(SCRIPT_PATH):
		assert_true(false, "FishPresentationCatalog script must exist")
		return null
	if not ResourceLoader.exists(CATALOG_PATH):
		assert_true(false, "Demo presentation catalog must exist")
		return null
	return load(CATALOG_PATH)


func test_demo_catalog_has_the_four_complete_replaceable_profiles() -> void:
	var catalog := _catalog()
	if catalog == null:
		return
	assert_eq(catalog.validate(), {"ok": true})
	assert_eq(catalog.fish_ids(),
		[&"catfish", &"crucian_carp", &"snakehead", &"stream_trout"])
	for fish_id in catalog.fish_ids():
		var result: Dictionary = catalog.profile(fish_id)
		assert_true(result.ok)
		var profile: Dictionary = result.value
		assert_eq(profile.fish_id, fish_id)
		assert_true(profile.shape in [&"carp", &"catfish", &"trout", &"snakehead"])
		assert_true(profile.model_scale > 0.0)
		assert_true(profile.display_scale > 0.0)
		assert_true(profile.primary_color is Color)
		assert_true(profile.secondary_color is Color)
		assert_true(profile.accent_color is Color)
		assert_true(profile.eye_color is Color)
		assert_true(profile.silhouette_color is Color)
		assert_true(profile.replacement_scene == null
			or profile.replacement_scene is PackedScene)


func test_profile_returns_a_deep_copy_and_unknown_ids_are_stable() -> void:
	var catalog := _catalog()
	if catalog == null:
		return
	var first: Dictionary = catalog.profile(&"catfish")
	first.value.primary_color = Color.RED
	first.value.icon_offset.x = 99.0
	var second: Dictionary = catalog.profile(&"catfish")
	assert_ne(second.value.primary_color, Color.RED)
	assert_ne(second.value.icon_offset.x, 99.0)
	assert_eq(catalog.profile(&"missing"), {"ok": false, "error": &"unknown_fish_id"})


func test_validation_rejects_duplicate_invalid_and_incomplete_records() -> void:
	var catalog := _catalog()
	if catalog == null:
		return
	var duplicate_catalog := catalog.duplicate(true)
	duplicate_catalog.fish_records.append(
		duplicate_catalog.fish_records[0].duplicate(true))
	assert_eq(duplicate_catalog.validate(),
		{"ok": false, "error": &"duplicate_fish_id"})

	var invalid_shape := catalog.duplicate(true)
	invalid_shape.fish_records[0]["shape"] = &"eel"
	assert_eq(invalid_shape.validate(), {"ok": false, "error": &"unsupported_shape"})

	var invalid_scale := catalog.duplicate(true)
	invalid_scale.fish_records[0]["model_scale"] = 0.0
	assert_eq(invalid_scale.validate(), {"ok": false, "error": &"invalid_model_scale"})

	var incomplete := catalog.duplicate(true)
	incomplete.fish_records.pop_back()
	assert_eq(incomplete.validate(), {"ok": false, "error": &"incomplete_demo_coverage"})
