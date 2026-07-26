extends GutTest

const FishingFlowSettingsDefinition = preload("res://scripts/fishing/fishing_flow_settings.gd")
const FishingRodDefinition = preload("res://scripts/fishing/fishing_rod.gd")
const ReelSpellRecognizer = preload("res://scripts/fishing/reel_spell_recognizer.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")


func make_recognizer(count_in_beats: int = 2) -> RefCounted:
	var rod := FishingRodDefinition.create(
		&"steady", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap", &"hold"], 1.5
	)
	var settings := FishingFlowSettingsDefinition.create(
		50_000, 100_000, 150_000, count_in_beats, 0, 2_000_000, 2,
		750_000, 100.0, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}
	)
	assert_true(rod.ok)
	assert_true(settings.ok)
	return ReelSpellRecognizer.new(rod.value, 60, settings.value)


func queue_edge(recognizer: RefCounted, at_us: int, edge: StringName) -> Dictionary:
	return recognizer.queue_input(RhythmInputEvent.new(at_us, edge))


func queue_stable_reel(recognizer: RefCounted, start_us: int) -> void:
	for event in [
		[0, &"press"], [10_000, &"release"],
		[1_000_000, &"press"], [1_010_000, &"release"],
		[2_000_000, &"press"], [3_000_000, &"release"],
	]:
		assert_true(queue_edge(recognizer, start_us + event[0], event[1]).ok)


func assert_advance_contract(result: Dictionary) -> void:
	assert_eq(result, {
		"ok": true,
		"matched": result.matched,
		"match_time_us": result.match_time_us,
	})


func test_full_spell_matches_from_beat_zero() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	queue_stable_reel(recognizer, 0)
	var result: Dictionary = recognizer.advance_to(4_000_000)
	assert_advance_contract(result)
	assert_true(result.matched)
	assert_eq(result.match_time_us, 4_000_000)


func test_full_spell_matches_from_beat_two() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	queue_stable_reel(recognizer, 2_000_000)
	var result: Dictionary = recognizer.advance_to(6_000_000)
	assert_true(result.matched)
	assert_eq(result.match_time_us, 6_000_000)


func test_reel_spell_accepts_rapid_count_double_and_triple() -> void:
	var rod := FishingRodDefinition.create(
		&"rapid", [&"tap", &"tap", &"tap", &"tap"],
		[&"double", &"triple", &"tap", &"rest"], [&"tap"], 1.0
	)
	var settings := FishingFlowSettingsDefinition.create(
		50_000, 100_000, 150_000, 0, 0, 2_000_000, 2,
		750_000, 100.0, 10.0, 5.0, 5.0,
		{&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}
	)
	var recognizer := ReelSpellRecognizer.new(rod.value, 60, settings.value)
	assert_true(recognizer.start(0).ok)
	for event in [
		[0, &"press"], [10_000, &"release"], [20_000, &"press"], [30_000, &"release"],
		[1_000_000, &"press"], [1_010_000, &"release"],
		[1_020_000, &"press"], [1_030_000, &"release"],
		[1_040_000, &"press"], [1_050_000, &"release"],
		[2_000_000, &"press"], [2_010_000, &"release"],
	]:
		assert_true(queue_edge(recognizer, event[0], event[1]).ok)
	assert_eq(recognizer.advance_to(4_000_000),
		{"ok": true, "matched": true, "match_time_us": 4_000_000})


func test_prefix_is_harmless_and_final_match_reports_once() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	assert_true(queue_edge(recognizer, 0, &"press").ok)
	assert_true(queue_edge(recognizer, 10_000, &"release").ok)
	assert_false(recognizer.advance_to(1_000_000).matched)
	queue_stable_reel(recognizer, 2_000_000)
	var matched: Dictionary = recognizer.advance_to(6_000_000)
	assert_true(matched.matched)
	assert_eq(matched.match_time_us, 6_000_000)
	assert_eq(recognizer.advance_to(9_000_000), {"ok": true, "matched": false, "match_time_us": -1})


func test_final_hold_accepts_release_on_scheduled_boundary() -> void:
	var rod := FishingRodDefinition.create(
		&"hold_end", [&"tap", &"tap", &"hold", &"rest"],
		[&"tap", &"tap", &"rest", &"hold"], [&"tap"], 1.0
	)
	var settings := FishingFlowSettingsDefinition.create(
		50_000, 100_000, 150_000, 0, 0, 2_000_000, 2,
		750_000, 100.0, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}
	)
	var recognizer := ReelSpellRecognizer.new(rod.value, 60, settings.value)
	assert_true(recognizer.start(0).ok)
	for event in [[0, &"press"], [10_000, &"release"], [1_000_000, &"press"], [1_010_000, &"release"], [3_000_000, &"press"], [4_000_000, &"release"]]:
		assert_true(queue_edge(recognizer, event[0], event[1]).ok)
	var result: Dictionary = recognizer.advance_to(4_000_000)
	assert_true(result.matched)
	assert_eq(result.match_time_us, 4_000_000)


func test_pause_freezes_windows_and_resume_count_in_blocks_grid() -> void:
	var recognizer := make_recognizer(2)
	assert_true(recognizer.start(0).ok)
	assert_true(queue_edge(recognizer, 0, &"press").ok)
	assert_true(queue_edge(recognizer, 10_000, &"release").ok)
	assert_false(recognizer.advance_to(10_000).matched)
	assert_true(recognizer.pause(10_000, true).ok)
	assert_false(queue_edge(recognizer, 2_000_000, &"press").accepted)
	assert_false(recognizer.advance_to(2_000_000).matched)
	assert_true(recognizer.resume(2_000_000, true).ok)
	assert_false(queue_edge(recognizer, 3_000_000, &"press").accepted)
	assert_false(recognizer.advance_to(4_000_000).matched)
	assert_true(queue_edge(recognizer, 5_000_000, &"press").accepted)


func test_default_resume_blocks_grid_for_the_configured_count_in() -> void:
	var recognizer := make_recognizer(2)
	assert_true(recognizer.start(0).ok)
	assert_true(recognizer.pause(0).ok)
	assert_true(recognizer.resume(2_000_000).ok)
	assert_false(queue_edge(recognizer, 3_000_000, &"press").accepted)
	assert_false(recognizer.advance_to(4_000_000).matched)
	assert_true(queue_edge(recognizer, 5_000_000, &"press").accepted)


func test_stop_closes_recall_and_inactive_queue_is_harmless() -> void:
	var recognizer := make_recognizer()
	assert_false(queue_edge(recognizer, 0, &"press").accepted)
	assert_true(recognizer.start(0).ok)
	recognizer.stop()
	assert_false(queue_edge(recognizer, 0, &"press").accepted)
	assert_eq(recognizer.advance_to(9_000_000), {"ok": true, "matched": false, "match_time_us": -1})


func test_lifecycle_and_input_errors_match_core_contract() -> void:
	var recognizer := make_recognizer()
	assert_eq(recognizer.advance_to(0), {"ok": false, "error": &"not_started"})
	assert_true(recognizer.start(5).ok)
	assert_eq(recognizer.start(5), {"ok": false, "error": &"already_started"})
	assert_eq(recognizer.pause(4), {"ok": false, "error": &"time_reversed"})
	assert_eq(recognizer.resume(5), {"ok": false, "error": &"not_paused"})
	assert_true(recognizer.advance_to(5).ok)
	assert_eq(queue_edge(recognizer, 4, &"press"), {"ok": false, "error": &"input_before_advance"})
	assert_eq(queue_edge(recognizer, 6, &"invalid"), {"ok": false, "error": &"unknown_edge"})


func test_long_running_prefixes_remain_bounded_and_can_still_match() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	assert_false(recognizer.advance_to(100_000_000).matched)
	queue_stable_reel(recognizer, 100_000_000)
	var result: Dictionary = recognizer.advance_to(104_000_000)
	assert_true(result.matched)
	assert_eq(result.match_time_us, 104_000_000)


func test_far_future_input_keeps_live_candidates_bounded_before_advance() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	assert_true(queue_edge(recognizer, 100_000_000, &"press").ok)
	assert_lte(recognizer._candidate_count_for_test(), 4)


func test_future_final_hold_edges_do_not_match_before_their_time() -> void:
	var rod := FishingRodDefinition.create(
		&"hold_end", [&"tap", &"tap", &"hold", &"rest"],
		[&"tap", &"tap", &"rest", &"hold"], [&"tap"], 1.0
	)
	var settings := FishingFlowSettingsDefinition.create(
		50_000, 100_000, 150_000, 0, 0, 2_000_000, 2,
		750_000, 100.0, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}
	)
	var recognizer := ReelSpellRecognizer.new(rod.value, 60, settings.value)
	assert_true(recognizer.start(0).ok)
	for event in [[0, &"press"], [10_000, &"release"], [1_000_000, &"press"], [1_010_000, &"release"], [3_000_000, &"press"], [4_000_000, &"release"]]:
		assert_true(queue_edge(recognizer, event[0], event[1]).ok)
	assert_eq(recognizer.advance_to(1_000_000), {"ok": true, "matched": false, "match_time_us": -1})
	assert_eq(recognizer.advance_to(4_000_000), {"ok": true, "matched": true, "match_time_us": 4_000_000})


func test_future_inputs_allow_segmented_advances_without_time_reversal() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	queue_stable_reel(recognizer, 2_000_000)
	for now_us in [500_000, 1_000_000, 2_000_000, 3_000_000, 4_000_000, 6_000_000]:
		assert_true(recognizer.advance_to(now_us).ok)


func test_pause_returns_a_match_produced_at_its_timestamp() -> void:
	var recognizer := make_recognizer()
	assert_true(recognizer.start(0).ok)
	queue_stable_reel(recognizer, 0)
	assert_eq(recognizer.pause(4_000_000), {"ok": true, "matched": true, "match_time_us": 4_000_000})


func test_final_hold_matches_at_boundary_while_still_pressed() -> void:
	var rod := FishingRodDefinition.create(
		&"all_hold", [&"tap", &"tap", &"tap", &"tap"],
		[&"hold", &"hold", &"hold", &"hold"], [&"hold"], 1.0
	)
	var settings := FishingFlowSettingsDefinition.create(
		50_000, 100_000, 150_000, 0, 0, 2_000_000, 2,
		750_000, 100.0, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}
	)
	var recognizer := ReelSpellRecognizer.new(rod.value, 60, settings.value)
	assert_true(recognizer.start(0).ok)
	for event in [[0, &"press"], [1_000_000, &"release"], [1_000_000, &"press"], [2_000_000, &"release"], [2_000_000, &"press"], [3_000_000, &"release"], [3_000_000, &"press"]]:
		assert_true(queue_edge(recognizer, event[0], event[1]).ok)
	assert_eq(recognizer.advance_to(4_000_000), {"ok": true, "matched": true, "match_time_us": 4_000_000})
	assert_false(queue_edge(recognizer, 4_050_000, &"release").accepted)
