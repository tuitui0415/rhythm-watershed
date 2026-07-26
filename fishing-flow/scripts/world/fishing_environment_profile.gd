@tool
class_name FishingEnvironmentProfile
extends Resource

const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")

@export var id: StringName = &"environment"
@export var priority := 0
@export_range(1, 300, 1) var bpm := 60
@export_range(1, 16, 1) var beats_per_segment := 4
@export var waiting_card: StringName = &"tap"
@export var min_wait_us := 4_000_000
@export var max_wait_us := 10_000_000
@export_range(0, 16, 1) var perfect_bonus_beats := 1
@export_range(0.0, 1.0, 0.01) var bite_base_chance := 0.2
@export_range(0.0, 1.0, 0.01) var bite_perfect_bonus := 0.15
@export_range(0.0, 1.0, 0.01) var bite_good_bonus := 0.05
@export var fish_weights: Dictionary = {&"fixture_carp": 1.0}

@export_group("Visual Snapshot")
@export var water_color := Color("45a6a6")
@export var wave_speed := Vector2(0.035, 0.018)
@export_range(0.0, 2.0, 0.01) var wave_scale := 0.16
@export var flow_direction := Vector2.RIGHT
@export_range(0.0, 1.0, 0.001) var fog_density := 0.01
@export_range(-80.0, 24.0, 0.5) var ambience_volume_db := -12.0
@export var ambient_light_color := Color("d9eef3")
@export_range(0.0, 8.0, 0.01) var ambient_light_energy := 0.75


func validate() -> Dictionary:
	var domain: Dictionary = to_domain_environment()
	if not domain.get("ok", false):
		return domain
	if beats_per_segment < 3:
		return {"ok": false, "error": &"unsafe_mutation_segment_length"}
	if not is_finite(wave_scale) or wave_scale < 0.0:
		return {"ok": false, "error": &"invalid_wave_scale"}
	if not _finite_vector(wave_speed) or not _finite_vector(flow_direction):
		return {"ok": false, "error": &"invalid_wave_vector"}
	if not is_finite(fog_density) or fog_density < 0.0:
		return {"ok": false, "error": &"invalid_fog_density"}
	if not is_finite(ambience_volume_db):
		return {"ok": false, "error": &"invalid_ambience_volume"}
	if not is_finite(ambient_light_energy) or ambient_light_energy < 0.0:
		return {"ok": false, "error": &"invalid_ambient_light"}
	return {"ok": true}


func to_domain_environment() -> Dictionary:
	return FishingEnvironmentScript.create(
		id, bpm, beats_per_segment, waiting_card, min_wait_us, max_wait_us,
		perfect_bonus_beats, bite_base_chance, bite_perfect_bonus, bite_good_bonus,
		fish_weights.duplicate(true)
	)


func visual_values() -> Dictionary:
	return {
		"water_color": water_color,
		"wave_speed": wave_speed,
		"wave_scale": wave_scale,
		"flow_direction": flow_direction,
		"fog_density": fog_density,
		"ambience_volume_db": ambience_volume_db,
		"ambient_light_color": ambient_light_color,
		"ambient_light_energy": ambient_light_energy,
	}.duplicate(true)


func _finite_vector(value: Vector2) -> bool:
	return is_finite(value.x) and is_finite(value.y)
