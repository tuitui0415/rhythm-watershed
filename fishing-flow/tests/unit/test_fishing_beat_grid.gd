extends GutTest

const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")

func test_boundaries_never_reanchor_to_observation_time() -> void:
	var built: Dictionary = FishingBeatGridScript.create(0, 60)
	assert_true(built.ok)
	var grid: RefCounted = built.value
	assert_eq(grid.beat_duration_us(), 1_000_000)
	assert_eq(grid.boundary_at_or_after(4_080_000), 5_000_000)
	assert_eq(grid.boundary_at_or_after(5_000_000), 5_000_000)
	assert_eq(grid.boundary_after(5_000_000), 6_000_000)
	assert_eq(grid.beat_index_at(5_999_999), 5)
	assert_almost_eq(grid.beat_progress_at(5_500_000), 0.5, 0.000001)

func test_pause_shifts_external_mapping_but_keeps_logical_grid() -> void:
	var grid: RefCounted = FishingBeatGridScript.create(0, 60).value
	assert_true(grid.pause(2_250_000).ok)
	var paused_snapshot: Dictionary = grid.snapshot(2_250_000)
	assert_eq(grid.beat_index_at(100_000_000), 2)
	assert_almost_eq(grid.beat_progress_at(100_000_000), 0.25, 0.000001)
	assert_eq(grid.boundary_at_or_after(100_000_000), 3_000_000)
	assert_eq(grid.snapshot(100_000_000), paused_snapshot)
	assert_eq(grid.resume(10_000_000, 2), {"ok": true, "shift_us": 9_750_000})
	assert_eq(grid.snapshot(10_000_000), paused_snapshot)
	assert_eq(grid.snapshot(11_000_000), paused_snapshot)
	assert_eq(grid.beat_index_at(12_000_000), 2)
	assert_almost_eq(grid.beat_progress_at(12_000_000), 0.25, 0.000001)
	assert_eq(grid.boundary_at_or_after(12_000_000), 12_750_000)
	var no_count_in: RefCounted = FishingBeatGridScript.create(0, 60).value
	assert_true(no_count_in.pause(2_250_000).ok)
	var before_resume: Dictionary = no_count_in.snapshot(2_250_000)
	assert_true(no_count_in.resume(10_000_000, 0).ok)
	assert_eq(no_count_in.snapshot(10_000_000), before_resume)

func test_pausing_during_count_in_replaces_only_the_remaining_count_in() -> void:
	var grid: RefCounted = FishingBeatGridScript.create(0, 60).value
	assert_true(grid.pause(2_250_000).ok)
	var frozen: Dictionary = grid.snapshot(2_250_000)
	assert_eq(grid.resume(10_000_000, 2), {"ok": true, "shift_us": 9_750_000})
	assert_eq(grid.snapshot(11_000_000), frozen)
	assert_true(grid.pause(11_000_000).ok)
	assert_eq(grid.snapshot(19_000_000), frozen)
	assert_eq(grid.resume(20_000_000, 2), {"ok": true, "shift_us": 10_000_000})
	assert_eq(grid.snapshot(20_000_000), frozen)
	assert_eq(grid.snapshot(21_000_000), frozen)
	assert_eq(grid.snapshot(22_000_000), frozen)

func test_invalid_lifecycle_has_stable_errors() -> void:
	assert_eq(FishingBeatGridScript.create(0, 0), {"ok": false, "error": &"invalid_bpm"})
	var grid: RefCounted = FishingBeatGridScript.create(100, 120).value
	assert_eq(grid.resume(200, 0), {"ok": false, "error": &"not_paused"})
	assert_true(grid.pause(1_000).ok)
	assert_eq(grid.pause(1_001), {"ok": false, "error": &"already_paused"})
	assert_eq(grid.resume(999, 0), {"ok": false, "error": &"time_reversed"})
	assert_eq(grid.resume(2_000, -1), {"ok": false, "error": &"negative_count_in"})

func test_integer_boundaries_keep_exact_large_timestamps_and_negative_offsets() -> void:
	var origin := 1_000_000_000_000_000_123
	var grid: RefCounted = FishingBeatGridScript.create(origin, 120).value
	assert_eq(grid.beat_index_at(origin - 1), -1)
	assert_eq(grid.boundary_at_or_after(origin - 1), origin)
	assert_eq(grid.boundary_after(origin - 500_000), origin)
	assert_eq(grid.beat_index_at(origin + 1_500_000), 3)
	assert_eq(grid.boundary_at_or_after(origin + 1_500_001), origin + 2_000_000)
	var precision_grid: RefCounted = FishingBeatGridScript.create(origin, 20_000_000).value
	var beyond_float_precision := origin + 9_007_199_254_740_994
	assert_eq(precision_grid.beat_index_at(beyond_float_precision), 3_002_399_751_580_331)
	assert_eq(precision_grid.boundary_at_or_after(beyond_float_precision), origin + 9_007_199_254_740_996)

func test_non_integral_bpm_uses_exact_integer_virtual_time_grid() -> void:
	var grid: RefCounted = FishingBeatGridScript.create(7, 123).value
	assert_eq(grid.beat_duration_us(), 487_805)
	assert_eq(grid.boundary_at_or_after(487_811), 487_812)
	assert_eq(grid.beat_index_at(487_810), 0)
	assert_almost_eq(grid.beat_progress_at(487_810), 487_803.0 / 487_805.0, 0.000001)

func test_bpm_that_cannot_make_a_microsecond_beat_is_invalid() -> void:
	assert_eq(FishingBeatGridScript.create(0, 120_000_001), {"ok": false, "error": &"invalid_bpm"})

func test_snapshot_has_exact_value_shape() -> void:
	var grid: RefCounted = FishingBeatGridScript.create(0, 60).value
	assert_eq(grid.snapshot(1_500_000), {
		"beat_us": 1_000_000,
		"absolute_beat": 1,
		"beat_progress": 0.5,
		"is_boundary": false,
	})


func test_aligned_grid_preserves_external_absolute_beat_identity() -> void:
	var built: Dictionary = FishingBeatGridScript.create_aligned(2_500_000, 120, 37)
	assert_true(built.ok)
	var grid: RefCounted = built.value
	assert_eq(grid.beat_index_at(2_499_999), 36)
	assert_eq(grid.beat_index_at(2_500_000), 37)
	assert_eq(grid.beat_index_at(3_000_000), 38)
	assert_eq(grid.boundary_at_or_before(2_750_000), 2_500_000)
	assert_eq(grid.boundary_at_or_after(2_750_000), 3_000_000)
	assert_eq(grid.snapshot(2_750_000).absolute_beat, 37)
