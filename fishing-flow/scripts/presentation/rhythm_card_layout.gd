class_name RhythmCardLayout
extends RefCounted


static func calculate(count: int, available_width: float, card_width: float,
		preferred_gap: float, min_scale: float) -> Dictionary:
	if count <= 0:
		return {"ok": false, "error": &"invalid_count"}
	if available_width <= 0.0 or card_width <= 0.0:
		return {"ok": false, "error": &"invalid_width"}
	if preferred_gap < 0.0:
		return {"ok": false, "error": &"invalid_gap"}
	if min_scale <= 0.0 or min_scale > 1.0:
		return {"ok": false, "error": &"invalid_scale"}
	if available_width < float(count) * card_width * min_scale:
		return {"ok": false, "error": &"insufficient_width"}
	var natural_width: float = float(count) * card_width + float(maxi(0, count - 1)) * preferred_gap
	var scale: float = clampf(available_width / natural_width, min_scale, 1.0)
	var gap := 0.0
	if count > 1:
		gap = minf(preferred_gap * scale,
			maxf(0.0, (available_width - count * card_width * scale) / float(count - 1)))
	var step := card_width * scale + gap
	var items: Array[Dictionary] = []
	for index in count:
		items.append({"position_x": (float(index) - float(count - 1) / 2.0) * step,
			"scale": scale})
	return {"ok": true, "scale": scale, "gap": gap, "items": items}
