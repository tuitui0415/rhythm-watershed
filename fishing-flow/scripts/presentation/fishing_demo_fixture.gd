class_name FishingDemoFixture
extends RefCounted

const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")
const FishingFlowSettingsScript = preload("res://scripts/fishing/fishing_flow_settings.gd")
const FishingRodScript = preload("res://scripts/fishing/fishing_rod.gd")
const FishDefinitionScript = preload("res://scripts/fishing/fish_definition.gd")


static func build() -> Dictionary:
	var fish_created := FishDefinitionScript.create(&"fixture_carp", 1.0, 0.5, Vector2(100.0, 100.0),
		Vector2(1.0, 1.0), Vector2(2.0, 2.0), 10, Vector2i(1, 1), [&"rest"], [&"double"])
	assert(fish_created.get("ok", false), "FishingDemoFixture: fixture fish creation failed: %s" % fish_created.get("error", &"unknown"))
	var environment_created := FishingEnvironmentScript.create(&"fixture_lake", 60, 4, &"tap", 0,
		4_000_000, 0, 1.0, 0.0, 0.0, {&"fixture_carp": 1.0})
	assert(environment_created.get("ok", false), "FishingDemoFixture: fixture environment creation failed: %s" % environment_created.get("error", &"unknown"))
	var rod_created := FishingRodScript.create(&"fixture_rod", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap"], 1.5)
	assert(rod_created.get("ok", false), "FishingDemoFixture: fixture rod creation failed: %s" % rod_created.get("error", &"unknown"))
	var settings_created := FishingFlowSettingsScript.create(70_000, 140_000, 150_000, 2, 0, 2_000_000,
		4, 750_000, 100.0, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5})
	assert(settings_created.get("ok", false), "FishingDemoFixture: fixture settings creation failed: %s" % settings_created.get("error", &"unknown"))
	return {"environment": environment_created.value, "rod": rod_created.value,
		"catalog": {&"fixture_carp": fish_created.value}, "settings": settings_created.value}
