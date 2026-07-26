extends GutTest

const TemporaryCatchStoreScript = preload("res://scripts/application/temporary_catch_store.gd")


func _action_event(pressed: bool, action: StringName = &"fishing_action") -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func test_scene_contract_and_hooked_cue_are_presentation_only() -> void:
	var packed_scene: PackedScene = load("res://scenes/fishing_flow_graybox.tscn")
	assert_not_null(packed_scene)
	var scene: Variant = packed_scene.instantiate()
	add_child_autofree(scene)
	for path in ["Canoe", "Water", "Rod", "Float", "CardRow", "PlayerStamina", "FishStamina", "HookedCue"]:
		assert_not_null(scene.get_node(path), path)
	assert_not_null(scene.flow)
	var snapshot: Dictionary = scene.flow.public_snapshot()
	var player_scale: Vector3 = (scene.get_node("PlayerStamina") as Node3D).scale
	scene.apply_events([
		{"type": &"struggle_started", "shake_all": true},
		{"type": &"cards_will_change", "indices": [1], "next_cards": [&"tap", &"hold", &"tap", &"tap"]},
		{"type": &"stamina_changed", "player_stamina": 25.0, "fish_stamina": 75.0},
		{"type": &"hooked"},
		{"type": &"fish_revealed", "fish_id": &"fixture_carp"},
	])
	assert_true(scene.struggle_active)
	assert_eq(scene.presentation_card_types, [&"tap", &"hold", &"tap", &"tap"])
	assert_ne(scene.get_node("PlayerStamina").scale, player_scale)
	assert_true(scene.get_node("HookedCue").visible)
	assert_true(scene.reveal_active)
	assert_eq(scene.flow.public_snapshot(), snapshot)


func test_hooked_cue_timer_uses_presentation_duration_without_changing_domain_cue() -> void:
	var scene: Variant = (load("res://scenes/fishing_flow_graybox.tscn") as PackedScene).instantiate()
	scene.hooked_cue_duration_s = 0.2
	add_child_autofree(scene)
	var timer := scene.get_node("HookedCueTimer") as Timer
	scene.apply_events([{"type": &"hooked"}])
	assert_true(scene.get_node("HookedCue").visible)
	assert_false(timer.is_stopped())
	assert_eq(timer.wait_time, 0.2)
	assert_eq(scene.flow._settings.hooked_cue_us, 750_000)
	scene._on_hooked_cue_timer_timeout()
	assert_false(scene.get_node("HookedCue").visible)


func test_changed_card_and_stamina_colors_do_not_overwrite_shared_peers() -> void:
	var scene: Variant = (load("res://scenes/fishing_flow_graybox.tscn") as PackedScene).instantiate()
	add_child_autofree(scene)
	var card_row := scene.get_node("CardRow") as Node3D
	scene.apply_events([{"type": &"cards_will_change", "indices": [1], "next_cards": [&"tap", &"hold", &"tap", &"tap"]}])
	assert_eq((card_row.get_node("Card0") as MeshInstance3D).material_override.albedo_color, scene.card_color)
	assert_eq((card_row.get_node("Card1") as MeshInstance3D).material_override.albedo_color, scene.changed_card_color)
	assert_eq((card_row.get_node("Card2") as MeshInstance3D).material_override.albedo_color, scene.card_color)
	assert_eq((scene.get_node("PlayerStamina") as MeshInstance3D).material_override.albedo_color, scene.player_stamina_color)
	assert_eq((scene.get_node("FishStamina") as MeshInstance3D).material_override.albedo_color, scene.fish_stamina_color)


func test_fishing_action_edges_are_timestamped_and_unrelated_actions_are_ignored() -> void:
	var scene: Variant = (load("res://scenes/fishing_flow_graybox.tscn") as PackedScene).instantiate()
	add_child_autofree(scene)
	scene.restart_fixture_for_test(0)
	scene.set_time_for_test(2_000_000)
	scene._unhandled_input(_action_event(true))
	scene.set_time_for_test(2_000_100)
	scene._unhandled_input(_action_event(true, &"ui_accept"))
	scene.set_time_for_test(2_000_200)
	scene._unhandled_input(_action_event(false))
	assert_eq(scene.flow._raw_inputs.size(), 2)
	assert_eq(scene.flow._raw_inputs[0].timestamp_us, 2_000_000)
	assert_eq(scene.flow._raw_inputs[0].edge, &"press")
	assert_eq(scene.flow._raw_inputs[1].timestamp_us, 2_000_200)
	assert_eq(scene.flow._raw_inputs[1].edge, &"release")


func test_application_focus_freezes_wait_and_resumes_with_count_in_once() -> void:
	var scene: Variant = (load("res://scenes/fishing_flow_graybox.tscn") as PackedScene).instantiate()
	add_child_autofree(scene)
	scene.restart_fixture_for_test(0)
	assert_eq(scene.flow.advance_to(2_000_000).state, &"casting")
	for event in [
		[2_000_000, true], [3_000_000, false],
		[4_000_000, true], [4_010_000, false],
		[5_000_000, true], [5_010_000, false],
	]:
		scene.set_time_for_test(event[0])
		scene._unhandled_input(_action_event(event[1]))
	assert_eq(scene.flow.advance_to(6_000_000).state, &"transition_to_wait")
	assert_eq(scene.flow.advance_to(8_000_000).state, &"waiting")
	scene.set_time_for_test(8_500_000)
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(scene._application_focus_paused)
	assert_eq(scene.flow._core.get_state(), &"paused")
	var before: Dictionary = scene.flow.public_snapshot()
	scene.set_time_for_test(100_000_000)
	scene._process(0.0)
	assert_true(scene.flow.advance_to(100_000_000).ok)
	assert_eq(scene.flow.public_snapshot(), before)
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_false(scene._application_focus_paused)
	assert_eq(scene.flow._core.get_state(), &"running")
	assert_true(scene.flow._core._in_count_in)


func test_store_deep_copies_success_and_adapter_ignores_empty_outputs() -> void:
	var store: Variant = TemporaryCatchStoreScript.new()
	assert_false(store.accept({}))
	assert_eq(store.count(), 0)
	var result := {"fish_id": &"fixture_carp", "nested": {"weight": 3.0}}
	assert_true(store.accept(result))
	result.nested.weight = 99.0
	assert_eq(store.count(), 1)
	assert_eq(store.snapshots()[0].nested.weight, 3.0)

	var scene: Variant = (load("res://scenes/fishing_flow_graybox.tscn") as PackedScene).instantiate()
	add_child_autofree(scene)
	scene.apply_advance({"events": [{"type": &"line_recalled", "outcome": &"recalled"}], "catch_result": {}})
	scene.apply_advance({"events": [{"type": &"fish_escaped", "outcome": &"escaped"}], "catch_result": {}})
	assert_eq(scene.catch_store.count(), 0)
	scene.apply_advance({"events": [{"type": &"fish_revealed", "fish_id": &"fixture_carp"}], "catch_result": {"fish_id": &"fixture_carp"}})
	assert_eq(scene.catch_store.count(), 1)
