@tool
class_name DockingController
extends Node

signal docking_requested
signal alignment_completed
signal disembark_requested

const TransitionModel = preload("res://scripts/presentation/camera_transition_model.gd")

@export_node_path("Area3D") var trigger_path: NodePath
@export_node_path("Node3D") var alignment_target_path: NodePath
@export_node_path("Area3D") var disembark_target_path: NodePath
@export_range(0.4, 2.0, 0.05) var alignment_seconds := 1.0
@export var process_automatically := true

var _model := TransitionModel.new()
var _body: CharacterBody3D
var _canoe_controller: Node
var _trigger: Area3D
var _alignment_target: Node3D
var _disembark_target: Area3D
var _aligned := false


func _ready() -> void:
	_resolve_scene_references()
	_set_disembark_available(false)


func _process(delta: float) -> void:
	if process_automatically and not Engine.is_editor_hint():
		advance_virtual(delta)


func bind_runtime(body: CharacterBody3D, controller: Node) -> Dictionary:
	if body == null or not is_instance_valid(body):
		return {"ok": false, "error": &"invalid_body"}
	if controller == null or not is_instance_valid(controller) \
			or not controller.has_method(&"set_control_enabled"):
		return {"ok": false, "error": &"invalid_canoe_controller"}
	var resolved := _resolve_scene_references()
	if not resolved.ok:
		return resolved
	unbind_runtime()
	_body = body
	_canoe_controller = controller
	_connect_runtime_signals()
	_model.reset(_body.global_transform)
	_aligned = false
	_set_disembark_available(false)
	return {"ok": true}


func request_alignment() -> Dictionary:
	if _body == null or _canoe_controller == null or _alignment_target == null:
		return {"ok": false, "error": &"runtime_not_bound"}
	if _model.is_locked():
		return {"ok": false, "error": &"alignment_locked"}
	var started: Dictionary = _model.begin(_body.global_transform,
		_alignment_target.global_transform, alignment_seconds)
	if not started.ok:
		return started
	_aligned = false
	_set_disembark_available(false)
	_canoe_controller.call(&"set_control_enabled", false)
	return {"ok": true}


func advance_virtual(delta: float) -> Dictionary:
	if _body == null:
		return {"ok": false, "error": &"runtime_not_bound"}
	var advanced: Dictionary = _model.advance(delta)
	if not advanced.ok:
		return advanced
	_body.global_transform = advanced.transform
	if advanced.completed:
		_aligned = true
		_set_disembark_available(true)
		alignment_completed.emit()
	return advanced


func restore_sailing() -> Dictionary:
	if _body == null or _canoe_controller == null:
		return {"ok": false, "error": &"runtime_not_bound"}
	if _model.is_locked():
		_model.cancel()
	_model.reset(_body.global_transform)
	_aligned = false
	_set_disembark_available(false)
	_canoe_controller.call(&"set_control_enabled", true)
	return {"ok": true}


func unbind_runtime() -> void:
	_disconnect_runtime_signals()
	if _body != null:
		_model.reset(_body.global_transform)
	else:
		_model.reset(Transform3D.IDENTITY)
	_body = null
	_canoe_controller = null
	_aligned = false
	_set_disembark_available(false)


func _on_trigger_body_entered(body: Node3D) -> void:
	if body == _body:
		docking_requested.emit()


func _on_disembark_target_input_event(_camera: Node, event: InputEvent,
		_event_position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if not _aligned or not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
		disembark_requested.emit()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if trigger_path.is_empty() or get_node_or_null(trigger_path) is not Area3D:
		warnings.append("Assign trigger_path to an Area3D.")
	if alignment_target_path.is_empty() \
			or get_node_or_null(alignment_target_path) is not Node3D:
		warnings.append("Assign alignment_target_path to a Node3D.")
	if disembark_target_path.is_empty() \
			or get_node_or_null(disembark_target_path) is not Area3D:
		warnings.append("Assign disembark_target_path to an Area3D.")
	if not is_finite(alignment_seconds) or alignment_seconds <= 0.0:
		warnings.append("alignment_seconds must be positive and finite.")
	return warnings


func _resolve_scene_references() -> Dictionary:
	_trigger = get_node_or_null(trigger_path) as Area3D
	_alignment_target = get_node_or_null(alignment_target_path) as Node3D
	_disembark_target = get_node_or_null(disembark_target_path) as Area3D
	if _trigger == null:
		return {"ok": false, "error": &"invalid_trigger"}
	_trigger.input_ray_pickable = false
	if _alignment_target == null:
		return {"ok": false, "error": &"invalid_alignment_target"}
	if _disembark_target == null:
		return {"ok": false, "error": &"invalid_disembark_target"}
	return {"ok": true}


func _connect_runtime_signals() -> void:
	var trigger_callback := Callable(self, "_on_trigger_body_entered")
	if not _trigger.is_connected(&"body_entered", trigger_callback):
		_trigger.connect(&"body_entered", trigger_callback)
	var disembark_callback := Callable(self, "_on_disembark_target_input_event")
	if not _disembark_target.is_connected(&"input_event", disembark_callback):
		_disembark_target.connect(&"input_event", disembark_callback)


func _disconnect_runtime_signals() -> void:
	if _trigger != null:
		var trigger_callback := Callable(self, "_on_trigger_body_entered")
		if _trigger.is_connected(&"body_entered", trigger_callback):
			_trigger.disconnect(&"body_entered", trigger_callback)
	if _disembark_target != null:
		var disembark_callback := Callable(self, "_on_disembark_target_input_event")
		if _disembark_target.is_connected(&"input_event", disembark_callback):
			_disembark_target.disconnect(&"input_event", disembark_callback)


func _set_disembark_available(value: bool) -> void:
	if _disembark_target == null:
		return
	_disembark_target.visible = value
	_disembark_target.input_ray_pickable = value
