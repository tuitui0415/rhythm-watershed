extends GutTest


func test_project_targets_godot_4_7_forward_plus() -> void:
	var features: PackedStringArray = ProjectSettings.get_setting("application/config/features")
	assert_has(features, "4.7")
	assert_has(features, "Forward Plus")


func test_project_identity_and_window_stretch_are_stable() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "节奏流域")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand")


func test_release_export_identity_is_stable() -> void:
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_ne(presets, "")
	assert_string_contains(presets, "../builds/windows/rhythm_watershed.exe")
	assert_string_contains(presets, "../builds/macos/rhythm-watershed-macos-universal.zip")
	assert_string_contains(presets, "com.tuitui0415.rhythmwatershed")


func test_playable_demo_root_is_main_scene() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"),
		"res://scenes/demo_game.tscn")
	assert_true(ResourceLoader.exists("res://scenes/fishing_world_slice.tscn"))


func test_space_is_the_only_default_rhythm_key() -> void:
	var events := InputMap.action_get_events(&"fishing_action")
	assert_eq(events.size(), 1)
	if events.size() == 1:
		assert_true(events[0] is InputEventKey)
		if events[0] is InputEventKey:
			assert_eq((events[0] as InputEventKey).physical_keycode, KEY_SPACE)
