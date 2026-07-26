class_name FishingEnvironmentSnapshotFactory
extends RefCounted

const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")

const REQUIRED_KEYS := [
	"bpm", "dominant_profile", "beats_per_segment", "waiting_card", "fish_weights",
	"min_wait_us", "max_wait_us", "perfect_bonus_beats", "bite_base_chance",
	"bite_perfect_bonus", "bite_good_bonus", "water_color", "wave_speed",
	"wave_scale", "flow_direction", "fog_density", "ambience_volume_db",
	"ambient_light_color", "ambient_light_energy",
]


static func create(blended_sample: Dictionary) -> Dictionary:
	for key in REQUIRED_KEYS:
		if not blended_sample.has(key):
			return {"ok": false, "error": &"invalid_blended_sample"}
	var profile: Variant = blended_sample.dominant_profile
	if profile == null or not (profile.get("id") is StringName):
		return {"ok": false, "error": &"invalid_blended_sample"}
	if not blended_sample.fish_weights is Dictionary:
		return {"ok": false, "error": &"invalid_blended_sample"}
	var domain: Dictionary = FishingEnvironmentScript.create(
		profile.id,
		roundi(float(blended_sample.bpm)),
		int(blended_sample.beats_per_segment),
		blended_sample.waiting_card,
		int(blended_sample.min_wait_us),
		int(blended_sample.max_wait_us),
		int(blended_sample.perfect_bonus_beats),
		float(blended_sample.bite_base_chance),
		float(blended_sample.bite_perfect_bonus),
		float(blended_sample.bite_good_bonus),
		blended_sample.fish_weights.duplicate(true)
	)
	if not domain.get("ok", false):
		return domain
	var visual_snapshot := {
		"profile_id": profile.id,
		"bpm": roundi(float(blended_sample.bpm)),
		"water_color": blended_sample.water_color,
		"wave_speed": blended_sample.wave_speed,
		"wave_scale": float(blended_sample.wave_scale),
		"flow_direction": blended_sample.flow_direction,
		"fog_density": float(blended_sample.fog_density),
		"ambience_volume_db": float(blended_sample.ambience_volume_db),
		"ambient_light_color": blended_sample.ambient_light_color,
		"ambient_light_energy": float(blended_sample.ambient_light_energy),
	}.duplicate(true)
	return {
		"ok": true,
		"domain_environment": domain.value,
		"visual_snapshot": visual_snapshot,
		"profile_id": profile.id,
	}
