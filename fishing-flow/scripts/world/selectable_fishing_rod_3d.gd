@tool
class_name SelectableFishingRod3D
extends Area3D

signal selection_requested(rod_id: StringName)

@export var rod_id: StringName
@export_node_path("Node3D") var visual_root_path: NodePath
@export_range(0.0, 2.0, 0.01) var hover_lift := 0.12
@export_range(0.01, 2.0, 0.01) var motion_seconds := 0.12

var _selectable := true
var _available := true
var _selected := false
var _hovered := false
var _visual: Node3D
var _baseline_position := Vector3.ZERO
var _motion: Tween
var _reported_visual_error := false
var _baseline_collision_layer := 1
var _collision_layer_captured := false


func _ready() -> void:
	_capture_collision_layer()
	_resolve_visual()
	if not mouse_entered.is_connected(_on_mouse_entered):
		mouse_entered.connect(_on_mouse_entered)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	if not input_event.is_connected(_on_input_event):
		input_event.connect(_on_input_event)
	_apply_interaction_state()


func set_selectable(value: bool) -> void:
	_selectable = value
	if not value:
		_hovered = false
		_refresh_visual()
	_apply_interaction_state()


func set_available(value: bool) -> void:
	_capture_collision_layer()
	_available = value
	visible = value
	if not value:
		_selected = false
		_hovered = false
		_refresh_visual()
	_apply_interaction_state()


func is_available() -> bool:
	return _available


func set_selected(value: bool) -> void:
	_selected = value
	_refresh_visual()


func is_selected() -> bool:
	return _selected


func _on_input_event(_camera: Node, event: InputEvent,
		_position: Vector3, _normal: Vector3 = Vector3.ZERO, _shape_idx: int = 0) -> void:
	if not _available or not _selectable or not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
		return
	selection_requested.emit(rod_id)
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


func _on_mouse_entered() -> void:
	if not _available or not _selectable:
		return
	_hovered = true
	_refresh_visual()


func _on_mouse_exited() -> void:
	_hovered = false
	_refresh_visual()


func _resolve_visual() -> void:
	_visual = get_node_or_null(visual_root_path) as Node3D
	if _visual == null:
		if not _reported_visual_error and not Engine.is_editor_hint():
			_reported_visual_error = true
			push_error("SelectableFishingRod3D: visual_root_path must point to a Node3D.")
		return
	_baseline_position = _visual.position
	_reported_visual_error = false


func _capture_collision_layer() -> void:
	if _collision_layer_captured:
		return
	_baseline_collision_layer = collision_layer
	_collision_layer_captured = true


func _apply_interaction_state() -> void:
	var enabled := _available and _selectable
	input_ray_pickable = enabled
	collision_layer = _baseline_collision_layer if enabled else 0


func _refresh_visual() -> void:
	if _visual == null:
		_resolve_visual()
	if _visual == null:
		return
	var target := _baseline_position
	if _selected:
		target.y += hover_lift * 1.5
	elif _hovered:
		target.y += hover_lift
	if _motion != null:
		_motion.kill()
	if not is_inside_tree():
		_visual.position = target
		return
	_motion = create_tween()
	_motion.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_visual, "position", target, motion_seconds)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if rod_id.is_empty():
		warnings.append("Assign rod_id; it must match a rod supplied by the content provider.")
	if visual_root_path.is_empty() or not get_node_or_null(visual_root_path) is Node3D:
		warnings.append("Assign visual_root_path to the replaceable Node3D rod visual.")
	if hover_lift < 0.0 or motion_seconds <= 0.0:
		warnings.append("Use non-negative hover_lift and positive motion_seconds.")
	return warnings
