extends GutTest

const Profile = preload("res://scripts/world/fishing_environment_profile.gd")
const Blend = preload("res://scripts/world/fishing_environment_blend.gd")
const SnapshotFactory = preload("res://scripts/world/fishing_environment_snapshot_factory.gd")


func _profile(id: StringName, bpm: int, beats: int, color: Color) -> Resource:
	var value := Profile.new()
	value.id = id
	value.bpm = bpm
	value.beats_per_segment = beats
	value.waiting_card = &"tap"
	value.min_wait_us = 4_000_000
	value.max_wait_us = 10_000_000
	value.fish_weights = {&"fixture_carp": 1.0}
	value.water_color = color
	value.wave_speed = Vector2(0.1, 0.2)
	value.wave_scale = 0.1
	value.fog_density = 0.01
	value.ambience_volume_db = -12.0
	return value


func test_numeric_values_blend_and_discrete_values_use_dominant_profile() -> void:
	var lake := _profile(&"lake", 60, 4, Color("45a6a6"))
	var river := _profile(&"river", 90, 6, Color("315f74"))
	river.wave_speed = Vector2(0.3, 0.4)
	var result: Dictionary = Blend.sample([lake, river], [0.75, 0.25])
	assert_true(result.ok)
	assert_almost_eq(result.value.bpm, 67.5, 0.0001)
	assert_eq(result.value.dominant_profile.id, &"lake")
	assert_eq(result.value.beats_per_segment, 4)
	assert_eq(result.value.water_color, lake.water_color.lerp(river.water_color, 0.25))
	assert_eq(result.value.wave_speed, Vector2(0.15, 0.25))
	assert_true(result.value.has("ambient_light_color"))
	assert_true(result.value.has("ambient_light_energy"))


func test_equal_weights_choose_lower_stable_priority_regardless_of_order() -> void:
	var lake := _profile(&"lake", 60, 4, Color.BLUE)
	lake.priority = 0
	var river := _profile(&"river", 90, 6, Color.GREEN)
	river.priority = 1
	assert_eq(Blend.sample([river, lake], [0.5, 0.5]).value.dominant_profile.id, &"lake")


func test_snapshot_rounds_bpm_and_is_not_changed_by_live_mutation() -> void:
	var lake := _profile(&"lake", 60, 4, Color.BLUE)
	var river := _profile(&"river", 90, 6, Color.GREEN)
	var live: Dictionary = Blend.sample([lake, river], [0.55, 0.45]).value
	var made: Dictionary = SnapshotFactory.create(live)
	assert_true(made.ok)
	assert_eq(made.domain_environment.bpm, 74)
	assert_eq(made.domain_environment.beats_per_segment, 4)
	assert_eq(made.profile_id, &"lake")
	var before: Dictionary = made.visual_snapshot.duplicate(true)
	live.water_color = Color.RED
	live.fish_weights[&"fixture_carp"] = 99.0
	lake.fish_weights[&"fixture_carp"] = 88.0
	assert_eq(made.visual_snapshot, before)
	assert_eq(made.domain_environment.fish_weights[&"fixture_carp"], 1.0)


func test_invalid_blend_and_snapshot_inputs_return_stable_errors() -> void:
	var lake := _profile(&"lake", 60, 4, Color.BLUE)
	assert_eq(Blend.sample([], []), {"ok": false, "error": &"invalid_sources"})
	assert_eq(Blend.sample([lake], []), {"ok": false, "error": &"invalid_sources"})
	assert_eq(Blend.sample([lake], [-1.0]), {"ok": false, "error": &"invalid_weight"})
	assert_eq(Blend.sample([lake], [0.0]), {"ok": false, "error": &"zero_weight"})
	assert_eq(SnapshotFactory.create({}), {"ok": false, "error": &"invalid_blended_sample"})
