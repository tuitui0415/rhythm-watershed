class_name FishingAttemptContext
extends RefCounted

var environment: RefCounted
var rod: RefCounted
@warning_ignore("shadowed_global_identifier")
var seed: int
var cast_distance: StringName = &""
var hidden_fish: Dictionary = {}
var player_stamina: float = 0.0
var player_stamina_max: float = 0.0
var fish_stamina: float = 0.0
var fish_stamina_max: float = 0.0
var current_cards: Array = []
var wait_started_us: int = 0
var wait_elapsed_us: int = 0
var phase_results: Dictionary = {}
var struggle_results: Array = []
var reel_results: Array = []
var struggle_segment_index: int = 0


func _init(value_environment: RefCounted, value_rod: RefCounted, value_seed: int, stamina_max: float) -> void:
	environment = FishingEnvironment.create(
		value_environment.id, value_environment.bpm, value_environment.beats_per_segment,
		value_environment.waiting_card, value_environment.min_wait_us, value_environment.max_wait_us,
		value_environment.perfect_bonus_beats, value_environment.bite_base_chance,
		value_environment.bite_perfect_bonus, value_environment.bite_good_bonus,
		value_environment.fish_weights.duplicate(true)
	).value
	rod = FishingRod.create(
		value_rod.id, value_rod.cast_pattern.duplicate(true), value_rod.reel_pattern.duplicate(true),
		value_rod.specialist_cards.duplicate(true), value_rod.damage_multiplier
	).value
	seed = value_seed
	player_stamina = stamina_max
	player_stamina_max = stamina_max
