class_name FishCandidateGenerator
extends RefCounted

@warning_ignore("shadowed_global_identifier")
static func generate(environment: RefCounted, catalog: Dictionary, distance: StringName, seed: int) -> Dictionary:
	if distance not in [&"near", &"mid", &"far"]:
		return {"ok": false, "error": &"unknown_distance"}
	var ids: Array = []
	for fish_id in environment.fish_weights.keys():
		if catalog.has(fish_id) and environment.fish_weights[fish_id] > 0.0:
			ids.append(fish_id)
	ids.sort()
	if ids.is_empty(): return {"ok": false, "error": &"empty_fish_pool"}
	var weights := _weights(ids, environment, catalog, distance)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var selected_id: Variant = _select(ids, weights, rng)
	var fish: Variant = catalog[selected_id]
	var size: float = rng.randf_range(fish.size_range.x, fish.size_range.y)
	var weight: float = rng.randf_range(fish.weight_range.x, fish.weight_range.y)
	var size_score: float = _normalized(size, fish.size_range.x, fish.size_range.y)
	var stamina: float = lerpf(fish.stamina_range.x, fish.stamina_range.y, size_score)
	var midpoint: float = (fish.weight_range.x + fish.weight_range.y) * 0.5
	var hidden := {"fish_id": fish.id, "stability": fish.stability, "temperament": fish.temperament,
		"stamina_max": stamina, "size": size, "weight": weight, "weight_multiplier": weight / midpoint,
		"base_price": fish.base_price, "mutation_range": fish.mutation_range,
		"gentle_cards": fish.gentle_cards.duplicate(true), "aggressive_cards": fish.aggressive_cards.duplicate(true)}
	return {"ok": true, "hidden": hidden.duplicate(true),
		"public": {"environment_id": environment.id, "distance": distance}.duplicate(true)}


static func _weights(ids: Array, environment: RefCounted, catalog: Dictionary, distance: StringName) -> Dictionary:
	var result := {}
	var min_size := INF
	var max_size := -INF
	var min_price := INF
	var max_price := -INF
	for fish_id in ids:
		var fish: Variant = catalog[fish_id]
		min_size = minf(min_size, fish.size_range.y)
		max_size = maxf(max_size, fish.size_range.y)
		min_price = minf(min_price, fish.base_price)
		max_price = maxf(max_price, fish.base_price)
	for fish_id in ids:
		var base: float = float(environment.fish_weights[fish_id])
		if distance == &"far":
			var fish: Variant = catalog[fish_id]
			base *= 1.0 + 0.5 * _normalized(fish.size_range.y, min_size, max_size) + 0.5 * _normalized(fish.base_price, min_price, max_price)
		result[fish_id] = base
	return result


static func _select(ids: Array, weights: Dictionary, rng: RandomNumberGenerator) -> Variant:
	var total := 0.0
	for fish_id in ids: total += weights[fish_id]
	var roll := rng.randf() * total
	var cumulative := 0.0
	for fish_id in ids:
		cumulative += weights[fish_id]
		if roll < cumulative: return fish_id
	return ids.back()


static func _normalized(value: float, minimum: float, maximum: float) -> float:
	if maximum - minimum == 0.0: return 0.0
	return clampf((value - minimum) / (maximum - minimum), 0.0, 1.0)
