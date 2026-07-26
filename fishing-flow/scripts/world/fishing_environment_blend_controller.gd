@tool
class_name FishingEnvironmentBlendController
extends Node

const BlendScript = preload("res://scripts/world/fishing_environment_blend.gd")

@export_node_path("Node3D") var sample_target_path: NodePath
@export var zone_paths: Array[NodePath] = []
@export var water_mesh_paths: Array[NodePath] = []
@export_node_path("WorldEnvironment") var world_environment_path: NodePath
@export_node_path("AudioStreamPlayer") var ambience_player_path: NodePath
@export_range(0.01, 1000.0, 0.01) var blend_response := 4.0

var _current_sample: Dictionary = {}
var _frozen := false
var _reported_errors: Dictionary = {}


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var updated := update_sample(delta)
	if not updated.get("ok", false):
		_report_once(updated.get("error", &"sample_failed"))


func sample_now() -> Dictionary:
	var target := get_node_or_null(sample_target_path) as Node3D
	if target == null:
		return {"ok": false, "error": &"missing_sample_target"}
	if zone_paths.is_empty():
		return {"ok": false, "error": &"missing_zones"}
	var profiles: Array = []
	var weights: Array = []
	for path in zone_paths:
		var zone: Node = get_node_or_null(path)
		if zone == null or not zone.has_method(&"influence_at") or zone.get("profile") == null:
			return {"ok": false, "error": &"invalid_zone"}
		profiles.append(zone.get("profile"))
		weights.append(float(zone.call(&"influence_at", target.global_position)))
	return BlendScript.sample(profiles, weights)


func update_sample(delta: float) -> Dictionary:
	if _frozen and not _current_sample.is_empty():
		_apply_visual(_current_sample)
		return {"ok": true, "value": _current_sample.duplicate(true)}
	var sampled := sample_now()
	if not sampled.get("ok", false):
		return sampled
	var raw: Dictionary = sampled.value
	if _current_sample.is_empty():
		_current_sample = raw.duplicate(true)
	else:
		var alpha := 1.0 - exp(-blend_response * maxf(delta, 0.0))
		var blended := raw.duplicate(true)
		for key in [&"bpm", &"wave_scale", &"fog_density", &"ambience_volume_db",
				&"ambient_light_energy"]:
			blended[key] = lerpf(float(_current_sample.get(key, raw[key])), float(raw[key]), alpha)
		for key in [&"water_color", &"wave_speed", &"flow_direction", &"ambient_light_color"]:
			blended[key] = _current_sample.get(key, raw[key]).lerp(raw[key], alpha)
		_current_sample = blended
	_apply_visual(_current_sample)
	return {"ok": true, "value": _current_sample.duplicate(true)}


func set_frozen(value: bool) -> void:
	_frozen = value


func is_frozen() -> bool:
	return _frozen


func current_sample() -> Dictionary:
	return _current_sample.duplicate(true)


func _apply_visual(sample: Dictionary) -> void:
	for path in water_mesh_paths:
		var geometry := get_node_or_null(path) as GeometryInstance3D
		if geometry == null:
			continue
		var material := geometry.material_override as ShaderMaterial
		if material == null:
			continue
		material.set_shader_parameter(&"shallow_color", sample.water_color)
		material.set_shader_parameter(&"wave_speed", sample.wave_speed)
		material.set_shader_parameter(&"wave_scale", sample.wave_scale)
		material.set_shader_parameter(&"flow_direction", sample.flow_direction)
	var world := get_node_or_null(world_environment_path) as WorldEnvironment
	if world != null and world.environment != null:
		world.environment.fog_enabled = float(sample.fog_density) > 0.0
		world.environment.fog_density = float(sample.fog_density)
		world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		world.environment.ambient_light_color = sample.ambient_light_color
		world.environment.ambient_light_energy = float(sample.ambient_light_energy)
	var ambience := get_node_or_null(ambience_player_path) as AudioStreamPlayer
	if ambience != null:
		ambience.volume_db = float(sample.ambience_volume_db)
		ambience.pitch_scale = clampf(float(sample.bpm) / 60.0, 0.25, 4.0)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if sample_target_path.is_empty() or not get_node_or_null(sample_target_path) is Node3D:
		warnings.append("Assign sample_target_path to the canoe or another Node3D sampling target.")
	if zone_paths.is_empty():
		warnings.append("Assign zone_paths with at least one FishingEnvironmentZone3D.")
	else:
		for index in zone_paths.size():
			var zone := get_node_or_null(zone_paths[index])
			if zone == null or not zone.has_method(&"influence_at") or zone.get("profile") == null:
				warnings.append("zone_paths[%d] must point to a configured FishingEnvironmentZone3D." % index)
	for index in water_mesh_paths.size():
		if not get_node_or_null(water_mesh_paths[index]) is GeometryInstance3D:
			warnings.append("water_mesh_paths[%d] must point to a GeometryInstance3D." % index)
	if not world_environment_path.is_empty() and not get_node_or_null(world_environment_path) is WorldEnvironment:
		warnings.append("world_environment_path must point to a WorldEnvironment or remain empty.")
	if not ambience_player_path.is_empty() and not get_node_or_null(ambience_player_path) is AudioStreamPlayer:
		warnings.append("ambience_player_path must point to an AudioStreamPlayer or remain empty.")
	if blend_response <= 0.0:
		warnings.append("Use a positive blend_response.")
	return warnings


func _report_once(error: StringName) -> void:
	if _reported_errors.has(error):
		return
	_reported_errors[error] = true
	push_error("FishingEnvironmentBlendController: %s" % error)
