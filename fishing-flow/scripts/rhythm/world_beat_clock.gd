class_name WorldBeatClock
extends RefCounted

const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")

var _origin_us := 0
var _smoothed_bpm := 0.0
var _current_bpm := 0.0
var _target_bpm := 0.0
var _response := 0.0
var _next_boundary_us := 0
var _next_absolute_beat := 0
var _last_boundary_us := 0
var _last_absolute_beat := -1
var _last_beat_us := 0
var _last_advance_us := 0
var _has_advanced := false


static func create(origin_us: int, initial_bpm: float, response: float) -> Dictionary:
	if initial_bpm <= 0.0 or initial_bpm > 120_000_000.0:
		return {"ok": false, "error": &"invalid_bpm"}
	if response <= 0.0 or response > 1.0:
		return {"ok": false, "error": &"invalid_response"}
	var value := new()
	value._origin_us = origin_us
	value._smoothed_bpm = initial_bpm
	value._current_bpm = float(roundi(initial_bpm))
	value._target_bpm = initial_bpm
	value._response = response
	value._next_boundary_us = origin_us
	value._last_boundary_us = origin_us
	value._last_advance_us = origin_us
	return {"ok": true, "value": value}


func set_target_bpm(value: float) -> Dictionary:
	if value <= 0.0 or value > 120_000_000.0:
		return {"ok": false, "error": &"invalid_bpm"}
	_target_bpm = value
	return {"ok": true}


func hold_current_tempo() -> void:
	_smoothed_bpm = _current_bpm
	_target_bpm = _current_bpm


func advance_to(now_us: int) -> Dictionary:
	if now_us < _origin_us or (_has_advanced and now_us < _last_advance_us):
		return {"ok": false, "error": &"time_reversed"}
	var beats: Array[Dictionary] = []
	while _next_boundary_us <= now_us:
		if _next_absolute_beat > 0:
			_smoothed_bpm += (_target_bpm - _smoothed_bpm) * _response
			_current_bpm = float(roundi(_smoothed_bpm))
		var beat_us := _duration_for_bpm(_current_bpm)
		if beat_us < 1:
			return {"ok": false, "error": &"invalid_bpm"}
		_last_boundary_us = _next_boundary_us
		_last_absolute_beat = _next_absolute_beat
		_last_beat_us = beat_us
		beats.append({
			"absolute_beat": _last_absolute_beat,
			"timestamp_us": _last_boundary_us,
			"bpm": _current_bpm,
			"beat_us": beat_us,
		})
		_next_boundary_us += beat_us
		_next_absolute_beat += 1
	_last_advance_us = now_us
	_has_advanced = true
	return {"ok": true, "beats": beats}


func snapshot(now_us: int) -> Dictionary:
	var progress := 0.0
	if _last_absolute_beat >= 0 and _next_boundary_us > _last_boundary_us:
		progress = clampf(float(now_us - _last_boundary_us) /
			float(_next_boundary_us - _last_boundary_us), 0.0, 1.0)
	return {
		"ok": _last_absolute_beat >= 0,
		"absolute_beat": _last_absolute_beat,
		"beat_progress": progress,
		"is_boundary": now_us == _last_boundary_us,
		"boundary_us": _last_boundary_us,
		"next_boundary_us": _next_boundary_us,
		"beat_us": _last_beat_us,
		"bpm": _current_bpm,
		"target_bpm": _target_bpm,
	}


func aligned_grid(boundary_us: int) -> Dictionary:
	if _last_absolute_beat < 0 or boundary_us != _last_boundary_us:
		return {"ok": false, "error": &"not_current_boundary"}
	return FishingBeatGridScript.create_aligned(
		boundary_us, int(round(_current_bpm)), _last_absolute_beat)


func current_bpm() -> float:
	return _current_bpm


func target_bpm() -> float:
	return _target_bpm


func next_boundary_us() -> int:
	return _next_boundary_us


func current_boundary_us() -> int:
	return _last_boundary_us


func current_absolute_beat() -> int:
	return _last_absolute_beat


static func _duration_for_bpm(bpm: float) -> int:
	return int(round(60_000_000.0 / bpm))
