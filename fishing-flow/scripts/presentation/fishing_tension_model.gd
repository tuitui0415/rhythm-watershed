class_name FishingTensionModel
extends RefCounted


static func evaluate(player_ratio: float, fish_ratio: float,
		player_delta_ratio: float, fish_delta_ratio: float,
		base_impulse: float, low_stamina_multiplier: float) -> Dictionary:
	var player := clampf(player_ratio, 0.0, 1.0)
	var fish := clampf(fish_ratio, 0.0, 1.0)
	var total := player + fish
	var equilibrium := clampf((player - fish) / maxf(total, 0.000001), -1.0, 1.0)
	var remaining := clampf(total * 0.5, 0.0, 1.0)
	var urgency := lerpf(maxf(low_stamina_multiplier, 1.0), 1.0, remaining)
	var damage_direction := maxf(-fish_delta_ratio, 0.0) - maxf(-player_delta_ratio, 0.0)
	return {
		"equilibrium": equilibrium,
		"impulse": clampf(damage_direction * maxf(base_impulse, 0.0) * urgency, -1.0, 1.0),
	}
