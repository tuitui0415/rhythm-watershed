@tool
class_name DockHubController
extends Node

signal view_changed(view_id: StringName)
signal boarding_requested

const VIEWS: Array[StringName] = [
	&"overview", &"map", &"warehouse", &"shop", &"canoe",
]

@export_node_path("Node") var camera_controller_path: NodePath
@export_node_path("Camera3D") var controlled_camera_path: NodePath
@export_node_path("Node3D") var overview_anchor_path: NodePath
@export_node_path("Node3D") var map_anchor_path: NodePath
@export_node_path("Node3D") var warehouse_anchor_path: NodePath
@export_node_path("Node3D") var shop_anchor_path: NodePath
@export_node_path("Node3D") var canoe_anchor_path: NodePath
@export_node_path("Area3D") var map_return_path: NodePath
@export_node_path("Area3D") var warehouse_return_path: NodePath
@export_node_path("Area3D") var shop_return_path: NodePath
@export_node_path("Area3D") var canoe_return_path: NodePath
@export_node_path("Area3D") var boarding_target_path: NodePath
@export var primary_target_paths: Array[NodePath] = []

var _camera_controller: Node
var _controlled_camera: Camera3D
var _stable_view: StringName = &"overview"
var _pending_view: StringName = &""
var _return_collision_layers := {}
var _primary_collision_layers := {}
var _boarding_collision_layer := 1
var _diagnostics := PackedStringArray()
var _reported := {}
var _interaction_enabled := true


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	resolve_references()


func resolve_references() -> bool:
	var candidate := get_node_or_null(camera_controller_path)
	if candidate == null \
			or not candidate.has_method(&"request_transition") \
			or not candidate.has_method(&"is_interaction_locked") \
			or not candidate.has_signal(&"interaction_lock_changed") \
			or not candidate.has_signal(&"transition_completed"):
		_camera_controller = null
		return false
	_camera_controller = candidate
	_controlled_camera = _camera_at(controlled_camera_path)
	if _controlled_camera == null:
		return false
	var callback := Callable(self, "_on_transition_completed")
	if not candidate.is_connected(&"transition_completed", callback):
		candidate.connect(&"transition_completed", callback)
	var lock_callback := Callable(self, "_on_interaction_lock_changed")
	if not candidate.is_connected(&"interaction_lock_changed", lock_callback):
		candidate.connect(&"interaction_lock_changed", lock_callback)
	if not _anchors_valid() or not _primary_targets_valid() \
			or not _returns_valid() or _boarding_target() == null:
		return false
	_remember_primary_collision_layers()
	_remember_return_collision_layers()
	_remember_boarding_collision_layer()
	var boarding_callback := Callable(self, "_on_boarding_input_event")
	if not _boarding_target().is_connected(&"input_event", boarding_callback):
		_boarding_target().connect(&"input_event", boarding_callback)
	_apply_committed_return_state()
	return true


func request_view(view_id: StringName) -> Dictionary:
	if not _interaction_enabled:
		return {"ok": false, "error": &"interaction_disabled"}
	if view_id not in VIEWS:
		return {"ok": false, "error": &"unknown_view"}
	if (_camera_controller == null or _controlled_camera == null) \
			and not resolve_references():
		_report_once(&"invalid_wiring")
		return {"ok": false, "error": &"invalid_wiring"}
	if _camera_controller.call(&"is_interaction_locked"):
		return {"ok": false, "error": &"transition_locked"}
	if not _primary_targets_valid() or not _returns_valid():
		_report_once(&"invalid_wiring")
		return {"ok": false, "error": &"invalid_wiring"}
	if view_id == _stable_view:
		return {"ok": false, "error": &"already_focused"}
	var anchor := _anchor_for(view_id)
	if anchor == null:
		_report_once(&"invalid_wiring")
		return {"ok": false, "error": &"invalid_wiring"}
	var started: Dictionary = _camera_controller.call(
		&"request_transition", _camera_local_transform_for(anchor))
	if started.get("ok", false):
		_pending_view = view_id
		_apply_committed_return_state()
	return started


func return_to_overview() -> Dictionary:
	return request_view(&"overview")


func request_boarding() -> Dictionary:
	if not _interaction_enabled:
		return {"ok": false, "error": &"interaction_disabled"}
	if _stable_view != &"canoe" or not _pending_view.is_empty():
		return {"ok": false, "error": &"canoe_not_focused"}
	if _camera_controller != null \
			and _camera_controller.call(&"is_interaction_locked"):
		return {"ok": false, "error": &"transition_locked"}
	boarding_requested.emit()
	return {"ok": true}


func set_interaction_enabled(enabled: bool) -> void:
	_interaction_enabled = enabled
	_apply_committed_return_state()


func interaction_enabled() -> bool:
	return _interaction_enabled


func current_view() -> StringName:
	return _stable_view


func diagnostics() -> PackedStringArray:
	return _diagnostics.duplicate()


func _on_target_input_event(_camera: Node, event: InputEvent,
		_event_position: Vector3, _normal: Vector3, _shape_index: int,
		view_id: StringName) -> void:
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		request_view(view_id)


func _on_return_input_event(_camera: Node, event: InputEvent,
		_event_position: Vector3, _normal: Vector3,
		_shape_index: int) -> void:
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		return_to_overview()


func _on_boarding_input_event(_camera: Node, event: InputEvent,
		_event_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		request_boarding()


func _on_transition_completed() -> void:
	if _pending_view.is_empty():
		return
	_stable_view = _pending_view
	_pending_view = &""
	_apply_committed_return_state()
	view_changed.emit(_stable_view)


func _on_interaction_lock_changed(locked: bool) -> void:
	if locked or _pending_view.is_empty():
		return
	call_deferred("_restore_cancelled_transition_state")


func _restore_cancelled_transition_state() -> void:
	if _pending_view.is_empty() or _camera_controller == null \
			or _camera_controller.call(&"is_interaction_locked"):
		return
	_pending_view = &""
	_apply_committed_return_state()


func _anchor_for(view_id: StringName) -> Node3D:
	match view_id:
		&"overview":
			return _node3d_at(overview_anchor_path)
		&"map":
			return _node3d_at(map_anchor_path)
		&"warehouse":
			return _node3d_at(warehouse_anchor_path)
		&"shop":
			return _node3d_at(shop_anchor_path)
		&"canoe":
			return _node3d_at(canoe_anchor_path)
	return null


func _anchors_valid() -> bool:
	return _node3d_at(overview_anchor_path) != null \
		and _node3d_at(map_anchor_path) != null \
		and _node3d_at(warehouse_anchor_path) != null \
		and _node3d_at(shop_anchor_path) != null \
		and _node3d_at(canoe_anchor_path) != null


func _returns_valid() -> bool:
	return _return_at(map_return_path) != null \
		and _return_at(warehouse_return_path) != null \
		and _return_at(shop_return_path) != null \
		and _return_at(canoe_return_path) != null


func _node3d_at(path: NodePath) -> Node3D:
	var candidate := get_node_or_null(path)
	if candidate is Node3D:
		return candidate
	return null


func _camera_at(path: NodePath) -> Camera3D:
	var candidate := get_node_or_null(path)
	if candidate is Camera3D:
		return candidate
	return null


func _camera_local_transform_for(anchor: Node3D) -> Transform3D:
	var camera_parent := _controlled_camera.get_parent_node_3d()
	if camera_parent == null:
		return anchor.global_transform
	return camera_parent.global_transform.affine_inverse() \
		* anchor.global_transform


func _return_at(path: NodePath) -> Area3D:
	var candidate := get_node_or_null(path)
	if candidate is Area3D:
		return candidate
	return null


func _boarding_target() -> Area3D:
	return _return_at(boarding_target_path)


func _return_for(view_id: StringName) -> Area3D:
	match view_id:
		&"map":
			return _return_at(map_return_path)
		&"warehouse":
			return _return_at(warehouse_return_path)
		&"shop":
			return _return_at(shop_return_path)
		&"canoe":
			return _return_at(canoe_return_path)
	return null


func _return_targets() -> Array[Area3D]:
	return [
		_return_at(map_return_path),
		_return_at(warehouse_return_path),
		_return_at(shop_return_path),
		_return_at(canoe_return_path),
	]


func _primary_targets() -> Array[Area3D]:
	var targets: Array[Area3D] = []
	for path in primary_target_paths:
		var target := get_node_or_null(path) as Area3D
		if target != null:
			targets.append(target)
	return targets


func _primary_targets_valid() -> bool:
	return primary_target_paths.size() == 4 \
		and _primary_targets().size() == 4 \
		and _primary_target_instances_are_distinct()


func _primary_target_instances_are_distinct() -> bool:
	var instance_ids := {}
	for target in _primary_targets():
		instance_ids[target.get_instance_id()] = true
	return instance_ids.size() == 4


func _remember_primary_collision_layers() -> void:
	for target in _primary_targets():
		var key := target.get_instance_id()
		if not _primary_collision_layers.has(key):
			_primary_collision_layers[key] = target.collision_layer


func _remember_return_collision_layers() -> void:
	for return_target in _return_targets():
		var key := return_target.get_instance_id()
		if not _return_collision_layers.has(key):
			_return_collision_layers[key] = return_target.collision_layer


func _remember_boarding_collision_layer() -> void:
	_boarding_collision_layer = _boarding_target().collision_layer


func _set_return_pickable(return_target: Area3D, pickable: bool) -> void:
	return_target.input_ray_pickable = pickable
	var key := return_target.get_instance_id()
	return_target.collision_layer = int(
		_return_collision_layers.get(key, 1)) if pickable else 0


func _set_all_returns_pickable(pickable: bool) -> void:
	for return_target in _return_targets():
		_set_return_pickable(return_target, pickable)


func _set_primary_pickable(target: Area3D, pickable: bool) -> void:
	target.input_ray_pickable = pickable
	var key := target.get_instance_id()
	target.collision_layer = int(
		_primary_collision_layers.get(key, 1)) if pickable else 0


func _set_all_primary_pickable(pickable: bool) -> void:
	for target in _primary_targets():
		_set_primary_pickable(target, pickable)


func _set_boarding_pickable(pickable: bool) -> void:
	var boarding_target := _boarding_target()
	boarding_target.input_ray_pickable = pickable
	boarding_target.collision_layer = _boarding_collision_layer if pickable else 0


func _apply_committed_return_state() -> void:
	var overview_active := _interaction_enabled and _pending_view.is_empty() \
		and _stable_view == &"overview"
	_set_all_primary_pickable(overview_active)
	for view_id in [&"map", &"warehouse", &"shop", &"canoe"]:
		var return_target := _return_for(view_id)
		var active: bool = _interaction_enabled and _pending_view.is_empty() \
			and view_id == _stable_view
		return_target.visible = active
		_set_return_pickable(return_target, active)
	var boarding_active := _interaction_enabled and _stable_view == &"canoe" \
		and _pending_view.is_empty()
	_boarding_target().visible = boarding_active
	_set_boarding_pickable(boarding_active)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if camera_controller_path.is_empty() or _camera_controller_candidate() == null:
		warnings.append("Assign camera_controller_path to a compatible controller.")
	if controlled_camera_path.is_empty() \
			or _camera_at(controlled_camera_path) == null:
		warnings.append("Assign controlled_camera_path to a Camera3D.")
	if overview_anchor_path.is_empty() or _node3d_at(overview_anchor_path) == null:
		warnings.append("Assign overview_anchor_path to a Node3D.")
	if map_anchor_path.is_empty() or _node3d_at(map_anchor_path) == null:
		warnings.append("Assign map_anchor_path to a Node3D.")
	if warehouse_anchor_path.is_empty() or _node3d_at(warehouse_anchor_path) == null:
		warnings.append("Assign warehouse_anchor_path to a Node3D.")
	if shop_anchor_path.is_empty() or _node3d_at(shop_anchor_path) == null:
		warnings.append("Assign shop_anchor_path to a Node3D.")
	if canoe_anchor_path.is_empty() or _node3d_at(canoe_anchor_path) == null:
		warnings.append("Assign canoe_anchor_path to a Node3D.")
	if map_return_path.is_empty() or _return_at(map_return_path) == null:
		warnings.append("Assign map_return_path to an Area3D.")
	if warehouse_return_path.is_empty() \
			or _return_at(warehouse_return_path) == null:
		warnings.append("Assign warehouse_return_path to an Area3D.")
	if shop_return_path.is_empty() or _return_at(shop_return_path) == null:
		warnings.append("Assign shop_return_path to an Area3D.")
	if canoe_return_path.is_empty() or _return_at(canoe_return_path) == null:
		warnings.append("Assign canoe_return_path to an Area3D.")
	if primary_target_paths.size() != 4:
		warnings.append("Assign primary_target_paths to exactly four Area3D nodes.")
	else:
		var all_area_paths := true
		for path in primary_target_paths:
			if path.is_empty() or get_node_or_null(path) is not Area3D:
				warnings.append("Every primary_target_paths entry must be an Area3D.")
				all_area_paths = false
				break
		if all_area_paths and not _primary_target_instances_are_distinct():
			warnings.append(
				"primary_target_paths must reference four distinct Area3D nodes.")
	if boarding_target_path.is_empty() or _boarding_target() == null:
		warnings.append("Assign boarding_target_path to an Area3D.")
	return warnings


func _camera_controller_candidate() -> Node:
	var candidate := get_node_or_null(camera_controller_path)
	if candidate == null \
			or not candidate.has_method(&"request_transition") \
			or not candidate.has_method(&"is_interaction_locked") \
			or not candidate.has_signal(&"interaction_lock_changed") \
			or not candidate.has_signal(&"transition_completed"):
		return null
	return candidate


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	_diagnostics.append(String(code))
	push_warning("DockHubController: %s" % code)
