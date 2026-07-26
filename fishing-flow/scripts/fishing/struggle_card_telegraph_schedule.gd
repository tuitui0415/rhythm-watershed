class_name StruggleCardTelegraphSchedule
extends RefCounted


var _next_cards: Array = []
var _entries: Array[Dictionary] = []
var _events: Array[Dictionary] = []
var _cursor := 0


static func create(segment_end_us: int, beat_us: int,
		current_cards: Array, next_cards_value: Array) -> Dictionary:
	if beat_us <= 0:
		return {"ok": false, "error": &"invalid_beat_us"}
	if current_cards.size() != next_cards_value.size():
		return {"ok": false, "error": &"card_count_mismatch"}
	if current_cards.size() < 3:
		return {"ok": false, "error": &"unsafe_segment_length"}

	var value := new()
	value._next_cards = next_cards_value.duplicate(true)
	@warning_ignore("integer_division")
	var half_beat_us: int = (beat_us + 1) / 2
	for index in current_cards.size():
		if current_cards[index] == next_cards_value[index]:
			continue
		var activation_us := segment_end_us + index * beat_us
		var preview_us := activation_us - 2 * beat_us
		var reveal_us := preview_us + half_beat_us
		var entry: Dictionary = {
			"index": index,
			"old_card": current_cards[index],
			"new_card": next_cards_value[index],
			"preview_us": preview_us,
			"reveal_us": reveal_us,
			"activation_us": activation_us,
		}
		value._entries.append(entry)
		value._events.append({
			"type": &"cards_will_change",
			"indices": [index],
			"new_card": next_cards_value[index],
			"preview_us": preview_us,
			"reveal_us": reveal_us,
			"activation_us": activation_us,
		})
		value._events.append({
			"type": &"card_change_revealed",
			"index": index,
			"new_card": next_cards_value[index],
			"reveal_us": reveal_us,
			"activation_us": activation_us,
		})
	value._events.sort_custom(value._event_precedes)
	return {"ok": true, "value": value}


func next_cards() -> Array:
	return _next_cards.duplicate(true)


func entries() -> Array:
	return _entries.duplicate(true)


func drain_through(now_us: int) -> Array:
	var drained: Array = []
	while _cursor < _events.size() and _event_time_us(_events[_cursor]) <= now_us:
		drained.append(_events[_cursor].duplicate(true))
		_cursor += 1
	return drained


func shift_external_us(delta_us: int) -> void:
	for entry in _entries:
		_shift_timestamps(entry, delta_us)
	for event in _events:
		_shift_timestamps(event, delta_us)


func copy_schedule() -> RefCounted:
	var copied: Variant = get_script().new()
	copied._next_cards = _next_cards.duplicate(true)
	copied._entries.assign(_entries.duplicate(true))
	copied._events.assign(_events.duplicate(true))
	copied._cursor = _cursor
	return copied


func is_complete() -> bool:
	return _cursor >= _events.size()


func _event_precedes(a: Dictionary, b: Dictionary) -> bool:
	var a_time := _event_time_us(a)
	var b_time := _event_time_us(b)
	if a_time != b_time:
		return a_time < b_time
	var a_index := _event_index(a)
	var b_index := _event_index(b)
	if a_index != b_index:
		return a_index < b_index
	return StringName(a.type) < StringName(b.type)


func _event_time_us(event: Dictionary) -> int:
	return int(event.get("preview_us", event.get("reveal_us", 0)))


func _event_index(event: Dictionary) -> int:
	if event.has("index"):
		return int(event.index)
	return int(event.indices[0])


func _shift_timestamps(value: Dictionary, delta_us: int) -> void:
	for key in [&"preview_us", &"reveal_us", &"activation_us"]:
		if value.has(key):
			value[key] = int(value[key]) + delta_us
