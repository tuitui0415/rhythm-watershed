extends GutTest

const CONTROLLER_PATH := "res://scripts/dock/docking_controller.gd"


class FakeCanoeController extends Node:
	var enabled := true

	func set_control_enabled(value: bool) -> void:
		enabled = value


func _docking_script() -> Script:
	if not ResourceLoader.exists(CONTROLLER_PATH):
		assert_true(false, "DockingController script must exist")
		return null
	return load(CONTROLLER_PATH)


func _rig() -> Dictionary:
	var root := Node3D.new()
	add_child_autofree(root)
	var body := CharacterBody3D.new(); body.name = "Body"; root.add_child(body)
	var canoe_controller := FakeCanoeController.new()
	canoe_controller.name = "CanoeController"; root.add_child(canoe_controller)
	var target := Marker3D.new()
	target.name = "Target"
	target.global_transform = Transform3D(Basis.IDENTITY, Vector3(8, 2, -4))
	root.add_child(target)
	var trigger := Area3D.new(); trigger.name = "Trigger"; root.add_child(trigger)
	var disembark := Area3D.new(); disembark.name = "Disembark"; root.add_child(disembark)
	var script := _docking_script()
	if script == null:
		return {"root": root}
	var docking: Node = script.new()
	docking.name = "Docking"
	docking.trigger_path = ^"../Trigger"
	docking.alignment_target_path = ^"../Target"
	docking.disembark_target_path = ^"../Disembark"
	docking.alignment_seconds = 1.0
	docking.process_automatically = false
	root.add_child(docking)
	return {"root": root, "body": body, "canoe_controller": canoe_controller,
		"target": target, "trigger": trigger, "disembark": disembark, "docking": docking}


func test_alignment_locks_control_and_reaches_exact_target() -> void:
	var rig := _rig()
	if not rig.has("docking"):
		return
	assert_true(rig.docking.bind_runtime(rig.body, rig.canoe_controller).ok)
	assert_true(rig.docking.request_alignment().ok)
	assert_false(rig.canoe_controller.enabled)
	var midpoint: Dictionary = rig.docking.advance_virtual(0.5)
	assert_true(midpoint.ok)
	assert_false(midpoint.completed)
	var completed: Dictionary = rig.docking.advance_virtual(0.5)
	assert_true(completed.completed)
	assert_eq(rig.body.global_transform, rig.target.global_transform)
	assert_true(rig.disembark.visible)
	assert_true(rig.disembark.input_ray_pickable)


func test_body_trigger_is_never_mouse_pickable_but_keeps_physics_layer() -> void:
	var rig := _rig()
	if not rig.has("docking"):
		return
	rig.trigger.input_ray_pickable = true
	rig.trigger.collision_layer = 8
	assert_true(rig.docking.bind_runtime(rig.body, rig.canoe_controller).ok)
	assert_false(rig.trigger.input_ray_pickable)
	assert_eq(rig.trigger.collision_layer, 8)
	var requests := [0]
	rig.docking.docking_requested.connect(func() -> void: requests[0] += 1)
	rig.trigger.body_entered.emit(rig.body)
	assert_eq(requests[0], 1)


func test_trigger_emits_only_for_bound_canoe_and_restore_reenables_control() -> void:
	var rig := _rig()
	if not rig.has("docking"):
		return
	var requests := [0]
	rig.docking.docking_requested.connect(func() -> void: requests[0] += 1)
	assert_true(rig.docking.bind_runtime(rig.body, rig.canoe_controller).ok)
	var other_canoe := CharacterBody3D.new()
	rig.root.add_child(other_canoe)
	rig.docking._on_trigger_body_entered(other_canoe)
	assert_eq(requests[0], 0)
	rig.docking._on_trigger_body_entered(rig.body)
	assert_eq(requests[0], 1)
	assert_true(rig.docking.request_alignment().ok)
	assert_true(rig.docking.restore_sailing().ok)
	assert_true(rig.canoe_controller.enabled)
	assert_false(rig.disembark.visible)


func test_invalid_delta_and_overlapping_alignment_leave_the_current_sample_unchanged() -> void:
	var rig := _rig()
	if not rig.has("docking"):
		return
	assert_true(rig.docking.bind_runtime(rig.body, rig.canoe_controller).ok)
	assert_true(rig.docking.request_alignment().ok)
	var origin: Transform3D = rig.body.global_transform
	assert_eq(rig.docking.advance_virtual(-0.1).error, &"invalid_delta")
	assert_eq(rig.body.global_transform, origin)
	assert_eq(rig.docking.advance_virtual(NAN).error, &"invalid_delta")
	assert_eq(rig.body.global_transform, origin)
	assert_eq(rig.docking.request_alignment().error, &"alignment_locked")
	assert_eq(rig.body.global_transform, origin)


func test_disembark_click_emits_only_after_exact_completion() -> void:
	var rig := _rig()
	if not rig.has("docking"):
		return
	var requests := [0]
	rig.docking.disembark_requested.connect(func() -> void: requests[0] += 1)
	assert_true(rig.docking.bind_runtime(rig.body, rig.canoe_controller).ok)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	rig.docking._on_disembark_target_input_event(null, click, Vector3.ZERO, Vector3.UP, 0)
	assert_eq(requests[0], 0)
	assert_true(rig.docking.request_alignment().ok)
	assert_true(rig.docking.advance_virtual(1.0).completed)
	rig.docking._on_disembark_target_input_event(null, click, Vector3.ZERO, Vector3.UP, 0)
	assert_eq(requests[0], 1)


func test_unbind_clears_old_runtime_and_rebinds_one_new_canoe() -> void:
	var rig := _rig()
	if not rig.has("docking"):
		return
	var requests := [0]
	rig.docking.docking_requested.connect(func() -> void: requests[0] += 1)
	assert_true(rig.docking.bind_runtime(rig.body, rig.canoe_controller).ok)
	assert_true(rig.docking.request_alignment().ok)
	assert_true(rig.docking.advance_virtual(1.0).completed)
	assert_true(rig.disembark.visible)
	assert_true(rig.disembark.input_ray_pickable)

	rig.docking.unbind_runtime()

	var trigger_callback := Callable(
		rig.docking, "_on_trigger_body_entered")
	assert_false(rig.trigger.is_connected(&"body_entered", trigger_callback))
	rig.trigger.body_entered.emit(rig.body)
	assert_eq(requests[0], 0)
	assert_false(rig.disembark.visible)
	assert_false(rig.disembark.input_ray_pickable)
	assert_eq(rig.docking.advance_virtual(0.1),
		{"ok": false, "error": &"runtime_not_bound"})
	assert_eq(rig.docking.request_alignment(),
		{"ok": false, "error": &"runtime_not_bound"})

	var second_body := CharacterBody3D.new()
	second_body.name = "SecondBody"
	rig.root.add_child(second_body)
	var second_controller := FakeCanoeController.new()
	second_controller.name = "SecondController"
	rig.root.add_child(second_controller)
	assert_true(rig.docking.bind_runtime(
		second_body, second_controller).ok)
	assert_true(rig.docking.bind_runtime(
		second_body, second_controller).ok)
	rig.trigger.body_entered.emit(rig.body)
	assert_eq(requests[0], 0)
	rig.trigger.body_entered.emit(second_body)
	assert_eq(requests[0], 1)


func test_unwired_controller_names_every_required_reference() -> void:
	var script := _docking_script()
	if script == null:
		return
	var docking: Node = script.new()
	var warnings := "\n".join(docking._get_configuration_warnings())
	assert_true(warnings.contains("trigger_path"))
	assert_true(warnings.contains("alignment_target_path"))
	assert_true(warnings.contains("disembark_target_path"))
	docking.free()
