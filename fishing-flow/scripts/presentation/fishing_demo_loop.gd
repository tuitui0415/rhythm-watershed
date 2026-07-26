class_name FishingDemoLoop
extends Node

const FishingDemoFixtureScript = preload("res://scripts/presentation/fishing_demo_fixture.gd")
const FishingFlowScript = preload("res://scripts/fishing/fishing_flow.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const MINIMUM_RESULT_HOLD_BEATS := 4

signal attempt_finished(outcome: StringName)

@export_node_path("FishingDemoPresenter") var presenter_path: NodePath
@export var auto_start := true
@warning_ignore("shadowed_global_identifier")
@export var seed := 42
@export_range(1, 16, 1) var result_hold_beats := 4
@export_range(0, 64, 1) var auto_restart_beats := 0
@export var pause_on_focus_loss := false

var flow: RefCounted
var current_outcome: StringName = &""
var result_visible_until_us := 0
var restart_at_us := 0
var _presenter: Node
var _application_focus_paused := false
var _application_focus_out := false
var _focus_out_at_us := -1
var _presenter_issue_reported := false
var _test_time_enabled := false
var _test_time_us := 0


func _ready() -> void:
	resolve_references()
	if auto_start and _presenter != null:
		restart_attempt(_now_us())


func _process(_delta: float) -> void:
	if _application_focus_out or flow == null:
		return
	var now_us := _now_us()
	if not current_outcome.is_empty():
		if should_restart_at(now_us):
			restart_attempt(restart_at_us)
		return
	var advanced: Dictionary = flow.advance_to(now_us)
	apply_advance_for_test(advanced, now_us, flow.timing_snapshot(now_us), flow.public_snapshot())


func _notification(what: int) -> void:
	if not pause_on_focus_loss:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _application_focus_out:
			return
		_application_focus_out = true
		_focus_out_at_us = _now_us()
		if flow == null or not current_outcome.is_empty():
			return
		var now_us := _focus_out_at_us
		var paused: Dictionary = flow.pause(now_us, true)
		if paused.get("ok", false):
			apply_advance_for_test(paused, now_us, _flow_timing_snapshot(now_us), _flow_public_snapshot())
			if current_outcome.is_empty() and (not flow.has_method(&"get_state") \
					or flow.call(&"get_state") != &"boat_ready"):
				_application_focus_paused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if not _application_focus_out:
			return
		var now_us := _now_us()
		if not current_outcome.is_empty():
			var focus_duration_us := maxi(now_us - _focus_out_at_us, 0) if _focus_out_at_us >= 0 else 0
			if result_visible_until_us > 0:
				result_visible_until_us += focus_duration_us
			if restart_at_us > 0:
				restart_at_us += focus_duration_us
			_application_focus_out = false
			_focus_out_at_us = -1
			_application_focus_paused = false
			return
		_application_focus_out = false
		_focus_out_at_us = -1
		if flow == null or not _application_focus_paused:
			return
		var resumed: Dictionary = flow.resume(now_us, true)
		if resumed.get("ok", false):
			_application_focus_paused = false


func _unhandled_input(event: InputEvent) -> void:
	if flow == null or not current_outcome.is_empty() or not _is_fishing_action(event):
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	var edge := RhythmInputEvent.EDGE_PRESS if event.is_pressed() else RhythmInputEvent.EDGE_RELEASE
	flow.queue_input(RhythmInputEvent.new(_now_us(), edge, false))


func _is_fishing_action(event: InputEvent) -> bool:
	if event is InputEventAction:
		return (event as InputEventAction).action == &"fishing_action"
	return InputMap.has_action(&"fishing_action") and event.is_action(&"fishing_action")


func resolve_references() -> bool:
	var error_message := _presenter_wiring_error()
	if not error_message.is_empty():
		_presenter = null
		if not _presenter_issue_reported:
			_presenter_issue_reported = true
			_emit_wiring_error(error_message)
		return false
	_presenter_issue_reported = false
	_presenter = get_node_or_null(presenter_path)
	return true


func restart_attempt(now_us: int) -> Dictionary:
	var fixture := FishingDemoFixtureScript.build()
	var next_flow: RefCounted = FishingFlowScript.new(fixture.settings, fixture.catalog)
	var begun: Dictionary = next_flow.begin(now_us, fixture.environment, fixture.rod, seed)
	if not begun.get("ok", false):
		return begun
	flow = next_flow
	current_outcome = &""
	result_visible_until_us = 0
	restart_at_us = 0
	_application_focus_paused = false
	_application_focus_out = false
	_focus_out_at_us = -1
	if _presenter == null:
		resolve_references()
	if _presenter != null:
		_presenter.call(&"reset")
	return begun


func restart_fixture(start_us: int) -> Dictionary:
	return restart_attempt(start_us)


func restart_for_test(start_us: int) -> Dictionary:
	set_time_for_test(start_us)
	return restart_attempt(start_us)


func set_time_for_test(timestamp_us: int) -> void:
	_test_time_enabled = true
	_test_time_us = timestamp_us


func apply_advance_for_test(advanced_value: Dictionary, now_us: int, timing_value: Dictionary = {}, public_value: Dictionary = {}) -> void:
	var advanced := advanced_value.duplicate(true)
	var timing := timing_value.duplicate(true)
	var public_snapshot := public_value.duplicate(true)
	if _presenter != null:
		_presenter.call(&"present", advanced.duplicate(true), timing.duplicate(true), public_snapshot.duplicate(true))
	if current_outcome.is_empty():
		var outcome := _outcome_from_advance(advanced)
		if not outcome.is_empty():
			current_outcome = outcome
			var beat_us := _beat_us(now_us, timing)
			var boundary_us := _shared_boundary_us(now_us, timing, beat_us)
			var hold_beats := maxi(result_hold_beats, MINIMUM_RESULT_HOLD_BEATS)
			result_visible_until_us = boundary_us + beat_us * hold_beats
			if auto_restart_beats > 0:
				var restart_beats := maxi(auto_restart_beats, hold_beats)
				restart_at_us = maxi(result_visible_until_us, boundary_us + beat_us * restart_beats)
			else:
				restart_at_us = 0
			attempt_finished.emit(outcome)


func should_restart_at(now_us: int) -> bool:
	return auto_restart_beats > 0 and not current_outcome.is_empty() and restart_at_us > 0 \
		and now_us >= restart_at_us and restart_at_us >= result_visible_until_us


func _outcome_from_advance(advanced: Dictionary) -> StringName:
	var catch_value: Variant = advanced.get("catch_result", {})
	var catch_result: Dictionary = catch_value if catch_value is Dictionary else {}
	var events: Variant = advanced.get("events", [])
	if not events is Array:
		return &""
	for value in events:
		if not value is Dictionary:
			continue
		match (value as Dictionary).get("type", &""):
			&"fish_revealed":
				if not catch_result.is_empty():
					return &"caught"
			&"line_recalled": return &"recalled"
			&"fish_escaped": return &"escaped"
	return &""


func _shared_boundary_us(now_us: int, timing: Dictionary, beat_us: int) -> int:
	if timing.get("is_boundary", false) == true:
		return now_us
	var progress: Variant = timing.get("beat_progress", 0.0)
	if not (progress is float or progress is int):
		return now_us
	var elapsed_us := int(round(clampf(float(progress), 0.0, 1.0) * beat_us))
	return now_us - elapsed_us


func _beat_us(now_us: int, timing: Dictionary) -> int:
	var value: Variant = timing.get("beat_us", 0)
	if value is int and value > 0:
		return value
	var snapshot := _flow_timing_snapshot(now_us)
	var flow_value: Variant = snapshot.get("beat_us", 0)
	if flow_value is int and flow_value > 0:
		return flow_value
	return 60_000_000 / FishingDemoFixtureScript.build().environment.bpm


func _flow_timing_snapshot(now_us: int) -> Dictionary:
	if flow == null or not flow.has_method(&"timing_snapshot"):
		return {}
	var value: Variant = flow.call(&"timing_snapshot", now_us)
	return value if value is Dictionary else {}


func _flow_public_snapshot() -> Dictionary:
	if flow == null or not flow.has_method(&"public_snapshot"):
		return {}
	var value: Variant = flow.call(&"public_snapshot")
	return value if value is Dictionary else {}


func _now_us() -> int:
	return _test_time_us if _test_time_enabled else Time.get_ticks_usec()


func _presenter_wiring_error() -> String:
	if presenter_path.is_empty():
		return "FishingDemoLoop: required presenter_path is empty; expected a node implementing present() and reset()."
	var node := get_node_or_null(presenter_path)
	if node == null:
		return "FishingDemoLoop: missing critical dependency at presenter_path; expected a node implementing present() and reset()."
	if not node.has_method(&"present") or not node.has_method(&"reset"):
		return "FishingDemoLoop: presenter_path has wrong type; expected a node implementing present() and reset()."
	return ""


func _emit_wiring_error(message: String) -> void:
	push_error(message)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var error_message := _presenter_wiring_error()
	if not error_message.is_empty():
		warnings.append(error_message)
	return warnings
