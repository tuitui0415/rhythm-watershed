extends GutTest

const FishingBeatPresenterScript = preload("res://scripts/presentation/fishing_beat_presenter.gd")


func timing(state: StringName, absolute_beat: int, segment_start_beat: int,
		beat_progress: float, cards: Array) -> Dictionary:
	var card_index := absolute_beat - segment_start_beat
	return {
		"ok": true,
		"state": state,
		"absolute_beat": absolute_beat,
		"beat_progress": beat_progress,
		"segment_start_beat": segment_start_beat,
		"card_index": card_index if card_index >= 0 and card_index < cards.size() else -1,
		"cards": cards,
	}


func empty_advance() -> Dictionary:
	return {"rhythm": {"hit_feedbacks": [], "card_results": []}}


func test_phase_cards_beat_and_downbeat_commands_are_stable() -> void:
	var presenter := FishingBeatPresenterScript.new()
	var commands := presenter.build_commands(timing(&"waiting", 8, 8, 0.0,
		[&"tap", &"tap", &"tap", &"tap"]), empty_advance())
	assert_eq(commands, [
		{"type": &"phase_changed", "state": &"waiting"},
		{"type": &"cards_changed", "cards": [&"tap", &"tap", &"tap", &"tap"]},
		{"type": &"beat", "absolute_beat": 8, "card_index": 0, "is_downbeat": true},
	])


func test_anticipation_is_emitted_in_a_prebeat_batch_not_with_its_target_beat() -> void:
	var presenter := FishingBeatPresenterScript.new()
	var prebeat := timing(&"transition_to_wait", 7, -1, 0.999, [])
	prebeat["upcoming_cards"] = [&"tap", &"tap"]
	prebeat["upcoming_segment_start_beat"] = 8
	assert_eq(presenter.build_commands(prebeat, empty_advance()), [
		{"type": &"phase_changed", "state": &"transition_to_wait"},
		{"type": &"cards_changed", "cards": [&"tap", &"tap"]},
		{"type": &"anticipate", "card_index": 0},
	])
	var target_commands := presenter.build_commands(timing(&"waiting", 8, 8, 0.0,
		[&"tap", &"tap"]), empty_advance())
	assert_false(target_commands.has({"type": &"anticipate", "card_index": 0}))
	assert_true(target_commands.has({"type": &"beat", "absolute_beat": 8,
		"card_index": 0, "is_downbeat": true}))


func test_subdivision_hold_and_internal_grade_become_non_text_commands() -> void:
	var presenter := FishingBeatPresenterScript.new()
	presenter.build_commands(timing(&"struggling", 10, 10, 0.0, [&"double"]), empty_advance())
	assert_eq(presenter.build_commands(timing(&"struggling", 10, 10, 0.5, [&"double"]), empty_advance()).back(),
		{"type": &"subdivision", "card_index": 0, "subdivision_index": 1, "subdivision_count": 2})
	presenter.reset()
	assert_true(presenter.build_commands(timing(&"reeling", 20, 20, 0.4, [&"hold"]), empty_advance()).has(
		{"type": &"hold_progress", "card_index": 0, "ratio": 0.4}))

	var advanced := empty_advance()
	advanced.rhythm.hit_feedbacks = [{"card_index": 0, "hit_index": 0, "is_valid": true}]
	advanced.rhythm.card_results = [{"card_index": 0, "card_type": &"tap", "grade": &"good"}]
	var commands := presenter.build_commands(timing(&"casting", 21, 21, 0.2, [&"tap"]), advanced)
	assert_true(commands.has({"type": &"hit", "card_index": 0, "hit_index": 0, "is_valid": true}))
	assert_true(commands.has({"type": &"confirm", "card_index": 0, "grade": &"good"}))


func test_card_commands_do_not_share_callers_array_or_nested_values() -> void:
	var presenter := FishingBeatPresenterScript.new()
	var cards: Array = [{"type": &"tap"}]
	var commands := presenter.build_commands(timing(&"waiting", 8, 8, 0.0, cards), empty_advance())
	cards[0]["type"] = &"hold"
	assert_eq(commands[1], {"type": &"cards_changed", "cards": [{"type": &"tap"}]})


func test_same_beat_is_idempotent_for_beat_and_subdivision_commands() -> void:
	var presenter := FishingBeatPresenterScript.new()
	presenter.build_commands(timing(&"struggling", 10, 10, 0.0, [&"triple"]), empty_advance())
	var first_progress := presenter.build_commands(timing(&"struggling", 10, 10, 0.34, [&"triple"]), empty_advance())
	var repeated_progress := presenter.build_commands(timing(&"struggling", 10, 10, 0.9, [&"triple"]), empty_advance())
	assert_eq(first_progress, [{"type": &"subdivision", "card_index": 0,
		"subdivision_index": 1, "subdivision_count": 3}])
	assert_eq(repeated_progress, [{"type": &"subdivision", "card_index": 0,
		"subdivision_index": 2, "subdivision_count": 3}])
	assert_eq(presenter.build_commands(timing(&"struggling", 10, 10, 0.9, [&"triple"]), empty_advance()), [])


func test_reset_replays_initial_commands() -> void:
	var presenter := FishingBeatPresenterScript.new()
	var initial := timing(&"waiting", 8, 8, 0.0, [&"tap"])
	presenter.build_commands(initial, empty_advance())
	assert_eq(presenter.build_commands(initial, empty_advance()), [])
	presenter.reset()
	assert_eq(presenter.build_commands(initial, empty_advance()), [
		{"type": &"phase_changed", "state": &"waiting"},
		{"type": &"cards_changed", "cards": [&"tap"]},
		{"type": &"beat", "absolute_beat": 8, "card_index": 0, "is_downbeat": true},
	])


func test_invalid_timing_emits_nothing_and_preserves_cursor() -> void:
	var presenter := FishingBeatPresenterScript.new()
	var valid := timing(&"waiting", 8, 8, 0.0, [&"tap"])
	presenter.build_commands(valid, empty_advance())
	assert_eq(presenter.build_commands({"ok": false}, empty_advance()), [])
	assert_eq(presenter.build_commands(valid, empty_advance()), [])


func test_malformed_optional_rhythm_entries_are_ignored() -> void:
	var presenter := FishingBeatPresenterScript.new()
	var advanced := {"rhythm": {"hit_feedbacks": [42, {"card_index": 0}],
		"card_results": [null, {"card_index": 0}]}}
	var commands := presenter.build_commands(timing(&"waiting", 8, 8, 0.0, [&"tap"]), advanced)
	assert_false(commands.any(func(command: Dictionary) -> bool:
		return command.type == &"hit" or command.type == &"confirm"))
