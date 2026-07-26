@tool
class_name CameraTransitionController
extends Node

signal interaction_lock_changed(locked: bool)
signal transition_completed

const Model = preload("res://scripts/presentation/camera_transition_model.gd")

@export_node_path("Camera3D") var camera_path: NodePath
@export_range(0.05, 3.0, 0.01) var transition_seconds := 0.6
@export var process_automatically := true

var _model := Model.new()
var _camera: Camera3D
var _diagnostics := PackedStringArray()
var _reported := {}


func _process(delta: float) -> void:
	if process_automatically:
		advance_virtual(delta)


func request_transition(finish: Transform3D,
		midpoint: Transform3D = Transform3D.IDENTITY,
		use_midpoint: bool = false) -> Dictionary:
	var resolved := _resolve_camera()
	if not resolved.ok:
		_report_once(resolved.error)
		return resolved
	var result: Dictionary = _model.begin(
		_camera.transform, finish, transition_seconds, midpoint, use_midpoint)
	if result.ok:
		interaction_lock_changed.emit(true)
	return result


func advance_virtual(delta: float) -> Dictionary:
	if not _model.is_locked():
		return {"ok": false, "error": &"transition_inactive"}
	var result: Dictionary = _model.advance(delta)
	if not result.ok:
		return result
	_camera.transform = result.transform
	if result.completed:
		interaction_lock_changed.emit(false)
		transition_completed.emit()
	return result


func cancel_transition() -> Dictionary:
	var result: Dictionary = _model.cancel()
	if result.ok:
		if _camera != null:
			_camera.transform = result.transform
		interaction_lock_changed.emit(false)
	return result


func reset_controller(stable: Transform3D) -> Dictionary:
	var result: Dictionary = _model.reset(stable)
	var resolved := _resolve_camera()
	if resolved.ok:
		_camera.transform = stable
	return result


func is_interaction_locked() -> bool:
	return _model.is_locked()


func diagnostics() -> PackedStringArray:
	return _diagnostics.duplicate()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if camera_path.is_empty() or get_node_or_null(camera_path) is not Camera3D:
		warnings.append("Assign camera_path to a Camera3D.")
	if not is_finite(transition_seconds) or transition_seconds <= 0.0:
		warnings.append("transition_seconds must be positive and finite.")
	return warnings


func _resolve_camera() -> Dictionary:
	if camera_path.is_empty():
		return {"ok": false, "error": &"missing_camera"}
	var candidate := get_node_or_null(camera_path)
	if not candidate is Camera3D:
		return {"ok": false, "error": &"invalid_camera"}
	_camera = candidate
	return {"ok": true, "value": candidate}


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	_diagnostics.append(String(code))
	push_warning("CameraTransitionController: %s" % code)
