extends RefCounted

const RhythmCore = preload("res://scripts/rhythm/rhythm_core.gd")
const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")

const STATE_NOT_STARTED := &"not_started"
const STATE_RUNNING := &"running"
const STATE_PAUSED := &"paused"
const STATE_STOPPED := &"stopped"

var _rod: RefCounted
var _bpm: int
var _settings: RefCounted
var _beat_us: int
var _state := STATE_NOT_STARTED
var _last_external_us := 0
var _grid_mapping_external_us := 0
var _grid_mapping_logical_us := 0
var _next_boundary_logical_us := 0
var _grid_count_in_end_external_us := 0
var _grid_in_count_in := false
var _paused_grid_logical_us := 0
var _candidates: Array[Dictionary] = []
var _queued_inputs: Array[RefCounted] = []
var _last_queued_input_us := 0
var _has_queued_input := false
var _matched := false


func _init(rod: RefCounted, bpm: int, settings: RefCounted) -> void:
	_rod = rod
	_bpm = bpm
	_settings = settings
	_beat_us = int(round(60_000_000.0 / float(bpm))) if bpm > 0 else 0


func start(now_us: int) -> Dictionary:
	if _state != STATE_NOT_STARTED:
		return {"ok": false, "error": &"already_started"}
	var built: Dictionary = _build_segment()
	if not built.ok:
		return built
	_state = STATE_RUNNING
	_last_external_us = now_us
	_grid_mapping_external_us = now_us
	_grid_mapping_logical_us = 0
	_next_boundary_logical_us = _beat_us
	_add_candidate(now_us)
	return {"ok": true}


func queue_input(event: RefCounted) -> Dictionary:
	if _state != STATE_RUNNING or _matched or _grid_in_count_in:
		return {"ok": true, "accepted": false}
	if event.timestamp_us < _last_external_us:
		return {"ok": false, "error": &"input_before_advance"}
	var checked: Dictionary = event.validate()
	if not checked.ok:
		return checked
	if _has_queued_input and event.timestamp_us < _last_queued_input_us:
		return {"ok": false, "error": &"input_out_of_order"}
	_queued_inputs.append(event)
	_last_queued_input_us = event.timestamp_us
	_has_queued_input = true
	return {"ok": true, "accepted": true}


func advance_to(now_us: int) -> Dictionary:
	if _state == STATE_NOT_STARTED:
		return {"ok": false, "error": &"not_started"}
	if now_us < _last_external_us:
		return {"ok": false, "error": &"time_reversed"}
	_last_external_us = now_us
	if _state == STATE_STOPPED or _state == STATE_PAUSED or _matched:
		return _empty_result()
	var queued: Dictionary = _consume_queued_inputs_through(now_us)
	if not queued.ok or queued.matched:
		return queued
	var boundaries: Dictionary = _advance_and_open_boundaries(now_us, false)
	if not boundaries.ok or boundaries.matched:
		return boundaries
	return _advance_live_candidates(now_us)


func pause(now_us: int, reset_pressed: bool = false) -> Dictionary:
	if _state != STATE_RUNNING:
		return {"ok": false, "error": &"not_running"}
	var advanced: Dictionary = advance_to(now_us)
	if not advanced.ok:
		return advanced
	if advanced.matched:
		return advanced
	_paused_grid_logical_us = _logical_at(now_us)
	for candidate in _candidates:
		var paused: Dictionary = candidate.core.pause(now_us, reset_pressed)
		if not paused.ok:
			return paused
	_state = STATE_PAUSED
	_grid_in_count_in = false
	return {"ok": true}


func resume(now_us: int, reset_pressed: bool = false) -> Dictionary:
	if _state != STATE_PAUSED:
		return {"ok": false, "error": &"not_paused"}
	if now_us < _last_external_us:
		return {"ok": false, "error": &"time_reversed"}
	for candidate in _candidates:
		var resumed: Dictionary = candidate.core.resume(now_us, reset_pressed)
		if not resumed.ok:
			return resumed
	_last_external_us = now_us
	_grid_mapping_logical_us = _paused_grid_logical_us
	_grid_mapping_external_us = now_us
	_grid_in_count_in = _settings.resume_count_in_beats > 0
	if _grid_in_count_in:
		_grid_count_in_end_external_us = now_us + _beat_us * _settings.resume_count_in_beats
		_grid_mapping_external_us = _grid_count_in_end_external_us
	_state = STATE_RUNNING
	return {"ok": true}


func stop() -> void:
	_candidates.clear()
	_queued_inputs.clear()
	_has_queued_input = false
	_matched = false
	_state = STATE_STOPPED


func _build_segment() -> Dictionary:
	return RhythmSegment.create(
		_bpm, _rod.reel_pattern, _settings.perfect_window_us, _settings.good_window_us,
		_settings.short_click_max_us, _settings.resume_count_in_beats, _settings.latency_offset_us
	)


func _add_candidate(start_us: int) -> void:
	var built: Dictionary = _build_segment()
	if not built.ok:
		return
	var core := RhythmCore.new(built.value)
	core.start(start_us)
	_candidates.append({
		"core": core,
		"match_time_us": start_us + _rod.reel_pattern.size() * _beat_us,
	})


func _logical_at(external_us: int) -> int:
	return _grid_mapping_logical_us + external_us - _grid_mapping_external_us


func _candidate_matches(core: RefCounted) -> bool:
	if core.get_state() != &"completed":
		return false
	for card in core.get_segment_result().cards:
		if card.grade == &"miss":
			return false
	return true


func _advance_live_candidates(now_us: int) -> Dictionary:
	var live: Array[Dictionary] = []
	for candidate in _candidates:
		var advanced: Dictionary = candidate.core.advance_to(now_us)
		if not advanced.ok:
			return advanced
		if candidate.core.get_state() == &"completed":
			if _candidate_matches(candidate.core):
				_matched = true
				_candidates.clear()
				return {"ok": true, "matched": true, "match_time_us": candidate.match_time_us}
		else:
			live.append(candidate)
	_candidates = live
	while _candidates.size() > _rod.reel_pattern.size():
		_candidates.pop_front()
	return _empty_result()


func _consume_queued_inputs_through(now_us: int) -> Dictionary:
	while not _queued_inputs.is_empty() and _queued_inputs[0].timestamp_us <= now_us:
		var event: RefCounted = _queued_inputs[0]
		var before: Dictionary = _advance_and_open_boundaries(event.timestamp_us, false)
		if before.matched:
			return before
		var at_event: Dictionary = _advance_live_candidates(event.timestamp_us)
		if at_event.matched:
			return at_event
		var exact: Dictionary = _advance_and_open_boundaries(event.timestamp_us, true)
		if exact.matched:
			return exact
		for candidate in _candidates:
			var routed: Dictionary = candidate.core.queue_input(event)
			if not routed.ok:
				return routed
		_queued_inputs.pop_front()
		var after: Dictionary = _advance_live_candidates(event.timestamp_us)
		if after.matched:
			return after
	return _empty_result()


func _advance_and_open_boundaries(now_us: int, inclusive: bool) -> Dictionary:
	if _grid_in_count_in:
		if now_us < _grid_count_in_end_external_us:
			return _empty_result()
		_grid_in_count_in = false
	while true:
		var boundary_us := _grid_mapping_external_us + _next_boundary_logical_us - _grid_mapping_logical_us
		if boundary_us > now_us or (boundary_us == now_us and not inclusive):
			break
		var advanced: Dictionary = _advance_live_candidates(boundary_us)
		if advanced.matched:
			return advanced
		_add_candidate(boundary_us)
		_next_boundary_logical_us += _beat_us
	return _empty_result()


func _candidate_count_for_test() -> int:
	return _candidates.size()


func _empty_result() -> Dictionary:
	return {"ok": true, "matched": false, "match_time_us": -1}
