extends GutTest

const CONTROLLER_PATH := "res://scripts/presentation/camera_transition_controller.gd"


func _controller_script() -> Script:
	if not ResourceLoader.exists(CONTROLLER_PATH):
		assert_true(false, "CameraTransitionController script must exist")
		return null
	return load(CONTROLLER_PATH)


func test_controller_applies_virtual_samples_and_emits_lock_contract() -> void:
	var script := _controller_script()
	if script == null:
		return
	var controller: Node = script.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	controller.add_child(camera)
	controller.camera_path = NodePath("Camera")
	controller.transition_seconds = 0.6
	watch_signals(controller)
	var finish := Transform3D(Basis.IDENTITY, Vector3(6, 2, 4))
	assert_true(controller.request_transition(finish).ok)
	assert_signal_emitted_with_parameters(controller,
		"interaction_lock_changed", [true])
	assert_false(controller.request_transition(finish).ok)
	controller.advance_virtual(0.3)
	assert_eq(camera.transform.origin, Vector3(3, 1, 2))
	controller.advance_virtual(0.3)
	assert_eq(camera.transform, finish)
	assert_signal_emitted_with_parameters(controller,
		"interaction_lock_changed", [false])
	assert_signal_emitted(controller, "transition_completed")
	controller.free()


func test_cancel_restores_the_transition_start_and_unwired_warns() -> void:
	var script := _controller_script()
	if script == null:
		return
	var unwired: Node = script.new()
	assert_has(unwired._get_configuration_warnings(),
		"Assign camera_path to a Camera3D.")
	unwired.free()

	var controller: Node = script.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(1, 2, 3))
	controller.add_child(camera)
	controller.camera_path = NodePath("Camera")
	assert_true(controller.request_transition(
		Transform3D(Basis.IDENTITY, Vector3(8, 2, 3))).ok)
	controller.advance_virtual(0.2)
	assert_eq(controller.cancel_transition(),
		{"ok": true, "transform": Transform3D(Basis.IDENTITY, Vector3(1, 2, 3))})
	assert_eq(camera.transform.origin, Vector3(1, 2, 3))
	controller.free()
