class_name FishingEnvironment
extends RefCounted

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")
const MAX_BPM := 300

var id: StringName
var bpm: int
var beats_per_segment: int
var waiting_card: StringName
var min_wait_us: int
var max_wait_us: int
var perfect_bonus_beats: int
var bite_base_chance: float
var bite_perfect_bonus: float
var bite_good_bonus: float
var fish_weights: Dictionary

@warning_ignore("shadowed_variable")
static func create(
		id: StringName,
		bpm: int,
		beats_per_segment: int,
		waiting_card: StringName,
		min_wait_us: int,
		max_wait_us: int,
		perfect_bonus_beats: int,
		bite_base_chance: float,
		bite_perfect_bonus: float,
		bite_good_bonus: float,
		fish_weights: Dictionary
) -> Dictionary:
	var definition := new()
	definition.id = id
	definition.bpm = bpm
	definition.beats_per_segment = beats_per_segment
	definition.waiting_card = waiting_card
	definition.min_wait_us = min_wait_us
	definition.max_wait_us = max_wait_us
	definition.perfect_bonus_beats = perfect_bonus_beats
	definition.bite_base_chance = bite_base_chance
	definition.bite_perfect_bonus = bite_perfect_bonus
	definition.bite_good_bonus = bite_good_bonus
	definition.fish_weights = fish_weights.duplicate()
	var checked := definition.validate()
	if not checked.ok:
		return checked
	return {"ok": true, "value": definition}


func validate() -> Dictionary:
	if id.is_empty():
		return {"ok": false, "error": &"invalid_id"}
	if bpm <= 0 or bpm > MAX_BPM:
		return {"ok": false, "error": &"invalid_bpm"}
	if beats_per_segment <= 0:
		return {"ok": false, "error": &"invalid_beats"}
	if waiting_card not in RhythmSegment.VALID_CARDS:
		return {"ok": false, "error": &"unknown_waiting_card"}
	if min_wait_us < 0 or max_wait_us < min_wait_us:
		return {"ok": false, "error": &"invalid_wait_bounds"}
	if perfect_bonus_beats < 0:
		return {"ok": false, "error": &"invalid_perfect_bonus"}
	if bite_base_chance < 0.0 or bite_base_chance > 1.0:
		return {"ok": false, "error": &"invalid_bite_chance"}
	if bite_perfect_bonus < 0.0 or bite_good_bonus < 0.0:
		return {"ok": false, "error": &"invalid_bite_bonus"}
	if fish_weights.is_empty():
		return {"ok": false, "error": &"invalid_fish_weights"}
	var total := 0.0
	for weight in fish_weights.values():
		if typeof(weight) != TYPE_INT and typeof(weight) != TYPE_FLOAT:
			return {"ok": false, "error": &"invalid_fish_weights"}
		if weight < 0:
			return {"ok": false, "error": &"invalid_fish_weights"}
		total += float(weight)
	if total <= 0.0:
		return {"ok": false, "error": &"invalid_fish_weights"}
	return {"ok": true}
