class_name FishDefinition
extends RefCounted

const GENTLE_CARDS: Array[StringName] = [&"rest", &"tap"]
const AGGRESSIVE_CARDS: Array[StringName] = [&"double", &"triple", &"hold"]

var id: StringName
var stability: float
var temperament: float
var stamina_range: Vector2
var size_range: Vector2
var weight_range: Vector2
var base_price: int
var mutation_range: Vector2i
var gentle_cards: Array
var aggressive_cards: Array


@warning_ignore("shadowed_variable")
static func create(id: StringName, stability: float, temperament: float, stamina_range: Vector2,
		size_range: Vector2, weight_range: Vector2, base_price: int, mutation_range: Vector2i,
		gentle_cards: Array, aggressive_cards: Array) -> Dictionary:
	var definition := new()
	definition.id = id
	definition.stability = stability
	definition.temperament = temperament
	definition.stamina_range = stamina_range
	definition.size_range = size_range
	definition.weight_range = weight_range
	definition.base_price = base_price
	definition.mutation_range = mutation_range
	definition.gentle_cards = gentle_cards.duplicate(true)
	definition.aggressive_cards = aggressive_cards.duplicate(true)
	var checked := definition.validate()
	if not checked.ok:
		return checked
	return {"ok": true, "value": definition}


func validate() -> Dictionary:
	if id.is_empty(): return {"ok": false, "error": &"invalid_id"}
	if not is_finite(stability) or stability < 0.0 or stability > 1.0:
		return {"ok": false, "error": &"invalid_stability"}
	if not is_finite(temperament) or temperament < 0.0 or temperament > 1.0:
		return {"ok": false, "error": &"invalid_temperament"}
	if not _valid_positive_range(stamina_range): return {"ok": false, "error": &"invalid_stamina_range"}
	if not _valid_positive_range(size_range): return {"ok": false, "error": &"invalid_size_range"}
	if not _valid_positive_range(weight_range): return {"ok": false, "error": &"invalid_weight_range"}
	if base_price < 1: return {"ok": false, "error": &"invalid_base_price"}
	if mutation_range.x < 0 or mutation_range.y < mutation_range.x:
		return {"ok": false, "error": &"invalid_mutation_range"}
	if gentle_cards.is_empty() or not _cards_within(gentle_cards, GENTLE_CARDS):
		return {"ok": false, "error": &"invalid_gentle_cards"}
	if aggressive_cards.is_empty() or not _cards_within(aggressive_cards, AGGRESSIVE_CARDS):
		return {"ok": false, "error": &"invalid_aggressive_cards"}
	return {"ok": true}


static func _valid_positive_range(value: Vector2) -> bool:
	return is_finite(value.x) and is_finite(value.y) and value.x > 0.0 and value.x <= value.y


static func _cards_within(cards: Array, allowed: Array[StringName]) -> bool:
	for card in cards:
		if card not in allowed: return false
	return true
