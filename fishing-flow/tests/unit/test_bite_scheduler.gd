extends GutTest

const BiteSchedulerDefinition = preload("res://scripts/fishing/bite_scheduler.gd")
const FishingEnvironmentDefinition = preload("res://scripts/fishing/fishing_environment.gd")


func make_environment(
		min_wait_us: int = 4_000_000,
		max_wait_us: int = 8_000_000
) -> RefCounted:
	var built := FishingEnvironmentDefinition.create(
		&"lake", 60, 4, &"tap", min_wait_us, max_wait_us,
		1, 0.5, 0.1, 0.05, {&"carp": 1.0}
	)
	assert_true(built.ok)
	return built.value


func grades(values: Array[StringName]) -> Array:
	var results: Array = []
	for grade in values:
		results.append({"grade": grade})
	return results


func test_perfect_cards_reduce_minimum_but_good_and_miss_do_not() -> void:
	var scheduler := BiteSchedulerDefinition.new(make_environment(), 7)
	var before := scheduler.record_segment(1_000_000, grades([&"perfect", &"good", &"miss"]))
	assert_eq(before.effective_wait_us, 2_000_000) # BPM 60: one Perfect adds one beat
	assert_false(before.should_bite)


func test_perfect_bonus_accumulates_across_segments() -> void:
	var scheduler := BiteSchedulerDefinition.new(make_environment(4_000_000, 8_000_000), 7)
	assert_eq(scheduler.record_segment(1_000_000, grades([&"perfect"])).effective_wait_us, 2_000_000)
	assert_eq(scheduler.record_segment(2_000_000, grades([&"perfect"])).effective_wait_us, 4_000_000)


func test_no_roll_before_min_and_max_bites_at_next_segment_end() -> void:
	var scheduler := BiteSchedulerDefinition.new(make_environment(4_000_000, 8_000_000), 7)
	assert_eq(scheduler.record_segment(3_000_000, grades([&"good"])).roll, -1.0)
	assert_true(scheduler.record_segment(8_500_000, grades([&"miss"])).should_bite)


func test_same_seed_repeats_rolls_and_better_segment_has_higher_chance() -> void:
	var a := BiteSchedulerDefinition.new(make_environment(), 99)
	var b := BiteSchedulerDefinition.new(make_environment(), 99)
	var perfect := a.record_segment(5_000_000, grades([&"perfect", &"perfect"]))
	var good := b.record_segment(5_000_000, grades([&"good", &"good"]))
	assert_eq(perfect.roll, good.roll)
	assert_gt(perfect.chance, good.chance)
