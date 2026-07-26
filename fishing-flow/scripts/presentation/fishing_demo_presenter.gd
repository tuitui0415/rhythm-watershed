class_name FishingDemoPresenter
extends Node

const FishingBeatPresenterScript = preload("res://scripts/presentation/fishing_beat_presenter.gd")
const AUDIO_GUIDE_METHODS: Array[StringName] = [&"apply_commands", &"apply_events",
	&"apply_player_input", &"advance_input_audio", &"reset_input_audio"]

signal outcome_presented(outcome: StringName)

@export_node_path("RhythmCardRail3D") var card_rail_path: NodePath
@export_node_path("FishingAudioGuide") var audio_guide_path: NodePath
@export_node_path("Label3D") var hooked_label_path: NodePath
@export_node_path("Node3D") var player_stamina_path: NodePath
@export_node_path("Node3D") var fish_stamina_path: NodePath
@export_node_path("FishingTensionMeter3D") var tension_meter_path: NodePath
@export_node_path("FishingFirstPersonRig3D") var first_person_rig_path: NodePath
@export_node_path("Node3D") var rod_path: NodePath
@export_node_path("Node3D") var float_path: NodePath
@export_node_path("Node3D") var caught_result_path: NodePath
@export_node_path("Node") var caught_result_presenter_path: NodePath
@export_node_path("Node3D") var recalled_result_path: NodePath
@export_node_path("Node3D") var escaped_result_path: NodePath
@export_node_path("Label3D") var outcome_label_path: NodePath
@export var show_debug_phase_label := false
@export var external_world_beat_audio := false
@export var hooked_punch_scale := 1.45
@export var stage_motion_seconds := 0.18

var hooked_label: Label3D
var _card_rail: Node
var _audio_guide: Node
var _player_stamina: Node3D
var _fish_stamina: Node3D
var _tension_meter: Node
var _first_person_rig: Node
var _rod: Node3D
var _float: Node3D
var _caught_result: Node3D
var _caught_result_presenter: Node
var _recalled_result: Node3D
var _escaped_result: Node3D
var _outcome_label: Label3D
var visible_outcome: StringName = &""
var _beat_presenter := FishingBeatPresenterScript.new()
var _outcome_emitted := false
var _hooked_active := false
var _hooked_tween: Tween
var _reported_wiring_issues: Dictionary = {}
var _hooked_label_instance_id := 0
var _hooked_label_baseline_scale := Vector3.ONE
var _hooked_label_baseline_visible := false
var _rod_instance_id := 0
var _rod_baseline_transform := Transform3D.IDENTITY
var _float_instance_id := 0
var _float_baseline_transform := Transform3D.IDENTITY
var _float_baseline_visible := true
var _result_baseline_visible: Dictionary = {}
var _outcome_label_instance_id := 0
var _outcome_label_baseline_visible := false
var _outcome_label_baseline_text := ""
var _cast_visible := false
var _cast_cards: Array = []
var _cast_progress := -1
var _last_cast_absolute_beat := -1


func _ready() -> void:
	resolve_references()


func resolve_references() -> bool:
	_card_rail = _resolve_command_target(card_rail_path, "card_rail_path", &"apply_commands")
	_audio_guide = _resolve_audio_target(audio_guide_path, "audio_guide_path")
	hooked_label = _resolve_typed_node(hooked_label_path, "hooked_label_path", Label3D, "Label3D") as Label3D
	_tension_meter = _resolve_optional_contract_target(tension_meter_path, "tension_meter_path",
		[&"set_ratios", &"apply_stamina_event"])
	if _tension_meter != null:
		_player_stamina = null
		_fish_stamina = null
		_clear_reported_issue("player_stamina_path")
		_clear_reported_issue("fish_stamina_path")
	else:
		_player_stamina = _resolve_typed_node(player_stamina_path, "player_stamina_path", Node3D, "Node3D") as Node3D
		_fish_stamina = _resolve_typed_node(fish_stamina_path, "fish_stamina_path", Node3D, "Node3D") as Node3D
	_first_person_rig = _resolve_optional_contract_target(first_person_rig_path,
		"first_person_rig_path", [&"apply_event"])
	_rod = _resolve_optional_node(rod_path, "rod_path")
	_float = _resolve_optional_node(float_path, "float_path")
	_caught_result = _resolve_optional_node(caught_result_path, "caught_result_path")
	_caught_result_presenter = _resolve_optional_contract_target(
		caught_result_presenter_path, "caught_result_presenter_path", [&"present"])
	_recalled_result = _resolve_optional_node(recalled_result_path, "recalled_result_path")
	_escaped_result = _resolve_optional_node(escaped_result_path, "escaped_result_path")
	_outcome_label = _resolve_typed_node(outcome_label_path, "outcome_label_path", Label3D, "Label3D") as Label3D
	_capture_baselines()
	return _card_rail != null and _audio_guide != null and hooked_label != null \
		and (_tension_meter != null or (_player_stamina != null and _fish_stamina != null)) \
		and _outcome_label != null


func reset() -> void:
	_beat_presenter.reset()
	reset_input_audio()
	_outcome_emitted = false
	_hooked_active = false
	visible_outcome = &""
	_cast_visible = false
	_cast_cards.clear()
	_cast_progress = -1
	_last_cast_absolute_beat = -1
	_kill_hooked_tween()
	_restore_stage_baselines()
	if hooked_label != null:
		hooked_label.visible = false
	_clear_outcome_visuals()


func present(advanced_value: Dictionary, timing_value: Dictionary, public_value: Dictionary) -> Array[Dictionary]:
	var advanced := advanced_value.duplicate(true)
	var timing := timing_value.duplicate(true)
	var public_snapshot := public_value.duplicate(true)
	if not resolve_references():
		return []
	var events: Array = advanced.get("events", []) if advanced.get("events", []) is Array else []
	var previous_cards: Array = _beat_presenter._last_cards.duplicate(true)
	var base_commands: Array[Dictionary] = _beat_presenter.build_commands(timing, advanced)
	var commands: Array[Dictionary] = _telegraph_commands(events)
	var has_phase_change := base_commands.any(func(command: Dictionary) -> bool:
		return command.get("type", &"") == &"phase_changed"
	)
	_update_stamina(public_snapshot)
	for command in base_commands:
		if command.get("type", &"") == &"cards_changed" \
				and _is_redundant_reveal_cards_changed(command.get("cards", []),
					previous_cards, events, has_phase_change):
			continue
		commands.append(command.duplicate(true))
	var phase_commands := commands.duplicate(true)
	for command in phase_commands:
		if command.get("type", &"") == &"phase_changed":
			if _first_person_rig != null:
				_first_person_rig.call(&"apply_event", command.duplicate(true))
			commands.append({"type": &"row_shake"})
	for value in events:
		if not value is Dictionary:
			continue
		var event: Dictionary = value
		if _first_person_rig != null:
			_first_person_rig.call(&"apply_event", event.duplicate(true))
		if event.get("type", &"") == &"stamina_changed" and _tension_meter != null:
			_tension_meter.call(&"apply_stamina_event", event.duplicate(true))
		match event.get("type", &""):
			&"cast_landed":
				_show_float()
			&"struggle_started":
				if not commands.any(func(command: Dictionary) -> bool:
					return command.get("type", &"") == &"row_shake"
				):
					commands.append({"type": &"row_shake"})
			&"hooked":
				_show_hooked()
			&"fish_revealed":
				_hide_float()
			&"line_recalled", &"fish_escaped":
				_hide_float()
	var outcome := _outcome_from_events(events, advanced.get("catch_result", {}))
	if not outcome.is_empty():
		_show_outcome(outcome, advanced.get("catch_result", {}))
		_hide_hooked()
	else:
		_sync_hooked_phase(public_snapshot)
	_card_rail.call(&"apply_commands", commands.duplicate(true))
	var audio_commands := commands.duplicate(true)
	if external_world_beat_audio:
		audio_commands = audio_commands.filter(func(command: Dictionary) -> bool:
			return command.get("type", &"") != &"beat")
	_audio_guide.call(&"apply_commands", audio_commands)
	if _audio_guide.has_method(&"apply_events"):
		_audio_guide.call(&"apply_events", _events_for_audio(events))
	_emit_outcome_once(events, advanced.get("catch_result", {}))
	return commands.duplicate(true)


func present_world_beats(beats: Array, sailing: bool) -> void:
	if not resolve_references() or not _audio_guide.has_method(&"apply_world_beats"):
		return
	_audio_guide.call(&"apply_world_beats", beats.duplicate(true), sailing)


func present_input_audio(message: Dictionary) -> void:
	if resolve_references():
		_audio_guide.call(&"apply_player_input", message.duplicate(true))


func advance_input_audio(now_us: int) -> void:
	if resolve_references():
		_audio_guide.call(&"advance_input_audio", now_us)


func reset_input_audio() -> void:
	if _audio_guide != null and _audio_guide.has_method(&"reset_input_audio"):
		_audio_guide.call(&"reset_input_audio")


func present_cast(snapshot_value: Dictionary, advanced_value: Dictionary) -> Array[Dictionary]:
	if not resolve_references():
		return []
	var snapshot := snapshot_value.duplicate(true)
	var advanced := advanced_value.duplicate(true)
	var commands: Array[Dictionary] = []
	var is_visible: bool = snapshot.get("visible", false) == true
	if not is_visible:
		if _cast_visible:
			commands.append({"type": &"cards_changed", "cards": []})
		_cast_visible = false
		_cast_cards.clear()
		_cast_progress = -1
		_last_cast_absolute_beat = -1
		_card_rail.call(&"apply_commands", commands)
		return commands
	var cards: Array = snapshot.get("cards", []).duplicate(true) \
		if snapshot.get("cards", []) is Array else []
	var progress := clampi(int(snapshot.get("progress_index", 0)), 0, maxi(cards.size() - 1, 0))
	if not _cast_visible or cards != _cast_cards:
		commands.append({"type": &"cards_changed", "cards": cards.duplicate(true)})
		_cast_cards = cards.duplicate(true)
		_cast_visible = true
		_cast_progress = -1
	var absolute_beat := int(snapshot.get("absolute_beat", -1))
	if absolute_beat >= 0 and absolute_beat != _last_cast_absolute_beat and not cards.is_empty():
		commands.append({"type": &"beat", "absolute_beat": absolute_beat,
			"card_index": progress, "is_downbeat": progress == 0})
		_last_cast_absolute_beat = absolute_beat
	for value in advanced.get("card_results", []):
		if value is Dictionary and value.get("card_index") is int \
				and value.get("grade") is StringName:
			commands.append({"type": &"confirm", "card_index": value.card_index,
				"grade": value.grade})
	if progress != _cast_progress:
		commands.append({"type": &"cursor_to", "card_index": progress})
		_cast_progress = progress
	if advanced.get("reset", false) == true:
		commands.append({"type": &"cursor_to", "card_index": 0})
		_cast_progress = 0
	if advanced.get("matched", false) == true:
		commands.append({"type": &"row_shake"})
	_card_rail.call(&"apply_commands", commands)
	_audio_guide.call(&"apply_commands", commands.filter(func(command: Dictionary) -> bool:
		return command.get("type", &"") != &"beat"))
	return commands.duplicate(true)


func _telegraph_commands(events: Array) -> Array[Dictionary]:
	var commands: Array[Dictionary] = []
	var revealed_indices_by_activation := {}
	for value in events:
		if value is Dictionary and value.get("type", &"") == &"card_change_revealed":
			var index := int(value.get("index", -1))
			var activation_us: Variant = value.get("activation_us", null)
			if index < 0 or not activation_us is int:
				continue
			var revealed_indices: Dictionary = revealed_indices_by_activation.get(activation_us, {})
			revealed_indices[index] = true
			revealed_indices_by_activation[activation_us] = revealed_indices
	for value in events:
		if not value is Dictionary:
			continue
		var event: Dictionary = value
		match event.get("type", &""):
			&"cards_will_change":
				var indices: Array = []
				var activation_us: Variant = event.get("activation_us", null)
				var revealed_indices: Dictionary = revealed_indices_by_activation.get(
					activation_us, {}) if activation_us is int else {}
				var event_indices: Variant = event.get("indices", [])
				if event_indices is Array:
					for index in event_indices:
						if index is int and not revealed_indices.has(index):
							indices.append(index)
				if indices.is_empty():
					continue
				var preview := {"type": &"change_preview", "indices": indices}
				var preview_us: Variant = event.get("preview_us", -1)
				var reveal_us: Variant = event.get("reveal_us", -1)
				if preview_us is int and reveal_us is int and reveal_us > preview_us:
					preview["duration_seconds"] = float(reveal_us - preview_us) / 1_000_000.0
				commands.append(preview)
			&"card_change_revealed":
				commands.append({"type": &"card_revealed",
					"card_index": int(event.get("index", -1)),
					"card": event.get("new_card", null)})
	return commands


func _is_redundant_reveal_cards_changed(cards_value: Variant, previous_cards: Array,
		events: Array, has_phase_change: bool) -> bool:
	if has_phase_change or not cards_value is Array or cards_value.size() != previous_cards.size():
		return false
	var revealed_cards := previous_cards.duplicate(true)
	var applied_reveal := false
	for value in events:
		if not value is Dictionary or value.get("type", &"") != &"card_change_revealed":
			continue
		var index := int(value.get("index", -1))
		var new_card: Variant = value.get("new_card", null)
		if index < 0 or index >= revealed_cards.size() or not new_card is StringName:
			continue
		revealed_cards[index] = new_card
		applied_reveal = true
	return applied_reveal and revealed_cards == cards_value


func _events_for_audio(events: Array) -> Array:
	return events.duplicate(true)


func _emit_outcome_once(events: Array, catch_value: Variant) -> void:
	if _outcome_emitted:
		return
	var outcome := _outcome_from_events(events, catch_value)
	if not outcome.is_empty():
		_outcome_emitted = true
		outcome_presented.emit(outcome)


func _outcome_from_events(events: Array, catch_value: Variant) -> StringName:
	var catch_result: Dictionary = catch_value if catch_value is Dictionary else {}
	for value in events:
		if not value is Dictionary:
			continue
		match (value as Dictionary).get("type", &""):
			&"fish_revealed":
				if not catch_result.is_empty():
					return &"caught"
			&"line_recalled":
				return &"recalled"
			&"fish_escaped":
				return &"escaped"
	return &""


func _show_outcome(outcome: StringName, catch_value: Variant = {}) -> void:
	visible_outcome = outcome
	for node in [_caught_result, _recalled_result, _escaped_result]:
		if node != null:
			node.visible = false
	var selected := _result_node_for(outcome)
	if selected != null:
		selected.visible = true
	if outcome == &"caught" and _caught_result_presenter != null \
			and catch_value is Dictionary:
		var result: Dictionary = _caught_result_presenter.call(
			&"present", (catch_value as Dictionary).duplicate(true))
		if not result.get("ok", false):
			_report_optional_issue("caught_result_presenter_path",
				"FishingDemoPresenter: caught result presentation failed.")
	if _outcome_label != null:
		_outcome_label.visible = outcome != &"caught"
		if _outcome_label.visible:
			_outcome_label.text = String(outcome)
	if _tension_meter != null and _tension_meter.has_method(&"snap_terminal"):
		_tension_meter.call(&"snap_terminal", outcome)
	if _first_person_rig != null and _first_person_rig.has_method(&"show_result"):
		_first_person_rig.call(&"show_result", outcome)


func _result_node_for(outcome: StringName) -> Node3D:
	match outcome:
		&"caught": return _caught_result
		&"recalled": return _recalled_result
		&"escaped": return _escaped_result
	return null


func _sync_hooked_phase(public_snapshot: Dictionary) -> void:
	if not _hooked_active or not public_snapshot.has("state"):
		return
	var state: Variant = public_snapshot.get("state")
	if state is StringName and state != &"hooked_cue":
		_hide_hooked()


func _show_hooked() -> void:
	_hooked_active = true
	_kill_hooked_tween()
	if hooked_label != null:
		hooked_label.visible = true
		hooked_label.scale = _hooked_label_baseline_scale * hooked_punch_scale
	if _rod != null:
		_rod.transform = _rod_baseline_transform
		_rod.rotate_z(-0.12)
	if not is_inside_tree() or stage_motion_seconds <= 0.0:
		return
	_hooked_tween = create_tween()
	_hooked_tween.set_parallel(true)
	_hooked_tween.set_trans(Tween.TRANS_QUAD)
	_hooked_tween.set_ease(Tween.EASE_OUT)
	if hooked_label != null:
		_hooked_tween.tween_property(hooked_label, "scale", _hooked_label_baseline_scale, stage_motion_seconds)
	if _rod != null:
		_hooked_tween.tween_property(_rod, "transform", _rod_baseline_transform, stage_motion_seconds)


func _hide_hooked() -> void:
	_hooked_active = false
	_kill_hooked_tween()
	if hooked_label != null:
		hooked_label.visible = false
		hooked_label.scale = _hooked_label_baseline_scale
	if _rod != null:
		_rod.transform = _rod_baseline_transform


func _hide_float() -> void:
	if _float != null:
		_float.visible = false


func _show_float() -> void:
	if _float != null:
		_float.visible = true


func _update_stamina(public_snapshot: Dictionary) -> void:
	if _tension_meter != null:
		_tension_meter.call(&"set_ratios",
			float(public_snapshot.get("player_stamina_ratio", 0.0)),
			float(public_snapshot.get("fish_stamina_ratio", 0.0)))
		return
	_set_stamina_ratio(_player_stamina, public_snapshot.get("player_stamina_ratio", 0.0))
	_set_stamina_ratio(_fish_stamina, public_snapshot.get("fish_stamina_ratio", 0.0))


func _set_stamina_ratio(target: Node3D, value: Variant) -> void:
	if target == null or not (value is float or value is int):
		return
	target.scale.x = clampf(float(value), 0.0, 1.0)


func _capture_baselines() -> void:
	if hooked_label != null and hooked_label.get_instance_id() != _hooked_label_instance_id:
		_hooked_label_instance_id = hooked_label.get_instance_id()
		_hooked_label_baseline_scale = hooked_label.scale
		_hooked_label_baseline_visible = hooked_label.visible
	if _rod != null and _rod.get_instance_id() != _rod_instance_id:
		_rod_instance_id = _rod.get_instance_id()
		_rod_baseline_transform = _rod.transform
	if _float != null and _float.get_instance_id() != _float_instance_id:
		_float_instance_id = _float.get_instance_id()
		_float_baseline_transform = _float.transform
		_float_baseline_visible = _float.visible
	var active_result_ids: Dictionary = {}
	for node in [_caught_result, _recalled_result, _escaped_result]:
		if node != null:
			var instance_id: int = node.get_instance_id()
			active_result_ids[instance_id] = true
			if not _result_baseline_visible.has(instance_id):
				_result_baseline_visible[instance_id] = node.visible
	for instance_id in _result_baseline_visible.keys():
		if not active_result_ids.has(instance_id):
			_result_baseline_visible.erase(instance_id)
	if _outcome_label != null and _outcome_label.get_instance_id() != _outcome_label_instance_id:
		_outcome_label_instance_id = _outcome_label.get_instance_id()
		_outcome_label_baseline_visible = _outcome_label.visible
		_outcome_label_baseline_text = _outcome_label.text


func _restore_stage_baselines() -> void:
	if hooked_label != null:
		hooked_label.scale = _hooked_label_baseline_scale
		hooked_label.visible = _hooked_label_baseline_visible
	if _rod != null:
		_rod.transform = _rod_baseline_transform
	if _float != null:
		_float.transform = _float_baseline_transform
		_float.visible = _float_baseline_visible
	for node in [_caught_result, _recalled_result, _escaped_result]:
		if node != null:
			node.visible = _result_baseline_visible.get(node.get_instance_id(), false)
	if _outcome_label != null:
		_outcome_label.visible = _outcome_label_baseline_visible
		_outcome_label.text = _outcome_label_baseline_text


func _clear_outcome_visuals() -> void:
	for node in [_caught_result, _recalled_result, _escaped_result]:
		if node != null:
			node.visible = false
	if _outcome_label != null:
		_outcome_label.visible = false
		_outcome_label.text = _outcome_label_baseline_text


func _kill_hooked_tween() -> void:
	if _hooked_tween != null:
		_hooked_tween.kill()
		_hooked_tween = null


func _resolve_command_target(path: NodePath, property_name: String, method_name: StringName) -> Node:
	var node := _resolve_required_path(path, property_name)
	if node == null:
		return null
	if not node.has_method(method_name):
		_report_critical_issue(property_name, "FishingDemoPresenter: %s has wrong type; it must implement %s()." % [property_name, method_name])
		return null
	_clear_reported_issue(property_name)
	return node


func _resolve_audio_target(path: NodePath, property_name: String) -> Node:
	var node := _resolve_required_path(path, property_name)
	if node == null:
		return null
	for method_name in AUDIO_GUIDE_METHODS:
		if not node.has_method(method_name):
			_report_critical_issue(property_name,
				"FishingDemoPresenter: %s has wrong type; it must implement %s." % [property_name, _audio_guide_contract_text()])
			return null
	_clear_reported_issue(property_name)
	return node


func _resolve_typed_node(path: NodePath, property_name: String, expected_type: Variant, type_name: String) -> Node:
	var node := _resolve_required_path(path, property_name)
	if node == null:
		return null
	if not is_instance_of(node, expected_type):
		_report_critical_issue(property_name, "FishingDemoPresenter: %s has wrong type; expected %s." % [property_name, type_name])
		return null
	_clear_reported_issue(property_name)
	return node


func _resolve_required_path(path: NodePath, property_name: String) -> Node:
	if path.is_empty():
		_report_critical_issue(property_name, "FishingDemoPresenter: required %s is empty." % property_name)
		return null
	var node := get_node_or_null(path)
	if node == null:
		_report_critical_issue(property_name, "FishingDemoPresenter: missing critical dependency at %s." % property_name)
		return null
	return node


func _resolve_optional_node(path: NodePath, property_name: String) -> Node3D:
	if path.is_empty():
		_clear_reported_issue(property_name)
		return null
	var node := get_node_or_null(path)
	if not node is Node3D:
		_report_optional_issue(property_name, "FishingDemoPresenter: optional %s must point to an existing Node3D." % property_name)
		return null
	_clear_reported_issue(property_name)
	return node as Node3D


func _resolve_optional_contract_target(path: NodePath, property_name: String,
		methods: Array[StringName]) -> Node:
	if path.is_empty():
		_clear_reported_issue(property_name)
		return null
	var node := get_node_or_null(path)
	if node == null:
		_report_optional_issue(property_name,
			"FishingDemoPresenter: optional %s must point to an existing node." % property_name)
		return null
	for method_name in methods:
		if not node.has_method(method_name):
			_report_optional_issue(property_name,
				"FishingDemoPresenter: optional %s must implement %s()." % [property_name, method_name])
			return null
	_clear_reported_issue(property_name)
	return node


func _report_critical_issue(property_name: String, message: String) -> void:
	if _reported_wiring_issues.has(property_name):
		return
	_reported_wiring_issues[property_name] = true
	_emit_wiring_error(message)


func _report_optional_issue(property_name: String, message: String) -> void:
	if _reported_wiring_issues.has(property_name):
		return
	_reported_wiring_issues[property_name] = true
	_emit_wiring_warning(message)


func _emit_wiring_error(message: String) -> void:
	push_error(message)


func _emit_wiring_warning(message: String) -> void:
	push_warning(message)


func _clear_reported_issue(property_name: String) -> void:
	_reported_wiring_issues.erase(property_name)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	_append_critical_warning(warnings, card_rail_path, "card_rail_path", &"apply_commands")
	_append_audio_warning(warnings, audio_guide_path, "audio_guide_path")
	_append_typed_warning(warnings, hooked_label_path, "hooked_label_path", "Label3D")
	if tension_meter_path.is_empty():
		_append_typed_warning(warnings, player_stamina_path, "player_stamina_path", "Node3D")
		_append_typed_warning(warnings, fish_stamina_path, "fish_stamina_path", "Node3D")
	else:
		_append_contract_warning(warnings, tension_meter_path, "tension_meter_path",
			[&"set_ratios", &"apply_stamina_event"])
	_append_optional_contract_warning(warnings, first_person_rig_path, "first_person_rig_path",
		[&"apply_event"])
	_append_optional_warning(warnings, rod_path, "rod_path")
	_append_optional_warning(warnings, float_path, "float_path")
	_append_optional_warning(warnings, caught_result_path, "caught_result_path")
	_append_optional_contract_warning(warnings, caught_result_presenter_path,
		"caught_result_presenter_path", [&"present"])
	_append_optional_warning(warnings, recalled_result_path, "recalled_result_path")
	_append_optional_warning(warnings, escaped_result_path, "escaped_result_path")
	_append_typed_warning(warnings, outcome_label_path, "outcome_label_path", "Label3D")
	_append_initial_hidden_hooked_warning(warnings)
	_append_initial_hidden_node_warning(warnings, caught_result_path, "caught_result_path")
	_append_initial_hidden_node_warning(warnings, recalled_result_path, "recalled_result_path")
	_append_initial_hidden_node_warning(warnings, escaped_result_path, "escaped_result_path")
	_append_initial_hidden_label_warning(warnings, outcome_label_path, "outcome_label_path")
	if hooked_punch_scale <= 0.0 or stage_motion_seconds <= 0.0:
		warnings.append("Use positive hooked_punch_scale and stage_motion_seconds values.")
	return warnings


func _append_critical_warning(warnings: PackedStringArray, path: NodePath, property_name: String, method_name: StringName) -> void:
	if path.is_empty():
		warnings.append("Assign %s; it is required." % property_name)
		return
	var node := get_node_or_null(path)
	if node == null:
		warnings.append("Assign %s to an existing required node." % property_name)
	elif not node.has_method(method_name):
		warnings.append("%s has wrong type; it must implement %s()." % [property_name, method_name])


func _append_typed_warning(warnings: PackedStringArray, path: NodePath, property_name: String, type_name: String) -> void:
	if path.is_empty():
		warnings.append("Assign %s to a %s; it is required." % [property_name, type_name])
		return
	var node := get_node_or_null(path)
	if node == null:
		warnings.append("Assign %s to an existing %s." % [property_name, type_name])
	elif (type_name == "Label3D" and not node is Label3D) or (type_name == "Node3D" and not node is Node3D):
		warnings.append("%s has wrong type; expected %s." % [property_name, type_name])


func _append_audio_warning(warnings: PackedStringArray, path: NodePath, property_name: String) -> void:
	if path.is_empty():
		warnings.append("Assign %s; it is required." % property_name)
		return
	var node := get_node_or_null(path)
	if node == null:
		warnings.append("Assign %s to an existing required node." % property_name)
	else:
		for method_name in AUDIO_GUIDE_METHODS:
			if not node.has_method(method_name):
				warnings.append("%s has wrong type; it must implement %s." % [property_name, _audio_guide_contract_text()])
				return


func _audio_guide_contract_text() -> String:
	return "apply_commands(), apply_events(), apply_player_input(), advance_input_audio(), and reset_input_audio()"


func _append_optional_warning(warnings: PackedStringArray, path: NodePath, property_name: String) -> void:
	if not path.is_empty() and not get_node_or_null(path) is Node3D:
		warnings.append("Optional %s must point to an existing Node3D when assigned." % property_name)


func _append_contract_warning(warnings: PackedStringArray, path: NodePath,
		property_name: String, methods: Array[StringName]) -> void:
	var node := get_node_or_null(path)
	if node == null:
		warnings.append("Assign %s to an existing required node." % property_name)
		return
	for method_name in methods:
		if not node.has_method(method_name):
			warnings.append("%s must implement %s()." % [property_name, method_name])


func _append_optional_contract_warning(warnings: PackedStringArray, path: NodePath,
		property_name: String, methods: Array[StringName]) -> void:
	if path.is_empty():
		return
	_append_contract_warning(warnings, path, property_name, methods)


func _append_initial_hidden_node_warning(warnings: PackedStringArray, path: NodePath, property_name: String) -> void:
	var node := get_node_or_null(path)
	if node is Node3D and node.visible:
		warnings.append("Set %s to start hidden; result hooks are cleared on restart." % property_name)


func _append_initial_hidden_label_warning(warnings: PackedStringArray, path: NodePath, property_name: String) -> void:
	var node := get_node_or_null(path)
	if node is Label3D and node.visible:
		warnings.append("Set %s to start hidden; result hooks are cleared on restart." % property_name)


func _append_initial_hidden_hooked_warning(warnings: PackedStringArray) -> void:
	var node := get_node_or_null(hooked_label_path)
	if node is Label3D and node.visible:
		warnings.append("Set hooked_label_path to start hidden; Hooked is cleared on restart.")
