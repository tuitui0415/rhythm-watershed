@tool
class_name FishingDemoStrategyCatalog
extends Resource

const Fish = preload("res://scripts/fishing/fish_definition.gd")
const Rod = preload("res://scripts/fishing/fishing_rod.gd")
const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")
const DockStrategyQueriesScript = preload("res://scripts/application/dock_strategy_queries.gd")

@export var fish_records: Array = []
@export var rod_records: Array = []
@export var environment_records: Array = []


func validate() -> Dictionary:
	var fish_built: Dictionary = _build_fish()
	if not fish_built.ok:
		return fish_built
	var rod_built: Dictionary = _build_rods()
	if not rod_built.ok:
		return rod_built
	var environment_built: Dictionary = _build_environments()
	if not environment_built.ok:
		return environment_built
	for environment in environment_built.value.values():
		for fish_id in environment.fish_weights:
			if not fish_built.value.has(fish_id):
				return {"ok": false, "error": &"unknown_environment_fish"}
		var common: Dictionary = DockStrategyQueriesScript.common_fish(environment, [])
		if not common.ok:
			return common
	return {"ok": true}


func fish_catalog() -> Dictionary:
	var built: Dictionary = _build_fish()
	return built.value.duplicate(true) if built.ok else {}


func rods() -> Dictionary:
	var built: Dictionary = _build_rods()
	return built.value.duplicate(true) if built.ok else {}


func rod_prices() -> Dictionary:
	var result := {}
	for record in rod_records:
		result[record.get("id", &"")] = int(record.get("price", -1))
	return _sorted_dictionary(result)


func environments() -> Dictionary:
	var built: Dictionary = _build_environments()
	return built.value.duplicate(true) if built.ok else {}


func _build_fish() -> Dictionary:
	var result := {}
	for record in fish_records:
		var built: Dictionary = Fish.create(record.get("id", &""),
			float(record.get("stability", -1.0)), float(record.get("temperament", -1.0)),
			record.get("stamina_range", Vector2.ZERO),
			record.get("size_range", Vector2.ZERO),
			record.get("weight_range", Vector2.ZERO),
			int(record.get("base_price", 0)),
			record.get("mutation_range", Vector2i(-1, -1)),
			record.get("gentle_cards", []), record.get("aggressive_cards", []))
		if not built.ok:
			return built
		if result.has(built.value.id):
			return {"ok": false, "error": &"duplicate_fish_id"}
		result[built.value.id] = built.value
	return {"ok": not result.is_empty(), "value": _sorted_dictionary(result),
		"error": &"empty_fish_catalog" if result.is_empty() else &""}


func _build_rods() -> Dictionary:
	var result := {}
	for record in rod_records:
		var built: Dictionary = Rod.create(record.get("id", &""),
			record.get("cast_pattern", []), record.get("reel_pattern", []),
			record.get("specialist_cards", []),
			float(record.get("damage_multiplier", 0.0)))
		if not built.ok:
			return built
		if int(record.get("price", -1)) < 0:
			return {"ok": false, "error": &"invalid_rod_price"}
		if result.has(built.value.id):
			return {"ok": false, "error": &"duplicate_rod_id"}
		result[built.value.id] = built.value
	return {"ok": not result.is_empty(), "value": _sorted_dictionary(result),
		"error": &"empty_rod_catalog" if result.is_empty() else &""}


func _build_environments() -> Dictionary:
	var result := {}
	for record in environment_records:
		var built: Dictionary = FishingEnvironmentScript.create(record.get("id", &""),
			int(record.get("bpm", 0)), int(record.get("beats_per_segment", 0)),
			record.get("waiting_card", &""), int(record.get("min_wait_us", -1)),
			int(record.get("max_wait_us", -1)),
			int(record.get("perfect_bonus_beats", -1)),
			float(record.get("bite_base_chance", -1.0)),
			float(record.get("bite_perfect_bonus", -1.0)),
			float(record.get("bite_good_bonus", -1.0)),
			record.get("fish_weights", {}))
		if not built.ok:
			return built
		if result.has(built.value.id):
			return {"ok": false, "error": &"duplicate_environment_id"}
		result[built.value.id] = built.value
	return {"ok": not result.is_empty(), "value": _sorted_dictionary(result),
		"error": &"empty_environment_catalog" if result.is_empty() else &""}


func _sorted_dictionary(source: Dictionary) -> Dictionary:
	var keys: Array = source.keys()
	keys.sort_custom(func(left: Variant, right: Variant) -> bool:
		return String(left) < String(right))
	var result := {}
	for key in keys:
		result[key] = source[key]
	return result
