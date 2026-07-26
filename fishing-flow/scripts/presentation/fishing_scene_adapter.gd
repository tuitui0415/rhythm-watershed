extends Node3D

const FishingFlowScript = preload("res://scripts/fishing/fishing_flow.gd")
const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")
const FishingFlowSettingsScript = preload("res://scripts/fishing/fishing_flow_settings.gd")
const FishingRodScript = preload("res://scripts/fishing/fishing_rod.gd")
const FishDefinitionScript = preload("res://scripts/fishing/fish_definition.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const TemporaryCatchStoreScript = preload("res://scripts/application/temporary_catch_store.gd")

const FIXTURE_DOMAIN_HOOKED_CUE_US := 750_000

@export var card_spacing := 1.35
@export var card_shake_amount := 0.18
@export var card_transition_offset := 0.32
@export var player_stamina_color := Color("4fd1a5")
@export var fish_stamina_color := Color("f78c6b")
@export var card_color := Color("e7d7a8")
@export var changed_card_color := Color("f6b26b")
@export var hooked_cue_duration_s := 0.75

@onready var card_row: Node3D = $CardRow
@onready var player_stamina: MeshInstance3D = $PlayerStamina
@onready var fish_stamina: MeshInstance3D = $FishStamina
@onready var hooked_cue: Label3D = $HookedCue
@onready var hooked_cue_timer: Timer = $HookedCueTimer
@onready var float_marker: MeshInstance3D = $Float

var flow: RefCounted
var catch_store: RefCounted
var presentation_card_types: Array[StringName] = []
var struggle_active := false
var card_transition_active := false
var hooked_cue_active := false
var reveal_active := false
var _test_time_enabled := false
var _test_time_us := 0
var _application_focus_paused := false


func _ready() -> void:
	catch_store = TemporaryCatchStoreScript.new()
	_duplicate_presentation_materials()
	_set_stamina_marker_color(player_stamina, player_stamina_color)
	_set_stamina_marker_color(fish_stamina, fish_stamina_color)
	_refresh_card_layout([])
	restart_fixture(Time.get_ticks_usec())


func _process(_delta: float) -> void:
	apply_advance(flow.advance_to(_input_timestamp_us()))


func _notification(what: int) -> void:
	if flow == null:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _application_focus_paused:
			return
		var paused: Dictionary = flow.pause(_input_timestamp_us(), true)
		apply_advance(paused)
		if paused.get("ok", false) and flow.get_state() != &"boat_ready":
			_application_focus_paused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if not _application_focus_paused:
			return
		var resumed: Dictionary = flow.resume(_input_timestamp_us(), true)
		if resumed.get("ok", false):
			_application_focus_paused = false


func _unhandled_input(event: InputEvent) -> void:
	if flow == null or not _is_fishing_action(event):
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	var edge := RhythmInputEvent.EDGE_PRESS if event.is_pressed() else RhythmInputEvent.EDGE_RELEASE
	flow.queue_input(RhythmInputEvent.new(_input_timestamp_us(), edge, false))


func _is_fishing_action(event: InputEvent) -> bool:
	if event is InputEventAction:
		return (event as InputEventAction).action == &"fishing_action"
	return InputMap.has_action(&"fishing_action") and event.is_action(&"fishing_action")


func set_time_for_test(timestamp_us: int) -> void:
	_test_time_enabled = true
	_test_time_us = timestamp_us


func restart_fixture_for_test(start_us: int) -> void:
	set_time_for_test(start_us)
	restart_fixture(start_us)


func restart_fixture(start_us: int) -> void:
	_application_focus_paused = false
	flow = FishingFlowScript.new(_fixture_settings(), _fixture_catalog())
	flow.begin(start_us, _fixture_environment(), _fixture_rod(), 42)


func apply_advance(advanced: Dictionary) -> void:
	if advanced.is_empty():
		return
	apply_events(advanced.get("events", []))
	var catch_result: Dictionary = advanced.get("catch_result", {})
	if not catch_result.is_empty():
		catch_store.accept(catch_result)


func apply_events(events: Array) -> void:
	for event in events:
		var semantic_event: Dictionary = event
		match semantic_event.get("type", &""):
			&"struggle_started":
				struggle_active = true
				card_row.rotation.z = card_shake_amount
			&"cards_will_change":
				presentation_card_types.assign(semantic_event.get("next_cards", []))
				card_transition_active = true
				_refresh_card_layout(semantic_event.get("indices", []))
			&"stamina_changed":
				_set_stamina_marker_ratio(player_stamina, float(semantic_event.get("player_stamina", 100.0)) / 100.0)
				_set_stamina_marker_ratio(fish_stamina, float(semantic_event.get("fish_stamina", 100.0)) / 100.0)
			&"hooked":
				hooked_cue_active = true
				hooked_cue.visible = true
				hooked_cue_timer.wait_time = hooked_cue_duration_s
				hooked_cue_timer.start()
				$Rod.rotation.z = -card_shake_amount
			&"fish_revealed":
				reveal_active = true
				float_marker.visible = false


func _on_hooked_cue_timer_timeout() -> void:
	hooked_cue_active = false
	hooked_cue.visible = false


func _input_timestamp_us() -> int:
	return _test_time_us if _test_time_enabled else Time.get_ticks_usec()


func _refresh_card_layout(indices: Array) -> void:
	for index in card_row.get_child_count():
		var card := card_row.get_child(index) as MeshInstance3D
		card.position.x = (float(index) - 1.5) * card_spacing
		card.position.z = card_transition_offset if index in indices else 0.0
		_set_card_color(card, changed_card_color if index in indices else card_color)


func _duplicate_presentation_materials() -> void:
	for child in card_row.get_children():
		var card := child as MeshInstance3D
		card.material_override = card.material_override.duplicate()
	player_stamina.material_override = player_stamina.material_override.duplicate()
	fish_stamina.material_override = fish_stamina.material_override.duplicate()


func _set_stamina_marker_ratio(marker: MeshInstance3D, ratio: float) -> void:
	marker.scale.x = maxf(0.01, clampf(ratio, 0.0, 1.0))


func _set_stamina_marker_color(marker: MeshInstance3D, color: Color) -> void:
	var material := marker.material_override as StandardMaterial3D
	if material != null:
		material.albedo_color = color


func _set_card_color(card: MeshInstance3D, color: Color) -> void:
	var material := card.material_override as StandardMaterial3D
	if material != null:
		material.albedo_color = color


func _fixture_catalog() -> Dictionary:
	var fish := FishDefinitionScript.create(&"fixture_carp", 1.0, 0.5, Vector2(100.0, 100.0),
		Vector2(1.0, 1.0), Vector2(2.0, 2.0), 10, Vector2i(1, 1), [&"rest"], [&"double"])
	return {&"fixture_carp": fish.value}


func _fixture_environment() -> RefCounted:
	return FishingEnvironmentScript.create(&"fixture_lake", 60, 4, &"tap", 0, 4_000_000, 0, 1.0, 0.0, 0.0,
		{&"fixture_carp": 1.0}).value


func _fixture_rod() -> RefCounted:
	return FishingRodScript.create(&"fixture_rod", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap"], 1.5).value


func _fixture_settings() -> RefCounted:
	return FishingFlowSettingsScript.create(70_000, 140_000, 150_000, 2, 0, 2_000_000, 2,
		FIXTURE_DOMAIN_HOOKED_CUE_US, 100.0, 10.0, 5.0, 5.0,
		{&"perfect": 1.0, &"good": 0.75, &"miss": 0.5}).value
