extends GutTest

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")
const RhythmTimeline = preload("res://scripts/rhythm/rhythm_timeline.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmJudge = preload("res://scripts/rhythm/rhythm_judge.gd")


func make_judge(cards: Array[StringName], offset_us: int = 0) -> RefCounted:
	var built := RhythmSegment.create(60, cards, 70_000, 140_000, 150_000, 2, offset_us)
	assert_true(built.ok)
	return RhythmJudge.new(built.value, RhythmTimeline.build(built.value))


func queue(judge: RefCounted, at_us: int, edge: StringName, repeat := false) -> void:
	assert_true(judge.queue_input(RhythmInputEvent.new(at_us, edge, repeat)).ok)


func test_hold_uses_start_grade_and_succeeds_when_still_down_at_tail() -> void:
	for values in [[70_000, &"perfect"], [140_000, &"good"]]:
		var judge := make_judge([&"hold"])
		queue(judge, values[0], &"press")
		var held: Dictionary = judge.advance_to(1_000_000)
		assert_eq(held.card_results.size(), 1)
		if not held.card_results.is_empty():
			assert_eq(held.card_results[0].grade, values[1])
			assert_eq(held.card_results[0].deviations_us, [values[0]])


func test_hold_early_release_misses_but_release_after_tail_cannot_downgrade() -> void:
	var early := make_judge([&"hold"])
	queue(early, 0, &"press")
	queue(early, 999_999, &"release")
	var failed: Dictionary = early.advance_to(999_999)
	assert_eq(failed.card_results[0].failure_reason, &"hold_early_release")

	var late := make_judge([&"hold", &"rest"])
	queue(late, 0, &"press")
	var completed: Dictionary = late.advance_to(1_000_000)
	assert_eq(completed.card_results.size(), 1)
	if completed.card_results.is_empty():
		return
	assert_eq(completed.card_results[0].grade, &"perfect")
	queue(late, 1_200_000, &"release")
	var released: Dictionary = late.advance_to(1_200_000)
	assert_true(released.card_results.is_empty())
	late.advance_to(2_000_000)
	assert_eq(late.result_snapshot().cards[0].grade, &"perfect")


func test_hold_requires_start_and_fresh_pressed_state() -> void:
	var no_start := make_judge([&"hold"])
	queue(no_start, 1_000_000, &"release")
	assert_eq(no_start.advance_to(1_000_000).card_results[0].failure_reason, &"missing_press")

	var crossed := make_judge([&"hold", &"tap"])
	queue(crossed, 1_000_000, &"press")
	queue(crossed, 1_010_000, &"release")
	var crossed_result: Dictionary = crossed.advance_to(1_010_000)
	assert_eq(crossed_result.card_results.size(), 1)
	if crossed_result.card_results.size() != 1:
		return
	assert_eq(crossed_result.card_results[0].failure_reason, &"missing_press")
	queue(crossed, 1_020_000, &"press")
	var recovered: Dictionary = crossed.advance_to(1_020_000)
	assert_eq(recovered.card_results[0].grade, &"perfect")


func test_auto_repeat_duplicate_press_and_orphan_release_do_not_add_hits() -> void:
	var judge := make_judge([&"double"])
	queue(judge, -10_000, &"release")
	queue(judge, 0, &"press")
	queue(judge, 20_000, &"press", true)
	queue(judge, 30_000, &"press")
	queue(judge, 40_000, &"release")
	queue(judge, 50_000, &"press")
	queue(judge, 60_000, &"release")
	var advanced: Dictionary = judge.advance_to(60_000)
	assert_eq(advanced.hit_feedbacks.size(), 2)
	assert_eq(advanced.card_results.size(), 1)
	if not advanced.card_results.is_empty():
		assert_eq(advanced.card_results[0].grade, &"perfect")

	var failed_rest_then_tap := make_judge([&"rest", &"tap"])
	queue(failed_rest_then_tap, 500_000, &"press")
	queue(failed_rest_then_tap, 1_000_000, &"press")
	queue(failed_rest_then_tap, 1_010_000, &"release")
	var failed_rest_result: Dictionary = failed_rest_then_tap.advance_to(2_000_000)
	assert_eq(failed_rest_result.card_results.size(), 2)
	assert_eq(failed_rest_result.card_results[0].failure_reason, &"rest_press")
	assert_eq(failed_rest_result.card_results[1].failure_reason, &"missing_press")

	var expired_hold_then_rest := make_judge([&"hold", &"rest"])
	queue(expired_hold_then_rest, 0, &"press")
	queue(expired_hold_then_rest, 1_100_001, &"press")
	queue(expired_hold_then_rest, 1_200_000, &"release")
	var expired_hold_result: Dictionary = expired_hold_then_rest.advance_to(2_000_000)
	assert_eq(expired_hold_result.card_results.size(), 2)
	assert_eq(expired_hold_result.card_results[0].grade, &"perfect")
	assert_eq(expired_hold_result.card_results[1].grade, &"perfect")


func test_positive_and_negative_latency_offsets_change_judgment_time() -> void:
	var positive := make_judge([&"tap"], 50_000)
	queue(positive, 50_000, &"press")
	queue(positive, 60_000, &"release")
	var positive_result: Dictionary = positive.advance_to(60_000)
	assert_eq(positive_result.hit_feedbacks[0].input_time_us, 0)
	assert_eq(positive_result.card_results[0].grade, &"perfect")

	var negative := make_judge([&"tap"], -50_000)
	queue(negative, 0, &"press")
	queue(negative, 10_000, &"release")
	var negative_result: Dictionary = negative.advance_to(10_000)
	assert_eq(negative_result.hit_feedbacks[0].input_time_us, 50_000)
	assert_eq(negative_result.card_results[0].grade, &"perfect")


func test_large_advance_uses_recorded_input_timestamps() -> void:
	var stepped := make_judge([&"triple"])
	var jumped := make_judge([&"triple"])
	for edge in [
		RhythmInputEvent.new(0, &"press"), RhythmInputEvent.new(10_000, &"release"),
		RhythmInputEvent.new(333_333, &"press"), RhythmInputEvent.new(343_333, &"release"),
		RhythmInputEvent.new(666_667, &"press"), RhythmInputEvent.new(676_667, &"release"),
	]:
		assert_true(stepped.queue_input(edge).ok)
		assert_true(jumped.queue_input(RhythmInputEvent.new(edge.timestamp_us, edge.edge)).ok)
		stepped.advance_to(edge.timestamp_us)
	jumped.advance_to(2_000_000)
	assert_eq(jumped.result_snapshot(), stepped.result_snapshot())
