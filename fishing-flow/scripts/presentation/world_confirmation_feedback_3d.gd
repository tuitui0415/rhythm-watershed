@tool
class_name WorldConfirmationFeedback3D
extends Node3D

@export_node_path("Node3D") var target_path: NodePath
@export var color_target_paths: Array[NodePath] = []
@export_range(0.05, 2.0, 0.01) var duration_seconds := 0.28
@export var success_color := Color("64d8b0")
@export var failure_color := Color("e36c64")
@export var reveal_color := Color("f1ce74")
@export_range(0.0, 0.5, 0.01) var bounce_height := 0.14
@export_range(0.0, 0.3, 0.01) var shake_distance := 0.08

var _target: Node3D
var _baseline := Transform3D.IDENTITY
var _materials: Array[StandardMaterial3D] = []
var _baseline_colors: Array[Color] = []
var _active := false
var _mode: StringName = &""
var _elapsed := 0.0


func _process(delta: float) -> void:
	advance_virtual(delta)


func configure() -> Dictionary:
	reset_feedback()
	if target_path.is_empty() or get_node_or_null(target_path) is not Node3D:
		return {"ok": false, "error": &"invalid_confirmation_target"}
	_target = get_node(target_path)
	_baseline = _target.transform
	for path in color_target_paths:
		var mesh := get_node_or_null(path) as MeshInstance3D
		if mesh == null or not mesh.material_override is StandardMaterial3D:
			reset_feedback()
			return {"ok": false, "error": &"invalid_confirmation_color_target"}
		var duplicate_material: StandardMaterial3D = mesh.material_override.duplicate()
		mesh.material_override = duplicate_material
		_materials.append(duplicate_material)
		_baseline_colors.append(duplicate_material.albedo_color)
	return {"ok": true}


func play_success() -> bool:
	return _start(&"success")


func play_failure() -> bool:
	return _start(&"failure")


func play_reveal() -> bool:
	return _start(&"reveal")


func advance_virtual(delta: float) -> void:
	if not _active or _target == null:
		return
	_elapsed = minf(_elapsed + maxf(delta, 0.0), duration_seconds)
	var ratio := 1.0 if duration_seconds <= 0.0 else _elapsed / duration_seconds
	_apply_ratio(ratio)
	if ratio >= 1.0:
		_restore_baseline()
		_active = false
		_mode = &""


func reset_feedback() -> void:
	_restore_baseline()
	_target = null
	_materials.clear()
	_baseline_colors.clear()
	_active = false
	_mode = &""
	_elapsed = 0.0


func is_active() -> bool:
	return _active


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if target_path.is_empty() or get_node_or_null(target_path) is not Node3D:
		warnings.append("Assign target_path to a Node3D.")
	for index in color_target_paths.size():
		if get_node_or_null(color_target_paths[index]) is not MeshInstance3D:
			warnings.append("color_target_paths[%d] must reference a MeshInstance3D." % index)
	return warnings


func _start(mode: StringName) -> bool:
	if _active:
		return false
	if _target == null and not configure().ok:
		return false
	_active = true
	_mode = mode
	_elapsed = 0.0
	_apply_ratio(0.0)
	return true


func _apply_ratio(ratio: float) -> void:
	var pulse := sin(ratio * PI)
	var transform_value := _baseline
	var feedback_color := reveal_color
	match _mode:
		&"success":
			transform_value.origin += Vector3.UP * bounce_height * pulse
			transform_value.basis = transform_value.basis.scaled(
				Vector3.ONE * (1.0 + pulse * 0.12))
			feedback_color = success_color
		&"failure":
			transform_value.origin += Vector3.RIGHT * (
				sin(ratio * PI * 5.0) * shake_distance * (1.0 - ratio))
			feedback_color = failure_color
		&"reveal":
			transform_value.basis = transform_value.basis.scaled(
				Vector3.ONE * (1.0 + pulse * 0.18))
			feedback_color = reveal_color
	_target.transform = transform_value
	for index in _materials.size():
		_materials[index].albedo_color = _baseline_colors[index].lerp(
			feedback_color, pulse * 0.55)


func _restore_baseline() -> void:
	if _target != null:
		_target.transform = _baseline
	for index in _materials.size():
		_materials[index].albedo_color = _baseline_colors[index]
