class_name FishingBeatPresenter
extends RefCounted

var _last_state: StringName = &""
var _last_cards: Array = []
var _last_absolute_beat := -1
var _last_subdivision := -1
var _last_anticipated_beat := -1


func reset() -> void:
	_last_state = &""
	_last_cards.clear()
	_last_absolute_beat = -1
	_last_subdivision = -1
	_last_anticipated_beat = -1


func build_commands(timing: Dictionary, advanced: Dictionary) -> Array[Dictionary]:
	var commands: Array[Dictionary] = []
	if not _is_valid_timing(timing):
		return commands
	timing = _presentation_timing(timing)
	var state: StringName = timing.state
	var cards: Array = timing.cards
	var absolute_beat: int = timing.absolute_beat
	var card_index: int = timing.card_index
	var segment_start_beat := _segment_start_beat(timing)
	if state != _last_state:
		commands.append({"type": &"phase_changed", "state": state})
		_last_state = state
	if cards != _last_cards:
		commands.append({"type": &"cards_changed", "cards": cards.duplicate(true)})
		_last_cards = cards.duplicate(true)
	if absolute_beat != _last_absolute_beat:
		_last_absolute_beat = absolute_beat
		_last_subdivision = 0
		if segment_start_beat < 0 or absolute_beat >= segment_start_beat:
			commands.append({"type": &"beat", "absolute_beat": absolute_beat,
				"card_index": card_index, "is_downbeat": card_index == 0})
	_append_anticipation(commands, timing)
	_append_card_progress(commands, timing)
	_append_rhythm_commands(commands, timing, advanced)
	return commands


func _is_valid_timing(timing: Dictionary) -> bool:
	return timing.get("ok", false) == true \
		and timing.get("state") is StringName \
		and timing.get("cards") is Array \
		and timing.get("absolute_beat") is int \
		and timing.get("card_index") is int \
		and (timing.get("beat_progress") is float or timing.get("beat_progress") is int)


func _presentation_timing(timing: Dictionary) -> Dictionary:
	var upcoming_cards: Variant = timing.get("upcoming_cards", [])
	var upcoming_start: Variant = timing.get("upcoming_segment_start_beat", -1)
	if not timing.cards.is_empty() or not upcoming_cards is Array or upcoming_cards.is_empty() \
			or not upcoming_start is int or upcoming_start <= int(timing.absolute_beat):
		return timing
	var presented := timing.duplicate(true)
	presented.cards = upcoming_cards.duplicate(true)
	presented.segment_start_beat = upcoming_start
	presented.card_index = -1
	return presented


func _append_card_progress(commands: Array[Dictionary], timing: Dictionary) -> void:
	var card_index: int = timing.card_index
	var cards: Array = timing.cards
	if card_index < 0 or card_index >= cards.size():
		return
	var card_type: Variant = cards[card_index]
	if not card_type is StringName:
		return
	var progress := clampf(float(timing.beat_progress), 0.0, 1.0)
	if card_type == &"hold":
		commands.append({"type": &"hold_progress", "card_index": card_index, "ratio": progress})
		return
	var subdivision_count := 0
	if card_type == &"double":
		subdivision_count = 2
	elif card_type == &"triple":
		subdivision_count = 3
	if subdivision_count == 0:
		return
	for subdivision_index in range(_last_subdivision + 1, subdivision_count):
		if progress >= float(subdivision_index) / float(subdivision_count):
			commands.append({"type": &"subdivision", "card_index": card_index,
				"subdivision_index": subdivision_index, "subdivision_count": subdivision_count})
			_last_subdivision = subdivision_index


func _append_anticipation(commands: Array[Dictionary], timing: Dictionary) -> void:
	var cards: Array = timing.cards
	var segment_start_beat := _segment_start_beat(timing)
	var absolute_beat: int = timing.absolute_beat
	if cards.is_empty() or segment_start_beat < 0:
		return
	var target_index := -1
	if absolute_beat == segment_start_beat - 1:
		target_index = 0
	elif float(timing.beat_progress) > 0.0:
		target_index = absolute_beat - segment_start_beat + 1
	if target_index < 0 or target_index >= cards.size():
		return
	var target_beat := segment_start_beat + target_index
	if target_beat <= absolute_beat or target_beat == _last_anticipated_beat:
		return
	_last_anticipated_beat = target_beat
	commands.append({"type": &"anticipate", "card_index": target_index})


func _segment_start_beat(timing: Dictionary) -> int:
	var explicit: Variant = timing.get("segment_start_beat", null)
	if explicit is int:
		return explicit
	var card_index: Variant = timing.get("card_index", -1)
	if card_index is int and card_index >= 0:
		return int(timing.absolute_beat) - card_index
	return -1


func _append_rhythm_commands(commands: Array[Dictionary], timing: Dictionary,
		advanced: Dictionary) -> void:
	var rhythm_value: Variant = advanced.get("rhythm", {})
	if not rhythm_value is Dictionary:
		return
	var rhythm: Dictionary = rhythm_value
	var feedbacks: Variant = rhythm.get("hit_feedbacks", [])
	if feedbacks is Array:
		for feedback_value in feedbacks:
			if not feedback_value is Dictionary:
				continue
			var feedback: Dictionary = feedback_value
			if feedback.get("card_index") is int and feedback.get("hit_index") is int and feedback.get("is_valid") is bool:
				commands.append({"type": &"hit", "card_index": feedback.card_index,
					"hit_index": feedback.hit_index, "is_valid": feedback.is_valid})
	var results: Variant = rhythm.get("card_results", [])
	var visible_segment_start_beat := _segment_start_beat(timing)
	if results is Array:
		for result_value in results:
			if not result_value is Dictionary:
				continue
			var result: Dictionary = result_value
			if result.get("card_index") is int and result.get("grade") is StringName:
				var result_segment_start_beat: Variant = result.get("segment_start_beat", null)
				if result_segment_start_beat is int and visible_segment_start_beat >= 0 \
						and result_segment_start_beat != visible_segment_start_beat:
					continue
				commands.append({"type": &"confirm", "card_index": result.card_index, "grade": result.grade})
