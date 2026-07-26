@tool
class_name WorldHoverFeedback3D
extends Node3D

@export_node_path("Node3D") var target_path: NodePath
@export var color_target_paths: Array[NodePath] = []
@export_range(1.0, 1.25, 0.01) var hover_scale := 1.06
@export_range(0.0, 8.0, 0.1) var sway_degrees := 2.0
@export_range(0.0, 0.5, 0.01) var hover_lift := 0.08
@export_range(0.01, 1.0, 0.01) var response_seconds := 0.15
@export var hover_color := Color("f1ce74")

var _target: Node3D
var _baseline := Transform3D.IDENTITY
var _materials: Array[StandardMaterial3D] = []
var _baseline_colors: Array[Color] = []
var _amount := 0.0
var _hovered := false


func _process(delta: float) -> void:
	advance_virtual(delta)


func configure() -> Dictionary:
	reset_feedback()
	if target_path.is_empty() or get_node_or_null(target_path) is not Node3D:
		return {"ok": false, "error": &"invalid_hover_target"}
	_target = get_node(target_path)
	_baseline = _target.transform
	_materials.clear()
	_baseline_colors.clear()
	for path in color_target_paths:
		var mesh := get_node_or_null(path) as MeshInstance3D
		if mesh == null or not mesh.material_override is StandardMaterial3D:
			reset_feedback()
			return {"ok": false, "error": &"invalid_hover_color_target"}
		var duplicate_material: StandardMaterial3D = mesh.material_override.duplicate()
		mesh.material_override = duplicate_material
		_materials.append(duplicate_material)
		_baseline_colors.append(duplicate_material.albedo_color)
	_amount = 0.0
	_hovered = false
	return {"ok": true}


func set_hovered(value: bool) -> void:
	if _target == null and not configure().ok:
		return
	_hovered = value


func advance_virtual(delta: float) -> void:
	if _target == null:
		return
	var target_amount := 1.0 if _hovered else 0.0
	var speed := 1.0 / maxf(response_seconds, 0.001)
	_amount = move_toward(_amount, target_amount, maxf(delta, 0.0) * speed)
	_apply_amount()


func reset_feedback() -> void:
	if _target != null:
		_target.transform = _baseline
	for index in _materials.size():
		_materials[index].albedo_color = _baseline_colors[index]
	_target = null
	_materials.clear()
	_baseline_colors.clear()
	_amount = 0.0
	_hovered = false


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if target_path.is_empty() or get_node_or_null(target_path) is not Node3D:
		warnings.append("Assign target_path to a Node3D.")
	for index in color_target_paths.size():
		var candidate := get_node_or_null(color_target_paths[index])
		if candidate is not MeshInstance3D:
			warnings.append("color_target_paths[%d] must reference a MeshInstance3D." % index)
	return warnings


func _apply_amount() -> void:
	if is_zero_approx(_amount):
		_target.transform = _baseline
	else:
		var transform_value := _baseline
		transform_value.origin += Vector3.UP * hover_lift * _amount
		transform_value.basis = transform_value.basis.rotated(
			Vector3.FORWARD, deg_to_rad(sway_degrees) * _amount)
		transform_value.basis = transform_value.basis.scaled(
			Vector3.ONE * lerpf(1.0, hover_scale, _amount))
		_target.transform = transform_value
	for index in _materials.size():
		_materials[index].albedo_color = _baseline_colors[index].lerp(
			hover_color, _amount * 0.35)
