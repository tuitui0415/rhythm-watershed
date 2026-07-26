class_name CatchResult
extends RefCounted

var _snapshot: Dictionary

@warning_ignore("shadowed_variable", "shadowed_global_identifier")
static func create(hidden_fish: Dictionary, rod_id: StringName, environment_id: StringName,
		distance: StringName, integrity: float, seed: int) -> CatchResult:
	var result := new()
	result._snapshot = hidden_fish.duplicate(true)
	result._snapshot["rod_id"] = rod_id
	result._snapshot["environment_id"] = environment_id
	result._snapshot["distance"] = distance
	result._snapshot["integrity"] = clampf(integrity, 0.0, 1.0)
	result._snapshot["seed"] = seed
	result._snapshot["sale_price"] = maxi(1, int(round(result._snapshot.base_price * result._snapshot.weight_multiplier * result._snapshot.integrity)))
	return result


func snapshot() -> Dictionary:
	return _snapshot.duplicate(true)
