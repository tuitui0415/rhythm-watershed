class_name FishingBeatGrid
extends RefCounted

var _origin_external_us: int
var _beat_us: int
var _absolute_beat_offset := 0
var _paused := false
var _paused_at_us := 0
var _paused_query_external_us := 0
var _resume_count_in_start_us := 0
var _resume_count_in_end_us := 0

static func create(origin_external_us: int, bpm: int) -> Dictionary:
	if bpm <= 0:
		return {"ok": false, "error": &"invalid_bpm"}
	@warning_ignore("integer_division")
	var beat_us := (60_000_000 + bpm / 2) / bpm
	if beat_us < 1:
		return {"ok": false, "error": &"invalid_bpm"}
	var value := new()
	value._origin_external_us = origin_external_us
	value._beat_us = beat_us
	return {"ok": true, "value": value}


static func create_aligned(origin_external_us: int, bpm: int,
		absolute_beat_at_origin: int) -> Dictionary:
	var built := create(origin_external_us, bpm)
	if not built.ok:
		return built
	built.value._absolute_beat_offset = absolute_beat_at_origin
	return built

func beat_duration_us() -> int:
	return _beat_us

func beat_index_at(external_us: int) -> int:
	return _absolute_beat_offset + _floor_div(
		_query_external_us(external_us) - _origin_external_us, _beat_us)

func beat_progress_at(external_us: int) -> float:
	return float(posmod(_query_external_us(external_us) - _origin_external_us, _beat_us)) / float(_beat_us)

func boundary_at_or_after(external_us: int) -> int:
	var index := _ceil_div(_query_external_us(external_us) - _origin_external_us, _beat_us)
	return _origin_external_us + index * _beat_us


func boundary_at_or_before(external_us: int) -> int:
	var index := _floor_div(_query_external_us(external_us) - _origin_external_us, _beat_us)
	return _origin_external_us + index * _beat_us

func _query_external_us(external_us: int) -> int:
	if _paused and external_us >= _paused_at_us:
		return _paused_query_external_us
	if external_us >= _resume_count_in_start_us and external_us < _resume_count_in_end_us:
		return _resume_count_in_end_us
	return external_us

static func _floor_div(dividend: int, divisor: int) -> int:
	@warning_ignore("integer_division")
	var quotient := dividend / divisor
	if dividend < 0 and dividend % divisor != 0:
		quotient -= 1
	return quotient

static func _ceil_div(dividend: int, divisor: int) -> int:
	@warning_ignore("integer_division")
	var quotient := dividend / divisor
	if dividend > 0 and dividend % divisor != 0:
		quotient += 1
	return quotient

func boundary_after(external_us: int) -> int:
	var queried_us := _query_external_us(external_us)
	var aligned := boundary_at_or_after(queried_us)
	return aligned + _beat_us if aligned == queried_us else aligned

func is_boundary(external_us: int) -> bool:
	return posmod(_query_external_us(external_us) - _origin_external_us, _beat_us) == 0

func pause(external_us: int) -> Dictionary:
	if _paused: return {"ok": false, "error": &"already_paused"}
	_paused_query_external_us = _query_external_us(external_us)
	_paused = true
	_paused_at_us = external_us
	return {"ok": true}

func resume(external_us: int, count_in_beats: int) -> Dictionary:
	if not _paused: return {"ok": false, "error": &"not_paused"}
	if external_us < _paused_at_us: return {"ok": false, "error": &"time_reversed"}
	if count_in_beats < 0: return {"ok": false, "error": &"negative_count_in"}
	var count_in_end_us := external_us + count_in_beats * _beat_us
	var shift_us := count_in_end_us - _paused_query_external_us
	_origin_external_us += shift_us
	_paused = false
	_paused_at_us = 0
	_paused_query_external_us = 0
	_resume_count_in_start_us = external_us
	_resume_count_in_end_us = count_in_end_us
	return {"ok": true, "shift_us": shift_us}

func snapshot(external_us: int) -> Dictionary:
	return {"beat_us": _beat_us, "absolute_beat": beat_index_at(external_us),
		"beat_progress": beat_progress_at(external_us), "is_boundary": is_boundary(external_us)}
