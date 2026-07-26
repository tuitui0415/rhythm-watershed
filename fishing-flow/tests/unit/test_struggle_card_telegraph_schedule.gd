extends GutTest


const Schedule = preload("res://scripts/fishing/struggle_card_telegraph_schedule.gd")


func test_positions_one_and_three_preview_two_beats_before_activation() -> void:
	var built := Schedule.create(18_000_000, 1_000_000,
		[&"tap", &"tap", &"tap", &"tap"],
		[&"hold", &"tap", &"double", &"tap"])
	assert_true(built.ok)
	var schedule = built.value
	assert_eq(schedule.drain_through(15_999_999), [])
	assert_eq(schedule.drain_through(16_000_000), [{
		"type": &"cards_will_change", "indices": [0], "new_card": &"hold",
		"preview_us": 16_000_000, "reveal_us": 16_500_000,
		"activation_us": 18_000_000,
	}])
	assert_eq(schedule.drain_through(16_500_000), [{
		"type": &"card_change_revealed", "index": 0, "new_card": &"hold",
		"reveal_us": 16_500_000, "activation_us": 18_000_000,
	}])
	assert_eq(schedule.drain_through(18_000_000)[0].indices, [2])
	assert_eq(schedule.drain_through(18_500_000)[0].index, 2)


func test_lengths_three_four_six_and_eight_keep_exact_notice() -> void:
	for count: int in [3, 4, 6, 8]:
		var old_cards: Array = []
		var next_cards: Array = []
		for index in count:
			old_cards.append(&"tap")
			next_cards.append(&"hold" if index % 2 == 0 else &"tap")
		var end_us: int = count * 1_000_000
		var built := Schedule.create(end_us, 1_000_000, old_cards, next_cards)
		assert_true(built.ok, str(count))
		for entry in built.value.entries():
			assert_eq(entry.activation_us - entry.preview_us, 2_000_000, str(count))
			assert_eq(entry.reveal_us - entry.preview_us, 500_000, str(count))


func test_invalid_inputs_copy_and_shift_are_stable() -> void:
	assert_eq(Schedule.create(0, 1_000_000, [&"tap", &"tap"], [&"hold", &"tap"]),
		{"ok": false, "error": &"unsafe_segment_length"})
	assert_eq(Schedule.create(0, 0, [&"tap", &"tap", &"tap"],
		[&"hold", &"tap", &"tap"]), {"ok": false, "error": &"invalid_beat_us"})
	assert_eq(Schedule.create(0, 1_000_000, [&"tap", &"tap", &"tap"],
		[&"hold"]), {"ok": false, "error": &"card_count_mismatch"})
	var original = Schedule.create(3_000_000, 1_000_000,
		[&"tap", &"tap", &"tap"], [&"hold", &"tap", &"tap"]).value
	var copied = original.copy_schedule()
	copied.shift_external_us(9_000_000)
	assert_eq(original.entries()[0].preview_us, 1_000_000)
	assert_eq(copied.entries()[0].preview_us, 10_000_000)
