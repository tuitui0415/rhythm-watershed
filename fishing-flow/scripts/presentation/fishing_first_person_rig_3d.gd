class_name FishingFirstPersonRig3D
extends Node3D

@export_node_path("Camera3D") var camera_path: NodePath
@export_node_path("Node3D") var hands_root_path: NodePath
@export_node_path("Node3D") var rod_mount_path: NodePath
@export_node_path("Node3D") var card_rail_path: NodePath
@export_node_path("Node3D") var tension_meter_path: NodePath
@export_node_path("Node3D") var caught_root_path: NodePath
@export_node_path("Node3D") var recalled_root_path: NodePath
@export_node_path("Node3D") var escaped_root_path: NodePath
@export_range(0.0, 2.0, 0.01) var motion_seconds := 0.18
@export_range(0.0, 1.0, 0.01) var tug_radians := 0.12
@export_range(0.01, 2.0, 0.01) var rod_return_seconds := 0.22
@export_range(0.0, 1.0, 0.01) var hand_exit_drop := 0.10

var _camera: Camera3D
var _hands: Node3D
var _rod_mount: Node3D
var _card_rail: Node3D
var _tension_meter: Node3D
var _caught: Node3D
var _recalled: Node3D
var _escaped: Node3D
var _active_rod: Node3D
var _active_rod_parent: Node
var _active_rod_index := -1
var _active_rod_baseline_transform := Transform3D.IDENTITY
var _active_rod_baseline_visible := true
var _hands_baseline := Transform3D.IDENTITY
var _mount_baseline := Transform3D.IDENTITY
var _baselines_captured := false
var _motion_tween: Tween
var _rod_return_tween: Tween
var _reported_wiring := false
var _loop_angle := 0.0
var _loop_period_s := 1.0
var _loop_elapsed_s := 0.0


func _ready() -> void:
	_resolve_references(true)
	_capture_baselines()


func _process(delta: float) -> void:
	if _loop_angle == 0.0 or _hands == null or _rod_mount == null:
		return
	_loop_elapsed_s = fmod(_loop_elapsed_s + maxf(delta, 0.0), _loop_period_s)
	_apply_loop_pose()


func show_sailing() -> void:
	if not _resolve_references(true):
		return
	_kill_tween()
	_loop_angle = 0.0
	_card_rail.visible = false
	_tension_meter.visible = false
	_set_outcome_visible(&"")
	if _rod_return_tween != null:
		return
	if _active_rod != null and is_instance_valid(_active_rod_parent):
		_start_rod_return()
		return
	_restore_baselines()
	_hands.visible = false
	_clear_active_rod()


func begin_fishing(rod_visual: Node3D) -> void:
	if not _resolve_references(true):
		return
	if _rod_return_tween != null:
		_finish_rod_return(true)
	_capture_baselines()
	_set_outcome_visible(&"")
	_hands.visible = true
	_card_rail.visible = true
	_tension_meter.visible = true
	_active_rod = rod_visual
	if _active_rod != null:
		_active_rod_parent = _active_rod.get_parent()
		_active_rod_index = _active_rod.get_index()
		_active_rod_baseline_transform = _active_rod.transform
		_active_rod_baseline_visible = _active_rod.visible
		_active_rod.visible = true
		_active_rod.reparent(_rod_mount, false)
		_active_rod.transform = Transform3D.IDENTITY
	_play_motion(-tug_radians)


func apply_event(event: Dictionary) -> void:
	match event.get("type", &""):
		&"phase_changed":
			match event.get("state", &""):
				&"transition_to_cast", &"casting":
					_play_motion(-tug_radians * 1.35)
				&"transition_to_wait", &"waiting":
					_start_loop_motion(tug_radians * 0.18, motion_seconds * 5.0)
				&"struggling":
					_play_motion(tug_radians)
				&"transition_to_reel", &"reeling":
					_start_loop_motion(-tug_radians * 0.65, motion_seconds * 3.0)
		&"environment_locked":
			_play_motion(-tug_radians)
		&"fish_bite", &"struggle_started":
			_play_motion(tug_radians)
		&"stamina_changed":
			var direction := 1.0 if float(event.get("fish_delta_ratio", 0.0)) < 0.0 else -1.0
			_play_motion(tug_radians * direction)
		&"hooked":
			_play_motion(tug_radians * 1.8)
		&"fish_revealed":
			_play_motion(-tug_radians * 1.4)
		&"line_recalled":
			show_result(&"recalled")
		&"fish_escaped":
			show_result(&"escaped")


func show_result(outcome: StringName) -> void:
	if not _resolve_references(true):
		return
	_set_outcome_visible(outcome)
	_card_rail.visible = false
	_tension_meter.visible = outcome == &"caught" or outcome == &"escaped"
	_play_motion(-tug_radians if outcome == &"caught" else tug_radians)


func _play_motion(angle: float) -> void:
	if _hands == null or _rod_mount == null:
		return
	_kill_tween()
	_loop_angle = 0.0
	_hands.transform = _hands_baseline
	_rod_mount.transform = _mount_baseline
	_hands.rotate_x(angle)
	_rod_mount.rotate_x(angle * 0.75)
	if not is_inside_tree() or motion_seconds <= 0.0:
		_hands.transform = _hands_baseline
		_rod_mount.transform = _mount_baseline
		return
	_motion_tween = create_tween().set_parallel(true)
	_motion_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion_tween.tween_property(_hands, "transform", _hands_baseline, motion_seconds)
	_motion_tween.tween_property(_rod_mount, "transform", _mount_baseline, motion_seconds)


func _start_loop_motion(angle: float, period_s: float) -> void:
	if _hands == null or _rod_mount == null:
		return
	_kill_tween()
	_loop_angle = angle
	_loop_period_s = maxf(period_s, 0.05)
	_loop_elapsed_s = _loop_period_s * 0.25
	_apply_loop_pose()


func _apply_loop_pose() -> void:
	var angle := _loop_angle * sin(TAU * _loop_elapsed_s / _loop_period_s)
	_hands.transform = _hands_baseline
	_rod_mount.transform = _mount_baseline
	_hands.rotate_x(angle)
	_rod_mount.rotate_x(angle * 0.75)


func _resolve_references(report_runtime: bool) -> bool:
	_camera = get_node_or_null(camera_path) as Camera3D
	_hands = get_node_or_null(hands_root_path) as Node3D
	_rod_mount = get_node_or_null(rod_mount_path) as Node3D
	_card_rail = get_node_or_null(card_rail_path) as Node3D
	_tension_meter = get_node_or_null(tension_meter_path) as Node3D
	_caught = _optional_node(caught_root_path)
	_recalled = _optional_node(recalled_root_path)
	_escaped = _optional_node(escaped_root_path)
	var valid := _camera != null and _hands != null and _rod_mount != null \
		and _card_rail != null and _tension_meter != null
	if valid:
		_reported_wiring = false
		_capture_baselines()
	elif report_runtime and not _reported_wiring:
		_reported_wiring = true
		push_error("FishingFirstPersonRig3D: assign camera_path, hands_root_path, rod_mount_path, card_rail_path, and tension_meter_path.")
	return valid


func _optional_node(path: NodePath) -> Node3D:
	return null if path.is_empty() else get_node_or_null(path) as Node3D


func _capture_baselines() -> void:
	if _baselines_captured or _hands == null or _rod_mount == null:
		return
	_hands_baseline = _hands.transform
	_mount_baseline = _rod_mount.transform
	_baselines_captured = true


func _restore_baselines() -> void:
	if _baselines_captured:
		_hands.transform = _hands_baseline
		_rod_mount.transform = _mount_baseline


func _start_rod_return() -> void:
	_active_rod.reparent(_active_rod_parent, true)
	if _active_rod_index >= 0:
		_active_rod_parent.move_child(_active_rod,
			mini(_active_rod_index, _active_rod_parent.get_child_count() - 1))
	var lowered_hands := _hands_baseline
	lowered_hands.origin.y -= hand_exit_drop
	if not is_inside_tree() or rod_return_seconds <= 0.0:
		_finish_rod_return(false)
		return
	_hands.visible = true
	_rod_return_tween = create_tween().set_parallel(true)
	_rod_return_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_rod_return_tween.tween_property(
		_active_rod, "transform", _active_rod_baseline_transform, rod_return_seconds)
	_rod_return_tween.tween_property(
		_hands, "transform", lowered_hands, rod_return_seconds)
	_rod_return_tween.finished.connect(_finish_rod_return.bind(false), CONNECT_ONE_SHOT)


func _finish_rod_return(kill_tween: bool) -> void:
	if kill_tween and _rod_return_tween != null:
		_rod_return_tween.kill()
	_rod_return_tween = null
	if _active_rod != null and is_instance_valid(_active_rod):
		_active_rod.transform = _active_rod_baseline_transform
		_active_rod.visible = _active_rod_baseline_visible
	_restore_baselines()
	_hands.visible = false
	_clear_active_rod()


func _clear_active_rod() -> void:
	_active_rod = null
	_active_rod_parent = null
	_active_rod_index = -1


func _set_outcome_visible(outcome: StringName) -> void:
	if _caught != null: _caught.visible = outcome == &"caught"
	if _recalled != null: _recalled.visible = outcome == &"recalled"
	if _escaped != null: _escaped.visible = outcome == &"escaped"


func _kill_tween() -> void:
	if _motion_tween != null:
		_motion_tween.kill()
		_motion_tween = null


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	_append_required_warning(warnings, camera_path, "camera_path", true)
	_append_required_warning(warnings, hands_root_path, "hands_root_path")
	_append_required_warning(warnings, rod_mount_path, "rod_mount_path")
	_append_required_warning(warnings, card_rail_path, "card_rail_path")
	_append_required_warning(warnings, tension_meter_path, "tension_meter_path")
	for entry in [[caught_root_path, "caught_root_path"], [recalled_root_path, "recalled_root_path"],
			[escaped_root_path, "escaped_root_path"]]:
		if not entry[0].is_empty() and not get_node_or_null(entry[0]) is Node3D:
			warnings.append("Optional %s must point to a Node3D." % entry[1])
	if motion_seconds < 0.0 or tug_radians < 0.0 or rod_return_seconds <= 0.0 \
			or hand_exit_drop < 0.0:
		warnings.append("Use non-negative pose tuning and a positive rod_return_seconds.")
	return warnings


func _append_required_warning(warnings: PackedStringArray, path: NodePath,
		property_name: String, require_camera := false) -> void:
	var node := get_node_or_null(path)
	if path.is_empty() or (not node is Camera3D if require_camera else not node is Node3D):
		warnings.append("Assign %s to a valid %s." % [property_name, "Camera3D" if require_camera else "Node3D"])
