extends GutTest

const PATH := "res://scripts/presentation/rhythm_input_audio_scheduler.gd"

func _scheduler() -> RefCounted:
	var script: Variant = load(PATH)
	assert_not_null(script)
	return script.new() if script != null else null

func _message(edge: StringName, card: StringName, at_us: int,
		beat_us: int = 1_000_000) -> Dictionary:
	return {"edge": edge, "card_type": card, "timestamp_us": at_us,
		"beat_duration_us": beat_us}

func test_normal_press_is_one_kick_and_release_is_silent() -> void:
	var value := _scheduler()
	if value == null: return
	assert_eq(value.apply_input(_message(&"press", &"tap", 0)).cues,
		[{"cue_id": &"input_kick", "timestamp_us": 0}])
	assert_eq(value.apply_input(_message(&"release", &"tap", 10_000)).cues, [])

func test_hold_repeats_four_per_beat_and_release_suppresses_exact_tail() -> void:
	var value := _scheduler()
	if value == null: return
	assert_eq(value.apply_input(_message(&"press", &"hold", 100_000)).cues,
		[{"cue_id": &"hold_kick", "timestamp_us": 100_000}])
	assert_eq(value.advance_to(599_999).cues.map(func(c): return c.timestamp_us),
		[350_000])
	assert_eq(value.apply_input(_message(&"release", &"hold", 600_000)).cues, [])
	assert_eq(value.advance_to(2_000_000).cues, [])

func test_all_non_hold_cards_share_one_kick_and_faster_bpm_scales_hold() -> void:
	for card in [&"rest", &"tap", &"double", &"triple"]:
		var value := _scheduler()
		if value == null: return
		assert_eq(value.apply_input(_message(&"press", card, 0)).cues[0].cue_id,
			&"input_kick")
	var fast := _scheduler()
	fast.apply_input(_message(&"press", &"hold", 0, 500_000))
	assert_eq(fast.advance_to(375_000).cues.map(func(c): return c.timestamp_us),
		[125_000, 250_000, 375_000])

func test_invalid_or_reverse_time_does_not_mutate_and_reset_stops_hold() -> void:
	var invalid_value := _scheduler()
	if invalid_value == null: return
	invalid_value.apply_input(_message(&"press", &"hold", 1_000_000))
	assert_eq(invalid_value.apply_input({}).error, &"invalid_edge")
	assert_eq(invalid_value.advance_to(1_250_000).cues,
		[{"cue_id": &"hold_kick", "timestamp_us": 1_250_000}])
	var value := _scheduler()
	if value == null: return
	value.apply_input(_message(&"press", &"hold", 1_000_000))
	assert_eq(value.advance_to(999_999).error, &"time_reversed")
	assert_eq(value.advance_to(999_999).error, &"time_reversed")
	assert_eq(value.advance_to(1_250_000).cues,
		[{"cue_id": &"hold_kick", "timestamp_us": 1_250_000}])
	value.reset()
	assert_eq(value.advance_to(3_000_000).cues, [])
