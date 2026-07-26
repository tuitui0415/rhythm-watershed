class_name FishingFlowSettings
extends RefCounted

const REQUIRED_INTEGRITY_KEYS: Array[StringName] = [&"perfect", &"good", &"miss"]

var perfect_window_us: int
var good_window_us: int
var short_click_max_us: int
var resume_count_in_beats: int
var latency_offset_us: int
var transition_min_us: int
var transition_min_beats: int
var hooked_cue_us: int
var player_stamina: float
var perfect_damage: float
var good_damage: float
var base_miss_damage: float
var integrity_weights: Dictionary

@warning_ignore("shadowed_variable")
static func create(
		perfect_window_us: int,
		good_window_us: int,
		short_click_max_us: int,
		resume_count_in_beats: int,
		latency_offset_us: int,
		transition_min_us: int,
		transition_min_beats: int,
		hooked_cue_us: int,
		player_stamina: float,
		perfect_damage: float,
		good_damage: float,
		base_miss_damage: float,
		integrity_weights: Dictionary
) -> Dictionary:
	var definition := new()
	definition.perfect_window_us = perfect_window_us
	definition.good_window_us = good_window_us
	definition.short_click_max_us = short_click_max_us
	definition.resume_count_in_beats = resume_count_in_beats
	definition.latency_offset_us = latency_offset_us
	definition.transition_min_us = transition_min_us
	definition.transition_min_beats = transition_min_beats
	definition.hooked_cue_us = hooked_cue_us
	definition.player_stamina = player_stamina
	definition.perfect_damage = perfect_damage
	definition.good_damage = good_damage
	definition.base_miss_damage = base_miss_damage
	definition.integrity_weights = integrity_weights.duplicate()
	var checked := definition.validate()
	if not checked.ok:
		return checked
	return {"ok": true, "value": definition}


func validate() -> Dictionary:
	if perfect_window_us < 0 or good_window_us < 0:
		return {"ok": false, "error": &"negative_window"}
	if perfect_window_us > good_window_us:
		return {"ok": false, "error": &"perfect_exceeds_good"}
	if short_click_max_us <= 0:
		return {"ok": false, "error": &"invalid_short_click"}
	if resume_count_in_beats < 0:
		return {"ok": false, "error": &"negative_count_in"}
	if transition_min_us < 2_000_000:
		return {"ok": false, "error": &"transition_too_short"}
	if transition_min_beats < 2:
		return {"ok": false, "error": &"transition_beats_too_short"}
	if hooked_cue_us < 0:
		return {"ok": false, "error": &"invalid_hooked_cue"}
	if player_stamina <= 0.0:
		return {"ok": false, "error": &"invalid_player_stamina"}
	if perfect_damage <= 0.0 or good_damage <= 0.0 or base_miss_damage <= 0.0 or perfect_damage < good_damage:
		return {"ok": false, "error": &"invalid_damage"}
	if integrity_weights.size() != REQUIRED_INTEGRITY_KEYS.size():
		return {"ok": false, "error": &"invalid_integrity_weights"}
	for key in REQUIRED_INTEGRITY_KEYS:
		if not integrity_weights.has(key):
			return {"ok": false, "error": &"invalid_integrity_weights"}
		var weight = integrity_weights[key]
		if (typeof(weight) != TYPE_INT and typeof(weight) != TYPE_FLOAT) or weight < 0.0 or weight > 1.0:
			return {"ok": false, "error": &"invalid_integrity_weights"}
	if integrity_weights[&"perfect"] < integrity_weights[&"good"] or integrity_weights[&"good"] < integrity_weights[&"miss"]:
		return {"ok": false, "error": &"invalid_integrity_weights"}
	return {"ok": true}
