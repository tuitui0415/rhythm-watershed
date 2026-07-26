@tool
class_name FishingEnvironmentZone3D
extends Node3D

@export var profile: Resource
@export_range(0.0, 10000.0, 0.1) var inner_radius := 10.0
@export_range(0.1, 10000.0, 0.1) var outer_radius := 20.0


func influence_at(world_position: Vector3) -> float:
	if outer_radius <= inner_radius:
		return 0.0
	var offset := Vector2(world_position.x - global_position.x, world_position.z - global_position.z)
	var distance := offset.length()
	if distance <= inner_radius:
		return 1.0
	if distance >= outer_radius:
		return 0.0
	return 1.0 - (distance - inner_radius) / (outer_radius - inner_radius)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if profile == null:
		warnings.append("Assign profile; FishingEnvironmentZone3D requires a FishingEnvironmentProfile.")
	elif not profile.has_method(&"validate") or not profile.validate().get("ok", false):
		warnings.append("Assign a valid profile; its gameplay or visual values are invalid.")
	if inner_radius < 0.0 or outer_radius <= inner_radius:
		warnings.append("Use inner_radius >= 0 and outer_radius > inner_radius.")
	return warnings
