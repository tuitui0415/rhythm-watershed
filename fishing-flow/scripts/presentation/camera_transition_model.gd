class_name CameraTransitionModel
extends RefCounted

var _active := false
var _elapsed := 0.0
var _duration := 0.0
var _start := Transform3D.IDENTITY
var _midpoint := Transform3D.IDENTITY
var _finish := Transform3D.IDENTITY
var _stable := Transform3D.IDENTITY
var _use_midpoint := false


func begin(start: Transform3D, finish: Transform3D, duration: float,
		midpoint: Transform3D = Transform3D.IDENTITY,
		use_midpoint: bool = false) -> Dictionary:
	if _active:
		return {"ok": false, "error": &"transition_locked"}
	if not is_finite(duration) or duration <= 0.0:
		return {"ok": false, "error": &"invalid_duration"}
	_start = start
	_finish = finish
	_midpoint = midpoint
	_stable = start
	_duration = duration
	_elapsed = 0.0
	_use_midpoint = use_midpoint
	_active = true
	return {"ok": true}


func advance(delta: float) -> Dictionary:
	if not is_finite(delta) or delta < 0.0:
		return {"ok": false, "error": &"invalid_delta"}
	if not _active:
		return {"ok": false, "error": &"transition_inactive"}
	_elapsed = minf(_elapsed + delta, _duration)
	var ratio := _elapsed / _duration
	var sampled := _sample(ratio)
	var completed := ratio >= 1.0
	if completed:
		sampled = _finish
		_stable = _finish
		_active = false
	return {"ok": true, "transform": sampled, "active": _active,
		"completed": completed}


func cancel() -> Dictionary:
	if not _active:
		return {"ok": false, "error": &"transition_inactive"}
	_active = false
	_elapsed = 0.0
	return {"ok": true, "transform": _stable}


func reset(stable: Transform3D) -> Dictionary:
	_active = false
	_elapsed = 0.0
	_duration = 0.0
	_start = stable
	_midpoint = stable
	_finish = stable
	_stable = stable
	_use_midpoint = false
	return {"ok": true, "transform": stable}


func is_locked() -> bool:
	return _active


func _sample(ratio: float) -> Transform3D:
	if not _use_midpoint:
		return _start.interpolate_with(_finish, ratio)
	if ratio <= 0.5:
		return _start.interpolate_with(_midpoint, ratio * 2.0)
	return _midpoint.interpolate_with(_finish, (ratio - 0.5) * 2.0)
