extends GutTest

const MODEL_PATH := "res://scripts/presentation/camera_transition_model.gd"


func _model() -> RefCounted:
	if not ResourceLoader.exists(MODEL_PATH):
		assert_true(false, "CameraTransitionModel script must exist")
		return null
	return load(MODEL_PATH).new()


func test_virtual_time_reaches_midpoint_and_exact_endpoint_while_locked() -> void:
	var model := _model()
	if model == null:
		return
	var start := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var midpoint := Transform3D(Basis.IDENTITY, Vector3(4, 3, 0))
	var finish := Transform3D(Basis.IDENTITY, Vector3(8, 0, 0))
	assert_eq(model.begin(start, finish, 1.0, midpoint, true),
		{"ok": true})
	assert_true(model.is_locked())
	var half: Dictionary = model.advance(0.5)
	assert_eq(half.transform, midpoint)
	assert_true(half.active)
	var end: Dictionary = model.advance(0.5)
	assert_eq(end.transform, finish)
	assert_true(end.completed)
	assert_false(model.is_locked())


func test_linear_transition_rejects_overlap_and_cancel_returns_stable_start() -> void:
	var model := _model()
	if model == null:
		return
	var start := Transform3D(Basis.from_euler(Vector3(0, 0.2, 0)),
		Vector3(1, 2, 3))
	var finish := Transform3D(Basis.IDENTITY, Vector3(9, 2, 3))
	assert_true(model.begin(start, finish, 2.0).ok)
	assert_eq(model.begin(start, finish, 2.0),
		{"ok": false, "error": &"transition_locked"})
	var sample: Dictionary = model.advance(1.0)
	assert_eq(sample.transform.origin, Vector3(5, 2, 3))
	assert_eq(model.cancel(), {"ok": true, "transform": start})
	assert_false(model.is_locked())


func test_invalid_time_reverse_time_and_reset_are_stable() -> void:
	var model := _model()
	if model == null:
		return
	var stable := Transform3D(Basis.IDENTITY, Vector3(2, 1, 0))
	assert_eq(model.begin(stable, Transform3D.IDENTITY, 0.0),
		{"ok": false, "error": &"invalid_duration"})
	assert_true(model.begin(stable, Transform3D.IDENTITY, 1.0).ok)
	assert_eq(model.advance(-0.1),
		{"ok": false, "error": &"invalid_delta"})
	assert_eq(model.reset(stable), {"ok": true, "transform": stable})
	assert_false(model.is_locked())
