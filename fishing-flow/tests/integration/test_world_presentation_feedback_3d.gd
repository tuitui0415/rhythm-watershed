extends GutTest

const HOVER_PATH := "res://scripts/presentation/world_hover_feedback_3d.gd"
const CONFIRM_PATH := "res://scripts/presentation/world_confirmation_feedback_3d.gd"


func _scripts() -> Dictionary:
	if not ResourceLoader.exists(HOVER_PATH):
		assert_true(false, "WorldHoverFeedback3D script must exist")
		return {}
	if not ResourceLoader.exists(CONFIRM_PATH):
		assert_true(false, "WorldConfirmationFeedback3D script must exist")
		return {}
	return {"hover": load(HOVER_PATH), "confirm": load(CONFIRM_PATH)}


func _target(parent: Node3D) -> MeshInstance3D:
	var target := MeshInstance3D.new()
	target.name = "Target"
	target.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("6f8d86")
	target.material_override = material
	target.position = Vector3(1.0, 2.0, 3.0)
	target.rotation = Vector3(0.1, 0.2, 0.3)
	target.scale = Vector3(1.2, 0.8, 1.1)
	parent.add_child(target)
	return target


func test_hover_restores_exact_transform_and_color_after_exit_and_reset() -> void:
	var scripts := _scripts()
	if scripts.is_empty():
		return
	var hover: Node3D = scripts.hover.new()
	var target := _target(hover)
	hover.target_path = NodePath("Target")
	var color_paths: Array[NodePath] = [NodePath("Target")]
	hover.color_target_paths = color_paths
	var baseline := target.transform
	var baseline_color: Color = target.material_override.albedo_color
	assert_true(hover.configure().ok)
	hover.set_hovered(true)
	hover.advance_virtual(hover.response_seconds)
	assert_ne(target.transform, baseline)
	assert_ne(target.material_override.albedo_color, baseline_color)
	hover.set_hovered(false)
	hover.advance_virtual(hover.response_seconds)
	assert_eq(target.transform, baseline)
	assert_eq(target.material_override.albedo_color, baseline_color)
	hover.set_hovered(true)
	hover.advance_virtual(hover.response_seconds * 0.5)
	hover.reset_feedback()
	assert_eq(target.transform, baseline)
	assert_eq(target.material_override.albedo_color, baseline_color)
	hover.free()


func test_confirmation_modes_reject_overlap_and_restore_exact_baseline() -> void:
	var scripts := _scripts()
	if scripts.is_empty():
		return
	for method_name in [&"play_success", &"play_failure", &"play_reveal"]:
		var feedback: Node3D = scripts.confirm.new()
		var target := _target(feedback)
		feedback.target_path = NodePath("Target")
		var color_paths: Array[NodePath] = [NodePath("Target")]
		feedback.color_target_paths = color_paths
		var baseline := target.transform
		var baseline_color: Color = target.material_override.albedo_color
		assert_true(feedback.configure().ok)
		assert_true(feedback.call(method_name))
		assert_false(feedback.play_success())
		feedback.advance_virtual(feedback.duration_seconds * 0.5)
		assert_ne(target.transform, baseline)
		feedback.advance_virtual(feedback.duration_seconds * 0.5)
		assert_eq(target.transform, baseline)
		assert_eq(target.material_override.albedo_color, baseline_color)
		feedback.free()


func test_feedback_warnings_identify_unwired_targets() -> void:
	var scripts := _scripts()
	if scripts.is_empty():
		return
	var hover: Node3D = scripts.hover.new()
	var confirmation: Node3D = scripts.confirm.new()
	assert_has(hover._get_configuration_warnings(),
		"Assign target_path to a Node3D.")
	assert_has(confirmation._get_configuration_warnings(),
		"Assign target_path to a Node3D.")
	hover.free()
	confirmation.free()
