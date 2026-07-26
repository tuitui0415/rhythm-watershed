extends GutTest

const FishingFlowScript = preload("res://scripts/fishing/fishing_flow.gd")
const FishDefinitionScript = preload("res://scripts/fishing/fish_definition.gd")
const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")
const FishingFlowSettingsScript = preload("res://scripts/fishing/fishing_flow_settings.gd")
const FishingRodScript = preload("res://scripts/fishing/fishing_rod.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")

const TRANSITION_US := 2_000_000
const CAST_START_US := TRANSITION_US
const WAIT_START_US := 8_000_000
const WAIT_END_US := 12_000_000


func fish(id: StringName = &"carp") -> RefCounted:
	var built := FishDefinitionScript.create(id, 1.0, 0.0, Vector2(10.0, 20.0), Vector2(1.0, 3.0),
		Vector2(2.0, 4.0), 10, Vector2i(1, 3), [&"rest", &"tap"], [&"double", &"triple", &"hold"])
	assert_true(built.ok)
	return built.value


func catalog() -> Dictionary:
	return {&"carp": fish()}


func environment(
		max_wait_us: int = 8_000_000,
		waiting_card: StringName = &"tap",
		beats_per_segment: int = 4,
		min_wait_us: int = 0,
		perfect_bonus_beats: int = 0
) -> RefCounted:
	var built := FishingEnvironmentScript.create(&"lake", 60, beats_per_segment, waiting_card,
		min_wait_us, max_wait_us, perfect_bonus_beats, 0.0, 0.0, 0.0,
		{&"carp": 1.0})
	assert_true(built.ok)
	return built.value


func steady_rod() -> RefCounted:
	var built := FishingRodScript.create(&"steady", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap"], 1.5)
	assert_true(built.ok)
	return built.value


func settings(latency_offset_us: int = 0, transition_beats: int = 2) -> RefCounted:
	var built := FishingFlowSettingsScript.create(50_000, 100_000, 150_000, 0, latency_offset_us, 2_000_000, transition_beats,
		750_000, 100.0, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5})
	assert_true(built.ok)
	return built.value


func make_flow() -> RefCounted:
	return FishingFlowScript.new(settings(), catalog())


func sorted_keys(value: Dictionary) -> Array:
	var keys := value.keys()
	keys.sort()
	return keys


func edge(flow: RefCounted, at_us: int, input_edge: StringName) -> Dictionary:
	return flow.queue_input(RhythmInputEvent.new(at_us, input_edge))


func advance_transition(flow: RefCounted) -> Dictionary:
	return flow.advance_to(TRANSITION_US)


func queue_perfect_cast(flow: RefCounted) -> void:
	queue_perfect_cast_at(flow, CAST_START_US)


func queue_perfect_cast_at(flow: RefCounted, start_us: int) -> void:
	for event in [
		[start_us, &"press"], [start_us + 1_000_000, &"release"],
		[start_us + 2_000_000, &"press"], [start_us + 2_010_000, &"release"],
		[start_us + 3_000_000, &"press"], [start_us + 3_010_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})


func queue_perfect_reel(flow: RefCounted, start_us: int) -> void:
	for event in [
		[0, &"press"], [10_000, &"release"],
		[1_000_000, &"press"], [1_010_000, &"release"],
		[2_000_000, &"press"], [3_000_000, &"release"],
	]:
		assert_eq(edge(flow, start_us + event[0], event[1]), {"ok": true, "accepted": true})


func enter_waiting(flow: RefCounted, env: RefCounted = null, rod: RefCounted = null) -> Dictionary:
	assert_true(flow.begin(0, environment() if env == null else env, steady_rod() if rod == null else rod, 42).ok)
	advance_transition(flow)
	queue_perfect_cast(flow)
	flow.advance_to(CAST_START_US + 4_000_000)
	var result: Dictionary = flow.advance_to(WAIT_START_US)
	assert_eq(flow.get_state(), &"waiting")
	return result


func enter_waiting_on_grid(flow: RefCounted) -> void:
	enter_waiting(flow, environment(0))


func external_cast_result() -> Dictionary:
	return {"cards": [
		{"grade": &"perfect"}, {"grade": &"perfect"},
		{"grade": &"perfect"}, {"grade": &"good"},
	]}


func queue_perfect_tap_row(flow: RefCounted, start_us: int) -> void:
	for index in 4:
		assert_eq(edge(flow, start_us + index * 1_000_000, &"press"), {"ok": true, "accepted": true})
		assert_eq(edge(flow, start_us + index * 1_000_000 + 10_000, &"release"), {"ok": true, "accepted": true})


func test_invalid_configuration_remains_ready_and_queues_one_rejection() -> void:
	var flow := FishingFlowScript.new(settings(), {})
	assert_eq(flow.begin(0, environment(), steady_rod(), 42), {"ok": false, "error": &"empty_fish_pool"})
	assert_eq(flow.get_state(), &"boat_ready")
	assert_eq(flow.advance_to(0), {
		"ok": true, "state": &"boat_ready",
		"events": [{"type": &"configuration_rejected", "error": &"empty_fish_pool"}],
		"rhythm": {}, "catch_result": {},
	})


func test_external_cast_handoff_starts_waiting_on_same_absolute_world_beat() -> void:
	var flow := make_flow()
	var grid: RefCounted = FishingBeatGridScript.create_aligned(10_000_000, 60, 100).value
	assert_true(flow.begin_after_cast(10_000_000, environment(), steady_rod(), 42,
		external_cast_result(), grid).ok)
	assert_eq(flow.get_state(), &"waiting")
	assert_eq(flow.timing_snapshot(10_000_000), {
		"ok": true, "state": &"waiting", "bpm": 60, "beat_us": 1_000_000,
		"absolute_beat": 100, "beat_progress": 0.0, "is_boundary": true,
		"segment_start_beat": 100, "card_index": 0,
		"cards": [&"tap", &"tap", &"tap", &"tap"],
	})
	var begun: Dictionary = flow.advance_to(10_000_000)
	assert_eq(begun.events, [
		{"type": &"environment_locked", "environment_id": &"lake", "rod_id": &"steady", "seed": 42},
		{"type": &"cast_landed", "distance": &"far"},
	])
	assert_eq(edge(flow, 10_000_000, &"press"), {"ok": true, "accepted": true})


func test_external_cast_recall_wins_at_immediate_struggle_cutoff() -> void:
	var flow := make_flow()
	var grid: RefCounted = FishingBeatGridScript.create_aligned(10_000_000, 60, 100).value
	assert_true(flow.begin_after_cast(10_000_000, environment(4_000_000), steady_rod(), 42,
		external_cast_result(), grid).ok)
	queue_perfect_reel(flow, 10_000_000)
	var cutoff: Dictionary = flow.advance_to(14_000_000)
	assert_eq(flow.get_state(), &"boat_ready")
	assert_true(cutoff.events.any(func(event: Dictionary) -> bool:
		return event.type == &"line_recalled"))


func test_unreasonable_environment_bpm_is_rejected_before_attempt_and_queues_once() -> void:
	var too_fast: RefCounted = environment()
	too_fast.bpm = 301
	var flow := make_flow()
	assert_eq(flow.begin(0, too_fast, steady_rod(), 42), {"ok": false, "error": &"invalid_bpm"})
	assert_eq(flow.get_state(), &"boat_ready")
	assert_eq(flow.advance_to(0).events, [{"type": &"configuration_rejected", "error": &"invalid_bpm"}])
	assert_eq(flow.advance_to(0).events, [])


func test_begin_locks_copied_values_and_sets_cast_transition() -> void:
	var source_catalog := catalog()
	var env := environment()
	var rod := steady_rod()
	var flow := FishingFlowScript.new(settings(), source_catalog)
	assert_eq(flow.begin(0, env, rod, 42), {"ok": true})
	assert_eq(flow.get_state(), &"transition_to_cast")
	assert_eq(flow.public_snapshot(), {
		"state": &"transition_to_cast", "player_stamina_ratio": 1.0, "fish_stamina_ratio": 0.0,
		"environment_id": &"lake", "rod_id": &"steady", "cast_distance": &"",
		"waiting_progress_us": 0, "current_cards": [], "fish_id": &"",
	})
	source_catalog[&"carp"].id = &"changed"
	env.id = &"changed"
	rod.id = &"changed"
	assert_eq(flow.public_snapshot().environment_id, &"lake")
	assert_eq(flow.public_snapshot().rod_id, &"steady")
	assert_eq(flow.begin(1, environment(), steady_rod(), 99), {"ok": false, "error": &"already_active"})


func test_transition_input_is_harmless_and_transition_endpoint_starts_cast() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(edge(flow, 0, &"press"), {"ok": true, "accepted": false})
	var entered := advance_transition(flow)
	assert_eq(flow.get_state(), &"casting")
	assert_eq(entered.rhythm, {
		"ok": true, "hit_feedbacks": [], "card_results": [], "count_in_ticks": [],
		"segment_result": {},
	})


func test_perfect_cast_is_far_and_wait_rows_repeat_only_environment_card() -> void:
	var flow := make_flow()
	enter_waiting(flow, environment(8_000_000, &"tap", 4, 7_000_000, 1))
	assert_eq(flow.public_snapshot().cast_distance, &"far")
	assert_eq(flow.public_snapshot().current_cards, [&"tap", &"tap", &"tap", &"tap"])
	for index in 4:
		assert_eq(edge(flow, WAIT_START_US + index * 1_000_000, &"press"), {"ok": true, "accepted": true})
		assert_eq(edge(flow, WAIT_START_US + index * 1_000_000 + 10_000, &"release"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(WAIT_END_US).events, [{
		"type": &"waiting_progressed",
		"effective_wait_us": 8_000_000,
		"min_wait_us": 7_000_000,
		"max_wait_us": 8_000_000,
	}])
	assert_eq(flow.public_snapshot().current_cards, [&"tap", &"tap", &"tap", &"tap"])
	assert_eq(flow.public_snapshot().waiting_progress_us, 4_000_000)


func test_waiting_progress_precedes_bite_and_hidden_fish_stays_private() -> void:
	var flow := make_flow()
	enter_waiting(flow, environment(4_000_000))
	var ended: Dictionary = flow.advance_to(WAIT_END_US)
	assert_eq(ended.events, [
		{"type": &"waiting_progressed", "effective_wait_us": 4_000_000, "min_wait_us": 0, "max_wait_us": 4_000_000},
		{"type": &"fish_bite"},
	])
	assert_eq(flow.get_state(), &"transition_to_struggle")
	assert_eq(flow.public_snapshot().fish_id, &"")
	assert_eq(flow.public_snapshot().fish_stamina_ratio, 1.0)


func test_full_reel_during_wait_recalls_once_without_catch() -> void:
	var flow := make_flow()
	enter_waiting(flow)
	queue_perfect_reel(flow, WAIT_START_US)
	var ended: Dictionary = flow.advance_to(WAIT_START_US + 4_000_000)
	assert_eq(ended, {
		"ok": true, "state": &"boat_ready",
		"events": [{"type": &"line_recalled", "outcome": &"recalled"}], "rhythm": ended.rhythm,
		"catch_result": {},
	})
	assert_eq(flow.public_snapshot(), {
		"state": &"boat_ready", "player_stamina_ratio": 0.0, "fish_stamina_ratio": 0.0,
		"environment_id": &"", "rod_id": &"", "cast_distance": &"",
		"waiting_progress_us": 0, "current_cards": [], "fish_id": &"",
	})


func test_future_reel_batch_crossing_cast_completion_reaches_new_recognizer() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	advance_transition(flow)
	for event in [
		[2_000_000, &"press"], [3_000_000, &"release"],
		[4_000_000, &"press"], [4_010_000, &"release"],
		[5_000_000, &"press"], [5_010_000, &"release"],
		[6_000_001, &"press"], [6_010_001, &"release"],
		[7_000_001, &"press"], [7_010_001, &"release"],
		[8_000_001, &"press"], [9_000_001, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})
	var ended: Dictionary = flow.advance_to(10_000_001)
	assert_eq(ended.state, &"boat_ready")
	assert_eq(ended.events.back(), {"type": &"line_recalled", "outcome": &"recalled"})


func test_reel_edges_during_wait_transition_continue_to_recall_without_reaching_wait_core() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	advance_transition(flow)
	queue_perfect_cast(flow)
	assert_eq(flow.advance_to(CAST_START_US + 4_000_000).state, &"transition_to_wait")
	for event in [
		[6_000_000, &"press"], [6_010_000, &"release"],
		[7_000_000, &"press"], [7_010_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})
		assert_eq(flow.advance_to(event[0]).state, &"transition_to_wait")
		assert_null(flow._core)
	assert_eq(edge(flow, 8_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(8_000_000).state, &"waiting")
	assert_not_null(flow._core)
	assert_eq(edge(flow, 9_000_000, &"release"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(9_000_000).state, &"waiting")
	var ended: Dictionary = flow.advance_to(10_000_000)
	assert_eq(ended.state, &"boat_ready")
	assert_eq(ended.events, [{"type": &"line_recalled", "outcome": &"recalled"}])
	assert_eq(ended.catch_result, {})


func test_future_wait_row_batch_crossing_wait_entry_is_judged_by_wait_core() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	advance_transition(flow)
	queue_perfect_cast(flow)
	assert_eq(flow.advance_to(6_000_000).state, &"transition_to_wait")
	for event in [
		[WAIT_START_US, &"press"], [WAIT_START_US + 10_000, &"release"],
		[WAIT_START_US + 1_000_000, &"press"], [WAIT_START_US + 1_010_000, &"release"],
		[WAIT_START_US + 2_000_000, &"press"], [WAIT_START_US + 2_010_000, &"release"],
		[WAIT_START_US + 3_000_000, &"press"], [WAIT_START_US + 3_010_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})
	var ended: Dictionary = flow.advance_to(12_000_000)
	assert_eq(ended.events, [{"type": &"waiting_progressed", "effective_wait_us": 4_000_000, "min_wait_us": 0, "max_wait_us": 8_000_000}])
	assert_eq(flow.public_snapshot().waiting_progress_us, 4_000_000)


func test_partial_reel_is_harmless_but_reel_at_struggle_cutoff_wins() -> void:
	var flow := make_flow()
	enter_waiting(flow)
	assert_eq(edge(flow, WAIT_START_US, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, WAIT_START_US + 10_000, &"release"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(WAIT_START_US + 10_000).state, &"waiting")
	queue_perfect_reel(flow, WAIT_START_US + 2_000_000)
	var ended: Dictionary = flow.advance_to(WAIT_END_US + TRANSITION_US)
	assert_eq(ended.state, &"boat_ready")
	assert_eq(ended.events.back(), {"type": &"line_recalled", "outcome": &"recalled"})
	assert_false(ended.events.any(func(event): return event.type == &"fish_bite"))


func test_realtime_reel_edges_after_bite_recall_before_cutoff() -> void:
	var flow := FishingFlowScript.new(settings(0, 3), catalog())
	const LONG_CAST_START_US := 3_000_000
	const LONG_WAIT_START_US := 10_000_000
	assert_true(flow.begin(0, environment(0, &"tap", 2), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(LONG_CAST_START_US).state, &"casting")
	queue_perfect_cast_at(flow, LONG_CAST_START_US)
	assert_eq(flow.advance_to(LONG_CAST_START_US + 4_000_000).state, &"transition_to_wait")
	assert_eq(flow.advance_to(LONG_WAIT_START_US).state, &"waiting")
	var progressed: Dictionary = {}
	for event in [
		[LONG_WAIT_START_US, &"press"], [LONG_WAIT_START_US + 10_000, &"release"],
		[LONG_WAIT_START_US + 1_000_000, &"press"], [LONG_WAIT_START_US + 1_010_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})
		progressed = flow.advance_to(event[0])
		assert_true(progressed.ok)
	progressed = flow.advance_to(LONG_WAIT_START_US + 2_000_000)
	assert_eq(progressed.events, [
		{"type": &"waiting_progressed", "effective_wait_us": 2_000_000, "min_wait_us": 0, "max_wait_us": 0},
		{"type": &"fish_bite"},
	])
	assert_eq(flow.get_state(), &"transition_to_struggle")
	assert_eq(edge(flow, LONG_WAIT_START_US + 2_000_000, &"press"), {"ok": true, "accepted": true})
	assert_true(flow.advance_to(LONG_WAIT_START_US + 2_000_000).ok)
	assert_eq(edge(flow, LONG_WAIT_START_US + 3_000_000, &"release"), {"ok": true, "accepted": true})
	assert_true(flow.advance_to(LONG_WAIT_START_US + 3_000_000).ok)
	var ended: Dictionary = flow.advance_to(LONG_WAIT_START_US + 4_000_000)
	assert_eq(ended.state, &"boat_ready")
	assert_eq(ended.events.back(), {"type": &"line_recalled", "outcome": &"recalled"})


func test_early_cast_completion_waits_for_grid_and_does_not_reanchor_transition() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	advance_transition(flow)
	queue_perfect_cast(flow)
	assert_eq(flow.advance_to(5_010_000).state, &"casting")
	assert_eq(flow.advance_to(5_999_999).state, &"casting")
	assert_eq(flow.advance_to(6_000_000).state, &"transition_to_wait")
	assert_eq(flow.advance_to(7_999_999).state, &"transition_to_wait")
	assert_eq(flow.advance_to(8_000_000).state, &"waiting")


func test_wait_bite_and_struggle_start_stay_on_original_grid() -> void:
	var flow := make_flow()
	enter_waiting_on_grid(flow)
	queue_perfect_tap_row(flow, 8_000_000)
	assert_eq(flow.advance_to(11_010_000).state, &"waiting")
	assert_eq(flow.advance_to(12_600_000).state, &"transition_to_struggle")
	assert_eq(flow.advance_to(13_999_999).state, &"transition_to_struggle")
	assert_eq(flow.advance_to(14_000_000).state, &"struggling")


func test_large_wait_advance_matches_each_boundary_and_bites_at_max_wait() -> void:
	var env := environment(6_000_000, &"tap", 2)
	var large := make_flow()
	var stepped := make_flow()
	enter_waiting(large, env)
	enter_waiting(stepped, env)
	var expected_events: Array = []
	for boundary_us in [10_000_000, 12_000_000, 14_000_000, 16_000_000]:
		expected_events.append_array(stepped.advance_to(boundary_us).events)
	var advanced: Dictionary = large.advance_to(16_000_000)
	assert_eq(advanced.state, &"struggling")
	assert_eq(advanced.events, expected_events)
	assert_eq(large._context.wait_elapsed_us, 6_000_000)
	assert_eq(large._scheduler._rng.state, stepped._scheduler._rng.state)
	assert_eq(large.advance_to(16_000_000).events, [])


func test_dense_future_input_preflight_keeps_history_and_operation_budget_bounded() -> void:
	var flow := make_flow()
	enter_waiting(flow, environment(100_000_000, &"tap", 1))
	for beat_index in 24:
		var beat_start_us := WAIT_START_US + beat_index * 1_000_000
		assert_eq(edge(flow, beat_start_us, &"press"), {"ok": true, "accepted": true})
		assert_eq(edge(flow, beat_start_us + 10_000, &"release"), {"ok": true, "accepted": true})
	for beat_index in 24:
		var beat_start_us := WAIT_START_US + beat_index * 1_000_000
		assert_true(flow.advance_to(beat_start_us + 10_000).ok)
		var copied_input_budget: Variant = flow.get("_last_preflight_copied_input_count")
		assert_not_null(copied_input_budget,
			"transaction validation must expose its actual copied-input budget")
		if copied_input_budget is int:
			assert_eq(copied_input_budget, 2,
				"one press/release probe must copy exactly its two due edges")
		assert_eq(flow._raw_inputs.size(), (23 - beat_index) * 2,
			"each probe must leave every later future edge on the real flow")
		assert_true(flow.advance_to(beat_start_us + 999_999).ok)
	var flow_properties: Array = flow.get_property_list().map(
		func(property: Dictionary): return property.name
	)
	assert_false(&"_operation_history" in flow_properties,
		"transaction validation must not retain an attempt-wide operation journal")


func test_active_core_late_adjusted_input_propagates_without_advancing_flow() -> void:
	var flow := FishingFlowScript.new(settings(150_000), catalog())
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	advance_transition(flow)
	assert_eq(edge(flow, CAST_START_US, &"press"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(CAST_START_US), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"casting")


func test_transition_endpoint_plus_one_late_input_preserves_last_successful_state() -> void:
	var flow := FishingFlowScript.new(settings(150_000), catalog())
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(0).state, &"transition_to_cast")
	var before: Dictionary = flow.public_snapshot()
	assert_eq(edge(flow, CAST_START_US + 1, &"press"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(CAST_START_US + 1), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"transition_to_cast")
	assert_eq(flow.public_snapshot(), before)
	assert_eq(flow.advance_to(0), {
		"ok": true, "state": &"transition_to_cast", "events": [], "rhythm": {}, "catch_result": {},
	})


func test_transition_probe_advances_to_event_minus_one_without_mutating_flow() -> void:
	var flow := FishingFlowScript.new(settings(200_000), catalog())
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(0).state, &"transition_to_cast")
	assert_eq(edge(flow, 3_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	assert_eq(flow.advance_to(3_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"transition_to_cast")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_null(flow._core)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)


func test_future_input_preflight_crosses_cast_and_wait_without_mutating_flow() -> void:
	var flow := FishingFlowScript.new(settings(200_000), catalog())
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(0).state, &"transition_to_cast")
	assert_eq(edge(flow, 9_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	assert_eq(flow.advance_to(9_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"transition_to_cast")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)
	assert_null(flow._core)
	assert_null(flow._recall)
	assert_null(flow._scheduler)


func test_future_input_preflight_crosses_wait_rows_without_rng_or_event_commit() -> void:
	var flow := FishingFlowScript.new(settings(200_000), catalog())
	assert_true(flow.begin(0, environment(16_000_000), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(CAST_START_US).state, &"casting")
	assert_eq(flow.advance_to(6_000_000).state, &"transition_to_wait")
	assert_eq(flow.advance_to(WAIT_START_US).state, &"waiting")
	assert_eq(edge(flow, 17_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	var before_core: RefCounted = flow._core
	var before_core_last_us: int = before_core._last_external_us
	var before_recall: RefCounted = flow._recall
	var before_recall_last_us: int = before_recall._last_external_us
	var before_scheduler: RefCounted = flow._scheduler
	var before_rng_state: int = before_scheduler._rng.state
	assert_eq(flow.advance_to(17_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"waiting")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)
	assert_eq(flow._core, before_core)
	assert_eq(flow._core._last_external_us, before_core_last_us)
	assert_eq(flow._recall, before_recall)
	assert_eq(flow._recall._last_external_us, before_recall_last_us)
	assert_eq(flow._scheduler, before_scheduler)
	assert_eq(flow._scheduler._rng.state, before_rng_state)


func test_transition_to_wait_future_input_preflight_crosses_multiple_wait_rows() -> void:
	var flow := FishingFlowScript.new(settings(200_000), catalog())
	assert_true(flow.begin(0, environment(16_000_000), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(CAST_START_US).state, &"casting")
	assert_eq(flow.advance_to(6_000_000).state, &"transition_to_wait")
	assert_eq(edge(flow, 17_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	var before_recall: RefCounted = flow._recall
	var before_recall_last_us: int = before_recall._last_external_us
	assert_eq(flow.advance_to(17_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"transition_to_wait")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)
	assert_null(flow._core)
	assert_eq(flow._recall, before_recall)
	assert_eq(flow._recall._last_external_us, before_recall_last_us)
	assert_null(flow._scheduler)


func test_future_input_preflight_crosses_bite_cutoff_to_struggle_without_mutation() -> void:
	var flow := FishingFlowScript.new(settings(200_000), catalog())
	assert_true(flow.begin(0, environment(4_000_000), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(CAST_START_US).state, &"casting")
	assert_eq(flow.advance_to(6_000_000).state, &"transition_to_wait")
	assert_eq(edge(flow, 15_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	var before_recall: RefCounted = flow._recall
	var before_recall_last_us: int = before_recall._last_external_us
	assert_eq(flow.advance_to(15_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"transition_to_wait")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)
	assert_null(flow._core)
	assert_eq(flow._recall, before_recall)
	if flow._recall != null:
		assert_eq(flow._recall._last_external_us, before_recall_last_us)
	assert_null(flow._scheduler)


func test_transition_endpoint_late_input_is_harmless_after_creating_the_core() -> void:
	var flow := FishingFlowScript.new(settings(150_000), catalog())
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(0).state, &"transition_to_cast")
	assert_eq(edge(flow, CAST_START_US, &"press"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(CAST_START_US).state, &"casting")


func test_active_late_input_does_not_advance_core_before_returning_error() -> void:
	var flow := FishingFlowScript.new(settings(150_000), catalog())
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	advance_transition(flow)
	const LAST_SUCCESSFUL_US := CAST_START_US + 10_000
	assert_true(flow.advance_to(LAST_SUCCESSFUL_US).ok)
	var before: Dictionary = flow.public_snapshot()
	assert_eq(flow._core._last_external_us, LAST_SUCCESSFUL_US)
	assert_eq(edge(flow, LAST_SUCCESSFUL_US + 10_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(LAST_SUCCESSFUL_US + 10_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"casting")
	assert_eq(flow.public_snapshot(), before)
	assert_eq(flow._core._last_external_us, LAST_SUCCESSFUL_US)
	assert_true(flow.advance_to(LAST_SUCCESSFUL_US).ok)


func test_reverse_time_rejects_without_clearing_pending_events() -> void:
	var flow := make_flow()
	assert_true(flow.begin(10, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(9), {"ok": false, "error": &"time_reversed"})
	assert_eq(flow.advance_to(10).events, [{"type": &"environment_locked", "environment_id": &"lake", "rod_id": &"steady", "seed": 42}])


func test_successful_advances_have_exact_public_shape_and_snapshots_are_deep_copies() -> void:
	var flow := make_flow()
	assert_eq(flow.timing_snapshot(0), {"ok": false, "error": &"no_active_grid"})
	assert_eq(sorted_keys(flow.public_snapshot()), ["cast_distance", "current_cards", "environment_id", "fish_id", "fish_stamina_ratio", "player_stamina_ratio", "rod_id", "state", "waiting_progress_us"])
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	var result: Dictionary = flow.advance_to(0)
	assert_eq(sorted_keys(result), ["catch_result", "events", "ok", "rhythm", "state"])
	var first: Dictionary = flow.public_snapshot()
	first.current_cards.append(&"changed")
	assert_eq(flow.public_snapshot().current_cards, [])


func test_cast_transition_timing_exposes_deep_copied_upcoming_presentation_metadata() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	var before_cast: Dictionary = flow.timing_snapshot(TRANSITION_US - 1)
	assert_eq(before_cast.state, &"transition_to_cast")
	assert_eq(before_cast.cards, [])
	assert_eq(before_cast.segment_start_beat, -1)
	assert_eq(before_cast.card_index, -1)
	var upcoming_cards: Array = before_cast.get("upcoming_cards", [])
	assert_eq(upcoming_cards, steady_rod().cast_pattern)
	assert_eq(before_cast.get("upcoming_segment_start_beat", -1), 2)
	if upcoming_cards.is_empty():
		return
	upcoming_cards[0] = &"changed"
	assert_eq(flow.timing_snapshot(TRANSITION_US - 1).upcoming_cards, steady_rod().cast_pattern)
	assert_eq(flow.advance_to(TRANSITION_US).state, &"casting")
	var active: Dictionary = flow.timing_snapshot(TRANSITION_US)
	assert_false(active.has("upcoming_cards"))
	assert_false(active.has("upcoming_segment_start_beat"))


func test_active_invalid_raw_input_does_not_mutate_flow_clock_or_state() -> void:
	var flow := make_flow()
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(0).state, &"transition_to_cast")
	assert_eq(edge(flow, 1, &"bad"), {"ok": false, "error": &"unknown_edge"})
	assert_eq(flow.advance_to(0).state, &"transition_to_cast")


func test_pause_and_resume_signatures_are_declared_for_task_six() -> void:
	var flow := make_flow()
	assert_true(flow.has_method("pause"))
	assert_true(flow.has_method("resume"))
