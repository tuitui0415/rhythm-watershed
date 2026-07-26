extends GutTest

const RhythmCardLayoutScript = preload("res://scripts/presentation/rhythm_card_layout.gd")


func test_supported_counts_are_centered_ordered_and_inside_width() -> void:
	for count in [3, 4, 6, 8]:
		var result: Dictionary = RhythmCardLayoutScript.calculate(count, 8.0, 1.0, 0.35, 0.45)
		assert_true(result.ok)
		assert_eq(result.items.size(), count)
		assert_almost_eq(result.items[0].position_x, -result.items[-1].position_x, 0.0001)
		for index in range(1, count):
			assert_gt(result.items[index].position_x, result.items[index - 1].position_x)
		var left: float = result.items[0].position_x - 0.5 * result.scale
		var right: float = result.items[-1].position_x + 0.5 * result.scale
		assert_gte(left, -4.0001)
		assert_lte(right, 4.0001)


func test_invalid_layout_arguments_return_stable_errors() -> void:
	assert_eq(RhythmCardLayoutScript.calculate(0, 8.0, 1.0, 0.3, 0.4).error, &"invalid_count")
	assert_eq(RhythmCardLayoutScript.calculate(4, 0.0, 1.0, 0.3, 0.4).error, &"invalid_width")
	assert_eq(RhythmCardLayoutScript.calculate(4, 8.0, 1.0, -0.1, 0.4).error, &"invalid_gap")
	assert_eq(RhythmCardLayoutScript.calculate(4, 8.0, 1.0, 0.3, 0.0).error, &"invalid_scale")


func test_exact_minimum_scale_capacity_succeeds_but_one_unit_over_capacity_fails_stably() -> void:
	var exact := RhythmCardLayoutScript.calculate(4, 2.0, 1.0, 0.35, 0.5)
	assert_true(exact.ok)
	assert_almost_eq(exact.scale, 0.5, 0.000001)
	assert_eq(exact.items.size(), 4)
	assert_eq(RhythmCardLayoutScript.calculate(4, 1.999, 1.0, 0.35, 0.5),
		{"ok": false, "error": &"insufficient_width"})
