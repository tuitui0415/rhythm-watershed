class_name FishingRod
extends RefCounted

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")

var id: StringName
var cast_pattern: Array
var reel_pattern: Array
var specialist_cards: Array
var damage_multiplier: float

@warning_ignore("shadowed_variable")
static func create(
		id: StringName,
		cast_pattern: Array,
		reel_pattern: Array,
		specialist_cards: Array,
		damage_multiplier: float
) -> Dictionary:
	var definition := new()
	definition.id = id
	definition.cast_pattern = cast_pattern.duplicate()
	definition.reel_pattern = reel_pattern.duplicate()
	definition.specialist_cards = specialist_cards.duplicate()
	definition.damage_multiplier = damage_multiplier
	var checked := definition.validate()
	if not checked.ok:
		return checked
	return {"ok": true, "value": definition}


func validate() -> Dictionary:
	if id.is_empty():
		return {"ok": false, "error": &"invalid_id"}
	if cast_pattern.size() != 4 or reel_pattern.size() != 4:
		return {"ok": false, "error": &"spell_must_have_four_cards"}
	for card in cast_pattern + reel_pattern:
		if card not in RhythmSegment.VALID_CARDS:
			return {"ok": false, "error": &"unknown_card"}
	for card in specialist_cards:
		if card not in RhythmSegment.VALID_CARDS:
			return {"ok": false, "error": &"invalid_specialist_card"}
	if damage_multiplier < 1.0:
		return {"ok": false, "error": &"invalid_damage_multiplier"}
	return {"ok": true}
