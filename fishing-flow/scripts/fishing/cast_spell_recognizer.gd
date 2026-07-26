class_name CastSpellRecognizer
extends RefCounted

const RhythmCore = preload("res://scripts/rhythm/rhythm_core.gd")
const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")

const STATE_NOT_STARTED := &"not_started"
const STATE_RUNNING := &"running"
const STATE_MATCHED := &"matched"
const STATE_CANCELLED := &"cancelled"

var _rod: RefCounted
var _settings: RefCounted
var _grid: RefCounted
var _state: StringName = STATE_NOT_STARTED
var _stopped_boundary_us := 0
var _stopped_absolute_beat := 0
var _core: RefCounted
var _attempt_start_us := -1
var _progress_index := 0
var _retry_boundary_us := -1
var _last_advance_us := 0
var _last_queued_input_us := 0
var _has_queued_input := false


func _init(rod: RefCounted, settings: RefCounted, grid: RefCounted) -> void:
	_rod = rod
	_settings = settings
	_grid = grid


func start(stopped_boundary_us: int) -> Dictionary:
	if _state != STATE_NOT_STARTED:
		return {"ok": false, "error": &"already_started"}
	if _rod == null or not _rod.has_method(&"validate") or not _rod.validate().get("ok", false):
		return {"ok": false, "error": &"invalid_rod"}
	if _settings == null or not _settings.has_method(&"validate") \
			or not _settings.validate().get("ok", false):
		return {"ok": false, "error": &"invalid_settings"}
	if _grid == null or not _grid.has_method(&"is_boundary") \
			or not _grid.is_boundary(stopped_boundary_us):
		return {"ok": false, "error": &"invalid_grid_boundary"}
	_state = STATE_RUNNING
	_stopped_boundary_us = stopped_boundary_us
	_stopped_absolute_beat = _grid.beat_index_at(stopped_boundary_us)
	_last_advance_us = stopped_boundary_us
	return {"ok": true}


func queue_input(event: RefCounted) -> Dictionary:
	if _state != STATE_RUNNING:
		return {"ok": true, "accepted": false}
	if event == null:
		return {"ok": false, "error": &"invalid_input"}
	var checked: Dictionary = event.validate()
	if not checked.ok:
		return checked
	if event.timestamp_us < _last_advance_us:
		return {"ok": false, "error": &"input_before_advance"}
	if _has_queued_input and event.timestamp_us < _last_queued_input_us:
		return {"ok": false, "error": &"input_out_of_order"}
	if _core == null:
		if event.edge != &"press":
			return {"ok": true, "accepted": false}
		var attempt_boundary: int = _nearest_eligible_boundary(event.timestamp_us)
		if attempt_boundary < 0:
			return {"ok": true, "accepted": false}
		var built := _build_core(attempt_boundary)
		if not built.ok:
			return built
		_core = built.value
		_attempt_start_us = attempt_boundary
		_progress_index = 0
		_retry_boundary_us = -1
	var queued: Dictionary = _core.queue_input(event)
	if queued.get("ok", false) and queued.get("accepted", false):
		_last_queued_input_us = event.timestamp_us
		_has_queued_input = true
	return queued


func _nearest_eligible_boundary(raw_timestamp_us: int) -> int:
	var judged_us: int = raw_timestamp_us - _settings.latency_offset_us
	var minimum_boundary: int = _stopped_boundary_us
	if _retry_boundary_us >= 0:
		minimum_boundary = maxi(minimum_boundary, _retry_boundary_us)
	var candidates: Array[int] = [
		_grid.boundary_at_or_before(judged_us),
		_grid.boundary_at_or_after(judged_us),
	]
	var selected: int = -1
	var selected_distance: int = _settings.good_window_us + 1
	for boundary in candidates:
		if boundary < minimum_boundary:
			continue
		var distance: int = absi(judged_us - boundary)
		if distance <= _settings.good_window_us and distance < selected_distance:
			selected = boundary
			selected_distance = distance
	return selected


func advance_to(now_us: int) -> Dictionary:
	if _state == STATE_NOT_STARTED:
		return {"ok": false, "error": &"not_started"}
	if now_us < _last_advance_us:
		return {"ok": false, "error": &"time_reversed"}
	_last_advance_us = now_us
	if _state != STATE_RUNNING or _core == null:
		return _empty_result()
	var advanced: Dictionary = _core.advance_to(now_us)
	if not advanced.ok:
		return advanced
	var emitted_results: Array = []
	var reset := false
	for value in advanced.get("card_results", []):
		if not value is Dictionary:
			continue
		var card: Dictionary = value.duplicate(true)
		emitted_results.append(card)
		if card.get("grade", &"") == &"miss":
			_progress_index = 0
			_retry_boundary_us = _attempt_start_us \
				+ (int(card.get("card_index", 0)) + 1) * _grid.beat_duration_us()
			_core = null
			_attempt_start_us = -1
			_has_queued_input = false
			reset = true
			break
		_progress_index = maxi(_progress_index, int(card.get("card_index", -1)) + 1)
	if reset:
		return _result(emitted_results, true, false, -1, {})
	var match_time_us: int = _attempt_start_us \
		+ int(_rod.cast_pattern.size()) * int(_grid.beat_duration_us())
	if _core.get_state() == &"completed" and now_us >= match_time_us:
		var segment_result: Dictionary = _core.get_segment_result().duplicate(true)
		_state = STATE_MATCHED
		_progress_index = _rod.cast_pattern.size()
		return _result(emitted_results, false, true, match_time_us, segment_result)
	return _result(emitted_results, false, false, -1, {})


func cancel() -> void:
	_core = null
	_progress_index = 0
	_retry_boundary_us = -1
	_has_queued_input = false
	_state = STATE_CANCELLED


func snapshot(now_us: int) -> Dictionary:
	var absolute_beat: int = int(_grid.beat_index_at(now_us)) if _grid != null else -1
	return {
		"state": _state,
		"visible": _state == STATE_RUNNING \
			and absolute_beat >= _stopped_absolute_beat + 2,
		"cards": _rod.cast_pattern.duplicate(true) if _rod != null else [],
		"progress_index": _progress_index,
		"attempt_active": _core != null,
		"attempt_start_us": _attempt_start_us,
		"retry_boundary_us": _retry_boundary_us,
		"absolute_beat": absolute_beat,
	}


func _build_core(start_us: int) -> Dictionary:
	var segment := RhythmSegment.create(
		int(round(60_000_000.0 / float(_grid.beat_duration_us()))),
		_rod.cast_pattern, _settings.perfect_window_us, _settings.good_window_us,
		_settings.short_click_max_us, 0, _settings.latency_offset_us)
	if not segment.ok:
		return segment
	var core := RhythmCore.new(segment.value)
	var started: Dictionary = core.start(start_us)
	if not started.ok:
		return started
	return {"ok": true, "value": core}


func _empty_result() -> Dictionary:
	return _result([], false, false, -1, {})


func _result(card_results: Array, reset: bool, matched: bool,
		match_time_us: int, segment_result: Dictionary) -> Dictionary:
	return {
		"ok": true,
		"card_results": card_results.duplicate(true),
		"progress_index": _progress_index,
		"reset": reset,
		"matched": matched,
		"match_time_us": match_time_us,
		"absolute_beat": _grid.beat_index_at(match_time_us) if matched else -1,
		"segment_result": segment_result.duplicate(true),
	}
