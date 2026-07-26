@tool
class_name CanoeController
extends Node

const MotionModel = preload("res://scripts/world/canoe_motion_model.gd")
const REQUIRED_INPUT_ACTIONS: Array[StringName] = [
	&"canoe_forward", &"canoe_reverse", &"canoe_turn_left", &"canoe_turn_right",
]

@export_node_path("CharacterBody3D") var body_path: NodePath
@export var control_enabled := true
@export_range(0.0, 100.0, 0.1) var forward_accel := 4.0
@export_range(0.0, 100.0, 0.1) var reverse_accel := 2.0
@export_range(0.0, 100.0, 0.1) var drag := 1.0
@export_range(0.0, 100.0, 0.1) var max_forward_speed := 6.0
@export_range(0.0, 100.0, 0.1) var max_reverse_speed := 2.0
@export_range(0.0, 20.0, 0.01) var turn_speed := 1.5
@export_range(0.0, 1.0, 0.01) var turn_speed_floor := 0.15
@export_range(0.0, 10.0, 0.01) var stopped_threshold := 0.05

var _body: CharacterBody3D
var _speed := 0.0
var _heading := 0.0
var _reported_missing_body := false
var _reported_missing_actions := false


func _ready() -> void:
	_resolve_body()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _body == null:
		_resolve_body()
	if _body == null:
		if not _reported_missing_body:
			_reported_missing_body = true
			push_error("CanoeController: body_path must point to a CharacterBody3D.")
		return
	if not control_enabled:
		_speed = 0.0
		_body.velocity = Vector3.ZERO
		return
	var missing_actions := missing_input_actions()
	if not missing_actions.is_empty():
		if not _reported_missing_actions:
			_reported_missing_actions = true
			_report_missing_input_actions(missing_actions)
		return
	_reported_missing_actions = false
	var input_axis := Vector2(
		player_view_turn_axis(
			Input.get_action_strength(&"canoe_turn_left"),
			Input.get_action_strength(&"canoe_turn_right")
		),
		Input.get_axis(&"canoe_reverse", &"canoe_forward")
	)
	var stepped := MotionModel.step(_speed, _heading, input_axis, delta, _tuning())
	if not stepped.get("ok", false):
		return
	_speed = stepped.speed
	if MotionModel.is_stopped(_speed, stopped_threshold):
		_speed = 0.0
	_heading = stepped.heading
	_body.rotation.y = _heading
	var forward := -_body.global_transform.basis.z
	_body.velocity = Vector3(forward.x * _speed, 0.0, forward.z * _speed)
	_body.move_and_slide()


func set_control_enabled(value: bool) -> void:
	control_enabled = value
	if not value:
		_speed = 0.0
		if _body != null:
			_body.velocity = Vector3.ZERO


func current_speed() -> float:
	return _speed


func is_stopped() -> bool:
	return MotionModel.is_stopped(_speed, stopped_threshold)


func set_speed_for_test(value: float) -> void:
	_speed = value


static func player_view_turn_axis(left_strength: float, right_strength: float) -> float:
	return clampf(left_strength - right_strength, -1.0, 1.0)


func missing_input_actions() -> Array[StringName]:
	var missing: Array[StringName] = []
	for action in REQUIRED_INPUT_ACTIONS:
		if not InputMap.has_action(action):
			missing.append(action)
	return missing


func _report_missing_input_actions(actions: Array[StringName]) -> void:
	push_error("CanoeController: missing InputMap actions: %s. Run FishingWorldSliceBuilder again." \
		% ", ".join(actions))


func _tuning() -> Dictionary:
	return {
		"forward_accel": forward_accel,
		"reverse_accel": reverse_accel,
		"drag": drag,
		"max_forward_speed": max_forward_speed,
		"max_reverse_speed": max_reverse_speed,
		"turn_speed": turn_speed,
		"turn_speed_floor": turn_speed_floor,
	}


func _resolve_body() -> void:
	_body = get_node_or_null(body_path) as CharacterBody3D
	if _body != null:
		_heading = _body.rotation.y
		_reported_missing_body = false


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if body_path.is_empty() or not get_node_or_null(body_path) is CharacterBody3D:
		warnings.append("Assign body_path to the controlled CharacterBody3D.")
	if forward_accel < 0.0 or reverse_accel < 0.0 or drag < 0.0 \
			or max_forward_speed <= 0.0 or max_reverse_speed <= 0.0 \
			or turn_speed < 0.0 or turn_speed_floor < 0.0 or stopped_threshold < 0.0:
		warnings.append("Use non-negative canoe tuning and positive forward/reverse speed limits.")
	return warnings
