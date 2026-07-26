extends RefCounted

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")


static func build(segment: RefCounted, start_us: int = 0) -> Dictionary:
	var beat_us := int(round(60_000_000.0 / float(segment.bpm)))
	var cards: Array[Dictionary] = []
	for index in segment.cards.size():
		var card_start_us: int = start_us + index * beat_us
		var card_type: StringName = segment.cards[index]
		var presses: Array[int] = []
		var releases: Array[int] = []
		match card_type:
			RhythmSegment.CARD_TAP, RhythmSegment.CARD_HOLD:
				presses = [card_start_us]
			RhythmSegment.CARD_DOUBLE:
				presses = [card_start_us, card_start_us + int(round(beat_us / 2.0))]
			RhythmSegment.CARD_TRIPLE:
				presses = [
					card_start_us,
					card_start_us + int(round(beat_us / 3.0)),
					card_start_us + int(round(beat_us * 2.0 / 3.0)),
				]
		if card_type == RhythmSegment.CARD_HOLD:
			releases = [card_start_us + beat_us]
		cards.append({
			"card_index": index,
			"card_type": card_type,
			"start_us": card_start_us,
			"end_us": card_start_us + beat_us,
			"press_targets_us": presses,
			"release_targets_us": releases,
		})
	return {"beat_us": beat_us, "cards": cards, "end_us": start_us + cards.size() * beat_us}
