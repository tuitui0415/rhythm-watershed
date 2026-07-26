extends RefCounted

const RhythmTimeline = preload("res://scripts/rhythm/rhythm_timeline.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmJudge = preload("res://scripts/rhythm/rhythm_judge.gd")

const STATE_NOT_STARTED := &"not_started"
const STATE_RUNNING := &"running"
const STATE_PAUSED := &"paused"
const STATE_COMPLETED := &"completed"

var _segment: RefCounted
var _judge: RefCounted
var _state := STATE_NOT_STARTED
var _last_external_us := 0
var _logical_us := 0
var _mapping_external_us := 0
var _mapping_logical_us := 0
var _count_in_start_external_us := 0
var _count_in_end_external_us := 0
var _count_in_beat_us := 0
var _next_count_in_tick_index := 0
var _in_count_in := false


func _init(segment: RefCounted) -> void:
	_segment = segment


func start(now_us: int) -> Dictionary:
	if _state != STATE_NOT_STARTED:
		return {"ok": false, "error": &"already_started"}
	var checked: Dictionary = _segment.validate()
	if not checked.ok:
		return checked
	_judge = RhythmJudge.new(_segment, RhythmTimeline.build(_segment, 0))
	_last_external_us = now_us
	_mapping_external_us = now_us
	_mapping_logical_us = 0
	_logical_us = 0
	_state = STATE_RUNNING
	return {"ok": true}


func queue_input(event: RefCounted) -> Dictionary:
	if _state != STATE_RUNNING or _in_count_in:
		return {"ok": true, "accepted": false}
	var initial_open_us: int = _mapping_external_us + _segment.latency_offset_us \
		- _segment.good_window_us
	var accepts_initial_prebeat: bool = not _judge._has_advanced \
		and event.timestamp_us >= initial_open_us
	if event.timestamp_us < _last_external_us and not accepts_initial_prebeat:
		return {"ok": false, "error": &"input_before_advance"}
	var logical_event_us: int = _mapping_logical_us + event.timestamp_us - _mapping_external_us
	var mapped := RhythmInputEvent.new(logical_event_us, event.edge, event.is_auto_repeat)
	var queued: Dictionary = _judge.queue_input(mapped)
	if not queued.ok:
		return queued
	return {"ok": true, "accepted": true}


func get_state() -> StringName:
	return _state


func get_segment_result() -> Dictionary:
	if _judge == null:
		return {}
	return _judge.result_snapshot()


func advance_to(now_us: int) -> Dictionary:
	if _state == STATE_NOT_STARTED:
		return {"ok": false, "error": &"not_started"}
	var initial_open_us: int = _mapping_external_us + _segment.latency_offset_us \
		- _segment.good_window_us
	var advances_initial_prebeat: bool = _state == STATE_RUNNING and not _judge._has_advanced \
		and not _judge._queued.is_empty() and now_us >= initial_open_us
	if now_us < _last_external_us and not advances_initial_prebeat:
		return {"ok": false, "error": &"time_reversed"}
	if _state == STATE_COMPLETED:
		_last_external_us = now_us
		return _empty_advance([])
	if _state == STATE_PAUSED:
		_last_external_us = now_us
		return _empty_advance([])
	var count_in_ticks: Array[Dictionary] = []
	if _in_count_in:
		count_in_ticks = _collect_count_in_ticks(now_us)
		if now_us < _count_in_end_external_us:
			_last_external_us = now_us
			return _empty_advance(count_in_ticks)
		_in_count_in = false
		_mapping_external_us = _count_in_end_external_us
		_mapping_logical_us = _logical_us
	var target_logical_us: int = _mapping_logical_us + now_us - _mapping_external_us
	var advanced: Dictionary = _judge.advance_to(target_logical_us)
	if not advanced.ok:
		return advanced
	_logical_us = target_logical_us
	_last_external_us = now_us
	if _judge.is_complete():
		_state = STATE_COMPLETED
	advanced["count_in_ticks"] = count_in_ticks
	return advanced


func _collect_count_in_ticks(now_us: int) -> Array[Dictionary]:
	var ticks: Array[Dictionary] = []
	while _next_count_in_tick_index < _segment.resume_count_in_beats:
		var at_us: int = _count_in_start_external_us + _next_count_in_tick_index * _count_in_beat_us
		if at_us > now_us:
			break
		ticks.append({
			"index": _next_count_in_tick_index,
			"at_external_us": at_us,
			"remaining": _segment.resume_count_in_beats - _next_count_in_tick_index,
		})
		_next_count_in_tick_index += 1
	return ticks


func _empty_advance(count_in_ticks: Array[Dictionary]) -> Dictionary:
	return {
		"ok": true,
		"hit_feedbacks": [],
		"card_results": [],
		"count_in_ticks": count_in_ticks.duplicate(true),
		"segment_result": get_segment_result(),
	}


func pause(now_us: int, reset_pressed: bool = false) -> Dictionary:
	if _state != STATE_RUNNING:
		return {"ok": false, "error": &"not_running"}
	var advanced := advance_to(now_us)
	if not advanced.ok:
		return advanced
	if _state == STATE_COMPLETED:
		return advanced
	if reset_pressed:
		_judge.reset_pressed()
	_state = STATE_PAUSED
	_in_count_in = false
	return advanced


func resume(now_us: int, reset_pressed: bool = false) -> Dictionary:
	if _state != STATE_PAUSED:
		return {"ok": false, "error": &"not_paused"}
	if now_us < _last_external_us:
		return {"ok": false, "error": &"time_reversed"}
	if reset_pressed:
		_judge.reset_pressed()
	_count_in_beat_us = int(round(60_000_000.0 / float(_segment.bpm)))
	_count_in_start_external_us = now_us
	_count_in_end_external_us = now_us + _count_in_beat_us * _segment.resume_count_in_beats
	_next_count_in_tick_index = 0
	_mapping_logical_us = _logical_us
	_mapping_external_us = _count_in_end_external_us
	_last_external_us = now_us
	_in_count_in = _segment.resume_count_in_beats > 0
	_state = STATE_RUNNING
	return {"ok": true}
