extends GutTest

const CastRecognizer = preload("res://scripts/fishing/cast_spell_recognizer.gd")
const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")
const FishingRodScript = preload("res://scripts/fishing/fishing_rod.gd")
const FishingFlowSettingsScript = preload("res://scripts/fishing/fishing_flow_settings.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")


func _rod(cards: Array = [&"tap", &"tap", &"tap", &"tap"]) -> RefCounted:
	return FishingRodScript.create(&"test", cards, [&"tap", &"tap", &"hold", &"rest"],
		[&"tap"], 1.2).value


func _settings() -> RefCounted:
	return FishingFlowSettingsScript.create(
		70_000, 140_000, 180_000, 0, 0, 2_000_000, 2, 1_000_000,
		100.0, 20.0, 10.0, 12.0,
		{&"perfect": 1.0, &"good": 0.8, &"miss": 0.4}
	).value


func _recognizer(cards: Array = [&"tap", &"tap", &"tap", &"tap"]) -> RefCounted:
	var grid: RefCounted = FishingBeatGridScript.create_aligned(0, 60, 20).value
	var recognizer: RefCounted = CastRecognizer.new(_rod(cards), _settings(), grid)
	assert_true(recognizer.start(0).ok)
	return recognizer


func _edge(recognizer: RefCounted, at_us: int, edge: StringName) -> Dictionary:
	return recognizer.queue_input(RhythmInputEvent.new(at_us, edge))


func _tap(recognizer: RefCounted, at_us: int) -> void:
	assert_true(_edge(recognizer, at_us, &"press").ok)
	assert_true(_edge(recognizer, at_us + 10_000, &"release").ok)


func test_spell_can_start_hidden_and_reveal_after_two_world_beats_at_current_progress() -> void:
	var recognizer := _recognizer()
	assert_false(recognizer.snapshot(0).visible)
	_tap(recognizer, 0)
	var first: Dictionary = recognizer.advance_to(1_000_000)
	assert_false(first.matched)
	assert_eq(first.progress_index, 1)
	assert_false(recognizer.snapshot(1_999_999).visible)
	var revealed: Dictionary = recognizer.snapshot(2_000_000)
	assert_true(revealed.visible)
	assert_eq(revealed.cards, [&"tap", &"tap", &"tap", &"tap"])
	assert_eq(revealed.progress_index, 1)
	assert_eq(revealed.absolute_beat, 22)


func test_miss_resets_progress_without_resetting_grid_and_retry_starts_next_beat() -> void:
	var recognizer := _recognizer()
	_tap(recognizer, 0)
	assert_eq(recognizer.advance_to(1_000_000).progress_index, 1)
	var missed: Dictionary = recognizer.advance_to(1_200_000)
	assert_true(missed.reset)
	assert_eq(missed.progress_index, 0)
	assert_eq(recognizer.snapshot(1_200_000).retry_boundary_us, 2_000_000)
	assert_false(_edge(recognizer, 1_500_000, &"press").accepted)
	for beat in range(2, 6):
		_tap(recognizer, beat * 1_000_000)
	var matched: Dictionary = recognizer.advance_to(6_000_000)
	assert_true(matched.matched)
	assert_eq(matched.match_time_us, 6_000_000)
	assert_eq(matched.absolute_beat, 26)
	assert_eq(matched.segment_result.cards.size(), 4)
	for card in matched.segment_result.cards:
		assert_ne(card.grade, &"miss")


func test_good_and_perfect_are_accepted_but_cancel_closes_the_session() -> void:
	var recognizer := _recognizer()
	for beat in 4:
		var offset := 100_000 if beat == 1 else 0
		_tap(recognizer, beat * 1_000_000 + offset)
	var matched: Dictionary = recognizer.advance_to(4_000_000)
	assert_true(matched.matched)
	assert_eq(matched.segment_result.cards[1].grade, &"good")
	var cancelled := _recognizer()
	cancelled.cancel()
	assert_false(_edge(cancelled, 0, &"press").accepted)
	assert_eq(cancelled.snapshot(0).state, &"cancelled")


func test_cast_spell_accepts_rapid_count_double_and_triple() -> void:
	var recognizer := _recognizer([&"double", &"triple", &"tap", &"rest"])
	for event in [
		[0, &"press"], [10_000, &"release"], [20_000, &"press"], [30_000, &"release"],
		[1_000_000, &"press"], [1_010_000, &"release"],
		[1_020_000, &"press"], [1_030_000, &"release"],
		[1_040_000, &"press"], [1_050_000, &"release"],
		[2_000_000, &"press"], [2_010_000, &"release"],
	]:
		assert_true(_edge(recognizer, event[0], event[1]).ok)
	var matched: Dictionary = recognizer.advance_to(4_000_000)
	assert_true(matched.matched)
	assert_eq(matched.progress_index, 4)
	if matched.matched:
		var grades: Array = []
		for card in matched.segment_result.cards:
			grades.append(card.grade)
		assert_eq(grades, [&"perfect", &"perfect", &"perfect", &"perfect"])


func test_first_press_snaps_symmetrically_to_the_nearest_world_beat() -> void:
	for values in [[930_000, &"perfect"], [1_070_000, &"perfect"],
			[860_000, &"good"], [1_140_000, &"good"]]:
		var recognizer := _recognizer()
		assert_true(_edge(recognizer, values[0], &"press").accepted)
		assert_true(_edge(recognizer, values[0] + 5_000, &"release").accepted)
		var advanced: Dictionary = recognizer.advance_to(values[0] + 5_000)
		assert_eq(advanced.progress_index, 1)
		assert_eq(advanced.card_results.size(), 1)
		if not advanced.card_results.is_empty():
			assert_eq(advanced.card_results[0].grade, values[1])
		assert_eq(recognizer.snapshot(values[0] + 5_000).attempt_start_us, 1_000_000)


func test_first_press_outside_nearest_window_is_ignored() -> void:
	var recognizer := _recognizer()
	var ignored: Dictionary = _edge(recognizer, 500_000, &"press")
	assert_true(ignored.ok)
	assert_false(ignored.accepted)
	assert_false(recognizer.snapshot(500_000).attempt_active)
	assert_eq(recognizer.snapshot(500_000).progress_index, 0)


func test_retry_accepts_an_early_press_for_the_next_eligible_boundary() -> void:
	var recognizer := _recognizer()
	_tap(recognizer, 0)
	recognizer.advance_to(1_000_000)
	var missed: Dictionary = recognizer.advance_to(1_140_001)
	assert_true(missed.reset)
	assert_eq(recognizer.snapshot(1_140_001).retry_boundary_us, 2_000_000)
	assert_true(_edge(recognizer, 1_860_000, &"press").accepted)
	assert_true(_edge(recognizer, 1_865_000, &"release").accepted)
	var retried: Dictionary = recognizer.advance_to(1_865_000)
	assert_eq(retried.progress_index, 1)
	assert_eq(recognizer.snapshot(1_865_000).attempt_start_us, 2_000_000)
