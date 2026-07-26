extends GutTest

const Defaults = preload("res://scripts/editor/fishing_input_map_defaults.gd")
const Factory = preload("res://scripts/editor/fishing_world_slice_tree_factory.gd")

const ACTIONS: Array[StringName] = [
	&"fishing_action", &"canoe_forward", &"canoe_reverse",
	&"canoe_turn_left", &"canoe_turn_right",
]

var _original_actions: Dictionary = {}
var _original_input_settings: Dictionary = {}


func before_each() -> void:
	_original_actions.clear()
	_original_input_settings.clear()
	for action in ACTIONS:
		var setting_name := "input/%s" % action
		_original_actions[action] = {
			"existed": InputMap.has_action(action),
			"events": InputMap.action_get_events(action).duplicate(true) if InputMap.has_action(action) else [],
		}
		_original_input_settings[action] = {
			"existed": ProjectSettings.has_setting(setting_name),
			"value": ProjectSettings.get_setting(setting_name, {}).duplicate(true),
		}


func after_each() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		var original: Dictionary = _original_actions[action]
		if original.existed:
			InputMap.add_action(action)
			for event in original.events:
				InputMap.action_add_event(action, event)
		var setting_name := "input/%s" % action
		var original_setting: Dictionary = _original_input_settings[action]
		if original_setting.existed:
			ProjectSettings.set_setting(setting_name, original_setting.value)
		else:
			ProjectSettings.set_setting(setting_name, null)


func test_tree_is_configured_without_saving_a_scene() -> void:
	var built: Dictionary = Factory.build()
	assert_true(built.ok)
	if not built.ok:
		return
	var root: Node = built.root
	add_child_autofree(root)
	assert_eq(root.scene_file_path, "")
	for path in ["World/LakeZone", "World/RiverZone", "Canoe",
			"Canoe/CameraRig/Camera3D", "Fishing/CardRail", "Fishing/TensionMeter"]:
		assert_not_null(root.get_node_or_null(path), path)
	for node in built.critical_nodes:
		assert_eq(node._get_configuration_warnings(), PackedStringArray(), node.name)
	var follower := root.get_node("Canoe/CameraRig/FishingViewFollower") as RemoteTransform3D
	assert_not_null(follower)
	if follower != null:
		assert_eq(follower.get_node_or_null(follower.remote_path), root.get_node("Fishing"))
	var lake_zone := root.get_node("World/LakeZone")
	var river_zone := root.get_node("World/RiverZone")
	assert_eq(lake_zone.profile.bpm, 30)
	assert_eq(river_zone.profile.bpm, 50)
	for zone in [lake_zone, river_zone]:
		assert_eq(zone.profile.beats_per_segment, 4)
		assert_eq(zone.profile.min_wait_us, 10_000_000)
		assert_eq(zone.profile.max_wait_us, 25_000_000)
	assert_eq(river_zone.profile.waiting_card, &"tap")
	var unsafe_profile = lake_zone.profile.duplicate(true)
	unsafe_profile.beats_per_segment = 2
	assert_eq(unsafe_profile.validate(),
		{"ok": false, "error": &"unsafe_mutation_segment_length"})
	assert_true(root.get_node("Fishing/Presenter").external_world_beat_audio)
	assert_false(root.get_node("World/Float").visible)
	assert_false(root.get_node("Fishing/Line").visible)
	var hands := root.get_node("Fishing/Hands") as Node3D
	assert_eq(hands.scale, Vector3.ONE * 0.65)
	assert_almost_eq(hands.position.y, -0.78, 0.0001)
	var rail := root.get_node("Fishing/CardRail") as RhythmCardRail3D
	assert_true(rail.show_cards([&"tap", &"tap", &"tap", &"tap"]))
	var panel := rail.card_at(0).get_node("Animated/Panel") as MeshInstance3D
	var panel_material := panel.material_override as StandardMaterial3D
	assert_eq(panel_material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
	assert_eq(panel_material.depth_draw_mode, BaseMaterial3D.DEPTH_DRAW_ALWAYS)
	assert_almost_eq(panel_material.albedo_color.a, 0.42, 0.001)
	assert_ne(river_zone.profile.wave_speed, root.get_node("World/LakeZone").profile.wave_speed)
	var ambience := root.get_node("World/Ambience") as AudioStreamPlayer
	assert_not_null(ambience.stream)
	assert_true(ambience.autoplay)
	assert_not_null(load("res://shaders/stylized_water.gdshader"))


func test_packed_world_scene_matches_generated_pacing() -> void:
	var packed := load("res://scenes/fishing_world_slice.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var instance := packed.instantiate()
	add_child_autofree(instance)
	var lake := instance.get_node("World/LakeZone")
	var river := instance.get_node("World/RiverZone")
	assert_eq([lake.profile.bpm, river.profile.bpm], [30, 50])
	assert_eq([lake.profile.min_wait_us, lake.profile.max_wait_us],
		[10_000_000, 25_000_000])
	assert_eq([river.profile.min_wait_us, river.profile.max_wait_us],
		[10_000_000, 25_000_000])
	var content: Node = instance.get_node(^"Runtime/Content")
	var fish_catalog: Dictionary = content.catalog()
	assert_eq(fish_catalog.keys(), [
		&"catfish", &"crucian_carp", &"snakehead", &"stream_trout",
	])
	for zone in [lake, river]:
		for fish_id in zone.profile.fish_weights:
			assert_true(fish_catalog.has(fish_id),
				"%s must generate a warehouse-supported fish" % fish_id)
	assert_false(fish_catalog.has(&"fixture_carp"),
		"The playable world must not emit the obsolete test fish.")


func test_packed_world_scene_wires_species_catch_result_presentation() -> void:
	var packed := load("res://scenes/fishing_world_slice.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var root := packed.instantiate()
	var result_presenter := root.get_node_or_null(
		^"Fishing/Caught/ResultPresenter")
	var model_host := root.get_node_or_null(^"Fishing/Caught/ModelHost")
	assert_not_null(result_presenter)
	assert_not_null(model_host)
	assert_true(root.has_node(^"Fishing/Caught/ModelHost/ModelContainer"))
	assert_true(root.has_node(^"Fishing/Caught/Weight"))
	assert_true(root.has_node(^"Fishing/Caught/Price"))
	var price_label := root.get_node(^"Fishing/Caught/Price") as Label3D
	assert_true(price_label.no_depth_test,
		"The caught price must remain legible over the water surface.")
	assert_gte(price_label.render_priority, 10,
		"The caught price must render after transparent water.")
	assert_false((root.get_node(^"Fishing/Caught/Burst")
		as MeshInstance3D).visible,
		"The legacy result sphere must not cover the caught fish model.")
	if result_presenter != null:
		assert_eq(result_presenter._get_configuration_warnings(),
			PackedStringArray())
	if model_host != null:
		assert_eq(model_host._get_configuration_warnings(),
			PackedStringArray())
	var presenter: Node = root.get_node(^"Fishing/Presenter")
	assert_eq(presenter.caught_result_presenter_path,
		^"../Caught/ResultPresenter")
	assert_eq(presenter._get_configuration_warnings(), PackedStringArray())
	root.free()


func test_packed_world_rods_are_first_mouse_ray_hits() -> void:
	var packed := load("res://scenes/fishing_world_slice.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var root := packed.instantiate() as Node3D
	for path in [
		^"Canoe/Rods/Steady",
		^"Canoe/Rods/Responsive",
	]:
		var authored_rod: Area3D = root.get_node(path)
		assert_eq((authored_rod.get_node(^"Visual") as Node3D).position,
			Vector3.ZERO,
			"%s must keep an unraised authored baseline" % path)
	add_child_autofree(root)
	await get_tree().physics_frame
	var camera: Camera3D = root.get_node(^"Canoe/CameraRig/Camera3D")
	for path in [
		^"Canoe/Rods/Steady",
		^"Canoe/Rods/Responsive",
	]:
		var rod: Area3D = root.get_node(path)
		var shape: CollisionShape3D = rod.get_node(^"CollisionShape3D")
		var target_position := shape.global_position
		var direction := camera.global_position.direction_to(target_position)
		var query := PhysicsRayQueryParameters3D.create(
			camera.global_position,
			target_position + direction * 0.25)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
		assert_false(hit.is_empty(), String(path))
		assert_eq(hit.get("collider"), rod,
			"%s must own its playable camera ray" % path)


func test_input_defaults_are_idempotent_and_preserve_existing_events() -> void:
	var preserved := InputEventKey.new()
	preserved.physical_keycode = KEY_Q
	if not InputMap.has_action(&"canoe_forward"):
		InputMap.add_action(&"canoe_forward")
	InputMap.action_add_event(&"canoe_forward", preserved)
	var first: Dictionary = Defaults.ensure_defaults(false)
	var second: Dictionary = Defaults.ensure_defaults(false)
	assert_true(first.ok)
	assert_true(second.ok)
	assert_true(InputMap.action_has_event(&"canoe_forward", preserved))
	assert_eq(Defaults.count_default_event(&"fishing_action"), 1)
	var fishing_events: Array[InputEvent] = []
	fishing_events.assign(InputMap.action_get_events(&"fishing_action"))
	assert_true(fishing_events.any(func(event: InputEvent) -> bool:
		return event is InputEventKey and event.physical_keycode == KEY_SPACE))
	for action in [&"canoe_forward", &"canoe_reverse", &"canoe_turn_left", &"canoe_turn_right"]:
		assert_eq(Defaults.count_default_event(action), 1, action)


func test_input_defaults_populate_serializable_project_settings() -> void:
	var result: Dictionary = Defaults.ensure_defaults(false)
	assert_true(result.ok)
	for action in ACTIONS:
		var setting_name := "input/%s" % action
		assert_true(ProjectSettings.has_setting(setting_name), action)
		var stored: Dictionary = ProjectSettings.get_setting(setting_name, {})
		assert_true(stored.has("events"), action)
		assert_eq((stored.get("events", []) as Array).size(),
			InputMap.action_get_events(action).size(), action)


func test_editor_entry_contains_no_scene_save_or_pack_calls() -> void:
	var source := FileAccess.get_file_as_string(
		"res://scripts/editor/fishing_world_slice_builder.gd")
	assert_false(source.is_empty())
	for forbidden in ["PackedScene.pack", "ResourceSaver.save", "EditorInterface.save_scene",
			"save_scene_as"]:
		assert_false(source.contains(forbidden), forbidden)
