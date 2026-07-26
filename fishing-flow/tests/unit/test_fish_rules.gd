extends GutTest

const FishDefinitionScript = preload("res://scripts/fishing/fish_definition.gd")
const FishCandidateGeneratorScript = preload("res://scripts/fishing/fish_candidate_generator.gd")
const FishBehaviorScript = preload("res://scripts/fishing/fish_behavior.gd")
const PhaseRulesScript = preload("res://scripts/fishing/phase_rules.gd")
const CatchResultScript = preload("res://scripts/fishing/catch_result.gd")
const FishingEnvironmentDefinition = preload("res://scripts/fishing/fishing_environment.gd")
const FishingRodDefinition = preload("res://scripts/fishing/fishing_rod.gd")
const FishingFlowSettingsDefinition = preload("res://scripts/fishing/fishing_flow_settings.gd")


func fish(id: StringName = &"carp", stability: float = 1.0, temperament: float = 0.0,
		mutation_range: Vector2i = Vector2i(1, 3), size_range: Vector2 = Vector2(1.0, 3.0),
		base_price: int = 10) -> RefCounted:
	var built := FishDefinitionScript.create(id, stability, temperament, Vector2(10.0, 30.0), size_range,
		Vector2(2.0, 4.0), base_price, mutation_range, [&"rest", &"tap"],
		[&"double", &"triple", &"hold"])
	assert_true(built.ok)
	return built.value


func environment() -> RefCounted:
	var built := FishingEnvironmentDefinition.create(&"lake", 60, 4, &"tap", 2_000_000, 8_000_000,
		1, 0.5, 0.1, 0.05, {&"carp": 1.0, &"pike": 1.0})
	assert_true(built.ok)
	return built.value


func catalog() -> Dictionary:
	return {&"pike": fish(&"pike", 0.5, 1.0, Vector2i(1, 3), Vector2(4.0, 8.0), 100),
		&"carp": fish(&"carp", 1.0, 0.0, Vector2i(1, 3), Vector2(1.0, 3.0), 10)}


func steady_rod() -> RefCounted:
	var built := FishingRodDefinition.create(&"steady", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap"], 1.5)
	assert_true(built.ok)
	return built.value


func settings() -> RefCounted:
	var built := FishingFlowSettingsDefinition.create(50_000, 100_000, 150_000, 2, 0, 2_000_000,
		2, 750_000, 100.0, 10.0, 5.0, 5.0,
		{&"perfect": 1.0, &"good": 0.75, &"miss": 0.5})
	assert_true(built.ok)
	return built.value


func candidate(weight_multiplier: float = 2.0) -> Dictionary:
	return {"fish_id": &"carp", "stability": 1.0, "temperament": 0.0, "stamina_max": 20.0,
		"size": 2.0, "weight": 3.0, "weight_multiplier": weight_multiplier, "base_price": 10,
		"mutation_range": Vector2i(1, 3), "gentle_cards": [&"rest", &"tap"],
		"aggressive_cards": [&"double", &"triple", &"hold"]}


func sorted_keys(value: Dictionary) -> Array:
	var keys := value.keys()
	keys.sort()
	return keys


func test_fish_definition_validates_all_stable_errors_and_copies_cards() -> void:
	assert_eq(FishDefinitionScript.create(&"", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_id")
	assert_eq(FishDefinitionScript.create(&"x", -0.1, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_stability")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 1.1, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_temperament")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(0, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_stamina_range")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(1, 2), Vector2(2, 1), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_size_range")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(0, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_weight_range")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 0,
		Vector2i(0, 1), [&"tap"], [&"hold"]).error, &"invalid_base_price")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(-1, 1), [&"tap"], [&"hold"]).error, &"invalid_mutation_range")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"hold"], [&"hold"]).error, &"invalid_gentle_cards")
	assert_eq(FishDefinitionScript.create(&"x", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), [&"tap"], [&"tap"]).error, &"invalid_aggressive_cards")
	var gentle := [&"tap"]
	var aggressive := [&"hold"]
	var result := FishDefinitionScript.create(&"copy", 1.0, 0.0, Vector2(1, 2), Vector2(1, 2), Vector2(1, 2), 1,
		Vector2i(0, 1), gentle, aggressive)
	gentle[0] = &"rest"
	aggressive[0] = &"double"
	assert_eq(result.value.gentle_cards, [&"tap"])
	assert_eq(result.value.aggressive_cards, [&"hold"])


func test_generation_is_seeded_sorted_and_hides_identity_from_public_snapshot() -> void:
	var first := FishCandidateGeneratorScript.generate(environment(), catalog(), &"far", 42)
	var second := FishCandidateGeneratorScript.generate(environment(), catalog(), &"far", 42)
	assert_true(first.ok)
	assert_eq(first, second)
	assert_eq(sorted_keys(first.hidden), ["aggressive_cards", "base_price", "fish_id", "gentle_cards", "mutation_range", "size", "stability", "stamina_max", "temperament", "weight", "weight_multiplier"])
	assert_eq(sorted_keys(first.public), ["distance", "environment_id"])
	assert_eq(first.public.environment_id, &"lake")
	assert_eq(first.public.distance, &"far")
	assert_false(first.public.has("fish_id"))
	assert_true(first.hidden.has("fish_id"))
	first.hidden.gentle_cards[0] = &"changed"
	assert_eq(second.hidden.gentle_cards[0], &"rest")
	assert_eq(FishCandidateGeneratorScript.generate(environment(), catalog(), &"oops", 1).error, &"unknown_distance")
	assert_eq(FishCandidateGeneratorScript.generate(environment(), {}, &"near", 1).error, &"empty_fish_pool")


func test_far_distance_biases_large_valuable_fish_without_exposing_environment_identity() -> void:
	var env := environment()
	var defs := catalog()
	var counts := {&"near": 0, &"far": 0}
	for seed_value in range(100):
		var near := FishCandidateGeneratorScript.generate(env, defs, &"near", seed_value)
		var far := FishCandidateGeneratorScript.generate(env, defs, &"far", seed_value)
		if near.hidden.fish_id == &"pike": counts.near += 1
		if far.hidden.fish_id == &"pike": counts.far += 1
		assert_eq(far.public.environment_id, env.id)
	assert_gt(counts.far, counts.near)


func test_far_normalizes_an_exactly_nonzero_tiny_size_span() -> void:
	var env := environment()
	var defs := {&"carp": fish(&"carp", 1.0, 0.0, Vector2i(0, 0), Vector2(1.0, 1.0), 10),
		&"pike": fish(&"pike", 1.0, 0.0, Vector2i(0, 0), Vector2(1.0, 1.000001), 10)}
	var near_pike := 0
	var far_pike := 0
	for seed_value in range(100):
		if FishCandidateGeneratorScript.generate(env, defs, &"near", seed_value).hidden.fish_id == &"pike": near_pike += 1
		if FishCandidateGeneratorScript.generate(env, defs, &"far", seed_value).hidden.fish_id == &"pike": far_pike += 1
	assert_gt(far_pike, near_pike)


func test_generated_stamina_is_monotonic_with_size_and_stats_stay_in_bounds() -> void:
	var definition := fish(&"solo", 1.0, 0.0, Vector2i(0, 0), Vector2(1.0, 9.0), 10)
	var built := FishingEnvironmentDefinition.create(&"lake", 60, 4, &"tap", 2_000_000, 8_000_000,
		1, 0.5, 0.1, 0.05, {&"solo": 1.0})
	var env: RefCounted = built.value
	var generated_stats: Array = []
	for seed_value in range(50):
		var generated: Dictionary = FishCandidateGeneratorScript.generate(env, {&"solo": definition}, &"mid", seed_value).hidden
		assert_between(generated.size, 1.0, 9.0)
		assert_between(generated.weight, 2.0, 4.0)
		assert_between(generated.stamina_max, 10.0, 30.0)
		generated_stats.append(generated)
	generated_stats.sort_custom(func(left, right): return left.size < right.size)
	for index in range(1, generated_stats.size()):
		assert_gte(generated_stats[index].stamina_max, generated_stats[index - 1].stamina_max)


func test_behavior_keeps_first_segment_and_applies_stable_gentle_or_aggressive_unique_replacements() -> void:
	var cards := [&"tap", &"tap", &"tap", &"tap"]
	assert_eq(FishBehaviorScript.next_cards(cards, candidate(), 12, 0), cards)
	var stable := candidate()
	stable.stability = 1.0
	stable.temperament = 0.0
	stable.mutation_range = Vector2i(1, 3)
	var volatile := candidate()
	volatile.stability = 0.0
	volatile.temperament = 1.0
	volatile.mutation_range = Vector2i(1, 3)
	var gentle := FishBehaviorScript.next_cards(cards, stable, 12, 1)
	var aggressive := FishBehaviorScript.next_cards(cards, volatile, 12, 1)
	assert_eq(gentle.count(&"tap"), 3)
	assert_eq(aggressive.count(&"tap"), 1)
	for card in gentle:
		if card != &"tap": assert_true(card in [&"rest", &"tap"])
	for card in aggressive:
		if card != &"tap": assert_true(card in [&"double", &"triple", &"hold"])
	assert_eq(FishBehaviorScript.next_cards(cards, volatile, 12, 1), aggressive)


func test_phase_rules_use_cast_specialist_weighted_miss_and_integrity_contracts() -> void:
	assert_eq(PhaseRulesScript.cast_distance([
		{"grade": &"perfect"}, {"grade": &"perfect"},
		{"grade": &"perfect"}, {"grade": &"good"},
	]), &"far")
	assert_eq(PhaseRulesScript.cast_distance([
		{"grade": &"perfect"}, {"grade": &"perfect"},
		{"grade": &"good"}, {"grade": &"good"},
	]), &"mid")
	assert_eq(PhaseRulesScript.cast_distance([
		{"grade": &"perfect"}, {"grade": &"good"},
		{"grade": &"good"}, {"grade": &"good"},
	]), &"near")
	assert_eq(PhaseRulesScript.cast_distance([
		{"grade": &"perfect"}, {"grade": &"miss"},
	]), &"")
	var perfect := PhaseRulesScript.resolve_struggle_card({"card_type": &"tap", "grade": &"perfect"}, candidate(2.0), steady_rod(), settings())
	assert_eq(perfect, {"fish_delta": -15.0, "player_delta": 0.0})
	var miss := PhaseRulesScript.resolve_struggle_card({"card_type": &"tap", "grade": &"miss"}, candidate(2.0), steady_rod(), settings())
	assert_eq(miss, {"fish_delta": 0.0, "player_delta": -10.0})
	assert_eq(PhaseRulesScript.reel_integrity([], settings()), 0.0)
	assert_eq(PhaseRulesScript.reel_integrity([{"grade": &"perfect"}, {"grade": &"good"}, {"grade": &"miss"}], settings()), 0.75)


func test_catch_result_clamps_prices_and_is_deeply_isolated_both_ways() -> void:
	var hidden := candidate(2.0)
	var result := CatchResultScript.create(hidden, &"steady", &"lake", &"far", 2.0, 99)
	hidden.gentle_cards[0] = &"rest"
	var first := result.snapshot()
	assert_eq(sorted_keys(first), ["aggressive_cards", "base_price", "distance", "environment_id", "fish_id", "gentle_cards", "integrity", "mutation_range", "rod_id", "sale_price", "seed", "size", "stability", "stamina_max", "temperament", "weight", "weight_multiplier"])
	assert_eq(first.integrity, 1.0)
	assert_eq(first.sale_price, 20)
	assert_gte(first.sale_price, 1)
	assert_eq(first.gentle_cards[0], &"rest")
	first.gentle_cards[0] = &"tap"
	assert_eq(result.snapshot().gentle_cards[0], &"rest")
	assert_eq(CatchResultScript.create(candidate(0.01), &"steady", &"lake", &"near", -1.0, 1).snapshot().sale_price, 1)
