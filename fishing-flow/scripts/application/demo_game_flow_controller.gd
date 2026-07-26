@tool
class_name DemoGameFlowController
extends Node

const STATE_DOCK := &"dock"
const STATE_BOARDING := &"boarding"
const STATE_SAILING := &"sailing"
const STATE_DOCKING := &"docking"
const STATE_DISEMBARKING := &"disembarking"

@export_node_path("Node") var dock_hub_path: NodePath
@export_node_path("Node") var boarding_camera_controller_path: NodePath
@export_node_path("Node") var dock_return_camera_controller_path: NodePath
@export_node_path("Camera3D") var dock_camera_path: NodePath
@export_node_path("Node3D") var boarding_anchor_path: NodePath
@export_node_path("Node3D") var dock_visual_root_path: NodePath
@export_node_path("Node3D") var sailing_dock_proxy_path: NodePath
@export_node_path("Node3D") var fishing_runtime_parent_path: NodePath
@export_node_path("Node") var docking_controller_path: NodePath
@export_node_path("Node") var session_coordinator_path: NodePath
@export_node_path("Node") var warehouse_presenter_path: NodePath
@export_node_path("Node") var shop_presenter_path: NodePath
@export var fishing_world_scene: PackedScene
@export var world_controller_relative_path := NodePath("Runtime/WorldController")
@export var canoe_body_relative_path := NodePath("Canoe")
@export var canoe_controller_relative_path := NodePath("Canoe/Controller")
@export var fishing_camera_relative_path := NodePath(
	"Canoe/CameraRig/Camera3D")
@export var process_automatically := true

var _state: StringName = STATE_DOCK
var _dock_hub: Node
var _boarding_camera_controller: Node
var _dock_return_camera_controller: Node
var _dock_camera: Camera3D
var _boarding_anchor: Node3D
var _dock_visual_root: Node3D
var _sailing_dock_proxy: Node3D
var _runtime_parent: Node3D
var _docking_controller: Node
var _session: Node
var _warehouse: Node
var _shop: Node
var _world_root: Node
var _world_controller: Node
var _canoe_body: CharacterBody3D
var _canoe_controller: Node
var _fishing_camera: Camera3D
var _boarding_camera_start := Transform3D.IDENTITY
var _alignment_completed := false
var _disembark_rollback_pending := false
var _persistent_ready := false
var _transition_completion_result: Dictionary = {}
var _diagnostics := PackedStringArray()
var _reported := {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var prepared := _prepare_persistent_contracts()
	if _sailing_dock_proxy != null:
		_sailing_dock_proxy.visible = false
	if not prepared.get("ok", false):
		_report_once(prepared.get("error", &"invalid_wiring"))


func _process(delta: float) -> void:
	if not process_automatically or Engine.is_editor_hint():
		return
	if _state == STATE_BOARDING \
			or (_state == STATE_DOCKING and not _alignment_completed):
		advance_virtual(delta)
	elif _state == STATE_DISEMBARKING and _disembark_rollback_pending:
		advance_virtual(0.0)


func request_boarding() -> Dictionary:
	if _state != STATE_DOCK:
		return _state_rejection()
	var prepared := _prepare_persistent_contracts()
	if not prepared.get("ok", false):
		_report_once(prepared.get("error", &"invalid_wiring"))
		return prepared
	if bool(_boarding_camera_controller.call(&"is_interaction_locked")):
		return {"ok": false, "error": &"transition_locked"}
	if _dock_hub.call(&"current_view") != &"canoe":
		return {"ok": false, "error": &"canoe_not_focused"}
	if bool(_dock_hub.call(&"interaction_enabled")) == false:
		return {"ok": false, "error": &"interaction_disabled"}

	_boarding_camera_start = _dock_camera.transform
	_dock_hub.call(&"set_interaction_enabled", false)
	_transition_completion_result = {}
	var started: Dictionary = _boarding_camera_controller.call(
		&"request_transition", _camera_local_transform_for(_boarding_anchor))
	if not started.get("ok", false):
		_restore_dock_after_boarding_failure()
		_report_once(started.get("error", &"boarding_transition_failed"))
		return started
	_state = STATE_BOARDING
	return {"ok": true}


func request_docking() -> Dictionary:
	if _state != STATE_SAILING:
		return _state_rejection()
	var prepared := _prepare_persistent_contracts()
	if not prepared.get("ok", false):
		_report_once(prepared.get("error", &"invalid_wiring"))
		return prepared

	var active_world: Variant = _session.call(&"active_world")
	if active_world == null or not is_instance_valid(active_world) \
			or not active_world.has_method(&"can_dock"):
		var invalid := {"ok": false, "error": &"invalid_active_world"}
		_report_once(invalid.error)
		return invalid
	var allowed: Variant = active_world.call(&"can_dock")
	if not allowed is bool:
		var invalid_result := {
			"ok": false, "error": &"invalid_can_dock_result"}
		_report_once(invalid_result.error)
		return invalid_result
	if not allowed:
		return {"ok": false, "error": &"formal_attempt_active"}

	var started: Dictionary = _docking_controller.call(&"request_alignment")
	if not started.get("ok", false):
		_restore_sailing_after_docking_failure()
		_report_once(started.get("error", &"docking_failed"))
		return started
	_alignment_completed = false
	_state = STATE_DOCKING
	return {"ok": true}


func request_disembarking() -> Dictionary:
	if _state != STATE_DOCKING:
		return _state_rejection()
	if not _alignment_completed:
		return {"ok": false, "error": &"alignment_incomplete"}
	var prepared := _prepare_persistent_contracts()
	if not prepared.get("ok", false):
		_report_once(prepared.get("error", &"invalid_wiring"))
		return prepared

	var active_world: Variant = _session.call(&"active_world")
	if active_world != _world_controller:
		var mismatch := {"ok": false, "error": &"active_world_mismatch"}
		_report_once(mismatch.error)
		return mismatch
	var detached: Dictionary = _session.call(
		&"detach_world", _world_controller)
	if not detached.get("ok", false):
		_report_once(detached.get("error", &"world_detachment_failed"))
		return detached

	_dock_visual_root.visible = true
	_boarding_camera_controller.call(
		&"reset_controller", _camera_local_transform_for(_boarding_anchor))
	_dock_camera.make_current()
	_dock_hub.call(&"set_interaction_enabled", true)
	_transition_completion_result = {}
	var started: Dictionary = _dock_hub.call(&"return_to_overview")
	_dock_hub.call(&"set_interaction_enabled", false)
	if not started.get("ok", false):
		_state = STATE_DISEMBARKING
		_disembark_rollback_pending = true
		var rollback := _rollback_disembarking()
		if not rollback.get("ok", false):
			_report_once(rollback.get("error", &"world_reattachment_failed"))
			return rollback
		_report_once(started.get("error", &"disembarking_transition_failed"))
		return started
	_disembark_rollback_pending = false
	_state = STATE_DISEMBARKING
	return {"ok": true}


func advance_virtual(delta: float) -> Dictionary:
	if _state == STATE_DISEMBARKING and _disembark_rollback_pending:
		var recovery := _rollback_disembarking()
		if not recovery.get("ok", false):
			_report_once(recovery.get(
				"error", &"world_reattachment_failed"))
			return recovery
		return {"ok": true, "completed": true, "recovered": true}
	var active_state := _state
	_transition_completion_result = {}
	var advanced: Dictionary
	match active_state:
		STATE_BOARDING:
			advanced = _boarding_camera_controller.call(
				&"advance_virtual", delta)
		STATE_DISEMBARKING:
			advanced = _dock_return_camera_controller.call(
				&"advance_virtual", delta)
		STATE_DOCKING:
			advanced = _docking_controller.call(&"advance_virtual", delta)
		_:
			return {"ok": false, "error": &"transition_inactive"}
	if not advanced.get("ok", false):
		var rollback := {"ok": true}
		match active_state:
			STATE_BOARDING:
				_restore_dock_after_boarding_failure()
			STATE_DOCKING:
				_restore_sailing_after_docking_failure()
			STATE_DISEMBARKING:
				_disembark_rollback_pending = true
				rollback = _rollback_disembarking()
		if not rollback.get("ok", false):
			_report_once(rollback.get(
				"error", &"world_reattachment_failed"))
			return rollback
		_report_once(advanced.get("error", &"transition_failed"))
		return advanced
	if not _transition_completion_result.is_empty() \
			and not _transition_completion_result.get("ok", false):
		return _transition_completion_result
	return advanced


func current_state() -> StringName:
	return _state


func diagnostics() -> PackedStringArray:
	return _diagnostics.duplicate()


func _prepare_persistent_contracts() -> Dictionary:
	if _persistent_ready:
		return {"ok": true}
	var resolved := _resolve_persistent_contracts()
	if not resolved.get("ok", false):
		return resolved
	_connect_persistent_signals()
	var initialized: Dictionary = _session.call(&"initialize_session")
	if not initialized.get("ok", false):
		return initialized
	var bound: Dictionary = _warehouse.call(&"bind_session", _session)
	if not bound.get("ok", false):
		_report_once(bound.get("error", &"warehouse_bind_failed"))
		return bound
	var shop_bound: Dictionary = _shop.call(&"bind_session", _session)
	if not shop_bound.get("ok", false):
		_report_once(shop_bound.get("error", &"shop_bind_failed"))
		return shop_bound
	_persistent_ready = true
	return {"ok": true}


func _resolve_persistent_contracts() -> Dictionary:
	_dock_hub = get_node_or_null(dock_hub_path)
	if not _has_contract(_dock_hub,
			[&"current_view", &"interaction_enabled",
				&"set_interaction_enabled", &"return_to_overview"],
			[&"boarding_requested"]):
		return {"ok": false, "error": &"invalid_dock_hub_path"}
	_boarding_camera_controller = get_node_or_null(
		boarding_camera_controller_path)
	if not _has_contract(_boarding_camera_controller,
			[&"request_transition", &"advance_virtual",
				&"cancel_transition", &"reset_controller",
				&"is_interaction_locked"],
			[&"transition_completed"]):
		return {
			"ok": false,
			"error": &"invalid_boarding_camera_controller_path",
		}
	_dock_return_camera_controller = get_node_or_null(
		dock_return_camera_controller_path)
	if not _has_contract(_dock_return_camera_controller,
			[&"request_transition", &"advance_virtual",
				&"cancel_transition", &"reset_controller",
				&"is_interaction_locked"],
			[&"transition_completed"]):
		return {
			"ok": false,
			"error": &"invalid_dock_return_camera_controller_path",
		}
	_dock_camera = get_node_or_null(dock_camera_path) as Camera3D
	if _dock_camera == null:
		return {"ok": false, "error": &"invalid_dock_camera_path"}
	_boarding_anchor = get_node_or_null(boarding_anchor_path) as Node3D
	if _boarding_anchor == null:
		return {"ok": false, "error": &"invalid_boarding_anchor_path"}
	_dock_visual_root = get_node_or_null(dock_visual_root_path) as Node3D
	if _dock_visual_root == null:
		return {"ok": false, "error": &"invalid_dock_visual_root_path"}
	_sailing_dock_proxy = get_node_or_null(
		sailing_dock_proxy_path) as Node3D
	if _sailing_dock_proxy == null:
		return {"ok": false, "error": &"invalid_sailing_dock_proxy_path"}
	_runtime_parent = get_node_or_null(
		fishing_runtime_parent_path) as Node3D
	if _runtime_parent == null:
		return {
			"ok": false,
			"error": &"invalid_fishing_runtime_parent_path",
		}
	_docking_controller = get_node_or_null(docking_controller_path)
	if not _has_contract(_docking_controller,
			[&"bind_runtime", &"request_alignment", &"advance_virtual",
				&"restore_sailing", &"unbind_runtime"],
			[&"docking_requested", &"alignment_completed",
				&"disembark_requested"]):
		return {"ok": false, "error": &"invalid_docking_controller_path"}
	_session = get_node_or_null(session_coordinator_path)
	if not _has_contract(_session,
			[&"initialize_session", &"attach_world", &"detach_world",
				&"active_world", &"warehouse_entries", &"session_snapshot"],
			[&"session_changed"]):
		return {"ok": false, "error": &"invalid_session_coordinator_path"}
	_warehouse = get_node_or_null(warehouse_presenter_path)
	if not _has_contract(_warehouse, [&"bind_session", &"refresh"]):
		return {"ok": false, "error": &"invalid_warehouse_presenter_path"}
	_shop = get_node_or_null(shop_presenter_path)
	if not _has_contract(_shop, [&"bind_session", &"refresh"]):
		return {"ok": false, "error": &"invalid_shop_presenter_path"}
	return {"ok": true}


func _connect_persistent_signals() -> void:
	_connect_once(_dock_hub, &"boarding_requested",
		Callable(self, "_on_boarding_requested"))
	_connect_once(_boarding_camera_controller, &"transition_completed",
		Callable(self, "_on_boarding_camera_transition_completed"))
	_connect_once(_dock_return_camera_controller, &"transition_completed",
		Callable(self, "_on_dock_return_camera_transition_completed"))
	_connect_once(_docking_controller, &"docking_requested",
		Callable(self, "_on_docking_requested"))
	_connect_once(_docking_controller, &"alignment_completed",
		Callable(self, "_on_alignment_completed"))
	_connect_once(_docking_controller, &"disembark_requested",
		Callable(self, "_on_disembark_requested"))


func _on_boarding_requested() -> void:
	request_boarding()


func _on_docking_requested() -> void:
	request_docking()


func _on_alignment_completed() -> void:
	if _state == STATE_DOCKING:
		_alignment_completed = true


func _on_disembark_requested() -> void:
	request_disembarking()


func _on_boarding_camera_transition_completed() -> void:
	if _state == STATE_BOARDING:
		_transition_completion_result = _complete_boarding()


func _on_dock_return_camera_transition_completed() -> void:
	if _state == STATE_DISEMBARKING:
		_transition_completion_result = _complete_disembarking()


func _complete_boarding() -> Dictionary:
	if fishing_world_scene == null:
		return _boarding_failure(&"missing_fishing_world_scene")
	var instance := fishing_world_scene.instantiate()
	if instance == null:
		return _boarding_failure(&"fishing_world_instantiation_failed")
	var runtime := _resolve_world_contracts(instance)
	if not runtime.get("ok", false):
		instance.free()
		return _boarding_failure(runtime.get("error", &"invalid_fishing_world"))
	var session_snapshot: Variant = _session.call(&"session_snapshot")
	if not session_snapshot is Dictionary \
			or not session_snapshot.get("owned_rod_ids", null) is Array:
		instance.free()
		return _boarding_failure(&"invalid_owned_rod_snapshot")
	var configured_rods: Dictionary = runtime.world_controller.call(
		&"configure_owned_rods", session_snapshot.owned_rod_ids)
	if not configured_rods.get("ok", false):
		instance.free()
		return _boarding_failure(configured_rods.get(
			"error", &"owned_rod_configuration_failed"))

	_runtime_parent.add_child(instance)
	var attached: Dictionary = _session.call(
		&"attach_world", runtime.world_controller)
	if not attached.get("ok", false):
		instance.free()
		return _boarding_failure(
			attached.get("error", &"world_attachment_failed"))
	var bound: Dictionary = _docking_controller.call(
		&"bind_runtime", runtime.canoe_body, runtime.canoe_controller)
	if not bound.get("ok", false):
		_session.call(&"detach_world", runtime.world_controller)
		instance.free()
		return _boarding_failure(bound.get("error", &"docking_bind_failed"))

	_world_root = instance
	_world_controller = runtime.world_controller
	_canoe_body = runtime.canoe_body
	_canoe_controller = runtime.canoe_controller
	_fishing_camera = runtime.fishing_camera
	_canoe_controller.call(&"set_control_enabled", true)
	_fishing_camera.make_current()
	_dock_visual_root.visible = false
	_sailing_dock_proxy.visible = true
	_alignment_completed = false
	_disembark_rollback_pending = false
	_state = STATE_SAILING
	return {"ok": true}


func _complete_disembarking() -> Dictionary:
	_docking_controller.call(&"unbind_runtime")
	if _world_root != null and is_instance_valid(_world_root):
		_world_root.free()
	_clear_world_references()
	_dock_visual_root.visible = true
	_sailing_dock_proxy.visible = false
	_dock_camera.make_current()
	_dock_hub.call(&"set_interaction_enabled", true)
	_alignment_completed = false
	_disembark_rollback_pending = false
	_state = STATE_DOCK
	var refreshed: Dictionary = _warehouse.call(&"refresh")
	if not refreshed.get("ok", false):
		_report_once(refreshed.get("error", &"warehouse_refresh_failed"))
		return refreshed
	var shop_refreshed: Dictionary = _shop.call(&"refresh")
	if not shop_refreshed.get("ok", false):
		_report_once(shop_refreshed.get("error", &"shop_refresh_failed"))
		return shop_refreshed
	return {"ok": true}


func _resolve_world_contracts(instance: Node) -> Dictionary:
	if not instance is Node3D:
		return {"ok": false, "error": &"invalid_fishing_world_root"}
	if world_controller_relative_path.is_empty():
		return {
			"ok": false,
			"error": &"invalid_world_controller_relative_path",
		}
	var world := instance.get_node_or_null(world_controller_relative_path)
	if not _has_contract(
			world, [&"can_dock", &"configure_owned_rods"], [&"catch_ready"]):
		return {
			"ok": false,
			"error": &"invalid_world_controller_relative_path",
		}
	if canoe_body_relative_path.is_empty():
		return {"ok": false, "error": &"invalid_canoe_body_relative_path"}
	var body := instance.get_node_or_null(
		canoe_body_relative_path) as CharacterBody3D
	if body == null:
		return {"ok": false, "error": &"invalid_canoe_body_relative_path"}
	if canoe_controller_relative_path.is_empty():
		return {
			"ok": false,
			"error": &"invalid_canoe_controller_relative_path",
		}
	var canoe_controller := instance.get_node_or_null(
		canoe_controller_relative_path)
	if not _has_contract(
			canoe_controller, [&"set_control_enabled", &"current_speed"]):
		return {
			"ok": false,
			"error": &"invalid_canoe_controller_relative_path",
		}
	if fishing_camera_relative_path.is_empty():
		return {
			"ok": false,
			"error": &"invalid_fishing_camera_relative_path",
		}
	var fishing_camera := instance.get_node_or_null(
		fishing_camera_relative_path) as Camera3D
	if fishing_camera == null:
		return {
			"ok": false,
			"error": &"invalid_fishing_camera_relative_path",
		}
	return {
		"ok": true,
		"world_controller": world,
		"canoe_body": body,
		"canoe_controller": canoe_controller,
		"fishing_camera": fishing_camera,
	}


func _boarding_failure(code: StringName) -> Dictionary:
	_restore_dock_after_boarding_failure()
	_report_once(code)
	return {"ok": false, "error": code}


func _restore_dock_after_boarding_failure() -> void:
	if _boarding_camera_controller != null:
		_boarding_camera_controller.call(&"cancel_transition")
		_boarding_camera_controller.call(
			&"reset_controller", _boarding_camera_start)
	if _dock_camera != null:
		_dock_camera.make_current()
	if _dock_visual_root != null:
		_dock_visual_root.visible = true
	if _sailing_dock_proxy != null:
		_sailing_dock_proxy.visible = false
	if _dock_hub != null:
		_dock_hub.call(&"set_interaction_enabled", true)
	if _docking_controller != null:
		_docking_controller.call(&"unbind_runtime")
	_cleanup_partial_world()
	_alignment_completed = false
	_disembark_rollback_pending = false
	_state = STATE_DOCK


func _restore_sailing_after_docking_failure() -> void:
	if _docking_controller != null:
		_docking_controller.call(&"restore_sailing")
	if _canoe_controller != null and is_instance_valid(_canoe_controller):
		_canoe_controller.call(&"set_control_enabled", true)
	if _sailing_dock_proxy != null:
		_sailing_dock_proxy.visible = true
	_alignment_completed = false
	_disembark_rollback_pending = false
	_state = STATE_SAILING


func _restore_aligned_docking(commit_state := true) -> void:
	if _dock_return_camera_controller != null:
		_dock_return_camera_controller.call(&"cancel_transition")
	if _boarding_camera_controller != null:
		_boarding_camera_controller.call(
			&"reset_controller", _camera_local_transform_for(_boarding_anchor))
	if _dock_visual_root != null:
		_dock_visual_root.visible = false
	if _sailing_dock_proxy != null:
		_sailing_dock_proxy.visible = true
	if _dock_hub != null:
		_dock_hub.call(&"set_interaction_enabled", false)
	if _fishing_camera != null and is_instance_valid(_fishing_camera):
		_fishing_camera.make_current()
	if commit_state:
		_disembark_rollback_pending = false
		_state = STATE_DOCKING


func _rollback_disembarking() -> Dictionary:
	var reattached := {"ok": true}
	if _session != null and _world_controller != null \
			and _session.call(&"active_world") != _world_controller:
		reattached = _session.call(&"attach_world", _world_controller)
	if not reattached.get("ok", false):
		_restore_aligned_docking(false)
		_disembark_rollback_pending = true
		_state = STATE_DISEMBARKING
		return reattached
	_restore_aligned_docking()
	return reattached


func _cleanup_partial_world() -> void:
	if _world_controller != null and _session != null:
		_session.call(&"detach_world", _world_controller)
	if _world_root != null and is_instance_valid(_world_root):
		_world_root.free()
	_clear_world_references()


func _clear_world_references() -> void:
	_world_root = null
	_world_controller = null
	_canoe_body = null
	_canoe_controller = null
	_fishing_camera = null


func _camera_local_transform_for(anchor: Node3D) -> Transform3D:
	if anchor == null or _dock_camera == null:
		return Transform3D.IDENTITY
	var camera_parent := _dock_camera.get_parent_node_3d()
	if camera_parent == null:
		return anchor.global_transform
	return camera_parent.global_transform.affine_inverse() \
		* anchor.global_transform


func _state_rejection() -> Dictionary:
	if _state in [STATE_BOARDING, STATE_DOCKING, STATE_DISEMBARKING]:
		return {"ok": false, "error": &"transition_in_progress"}
	return {"ok": false, "error": &"invalid_state"}


func _has_contract(candidate: Node, methods: Array[StringName],
		signals: Array[StringName] = []) -> bool:
	if candidate == null or not is_instance_valid(candidate):
		return false
	for method_name in methods:
		if not candidate.has_method(method_name):
			return false
	for signal_name in signals:
		if not candidate.has_signal(signal_name):
			return false
	return true


func _connect_once(source: Node, signal_name: StringName,
		callback: Callable) -> void:
	if not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	_append_contract_warning(warnings, dock_hub_path, "dock_hub_path",
		[&"current_view", &"interaction_enabled",
			&"set_interaction_enabled", &"return_to_overview"],
		[&"boarding_requested"])
	_append_contract_warning(warnings, boarding_camera_controller_path,
		"boarding_camera_controller_path",
		[&"request_transition", &"advance_virtual",
			&"cancel_transition", &"reset_controller",
			&"is_interaction_locked"],
		[&"transition_completed"])
	_append_contract_warning(warnings, dock_return_camera_controller_path,
		"dock_return_camera_controller_path",
		[&"request_transition", &"advance_virtual",
			&"cancel_transition", &"reset_controller",
			&"is_interaction_locked"],
		[&"transition_completed"])
	_append_type_warning(
		warnings, dock_camera_path, "dock_camera_path", "Camera3D")
	_append_type_warning(
		warnings, boarding_anchor_path, "boarding_anchor_path", "Node3D")
	_append_type_warning(
		warnings, dock_visual_root_path, "dock_visual_root_path", "Node3D")
	_append_type_warning(warnings, sailing_dock_proxy_path,
		"sailing_dock_proxy_path", "Node3D")
	_append_type_warning(warnings, fishing_runtime_parent_path,
		"fishing_runtime_parent_path", "Node3D")
	_append_contract_warning(warnings, docking_controller_path,
		"docking_controller_path",
		[&"bind_runtime", &"request_alignment", &"advance_virtual",
			&"restore_sailing", &"unbind_runtime"],
		[&"docking_requested", &"alignment_completed",
			&"disembark_requested"])
	_append_contract_warning(warnings, session_coordinator_path,
		"session_coordinator_path",
		[&"initialize_session", &"attach_world", &"detach_world",
			&"active_world", &"warehouse_entries", &"session_snapshot"],
		[&"session_changed"])
	_append_contract_warning(warnings, warehouse_presenter_path,
		"warehouse_presenter_path", [&"bind_session", &"refresh"])
	_append_contract_warning(warnings, shop_presenter_path,
		"shop_presenter_path", [&"bind_session", &"refresh"])

	if fishing_world_scene == null:
		warnings.append("Assign fishing_world_scene to a PackedScene.")
		for property_name in [
			"world_controller_relative_path",
			"canoe_body_relative_path",
			"canoe_controller_relative_path",
			"fishing_camera_relative_path",
		]:
			warnings.append(
				"%s cannot validate without fishing_world_scene." \
				% property_name)
	else:
		var instance := fishing_world_scene.instantiate()
		if instance == null:
			warnings.append("fishing_world_scene must instantiate successfully.")
		else:
			if not instance is Node3D:
				warnings.append(
					"fishing_world_scene must instantiate a Node3D root.")
			var world := instance.get_node_or_null(
				world_controller_relative_path) \
				if not world_controller_relative_path.is_empty() else null
			if not _has_contract(world,
					[&"can_dock", &"configure_owned_rods"],
					[&"catch_ready"]):
				warnings.append(
					"world_controller_relative_path must resolve to a node " \
					+ "exposing can_dock, configure_owned_rods, and catch_ready.")
			var body := instance.get_node_or_null(canoe_body_relative_path) \
				if not canoe_body_relative_path.is_empty() else null
			if not body is CharacterBody3D:
				warnings.append(
					"canoe_body_relative_path must resolve to a CharacterBody3D.")
			var canoe_controller := instance.get_node_or_null(
				canoe_controller_relative_path) \
				if not canoe_controller_relative_path.is_empty() else null
			if not _has_contract(canoe_controller,
					[&"set_control_enabled", &"current_speed"]):
				warnings.append(
					"canoe_controller_relative_path must resolve to a " \
					+ "compatible canoe controller.")
			var fishing_camera := instance.get_node_or_null(
				fishing_camera_relative_path) \
				if not fishing_camera_relative_path.is_empty() else null
			if not fishing_camera is Camera3D:
				warnings.append(
					"fishing_camera_relative_path must resolve to a Camera3D.")
			instance.free()
	return warnings


func _append_contract_warning(warnings: PackedStringArray, path: NodePath,
		property_name: String, methods: Array[StringName],
		signals: Array[StringName] = []) -> void:
	var candidate := get_node_or_null(path) if not path.is_empty() else null
	if not _has_contract(candidate, methods, signals):
		warnings.append(
			"Assign %s to a compatible node." % property_name)


func _append_type_warning(warnings: PackedStringArray, path: NodePath,
		property_name: String, type_name: String) -> void:
	var candidate := get_node_or_null(path) if not path.is_empty() else null
	var valid := false
	match type_name:
		"Camera3D":
			valid = candidate is Camera3D
		"Node3D":
			valid = candidate is Node3D
	if not valid:
		warnings.append(
			"Assign %s to a %s." % [property_name, type_name])


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	_diagnostics.append(String(code))
	push_warning("DemoGameFlowController: %s" % code)
