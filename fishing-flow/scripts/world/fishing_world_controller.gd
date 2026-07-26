@tool
class_name FishingWorldController
extends Node

const ActionGateScript = preload("res://scripts/world/fishing_action_gate.gd")
const SnapshotFactory = preload("res://scripts/world/fishing_environment_snapshot_factory.gd")
const FishingFlowScript = preload("res://scripts/fishing/fishing_flow.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const WorldBeatClockScript = preload("res://scripts/rhythm/world_beat_clock.gd")
const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")
const CastSpellRecognizerScript = preload("res://scripts/fishing/cast_spell_recognizer.gd")

signal catch_ready(result: Dictionary)
signal returned_to_sailing(outcome: StringName)

const STATE_SAILING := &"sailing"
const STATE_SELECTION := &"selection"
const STATE_FISHING := &"fishing"
const STATE_RESULT := &"result"

@export_node_path("Node") var canoe_path: NodePath
@export_node_path("Node") var environment_blend_path: NodePath
@export_node_path("Node") var presenter_path: NodePath
@export_node_path("Node3D") var first_person_rig_path: NodePath
@export_node_path("Node") var content_provider_path: NodePath
@export var rod_paths: Array[NodePath] = []
@export var fishing_action: StringName = &"fishing_action"
@export_range(1, 16, 1) var result_hold_beats := 4
@export_range(1.0, 300.0, 1.0) var initial_world_bpm := 60.0
@export_range(0.01, 1.0, 0.01) var tempo_response_per_beat := 0.25
@warning_ignore("shadowed_global_identifier")
@export var seed := 42
@export var pause_on_focus_loss := false

var action_gate := ActionGateScript.new()
var flow: Variant
var attempt_snapshot: Dictionary = {}
var state: StringName = STATE_SAILING

var _canoe: Node
var _environment_blend: Node
var _presenter: Node
var _rig: Node3D
var _content: Node
var _rods: Dictionary = {}
var _selected_rod_id: StringName = &""
var _owned_rod_ids: Dictionary = {}
var _owned_filter_applied := false
var _attempt_origin_us := 0
var _attempt_beat_us := 0
var _result_deadline_us := -1
var _result_outcome: StringName = &""
var _focus_paused := false
var _focus_pause_started_us := -1
var _reported_wiring: Dictionary = {}
var _world_clock: RefCounted
var _cast_recognizer: RefCounted
var _cast_grid: RefCounted
var _cast_pose_active := false


func can_dock() -> bool:
	return state == STATE_SAILING and flow == null


func _ready() -> void:
	if not _runtime_enabled():
		return
	resolve_references()
	_start_world_if_needed(Time.get_ticks_usec())


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	advance_world_for_test(Time.get_ticks_usec())


func _runtime_enabled() -> bool:
	return not Engine.is_editor_hint()


func _unhandled_input(event: InputEvent) -> void:
	var pressed: Variant = _fishing_edge(event)
	if pressed == null:
		return
	var handled: Dictionary = handle_fishing_edge(Time.get_ticks_usec(), pressed)
	if handled.get("consumed", false):
		get_viewport().set_input_as_handled()


func resolve_references() -> bool:
	_canoe = _resolve_contract(canoe_path, "canoe_path", [&"current_speed", &"set_control_enabled"])
	_environment_blend = _resolve_contract(environment_blend_path, "environment_blend_path",
		[&"current_sample", &"sample_now", &"set_frozen"])
	_presenter = _resolve_contract(presenter_path, "presenter_path",
		[&"present", &"present_world_beats", &"present_cast", &"present_input_audio",
			&"advance_input_audio", &"reset_input_audio"])
	_rig = _resolve_contract(first_person_rig_path, "first_person_rig_path",
		[&"begin_fishing", &"show_result", &"show_sailing"]) as Node3D
	_content = _resolve_contract(content_provider_path, "content_provider_path",
		[&"settings", &"catalog", &"rod_ids", &"rod_for"])
	_rods.clear()
	for index in rod_paths.size():
		var rod: Node = get_node_or_null(rod_paths[index])
		if rod == null or not rod.has_signal(&"selection_requested") \
				or not rod.has_method(&"set_selectable") \
				or not rod.has_method(&"set_available") \
				or not rod.has_method(&"set_selected") \
				or not rod.get("rod_id") is StringName or (rod.get("rod_id") as StringName).is_empty():
			_report_once("rod_paths[%d]" % index,
				"FishingWorldController: rod_paths[%d] must point to a configured selectable rod." % index)
			continue
		var rod_id: StringName = rod.get("rod_id")
		_rods[rod_id] = rod
		var callback: Callable = Callable(self, "request_rod_selection")
		if not rod.is_connected(&"selection_requested", callback):
			rod.connect(&"selection_requested", callback)
		_clear_reported("rod_paths[%d]" % index)
	if (_selected_rod_id.is_empty() \
			or (_owned_filter_applied and not _owned_rod_ids.has(
				_selected_rod_id))) and _content != null:
		_selected_rod_id = &""
		var ids: Array = _content.call(&"rod_ids")
		for id in ids:
			if not _owned_filter_applied or _owned_rod_ids.has(id):
				_selected_rod_id = id
				break
	for id in _rods:
		_rods[id].call(&"set_available",
			not _owned_filter_applied or _owned_rod_ids.has(id))
		_rods[id].call(&"set_selected", id == _selected_rod_id)
	return _canoe != null and _environment_blend != null and _presenter != null \
		and _rig != null and _content != null and not _rods.is_empty()


func configure_owned_rods(rod_ids: Array) -> Dictionary:
	if not resolve_references():
		return {"ok": false, "error": &"invalid_wiring"}
	if rod_ids.is_empty():
		return {"ok": false, "error": &"no_owned_rods"}
	var planned := {}
	for value in rod_ids:
		if not value is StringName:
			return {"ok": false, "error": &"invalid_owned_rod"}
		var rod_id := value as StringName
		if not _rods.has(rod_id) or _content.call(&"rod_for", rod_id) == null:
			return {"ok": false, "error": &"unknown_owned_rod"}
		planned[rod_id] = true
	_owned_rod_ids = planned
	_owned_filter_applied = true
	if not _owned_rod_ids.has(_selected_rod_id):
		_selected_rod_id = &""
	resolve_references()
	return {"ok": true}


func request_rod_selection(rod_id: StringName) -> Dictionary:
	if not resolve_references():
		return {"ok": false, "error": &"invalid_wiring"}
	if state != STATE_SAILING:
		return {"ok": false, "error": &"not_sailing"}
	if not _rods.has(rod_id) or _content.call(&"rod_for", rod_id) == null:
		return {"ok": false, "error": &"unknown_rod"}
	if _owned_filter_applied and not _owned_rod_ids.has(rod_id):
		return {"ok": false, "error": &"rod_not_owned"}
	if float(_canoe.call(&"current_speed")) != 0.0:
		return {"ok": false, "error": &"canoe_moving"}
	_cancel_cast_session()
	_selected_rod_id = rod_id
	for id in _rods:
		_rods[id].call(&"set_selected", id == rod_id)
	return {"ok": true, "consumed": true, "kind": &"rod_equipped", "rod_id": rod_id}


func handle_fishing_edge(timestamp_us: int, pressed: bool) -> Dictionary:
	if state == STATE_SAILING:
		if _canoe == null or float(_canoe.call(&"current_speed")) != 0.0:
			return {"ok": true, "consumed": false, "kind": &"ignored"}
		var ensured := _ensure_cast_session()
		if not ensured.ok:
			return ensured
		_present_input_audio(pressed, timestamp_us)
		var queued: Dictionary = _cast_recognizer.queue_input(RhythmInputEvent.new(
			timestamp_us, &"press" if pressed else &"release"))
		if queued.get("accepted", false):
			_show_cast_pose()
		return {"ok": queued.get("ok", false), "consumed": queued.get("accepted", false),
			"kind": &"cast_input", "accepted": queued.get("accepted", false)}
	var routed: Dictionary = action_gate.handle_edge(pressed)
	if not routed.get("ok", false):
		return routed
	match routed.get("kind", &""):
		&"rhythm_press", &"rhythm_release":
			if flow == null:
				return {"ok": false, "error": &"missing_flow"}
			_present_input_audio(pressed, timestamp_us)
			var queued: Dictionary = flow.queue_input(RhythmInputEvent.new(timestamp_us,
				&"press" if pressed else &"release"))
			if not queued.get("ok", false):
				return queued
	return routed


func start_world_for_test(origin_us: int, bpm: float) -> Dictionary:
	var built := WorldBeatClockScript.create(origin_us, bpm, tempo_response_per_beat)
	if not built.ok:
		return built
	_world_clock = built.value
	_cancel_cast_session()
	return {"ok": true}


func advance_world_for_test(now_us: int) -> Dictionary:
	var started := _start_world_if_needed(now_us)
	if not started.ok:
		return started
	if state == STATE_SAILING and _canoe != null:
		if float(_canoe.call(&"current_speed")) == 0.0:
			_world_clock.hold_current_tempo()
		else:
			_cancel_cast_session()
			var sample := _live_environment_sample()
			if sample.ok:
				_world_clock.set_target_bpm(float(sample.value.bpm))
	var world_advanced: Dictionary = _world_clock.advance_to(now_us)
	if not world_advanced.ok:
		return world_advanced
	if _presenter != null:
		_presenter.call(&"advance_input_audio", now_us)
		_presenter.call(&"present_world_beats", world_advanced.beats.duplicate(true),
			state == STATE_SAILING)
	var cast_advanced: Dictionary = {}
	if state == STATE_SAILING and _canoe != null \
			and float(_canoe.call(&"current_speed")) == 0.0:
		var ensured := _ensure_cast_session()
		if not ensured.ok:
			return ensured
		cast_advanced = _cast_recognizer.advance_to(now_us)
		if not cast_advanced.ok:
			return cast_advanced
		var cast_snapshot: Dictionary = _cast_recognizer.snapshot(now_us)
		if cast_snapshot.visible or cast_snapshot.attempt_active:
			_show_cast_pose()
		if _presenter != null:
			_presenter.call(&"present_cast", cast_snapshot, cast_advanced)
		if cast_advanced.matched:
			var began := _begin_attempt_from_cast(cast_advanced)
			if not began.ok:
				return began
	if state == STATE_FISHING or state == STATE_RESULT:
		var flow_advanced := advance_for_test(now_us)
		return {"ok": flow_advanced.get("ok", false), "world_beats": world_advanced.beats,
			"cast": cast_advanced, "flow": flow_advanced}
	return {"ok": true, "world_beats": world_advanced.beats,
		"cast": cast_advanced, "flow": {}}


func cast_snapshot_for_test(now_us: int) -> Dictionary:
	return _cast_recognizer.snapshot(now_us) if _cast_recognizer != null else {}


func world_snapshot_for_test(now_us: int) -> Dictionary:
	return _world_clock.snapshot(now_us) if _world_clock != null else {}


func advance_for_test(now_us: int) -> Dictionary:
	if state == STATE_RESULT:
		if not _focus_paused and now_us >= _result_deadline_us:
			_return_to_sailing()
		return {"ok": true, "state": state, "events": [], "rhythm": {}, "catch_result": {}}
	if state != STATE_FISHING or flow == null:
		return {"ok": true, "state": state, "events": [], "rhythm": {}, "catch_result": {}}
	var advanced: Dictionary = flow.advance_to(now_us)
	if not advanced.get("ok", false):
		return advanced
	var timing: Dictionary = flow.timing_snapshot(now_us)
	var public_snapshot: Dictionary = flow.public_snapshot()
	_presenter.call(&"present", advanced.duplicate(true), timing.duplicate(true),
		public_snapshot.duplicate(true))
	if action_gate.owner() == &"count_in" and flow.get_state() != &"transition_to_cast":
		action_gate.enter_flow()
	var outcome: StringName = _outcome_from(advanced)
	if not outcome.is_empty():
		_enter_result(outcome, advanced.get("catch_result", {}), now_us)
	return advanced


func _begin_attempt_from_cast(cast_advanced: Dictionary) -> Dictionary:
	var timestamp_us: int = int(cast_advanced.match_time_us)
	var rod_id: StringName = _selected_rod_id
	var sample: Dictionary = _environment_blend.call(&"current_sample")
	if sample.is_empty():
		var sampled: Dictionary = _environment_blend.call(&"sample_now")
		if not sampled.get("ok", false):
			_cancel_selection()
			return sampled
		sample = sampled.value
	sample = sample.duplicate(true)
	sample["bpm"] = int(round(_world_clock.current_bpm()))
	var snapshot_built: Dictionary = SnapshotFactory.create(sample)
	if not snapshot_built.get("ok", false):
		_cancel_selection()
		return snapshot_built
	var rod: RefCounted = _content.call(&"rod_for", rod_id)
	if rod == null:
		_cancel_selection()
		return {"ok": false, "error": &"unknown_rod"}
	flow = FishingFlowScript.new(_content.call(&"settings"), _content.call(&"catalog"))
	var began: Dictionary = flow.begin_after_cast(timestamp_us,
		snapshot_built.domain_environment, rod, seed, cast_advanced.segment_result, _cast_grid)
	if not began.get("ok", false):
		flow = null
		_cancel_selection()
		return began
	attempt_snapshot = snapshot_built.duplicate(true)
	_attempt_origin_us = timestamp_us
	_attempt_beat_us = int(flow.timing_snapshot(timestamp_us).beat_us)
	_result_deadline_us = -1
	_result_outcome = &""
	_focus_paused = false
	_focus_pause_started_us = -1
	state = STATE_FISHING
	action_gate.enter_flow()
	_environment_blend.call(&"set_frozen", true)
	_canoe.call(&"set_control_enabled", false)
	for id in _rods:
		_rods[id].call(&"set_selectable", false)
		_rods[id].call(&"set_selected", id == rod_id)
	if _presenter.has_method(&"reset"):
		_presenter.call(&"reset")
	if not _cast_pose_active:
		var selected_rod: Node = _rods[rod_id]
		var visual: Node3D = selected_rod.get_node_or_null(
			selected_rod.get("visual_root_path")) as Node3D
		_rig.call(&"begin_fishing", visual)
	_cast_pose_active = true
	_cast_recognizer = null
	return {"ok": true}


func _enter_result(outcome: StringName, catch_value: Variant, now_us: int) -> void:
	_reset_input_audio()
	state = STATE_RESULT
	_result_outcome = outcome
	action_gate.enter_result()
	_result_deadline_us = _boundary_at_or_after(now_us) + result_hold_beats * _attempt_beat_us
	_rig.call(&"show_result", outcome)
	if outcome == &"caught" and catch_value is Dictionary and not catch_value.is_empty():
		catch_ready.emit(catch_value.duplicate(true))


func _return_to_sailing() -> void:
	_reset_input_audio()
	var completed_outcome: StringName = _result_outcome
	flow = null
	attempt_snapshot.clear()
	_result_outcome = &""
	_result_deadline_us = -1
	_attempt_beat_us = 0
	state = STATE_SAILING
	action_gate.enter_sailing()
	_focus_paused = false
	_focus_pause_started_us = -1
	_environment_blend.call(&"set_frozen", false)
	_canoe.call(&"set_control_enabled", true)
	for rod in _rods.values():
		rod.call(&"set_selectable",
			not _owned_filter_applied \
				or _owned_rod_ids.has(rod.get("rod_id")))
		rod.call(&"set_selected", rod.get("rod_id") == _selected_rod_id)
	_rig.call(&"show_sailing")
	_cast_pose_active = false
	if _presenter.has_method(&"reset"):
		_presenter.call(&"reset")
	returned_to_sailing.emit(completed_outcome)


func _cancel_selection() -> void:
	_cancel_cast_session()
	state = STATE_SAILING
	_selected_rod_id = &""
	action_gate.enter_sailing()
	for rod in _rods.values():
		rod.call(&"set_selected", false)


func _start_world_if_needed(now_us: int) -> Dictionary:
	if _world_clock != null:
		return {"ok": true}
	var bpm := initial_world_bpm
	var sample := _live_environment_sample()
	if sample.ok:
		bpm = float(sample.value.bpm)
	return start_world_for_test(now_us, bpm)


func _live_environment_sample() -> Dictionary:
	if _environment_blend == null:
		return {"ok": false, "error": &"missing_environment"}
	var sample: Dictionary = _environment_blend.call(&"current_sample")
	if not sample.is_empty():
		return {"ok": true, "value": sample}
	return _environment_blend.call(&"sample_now")


func _ensure_cast_session() -> Dictionary:
	if _cast_recognizer != null:
		return {"ok": true}
	if _world_clock == null or _content == null or _selected_rod_id.is_empty():
		return {"ok": false, "error": &"cast_not_ready"}
	var timing: Dictionary = _world_clock.snapshot(_world_clock.current_boundary_us())
	if not timing.ok:
		return {"ok": false, "error": &"world_clock_not_started"}
	var start_us: int = int(timing.boundary_us)
	var absolute_beat: int = int(timing.absolute_beat)
	_cast_grid = FishingBeatGridScript.create_aligned(start_us,
		int(round(_world_clock.current_bpm())), absolute_beat).value
	var rod: RefCounted = _content.call(&"rod_for", _selected_rod_id)
	_cast_recognizer = CastSpellRecognizerScript.new(rod, _content.call(&"settings"), _cast_grid)
	return _cast_recognizer.start(start_us)


func _cancel_cast_session() -> void:
	_reset_input_audio()
	if _cast_recognizer != null:
		_cast_recognizer.cancel()
	_cast_recognizer = null
	_cast_grid = null
	if _presenter != null:
		_presenter.call(&"present_cast", {}, {})
	if _cast_pose_active and _rig != null and state == STATE_SAILING:
		_rig.call(&"show_sailing")
		_cast_pose_active = false


func _show_cast_pose() -> void:
	if _cast_pose_active or _rig == null or not _rods.has(_selected_rod_id):
		return
	var selected_rod: Node = _rods[_selected_rod_id]
	var visual: Node3D = selected_rod.get_node_or_null(selected_rod.get("visual_root_path")) as Node3D
	_rig.call(&"begin_fishing", visual)
	_cast_pose_active = true


func _input_audio_card(timestamp_us: int) -> StringName:
	if state == STATE_SAILING and _cast_recognizer != null:
		var snapshot: Dictionary = _cast_recognizer.snapshot(timestamp_us)
		var cards: Array = snapshot.get("cards", []) if snapshot.get("cards", []) is Array else []
		var index := clampi(int(snapshot.get("progress_index", 0)), 0,
			maxi(cards.size() - 1, 0))
		if not cards.is_empty() and cards[index] is StringName:
			return cards[index]
	if state == STATE_FISHING and flow != null:
		var timing: Dictionary = flow.timing_snapshot(timestamp_us)
		var cards: Array = timing.get("cards", []) if timing.get("cards", []) is Array else []
		var index := int(timing.get("card_index", -1))
		if index >= 0 and index < cards.size() and cards[index] is StringName:
			return cards[index]
	return &"tap"


func _present_input_audio(pressed: bool, timestamp_us: int) -> void:
	_presenter.call(&"present_input_audio", {
		"edge": &"press" if pressed else &"release",
		"card_type": _input_audio_card(timestamp_us),
		"timestamp_us": timestamp_us,
		"beat_duration_us": _cast_grid.beat_duration_us()
			if state == STATE_SAILING and _cast_grid != null else _attempt_beat_us,
	})


func _reset_input_audio() -> void:
	if _presenter != null:
		_presenter.call(&"reset_input_audio")


func _outcome_from(advanced: Dictionary) -> StringName:
	var catch_result: Variant = advanced.get("catch_result", {})
	for value in advanced.get("events", []):
		if not value is Dictionary:
			continue
		match value.get("type", &""):
			&"fish_revealed":
				if catch_result is Dictionary and not catch_result.is_empty(): return &"caught"
			&"line_recalled": return &"recalled"
			&"fish_escaped": return &"escaped"
	return &""


func _boundary_at_or_after(timestamp_us: int) -> int:
	if _attempt_beat_us <= 0:
		return timestamp_us
	var elapsed: int = timestamp_us - _attempt_origin_us
	@warning_ignore("integer_division")
	var beats: int = elapsed / _attempt_beat_us
	if elapsed > 0 and elapsed % _attempt_beat_us != 0:
		beats += 1
	return _attempt_origin_us + beats * _attempt_beat_us


func _fishing_edge(event: InputEvent) -> Variant:
	if event is InputEventKey and (event as InputEventKey).echo:
		return null
	if event is InputEventAction and event.action == fishing_action:
		return event.pressed
	if not InputMap.has_action(fishing_action) or not event.is_action(fishing_action):
		return null
	return event.is_action_pressed(fishing_action, false)


func _notification(what: int) -> void:
	if not pause_on_focus_loss or Engine.is_editor_hint() \
			or state not in [STATE_FISHING, STATE_RESULT]:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		handle_focus_change_for_test(Time.get_ticks_usec(), false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		handle_focus_change_for_test(Time.get_ticks_usec(), true)


func handle_focus_change_for_test(now_us: int, focused: bool) -> void:
	if state not in [STATE_FISHING, STATE_RESULT]:
		return
	if not focused and not _focus_paused:
		if state == STATE_FISHING:
			if flow == null:
				return
			var paused: Dictionary = flow.pause(now_us, true)
			if not paused.get("ok", false):
				return
		_reset_input_audio()
		_focus_paused = true
		_focus_pause_started_us = now_us
	elif focused and _focus_paused:
		if state == STATE_FISHING:
			if flow == null:
				return
			var resumed: Dictionary = flow.resume(now_us, true)
			if not resumed.get("ok", false):
				return
		elif _result_deadline_us >= 0 and _focus_pause_started_us >= 0:
			_result_deadline_us += maxi(now_us - _focus_pause_started_us, 0)
		_focus_paused = false
		_focus_pause_started_us = -1


func _resolve_contract(path: NodePath, property_name: String, methods: Array[StringName]) -> Node:
	var node: Node = get_node_or_null(path)
	if node == null:
		_report_once(property_name, "FishingWorldController: assign %s to an existing node." % property_name)
		return null
	for method in methods:
		if not node.has_method(method):
			_report_once(property_name,
				"FishingWorldController: %s must implement %s()." % [property_name, method])
			return null
	_clear_reported(property_name)
	return node


func _report_once(key: String, message: String) -> void:
	if _reported_wiring.has(key):
		return
	_reported_wiring[key] = true
	if not Engine.is_editor_hint():
		push_error(message)


func _clear_reported(key: String) -> void:
	_reported_wiring.erase(key)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	_append_contract_warning(warnings, canoe_path, "canoe_path", [&"current_speed", &"set_control_enabled"])
	_append_contract_warning(warnings, environment_blend_path, "environment_blend_path",
		[&"current_sample", &"sample_now", &"set_frozen"])
	_append_contract_warning(warnings, presenter_path, "presenter_path",
		[&"present", &"present_world_beats", &"present_cast", &"present_input_audio",
			&"advance_input_audio", &"reset_input_audio"])
	_append_contract_warning(warnings, first_person_rig_path, "first_person_rig_path",
		[&"begin_fishing", &"show_result", &"show_sailing"])
	_append_contract_warning(warnings, content_provider_path, "content_provider_path",
		[&"settings", &"catalog", &"rod_ids", &"rod_for"])
	if rod_paths.is_empty():
		warnings.append("Assign rod_paths with at least one selectable rod.")
	else:
		for index in rod_paths.size():
			var rod: Node = get_node_or_null(rod_paths[index])
			if rod == null or not rod.has_signal(&"selection_requested") \
					or not rod.has_method(&"set_selectable") \
					or not rod.has_method(&"set_available") \
					or not rod.has_method(&"set_selected"):
				warnings.append("rod_paths[%d] must point to a selectable rod." % index)
	if result_hold_beats < 1:
		warnings.append("Use at least one result hold beat.")
	return warnings


func _append_contract_warning(warnings: PackedStringArray, path: NodePath,
		property_name: String, methods: Array[StringName]) -> void:
	var node: Node = get_node_or_null(path)
	if node == null:
		warnings.append("Assign %s to an existing node." % property_name)
		return
	for method in methods:
		if not node.has_method(method):
			warnings.append("%s must implement %s()." % [property_name, method])
