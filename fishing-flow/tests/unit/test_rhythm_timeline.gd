extends GutTest

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")
const RhythmTimeline = preload("res://scripts/rhythm/rhythm_timeline.gd")
const RhythmResultStore = preload("res://scripts/rhythm/rhythm_result_store.gd")


func make_segment(bpm: int, cards: Array[StringName]) -> RefCounted:
	var built := RhythmSegment.create(bpm, cards, 50_000, 100_000, 150_000, 2, 0)
	assert_true(built.ok)
	return built.value


func test_triple_targets_scale_and_round_at_60_and_120_bpm() -> void:
	var at_60 := RhythmTimeline.build(make_segment(60, [&"triple"]))
	var at_120 := RhythmTimeline.build(make_segment(120, [&"triple"]))
	assert_eq(at_60.beat_us, 1_000_000)
	assert_eq(at_60.cards[0].press_targets_us, [0, 333_333, 666_667])
	assert_eq(at_120.beat_us, 500_000)
	assert_eq(at_120.cards[0].press_targets_us, [0, 166_667, 333_333])


func test_triple_targets_include_segment_start_and_beat_position() -> void:
	var timeline := RhythmTimeline.build(
		make_segment(120, [&"rest", &"rest", &"triple"]), 200_000
	)
	assert_eq(timeline.cards[2].press_targets_us, [1_200_000, 1_366_667, 1_533_333])
	assert_eq(timeline.end_us, 1_700_000)


func test_all_five_card_shapes_are_generated() -> void:
	var timeline := RhythmTimeline.build(
		make_segment(60, [&"rest", &"tap", &"double", &"triple", &"hold"])
	)
	assert_eq(timeline.cards[0].press_targets_us, [])
	assert_eq(timeline.cards[1].press_targets_us, [1_000_000])
	assert_eq(timeline.cards[2].press_targets_us, [2_000_000, 2_500_000])
	assert_eq(timeline.cards[3].press_targets_us, [3_000_000, 3_333_333, 3_666_667])
	assert_eq(timeline.cards[4].press_targets_us, [4_000_000])
	assert_eq(timeline.cards[4].release_targets_us, [5_000_000])


func test_invalid_segment_fields_return_localizable_errors() -> void:
	var cases: Array[Array] = [
		[0, [&"tap"], 50_000, 100_000, 150_000, 2, &"invalid_bpm"],
		[60, [], 50_000, 100_000, 150_000, 2, &"empty_cards"],
		[60, [&"roll"], 50_000, 100_000, 150_000, 2, &"unknown_card"],
		[60, [&"tap"], -1, 100_000, 150_000, 2, &"negative_window"],
		[60, [&"tap"], 100_001, 100_000, 150_000, 2, &"perfect_exceeds_good"],
		[60, [&"tap"], 50_000, 100_000, 0, 2, &"invalid_short_click"],
		[60, [&"tap"], 50_000, 100_000, 150_000, -1, &"negative_count_in"],
	]
	for values in cases:
		var built := RhythmSegment.create(
			values[0], values[1], values[2], values[3], values[4], values[5], 0
		)
		assert_false(built.ok)
		assert_eq(built.error, values[6])


func test_result_store_freezes_order_and_returns_deep_copies() -> void:
	var store := RhythmResultStore.new()
	assert_true(store.append_card({"card_index": 0, "grade": &"perfect"}).ok)
	assert_true(store.append_card({"card_index": 1, "grade": &"good"}).ok)
	store.freeze()
	var first := store.snapshot()
	first.cards[0].grade = &"miss"
	assert_eq(store.snapshot().cards[0].grade, &"perfect")
	assert_eq([store.snapshot().cards[0].card_index, store.snapshot().cards[1].card_index], [0, 1])
	assert_eq(store.append_card({"card_index": 2}).error, &"result_frozen")
