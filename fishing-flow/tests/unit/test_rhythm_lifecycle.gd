extends GutTest

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmCore = preload("res://scripts/rhythm/rhythm_core.gd")

const ADVANCE_RESULT_KEYS := [&"ok", &"hit_feedbacks", &"card_results", &"count_in_ticks", &"segment_result"]


func make_core(cards: Array[StringName], count_in := 2, offset_us := 0) -> RefCounted:
	var built := RhythmSegment.create(60, cards, 50_000, 100_000, 150_000, count_in, offset_us)
	assert_true(built.ok)
	return RhythmCore.new(built.value)


func queue(core: RefCounted, at_us: int, edge: StringName, repeat := false) -> Dictionary:
	return core.queue_input(RhythmInputEvent.new(at_us, edge, repeat))


func assert_successful_advance_contract(result: Dictionary) -> void:
	assert_true(result.ok)
	assert_eq(result.size(), ADVANCE_RESULT_KEYS.size())
	for key in ADVANCE_RESULT_KEYS:
		assert_true(result.has(key))


func test_pause_freezes_windows_and_resume_count_in_ignores_input() -> void:
	var core := make_core([&"tap"])
	assert_true(core.start(0).ok)
	var running: Dictionary = core.advance_to(50_000)
	assert_successful_advance_contract(running)
	assert_eq(running.count_in_ticks, [])
	var paused_at_50_ms: Dictionary = core.pause(50_000)
	assert_successful_advance_contract(paused_at_50_ms)
	var paused: Dictionary = core.advance_to(2_000_000)
	assert_successful_advance_contract(paused)
	assert_true(paused.card_results.is_empty())
	assert_eq(paused.count_in_ticks, [])
	assert_false(queue(core, 2_000_000, &"press").accepted)
	assert_true(core.resume(2_000_000).ok)
	assert_false(queue(core, 2_000_000, &"press").accepted)
	var tick_zero: Dictionary = core.advance_to(2_000_000)
	assert_successful_advance_contract(tick_zero)
	assert_eq(tick_zero.count_in_ticks, [{"index": 0, "at_external_us": 2_000_000, "remaining": 2}])
	var tick_one: Dictionary = core.advance_to(3_000_000)
	assert_successful_advance_contract(tick_one)
	assert_eq(tick_one.count_in_ticks, [{"index": 1, "at_external_us": 3_000_000, "remaining": 1}])
	assert_false(queue(core, 3_000_000, &"press").accepted)
	var endpoint: Dictionary = core.advance_to(4_000_000)
	assert_successful_advance_contract(endpoint)
	assert_true(endpoint.card_results.is_empty())
	assert_eq(endpoint.count_in_ticks, [])
	assert_true(queue(core, 4_000_000, &"press").accepted)
	assert_true(queue(core, 4_010_000, &"release").accepted)
	var completed: Dictionary = core.advance_to(4_010_000)
	assert_successful_advance_contract(completed)
	assert_eq(completed.card_results[0].grade, &"perfect")
	assert_eq(completed.count_in_ticks, [])

	var jumped := make_core([&"tap"])
	assert_true(jumped.start(0).ok)
	var jumped_pause: Dictionary = jumped.pause(0)
	assert_successful_advance_contract(jumped_pause)
	assert_true(jumped.resume(2_000_000).ok)
	var jumped_endpoint: Dictionary = jumped.advance_to(4_000_000)
	assert_successful_advance_contract(jumped_endpoint)
	assert_eq(jumped_endpoint.count_in_ticks, [
		{"index": 0, "at_external_us": 2_000_000, "remaining": 2},
		{"index": 1, "at_external_us": 3_000_000, "remaining": 1},
	])
	assert_true(queue(jumped, 4_000_000, &"press").accepted)

	var feedback_core := make_core([&"tap"], 0)
	assert_true(feedback_core.start(0).ok)
	assert_true(queue(feedback_core, 0, &"press").accepted)
	var feedback_pause: Dictionary = feedback_core.pause(0)
	assert_successful_advance_contract(feedback_pause)
	assert_eq(feedback_pause.get("hit_feedbacks", []).size(), 1)
	assert_eq(feedback_pause.get("card_results", []).size(), 1)


func test_focus_reset_clears_pressed_edge_before_resume() -> void:
	var core := make_core([&"hold"], 0)
	core.start(0)
	queue(core, 0, &"press")
	var initial: Dictionary = core.advance_to(0)
	assert_successful_advance_contract(initial)
	var focus_pause: Dictionary = core.pause(10_000, true)
	assert_successful_advance_contract(focus_pause)
	core.resume(20_000, true)
	assert_true(queue(core, 180_001, &"release").accepted)
	var ignored: Dictionary = core.advance_to(180_001)
	assert_successful_advance_contract(ignored)
	assert_true(ignored.hit_feedbacks.is_empty())
	assert_true(ignored.card_results.is_empty())
	assert_true(queue(core, 200_001, &"press").accepted)
	var duplicate_press: Dictionary = core.advance_to(200_001)
	assert_successful_advance_contract(duplicate_press)
	assert_true(duplicate_press.hit_feedbacks.is_empty())
	assert_true(duplicate_press.card_results.is_empty())
	var completed: Dictionary = core.advance_to(1_110_001)
	assert_successful_advance_contract(completed)
	var observed_results: Array = ignored.card_results + duplicate_press.card_results + completed.card_results
	assert_eq(observed_results.size(), 1)
	assert_eq(observed_results[0].grade, &"miss")
	assert_eq(observed_results[0].failure_reason, &"hold_early_release")


func test_state_and_time_errors_do_not_mutate_the_core() -> void:
	var core := make_core([&"tap"])
	assert_eq(core.get_state(), &"not_started")
	assert_false(queue(core, 0, &"press").accepted)
	assert_true(core.start(0).ok)
	assert_eq(core.get_state(), &"running")
	assert_false(core.advance_to(-1).ok)
	assert_eq(core.get_state(), &"running")
	assert_true(queue(core, 100, &"press").ok)
	var out_of_order := queue(core, 99, &"release")
	assert_false(out_of_order.ok)
	assert_eq(out_of_order.error, &"input_out_of_order")
	assert_eq(core.get_segment_result(), {})


func test_completed_results_are_ordered_copied_and_late_input_safe() -> void:
	var core := make_core([&"rest", &"tap"], 0)
	core.start(0)
	var running: Dictionary = core.advance_to(1_000_000)
	assert_successful_advance_contract(running)
	queue(core, 1_000_000, &"press")
	queue(core, 1_010_000, &"release")
	var completed: Dictionary = core.advance_to(1_010_000)
	assert_successful_advance_contract(completed)
	assert_eq(core.get_state(), &"completed")
	var first: Dictionary = core.get_segment_result()
	assert_eq([first.cards[0].card_index, first.cards[1].card_index], [0, 1])
	first.cards[0].grade = &"miss"
	assert_eq(core.get_segment_result().cards[0].grade, &"perfect")
	var rejected := queue(core, 1_020_000, &"press")
	assert_false(rejected.accepted)
	var frozen: Dictionary = core.advance_to(9_000_000)
	assert_successful_advance_contract(frozen)
	assert_eq(frozen.count_in_ticks, [])
	assert_eq(core.get_segment_result().cards[0].grade, &"perfect")

	var rest_pause := make_core([&"rest"], 0)
	rest_pause.start(0)
	var rest_completed: Dictionary = rest_pause.pause(1_000_000)
	assert_successful_advance_contract(rest_completed)
	assert_eq(rest_completed.get("card_results", []).size(), 1)
	assert_eq(rest_completed.get("card_results", [{}])[0].get("grade", &""), &"perfect")
	assert_eq(rest_pause.get_state(), &"completed")

	var finishing_pause := make_core([&"tap"], 0)
	finishing_pause.start(0)
	queue(finishing_pause, 0, &"press")
	queue(finishing_pause, 10_000, &"release")
	var finishing_result: Dictionary = finishing_pause.pause(10_000)
	assert_successful_advance_contract(finishing_result)
	assert_eq(finishing_pause.get_state(), &"completed")


func test_adjusted_input_cannot_rewrite_a_finalized_card() -> void:
	var core := make_core([&"rest", &"tap"], 0, 200_000)
	core.start(0)
	var running: Dictionary = core.advance_to(1_000_000)
	assert_successful_advance_contract(running)
	var rejected := queue(core, 1_099_999, &"press")
	assert_false(rejected.ok)
	assert_eq(rejected.error, &"late_adjusted_input")
	assert_eq(core.get_segment_result(), {})
	assert_eq(core.get_state(), &"running")
	assert_true(queue(core, 1_200_000, &"press").accepted)
	assert_true(queue(core, 1_210_000, &"release").accepted)
	var recovered: Dictionary = core.advance_to(1_210_000)
	assert_successful_advance_contract(recovered)
	assert_eq(recovered.card_results[0].grade, &"perfect")
	assert_eq(core.get_segment_result().cards.size(), 2)


func test_initial_prebeat_window_accepts_input_without_rewriting_advanced_time() -> void:
	var core := make_core([&"tap"], 0)
	assert_true(core.start(1_000_000).ok)
	var early_press: Dictionary = queue(core, 900_000, &"press")
	assert_true(early_press.ok)
	if not early_press.ok:
		return
	assert_true(early_press.accepted)
	assert_true(queue(core, 910_000, &"release").accepted)
	var completed: Dictionary = core.advance_to(1_000_000)
	assert_successful_advance_contract(completed)
	assert_eq(completed.card_results[0].grade, &"good")
	assert_false(queue(core, 920_000, &"press").accepted)
