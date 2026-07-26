@tool
class_name FishingWorldDemoContent
extends Node

const FlowSettings = preload(
	"res://scripts/fishing/fishing_flow_settings.gd")
const DefaultStrategyCatalog = preload(
	"res://data/demo_strategy_catalog.tres")

@export var strategy_catalog: Resource = DefaultStrategyCatalog

var _settings: RefCounted


func _init() -> void:
	var created: Dictionary = FlowSettings.create(
		70_000, 140_000, 150_000, 2, 0, 2_000_000,
		4, 750_000, 100.0, 10.0, 5.0, 5.0,
		{&"perfect": 1.0, &"good": 0.75, &"miss": 0.5})
	assert(created.get("ok", false),
		"FishingWorldDemoContent: flow settings are invalid.")
	_settings = created.get("value")


func settings() -> RefCounted:
	return _settings


func catalog() -> Dictionary:
	if not _strategy_valid():
		return {}
	return strategy_catalog.fish_catalog()


func rod_ids() -> Array[StringName]:
	if not _strategy_valid():
		return []
	return [&"steady", &"responsive"]


func rod_for(id: StringName) -> RefCounted:
	if not _strategy_valid():
		return null
	return strategy_catalog.rods().get(id)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not _strategy_valid():
		warnings.append("Assign the valid shared Demo strategy catalog.")
		return warnings
	var rods: Dictionary = strategy_catalog.rods()
	if rods.keys() != [&"responsive", &"steady"]:
		warnings.append("Provide both Demo rods through the shared catalog.")
	for id in rods:
		var rod: RefCounted = rods[id]
		if not rod.validate().get("ok", false) \
				or rod.cast_pattern.size() <= 1 \
				or rod.reel_pattern.size() <= 1:
			warnings.append(
				"Rod %s must use valid non-trivial cast and reel spells." % id)
	return warnings


func _strategy_valid() -> bool:
	return strategy_catalog != null \
		and strategy_catalog.has_method(&"validate") \
		and strategy_catalog.has_method(&"fish_catalog") \
		and strategy_catalog.has_method(&"rods") \
		and strategy_catalog.validate().get("ok", false)
