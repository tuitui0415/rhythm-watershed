@tool
class_name DockAmbientMotion3D
extends Node3D

@export_node_path("Node3D") var target_path: NodePath
@export_range(0.0, 0.5, 0.01) var bob_height := 0.05
@export_range(0.0, 8.0, 0.1) var sway_degrees := 1.5
@export_range(0.01, 2.0, 0.01) var cycles_per_second := 0.35
@export_range(0.0, 1.0, 0.01) var phase_offset := 0.0
@export var process_automatically := true

var _target: Node3D
var _baseline := Transform3D.IDENTITY
var _elapsed := 0.0


func _process(delta: float) -> void:
	if process_automatically:
		advance_virtual(delta)


func configure() -> Dictionary:
	reset_motion()
	if target_path.is_empty() or get_node_or_null(target_path) is not Node3D:
		return {"ok": false, "error": &"invalid_motion_target"}
	_target = get_node(target_path)
	_baseline = _target.transform
	_elapsed = 0.0
	_apply_motion()
	return {"ok": true}


func advance_virtual(delta: float) -> Dictionary:
	if not is_finite(delta) or delta < 0.0:
		return {"ok": false, "error": &"invalid_delta"}
	if _target == null and not configure().ok:
		return {"ok": false, "error": &"invalid_motion_target"}
	_elapsed += delta
	_apply_motion()
	return {"ok": true}


func reset_motion() -> void:
	if _target != null:
		_target.transform = _baseline
	_target = null
	_elapsed = 0.0


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if target_path.is_empty() or get_node_or_null(target_path) is not Node3D:
		warnings.append("Assign target_path to a Node3D.")
	return warnings


func _apply_motion() -> void:
	var phase := TAU * (phase_offset + _elapsed * cycles_per_second)
	var amount := sin(phase)
	var transform_value := _baseline
	transform_value.origin += _baseline.basis.y.normalized() \
		* bob_height * amount
	transform_value.basis = transform_value.basis * Basis(
		Vector3.FORWARD, deg_to_rad(sway_degrees) * amount)
	_target.transform = transform_value
