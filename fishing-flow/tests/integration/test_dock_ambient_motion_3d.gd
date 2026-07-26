extends GutTest

const MOTION_PATH := "res://scripts/dock/dock_ambient_motion_3d.gd"


func _motion_script() -> Script:
	if not ResourceLoader.exists(MOTION_PATH):
		assert_true(false, "DockAmbientMotion3D script must exist")
		return null
	return load(MOTION_PATH)


func _configured_motion() -> Dictionary:
	var script := _motion_script()
	if script == null:
		return {}
	var root := Node3D.new()
	var target := Node3D.new()
	target.name = "Target"
	target.transform = Transform3D(
		Basis.from_euler(Vector3(0.2, 0.1, -0.3)), Vector3(1.0, 2.0, 3.0))
	root.add_child(target)
	var motion: Node3D = script.new()
	motion.target_path = ^"../Target"
	motion.bob_height = 0.1
	motion.sway_degrees = 2.0
	motion.cycles_per_second = 1.0
	root.add_child(motion)
	return {"root": root, "target": target, "motion": motion}


func test_motion_moves_from_and_returns_to_exact_baseline() -> void:
	var rig := _configured_motion()
	if rig.is_empty():
		return
	var baseline: Transform3D = rig.target.transform
	assert_true(rig.motion.configure().ok)
	assert_true(rig.motion.advance_virtual(0.25).ok)
	assert_ne(rig.target.transform, baseline)
	assert_true(rig.motion.advance_virtual(0.75).ok)
	assert_eq(rig.target.transform, baseline)
	rig.motion.reset_motion()
	assert_eq(rig.target.transform, baseline)
	rig.root.free()


func test_motion_uses_phase_stable_bob_and_sway() -> void:
	var rig := _configured_motion()
	if rig.is_empty():
		return
	var baseline: Transform3D = rig.target.transform
	rig.motion.phase_offset = 0.25
	assert_true(rig.motion.configure().ok)
	assert_true(rig.motion.advance_virtual(0.0).ok)
	var expected_origin := baseline.origin \
		+ baseline.basis.y.normalized() * 0.1
	assert_eq(rig.target.position, expected_origin)
	assert_eq(rig.target.basis, baseline.basis * Basis(
		Vector3.FORWARD, deg_to_rad(2.0)))
	var phase_transform: Transform3D = rig.target.transform
	assert_true(rig.motion.advance_virtual(1.0).ok)
	assert_eq(rig.target.transform, phase_transform)
	rig.root.free()


func test_motion_rejects_negative_and_non_finite_delta_without_mutation() -> void:
	var rig := _configured_motion()
	if rig.is_empty():
		return
	assert_true(rig.motion.configure().ok)
	var baseline: Transform3D = rig.target.transform
	assert_false(rig.motion.advance_virtual(-0.1).ok)
	assert_eq(rig.target.transform, baseline)
	assert_false(rig.motion.advance_virtual(NAN).ok)
	assert_eq(rig.target.transform, baseline)
	rig.root.free()


func test_motion_warnings_identify_missing_target() -> void:
	var script := _motion_script()
	if script == null:
		return
	var motion: Node3D = script.new()
	assert_has(motion._get_configuration_warnings(),
		"Assign target_path to a Node3D.")
	assert_false(motion.configure().ok)
	motion.free()
