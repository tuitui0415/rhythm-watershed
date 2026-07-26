extends GutTest

const Clock = preload("res://scripts/rhythm/world_beat_clock.gd")


func test_world_beats_keep_identity_while_tempo_moves_gradually() -> void:
	var built: Dictionary = Clock.create(0, 60.0, 0.5)
	assert_true(built.ok)
	var clock: RefCounted = built.value
	assert_eq(clock.advance_to(0).beats, [{
		"absolute_beat": 0, "timestamp_us": 0, "bpm": 60.0, "beat_us": 1_000_000,
	}])
	clock.set_target_bpm(100.0)
	var first_change: Dictionary = clock.advance_to(1_000_000)
	assert_eq(first_change.beats.size(), 1)
	assert_eq(first_change.beats[0].absolute_beat, 1)
	assert_almost_eq(float(first_change.beats[0].bpm), 80.0, 0.0001)
	assert_eq(first_change.beats[0].timestamp_us, 1_000_000)
	assert_eq(first_change.beats[0].beat_us, 750_000)
	var second_change: Dictionary = clock.advance_to(1_750_000)
	assert_eq(second_change.beats[0].absolute_beat, 2)
	assert_almost_eq(float(second_change.beats[0].bpm), 90.0, 0.0001)
	assert_eq(second_change.beats[0].timestamp_us, 1_750_000)


func test_holding_tempo_preserves_next_boundary_and_aligned_grid_identity() -> void:
	var clock: RefCounted = Clock.create(100, 60.0, 0.5).value
	clock.advance_to(100)
	clock.set_target_bpm(90.0)
	clock.hold_current_tempo()
	var beat_one: Dictionary = clock.advance_to(1_000_100)
	assert_eq(beat_one.beats[0].timestamp_us, 1_000_100)
	assert_eq(beat_one.beats[0].absolute_beat, 1)
	assert_almost_eq(float(beat_one.beats[0].bpm), 60.0, 0.0001)
	var snapshot: Dictionary = clock.snapshot(1_250_100)
	assert_eq(snapshot.absolute_beat, 1)
	assert_almost_eq(float(snapshot.beat_progress), 0.25, 0.0001)
	var aligned: Dictionary = clock.aligned_grid(1_000_100)
	assert_true(aligned.ok)
	assert_eq(aligned.value.beat_index_at(1_000_100), 1)
	assert_eq(aligned.value.boundary_after(1_000_100), 2_000_100)


func test_invalid_clock_configuration_and_time_reversal_are_stable() -> void:
	assert_eq(Clock.create(0, 0.0, 0.5), {"ok": false, "error": &"invalid_bpm"})
	assert_eq(Clock.create(0, 60.0, 0.0), {"ok": false, "error": &"invalid_response"})
	var clock: RefCounted = Clock.create(0, 60.0, 1.0).value
	assert_true(clock.advance_to(10).ok)
	assert_eq(clock.advance_to(9), {"ok": false, "error": &"time_reversed"})


func test_fractional_smoothing_quantizes_shared_grid_without_stalling() -> void:
	var clock: RefCounted = Clock.create(0, 60.0, 0.25).value
	clock.advance_to(0)
	clock.set_target_bpm(90.0)
	var changed: Dictionary = clock.advance_to(1_000_000)
	assert_eq(changed.beats[0].bpm, 68.0)
	assert_eq(changed.beats[0].beat_us, 882_353)
	var aligned: Dictionary = clock.aligned_grid(1_000_000)
	assert_true(aligned.ok)
	assert_eq(aligned.value.beat_duration_us(), changed.beats[0].beat_us)
	assert_eq(aligned.value.boundary_after(1_000_000), clock.next_boundary_us())
	for _index in 20:
		clock.advance_to(clock.next_boundary_us())
	assert_eq(clock.current_bpm(), 90.0)
