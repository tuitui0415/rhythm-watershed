extends GutTest

const FishingEnvironmentDefinition = preload("res://scripts/fishing/fishing_environment.gd")
const FishingRodDefinition = preload("res://scripts/fishing/fishing_rod.gd")
const FishingFlowSettingsDefinition = preload("res://scripts/fishing/fishing_flow_settings.gd")


func make_environment(
		bpm: int,
		beats_per_segment: int,
		waiting_card: StringName,
		min_wait_us: int,
		max_wait_us: int
) -> Dictionary:
	return FishingEnvironmentDefinition.create(
		&"lake", bpm, beats_per_segment, waiting_card, min_wait_us, max_wait_us,
		1, 0.5, 0.1, 0.05, {&"carp": 1.0}
	)


func make_settings(
		perfect_window_us: int = 50_000,
		good_window_us: int = 100_000,
		transition_min_us: int = 2_000_000,
		transition_min_beats: int = 2,
		player_stamina: float = 100.0,
		perfect_damage: float = 10.0,
		good_damage: float = 5.0,
		base_miss_damage: float = 5.0,
		integrity_weights: Dictionary = {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}
) -> Dictionary:
	return FishingFlowSettingsDefinition.create(
		perfect_window_us, good_window_us, 150_000, 2, 0, transition_min_us,
		transition_min_beats, 750_000, player_stamina, perfect_damage, good_damage,
		base_miss_damage, integrity_weights
	)


func test_demo_rods_use_the_four_approved_spells() -> void:
	var steady := FishingRodDefinition.create(
		&"steady", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap", &"hold"], 1.5
	)
	var agile := FishingRodDefinition.create(
		&"agile", [&"tap", &"double", &"triple", &"rest"],
		[&"triple", &"double", &"tap", &"hold"], [&"double", &"triple"], 1.5
	)
	assert_true(steady.ok)
	assert_true(agile.ok)
	assert_eq(steady.value.reel_pattern, [&"tap", &"tap", &"hold", &"rest"])


func test_invalid_environment_and_rod_return_stable_errors() -> void:
	assert_eq(make_environment(0, 4, &"tap", 2_000_000, 8_000_000).error, &"invalid_bpm")
	assert_true(make_environment(300, 4, &"tap", 2_000_000, 8_000_000).ok)
	assert_eq(make_environment(301, 4, &"tap", 2_000_000, 8_000_000), {"ok": false, "error": &"invalid_bpm"})
	assert_eq(make_environment(60, 0, &"tap", 2_000_000, 8_000_000).error, &"invalid_beats")
	assert_eq(make_environment(60, 4, &"roll", 2_000_000, 8_000_000).error, &"unknown_waiting_card")
	assert_eq(make_environment(60, 4, &"tap", 8_000_000, 2_000_000).error, &"invalid_wait_bounds")
	assert_eq(FishingRodDefinition.create(&"bad", [&"tap"], [&"tap"], [], 1.0).error, &"spell_must_have_four_cards")


func test_settings_reject_invalid_stamina_damage_weights_windows_and_transitions() -> void:
	assert_eq(make_settings(-1).error, &"negative_window")
	assert_eq(make_settings(100_001, 100_000).error, &"perfect_exceeds_good")
	assert_eq(make_settings(50_000, 100_000, 1_999_999).error, &"transition_too_short")
	assert_eq(make_settings(50_000, 100_000, 2_000_000, 1).error, &"transition_beats_too_short")
	assert_eq(make_settings(50_000, 100_000, 2_000_000, 2, 0.0).error, &"invalid_player_stamina")
	assert_eq(make_settings(50_000, 100_000, 2_000_000, 2, 100.0, 0.0).error, &"invalid_damage")
	assert_eq(make_settings(50_000, 100_000, 2_000_000, 2, 100.0, 4.0).error, &"invalid_damage")
	assert_eq(make_settings(50_000, 100_000, 2_000_000, 2, 100.0, 10.0, 5.0, 5.0,
		{&"perfect": 0.5, &"good": 0.75, &"miss": 0.0}).error, &"invalid_integrity_weights")
