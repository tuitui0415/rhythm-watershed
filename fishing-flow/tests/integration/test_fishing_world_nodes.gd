@tool
extends GutTest

const Profile = preload("res://scripts/world/fishing_environment_profile.gd")
const Zone = preload("res://scripts/world/fishing_environment_zone_3d.gd")
const BlendController = preload("res://scripts/world/fishing_environment_blend_controller.gd")
const CanoeControllerScript = preload("res://scripts/world/canoe_controller.gd")
const CanoeMotionModelScript = preload("res://scripts/world/canoe_motion_model.gd")
const SelectableRod = preload("res://scripts/world/selectable_fishing_rod_3d.gd")
const TensionMeter = preload("res://scripts/presentation/fishing_tension_meter_3d.gd")
const FishingLine = preload("res://scripts/presentation/fishing_line_3d.gd")
const FirstPersonRig = preload("res://scripts/presentation/fishing_first_person_rig_3d.gd")
const Blend = preload("res://scripts/world/fishing_environment_blend.gd")
const WorldContent = preload("res://scripts/world/fishing_world_demo_content.gd")
const WorldController = preload("res://scripts/world/fishing_world_controller.gd")


class EditorWorldController extends WorldController:
	func resolve_references() -> bool:
		return true

	func _runtime_enabled() -> bool:
		return false


class CapturingWorldController extends WorldController:
	var wiring_errors: Array[String] = []

	func _report_once(key: String, message: String) -> void:
		if _reported_wiring.has(key):
			return
		_reported_wiring[key] = true
		wiring_errors.append(message)


class PresenterMissingPresentInputAudio extends Node:
	func present(_advanced: Dictionary, _timing: Dictionary, _public: Dictionary) -> Array:
		return []
	func present_world_beats(_beats: Array, _sailing: bool) -> void:
		pass
	func present_cast(_snapshot: Dictionary, _advanced: Dictionary) -> void:
		pass
	func advance_input_audio(_now_us: int) -> void:
		pass
	func reset_input_audio() -> void:
		pass


class PresenterMissingAdvanceInputAudio extends Node:
	func present(_advanced: Dictionary, _timing: Dictionary, _public: Dictionary) -> Array:
		return []
	func present_world_beats(_beats: Array, _sailing: bool) -> void:
		pass
	func present_cast(_snapshot: Dictionary, _advanced: Dictionary) -> void:
		pass
	func present_input_audio(_message: Dictionary) -> void:
		pass
	func reset_input_audio() -> void:
		pass


class PresenterMissingResetInputAudio extends Node:
	func present(_advanced: Dictionary, _timing: Dictionary, _public: Dictionary) -> Array:
		return []
	func present_world_beats(_beats: Array, _sailing: bool) -> void:
		pass
	func present_cast(_snapshot: Dictionary, _advanced: Dictionary) -> void:
		pass
	func present_input_audio(_message: Dictionary) -> void:
		pass
	func advance_input_audio(_now_us: int) -> void:
		pass


class FakeCanoe extends Node:
	var speed := 0.0
	var control_enabled := true

	func current_speed() -> float:
		return speed

	func set_control_enabled(value: bool) -> void:
		control_enabled = value


class CapturingCanoeController extends CanoeController:
	var missing_action_reports := 0

	func _report_missing_input_actions(_actions: Array[StringName]) -> void:
		missing_action_reports += 1


class FakeBlend extends Node:
	var frozen := false
	var sample: Dictionary = {}

	func current_sample() -> Dictionary:
		return sample.duplicate(true)

	func sample_now() -> Dictionary:
		return {"ok": true, "value": sample.duplicate(true)}

	func set_frozen(value: bool) -> void:
		frozen = value


class FakePresenter extends Node:
	var presents: Array[Dictionary] = []
	var world_batches: Array[Dictionary] = []
	var cast_batches: Array[Dictionary] = []
	var input_messages: Array[Dictionary] = []
	var input_advances: Array[int] = []
	var input_resets := 0
	var reset_calls := 0

	func present(advanced: Dictionary, timing: Dictionary, public_snapshot: Dictionary) -> Array:
		presents.append({"advanced": advanced.duplicate(true), "timing": timing.duplicate(true),
			"public": public_snapshot.duplicate(true)})
		return []

	func reset() -> void:
		reset_calls += 1

	func present_world_beats(beats: Array, sailing: bool) -> void:
		world_batches.append({"beats": beats.duplicate(true), "sailing": sailing})

	func present_cast(snapshot: Dictionary, advanced: Dictionary) -> void:
		cast_batches.append({"snapshot": snapshot.duplicate(true),
			"advanced": advanced.duplicate(true)})

	func present_input_audio(message: Dictionary) -> void:
		input_messages.append(message.duplicate(true))

	func advance_input_audio(now_us: int) -> void:
		input_advances.append(now_us)

	func reset_input_audio() -> void:
		input_resets += 1


class FakeRig extends Node3D:
	var fishing_calls := 0
	var results: Array[StringName] = []
	var sailing_calls := 0

	func begin_fishing(_rod_visual: Node3D) -> void:
		fishing_calls += 1

	func show_result(outcome: StringName) -> void:
		results.append(outcome)

	func show_sailing() -> void:
		sailing_calls += 1


class FakeOutcomeFlow extends RefCounted:
	var output: Dictionary
	var emitted := false
	var pause_calls := 0
	var resume_calls := 0
	var timing_cards: Array = []
	var timing_card_index := -1

	func _init(value: Dictionary) -> void:
		output = value.duplicate(true)

	func advance_to(_now_us: int) -> Dictionary:
		if emitted:
			return {"ok": true, "state": &"boat_ready", "events": [], "rhythm": {}, "catch_result": {}}
		emitted = true
		return output.duplicate(true)

	func timing_snapshot(now_us: int) -> Dictionary:
		return {"ok": true, "state": &"boat_ready", "bpm": 60, "beat_us": 1_000_000,
			"absolute_beat": floori(float(now_us) / 1_000_000.0), "beat_progress": 0.0,
			"is_boundary": now_us % 1_000_000 == 0, "segment_start_beat": -1,
			"card_index": timing_card_index, "cards": timing_cards.duplicate()}

	func public_snapshot() -> Dictionary:
		return {"state": &"boat_ready", "player_stamina_ratio": 0.0,
			"fish_stamina_ratio": 0.0, "environment_id": &"", "rod_id": &"",
			"cast_distance": &"", "waiting_progress_us": 0, "current_cards": [], "fish_id": &""}

	func queue_input(_event: RefCounted) -> Dictionary:
		return {"ok": true, "accepted": true}

	func get_state() -> StringName:
		return &"boat_ready"

	func pause(_now_us: int, _reset_pressed: bool) -> Dictionary:
		pause_calls += 1
		return {"ok": true, "state": &"boat_ready", "events": [], "rhythm": {}, "catch_result": {}}

	func resume(_now_us: int, _reset_pressed: bool) -> Dictionary:
		resume_calls += 1
		return {"ok": true}


func _profile(id: StringName, bpm: int) -> Resource:
	var value = Profile.new()
	value.id = id
	value.bpm = bpm
	value.fish_weights = {&"crucian_carp": 1.0}
	return value


func _configured_world_controller() -> Dictionary:
	var root := Node.new()
	var canoe := FakeCanoe.new(); canoe.name = "Canoe"; root.add_child(canoe)
	var blend := FakeBlend.new(); blend.name = "Blend"; root.add_child(blend)
	blend.sample = Blend.sample([_profile(&"lake", 60)], [1.0]).value
	var content = WorldContent.new(); content.name = "Content"; root.add_child(content)
	var presenter := FakePresenter.new(); presenter.name = "Presenter"; root.add_child(presenter)
	var rig := FakeRig.new(); rig.name = "Rig"; root.add_child(rig)
	var rod_paths: Array[NodePath] = []
	for rod_id in content.rod_ids():
		var rod = SelectableRod.new()
		rod.name = String(rod_id)
		rod.rod_id = rod_id
		var visual := Node3D.new(); visual.name = "Visual"; rod.add_child(visual)
		rod.visual_root_path = ^"Visual"
		root.add_child(rod)
		rod_paths.append(NodePath("../%s" % rod.name))
	var controller = WorldController.new()
	controller.name = "Controller"
	controller.canoe_path = ^"../Canoe"
	controller.environment_blend_path = ^"../Blend"
	controller.presenter_path = ^"../Presenter"
	controller.first_person_rig_path = ^"../Rig"
	controller.content_provider_path = ^"../Content"
	controller.rod_paths = rod_paths
	controller.seed = 42
	root.add_child(controller)
	add_child_autofree(root)
	controller.resolve_references()
	assert_eq(controller._get_configuration_warnings(), PackedStringArray())
	return {"root": root, "controller": controller, "canoe": canoe, "blend": blend,
		"content": content, "presenter": presenter, "rig": rig}


func test_world_allows_docking_only_during_ordinary_sailing() -> void:
	var rig := _configured_world_controller()
	rig.controller.state = rig.controller.STATE_SAILING
	rig.controller.flow = null
	assert_true(rig.controller.can_dock())
	rig.controller.state = rig.controller.STATE_FISHING
	assert_false(rig.controller.can_dock())
	rig.controller.state = rig.controller.STATE_RESULT
	assert_false(rig.controller.can_dock())
	rig.controller.state = rig.controller.STATE_SAILING
	rig.controller.flow = FakeOutcomeFlow.new({})
	assert_false(rig.controller.can_dock())
	rig.controller.flow = null


func _install_fake_attempt(built: Dictionary, output: Dictionary) -> RefCounted:
	var controller: Node = built.controller
	assert_eq(controller.request_rod_selection(&"steady").kind, &"rod_equipped")
	var fake := FakeOutcomeFlow.new(output)
	controller.flow = fake
	controller.state = &"fishing"
	controller.action_gate.enter_flow()
	controller._attempt_origin_us = 0
	controller._attempt_beat_us = 1_000_000
	built.blend.frozen = true
	built.canoe.control_enabled = false
	return fake


func test_presenter_input_audio_contract_reports_each_missing_method_at_runtime_and_editor() -> void:
	for case in [
		{"presenter": PresenterMissingPresentInputAudio.new(),
			"method": "present_input_audio"},
		{"presenter": PresenterMissingAdvanceInputAudio.new(),
			"method": "advance_input_audio"},
		{"presenter": PresenterMissingResetInputAudio.new(),
			"method": "reset_input_audio"},
	]:
		var root := Node.new()
		var presenter: Node = case.presenter
		presenter.name = &"Presenter"
		root.add_child(presenter)
		var controller := CapturingWorldController.new()
		controller.name = &"Controller"
		controller.presenter_path = ^"../Presenter"
		root.add_child(controller)
		add_child_autofree(root)
		assert_false(controller.resolve_references(), case.method)
		var runtime_diagnostic := "\n".join(controller.wiring_errors)
		assert_true("presenter_path" in runtime_diagnostic, case.method)
		assert_true(case.method in runtime_diagnostic, case.method)
		var editor_warning := "\n".join(controller._get_configuration_warnings())
		assert_true("presenter_path" in editor_warning, case.method)
		assert_true(case.method in editor_warning, case.method)


func test_zone_influence_uses_inner_outer_xz_falloff() -> void:
	var zone = Zone.new()
	zone.profile = _profile(&"lake", 60)
	zone.inner_radius = 10.0
	zone.outer_radius = 20.0
	add_child_autofree(zone)
	assert_eq(zone.influence_at(Vector3.ZERO), 1.0)
	assert_almost_eq(zone.influence_at(Vector3(15.0, 999.0, 0.0)), 0.5, 0.0001)
	assert_eq(zone.influence_at(Vector3(20.0, 0.0, 0.0)), 0.0)
	assert_eq(zone._get_configuration_warnings(), PackedStringArray())


func test_blend_controller_freezes_last_sample_when_target_moves() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var target := Node3D.new()
	target.name = "Target"
	root.add_child(target)
	var lake = Zone.new()
	lake.name = "Lake"
	lake.profile = _profile(&"lake", 60)
	lake.inner_radius = 0.0
	lake.outer_radius = 20.0
	root.add_child(lake)
	var river = Zone.new()
	river.name = "River"
	river.position.x = 20.0
	river.profile = _profile(&"river", 90)
	river.inner_radius = 0.0
	river.outer_radius = 20.0
	root.add_child(river)
	var controller = BlendController.new()
	controller.name = "Blend"
	root.add_child(controller)
	controller.sample_target_path = ^"../Target"
	controller.zone_paths.assign([^"../Lake", ^"../River"])
	controller.blend_response = 1000.0
	var initial: Dictionary = controller.update_sample(1.0)
	assert_true(initial.ok)
	assert_eq(initial.value.dominant_profile.id, &"lake")
	controller.set_frozen(true)
	target.position.x = 20.0
	var frozen: Dictionary = controller.update_sample(1.0)
	assert_eq(frozen.value.dominant_profile.id, &"lake")
	controller.set_frozen(false)
	var moved: Dictionary = controller.update_sample(1.0)
	assert_eq(moved.value.dominant_profile.id, &"river")


func test_blend_controller_projects_flow_light_ambience_and_bpm() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var target := Node3D.new(); target.name = "Target"; root.add_child(target)
	var river = Zone.new(); river.name = "River"; river.profile = _profile(&"river", 90)
	river.inner_radius = 0.0; river.outer_radius = 20.0; root.add_child(river)
	var water := MeshInstance3D.new(); water.name = "Water"
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/stylized_water.gdshader")
	water.material_override = material; root.add_child(water)
	var world := WorldEnvironment.new(); world.name = "World"
	world.environment = Environment.new(); root.add_child(world)
	var ambience := AudioStreamPlayer.new(); ambience.name = "Ambience"; root.add_child(ambience)
	var controller = BlendController.new(); controller.name = "Blend"; root.add_child(controller)
	controller.sample_target_path = ^"../Target"
	controller.zone_paths.assign([^"../River"])
	controller.water_mesh_paths.assign([^"../Water"])
	controller.world_environment_path = ^"../World"
	controller.ambience_player_path = ^"../Ambience"
	var updated: Dictionary = controller.update_sample(1.0)
	assert_true(updated.ok)
	assert_eq(material.get_shader_parameter(&"flow_direction"), updated.value.flow_direction)
	assert_almost_eq(ambience.pitch_scale, 1.5, 0.0001)
	assert_true(updated.value.has("ambient_light_color"))
	assert_true(updated.value.has("ambient_light_energy"))
	if updated.value.has("ambient_light_color") and updated.value.has("ambient_light_energy"):
		assert_eq(world.environment.ambient_light_color, updated.value.ambient_light_color)
		assert_almost_eq(world.environment.ambient_light_energy,
			float(updated.value.ambient_light_energy), 0.0001)


func test_unwired_scene_nodes_name_every_critical_export() -> void:
	var blend = BlendController.new()
	add_child_autofree(blend)
	var blend_warning := "\n".join(blend._get_configuration_warnings())
	assert_true(blend_warning.contains("sample_target_path"))
	assert_true(blend_warning.contains("zone_paths"))
	var canoe = CanoeControllerScript.new()
	add_child_autofree(canoe)
	var canoe_warning := "\n".join(canoe._get_configuration_warnings())
	assert_true(canoe_warning.contains("body_path"))
	var rod = SelectableRod.new()
	var rod_warning := "\n".join(rod._get_configuration_warnings())
	assert_true(rod_warning.contains("rod_id"))
	assert_true(rod_warning.contains("visual_root_path"))
	rod.free()
	var meter = TensionMeter.new()
	var meter_warning := "\n".join(meter._get_configuration_warnings())
	assert_true(meter_warning.contains("marker_path"))
	meter.free()
	var line = FishingLine.new()
	var line_warning := "\n".join(line._get_configuration_warnings())
	assert_true(line_warning.contains("rod_tip_path"))
	assert_true(line_warning.contains("float_path"))
	line.free()
	var rig = FirstPersonRig.new()
	var rig_warning := "\n".join(rig._get_configuration_warnings())
	for property_name in ["camera_path", "hands_root_path", "rod_mount_path",
			"card_rail_path", "tension_meter_path"]:
		assert_true(rig_warning.contains(property_name), property_name)
	rig.free()


func test_canoe_controller_reports_missing_input_actions_once_without_polling_them() -> void:
	var action_names: Array[StringName] = [
		&"canoe_forward", &"canoe_reverse", &"canoe_turn_left", &"canoe_turn_right",
	]
	var originals: Dictionary = {}
	for action in action_names:
		if InputMap.has_action(action):
			originals[action] = InputMap.action_get_events(action).duplicate(true)
			InputMap.erase_action(action)
		else:
			originals[action] = null
	var root := Node3D.new()
	var body := CharacterBody3D.new(); body.name = "Body"; root.add_child(body)
	var controller := CapturingCanoeController.new()
	controller.name = "Controller"; controller.body_path = ^"../Body"; root.add_child(controller)
	add_child_autofree(root)
	controller._physics_process(1.0 / 60.0)
	controller._physics_process(1.0 / 60.0)
	assert_eq(controller.missing_input_actions(), action_names)
	assert_eq(controller.missing_action_reports, 1)
	for action in action_names:
		if originals[action] != null:
			InputMap.add_action(action)
			for event in originals[action]:
				InputMap.action_add_event(action, event)


func test_player_view_steering_maps_a_left_and_d_right() -> void:
	var controller: Node = CanoeControllerScript.new()
	assert_true(controller.has_method(&"player_view_turn_axis"))
	if not controller.has_method(&"player_view_turn_axis"):
		controller.free()
		return
	var tuning: Dictionary = controller._tuning()
	var left_axis: float = controller.call(&"player_view_turn_axis", 1.0, 0.0)
	var right_axis: float = controller.call(&"player_view_turn_axis", 0.0, 1.0)
	controller.free()
	var left: Dictionary = CanoeMotionModelScript.step(
		2.0, 0.0, Vector2(left_axis, 0.0), 0.5, tuning)
	var right: Dictionary = CanoeMotionModelScript.step(
		2.0, 0.0, Vector2(right_axis, 0.0), 0.5, tuning)
	assert_lt((-Basis(Vector3.UP, left.heading).z).x, 0.0)
	assert_gt((-Basis(Vector3.UP, right.heading).z).x, 0.0)


func test_selectable_rod_emits_only_for_selectable_left_press() -> void:
	var rod = SelectableRod.new()
	rod.rod_id = &"steady"
	var visual := Node3D.new()
	visual.name = "Visual"
	rod.add_child(visual)
	rod.visual_root_path = ^"Visual"
	add_child_autofree(rod)
	var selections: Array[StringName] = []
	rod.selection_requested.connect(func(rod_id: StringName) -> void: selections.append(rod_id))
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true
	rod._on_input_event(null, left, Vector3.ZERO, Vector3.UP, 0)
	assert_eq(selections, [&"steady"])
	rod.set_selectable(false)
	rod._on_input_event(null, left, Vector3.ZERO, Vector3.UP, 0)
	assert_eq(selections, [&"steady"])


func test_unavailable_rod_is_hidden_and_cannot_receive_selection() -> void:
	var rod = SelectableRod.new()
	rod.rod_id = &"responsive"
	var visual := Node3D.new()
	visual.name = "Visual"
	rod.add_child(visual)
	rod.visual_root_path = ^"Visual"
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = BoxShape3D.new()
	rod.add_child(collision)
	add_child_autofree(rod)
	var selections: Array[StringName] = []
	rod.selection_requested.connect(
		func(rod_id: StringName) -> void: selections.append(rod_id))
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true

	rod.set_available(false)
	assert_false(rod.visible)
	assert_false(rod.input_ray_pickable)
	assert_eq(rod.collision_layer, 0)
	rod._on_input_event(null, left, Vector3.ZERO, Vector3.UP, 0)
	assert_true(selections.is_empty())

	rod.set_available(true)
	assert_true(rod.visible)
	assert_true(rod.input_ray_pickable)
	assert_ne(rod.collision_layer, 0)
	rod._on_input_event(null, left, Vector3.ZERO, Vector3.UP, 0)
	assert_eq(selections, [&"responsive"])


func test_world_exposes_only_owned_rods_and_rejects_unowned_selection() -> void:
	var built := _configured_world_controller()
	var controller: Node = built.controller
	var configured: Dictionary = controller.configure_owned_rods([&"steady"])
	assert_true(configured.ok)
	assert_true(built.root.get_node(^"steady").visible)
	assert_false(built.root.get_node(^"responsive").visible)
	assert_eq(controller.request_rod_selection(&"responsive").error,
		&"rod_not_owned")
	assert_eq(controller.request_rod_selection(&"steady").kind,
		&"rod_equipped")

	assert_true(controller.configure_owned_rods(
		[&"steady", &"responsive"]).ok)
	assert_true(built.root.get_node(^"responsive").visible)
	assert_eq(controller.request_rod_selection(&"responsive").kind,
		&"rod_equipped")


func test_meter_line_and_rig_can_be_wired_without_scene_paths_baked_into_scripts() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var marker := Node3D.new()
	marker.name = "Marker"
	root.add_child(marker)
	var meter = TensionMeter.new()
	meter.name = "Meter"
	meter.marker_path = ^"../Marker"
	meter.travel_distance = 2.0
	root.add_child(meter)
	assert_eq(meter._get_configuration_warnings(), PackedStringArray())
	meter.set_ratios(1.0, 0.0)
	assert_eq(marker.position.x, 2.0)
	meter.snap_terminal(&"escaped")
	assert_eq(marker.position.x, -2.0)
	meter.apply_stamina_event({"player_ratio": 0.8, "fish_ratio": 0.8,
		"player_delta_ratio": 0.0, "fish_delta_ratio": -0.1})
	var impulse_position := marker.position.x
	meter.set_ratios(0.8, 0.8)
	assert_eq(marker.position.x, impulse_position)

	var tip := Node3D.new()
	tip.name = "Tip"
	root.add_child(tip)
	var float_node := Node3D.new()
	float_node.name = "Float"
	float_node.position = Vector3(1.0, 2.0, 3.0)
	root.add_child(float_node)
	var line = FishingLine.new()
	line.name = "Line"
	line.rod_tip_path = ^"../Tip"
	line.float_path = ^"../Float"
	root.add_child(line)
	float_node.visible = false
	line._process(0.0)
	assert_false(line.visible)
	float_node.visible = true
	line._process(0.0)
	assert_true(line.visible)
	line.redraw()
	assert_eq(line._get_configuration_warnings(), PackedStringArray())
	assert_eq(line.mesh.get_surface_count(), 1)
	var thin_aabb: AABB = line.mesh.get_aabb()
	line.line_width = 4.0
	line.redraw()
	var thick_aabb: AABB = line.mesh.get_aabb()
	assert_gt(thick_aabb.size.length(), thin_aabb.size.length())

	var camera := Camera3D.new(); camera.name = "Camera"; root.add_child(camera)
	var hands := Node3D.new(); hands.name = "Hands"; root.add_child(hands)
	var mount := Node3D.new(); mount.name = "Mount"; root.add_child(mount)
	var rail := Node3D.new(); rail.name = "Rail"; root.add_child(rail)
	var rig = FirstPersonRig.new()
	rig.name = "Rig"
	rig.camera_path = ^"../Camera"
	rig.hands_root_path = ^"../Hands"
	rig.rod_mount_path = ^"../Mount"
	rig.card_rail_path = ^"../Rail"
	rig.tension_meter_path = ^"../Meter"
	root.add_child(rig)
	assert_eq(rig._get_configuration_warnings(), PackedStringArray())
	rig.show_sailing()
	assert_false(hands.visible)
	assert_false(rail.visible)
	var rod_visual := Node3D.new()
	rod_visual.name = "RodVisual"
	rod_visual.position = Vector3(4.0, 5.0, 6.0)
	root.add_child(rod_visual)
	var rack_transform := rod_visual.transform
	rig.begin_fishing(rod_visual)
	assert_true(hands.visible)
	assert_true(rail.visible)
	assert_eq(rod_visual.global_transform, mount.global_transform)
	rig.show_sailing()
	assert_eq(rod_visual.get_parent(), root)
	assert_ne(rod_visual.transform, rack_transform)
	assert_true(hands.visible)
	var return_tween: Variant = rig.get("_rod_return_tween")
	assert_not_null(return_tween)
	if return_tween == null:
		return
	return_tween.custom_step(0.11)
	assert_true(hands.visible)
	return_tween.custom_step(0.12)
	assert_eq(rod_visual.transform, rack_transform)
	assert_false(hands.visible)
	assert_eq(hands.transform, rig.get("_hands_baseline"))
	assert_true(rod_visual.visible)
	rig.begin_fishing(rod_visual)
	rig.show_sailing()
	var repeated_tween: Variant = rig.get("_rod_return_tween")
	assert_not_null(repeated_tween)
	if repeated_tween == null:
		return
	repeated_tween.custom_step(1.0)
	assert_eq(rod_visual.transform, rack_transform)
	assert_false(hands.visible)
	assert_eq(hands.transform, rig.get("_hands_baseline"))
	rig.apply_event({"type": &"phase_changed", "state": &"casting"})
	var cast_angle := mount.rotation.x
	assert_ne(cast_angle, 0.0)
	rig.apply_event({"type": &"phase_changed", "state": &"waiting"})
	var wait_angle := mount.rotation.x
	assert_ne(wait_angle, cast_angle)
	rig.apply_event({"type": &"phase_changed", "state": &"reeling"})
	assert_ne(mount.rotation.x, wait_angle)


func test_rod_click_only_equips_and_hidden_space_spell_starts_the_attempt() -> void:
	var built := _configured_world_controller()
	var controller = built.controller
	built.canoe.speed = 1.0
	assert_eq(controller.request_rod_selection(&"steady").error, &"canoe_moving")
	built.canoe.speed = 0.0
	var equipped: Dictionary = controller.request_rod_selection(&"steady")
	assert_eq(equipped.kind, &"rod_equipped")
	assert_eq(controller.state, &"sailing")
	assert_false(built.blend.frozen)
	assert_true(built.canoe.control_enabled)
	controller.start_world_for_test(0, 60.0)
	controller.advance_world_for_test(0)
	assert_false(controller.cast_snapshot_for_test(0).visible)
	assert_eq(controller.handle_fishing_edge(0, true).kind, &"cast_input")
	assert_eq(controller.handle_fishing_edge(1_000_000, false).kind, &"cast_input")
	controller.advance_world_for_test(2_000_000)
	assert_true(controller.cast_snapshot_for_test(2_000_000).visible)
	assert_eq(controller.handle_fishing_edge(2_000_000, true).kind, &"cast_input")
	assert_eq(controller.handle_fishing_edge(2_010_000, false).kind, &"cast_input")
	assert_eq(controller.handle_fishing_edge(3_000_000, true).kind, &"cast_input")
	assert_eq(controller.handle_fishing_edge(3_010_000, false).kind, &"cast_input")
	controller.advance_world_for_test(4_000_000)
	assert_eq(controller.state, &"fishing")
	assert_true(built.blend.frozen)
	assert_false(built.canoe.control_enabled)
	assert_eq(controller.flow._raw_inputs.size(), 0)
	assert_eq(controller.attempt_snapshot.domain_environment.bpm, 60)
	assert_eq(built.rig.fishing_calls, 1)
	assert_eq(controller.action_gate.owner(), &"flow")
	assert_eq(controller.flow.timing_snapshot(4_000_000).absolute_beat, 4)


func test_movement_cancels_cast_progress_and_world_beat_identity_continues() -> void:
	var built := _configured_world_controller()
	var controller = built.controller
	built.canoe.speed = 0.0
	controller.start_world_for_test(0, 60.0)
	controller.advance_world_for_test(0)
	assert_eq(controller.handle_fishing_edge(0, true).kind, &"cast_input")
	assert_eq(controller.handle_fishing_edge(1_000_000, false).kind, &"cast_input")
	controller.advance_world_for_test(1_000_000)
	assert_eq(controller.cast_snapshot_for_test(1_000_000).progress_index, 1)
	var resets_before_movement: int = built.presenter.input_resets
	built.canoe.speed = 0.1
	controller.advance_world_for_test(2_000_000)
	assert_true(controller.cast_snapshot_for_test(2_000_000).is_empty())
	assert_eq(controller.world_snapshot_for_test(2_000_000).absolute_beat, 2)
	assert_eq(controller.state, &"sailing")
	assert_gt(built.presenter.input_resets, resets_before_movement)


func test_world_controller_routes_hold_context_but_non_rhythm_owners_are_silent() -> void:
	var built := _configured_world_controller()
	built.canoe.speed = 0.0
	built.controller.request_rod_selection(&"steady")
	built.controller.start_world_for_test(0, 60.0)
	built.controller.advance_world_for_test(0)
	built.controller.handle_fishing_edge(0, true)
	built.controller.handle_fishing_edge(100_000, false)
	assert_eq(built.presenter.input_messages.size(), 2)
	if built.presenter.input_messages.size() < 2:
		return
	assert_eq(built.presenter.input_messages[0].edge, &"press")
	assert_eq(built.presenter.input_messages[0].card_type, &"hold")
	assert_eq(built.presenter.input_messages[0].beat_duration_us, 1_000_000)
	assert_eq(built.presenter.input_messages[1].edge, &"release")

	var silent := _configured_world_controller()
	silent.canoe.speed = 1.0
	silent.controller.handle_fishing_edge(0, true)
	assert_eq(silent.presenter.input_messages, [])
	silent.controller.state = &"selection"
	silent.controller.action_gate.begin_selection(&"steady")
	silent.controller.handle_fishing_edge(100_000, true)
	assert_eq(silent.presenter.input_messages, [])
	silent.controller.state = &"fishing"
	silent.controller.action_gate.enter_count_in()
	silent.controller.handle_fishing_edge(200_000, true)
	assert_eq(silent.presenter.input_messages, [])
	silent.controller.state = &"result"
	silent.controller.action_gate.enter_result()
	silent.controller.handle_fishing_edge(1_000_000, true)
	assert_eq(silent.presenter.input_messages, [])


func test_stopped_out_of_window_cast_press_still_routes_physical_input_audio() -> void:
	var built := _configured_world_controller()
	built.canoe.speed = 0.0
	built.controller.request_rod_selection(&"steady")
	built.controller.start_world_for_test(0, 60.0)
	built.controller.advance_world_for_test(0)
	var routed: Dictionary = built.controller.handle_fishing_edge(500_000, true)
	assert_eq(routed.kind, &"cast_input")
	assert_eq(built.presenter.input_messages.size(), 1)
	if built.presenter.input_messages.is_empty():
		return
	assert_eq(built.presenter.input_messages[0].edge, &"press")
	assert_eq(built.presenter.input_messages[0].timestamp_us, 500_000)
	assert_eq(built.presenter.input_messages[0].card_type, &"hold")


func test_active_flow_routes_current_card_and_falls_back_to_tap_without_one() -> void:
	var built := _configured_world_controller()
	var fake = _install_fake_attempt(built, {"ok": true, "state": &"waiting",
		"events": [], "rhythm": {}, "catch_result": {}})
	fake.timing_cards = [&"hold"]
	fake.timing_card_index = 0
	built.controller.handle_fishing_edge(0, true)
	built.controller.handle_fishing_edge(100_000, false)
	assert_eq(built.presenter.input_messages.size(), 2)
	if built.presenter.input_messages.size() < 2:
		return
	assert_eq(built.presenter.input_messages[0].edge, &"press")
	assert_eq(built.presenter.input_messages[0].card_type, &"hold")
	assert_eq(built.presenter.input_messages[0].beat_duration_us, 1_000_000)
	assert_eq(built.presenter.input_messages[1].edge, &"release")
	fake.timing_cards = []
	fake.timing_card_index = -1
	built.controller.handle_fishing_edge(200_000, true)
	assert_eq(built.presenter.input_messages.size(), 3)
	if built.presenter.input_messages.size() < 3:
		return
	assert_eq(built.presenter.input_messages[2].card_type, &"tap")


func test_failed_begin_attempt_clears_cast_owner_and_keeps_followup_space_silent() -> void:
	var built := _configured_world_controller()
	var controller: Node = built.controller
	built.canoe.speed = 0.0
	assert_eq(controller.request_rod_selection(&"steady").kind, &"rod_equipped")
	controller.start_world_for_test(0, 60.0)
	controller.advance_world_for_test(0)
	controller.handle_fishing_edge(0, true)
	controller.handle_fishing_edge(1_000_000, false)
	controller.advance_world_for_test(2_000_000)
	controller.handle_fishing_edge(2_000_000, true)
	controller.handle_fishing_edge(2_010_000, false)
	controller.handle_fishing_edge(3_000_000, true)
	controller.handle_fishing_edge(3_010_000, false)
	built.blend.sample = {}
	var resets_before_failure: int = built.presenter.input_resets
	var failed: Dictionary = controller.advance_world_for_test(4_000_000)
	assert_false(failed.ok)
	assert_eq(controller.state, &"sailing")
	assert_eq(controller.action_gate.owner(), &"sailing")
	assert_gt(built.presenter.input_resets, resets_before_failure)
	assert_true(controller.cast_snapshot_for_test(4_000_000).is_empty())
	assert_null(controller._cast_grid)
	var messages_after_cancellation: int = built.presenter.input_messages.size()
	var followup: Dictionary = controller.handle_fishing_edge(4_100_000, true)
	assert_false(followup.ok)
	assert_eq(built.presenter.input_messages.size(), messages_after_cancellation)
	if followup.ok:
		return
	assert_eq(followup.get("error", &""), &"cast_not_ready")


func test_audio_time_and_lifecycle_reset_are_forwarded() -> void:
	var built := _configured_world_controller()
	built.canoe.speed = 0.0
	built.controller.start_world_for_test(0, 60.0)
	built.controller.advance_world_for_test(250_000)
	assert_true(250_000 in built.presenter.input_advances)
	var advances_before_rejected_time: int = built.presenter.input_advances.size()
	assert_false(built.controller.advance_world_for_test(200_000).ok)
	assert_eq(built.presenter.input_advances.size(), advances_before_rejected_time)
	var before: int = built.presenter.input_resets
	built.canoe.speed = 0.1
	built.controller.advance_world_for_test(500_000)
	assert_gt(built.presenter.input_resets, before)
	before = built.presenter.input_resets
	built.controller._cancel_selection()
	assert_gt(built.presenter.input_resets, before)


func test_three_outcomes_hold_four_beats_and_only_caught_emits_reward() -> void:
	for case in [
		{"outcome": &"caught", "event": {"type": &"fish_revealed"},
			"catch": {"fish_id": &"fixture_carp", "price": 10}, "reward_count": 1},
		{"outcome": &"recalled", "event": {"type": &"line_recalled", "outcome": &"recalled"},
			"catch": {}, "reward_count": 0},
		{"outcome": &"escaped", "event": {"type": &"fish_escaped", "outcome": &"escaped"},
			"catch": {}, "reward_count": 0},
	]:
		var built := _configured_world_controller()
		var controller = built.controller
		_install_fake_attempt(built, {"ok": true, "state": &"boat_ready",
			"events": [case.event], "rhythm": {}, "catch_result": case.catch})
		var rewards: Array[Dictionary] = []
		var returns: Array[StringName] = []
		controller.catch_ready.connect(func(result: Dictionary) -> void: rewards.append(result.duplicate(true)))
		controller.returned_to_sailing.connect(func(outcome: StringName) -> void: returns.append(outcome))
		var resets_before_result: int = built.presenter.input_resets
		controller.advance_for_test(2_000_000)
		assert_eq(controller.state, &"result", case.outcome)
		assert_gt(built.presenter.input_resets, resets_before_result, case.outcome)
		assert_eq(built.rig.results, [case.outcome])
		assert_eq(rewards.size(), case.reward_count)
		assert_true(built.blend.frozen)
		controller.advance_for_test(5_999_999)
		assert_eq(controller.state, &"result")
		var resets_before_return: int = built.presenter.input_resets
		controller.advance_for_test(6_000_000)
		assert_eq(controller.state, &"sailing")
		assert_gt(built.presenter.input_resets, resets_before_return, case.outcome)
		assert_eq(returns, [case.outcome])
		assert_false(built.blend.frozen)
		assert_true(built.canoe.control_enabled)
		assert_null(controller.flow)


func test_world_content_rods_are_nontrivial() -> void:
	var content = WorldContent.new()
	assert_eq(content.settings().perfect_window_us, 70_000)
	assert_eq(content.settings().good_window_us, 140_000)
	assert_eq(content.settings().latency_offset_us, 0)
	assert_eq(content.rod_ids(), [&"steady", &"responsive"])
	assert_eq(content._get_configuration_warnings(), PackedStringArray())
	assert_eq(content.rod_for(&"steady").cast_pattern,
		[&"hold", &"rest", &"tap", &"tap"])
	assert_eq(content.rod_for(&"steady").reel_pattern,
		[&"tap", &"tap", &"hold", &"rest"])
	assert_eq(content.rod_for(&"responsive").cast_pattern,
		[&"tap", &"double", &"triple", &"rest"])
	assert_eq(content.rod_for(&"responsive").reel_pattern,
		[&"triple", &"double", &"tap", &"hold"])
	for rod_id in content.rod_ids():
		var rod: RefCounted = content.rod_for(rod_id)
		assert_eq(rod.cast_pattern.size(), 4)
		assert_eq(rod.reel_pattern.size(), 4)
		assert_true(rod.validate().ok)
	assert_eq(content.catalog().keys(), [
		&"catfish", &"crucian_carp", &"snakehead", &"stream_trout",
	])
	assert_false(content.catalog().has(&"fixture_carp"))
	content.free()


func test_world_controller_ignores_focus_notifications_by_default() -> void:
	var built := _configured_world_controller()
	var controller = built.controller
	var fake := _install_fake_attempt(built, {"ok": true, "state": &"waiting",
		"events": [], "rhythm": {}, "catch_result": {}})
	controller._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	controller._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(fake.pause_calls, 0)
	assert_eq(fake.resume_calls, 0)


func test_world_controller_ready_does_not_start_runtime_when_disabled() -> void:
	var controller := EditorWorldController.new()
	controller._ready()
	assert_null(controller._world_clock)
	controller.free()


func test_world_controller_opt_in_focus_notifications_are_idempotent() -> void:
	var built := _configured_world_controller()
	var controller = built.controller
	controller.set("pause_on_focus_loss", true)
	var fake := _install_fake_attempt(built, {"ok": true, "state": &"waiting",
		"events": [], "rhythm": {}, "catch_result": {}})
	var resets_before_focus_loss: int = built.presenter.input_resets
	controller._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_gt(built.presenter.input_resets, resets_before_focus_loss)
	var resets_after_focus_loss: int = built.presenter.input_resets
	controller._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_eq(built.presenter.input_resets, resets_after_focus_loss)
	controller._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	controller._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(fake.pause_calls, 1)
	assert_eq(fake.resume_calls, 1)


func test_world_controller_ignores_keyboard_echo_for_preserved_action_mapping() -> void:
	const TEST_ACTION := &"test_fishing_echo"
	if InputMap.has_action(TEST_ACTION):
		InputMap.erase_action(TEST_ACTION)
	InputMap.add_action(TEST_ACTION)
	var binding := InputEventKey.new()
	binding.physical_keycode = KEY_F
	InputMap.action_add_event(TEST_ACTION, binding)
	var built := _configured_world_controller()
	var controller: Node = built.controller
	controller.fishing_action = TEST_ACTION
	built.canoe.speed = 0.0
	controller.request_rod_selection(&"steady")
	controller.start_world_for_test(0, 60.0)
	controller.advance_world_for_test(0)
	controller.handle_fishing_edge(0, true)
	var press := InputEventKey.new(); press.physical_keycode = KEY_F; press.pressed = true
	var echo := InputEventKey.new(); echo.physical_keycode = KEY_F; echo.pressed = true; echo.echo = true
	var release := InputEventKey.new(); release.physical_keycode = KEY_F; release.pressed = false
	assert_eq(controller._fishing_edge(press), true)
	assert_null(controller._fishing_edge(echo))
	assert_eq(controller._fishing_edge(release), false)
	var input_messages_before_echo: Array[Dictionary] = built.presenter.input_messages.duplicate(true)
	controller._unhandled_input(echo)
	assert_eq(built.presenter.input_messages, input_messages_before_echo)
	InputMap.erase_action(TEST_ACTION)


func test_result_focus_pause_shifts_deadline_and_preserves_four_visible_beats() -> void:
	var built := _configured_world_controller()
	var controller = built.controller
	controller.set("pause_on_focus_loss", true)
	_install_fake_attempt(built, {"ok": true, "state": &"boat_ready",
		"events": [{"type": &"fish_escaped"}], "rhythm": {}, "catch_result": {}})
	controller.advance_for_test(2_000_000)
	assert_eq(controller.state, &"result")
	controller.handle_focus_change_for_test(3_000_000, false)
	controller.advance_for_test(10_000_000)
	assert_eq(controller.state, &"result")
	controller.handle_focus_change_for_test(10_000_000, true)
	controller.advance_for_test(12_999_999)
	assert_eq(controller.state, &"result")
	controller.advance_for_test(13_000_000)
	assert_eq(controller.state, &"sailing")
