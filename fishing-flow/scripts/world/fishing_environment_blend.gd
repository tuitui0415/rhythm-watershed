class_name FishingEnvironmentBlend
extends RefCounted


static func sample(profiles: Array, weights: Array) -> Dictionary:
	if profiles.is_empty() or profiles.size() != weights.size():
		return {"ok": false, "error": &"invalid_sources"}
	var total := 0.0
	for index in profiles.size():
		var profile: Variant = profiles[index]
		if profile == null or not profile.has_method(&"validate"):
			return {"ok": false, "error": &"invalid_profile"}
		var checked: Dictionary = profile.validate()
		if not checked.get("ok", false):
			return checked
		var weight: Variant = weights[index]
		if not (weight is float or weight is int) or not is_finite(float(weight)) or float(weight) < 0.0:
			return {"ok": false, "error": &"invalid_weight"}
		total += float(weight)
	if total <= 0.0:
		return {"ok": false, "error": &"zero_weight"}

	var normalized: Array[float] = []
	for weight in weights:
		normalized.append(float(weight) / total)
	var dominant := 0
	for index in range(1, profiles.size()):
		if _dominates(profiles[index], normalized[index], profiles[dominant], normalized[dominant]):
			dominant = index

	var bpm := 0.0
	var water_color := Color(0.0, 0.0, 0.0, 0.0)
	var wave_speed := Vector2.ZERO
	var wave_scale := 0.0
	var flow_direction := Vector2.ZERO
	var fog_density := 0.0
	var ambience_volume_db := 0.0
	var ambient_light_color := Color(0.0, 0.0, 0.0, 0.0)
	var ambient_light_energy := 0.0
	for index in profiles.size():
		var profile: Variant = profiles[index]
		var weight := normalized[index]
		bpm += float(profile.bpm) * weight
		water_color += profile.water_color * weight
		wave_speed += profile.wave_speed * weight
		wave_scale += float(profile.wave_scale) * weight
		flow_direction += profile.flow_direction * weight
		fog_density += float(profile.fog_density) * weight
		ambience_volume_db += float(profile.ambience_volume_db) * weight
		ambient_light_color += profile.ambient_light_color * weight
		ambient_light_energy += float(profile.ambient_light_energy) * weight

	var discrete: Variant = profiles[dominant]
	return {"ok": true, "value": {
		"bpm": bpm,
		"dominant_profile": discrete,
		"beats_per_segment": discrete.beats_per_segment,
		"waiting_card": discrete.waiting_card,
		"fish_weights": discrete.fish_weights.duplicate(true),
		"min_wait_us": discrete.min_wait_us,
		"max_wait_us": discrete.max_wait_us,
		"perfect_bonus_beats": discrete.perfect_bonus_beats,
		"bite_base_chance": discrete.bite_base_chance,
		"bite_perfect_bonus": discrete.bite_perfect_bonus,
		"bite_good_bonus": discrete.bite_good_bonus,
		"water_color": water_color,
		"wave_speed": wave_speed,
		"wave_scale": wave_scale,
		"flow_direction": flow_direction,
		"fog_density": fog_density,
		"ambience_volume_db": ambience_volume_db,
		"ambient_light_color": ambient_light_color,
		"ambient_light_energy": ambient_light_energy,
	}}


static func _dominates(candidate: Variant, candidate_weight: float,
		current: Variant, current_weight: float) -> bool:
	if not is_equal_approx(candidate_weight, current_weight):
		return candidate_weight > current_weight
	if candidate.priority != current.priority:
		return candidate.priority < current.priority
	return String(candidate.id) < String(current.id)
