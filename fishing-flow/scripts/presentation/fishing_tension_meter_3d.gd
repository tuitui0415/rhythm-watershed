class_name FishingTensionMeter3D
extends Node3D

const TensionModel = preload("res://scripts/presentation/fishing_tension_model.gd")

@export_node_path("Node3D") var marker_path: NodePath
@export_range(0.01, 20.0, 0.01) var travel_distance := 1.0
@export_range(0.0, 10.0, 0.01) var base_impulse := 2.0
@export_range(1.0, 10.0, 0.01) var low_stamina_multiplier := 2.0
@export_range(0.0, 3.0, 0.01) var settle_seconds := 0.18

var _marker: Node3D
var _player_ratio := 1.0
var _fish_ratio := 1.0
var _equilibrium := 0.0
var _settle_tween: Tween
var _reported_missing_marker := false


func _ready() -> void:
	_resolve_marker(true)


func set_ratios(player_ratio: float, fish_ratio: float) -> void:
	_player_ratio = clampf(player_ratio, 0.0, 1.0)
	_fish_ratio = clampf(fish_ratio, 0.0, 1.0)
	var evaluated := TensionModel.evaluate(
		_player_ratio, _fish_ratio, 0.0, 0.0, base_impulse, low_stamina_multiplier
	)
	_equilibrium = evaluated.equilibrium
	var marker := _resolve_marker(true)
	if marker == null:
		return
	if _settle_tween != null and _settle_tween.is_running():
		return
	_kill_tween()
	marker.position.x = _equilibrium * travel_distance


func apply_stamina_event(event: Dictionary) -> void:
	var evaluated := TensionModel.evaluate(
		float(event.get("player_ratio", _player_ratio)),
		float(event.get("fish_ratio", _fish_ratio)),
		float(event.get("player_delta_ratio", 0.0)),
		float(event.get("fish_delta_ratio", 0.0)),
		base_impulse, low_stamina_multiplier
	)
	_player_ratio = clampf(float(event.get("player_ratio", _player_ratio)), 0.0, 1.0)
	_fish_ratio = clampf(float(event.get("fish_ratio", _fish_ratio)), 0.0, 1.0)
	_equilibrium = evaluated.equilibrium
	var marker := _resolve_marker(true)
	if marker == null:
		return
	_kill_tween()
	marker.position.x = clampf(_equilibrium + evaluated.impulse, -1.0, 1.0) * travel_distance
	if not is_inside_tree() or settle_seconds <= 0.0:
		marker.position.x = _equilibrium * travel_distance
		return
	_settle_tween = create_tween()
	_settle_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_settle_tween.tween_property(marker, "position:x", _equilibrium * travel_distance, settle_seconds)


func snap_terminal(outcome: StringName) -> void:
	var marker := _resolve_marker(true)
	if marker == null:
		return
	_kill_tween()
	if outcome == &"caught":
		marker.position.x = travel_distance
	elif outcome == &"escaped":
		marker.position.x = -travel_distance


func _resolve_marker(report_runtime: bool) -> Node3D:
	var node := get_node_or_null(marker_path)
	if node is Node3D:
		_marker = node
		_reported_missing_marker = false
		return _marker
	_marker = null
	if report_runtime and not _reported_missing_marker:
		_reported_missing_marker = true
		push_error("FishingTensionMeter3D: marker_path must point to a Node3D.")
	return null


func _kill_tween() -> void:
	if _settle_tween != null:
		_settle_tween.kill()
		_settle_tween = null


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if marker_path.is_empty() or not get_node_or_null(marker_path) is Node3D:
		warnings.append("Assign marker_path to the movable Node3D marker.")
	if travel_distance <= 0.0:
		warnings.append("travel_distance must be positive.")
	if base_impulse < 0.0 or low_stamina_multiplier < 1.0 or settle_seconds < 0.0:
		warnings.append("Use non-negative impulse/settle values and low_stamina_multiplier >= 1.")
	return warnings
