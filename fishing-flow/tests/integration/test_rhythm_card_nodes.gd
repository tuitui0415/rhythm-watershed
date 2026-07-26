extends GutTest

const RhythmCardView3DScript = preload("res://scripts/presentation/rhythm_card_view_3d.gd")
const RhythmCardRail3DScript = preload("res://scripts/presentation/rhythm_card_rail_3d.gd")
const FishingBeatPresenterScript = preload("res://scripts/presentation/fishing_beat_presenter.gd")


func make_card_scene(has_usable_color_material := true) -> PackedScene:
	var card := RhythmCardView3DScript.new()
	card.name = "Card"
	var animated := Node3D.new()
	animated.name = "Animated"
	card.add_child(animated)
	animated.owner = card
	for child_name in ["Rest", "Tap", "Double", "Triple", "Hold", "HoldFill"]:
		var child := Node3D.new()
		child.name = child_name
		animated.add_child(child)
		child.owner = card
	var panel := MeshInstance3D.new()
	panel.name = "Panel"
	panel.mesh = QuadMesh.new()
	if has_usable_color_material:
		panel.material_override = StandardMaterial3D.new()
	else:
		panel.material_override = ShaderMaterial.new()
	animated.add_child(panel)
	panel.owner = card
	card.animated_root_path = ^"Animated"
	card.rest_visual_path = ^"Animated/Rest"
	card.tap_visual_path = ^"Animated/Tap"
	card.double_visual_path = ^"Animated/Double"
	card.triple_visual_path = ^"Animated/Triple"
	card.hold_visual_path = ^"Animated/Hold"
	card.hold_fill_path = ^"Animated/HoldFill"
	card.color_target_paths = [^"Animated/Panel"]
	var packed := PackedScene.new()
	assert_eq(packed.pack(card), OK)
	card.free()
	return packed


func make_broken_card_scene() -> PackedScene:
	var card := RhythmCardView3DScript.new()
	card.name = "BrokenCard"
	card.animated_root_path = ^"Missing"
	var packed := PackedScene.new()
	assert_eq(packed.pack(card), OK)
	card.free()
	return packed


func _four_card_rail() -> Node:
	var rail := RhythmCardRail3DScript.new()
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	rail.card_scene = make_card_scene()
	add_child_autofree(rail)
	assert_true(rail.show_cards([&"tap", &"tap", &"tap", &"tap"]))
	return rail


func test_change_preview_shakes_outer_root_and_survives_inner_hit_feedback() -> void:
	var rail := _four_card_rail()
	var selected: Node3D = rail.card_at(1)
	var untouched: Node3D = rail.card_at(0)
	var selected_base_position := selected.position
	var selected_base_rotation := selected.rotation
	var untouched_base_position := untouched.position
	var preview: Variant = selected.call(&"play_change_preview")
	assert_not_null(preview)
	if preview == null:
		return
	preview.custom_step(0.05)
	assert_ne(selected.position, selected_base_position)
	assert_ne(selected.rotation.z, selected_base_rotation.z)
	assert_eq(untouched.position, untouched_base_position)
	selected.call(&"play_hit", true)
	assert_true(preview.custom_step(0.05))
	assert_ne(selected.position, selected_base_position)
	selected.call(&"play_confirm", &"good")
	assert_true(preview.custom_step(0.05))
	assert_ne(selected.position, selected_base_position)
	preview.custom_step(1.0)
	assert_eq(selected.position, selected_base_position)
	assert_eq(selected.rotation, selected_base_rotation)
	assert_eq(untouched.position, untouched_base_position)

	var restarted: Variant = selected.call(&"play_change_preview")
	assert_not_null(restarted)
	if restarted == null:
		return
	restarted.custom_step(0.05)
	var replacement: Variant = selected.call(&"play_change_preview")
	assert_not_null(replacement)
	if replacement == null:
		return
	replacement.custom_step(1.0)
	assert_eq(selected.position, selected_base_position)
	assert_eq(selected.rotation, selected_base_rotation)


func test_change_preview_command_uses_supplied_duration_and_invalid_tuning_warns() -> void:
	var rail := _four_card_rail()
	var selected: Variant = rail.card_at(2)
	var base_position: Vector3 = selected.position
	var base_rotation: Vector3 = selected.rotation
	rail.apply_commands([{"type": &"change_preview", "indices": [2],
		"duration_seconds": 0.5}])
	var preview: Tween = selected._change_preview_tween
	assert_not_null(preview)
	if preview == null:
		return
	var finished := {"value": false}
	preview.finished.connect(func() -> void: finished.value = true)
	preview.custom_step(0.20)
	assert_false(finished.value)
	assert_ne(selected.position, base_position)
	assert_ne(selected.rotation, base_rotation)
	preview.custom_step(0.301)
	assert_true(finished.value)
	assert_eq(selected.position, base_position)
	assert_eq(selected.rotation, base_rotation)

	selected.change_preview_offset = 0.0
	var warnings := "\n".join(selected._get_configuration_warnings())
	assert_string_contains(warnings,
		"Use positive change-preview offset, rotation, cycles, and fallback duration.")


func test_rail_builds_six_cards_and_routes_commands() -> void:
	var rail := RhythmCardRail3DScript.new()
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	rail.card_scene = make_card_scene()
	add_child_autofree(rail)
	assert_true(rail.show_cards([&"tap", &"double", &"triple", &"hold", &"rest", &"tap"]))
	assert_eq(rail.card_count(), 6)
	rail.apply_commands([
		{"type": &"anticipate", "card_index": 1},
		{"type": &"subdivision", "card_index": 2, "subdivision_index": 1, "subdivision_count": 3},
		{"type": &"hold_progress", "card_index": 3, "ratio": 0.5},
		{"type": &"confirm", "card_index": 4, "grade": &"miss"},
	])
	assert_eq(rail.card_at(1).last_animation, &"anticipate")
	assert_eq(rail.card_at(2).last_animation, &"subdivision")
	assert_almost_eq(rail.card_at(3).hold_progress, 0.5, 0.001)
	assert_eq(rail.card_at(4).last_animation, &"confirm_miss")
	assert_ne(cursor.position.x, rail.card_at(1).position.x)
	assert_null(rail._cursor_tween)
	rail.apply_commands([{"type": &"beat", "absolute_beat": 1,
		"card_index": 1, "is_downbeat": false}])
	assert_not_null(rail._cursor_tween)
	rail.apply_commands([{"type": &"cursor_to", "card_index": 0}])
	assert_not_null(rail._cursor_tween)

	rail.apply_commands([{"type": &"cards_changed", "cards": [&"rest", &"tap", &"hold"]}])
	assert_eq(rail.last_transition, &"replace")
	assert_eq(rail.card_count(), 3)


func test_prebeat_anticipation_is_observable_before_the_real_card_beat_arrives() -> void:
	var rail := RhythmCardRail3DScript.new()
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	rail.card_scene = make_card_scene()
	add_child_autofree(rail)
	assert_true(rail.show_cards([&"tap", &"tap"]))
	var presenter := FishingBeatPresenterScript.new()
	var prebeat := {
		"ok": true, "state": &"waiting", "absolute_beat": 7, "segment_start_beat": 8,
		"beat_progress": 0.999, "card_index": 0, "cards": [&"tap", &"tap"],
	}
	rail.apply_commands(presenter.build_commands(prebeat, {"rhythm": {}}))
	assert_eq(rail.card_at(0).last_animation, &"anticipate")
	assert_not_null(rail.card_at(0)._motion_tween)
	var target := {
		"ok": true, "state": &"waiting", "absolute_beat": 8, "segment_start_beat": 8,
		"beat_progress": 0.0, "card_index": 0, "cards": [&"tap", &"tap"],
	}
	var target_commands := presenter.build_commands(target, {"rhythm": {}})
	assert_false(target_commands.has({"type": &"anticipate", "card_index": 0}))
	rail.apply_commands(target_commands)
	assert_eq(rail.card_at(0).last_animation, &"beat")


func test_empty_cards_changed_clears_the_rail_without_an_invalid_layout() -> void:
	var rail := RhythmCardRail3DScript.new()
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	rail.card_scene = make_card_scene()
	add_child_autofree(rail)
	assert_true(rail.show_cards([&"tap", &"hold"]))
	rail.apply_commands([{"type": &"cards_changed", "cards": [&"double", &"hold"]}])
	rail.apply_commands([{"type": &"cards_changed", "cards": []}])
	assert_eq(rail.card_count(), 0)
	assert_eq(rail.last_transition, &"clear")
	for child in rail.get_children():
		if child is RhythmCardView3DScript:
			assert_true(child.is_queued_for_deletion())


func test_card_configuration_rejects_missing_wiring_without_mutating_state() -> void:
	var card := RhythmCardView3DScript.new()
	card.card_index = 7
	card.card_type = &"tap"
	add_child_autofree(card)
	assert_false(card.configure(&"hold", 2))
	assert_eq(card.card_index, 7)
	assert_eq(card.card_type, &"tap")
	assert_true("Assign a valid animated_root_path." in card._get_configuration_warnings())


func test_rail_rejects_invalid_template_without_replacing_current_cards() -> void:
	var rail := RhythmCardRail3DScript.new()
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	rail.card_scene = make_card_scene()
	add_child_autofree(rail)
	assert_true(rail.show_cards([&"tap", &"hold", &"rest"]))
	var first_card := rail.card_at(0)
	rail.card_scene = make_broken_card_scene()
	assert_false(rail.show_cards([&"double", &"triple"]))
	assert_eq(rail.card_count(), 3)
	assert_eq(rail.card_at(0), first_card)
	rail.card_scene = make_card_scene(false)
	assert_false(rail.show_cards([&"tap"]))
	assert_eq(rail.card_count(), 3)
	assert_eq(rail.card_at(0), first_card)


func test_unknown_commands_and_indices_are_ignored() -> void:
	var rail := RhythmCardRail3DScript.new()
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	rail.add_child(cursor)
	rail.cursor_path = ^"Cursor"
	rail.card_scene = make_card_scene()
	add_child_autofree(rail)
	assert_true(rail.show_cards([&"tap"]))
	rail.apply_commands([
		{"type": &"unexpected", "card_index": 0},
		{"type": &"confirm", "card_index": 5, "grade": &"perfect"},
		{"type": &"hold_progress", "card_index": -1, "ratio": 1.0},
	])
	assert_eq(rail.card_at(0).last_animation, &"")
