class_name BiteScheduler
extends RefCounted

var _environment: FishingEnvironment
var _rng := RandomNumberGenerator.new()
var _perfect_bonus_us := 0


func _init(environment: FishingEnvironment, rng_seed: int) -> void:
	_environment = environment
	_rng.seed = rng_seed


func record_segment(elapsed_wait_us: int, cards: Array) -> Dictionary:
	var perfect_count := _count_grade(cards, &"perfect")
	var good_count := _count_grade(cards, &"good")
	var beat_us := int(round(60_000_000.0 / float(_environment.bpm)))
	_perfect_bonus_us += perfect_count * _environment.perfect_bonus_beats * beat_us
	var effective_wait_us := elapsed_wait_us + _perfect_bonus_us
	if elapsed_wait_us >= _environment.max_wait_us:
		return _result(true, effective_wait_us, 1.0, -1.0)
	if effective_wait_us < _environment.min_wait_us:
		return _result(false, effective_wait_us, 0.0, -1.0)
	var chance := clampf(
		_environment.bite_base_chance
		+ perfect_count * _environment.bite_perfect_bonus
		+ good_count * _environment.bite_good_bonus,
		0.0,
		1.0
	)
	var roll := _rng.randf()
	return _result(roll < chance, effective_wait_us, chance, roll)


func _count_grade(cards: Array, grade: StringName) -> int:
	var count := 0
	for card in cards:
		if typeof(card) == TYPE_DICTIONARY and card.get("grade", &"") == grade:
			count += 1
	return count


func _result(should_bite: bool, effective_wait_us: int, chance: float, roll: float) -> Dictionary:
	return {
		"ok": true,
		"should_bite": should_bite,
		"effective_wait_us": effective_wait_us,
		"chance": chance,
		"roll": roll,
	}
