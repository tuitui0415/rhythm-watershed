class_name RhythmInputAudioScheduler
extends RefCounted

const VALID_CARDS: Array[StringName] = [&"rest", &"tap", &"double", &"triple", &"hold"]
var _hold_active := false
var _next_hold_us := -1
var _interval_us := 0
var _last_time_us := 0
var _has_time := false

func apply_input(message: Dictionary) -> Dictionary:
	var checked := _validate(message)
	if not checked.ok: return checked
	var at_us: int = message.timestamp_us
	if _has_time and at_us < _last_time_us:
		return {"ok": false, "error": &"time_reversed", "cues": []}
	var cues := _advance_hold(at_us, false)
	_last_time_us = at_us
	_has_time = true
	if message.edge == &"release":
		_hold_active = false
		_next_hold_us = -1
		return {"ok": true, "cues": cues}
	if message.card_type == &"hold":
		_hold_active = true
		_interval_us = maxi(int(int(message.beat_duration_us) / 4.0), 1)
		_next_hold_us = at_us + _interval_us
		cues.append({"cue_id": &"hold_kick", "timestamp_us": at_us})
	else:
		cues.append({"cue_id": &"input_kick", "timestamp_us": at_us})
	return {"ok": true, "cues": cues}

func advance_to(now_us: int) -> Dictionary:
	if _has_time and now_us < _last_time_us:
		return {"ok": false, "error": &"time_reversed", "cues": []}
	var cues := _advance_hold(now_us, true)
	_last_time_us = now_us
	_has_time = true
	return {"ok": true, "cues": cues}

func reset() -> void:
	_hold_active = false
	_next_hold_us = -1
	_interval_us = 0
	_last_time_us = 0
	_has_time = false

func _advance_hold(limit_us: int, inclusive: bool) -> Array[Dictionary]:
	var cues: Array[Dictionary] = []
	while _hold_active and (_next_hold_us <= limit_us if inclusive else _next_hold_us < limit_us):
		cues.append({"cue_id": &"hold_kick", "timestamp_us": _next_hold_us})
		_next_hold_us += _interval_us
	return cues

func _validate(message: Dictionary) -> Dictionary:
	if not message.get("edge") is StringName or message.edge not in [&"press", &"release"]:
		return {"ok": false, "error": &"invalid_edge", "cues": []}
	if not message.get("card_type") is StringName or message.card_type not in VALID_CARDS:
		return {"ok": false, "error": &"invalid_card_type", "cues": []}
	if not message.get("timestamp_us") is int or int(message.timestamp_us) < 0:
		return {"ok": false, "error": &"invalid_timestamp", "cues": []}
	if not message.get("beat_duration_us") is int or int(message.beat_duration_us) <= 0:
		return {"ok": false, "error": &"invalid_beat_duration", "cues": []}
	return {"ok": true}
