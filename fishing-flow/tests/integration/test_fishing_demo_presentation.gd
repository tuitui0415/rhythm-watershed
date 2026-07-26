extends GutTest

const FishingDemoFixtureScript = preload("res://scripts/presentation/fishing_demo_fixture.gd")
const FishingDemoPresenterScript = preload("res://scripts/presentation/fishing_demo_presenter.gd")
const FishingDemoLoopScript = preload("res://scripts/presentation/fishing_demo_loop.gd")
const FishingFlowScript = preload("res://scripts/fishing/fishing_flow.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmCardRail3DScript = preload("res://scripts/presentation/rhythm_card_rail_3d.gd")
const RhythmCardView3DScript = preload("res://scripts/presentation/rhythm_card_view_3d.gd")


class FakeRail extends Node:
	var commands: Array = []

	func apply_commands(value: Array) -> void:
		commands = value.duplicate(true)


class FakeAudio extends Node:
	var commands: Array = []
	var events: Array = []
	var input_messages: Array[Dictionary] = []
	var advance_times: Array[int] = []
	var reset_calls := 0
	var hold_audio_active := false

	func apply_commands(value: Array) -> void:
		commands = value.duplicate(true)

	func apply_events(value: Array) -> void:
		events = value.duplicate(true)

	func apply_player_input(value: Dictionary) -> void:
		input_messages.append(value)
		hold_audio_active = value.get("edge", &"") == &"press" and value.get("card_type", &"") == &"hold"

	func advance_input_audio(now_us: int) -> void:
		advance_times.append(now_us)

	func reset_input_audio() -> void:
		reset_calls += 1
		hold_audio_active = false


class FakeTensionMeter extends Node3D:
	var ratios: Array = []
	var events: Array[Dictionary] = []

	func set_ratios(player_ratio: float, fish_ratio: float) -> void:
		ratios = [player_ratio, fish_ratio]

	func apply_stamina_event(event: Dictionary) -> void:
		events.append(event.duplicate(true))


class FakeFirstPersonRig extends Node3D:
	var events: Array[Dictionary] = []

	func apply_event(event: Dictionary) -> void:
		events.append(event.duplicate(true))


class FakeCaughtResultPresenter extends Node:
	var catches: Array[Dictionary] = []

	func present(catch_result: Dictionary) -> Dictionary:
		catches.append(catch_result.duplicate(true))
		return {"ok": true}


class PartialAudio extends Node:
	var commands: Array = []

	func apply_commands(value: Array) -> void:
		commands = value.duplicate(true)


class RecordingPresenter extends Node:
	var reset_calls := 0
	var presents: Array[Dictionary] = []

	func reset() -> void:
		reset_calls += 1

	func present(advanced: Dictionary, timing: Dictionary, public_snapshot: Dictionary) -> Array[Dictionary]:
		presents.append({"advanced": advanced.duplicate(true), "timing": timing.duplicate(true),
			"public": public_snapshot.duplicate(true)})
		return []


class PresentOnly extends Node:
	func present(_advanced: Dictionary, _timing: Dictionary, _public_snapshot: Dictionary) -> Array:
		return []


class ResetOnly extends Node:
	func reset() -> void:
		pass


class CapturingPresenter extends FishingDemoPresenter:
	var wiring_errors: Array[String] = []
	var wiring_warnings: Array[String] = []

	func _emit_wiring_error(message: String) -> void:
		wiring_errors.append(message)

	func _emit_wiring_warning(message: String) -> void:
		wiring_warnings.append(message)


class CapturingLoop extends FishingDemoLoop:
	var wiring_errors: Array[String] = []

	func _emit_wiring_error(message: String) -> void:
		wiring_errors.append(message)


class FakeFlow extends RefCounted:
	var pause_calls := 0
	var resume_calls := 0
	var queued: Array = []
	var pause_ok := true
	var resume_ok := true
	var pause_result: Dictionary = {"ok": true, "events": [], "rhythm": {}, "catch_result": {}}

	func get_state() -> StringName:
		return &"waiting"

	func pause(_now_us: int, _reset_pressed: bool) -> Dictionary:
		pause_calls += 1
		return pause_result.duplicate(true) if pause_ok else {"ok": false, "error": &"pause_failed"}

	func resume(_now_us: int, _reset_pressed: bool) -> Dictionary:
		resume_calls += 1
		return {"ok": true} if resume_ok else {"ok": false, "error": &"resume_failed"}

	func queue_input(event: RefCounted) -> Dictionary:
		queued.append(event)
		return {"ok": true, "accepted": true}

	func timing_snapshot(_now_us: int) -> Dictionary:
		return {"ok": true, "state": &"waiting", "cards": [&"tap"], "absolute_beat": 7,
			"card_index": 0, "beat_progress": 0.25, "is_boundary": false, "beat_us": 1_000_000}

	func public_snapshot() -> Dictionary:
		return {"state": &"waiting", "player_stamina_ratio": 0.5, "fish_stamina_ratio": 0.75}


class MinimalFailingFlow extends RefCounted:
	var pause_calls := 0
	var resume_calls := 0

	func pause(_now_us: int, _reset_pressed: bool) -> Dictionary:
		pause_calls += 1
		return {"ok": false, "error": &"pause_failed"}

	func resume(_now_us: int, _reset_pressed: bool) -> Dictionary:
		resume_calls += 1
		return {"ok": true}


func _timing(beat_us: int = 1_000_000, state: StringName = &"waiting",
		beat_progress: float = 0.0, is_boundary: bool = true, absolute_beat: int = 4) -> Dictionary:
	return {"ok": true, "state": state, "cards": [&"tap", &"tap", &"tap", &"tap"],
		"absolute_beat": absolute_beat, "card_index": 0, "beat_progress": beat_progress,
		"is_boundary": is_boundary, "beat_us": beat_us}


func _add_presenter_dependencies(root: Node, presenter: Node, use_real_rail := false,
		hooked_initially_visible := false) -> Dictionary:
	var rail: Node
	if use_real_rail:
		rail = RhythmCardRail3DScript.new()
		var cursor := Node3D.new()
		cursor.name = &"Cursor"
		rail.add_child(cursor)
		rail.cursor_path = ^"Cursor"
		rail.card_scene = _make_card_scene()
	else:
		rail = FakeRail.new()
	rail.name = &"Rail"
	root.add_child(rail)
	var audio := FakeAudio.new()
	audio.name = &"Audio"
	root.add_child(audio)
	var hooked := Label3D.new()
	hooked.name = &"Hooked"
	hooked.visible = hooked_initially_visible
	hooked.scale = Vector3.ONE * 0.8
	root.add_child(hooked)
	var player := Node3D.new()
	player.name = &"PlayerStamina"
	root.add_child(player)
	var fish := Node3D.new()
	fish.name = &"FishStamina"
	root.add_child(fish)
	var outcome := Label3D.new()
	outcome.name = &"Outcome"
	outcome.visible = false
	root.add_child(outcome)
	presenter.card_rail_path = NodePath("../Rail")
	presenter.audio_guide_path = NodePath("../Audio")
	presenter.hooked_label_path = NodePath("../Hooked")
	presenter.player_stamina_path = NodePath("../PlayerStamina")
	presenter.fish_stamina_path = NodePath("../FishStamina")
	presenter.outcome_label_path = NodePath("../Outcome")
	return {"rail": rail, "audio": audio, "hooked": hooked, "player": player, "fish": fish,
		"outcome": outcome}


func _configured_presenter(use_real_rail := false, with_optional_stage := false) -> Variant:
	var root := Node.new()
	var presenter: Variant = FishingDemoPresenterScript.new()
	presenter.name = &"Presenter"
	root.add_child(presenter)
	var dependencies := _add_presenter_dependencies(root, presenter, use_real_rail)
	if with_optional_stage:
		var rod := Node3D.new()
		rod.name = &"Rod"
		rod.transform = Transform3D(Basis.from_euler(Vector3(0.1, 0.2, 0.3)), Vector3(1.0, 2.0, 3.0))
		root.add_child(rod)
		var float_node := Node3D.new()
		float_node.name = &"Float"
		float_node.transform = Transform3D(Basis.from_euler(Vector3(0.3, 0.2, 0.1)), Vector3(4.0, 5.0, 6.0))
		float_node.visible = false
		root.add_child(float_node)
		presenter.rod_path = NodePath("../Rod")
		presenter.float_path = NodePath("../Float")
		dependencies["rod"] = rod
		dependencies["float"] = float_node
	add_child_autofree(root)
	presenter.resolve_references()
	return presenter


func test_presenter_accepts_one_tension_meter_without_dual_stamina_bars() -> void:
	var root := Node.new()
	var presenter: Variant = FishingDemoPresenterScript.new()
	presenter.name = &"Presenter"
	root.add_child(presenter)
	_add_presenter_dependencies(root, presenter)
	presenter.player_stamina_path = NodePath()
	presenter.fish_stamina_path = NodePath()
	var meter := FakeTensionMeter.new()
	meter.name = &"Meter"
	root.add_child(meter)
	var rig := FakeFirstPersonRig.new()
	rig.name = &"Rig"
	root.add_child(rig)
	presenter.tension_meter_path = ^"../Meter"
	presenter.first_person_rig_path = ^"../Rig"
	add_child_autofree(root)
	assert_true(presenter.resolve_references())
	var stamina_event := {"type": &"stamina_changed", "player_ratio": 0.75,
		"fish_ratio": 0.5, "player_delta_ratio": 0.0, "fish_delta_ratio": -0.1}
	presenter.present({"events": [stamina_event], "rhythm": {}}, _timing(),
		{"state": &"struggling", "player_stamina_ratio": 0.75, "fish_stamina_ratio": 0.5})
	assert_eq(meter.ratios, [0.75, 0.5])
	assert_eq(meter.events, [stamina_event])
	assert_eq(rig.events, [
		{"type": &"phase_changed", "state": &"waiting"},
		stamina_event,
	])
	var warnings := "\n".join(presenter._get_configuration_warnings())
	assert_false(warnings.contains("player_stamina_path"))
	assert_false(warnings.contains("fish_stamina_path"))


func _configured_loop() -> Variant:
	var root := Node.new()
	var presenter := RecordingPresenter.new()
	presenter.name = &"Presenter"
	root.add_child(presenter)
	var loop: Variant = FishingDemoLoopScript.new()
	loop.name = &"Loop"
	loop.auto_start = false
	loop.presenter_path = NodePath("../Presenter")
	root.add_child(loop)
	add_child_autofree(root)
	loop.resolve_references()
	return loop


func _configured_loop_with_real_presenter(hooked_initially_visible := false) -> Dictionary:
	var root := Node.new()
	var presenter: Variant = FishingDemoPresenterScript.new()
	presenter.name = &"Presenter"
	root.add_child(presenter)
	var dependencies := _add_presenter_dependencies(root, presenter, false, hooked_initially_visible)
	var loop: Variant = FishingDemoLoopScript.new()
	loop.name = &"Loop"
	loop.auto_start = false
	loop.presenter_path = NodePath("../Presenter")
	root.add_child(loop)
	add_child_autofree(root)
	presenter.resolve_references()
	loop.resolve_references()
	return {"loop": loop, "presenter": presenter, "rail": dependencies.rail}


func _attach_outcome_hooks(presenter: FishingDemoPresenter, initially_visible := false) -> Dictionary:
	if not "outcome_label_path" in _property_names(presenter):
		assert_true(false, "FishingDemoPresenter must expose outcome_label_path.")
		return {}
	var root := presenter.get_parent()
	var hooks := {}
	for outcome in [&"caught", &"recalled", &"escaped"]:
		var node := Node3D.new()
		node.name = String(outcome).capitalize()
		node.visible = initially_visible
		root.add_child(node)
		presenter.set("%s_result_path" % outcome, NodePath("../%s" % node.name))
		hooks[outcome] = node
	var existing_label := root.get_node_or_null("Outcome")
	if existing_label != null:
		root.remove_child(existing_label)
		existing_label.free()
	var label := Label3D.new()
	label.name = &"Outcome"
	label.visible = initially_visible
	root.add_child(label)
	presenter.set("outcome_label_path", ^"../Outcome")
	presenter.resolve_references()
	hooks[&"label"] = label
	return hooks


func _make_card_scene() -> PackedScene:
	var card := RhythmCardView3DScript.new()
	card.name = &"Card"
	var animated := Node3D.new()
	animated.name = &"Animated"
	card.add_child(animated)
	animated.owner = card
	for child_name in ["Rest", "Tap", "Double", "Triple", "Hold", "HoldFill"]:
		var child := Node3D.new()
		child.name = child_name
		animated.add_child(child)
		child.owner = card
	var panel := MeshInstance3D.new()
	panel.name = &"Panel"
	panel.mesh = QuadMesh.new()
	panel.material_override = StandardMaterial3D.new()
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


func _action_event(pressed: bool, action: StringName = &"fishing_action") -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _property_names(object: Object) -> PackedStringArray:
	var names := PackedStringArray()
	for property in object.get_property_list():
		names.append(property.name)
	return names


func _queue_fixture_cast(flow: RefCounted) -> void:
	for event in [
		[4_000_000, &"press"], [5_000_000, &"release"],
		[6_000_000, &"press"], [6_010_000, &"release"],
		[7_000_000, &"press"], [7_010_000, &"release"],
	]:
		assert_eq(flow.queue_input(RhythmInputEvent.new(event[0], event[1])),
			{"ok": true, "accepted": true})


func _fixture_flow_at_first_struggle_row(attempt_seed := 42) -> RefCounted:
	var fixture: Dictionary = FishingDemoFixtureScript.build()
	var flow := FishingFlowScript.new(fixture.settings, fixture.catalog)
	assert_eq(flow.begin(0, fixture.environment, fixture.rod, attempt_seed), {"ok": true})
	assert_eq(flow.advance_to(4_000_000).state, &"casting")
	_queue_fixture_cast(flow)
	assert_eq(flow.advance_to(8_000_000).state, &"transition_to_wait")
	assert_eq(flow.advance_to(12_000_000).state, &"waiting")
	assert_eq(flow.advance_to(16_000_000).state, &"transition_to_struggle")
	assert_eq(flow.advance_to(20_000_000).state, &"struggling")
	return flow


func _command_index(commands: Array, type: StringName) -> int:
	for index in commands.size():
		if commands[index].get("type", &"") == type:
			return index
	return -1


func _rail_card_types(rail: Node) -> Array:
	var cards: Array = []
	for index in rail.card_count():
		cards.append(rail.card_at(index).card_type)
	return cards


func test_fixture_has_exact_deterministic_demo_values_and_all_resources_validate() -> void:
	var fixture: Dictionary = FishingDemoFixtureScript.build()
	assert_eq(fixture.keys(), ["environment", "rod", "catalog", "settings"])
	assert_eq(fixture.environment.bpm, 60)
	assert_eq(fixture.environment.beats_per_segment, 4)
	assert_eq(fixture.environment.waiting_card, &"tap")
	assert_eq(fixture.environment.max_wait_us, 4_000_000)
	assert_eq(fixture.rod.cast_pattern, [&"hold", &"rest", &"tap", &"tap"])
	assert_eq(fixture.rod.reel_pattern, [&"tap", &"tap", &"hold", &"rest"])
	assert_true(fixture.catalog.has(&"fixture_carp"))
	assert_eq(fixture.settings.transition_min_beats, 4)
	assert_true(fixture.environment.validate().ok)
	assert_true(fixture.rod.validate().ok)
	assert_true(fixture.catalog[&"fixture_carp"].validate().ok)
	assert_true(fixture.settings.validate().ok)
	var loop_probe: Variant = FishingDemoLoopScript.new()
	loop_probe.auto_start = false
	assert_eq(loop_probe.seed, 42)
	loop_probe.free()


func test_presenter_consumes_copies_without_mutating_domain_values() -> void:
	var presenter: Variant = _configured_presenter()
	var advanced := {"rhythm": {"hit_feedbacks": [], "card_results": []}, "events": [
		{"type": &"struggle_started", "shake_all": true},
		{"type": &"cards_will_change", "indices": [1], "new_card": &"hold",
			"preview_us": 2_000_000, "reveal_us": 2_500_000,
			"activation_us": 4_000_000},
		{"type": &"hooked"}], "catch_result": {}}
	var snapshot := {"state": &"hooked_cue", "player_stamina_ratio": 1.0, "fish_stamina_ratio": 0.75}
	var original_advanced := advanced.duplicate(true)
	var original_snapshot := snapshot.duplicate(true)
	var commands: Array = presenter.present(advanced, _timing(), snapshot)
	assert_eq(advanced, original_advanced)
	assert_eq(snapshot, original_snapshot)
	assert_true(commands.has({"type": &"row_shake"}))
	assert_true(commands.has({"type": &"change_preview", "indices": [1],
		"duration_seconds": 0.5}))
	assert_true(presenter.hooked_label.visible)
	assert_eq((presenter.get_parent().get_node("PlayerStamina") as Node3D).scale.x, 1.0)
	assert_eq((presenter.get_parent().get_node("FishStamina") as Node3D).scale.x, 0.75)
	assert_eq((presenter.get_parent().get_node("Audio") as FakeAudio).events, advanced.events)


func test_presenter_runtime_diagnostics_cover_empty_paths_once() -> void:
	var presenter := CapturingPresenter.new()
	add_child_autofree(presenter)
	presenter.resolve_references()
	for property in ["card_rail_path", "audio_guide_path", "hooked_label_path",
			"player_stamina_path", "fish_stamina_path", "outcome_label_path"]:
		assert_eq(presenter.wiring_errors.filter(func(message: String) -> bool:
			return property in message
		).size(), 1, property)
	assert_eq(presenter.wiring_errors.size(), 6)


func test_presenter_runtime_diagnostics_cover_missing_paths_once() -> void:
	var presenter := CapturingPresenter.new()
	presenter.card_rail_path = ^"MissingRail"
	presenter.audio_guide_path = ^"MissingAudio"
	presenter.hooked_label_path = ^"MissingHooked"
	presenter.player_stamina_path = ^"MissingPlayer"
	presenter.fish_stamina_path = ^"MissingFish"
	presenter.outcome_label_path = ^"MissingOutcome"
	add_child_autofree(presenter)
	presenter.resolve_references()
	for property in ["card_rail_path", "audio_guide_path", "hooked_label_path",
			"player_stamina_path", "fish_stamina_path", "outcome_label_path"]:
		assert_eq(presenter.wiring_errors.filter(func(message: String) -> bool:
			return property in message
		).size(), 1, property)
	assert_eq(presenter.wiring_errors.size(), 6)


func test_presenter_runtime_diagnostics_cover_wrong_types_once() -> void:
	var root := Node.new()
	var presenter := CapturingPresenter.new()
	root.add_child(presenter)
	var wrong := Node.new()
	wrong.name = &"Wrong"
	root.add_child(wrong)
	presenter.card_rail_path = ^"../Wrong"
	presenter.audio_guide_path = ^"../Wrong"
	presenter.hooked_label_path = ^"../Wrong"
	presenter.player_stamina_path = ^"../Wrong"
	presenter.fish_stamina_path = ^"../Wrong"
	presenter.outcome_label_path = ^"../Wrong"
	add_child_autofree(root)
	presenter.resolve_references()
	for property in ["card_rail_path", "audio_guide_path", "hooked_label_path",
			"player_stamina_path", "fish_stamina_path", "outcome_label_path"]:
		assert_eq(presenter.wiring_errors.filter(func(message: String) -> bool:
			return property in message
		).size(), 1, property)
	assert_eq(presenter.wiring_errors.size(), 6)
	var warning := "\n".join(presenter._get_configuration_warnings())
	assert_true(warning.contains("wrong type"))


func test_audio_guide_requires_commands_and_events_contract_once_at_runtime_and_in_editor() -> void:
	var root := Node.new()
	var presenter := CapturingPresenter.new()
	presenter.name = &"Presenter"
	root.add_child(presenter)
	_add_presenter_dependencies(root, presenter)
	var complete_audio := root.get_node("Audio")
	root.remove_child(complete_audio)
	complete_audio.free()
	var partial_audio := PartialAudio.new()
	partial_audio.name = &"Audio"
	root.add_child(partial_audio)
	add_child_autofree(root)
	assert_false(presenter.resolve_references())
	assert_false(presenter.resolve_references())
	assert_eq(presenter.wiring_errors.size(), 1)
	if presenter.wiring_errors.is_empty():
		return
	assert_true("audio_guide_path" in presenter.wiring_errors[0])
	assert_true("apply_commands" in presenter.wiring_errors[0])
	assert_true("apply_events" in presenter.wiring_errors[0])
	assert_true("apply_player_input" in presenter.wiring_errors[0])
	assert_true("advance_input_audio" in presenter.wiring_errors[0])
	assert_true("reset_input_audio" in presenter.wiring_errors[0])
	var warning := "\n".join(presenter._get_configuration_warnings())
	assert_true("audio_guide_path" in warning)
	assert_true("apply_commands" in warning)
	assert_true("apply_events" in warning)
	assert_true("apply_player_input" in warning)
	assert_true("advance_input_audio" in warning)
	assert_true("reset_input_audio" in warning)
	var valid_presenter: Variant = _configured_presenter()
	assert_true(valid_presenter.resolve_references())


func test_presenter_forwards_input_audio_and_reset_clears_active_hold() -> void:
	var presenter: Variant = _configured_presenter()
	var audio := presenter.get_parent().get_node("Audio") as FakeAudio
	var hold_press := {"edge": &"press", "card_type": &"hold",
		"timestamp_us": 0, "beat_duration_us": 1_000_000, "nested": {"value": &"original"}}
	presenter.present_input_audio(hold_press)
	presenter.advance_input_audio(500_000)
	hold_press.nested.value = &"changed"
	assert_eq(audio.input_messages.size(), 1)
	assert_eq(audio.input_messages[0].nested.value, &"original")
	assert_eq(audio.advance_times, [500_000])
	assert_true(audio.hold_audio_active)
	presenter.reset()
	assert_eq(audio.reset_calls, 1)
	assert_false(audio.hold_audio_active)


func test_optional_invalid_paths_warn_once_and_empty_paths_stay_silent() -> void:
	var root := Node.new()
	var presenter := CapturingPresenter.new()
	root.add_child(presenter)
	_add_presenter_dependencies(root, presenter)
	presenter.rod_path = ^"../MissingRod"
	presenter.float_path = ^"../MissingFloat"
	add_child_autofree(root)
	presenter.resolve_references()
	assert_eq(presenter.wiring_warnings.size(), 2)
	assert_true(presenter.wiring_warnings.any(func(message: String) -> bool: return "rod_path" in message))
	assert_true(presenter.wiring_warnings.any(func(message: String) -> bool: return "float_path" in message))


func test_loop_runtime_and_editor_diagnostics_validate_present_and_reset_once() -> void:
	var empty := CapturingLoop.new()
	empty.auto_start = false
	add_child_autofree(empty)
	empty.resolve_references()
	assert_eq(empty.wiring_errors.size(), 1)
	assert_true(empty.wiring_errors.any(func(message: String) -> bool: return "presenter_path" in message))
	assert_true("presenter_path" in "\n".join(empty._get_configuration_warnings()))

	var missing := CapturingLoop.new()
	missing.auto_start = false
	missing.presenter_path = ^"MissingPresenter"
	add_child_autofree(missing)
	missing.resolve_references()
	assert_eq(missing.wiring_errors.size(), 1)
	assert_true(missing.wiring_errors.any(func(message: String) -> bool: return "presenter_path" in message))
	assert_true("presenter_path" in "\n".join(missing._get_configuration_warnings()))

	for target in [PresentOnly.new(), ResetOnly.new()]:
		var root := Node.new()
		target.name = &"WrongPresenter"
		root.add_child(target)
		var loop := CapturingLoop.new()
		loop.auto_start = false
		loop.presenter_path = ^"../WrongPresenter"
		root.add_child(loop)
		add_child_autofree(root)
		loop.resolve_references()
		assert_eq(loop.wiring_errors.size(), 1)
		assert_true(loop.wiring_errors.any(func(message: String) -> bool: return "presenter_path" in message))
		var warning := "\n".join(loop._get_configuration_warnings())
		assert_true(warning.contains("present") and warning.contains("reset"))


func test_runtime_diagnostic_emitters_remain_real_push_error_and_push_warning_calls() -> void:
	var presenter_source := FileAccess.get_file_as_string("res://scripts/presentation/fishing_demo_presenter.gd")
	var loop_source := FileAccess.get_file_as_string("res://scripts/presentation/fishing_demo_loop.gd")
	assert_true("func _emit_wiring_error(message: String)" in presenter_source)
	assert_true("push_error(message)" in presenter_source)
	assert_true("func _emit_wiring_warning(message: String)" in presenter_source)
	assert_true("push_warning(message)" in presenter_source)
	assert_true("func _emit_wiring_error(message: String)" in loop_source)
	assert_true("push_error(message)" in loop_source)


func test_every_phase_command_delivers_supported_whole_row_motion() -> void:
	var presenter: Variant = _configured_presenter(true)
	var rail: Variant = presenter.get_parent().get_node("Rail")
	var commands: Array = presenter.present({"events": [], "rhythm": {}}, _timing(), {"state": &"waiting"})
	assert_true(commands.has({"type": &"phase_changed", "state": &"waiting"}))
	assert_true(commands.has({"type": &"row_shake"}))
	assert_not_null(rail._row_tween)
	commands = presenter.present({"events": [], "rhythm": {}},
		_timing(1_000_000, &"struggling", 0.0, true, 4), {"state": &"struggling"})
	assert_true(commands.has({"type": &"phase_changed", "state": &"struggling"}))
	assert_true(commands.has({"type": &"row_shake"}))
	presenter.reset()
	commands = presenter.present({"events": [{"type": &"struggle_started"}], "rhythm": {}},
		_timing(1_000_000, &"struggling", 0.0, true, 4), {"state": &"struggling"})
	assert_eq(commands.filter(func(command: Dictionary) -> bool:
		return command.get("type", &"") == &"row_shake"
	).size(), 1)


func test_change_preview_keeps_semantic_command_but_animates_only_selected_real_card() -> void:
	var presenter: Variant = _configured_presenter(true)
	var rail: Variant = presenter.get_parent().get_node("Rail")
	presenter.present({"events": [], "rhythm": {}}, _timing(), {"state": &"waiting"})
	for index in rail.card_count():
		rail.card_at(index).last_animation = &""
	var commands: Array = presenter.present({"events": [
		{"type": &"cards_will_change", "indices": [1, 3],
			"preview_us": 2_000_000, "reveal_us": 2_500_000,
			"activation_us": 4_000_000}],
		"rhythm": {}}, _timing(), {"state": &"waiting"})
	var expected_preview := {"type": &"change_preview", "indices": [1, 3],
		"duration_seconds": 0.5}
	assert_true(commands.has(expected_preview))
	assert_eq(rail.card_at(0).last_animation, &"")
	assert_eq(rail.card_at(1).last_animation, &"change_preview")
	assert_eq(rail.card_at(2).last_animation, &"")
	assert_eq(rail.card_at(3).last_animation, &"change_preview")
	var audio := presenter.get_parent().get_node("Audio") as FakeAudio
	assert_true(audio.commands.has(expected_preview))


func test_same_batch_preview_and_reveal_omits_obsolete_preview_and_full_row_replace() -> void:
	var presenter: Variant = _configured_presenter()
	presenter.present({"events": [], "rhythm": {}}, _timing(), {"state": &"struggling"})
	var revealed_timing := _timing()
	revealed_timing.cards[1] = &"hold"
	var commands: Array = presenter.present({"events": [
		{"type": &"cards_will_change", "indices": [1], "new_card": &"hold",
			"preview_us": 2_000_000, "reveal_us": 2_500_000,
			"activation_us": 4_000_000},
		{"type": &"card_change_revealed", "index": 1, "new_card": &"hold",
			"reveal_us": 2_500_000, "activation_us": 4_000_000},
	], "rhythm": {}}, revealed_timing, {"state": &"struggling"})
	assert_eq(_command_index(commands, &"change_preview"), -1)
	assert_eq(_command_index(commands, &"cards_changed"), -1)
	assert_true(commands.has({"type": &"card_revealed", "card_index": 1,
		"card": &"hold"}))


func test_same_batch_telegraphs_match_generation_identity_and_preserve_event_order() -> void:
	var presenter: Variant = _configured_presenter()
	presenter.present({"events": [], "rhythm": {}}, _timing(), {"state": &"struggling"})
	var revealed_timing := _timing()
	revealed_timing.cards[1] = &"hold"
	revealed_timing.cards[3] = &"double"
	var commands: Array = presenter.present({"events": [
		{"type": &"card_change_revealed", "index": 3, "new_card": &"double",
			"reveal_us": 19_500_000, "activation_us": 21_000_000},
		{"type": &"cards_will_change", "indices": [1], "new_card": &"hold",
			"preview_us": 21_000_000, "reveal_us": 21_500_000,
			"activation_us": 23_000_000},
		{"type": &"card_change_revealed", "index": 1, "new_card": &"hold",
			"reveal_us": 21_500_000, "activation_us": 23_000_000},
		{"type": &"cards_will_change", "indices": [3], "new_card": &"rest",
			"preview_us": 23_000_000, "reveal_us": 23_500_000,
			"activation_us": 25_000_000},
		{"type": &"cards_will_change", "indices": [0], "new_card": &"double",
			"preview_us": 24_000_000, "reveal_us": 24_500_000,
			"activation_us": 26_000_000},
	], "rhythm": {}}, revealed_timing, {"state": &"struggling"})
	assert_eq(commands, [
		{"type": &"card_revealed", "card_index": 3, "card": &"double"},
		{"type": &"card_revealed", "card_index": 1, "card": &"hold"},
		{"type": &"change_preview", "indices": [3], "duration_seconds": 0.5},
		{"type": &"change_preview", "indices": [0], "duration_seconds": 0.5},
	])


func test_same_batch_reveal_preserves_unrelated_full_row_and_phase_updates() -> void:
	for case in [
		{"state": &"struggling", "cards": [&"rest", &"hold", &"double", &"tap"]},
		{"state": &"reeling", "cards": [&"rest", &"hold", &"double"]},
	]:
		var presenter: Variant = _configured_presenter(true)
		var rail: Node = presenter.get_parent().get_node("Rail")
		presenter.present({"events": [], "rhythm": {}},
			_timing(1_000_000, &"struggling"), {"state": &"struggling"})
		var changed_timing := _timing(1_000_000, case.state)
		changed_timing.cards = case.cards.duplicate(true)
		var commands: Array = presenter.present({"events": [
			{"type": &"card_change_revealed", "index": 1, "new_card": &"hold",
				"reveal_us": 2_500_000, "activation_us": 4_000_000},
		], "rhythm": {}}, changed_timing, {"state": case.state})
		assert_true(commands.has({"type": &"card_revealed", "card_index": 1,
			"card": &"hold"}), case.state)
		assert_true(commands.has({"type": &"cards_changed",
			"cards": case.cards}), case.state)
		assert_eq(_rail_card_types(rail), case.cards, case.state)
		if case.state == &"struggling":
			assert_eq(_command_index(commands, &"row_shake"), -1)


func test_preview_and_unrelated_full_row_update_reach_rail_in_same_batch_without_pending() -> void:
	var presenter: Variant = _configured_presenter()
	var rail := presenter.get_parent().get_node("Rail") as FakeRail
	presenter.present({"events": [], "rhythm": {}}, _timing(), {"state": &"struggling"})
	var changed_timing := _timing()
	changed_timing.cards = [&"tap", &"hold", &"tap", &"tap"]
	var commands: Array = presenter.present({"events": [
		{"type": &"cards_will_change", "indices": [3], "new_card": &"double",
			"preview_us": 2_000_000, "reveal_us": 2_500_000,
			"activation_us": 4_000_000},
	], "rhythm": {}}, changed_timing, {"state": &"struggling"})
	assert_true(commands.has({"type": &"change_preview", "indices": [3],
		"duration_seconds": 0.5}))
	assert_true(commands.has({"type": &"cards_changed",
		"cards": changed_timing.cards}))
	assert_eq(rail.commands, commands)
	var next_commands: Array = presenter.present({"events": [], "rhythm": {}},
		changed_timing, {"state": &"struggling"})
	assert_eq(next_commands, [])
	assert_eq(rail.commands, next_commands)


func test_real_flow_anticipates_first_cast_card_before_its_target_beat() -> void:
	var presenter: Variant = _configured_presenter(true)
	var rail: Variant = presenter.get_parent().get_node("Rail")
	var fixture: Dictionary = FishingDemoFixtureScript.build()
	var flow := FishingFlowScript.new(fixture.settings, fixture.catalog)
	assert_eq(flow.begin(0, fixture.environment, fixture.rod, 42), {"ok": true})
	var initial_commands: Array = presenter.present(flow.advance_to(0),
		flow.timing_snapshot(0), flow.public_snapshot())
	assert_false(initial_commands.has({"type": &"anticipate", "card_index": 0}))
	assert_eq(rail.card_count(), fixture.rod.cast_pattern.size())
	var before_beat_us := 3_999_999
	var before_commands: Array = presenter.present(flow.advance_to(before_beat_us),
		flow.timing_snapshot(before_beat_us), flow.public_snapshot())
	assert_eq(flow.get_state(), &"transition_to_cast")
	assert_false(before_commands.any(func(command: Dictionary) -> bool:
		return command.get("type", &"") == &"beat"
	))
	assert_eq(rail.card_count(), fixture.rod.cast_pattern.size())
	var first_card: Variant = rail.card_at(0)
	assert_not_null(first_card)
	if first_card == null:
		return
	assert_eq(first_card.card_type, fixture.rod.cast_pattern[0])
	assert_eq(first_card.last_animation, &"anticipate")
	var target_commands: Array = presenter.present(flow.advance_to(4_000_000),
		flow.timing_snapshot(4_000_000), flow.public_snapshot())
	assert_eq(flow.get_state(), &"casting")
	assert_true(target_commands.has({"type": &"beat", "absolute_beat": 4,
		"card_index": 0, "is_downbeat": true}))
	assert_false(target_commands.has({"type": &"anticipate", "card_index": 0}))
	assert_eq(rail.card_at(0), first_card)
	assert_eq(first_card.last_animation, &"beat")


func test_real_flow_reveals_changed_cards_independently_without_interrupting_current_hit() -> void:
	var presenter: Variant = _configured_presenter(true)
	var rail: Variant = presenter.get_parent().get_node("Rail")
	var flow := _fixture_flow_at_first_struggle_row(0)
	flow._context.hidden_fish.mutation_range = Vector2i(2, 2)
	flow._context.hidden_fish.aggressive_cards = [&"double"]
	flow._context.hidden_fish.gentle_cards = [&"double"]
	presenter.present(flow.advance_to(20_000_000), flow.timing_snapshot(20_000_000), flow.public_snapshot())
	var old_cards: Array = []
	for index in rail.card_count():
		old_cards.append(rail.card_at(index))
	assert_eq(flow.queue_input(RhythmInputEvent.new(23_000_000, &"press")),
		{"ok": true, "accepted": true})
	var preview_advance: Dictionary = flow.advance_to(23_000_000)
	var preview_timing: Dictionary = flow.timing_snapshot(23_000_000)
	assert_eq(preview_timing.state, &"struggling")
	assert_eq(preview_timing.card_index, 3)
	var commands: Array = presenter.present(preview_advance, preview_timing, flow.public_snapshot())
	assert_ne(_command_index(commands, &"change_preview"), -1)
	var preview_command: Dictionary = commands.filter(func(command: Dictionary) -> bool:
		return command.get("type", &"") == &"change_preview"
	).back()
	assert_eq(preview_command, {"type": &"change_preview", "indices": [1],
		"duration_seconds": 0.5})
	assert_lt(_command_index(commands, &"change_preview"), _command_index(commands, &"hit"))
	assert_eq(_command_index(commands, &"row_shake"), -1)
	assert_eq(_command_index(commands, &"cards_changed"), -1)
	assert_eq(preview_timing.cards, [&"tap", &"tap", &"tap", &"tap"])
	for index in old_cards.size():
		assert_eq(rail.card_at(index), old_cards[index])
	assert_not_null(old_cards[1]._change_preview_tween)
	assert_true(commands.has({"type": &"hit", "card_index": 3, "hit_index": 0,
		"is_valid": true}))
	assert_eq(old_cards[3].last_animation, &"confirm_perfect")
	assert_not_null(old_cards[3]._motion_tween)

	var first_reveal: Dictionary = flow.advance_to(23_500_000)
	var first_commands: Array = presenter.present(first_reveal,
		flow.timing_snapshot(23_500_000), flow.public_snapshot())
	assert_true(first_commands.has({"type": &"card_revealed", "card_index": 1,
		"card": &"double"}))
	assert_eq(_command_index(first_commands, &"cards_changed"), -1)
	assert_eq(_command_index(first_commands, &"row_shake"), -1)
	assert_ne(rail.card_at(1), old_cards[1])
	assert_eq(rail.card_at(1).card_type, &"double")
	for index in [0, 2, 3]:
		assert_eq(rail.card_at(index), old_cards[index])
	assert_eq(rail.card_at(3).card_type, &"tap")

	var second_preview: Dictionary = flow.advance_to(25_000_000)
	var second_commands: Array = presenter.present(second_preview,
		flow.timing_snapshot(25_000_000), flow.public_snapshot())
	assert_true(second_commands.has({"type": &"change_preview", "indices": [3],
		"duration_seconds": 0.5}))
	assert_eq(_command_index(second_commands, &"row_shake"), -1)
	assert_eq(rail.card_at(1).card_type, &"double")
	assert_eq(rail.card_at(3), old_cards[3])
	assert_eq(rail.card_at(3).card_type, &"tap")
	assert_eq(old_cards[3].last_animation, &"change_preview")

	var second_reveal: Dictionary = flow.advance_to(25_500_000)
	var second_reveal_commands: Array = presenter.present(second_reveal,
		flow.timing_snapshot(25_500_000), flow.public_snapshot())
	assert_true(second_reveal_commands.has({"type": &"card_revealed", "card_index": 3,
		"card": &"double"}))
	assert_eq(_command_index(second_reveal_commands, &"cards_changed"), -1)
	assert_eq(_command_index(second_reveal_commands, &"row_shake"), -1)
	assert_eq(rail.card_at(0), old_cards[0])
	assert_eq(rail.card_at(2), old_cards[2])
	assert_ne(rail.card_at(3), old_cards[3])
	assert_eq(rail.card_at(3).card_type, &"double")


func test_real_flow_large_advance_keeps_new_generation_same_index_preview() -> void:
	var presenter: Variant = _configured_presenter()
	var flow := _fixture_flow_at_first_struggle_row(42)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	flow._context.player_stamina = 1_000.0
	presenter.present(flow.advance_to(20_000_000), flow.timing_snapshot(20_000_000),
		flow.public_snapshot())
	var advanced: Dictionary = flow.advance_to(29_000_000)
	var earlier_reveal: Dictionary = advanced.events.filter(func(event: Dictionary) -> bool:
		return event.get("type", &"") == &"card_change_revealed" \
			and event.get("index", -1) == 3 \
			and event.get("activation_us", -1) == 27_000_000
	).back()
	var later_preview: Dictionary = advanced.events.filter(func(event: Dictionary) -> bool:
		return event.get("type", &"") == &"cards_will_change" \
			and event.get("indices", []) == [3] \
			and event.get("activation_us", -1) == 31_000_000
	).back()
	assert_eq(earlier_reveal.get("reveal_us", -1), 25_500_000)
	assert_eq(later_preview.get("preview_us", -1), 29_000_000)
	assert_eq(later_preview.get("reveal_us", -1), 29_500_000)
	assert_lt(advanced.events.find(earlier_reveal), advanced.events.find(later_preview))
	assert_false(advanced.events.any(func(event: Dictionary) -> bool:
		return event.get("type", &"") == &"card_change_revealed" \
			and event.get("index", -1) == 3 \
			and event.get("activation_us", -1) == 31_000_000
	))
	var commands: Array = presenter.present(advanced, flow.timing_snapshot(29_000_000),
		flow.public_snapshot())
	assert_true(commands.has({"type": &"change_preview", "indices": [3],
		"duration_seconds": 0.5}))


func test_real_flow_hold_tail_result_does_not_confirm_the_visible_new_row() -> void:
	var presenter: Variant = _configured_presenter(true)
	var rail: Variant = presenter.get_parent().get_node("Rail")
	var flow := _fixture_flow_at_first_struggle_row()
	var outgoing_cards := [&"rest", &"rest", &"rest", &"hold"]
	flow._context.current_cards = outgoing_cards.duplicate(true)
	flow._start_core(outgoing_cards, 20_000_000)
	flow._pending_struggle_cards = [&"tap", &"tap", &"tap", &"tap"]
	presenter.present(flow.advance_to(20_000_000), flow.timing_snapshot(20_000_000),
		flow.public_snapshot())
	assert_eq(flow.queue_input(RhythmInputEvent.new(23_000_000, &"press")),
		{"ok": true, "accepted": true})
	presenter.present(flow.advance_to(23_000_000), flow.timing_snapshot(23_000_000),
		flow.public_snapshot())
	var fish_before_boundary: float = flow._context.fish_stamina
	var crossed: Dictionary = flow.advance_to(24_000_000)
	assert_eq(flow._context.fish_stamina, fish_before_boundary - 10.0)
	assert_eq(crossed.rhythm.get("card_results", []).size(), 1)
	assert_eq(crossed.rhythm.card_results[0].get("segment_start_beat", -1), 20)
	var commands: Array = presenter.present(crossed, flow.timing_snapshot(24_000_000),
		flow.public_snapshot())
	assert_eq(_command_index(commands, &"confirm"), -1)
	assert_eq(flow._context.struggle_segment_index, 1)
	var new_row_cards: Array = []
	for index in rail.card_count():
		new_row_cards.append(rail.card_at(index))
	var fourth_card_animation_before_release: StringName = rail.card_at(3).last_animation
	var fish_before_release: float = flow._context.fish_stamina
	assert_eq(flow.queue_input(RhythmInputEvent.new(24_050_000, &"release")),
		{"ok": true, "accepted": true})
	var released: Dictionary = flow.advance_to(24_050_000)
	assert_eq(flow._context.fish_stamina, fish_before_release)
	assert_eq(released.rhythm.get("card_results", []).size(), 0)
	presenter.present(released, flow.timing_snapshot(24_050_000), flow.public_snapshot())
	for index in rail.card_count():
		assert_eq(rail.card_at(index), new_row_cards[index])
	assert_eq(rail.card_at(3).last_animation, fourth_card_animation_before_release)


func test_pause_after_preview_shifts_reveal_without_replaying_preview() -> void:
	var presenter: Variant = _configured_presenter(true)
	var flow := _fixture_flow_at_first_struggle_row(0)
	flow._context.hidden_fish.mutation_range = Vector2i(2, 2)
	flow._context.hidden_fish.aggressive_cards = [&"double"]
	flow._context.hidden_fish.gentle_cards = [&"double"]
	presenter.present(flow.advance_to(20_000_000), flow.timing_snapshot(20_000_000),
		flow.public_snapshot())
	var preview: Dictionary = flow.advance_to(23_000_000)
	var preview_event: Dictionary = preview.events.filter(func(event: Dictionary) -> bool:
		return event.type == &"cards_will_change"
	).back()
	var preview_commands: Array = presenter.present(preview, flow.timing_snapshot(23_000_000),
		flow.public_snapshot())
	assert_ne(_command_index(preview_commands, &"change_preview"), -1)
	assert_eq(_command_index(preview_commands, &"row_shake"), -1)
	assert_eq(preview_event.index if preview_event.has("index") else preview_event.indices[0], 1)
	var original_reveal_us: int = preview_event.reveal_us
	assert_true(flow.pause(23_250_000).ok)
	assert_true(flow.resume(25_250_000).ok)
	var shift_us: int = flow._active_segment_end_us - 24_000_000
	assert_eq(shift_us, 4_000_000)
	var resumed: Dictionary = flow.advance_to(25_250_000)
	var resumed_commands: Array = presenter.present(resumed, flow.timing_snapshot(25_250_000),
		flow.public_snapshot())
	assert_eq(_command_index(resumed_commands, &"change_preview"), -1)
	assert_eq(_command_index(resumed_commands, &"card_revealed"), -1)
	assert_eq(_command_index(resumed_commands, &"row_shake"), -1)
	assert_eq(flow.advance_to(original_reveal_us + shift_us - 1).events, [])
	var revealed: Dictionary = flow.advance_to(original_reveal_us + shift_us)
	var reveal_commands: Array = presenter.present(revealed,
		flow.timing_snapshot(original_reveal_us + shift_us), flow.public_snapshot())
	assert_true(reveal_commands.has({"type": &"card_revealed", "card_index": 1,
		"card": &"double"}))
	assert_eq(_command_index(reveal_commands, &"change_preview"), -1)
	assert_eq(_command_index(reveal_commands, &"row_shake"), -1)


func test_terminal_snapshot_hides_hooked_and_keeps_terminal_audio_in_same_batch() -> void:
	var presenter: Variant = _configured_presenter()
	watch_signals(presenter)
	var events := [{"type": &"hooked"}, {"type": &"fish_revealed"},
		{"type": &"fish_escaped"}, {"type": &"line_recalled"}]
	presenter.present({"events": events, "rhythm": {}, "catch_result": {"fish_id": &"fixture_carp"}},
		_timing(1_000_000, &"boat_ready"), {"state": &"boat_ready"})
	presenter.present({"events": events, "rhythm": {}, "catch_result": {"fish_id": &"fixture_carp"}},
		_timing(1_000_000, &"boat_ready"), {"state": &"boat_ready"})
	assert_false(presenter.hooked_label.visible)
	assert_eq((presenter.get_parent().get_node("Audio") as FakeAudio).events, events)
	assert_eq(get_signal_emit_count(presenter, "outcome_presented"), 1)
	assert_eq(get_signal_parameters(presenter, "outcome_presented", 0)[0], &"caught")


func test_real_loop_presenter_keeps_each_outcome_exclusive_for_four_beats_and_clears_on_restart() -> void:
	for case in [
		{"event": {"type": &"line_recalled"}, "outcome": &"recalled", "catch": {}},
		{"event": {"type": &"fish_escaped"}, "outcome": &"escaped", "catch": {}},
		{"event": {"type": &"fish_revealed"}, "outcome": &"caught", "catch": {"fish_id": &"fixture_carp"}},
	]:
		var setup := _configured_loop_with_real_presenter()
		var loop: FishingDemoLoop = setup.loop
		var presenter: FishingDemoPresenter = setup.presenter
		var hooks := _attach_outcome_hooks(presenter)
		if hooks.is_empty():
			return
		loop.auto_restart_beats = 0
		loop.apply_advance_for_test({"events": [case.event], "rhythm": {}, "catch_result": case.catch},
			20_250_000, _timing(1_000_000, &"boat_ready", 0.25, false), {"state": &"boat_ready"})
		assert_eq(presenter.visible_outcome, case.outcome)
		assert_true((hooks[case.outcome] as Node3D).visible)
		assert_eq((hooks[&"label"] as Label3D).visible,
			case.outcome != &"caught")
		if case.outcome != &"caught":
			assert_eq((hooks[&"label"] as Label3D).text,
				String(case.outcome))
		for other in [&"caught", &"recalled", &"escaped"]:
			if other != case.outcome:
				assert_false((hooks[other] as Node3D).visible)
		assert_true(loop.current_outcome == case.outcome)
		assert_eq(loop.result_visible_until_us, 24_000_000)
		assert_false(loop.should_restart_at(99_000_000))
		assert_true(loop.restart_attempt(24_000_000).ok)
		assert_eq(presenter.visible_outcome, &"")
		assert_false((hooks[case.outcome] as Node3D).visible)
		assert_false((hooks[&"label"] as Label3D).visible)


func test_positive_auto_restart_clears_outcome_baselines_after_repeated_terminal_presents() -> void:
	var setup := _configured_loop_with_real_presenter()
	var loop: FishingDemoLoop = setup.loop
	var presenter: FishingDemoPresenter = setup.presenter
	var hooks := _attach_outcome_hooks(presenter)
	if hooks.is_empty():
		return
	assert_true(loop.restart_attempt(0).ok)
	loop.result_hold_beats = 1
	loop.auto_restart_beats = 1
	loop.apply_advance_for_test({"events": [{"type": &"hooked"}, {"type": &"fish_escaped"}],
		"rhythm": {}, "catch_result": {}}, 20_250_000,
		_timing(1_000_000, &"boat_ready", 0.25, false), {"state": &"boat_ready"})
	assert_eq(loop.restart_at_us, 24_000_000)
	assert_true((hooks[&"escaped"] as Node3D).visible)
	assert_false(presenter.hooked_label.visible)
	for now_us in [21_000_000, 22_000_000, 23_999_999]:
		loop.apply_advance_for_test({"events": [], "rhythm": {}, "catch_result": {}}, now_us,
			_timing(1_000_000, &"boat_ready"), {"state": &"boat_ready"})
		assert_true((hooks[&"escaped"] as Node3D).visible)
		assert_true((hooks[&"label"] as Label3D).visible)
		assert_false((hooks[&"caught"] as Node3D).visible)
		assert_false((hooks[&"recalled"] as Node3D).visible)
		assert_false(presenter.hooked_label.visible)
	assert_false(loop.should_restart_at(23_999_999))
	loop.set_time_for_test(24_000_000)
	loop._process(0.0)
	assert_eq(presenter.visible_outcome, &"")
	assert_false((hooks[&"caught"] as Node3D).visible)
	assert_false((hooks[&"recalled"] as Node3D).visible)
	assert_false((hooks[&"escaped"] as Node3D).visible)
	assert_false((hooks[&"label"] as Label3D).visible)
	assert_false(presenter.hooked_label.visible)


func test_initially_visible_outcome_hooks_warn_and_restart_forces_them_hidden() -> void:
	var setup := _configured_loop_with_real_presenter(true)
	var loop: FishingDemoLoop = setup.loop
	var presenter: FishingDemoPresenter = setup.presenter
	var hooks := _attach_outcome_hooks(presenter, true)
	if hooks.is_empty():
		return
	var warning := "\n".join(presenter._get_configuration_warnings())
	assert_true("hooked_label_path" in warning)
	assert_true("start hidden" in warning)
	for property_name in ["caught_result_path", "recalled_result_path", "escaped_result_path", "outcome_label_path"]:
		assert_true(property_name in warning)
		assert_true("start hidden" in warning)
	assert_true(loop.restart_attempt(0).ok)
	assert_false(presenter.hooked_label.visible)
	loop.apply_advance_for_test({"events": [{"type": &"fish_escaped"}], "rhythm": {}, "catch_result": {}},
		20_250_000, _timing(1_000_000, &"boat_ready", 0.25, false), {"state": &"boat_ready"})
	assert_eq(presenter.visible_outcome, &"escaped")
	assert_true(loop.restart_attempt(24_000_000).ok)
	assert_eq(presenter.visible_outcome, &"")
	assert_false((hooks[&"caught"] as Node3D).visible)
	assert_false((hooks[&"recalled"] as Node3D).visible)
	assert_false((hooks[&"escaped"] as Node3D).visible)
	assert_false((hooks[&"label"] as Label3D).visible)
	assert_false(presenter.hooked_label.visible)


func test_hooked_hides_on_phase_exit_and_reset_restores_all_stage_baselines() -> void:
	var presenter: Variant = _configured_presenter(false, true)
	var label := presenter.get_parent().get_node("Hooked") as Label3D
	var rod := presenter.get_parent().get_node("Rod") as Node3D
	var float_node := presenter.get_parent().get_node("Float") as Node3D
	var label_scale := label.scale
	var label_visible := label.visible
	var rod_transform := rod.transform
	var float_transform := float_node.transform
	var float_visible := float_node.visible
	presenter.stage_motion_seconds = 0.75
	assert_false(float_node.visible)
	presenter.present({"events": [{"type": &"cast_landed", "distance": &"far"}],
		"rhythm": {}, "catch_result": {}}, _timing(1_000_000, &"waiting"),
		{"state": &"waiting"})
	assert_true(float_node.visible)
	presenter.present({"events": [{"type": &"hooked"}], "rhythm": {}, "catch_result": {}},
		_timing(1_000_000, &"hooked_cue"), {"state": &"hooked_cue"})
	assert_true(label.visible)
	assert_ne(label.scale, label_scale)
	assert_ne(rod.transform, rod_transform)
	assert_true(float_node.visible)
	assert_not_null(presenter.get("_hooked_tween"))
	presenter.present({"events": [{"type": &"fish_revealed"}], "rhythm": {}, "catch_result": {}},
		_timing(1_000_000, &"reeling", 0.0, true, 5), {"state": &"reeling"})
	assert_false(label.visible)
	assert_false(float_node.visible)
	presenter.reset()
	assert_eq(label.scale, label_scale)
	assert_eq(label.visible, label_visible)
	assert_eq(rod.transform, rod_transform)
	assert_eq(float_node.transform, float_transform)
	assert_eq(float_node.visible, float_visible)


func test_recall_and_escape_hide_the_cast_float() -> void:
	for event_type in [&"line_recalled", &"fish_escaped"]:
		var presenter: Variant = _configured_presenter(false, true)
		var float_node := presenter.get_parent().get_node("Float") as Node3D
		presenter.present({"events": [{"type": &"cast_landed", "distance": &"far"}],
			"rhythm": {}, "catch_result": {}}, _timing(1_000_000, &"waiting"),
			{"state": &"waiting"})
		assert_true(float_node.visible, event_type)
		presenter.present({"events": [{"type": event_type}], "rhythm": {}, "catch_result": {}},
			_timing(1_000_000, &"boat_ready"), {"state": &"boat_ready"})
		assert_false(float_node.visible, event_type)


func test_caught_requires_both_reveal_event_and_nonempty_catch_result() -> void:
	for advanced in [
		{"events": [{"type": &"fish_revealed"}], "rhythm": {}, "catch_result": {}},
		{"events": [], "rhythm": {}, "catch_result": {"fish_id": &"fixture_carp"}},
	]:
		var presenter: Variant = _configured_presenter()
		watch_signals(presenter)
		presenter.present(advanced, _timing(), {"state": &"reeling"})
		assert_eq(get_signal_emit_count(presenter, "outcome_presented"), 0)
		var loop: Variant = _configured_loop()
		watch_signals(loop)
		loop.apply_advance_for_test(advanced, 20_000_000, _timing())
		assert_eq(loop.current_outcome, &"")
		assert_eq(get_signal_emit_count(loop, "attempt_finished"), 0)


func test_caught_outcome_routes_the_complete_result_to_species_presentation() -> void:
	var presenter: Variant = _configured_presenter()
	_attach_outcome_hooks(presenter)
	var result_presenter := FakeCaughtResultPresenter.new()
	result_presenter.name = &"CaughtResultPresenter"
	presenter.get_parent().add_child(result_presenter)
	assert_true("caught_result_presenter_path" in _property_names(presenter))
	presenter.caught_result_presenter_path = ^"../CaughtResultPresenter"
	assert_true(presenter.resolve_references())
	var catch_result := {
		"fish_id": &"stream_trout",
		"weight": 1.75,
		"sale_price": 2,
	}
	presenter.present({
		"events": [{"type": &"fish_revealed", "fish_id": &"stream_trout"}],
		"rhythm": {},
		"catch_result": catch_result,
	}, _timing(), {"state": &"complete"})
	assert_eq(result_presenter.catches, [catch_result])
	assert_false((presenter.get_parent().get_node(
		^"Outcome") as Label3D).visible)


func test_each_outcome_emits_once_when_presented_and_applied_repeatedly() -> void:
	for case in [
		{"event": {"type": &"line_recalled", "outcome": &"recalled"}, "outcome": &"recalled", "catch": {}},
		{"event": {"type": &"fish_escaped", "outcome": &"escaped"}, "outcome": &"escaped", "catch": {}},
		{"event": {"type": &"fish_revealed", "fish_id": &"fixture_carp"}, "outcome": &"caught",
			"catch": {"fish_id": &"fixture_carp"}},
	]:
		var advanced := {"events": [case.event], "rhythm": {}, "catch_result": case.catch}
		var presenter: Variant = _configured_presenter()
		watch_signals(presenter)
		presenter.present(advanced, _timing(), {"state": &"boat_ready"})
		presenter.present(advanced, _timing(), {"state": &"boat_ready"})
		assert_eq(get_signal_emit_count(presenter, "outcome_presented"), 1)
		assert_eq(get_signal_parameters(presenter, "outcome_presented", 0)[0], case.outcome)
		var loop: Variant = _configured_loop()
		watch_signals(loop)
		loop.apply_advance_for_test(advanced, 20_000_000, _timing())
		loop.apply_advance_for_test(advanced, 21_000_000, _timing())
		assert_eq(get_signal_emit_count(loop, "attempt_finished"), 1)
		assert_eq(get_signal_parameters(loop, "attempt_finished", 0)[0], case.outcome)


func test_result_hold_and_restart_clamp_to_four_beats_from_shared_boundary() -> void:
	var loop: Variant = _configured_loop()
	loop.result_hold_beats = 1
	loop.auto_restart_beats = 1
	loop.apply_advance_for_test({"events": [{"type": &"fish_escaped"}], "rhythm": {},
		"catch_result": {}}, 20_250_000, _timing(1_000_000, &"waiting", 0.25, false))
	assert_eq(loop.result_visible_until_us, 24_000_000)
	assert_eq(loop.restart_at_us, 24_000_000)
	assert_false(loop.should_restart_at(23_999_999))
	assert_true(loop.should_restart_at(24_000_000))


func test_result_deadlines_use_shared_non_fixture_beat_and_restart_never_precedes_hold() -> void:
	var loop: Variant = _configured_loop()
	loop.result_hold_beats = 4
	loop.auto_restart_beats = 2
	loop.apply_advance_for_test({"events": [{"type": &"fish_escaped"}], "rhythm": {},
		"catch_result": {}}, 20_250_000, _timing(500_000, &"waiting", 0.5, false))
	assert_eq(loop.result_visible_until_us, 22_000_000)
	assert_eq(loop.restart_at_us, 22_000_000)


func test_late_process_restart_uses_scheduled_boundary_as_new_grid_origin() -> void:
	var loop: Variant = _configured_loop()
	assert_true(loop.has_method("restart_attempt"))
	if not loop.has_method("restart_attempt"):
		return
	assert_true(loop.restart_attempt(0).ok)
	loop.result_hold_beats = 1
	loop.auto_restart_beats = 1
	loop.apply_advance_for_test({"events": [{"type": &"fish_escaped"}], "rhythm": {},
		"catch_result": {}}, 20_250_000, _timing(1_000_000, &"waiting", 0.25, false))
	var scheduled: int = loop.restart_at_us
	var previous_flow: RefCounted = loop.flow
	loop.set_time_for_test(scheduled + 700_000)
	loop._process(0.0)
	assert_ne(loop.flow, previous_flow)
	var origin: Dictionary = loop.flow.timing_snapshot(scheduled)
	assert_eq(origin.absolute_beat, 0)
	assert_eq(origin.beat_progress, 0.0)


func test_restart_attempt_returns_begin_result_creates_distinct_flows_and_replays_presenter_memory() -> void:
	var setup := _configured_loop_with_real_presenter()
	var loop: Variant = setup.loop
	var presenter: Variant = setup.presenter
	assert_true(loop.has_method("restart_attempt"))
	if not loop.has_method("restart_attempt"):
		return
	var first: Dictionary = loop.restart_attempt(100)
	assert_true(first.ok)
	var first_flow: RefCounted = loop.flow
	var initial_commands: Array = presenter.present({"events": [], "rhythm": {}}, _timing(), {"state": &"waiting"})
	assert_true(initial_commands.has({"type": &"phase_changed", "state": &"waiting"}))
	assert_false(presenter.present({"events": [], "rhythm": {}}, _timing(),
		{"state": &"waiting"}).has({"type": &"phase_changed", "state": &"waiting"}))
	loop.current_outcome = &"caught"
	loop.result_visible_until_us = 10
	loop.restart_at_us = 20
	var second: Dictionary = loop.restart_attempt(200)
	assert_true(second.ok)
	assert_ne(loop.flow, first_flow)
	assert_eq(loop.current_outcome, &"")
	assert_eq(loop.result_visible_until_us, 0)
	assert_eq(loop.restart_at_us, 0)
	assert_true(presenter.present({"events": [], "rhythm": {}}, _timing(),
		{"state": &"waiting"}).has({"type": &"phase_changed", "state": &"waiting"}))


func test_loop_accepts_only_fishing_action_and_filters_result_hold() -> void:
	var loop: Variant = _configured_loop()
	var fake := FakeFlow.new()
	loop.flow = fake
	loop.set_time_for_test(2_000_000)
	loop._unhandled_input(_action_event(true))
	loop._unhandled_input(_action_event(false))
	loop._unhandled_input(_action_event(true, &"ui_accept"))
	loop._unhandled_input(InputEventMouseButton.new())
	assert_eq(fake.queued.size(), 2)
	loop.current_outcome = &"escaped"
	loop._unhandled_input(_action_event(true))
	assert_eq(fake.queued.size(), 2)


func test_focus_notifications_do_nothing_by_default() -> void:
	var loop: Variant = _configured_loop()
	var fake := FakeFlow.new()
	loop.flow = fake
	loop.set_time_for_test(5_000_000)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(fake.pause_calls, 0)
	assert_eq(fake.resume_calls, 0)


func test_focus_pause_resume_is_idempotent_and_presents_successful_pause_advance() -> void:
	var loop: Variant = _configured_loop()
	loop.set("pause_on_focus_loss", true)
	var fake := FakeFlow.new()
	fake.pause_result = {"ok": true, "events": [{"type": &"fish_bite"}], "rhythm": {}, "catch_result": {}}
	loop.flow = fake
	loop.set_time_for_test(5_250_000)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var presenter := loop.get("_presenter") as RecordingPresenter
	assert_eq(fake.pause_calls, 1)
	assert_eq(presenter.presents.size(), 1)
	if presenter.presents.is_empty():
		return
	assert_eq(presenter.presents[0].advanced, fake.pause_result)
	assert_eq(presenter.presents[0].timing.beat_progress, 0.25)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(fake.resume_calls, 1)


func test_failed_pause_duplicate_focus_notifications_never_retry_or_resume() -> void:
	var loop: Variant = _configured_loop()
	loop.set("pause_on_focus_loss", true)
	var fake := MinimalFailingFlow.new()
	loop.flow = fake
	loop.set_time_for_test(5_000_000)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(fake.pause_calls, 1)
	assert_eq(fake.resume_calls, 0)


func test_terminal_result_hold_freezes_in_background_and_restarts_on_shifted_grid_boundary() -> void:
	var loop: Variant = _configured_loop()
	loop.set("pause_on_focus_loss", true)
	var terminal_flow := FakeFlow.new()
	loop.flow = terminal_flow
	loop.result_hold_beats = 1
	loop.auto_restart_beats = 1
	loop.apply_advance_for_test({"events": [{"type": &"fish_escaped"}], "rhythm": {},
		"catch_result": {}}, 20_250_000, _timing(1_000_000, &"boat_ready", 0.25, false))
	assert_eq(loop.result_visible_until_us, 24_000_000)
	assert_eq(loop.restart_at_us, 24_000_000)
	loop.set_time_for_test(21_000_000)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop.set_time_for_test(30_000_000)
	loop._process(0.0)
	assert_eq(loop.flow, terminal_flow)
	assert_eq(terminal_flow.pause_calls, 0)
	assert_eq(terminal_flow.resume_calls, 0)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(loop.result_visible_until_us, 33_000_000)
	assert_eq(loop.restart_at_us, 33_000_000)
	assert_eq(loop.flow, terminal_flow)
	assert_eq(terminal_flow.resume_calls, 0)
	loop.set_time_for_test(32_999_999)
	loop._process(0.0)
	assert_eq(loop.flow, terminal_flow)
	loop.set_time_for_test(33_000_000)
	loop._process(0.0)
	assert_ne(loop.flow, terminal_flow)
	var origin: Dictionary = loop.flow.timing_snapshot(33_000_000)
	assert_eq(origin.absolute_beat, 0)
	assert_eq(origin.beat_progress, 0.0)


func test_terminal_result_hold_without_auto_restart_shifts_visibility_only() -> void:
	var loop: Variant = _configured_loop()
	loop.set("pause_on_focus_loss", true)
	var terminal_flow := FakeFlow.new()
	loop.flow = terminal_flow
	loop.auto_restart_beats = 0
	loop.apply_advance_for_test({"events": [{"type": &"line_recalled"}], "rhythm": {},
		"catch_result": {}}, 10_250_000, _timing(1_000_000, &"boat_ready", 0.25, false))
	assert_eq(loop.result_visible_until_us, 14_000_000)
	assert_eq(loop.restart_at_us, 0)
	loop.set_time_for_test(11_000_000)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	loop.set_time_for_test(20_000_000)
	loop._process(0.0)
	assert_eq(loop.flow, terminal_flow)
	loop._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(loop.result_visible_until_us, 23_000_000)
	assert_eq(loop.restart_at_us, 0)
	assert_eq(terminal_flow.pause_calls, 0)
	assert_eq(terminal_flow.resume_calls, 0)


func test_auto_start_false_leaves_flow_null_and_no_route_or_grade_interface_exists() -> void:
	var loop: Variant = _configured_loop()
	assert_null(loop.flow)
	var presenter: Variant = _configured_presenter()
	for property_name in _property_names(loop) + _property_names(presenter):
		var lowered := property_name.to_lower()
		assert_false("route" in lowered or "grade" in lowered or "score" in lowered, property_name)
	assert_eq(presenter.find_children("*", "Button", true, false).size(), 0)
