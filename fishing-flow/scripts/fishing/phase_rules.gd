class_name PhaseRules
extends RefCounted

static func cast_distance(cards: Array) -> StringName:
	if cards.is_empty() or cards.any(func(card): return card.grade == &"miss"):
		return &""
	var perfect_count := cards.filter(func(card): return card.grade == &"perfect").size()
	if perfect_count >= 3: return &"far"
	if perfect_count == 2: return &"mid"
	return &"near"


static func resolve_struggle_card(card: Dictionary, fish: Dictionary, rod: RefCounted, settings: RefCounted) -> Dictionary:
	if card.grade == &"miss":
		return {"fish_delta": 0.0, "player_delta": -settings.base_miss_damage * fish.weight_multiplier}
	var damage: float = settings.perfect_damage if card.grade == &"perfect" else settings.good_damage
	if card.card_type in rod.specialist_cards: damage *= rod.damage_multiplier
	return {"fish_delta": -damage, "player_delta": 0.0}


static func reel_integrity(results: Array, settings: RefCounted) -> float:
	if results.is_empty(): return 0.0
	var total := 0.0
	for result in results: total += settings.integrity_weights[result.grade]
	return clampf(total / results.size(), 0.0, 1.0)
