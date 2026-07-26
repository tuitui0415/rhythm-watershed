extends RefCounted

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmResultStore = preload("res://scripts/rhythm/rhythm_result_store.gd")

var _segment: RefCounted
var _timeline: Dictionary
var _result_store := RhythmResultStore.new()
var _queued: Array[Dictionary] = []
var _last_queued_raw_us: int
var _has_queued := false
var _last_advanced_us: int
var _has_advanced := false
var _key_down := false
var _press_obligation_active := false
var _card_index := 0
var _hit_index := 0
var _grades: Array[StringName] = []
var _deviations: Array[int] = []
var _new_feedbacks: Array[Dictionary] = []
var _new_card_results: Array[Dictionary] = []


func _init(segment: RefCounted, timeline: Dictionary) -> void:
	_segment = segment
	_timeline = timeline.duplicate(true)
	_last_advanced_us = timeline.cards[0].start_us - segment.good_window_us


func queue_input(event: RefCounted) -> Dictionary:
	var checked: Dictionary = event.validate()
	if not checked.ok:
		return checked
	if _has_queued and event.timestamp_us < _last_queued_raw_us:
		return {"ok": false, "error": &"input_out_of_order"}
	var judged_us: int = event.timestamp_us - _segment.latency_offset_us
	if _has_advanced and judged_us < _last_advanced_us:
		return {"ok": false, "error": &"late_adjusted_input"}
	var judged_event := RhythmInputEvent.new(judged_us, event.edge, event.is_auto_repeat)
	_queued.append({"raw_timestamp_us": event.timestamp_us, "event": judged_event})
	_last_queued_raw_us = event.timestamp_us
	_has_queued = true
	return {"ok": true}


func minimum_open_time_us() -> int:
	if is_complete():
		return _timeline.end_us
	return _timeline.cards[_card_index].start_us - _segment.good_window_us


func _grade(deviation_us: int) -> StringName:
	var distance := absi(deviation_us)
	if distance <= _segment.perfect_window_us:
		return RhythmSegment.GRADE_PERFECT
	if distance <= _segment.good_window_us:
		return RhythmSegment.GRADE_GOOD
	return RhythmSegment.GRADE_MISS


func _is_multitap(card: Dictionary) -> bool:
	return card.card_type in [RhythmSegment.CARD_DOUBLE, RhythmSegment.CARD_TRIPLE]


func _required_multitap_presses(card: Dictionary) -> int:
	return 2 if card.card_type == RhythmSegment.CARD_DOUBLE else 3


func _worst_grade() -> StringName:
	if RhythmSegment.GRADE_MISS in _grades:
		return RhythmSegment.GRADE_MISS
	if RhythmSegment.GRADE_GOOD in _grades:
		return RhythmSegment.GRADE_GOOD
	return RhythmSegment.GRADE_PERFECT


func _feedback(_card: Dictionary, input_us: int, target_us: int, valid: bool) -> Dictionary:
	return {
		"card_index": _card_index,
		"hit_index": _hit_index,
		"input_time_us": input_us,
		"target_time_us": target_us,
		"deviation_us": input_us - target_us,
		"edge": RhythmInputEvent.EDGE_PRESS,
		"is_valid": valid,
	}


func _complete(card: Dictionary, grade: StringName, reason: StringName = &"") -> void:
	var result := {
		"card_index": _card_index,
		"card_type": card.card_type,
		"grade": grade,
		"deviations_us": _deviations.duplicate(),
		"failure_reason": reason,
	}
	_result_store.append_card(result)
	_new_card_results.append(result.duplicate(true))
	_card_index += 1
	_hit_index = 0
	_grades.clear()
	_deviations.clear()
	_press_obligation_active = false
	if _card_index == _timeline.cards.size():
		_result_store.freeze()


func advance_to(now_us: int) -> Dictionary:
	if _has_advanced and now_us < _last_advanced_us:
		return {"ok": false, "error": &"time_reversed"}
	_new_feedbacks.clear()
	_new_card_results.clear()
	while not _queued.is_empty() and _queued[0].raw_timestamp_us <= now_us:
		var queued: Dictionary = _queued.pop_front()
		var judged_event: RefCounted = queued.event
		var establishes_edge := _update_key_down(judged_event)
		var can_route := _expire_short_and_rest_before_input(judged_event)
		if establishes_edge and can_route and not is_complete():
			_process(judged_event)
	_close_before(now_us)
	_last_advanced_us = now_us
	_has_advanced = true
	return {
		"ok": true,
		"hit_feedbacks": _new_feedbacks.duplicate(true),
		"card_results": _new_card_results.duplicate(true),
		"segment_result": result_snapshot(),
	}


func _process(event: RefCounted) -> void:
	var card: Dictionary = _timeline.cards[_card_index]
	if card.card_type == RhythmSegment.CARD_HOLD:
		_process_hold(card, event)
		return
	if event.edge == RhythmInputEvent.EDGE_RELEASE:
		return
	if event.is_auto_repeat:
		return
	if card.card_type == RhythmSegment.CARD_REST:
		if event.timestamp_us < card.start_us:
			return
		_new_feedbacks.append(_feedback(card, event.timestamp_us, card.start_us, false))
		_complete(card, RhythmSegment.GRADE_MISS, &"rest_press")
		return
	if _is_multitap(card):
		_process_multitap(card, event)
		return
	if _hit_index >= card.press_targets_us.size():
		_new_feedbacks.append(_feedback(card, event.timestamp_us, card.end_us, false))
		_complete(card, RhythmSegment.GRADE_MISS, &"extra_press")
		return
	var target_us: int = card.press_targets_us[_hit_index]
	if event.timestamp_us < target_us - _segment.good_window_us:
		return
	var deviation_us: int = event.timestamp_us - target_us
	var grade := _grade(deviation_us)
	var valid := grade != RhythmSegment.GRADE_MISS
	_new_feedbacks.append(_feedback(card, event.timestamp_us, target_us, valid))
	_deviations.append(deviation_us)
	_grades.append(grade)
	if not valid:
		_complete(card, RhythmSegment.GRADE_MISS, &"press_outside_window")
		return
	_hit_index += 1
	if _hit_index == card.press_targets_us.size():
		_complete(card, _worst_grade())


func _process_multitap(card: Dictionary, event: RefCounted) -> void:
	if _hit_index == 0:
		var target_us: int = card.start_us
		if event.timestamp_us < target_us - _segment.good_window_us:
			return
		var deviation_us: int = event.timestamp_us - target_us
		var grade := _grade(deviation_us)
		var valid := grade != RhythmSegment.GRADE_MISS
		_new_feedbacks.append(_feedback(card, event.timestamp_us, target_us, valid))
		_deviations.append(deviation_us)
		_grades.append(grade)
		if not valid:
			_complete(card, RhythmSegment.GRADE_MISS, &"press_outside_window")
			return
	else:
		_new_feedbacks.append(_feedback(card, event.timestamp_us, event.timestamp_us, true))
		_deviations.append(0)
	_hit_index += 1
	if _hit_index == _required_multitap_presses(card):
		_complete(card, _grades[0])


func _process_hold(card: Dictionary, event: RefCounted) -> void:
	if event.edge == RhythmInputEvent.EDGE_PRESS:
		if event.is_auto_repeat or _press_obligation_active or _hit_index > 0:
			return
		var press_target: int = card.press_targets_us[0]
		if event.timestamp_us < press_target - _segment.good_window_us:
			return
		var press_deviation: int = event.timestamp_us - press_target
		var press_grade := _grade(press_deviation)
		_new_feedbacks.append(_feedback(card, event.timestamp_us, press_target, press_grade != RhythmSegment.GRADE_MISS))
		_deviations.append(press_deviation)
		_grades.append(press_grade)
		if press_grade == RhythmSegment.GRADE_MISS:
			_complete(card, RhythmSegment.GRADE_MISS, &"press_outside_window")
			return
		_press_obligation_active = true
		_hit_index = 1
		return
	if not _press_obligation_active:
		return
	var release_target: int = card.release_targets_us[0]
	if event.timestamp_us < release_target:
		_complete(card, RhythmSegment.GRADE_MISS, &"hold_early_release")
	else:
		_complete(card, _worst_grade())


func _close_hold(card: Dictionary, now_us: int) -> bool:
	if _hit_index == 0 and now_us > card.press_targets_us[0] + _segment.good_window_us:
		_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
		return true
	if _hit_index > 0 and now_us >= card.release_targets_us[0]:
		if _key_down and _press_obligation_active:
			_complete(card, _worst_grade())
		else:
			_complete(card, RhythmSegment.GRADE_MISS, &"hold_early_release")
		return true
	return false


func _close_multitap(card: Dictionary, now_us: int) -> bool:
	if _hit_index == 0:
		if now_us <= card.start_us + _segment.good_window_us:
			return false
		_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
		return true
	if now_us < card.end_us:
		return false
	_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
	return true


func _close_before(now_us: int) -> void:
	while not is_complete():
		var card: Dictionary = _timeline.cards[_card_index]
		if card.card_type == RhythmSegment.CARD_HOLD:
			if _close_hold(card, now_us):
				continue
			return
		if card.card_type == RhythmSegment.CARD_REST:
			if now_us < card.end_us:
				return
			_complete(card, RhythmSegment.GRADE_PERFECT)
			continue
		if _is_multitap(card):
			if _close_multitap(card, now_us):
				continue
			return
		if _hit_index < card.press_targets_us.size():
			var target_us: int = card.press_targets_us[_hit_index]
			if now_us <= target_us + _segment.good_window_us:
				return
			_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
			continue
		return


func _expire_short_and_rest_before_input(event: RefCounted) -> bool:
	while not is_complete():
		var card: Dictionary = _timeline.cards[_card_index]
		if card.card_type == RhythmSegment.CARD_HOLD:
			if _hit_index == 0 and event.timestamp_us > card.press_targets_us[0] + _segment.good_window_us:
				_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
				return false
			if _hit_index > 0 and event.timestamp_us >= card.release_targets_us[0] \
					and event.edge != RhythmInputEvent.EDGE_RELEASE:
				if _key_down and _press_obligation_active:
					_complete(card, _worst_grade())
				else:
					_complete(card, RhythmSegment.GRADE_MISS, &"hold_early_release")
				return false
			return true
		if event.timestamp_us < card.start_us:
			return true
		if _is_multitap(card):
			return _expire_multitap_before_input(card, event)
		if event.timestamp_us < card.end_us:
			if card.card_type == RhythmSegment.CARD_REST:
				return true
			var target_us: int = card.press_targets_us[_hit_index]
			if event.timestamp_us > target_us + _segment.good_window_us:
				_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
				return false
			return true
		if card.card_type == RhythmSegment.CARD_REST:
			_complete(card, RhythmSegment.GRADE_PERFECT)
		elif _hit_index < card.press_targets_us.size():
			_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
			return false
	return false


func _expire_multitap_before_input(card: Dictionary, event: RefCounted) -> bool:
	if _hit_index == 0:
		if event.timestamp_us > card.start_us + _segment.good_window_us:
			_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
			return false
		return true
	if event.timestamp_us >= card.end_us:
		_complete(card, RhythmSegment.GRADE_MISS, &"missing_press")
		return false
	return true


func reset_pressed() -> void:
	_key_down = false
	_press_obligation_active = false


func _update_key_down(event: RefCounted) -> bool:
	var was_down := _key_down
	_key_down = event.edge == RhythmInputEvent.EDGE_PRESS
	if event.is_auto_repeat:
		return false
	if event.edge == RhythmInputEvent.EDGE_PRESS:
		return not was_down
	return was_down


func is_complete() -> bool:
	return _result_store.is_frozen()


func result_snapshot() -> Dictionary:
	return _result_store.snapshot()
