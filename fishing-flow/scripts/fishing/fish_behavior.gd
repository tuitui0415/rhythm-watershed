class_name FishBehavior
extends RefCounted

@warning_ignore("shadowed_global_identifier")
static func next_cards(current: Array, hidden_fish: Dictionary, seed: int, segment_index: int) -> Array:
	var result := current.duplicate(true)
	if segment_index <= 0: return result
	var minimum: int = int(hidden_fish.mutation_range.x)
	var maximum: int = int(hidden_fish.mutation_range.y)
	var count: int = mini(result.size(), int(round(lerpf(maximum, minimum, clampf(hidden_fish.stability, 0.0, 1.0)))))
	var indices: Array = []
	for index in result.size(): indices.append(index)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + segment_index * 104729
	for unused in count:
		var picked := rng.randi_range(0, indices.size() - 1)
		var index: int = indices.pop_at(picked)
		var replacement: Variant = _replacement(result[index], hidden_fish, rng)
		if replacement != result[index]: result[index] = replacement
	return result


static func _replacement(current: Variant, fish: Dictionary, rng: RandomNumberGenerator) -> Variant:
	var primary: Array = fish.aggressive_cards if rng.randf() < fish.temperament else fish.gentle_cards
	var secondary: Array = fish.gentle_cards if primary == fish.aggressive_cards else fish.aggressive_cards
	var options := _without(primary, current)
	if options.is_empty(): options = _without(secondary, current)
	if options.is_empty(): return current
	return options[rng.randi_range(0, options.size() - 1)]


static func _without(cards: Array, current: Variant) -> Array:
	var result: Array = []
	for card in cards:
		if card != current: result.append(card)
	return result
