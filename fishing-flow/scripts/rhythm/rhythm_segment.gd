class_name RhythmSegmentDefinition
extends RefCounted

const CARD_REST := &"rest"
const CARD_TAP := &"tap"
const CARD_DOUBLE := &"double"
const CARD_TRIPLE := &"triple"
const CARD_HOLD := &"hold"
const VALID_CARDS: Array[StringName] = [CARD_REST, CARD_TAP, CARD_DOUBLE, CARD_TRIPLE, CARD_HOLD]

const GRADE_PERFECT := &"perfect"
const GRADE_GOOD := &"good"
const GRADE_MISS := &"miss"

var bpm: int
var cards: Array[StringName]
var perfect_window_us: int
var good_window_us: int
var short_click_max_us: int
var resume_count_in_beats: int
var latency_offset_us: int


static func create(
		value_bpm: int,
		value_cards: Array,
		value_perfect_window_us: int,
		value_good_window_us: int,
		value_short_click_max_us: int,
		value_resume_count_in_beats: int,
		value_latency_offset_us: int
) -> Dictionary:
	var value := new()
	value.bpm = value_bpm
	value.cards.assign(value_cards)
	value.perfect_window_us = value_perfect_window_us
	value.good_window_us = value_good_window_us
	value.short_click_max_us = value_short_click_max_us
	value.resume_count_in_beats = value_resume_count_in_beats
	value.latency_offset_us = value_latency_offset_us
	var checked := value.validate()
	if not checked.ok:
		return checked
	return {"ok": true, "value": value}


func validate() -> Dictionary:
	if bpm <= 0:
		return {"ok": false, "error": &"invalid_bpm"}
	if cards.is_empty():
		return {"ok": false, "error": &"empty_cards"}
	for card in cards:
		if card not in VALID_CARDS:
			return {"ok": false, "error": &"unknown_card"}
	if perfect_window_us < 0 or good_window_us < 0:
		return {"ok": false, "error": &"negative_window"}
	if perfect_window_us > good_window_us:
		return {"ok": false, "error": &"perfect_exceeds_good"}
	if short_click_max_us <= 0:
		return {"ok": false, "error": &"invalid_short_click"}
	if resume_count_in_beats < 0:
		return {"ok": false, "error": &"negative_count_in"}
	return {"ok": true}
