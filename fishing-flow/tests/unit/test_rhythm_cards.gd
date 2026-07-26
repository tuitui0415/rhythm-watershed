extends GutTest

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")
const RhythmTimeline = preload("res://scripts/rhythm/rhythm_timeline.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmJudge = preload("res://scripts/rhythm/rhythm_judge.gd")


func make_judge(cards: Array[StringName]) -> RefCounted:
	var built := RhythmSegment.create(60, cards, 70_000, 140_000, 150_000, 2, 0)
	assert_true(built.ok)
	return RhythmJudge.new(built.value, RhythmTimeline.build(built.value))


func send(judge: RefCounted, timestamp_us: int, edge: StringName) -> Dictionary:
	assert_true(judge.queue_input(RhythmInputEvent.new(timestamp_us, edge)).ok)
	return judge.advance_to(timestamp_us)


func test_tap_uses_inclusive_perfect_and_good_boundaries() -> void:
	for values in [[70_000, &"perfect"], [-70_000, &"perfect"],
			[140_000, &"good"], [-140_000, &"good"]]:
		var result: Dictionary = send(make_judge([&"tap"]), values[0], &"press")
		assert_eq(result.card_results.size(), 1)
		if not result.card_results.is_empty():
			assert_eq(result.card_results[0].grade, values[1])
	var late := make_judge([&"tap"])
	assert_eq(late.advance_to(140_001).card_results[0].failure_reason, &"missing_press")


func test_double_and_triple_use_first_press_grade_and_rapid_count() -> void:
	var double_judge := make_judge([&"double"])
	send(double_judge, 0, &"press")
	send(double_judge, 10_000, &"release")
	var double_end: Dictionary = send(double_judge, 20_000, &"press")
	assert_eq(double_end.card_results.size(), 1)
	if not double_end.card_results.is_empty():
		assert_eq(double_end.card_results[0].grade, &"perfect")
		assert_eq(double_end.card_results[0].deviations_us, [0, 0])

	var triple := make_judge([&"triple"])
	for edge in [
		RhythmInputEvent.new(100_000, &"press"), RhythmInputEvent.new(110_000, &"release"),
		RhythmInputEvent.new(120_000, &"press"), RhythmInputEvent.new(130_000, &"release"),
		RhythmInputEvent.new(140_000, &"press"), RhythmInputEvent.new(150_000, &"release"),
	]:
		assert_true(triple.queue_input(edge).ok)
	var triple_end: Dictionary = triple.advance_to(150_000)
	assert_eq(triple_end.card_results.size(), 1)
	if not triple_end.card_results.is_empty():
		assert_eq(triple_end.card_results[0].grade, &"good")
		assert_eq(triple_end.card_results[0].deviations_us, [100_000, 0, 0])


func test_multitap_incomplete_count_waits_for_card_end_then_misses() -> void:
	var judge := make_judge([&"triple"])
	send(judge, 0, &"press")
	send(judge, 10_000, &"release")
	send(judge, 20_000, &"press")
	assert_true(judge.advance_to(999_999).card_results.is_empty())
	var expired: Dictionary = judge.advance_to(1_000_000)
	assert_eq(expired.card_results.size(), 1)
	if not expired.card_results.is_empty():
		assert_eq(expired.card_results[0].grade, &"miss")
		assert_eq(expired.card_results[0].failure_reason, &"missing_press")


func test_multitap_exact_end_press_does_not_count_or_penetrate_next_card() -> void:
	var judge := make_judge([&"triple", &"tap"])
	send(judge, 0, &"press")
	send(judge, 10_000, &"release")
	send(judge, 20_000, &"press")
	send(judge, 30_000, &"release")
	var boundary: Dictionary = send(judge, 1_000_000, &"press")
	assert_eq(boundary.card_results.size(), 1)
	if not boundary.card_results.is_empty():
		assert_eq(boundary.card_results[0].failure_reason, &"missing_press")
	send(judge, 1_010_000, &"release")
	var recovered: Dictionary = send(judge, 1_020_000, &"press")
	assert_eq(recovered.card_results.size(), 1)
	if not recovered.card_results.is_empty():
		assert_eq(recovered.card_results[0].grade, &"perfect")


func test_each_press_emits_feedback_before_card_completion() -> void:
	var judge := make_judge([&"double"])
	var first := send(judge, 0, &"press")
	assert_eq(first.hit_feedbacks, [{
		"card_index": 0, "hit_index": 0, "input_time_us": 0,
		"target_time_us": 0, "deviation_us": 0, "edge": &"press", "is_valid": true,
	}])
	assert_true(first.card_results.is_empty())
	send(judge, 10_000, &"release")
	var second := send(judge, 500_000, &"press")
	assert_eq(second.hit_feedbacks[0].hit_index, 1)
	assert_eq(second.card_results.size(), 1)


func test_short_release_only_rearms_and_never_changes_an_accepted_press() -> void:
	var delayed_release := make_judge([&"tap", &"rest"])
	var pressed := send(delayed_release, 0, &"press")
	assert_eq(pressed.card_results.size(), 1)
	if not pressed.card_results.is_empty():
		assert_eq(pressed.card_results[0].grade, &"perfect")
	var released := send(delayed_release, 500_000, &"release")
	assert_true(released.hit_feedbacks.is_empty())
	assert_true(released.card_results.is_empty())
	delayed_release.advance_to(2_000_000)
	var snapshot: Dictionary = delayed_release.result_snapshot()
	assert_true(snapshot.has("cards"))
	if not snapshot.has("cards"):
		return
	assert_eq(snapshot.cards[0].grade, &"perfect")

	var double_judge := make_judge([&"double"])
	assert_true(send(double_judge, 0, &"press").card_results.is_empty())
	assert_true(send(double_judge, 10_000, &"release").hit_feedbacks.is_empty())
	var completed := send(double_judge, 500_000, &"press")
	assert_eq(completed.card_results.size(), 1)
	if not completed.card_results.is_empty():
		assert_eq(completed.card_results[0].grade, &"perfect")


func test_early_press_is_ignored_and_late_expiry_does_not_hit_next_target() -> void:
	var early := make_judge([&"tap"])
	var queued_early: Dictionary = early.queue_input(RhythmInputEvent.new(-140_001, &"press"))
	assert_true(queued_early.ok)
	if not queued_early.ok:
		return
	var ignored: Dictionary = early.advance_to(-140_001)
	assert_true(ignored.ok)
	if not ignored.ok:
		return
	assert_true(ignored.hit_feedbacks.is_empty())
	assert_true(ignored.card_results.is_empty())
	assert_true(early.queue_input(RhythmInputEvent.new(-140_000, &"release")).ok)
	early.advance_to(-140_000)
	var recovered := send(early, 0, &"press")
	assert_eq(recovered.card_results[0].grade, &"perfect")

	var no_penetration := make_judge([&"tap", &"tap"])
	var expired := send(no_penetration, 1_000_000, &"press")
	assert_eq(expired.card_results.size(), 1)
	assert_eq(expired.card_results[0].failure_reason, &"missing_press")
	assert_true(expired.hit_feedbacks.is_empty())


func test_missing_press_still_misses() -> void:
	var missing := make_judge([&"tap"])
	assert_eq(missing.advance_to(140_001).card_results[0].failure_reason, &"missing_press")

	var crossed := make_judge([&"tap", &"tap"])
	assert_true(crossed.queue_input(RhythmInputEvent.new(1_000_000, &"press")).ok)
	assert_true(crossed.queue_input(RhythmInputEvent.new(1_010_000, &"release")).ok)
	var crossed_result: Dictionary = crossed.advance_to(1_010_000)
	assert_eq(crossed_result.card_results.size(), 1)
	assert_eq(crossed_result.card_results[0].failure_reason, &"missing_press")
	var recovered := send(crossed, 1_020_000, &"press")
	assert_eq(recovered.card_results[0].grade, &"perfect")


func test_rest_completes_cleanly_or_fails_on_any_press() -> void:
	var clean := make_judge([&"rest"])
	assert_eq(clean.advance_to(1_000_000).card_results[0].grade, &"perfect")
	var failed := make_judge([&"rest"])
	var pressed := send(failed, 500_000, &"press")
	assert_false(pressed.hit_feedbacks[0].is_valid)
	assert_eq(pressed.card_results[0].failure_reason, &"rest_press")
