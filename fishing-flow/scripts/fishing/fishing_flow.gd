class_name FishingFlow
extends RefCounted

const FishingAttemptContextScript = preload("res://scripts/fishing/fishing_attempt_context.gd")
const FishingFlowSettingsScript = preload("res://scripts/fishing/fishing_flow_settings.gd")
const BiteSchedulerScript = preload("res://scripts/fishing/bite_scheduler.gd")
const FishCandidateGeneratorScript = preload("res://scripts/fishing/fish_candidate_generator.gd")
const FishBehaviorScript = preload("res://scripts/fishing/fish_behavior.gd")
const PhaseRulesScript = preload("res://scripts/fishing/phase_rules.gd")
const CatchResultScript = preload("res://scripts/fishing/catch_result.gd")
const ReelSpellRecognizer = preload("res://scripts/fishing/reel_spell_recognizer.gd")
const StruggleCardTelegraphScheduleScript = preload(
	"res://scripts/fishing/struggle_card_telegraph_schedule.gd")
const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")
const RhythmCore = preload("res://scripts/rhythm/rhythm_core.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const RhythmJudgeScript = preload("res://scripts/rhythm/rhythm_judge.gd")
const RhythmResultStoreScript = preload("res://scripts/rhythm/rhythm_result_store.gd")
const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")

const STATE_BOAT_READY := &"boat_ready"
const STATE_TRANSITION_TO_CAST := &"transition_to_cast"
const STATE_CASTING := &"casting"
const STATE_TRANSITION_TO_WAIT := &"transition_to_wait"
const STATE_WAITING := &"waiting"
const STATE_TRANSITION_TO_STRUGGLE := &"transition_to_struggle"
const STATE_STRUGGLING := &"struggling"
const STATE_HOOKED_CUE := &"hooked_cue"
const STATE_TRANSITION_TO_REEL := &"transition_to_reel"
const STATE_REELING := &"reeling"

var _settings: RefCounted
var _catalog: Dictionary
var _state: StringName = STATE_BOAT_READY
var _context: RefCounted
var _core: RefCounted
var _scheduler: RefCounted
var _recall: RefCounted
var _pending_events: Array[Dictionary] = []
var _last_advance_us := 0
var _has_advanced := false
var _last_queued_input_us := 0
var _has_queued_input := false
var _raw_inputs: Array[RefCounted] = []
var _transition_end_us := 0
var _struggle_cutoff_reached := false
var _paused := false
var _paused_at_us := 0
var _catch_result_for_advance: Dictionary = {}
var _beat_grid: RefCounted
var _attempt_bpm := 0
var _active_segment_start_us := -1
var _active_segment_end_us := -1
var _pending_terminal: StringName = &""
var _pending_terminal_us := -1
var _pending_struggle_cards: Array = []
var _struggle_telegraph_schedule: RefCounted
var _visible_struggle_cards: Array = []
var _struggle_judgment_tail: RefCounted
var _struggle_judgment_tail_start_us := -1
var _struggle_judgment_tail_end_us := -1
var _is_preflight_replica := false
var _last_preflight_copied_input_count := 0
var _preflight_struggle_result_count_offset := 0
var _continuous_world_transitions := false


func _init(settings: RefCounted, catalog: Dictionary) -> void:
	_settings = settings
	_catalog = _copy_catalog(catalog)


func get_state() -> StringName:
	return _state


@warning_ignore("shadowed_global_identifier")
func begin(now_us: int, environment: RefCounted, rod: RefCounted, seed: int) -> Dictionary:
	if _state != STATE_BOAT_READY:
		return {"ok": false, "error": &"already_active"}
	var checked := _validate_configuration(environment, rod)
	if not checked.ok:
		_emit(&"configuration_rejected", {"error": checked.error})
		return checked
	_context = FishingAttemptContextScript.new(environment, rod, seed, _settings.player_stamina)
	var grid_created: Dictionary = FishingBeatGridScript.create(now_us, _context.environment.bpm)
	if not grid_created.ok:
		_context = null
		_emit(&"configuration_rejected", {"error": grid_created.error})
		return grid_created
	_beat_grid = grid_created.value
	_attempt_bpm = _context.environment.bpm
	_continuous_world_transitions = false
	_initialize_runtime(now_us)
	_state = STATE_TRANSITION_TO_CAST
	_transition_end_us = _aligned_transition_end(now_us)
	_emit(&"environment_locked", {
		"environment_id": _context.environment.id,
		"rod_id": _context.rod.id,
		"seed": seed,
	})
	return {"ok": true}


@warning_ignore("shadowed_global_identifier")
func begin_after_cast(now_us: int, environment: RefCounted, rod: RefCounted, seed: int,
		cast_result: Dictionary, aligned_grid: RefCounted) -> Dictionary:
	if _state != STATE_BOAT_READY:
		return {"ok": false, "error": &"already_active"}
	var checked := _validate_configuration(environment, rod)
	if not checked.ok:
		_emit(&"configuration_rejected", {"error": checked.error})
		return checked
	var cast_cards: Variant = cast_result.get("cards", [])
	if not cast_cards is Array or cast_cards.size() != rod.cast_pattern.size() \
			or not _cast_cards_are_successful(cast_cards):
		return {"ok": false, "error": &"invalid_cast_result"}
	if aligned_grid == null or not aligned_grid.has_method(&"is_boundary") \
			or not aligned_grid.is_boundary(now_us) \
			or aligned_grid.beat_duration_us() != int(round(60_000_000.0 / float(environment.bpm))):
		return {"ok": false, "error": &"invalid_aligned_grid"}
	_context = FishingAttemptContextScript.new(environment, rod, seed, _settings.player_stamina)
	_beat_grid = aligned_grid
	_attempt_bpm = _context.environment.bpm
	_continuous_world_transitions = true
	_initialize_runtime(now_us)
	_context.phase_results[&"cast"] = cast_result.duplicate(true)
	_context.cast_distance = PhaseRulesScript.cast_distance(cast_cards)
	_emit(&"environment_locked", {
		"environment_id": _context.environment.id,
		"rod_id": _context.rod.id,
		"seed": seed,
	})
	_emit(&"cast_landed", {"distance": _context.cast_distance})
	_recall = ReelSpellRecognizer.new(_context.rod, _context.environment.bpm, _settings)
	_recall.start(now_us)
	_enter_wait(now_us)
	return {"ok": true}


func _cast_cards_are_successful(cards: Array) -> bool:
	for card in cards:
		if not card is Dictionary or card.get("grade", &"") not in [&"perfect", &"good"]:
			return false
	return true


func _initialize_runtime(now_us: int) -> void:
	_last_advance_us = now_us
	_has_advanced = true
	_has_queued_input = false
	_raw_inputs.clear()
	_struggle_cutoff_reached = false
	_paused = false
	_paused_at_us = 0
	_catch_result_for_advance = {}
	_active_segment_start_us = -1
	_active_segment_end_us = -1
	_pending_terminal = &""
	_pending_terminal_us = -1
	_pending_struggle_cards.clear()
	_struggle_telegraph_schedule = null
	_visible_struggle_cards.clear()
	_clear_struggle_judgment_tail()
	_last_preflight_copied_input_count = 0
	_preflight_struggle_result_count_offset = 0


func queue_input(event: RefCounted) -> Dictionary:
	if event == null:
		return {"ok": false, "error": &"invalid_input"}
	var checked: Dictionary = event.validate()
	if not checked.ok:
		return checked
	if _paused:
		return {"ok": true, "accepted": false}
	if _has_advanced and event.timestamp_us < _last_advance_us:
		return {"ok": false, "error": &"input_before_advance"}
	if _has_queued_input and event.timestamp_us < _last_queued_input_us:
		return {"ok": false, "error": &"input_out_of_order"}
	if _accepts_future_input(event.timestamp_us):
		_raw_inputs.append(RhythmInputEvent.new(event.timestamp_us, event.edge, event.is_auto_repeat))
		_record_queued_input(event.timestamp_us)
		return {"ok": true, "accepted": true}
	return {"ok": true, "accepted": false}


func advance_to(now_us: int) -> Dictionary:
	if _has_advanced and now_us < _last_advance_us:
		return {"ok": false, "error": &"time_reversed"}
	if not _is_preflight_replica and not _raw_inputs.is_empty() and _raw_inputs[0].timestamp_us <= now_us:
		var preflight: Dictionary = _preflight_advance(now_us)
		if not preflight.ok:
			return preflight
	return _advance_to_committed(now_us)


func _advance_to_committed(now_us: int) -> Dictionary:
	if _paused:
		_last_advance_us = now_us
		_has_advanced = true
		return _advance_result()
	var rhythm: Dictionary = {}
	var cursor_us := _last_advance_us
	while not _raw_inputs.is_empty() and _raw_inputs[0].timestamp_us <= now_us:
		var event: RefCounted = _raw_inputs[0]
		var had_pending_terminal := not _pending_terminal.is_empty()
		var probed: Dictionary = _probe_pending_input(event) if had_pending_terminal else _probe_transition_input(event)
		if not probed.ok:
			return probed
		var prequeued: Dictionary = {"ok": true}
		if not had_pending_terminal:
			prequeued = _prequeue_active_input(event)
			if not prequeued.ok:
				return prequeued
		if event.timestamp_us > cursor_us:
			rhythm = _merge_rhythm_advances(rhythm, _advance_state_to(event.timestamp_us - 1))
			cursor_us = event.timestamp_us - 1
			if _state == STATE_BOAT_READY or _raw_inputs.is_empty() or _raw_inputs[0] != event:
				break
		var prepared: Dictionary = _prepare_event_timestamp(event.timestamp_us)
		rhythm = _merge_rhythm_advances(rhythm, prepared.get("rhythm", {}))
		var routed: Dictionary = _route_input(event, prequeued)
		if not routed.ok:
			if _is_harmless_boundary_input(event, prepared, routed):
				_raw_inputs.pop_front()
				rhythm = _merge_rhythm_advances(rhythm, _advance_state_to(event.timestamp_us))
				cursor_us = event.timestamp_us
				continue
			return routed
		_raw_inputs.pop_front()
		rhythm = _merge_rhythm_advances(rhythm, _advance_state_to(event.timestamp_us))
		cursor_us = event.timestamp_us
		if _state == STATE_BOAT_READY:
			_raw_inputs.clear()
			break
	if cursor_us < now_us:
		rhythm = _merge_rhythm_advances(rhythm, _advance_state_to(now_us))
	_last_advance_us = now_us
	_has_advanced = true
	var catch_result := _catch_result_for_advance.duplicate(true)
	_catch_result_for_advance.clear()
	return _advance_result(rhythm, catch_result)


func public_snapshot() -> Dictionary:
	if _context == null:
		return {
			"state": _state, "player_stamina_ratio": 0.0, "fish_stamina_ratio": 0.0,
			"environment_id": &"", "rod_id": &"", "cast_distance": &"",
			"waiting_progress_us": 0, "current_cards": [], "fish_id": &"",
		}
	return {
		"state": _state,
		"player_stamina_ratio": _ratio(_context.player_stamina, _context.player_stamina_max),
		"fish_stamina_ratio": _ratio(_context.fish_stamina, _context.fish_stamina_max),
		"environment_id": _context.environment.id,
		"rod_id": _context.rod.id,
		"cast_distance": _context.cast_distance,
		"waiting_progress_us": _context.wait_elapsed_us,
		"current_cards": _presentation_current_cards(),
		"fish_id": &"",
	}


func timing_snapshot(now_us: int) -> Dictionary:
	if _beat_grid == null:
		return {"ok": false, "error": &"no_active_grid"}
	var beat: Dictionary = _beat_grid.snapshot(now_us)
	var segment_start_beat := -1
	var card_index := -1
	var cards: Array = []
	if _active_segment_start_us >= 0 and _core != null:
		segment_start_beat = _beat_grid.beat_index_at(_active_segment_start_us)
		card_index = clampi(beat.absolute_beat - segment_start_beat, 0, _context.current_cards.size() - 1)
		cards = _presentation_current_cards()
	var snapshot := {
		"ok": true, "state": _state, "bpm": _attempt_bpm,
		"beat_us": beat.beat_us, "absolute_beat": beat.absolute_beat,
		"beat_progress": beat.beat_progress, "is_boundary": beat.is_boundary,
		"segment_start_beat": segment_start_beat, "card_index": card_index, "cards": cards,
	}
	var upcoming := _upcoming_presentation_segment()
	if not upcoming.is_empty():
		snapshot["upcoming_cards"] = upcoming.cards.duplicate(true)
		snapshot["upcoming_segment_start_beat"] = upcoming.segment_start_beat
	return snapshot


func _upcoming_presentation_segment() -> Dictionary:
	if _context == null or _core != null:
		return {}
	var cards: Array = []
	match _state:
		STATE_TRANSITION_TO_CAST:
			cards = _context.rod.cast_pattern.duplicate(true)
		STATE_TRANSITION_TO_WAIT:
			cards = _waiting_cards()
		STATE_TRANSITION_TO_STRUGGLE:
			cards = _context.current_cards.duplicate(true)
		STATE_TRANSITION_TO_REEL:
			cards = _context.rod.reel_pattern.duplicate(true)
	if cards.is_empty():
		return {}
	return {
		"cards": cards,
		"segment_start_beat": _beat_grid.beat_index_at(_transition_end_us),
	}


func pause(now_us: int, reset_pressed: bool = false) -> Dictionary:
	if _paused:
		return {"ok": false, "error": &"already_paused"}
	if _state == STATE_BOAT_READY:
		return {"ok": false, "error": &"not_running"}
	var advanced := advance_to(now_us)
	if not advanced.ok:
		return advanced
	if _state == STATE_BOAT_READY:
		return advanced
	if _core != null and _core.get_state() == &"running":
		var core_paused: Dictionary = _core.pause(now_us, reset_pressed)
		if not core_paused.ok:
			return core_paused
	if _struggle_judgment_tail != null and _struggle_judgment_tail.get_state() == &"running":
		var tail_start_us := _struggle_judgment_tail_start_us
		var tail_paused: Dictionary = _struggle_judgment_tail.pause(
			_struggle_judgment_tail_advance_us(now_us), reset_pressed)
		if not tail_paused.ok:
			return tail_paused
		if not tail_paused.get("card_results", []).is_empty():
			advanced["rhythm"] = _merge_rhythm_advances(
				advanced.get("rhythm", {}), _apply_struggle_advance(tail_paused, tail_start_us))
			advanced["events"].append_array(_pending_events)
			_pending_events.clear()
		if _struggle_judgment_tail.get_state() == &"completed":
			_clear_struggle_judgment_tail()
	if _recall != null:
		var recall_paused: Dictionary = _recall.pause(now_us, reset_pressed)
		if not recall_paused.ok:
			return recall_paused
	var grid_paused: Dictionary = _beat_grid.pause(now_us)
	if not grid_paused.ok:
		return grid_paused
	_raw_inputs.clear()
	_has_queued_input = false
	_paused = true
	_paused_at_us = now_us
	return advanced


func resume(now_us: int, reset_pressed: bool = false) -> Dictionary:
	if not _paused:
		return {"ok": false, "error": &"not_paused"}
	if now_us < _last_advance_us:
		return {"ok": false, "error": &"time_reversed"}
	if _core != null and _core.get_state() == &"paused":
		var core_resumed: Dictionary = _core.resume(now_us, reset_pressed)
		if not core_resumed.ok:
			return core_resumed
	if _struggle_judgment_tail != null and _struggle_judgment_tail.get_state() == &"paused":
		var tail_resumed: Dictionary = _struggle_judgment_tail.resume(
			_struggle_judgment_tail_resume_us(now_us), reset_pressed)
		if not tail_resumed.ok:
			return tail_resumed
	if _recall != null:
		var recall_resumed: Dictionary = _recall.resume(now_us, reset_pressed)
		if not recall_resumed.ok:
			return recall_resumed
	var grid_resumed: Dictionary = _beat_grid.resume(now_us, _settings.resume_count_in_beats)
	if not grid_resumed.ok:
		return grid_resumed
	var shift_us: int = grid_resumed.shift_us
	_transition_end_us += shift_us
	if _active_segment_start_us >= 0:
		_active_segment_start_us += shift_us
	if _active_segment_end_us >= 0:
		_active_segment_end_us += shift_us
	if _struggle_judgment_tail_start_us >= 0:
		_struggle_judgment_tail_start_us += shift_us
	if _struggle_judgment_tail_end_us >= 0:
		_struggle_judgment_tail_end_us += shift_us
	if _pending_terminal_us >= 0:
		_pending_terminal_us += shift_us
	if _struggle_telegraph_schedule != null:
		_struggle_telegraph_schedule.shift_external_us(shift_us)
	_context.wait_started_us += shift_us
	_last_advance_us = now_us
	_has_advanced = true
	_paused = false
	_paused_at_us = 0
	return {"ok": true}


func _validate_configuration(environment: RefCounted, rod: RefCounted) -> Dictionary:
	if _settings == null or not _settings.has_method("validate"):
		return {"ok": false, "error": &"invalid_settings"}
	var settings_checked: Dictionary = _settings.validate()
	if not settings_checked.ok:
		return settings_checked
	if environment == null or not environment.has_method("validate"):
		return {"ok": false, "error": &"invalid_environment"}
	var environment_checked: Dictionary = environment.validate()
	if not environment_checked.ok:
		return environment_checked
	if rod == null or not rod.has_method("validate"):
		return {"ok": false, "error": &"invalid_rod"}
	var rod_checked: Dictionary = rod.validate()
	if not rod_checked.ok:
		return rod_checked
	for fish in _catalog.values():
		if fish == null or not fish.has_method("validate"):
			return {"ok": false, "error": &"invalid_catalog"}
		var fish_checked: Dictionary = fish.validate()
		if not fish_checked.ok:
			return fish_checked
	for fish_id in environment.fish_weights:
		if _catalog.has(fish_id) and environment.fish_weights[fish_id] > 0.0:
			return {"ok": true}
	return {"ok": false, "error": &"empty_fish_pool"}


func _advance_transition_to_cast(now_us: int) -> Dictionary:
	if now_us < _transition_end_us:
		return {}
	_enter_cast(_transition_end_us)
	return _advance_cast(now_us)


func _advance_cast(now_us: int) -> Dictionary:
	var advanced: Dictionary = _core.advance_to(now_us)
	if not advanced.ok:
		return {}
	if _segment_has_reached_boundary(now_us):
		var cast_boundary_us := _active_segment_end_us
		_context.phase_results[&"cast"] = _core.get_segment_result().duplicate(true)
		_context.cast_distance = PhaseRulesScript.cast_distance(_core.get_segment_result().cards)
		# The legacy isolated graybox still completes a missed cast. The playable world path
		# uses CastSpellRecognizer and never calls begin_after_cast with a Miss.
		if _context.cast_distance.is_empty():
			_context.cast_distance = &"near"
		_emit(&"cast_landed", {"distance": _context.cast_distance})
		_recall = ReelSpellRecognizer.new(_context.rod, _context.environment.bpm, _settings)
		_recall.start(cast_boundary_us)
		_state = STATE_TRANSITION_TO_WAIT
		_transition_end_us = _aligned_transition_end(cast_boundary_us)
		_core = null
		_active_segment_start_us = -1
		_active_segment_end_us = -1
	return advanced


func _advance_transition_to_wait(now_us: int) -> Dictionary:
	var recalled := _advance_recall(now_us)
	if recalled:
		return {}
	if now_us < _transition_end_us:
		return {}
	_enter_wait(_transition_end_us)
	return _advance_wait(now_us)


func _advance_wait(now_us: int) -> Dictionary:
	if _advance_recall(now_us):
		return {}
	var advanced: Dictionary = _core.advance_to(now_us)
	if not advanced.ok:
		return {}
	if not _segment_has_reached_boundary(now_us):
		return advanced
	var wait_boundary_us := _active_segment_end_us
	_context.phase_results[&"wait"] = _core.get_segment_result().duplicate(true)
	_context.wait_elapsed_us = wait_boundary_us - _context.wait_started_us
	var bite: Dictionary = _scheduler.record_segment(_context.wait_elapsed_us, _core.get_segment_result().cards)
	_emit(&"waiting_progressed", {
		"effective_wait_us": bite.effective_wait_us,
		"min_wait_us": _context.environment.min_wait_us,
		"max_wait_us": _context.environment.max_wait_us,
	})
	if bite.should_bite:
		var candidate: Dictionary = FishCandidateGeneratorScript.generate(
			_context.environment, _catalog, _context.cast_distance, _context.seed
		)
		if candidate.ok:
			_context.hidden_fish = candidate.hidden.duplicate(true)
			_context.fish_stamina_max = _context.hidden_fish.stamina_max
			_context.fish_stamina = _context.fish_stamina_max
		_emit(&"fish_bite")
		_state = STATE_TRANSITION_TO_STRUGGLE
		_transition_end_us = _aligned_transition_end(wait_boundary_us)
		_core = null
		_active_segment_start_us = -1
		_active_segment_end_us = -1
		_struggle_cutoff_reached = false
		return advanced
	_start_wait_row(wait_boundary_us)
	return advanced


func _advance_transition_to_struggle(now_us: int) -> Dictionary:
	if _struggle_cutoff_reached:
		return {}
	var cutoff_us := mini(now_us, _transition_end_us)
	if _advance_recall(cutoff_us):
		return {}
	if now_us >= _transition_end_us:
		_recall.stop()
		_struggle_cutoff_reached = true
		_enter_struggle(_transition_end_us)
		return _advance_struggle(now_us)
	return {}


func _advance_struggle(now_us: int) -> Dictionary:
	if not _pending_terminal.is_empty():
		if now_us < _pending_terminal_us:
			_drain_struggle_telegraphs(now_us)
			return {}
		var terminal := _pending_terminal
		var terminal_us := _pending_terminal_us
		_pending_terminal = &""
		_pending_terminal_us = -1
		_cancel_struggle_telegraphs(terminal_us)
		_clear_struggle_judgment_tail()
		if terminal == &"escaped":
			_end_escaped()
		else:
			_enter_hooked_cue(terminal_us)
		return {}
	var merged: Dictionary = {}
	if _struggle_judgment_tail != null:
		var tail_advanced: Dictionary = _struggle_judgment_tail.advance_to(
			_struggle_judgment_tail_advance_us(now_us))
		if not tail_advanced.ok:
			return {}
		merged = _merge_rhythm_advances(merged, _apply_struggle_advance(
			tail_advanced, _struggle_judgment_tail_start_us))
		if _struggle_judgment_tail.get_state() == &"completed":
			_clear_struggle_judgment_tail()
		if not _pending_terminal.is_empty():
			return merged
	var active_advance_us := mini(now_us, _active_segment_end_us)
	var advanced: Dictionary = _core.advance_to(active_advance_us)
	if not advanced.ok:
		return merged
	merged = _merge_rhythm_advances(merged, _apply_struggle_advance(
		advanced, _active_segment_start_us))
	if not _pending_terminal.is_empty():
		return merged
	_prepare_next_struggle_row(now_us)
	_drain_struggle_telegraphs(now_us)
	if now_us < _active_segment_end_us:
		return merged
	var struggle_boundary_us := _active_segment_end_us
	var outgoing_core: RefCounted = _core
	var outgoing_start_us := _active_segment_start_us
	var next_cards := _pending_struggle_cards.duplicate(true)
	_pending_struggle_cards.clear()
	_context.struggle_segment_index += 1
	if outgoing_core.get_state() != &"completed":
		_struggle_judgment_tail = outgoing_core
		_struggle_judgment_tail_start_us = outgoing_start_us
		_struggle_judgment_tail_end_us = struggle_boundary_us
	_start_core(next_cards, struggle_boundary_us)
	return merged


func _apply_struggle_advance(advanced: Dictionary, segment_start_us: int) -> Dictionary:
	var presented_advance := _with_struggle_row_provenance(advanced, segment_start_us)
	for card in advanced.card_results:
		_context.struggle_results.append(card.duplicate(true))
		var resolved: Dictionary = PhaseRulesScript.resolve_struggle_card(card, _context.hidden_fish, _context.rod, _settings)
		var player_before: float = _context.player_stamina
		var fish_before: float = _context.fish_stamina
		_context.player_stamina = maxf(0.0, _context.player_stamina + resolved.player_delta)
		_context.fish_stamina = maxf(0.0, _context.fish_stamina + resolved.fish_delta)
		_emit(&"stamina_changed", {
			"player_stamina": _context.player_stamina,
			"fish_stamina": _context.fish_stamina,
			"player_ratio": _ratio(_context.player_stamina, _context.player_stamina_max),
			"fish_ratio": _ratio(_context.fish_stamina, _context.fish_stamina_max),
			"player_delta_ratio": (_context.player_stamina - player_before) / _context.player_stamina_max,
			"fish_delta_ratio": (_context.fish_stamina - fish_before) / _context.fish_stamina_max,
		})
		if _context.player_stamina <= 0.0:
			_pending_terminal = &"escaped"
			_pending_terminal_us = _terminal_card_boundary_us(card, segment_start_us)
			return _trim_rhythm_after_terminal(presented_advance, int(card.card_index))
		if _context.fish_stamina <= 0.0:
			_pending_terminal = &"hooked"
			_pending_terminal_us = _terminal_card_boundary_us(card, segment_start_us)
			return _trim_rhythm_after_terminal(presented_advance, int(card.card_index))
	return presented_advance


func _with_struggle_row_provenance(advanced: Dictionary, segment_start_us: int) -> Dictionary:
	var tagged := advanced.duplicate(true)
	var segment_start_beat: int = _beat_grid.beat_index_at(segment_start_us)
	for key in [&"hit_feedbacks", &"card_results"]:
		var values: Variant = tagged.get(key, [])
		if not values is Array:
			continue
		for index in values.size():
			if values[index] is Dictionary:
				values[index]["segment_start_beat"] = segment_start_beat
		tagged[key] = values
	return tagged


func _prepare_next_struggle_row(now_us: int) -> void:
	if not _pending_struggle_cards.is_empty() or _struggle_telegraph_schedule != null \
			or _core == null or _active_segment_end_us < 0:
		return
	var prepare_us: int = _active_segment_end_us - 2 * _beat_grid.beat_duration_us()
	if now_us < prepare_us:
		return
	var current_cards: Array = _context.current_cards.duplicate(true)
	var next_cards: Array = FishBehaviorScript.next_cards(
		current_cards, _context.hidden_fish, _context.seed, _context.struggle_segment_index + 1
	)
	_pending_struggle_cards = next_cards.duplicate(true)
	var built: Dictionary = StruggleCardTelegraphScheduleScript.create(
		_active_segment_end_us, _beat_grid.beat_duration_us(), current_cards, next_cards)
	# Generic rhythm fixtures may use shorter rows; formal mutation-enabled environments
	# enforce the scheduler's safe minimum of three cards at their scene-facing boundary.
	if not built.ok:
		return
	_struggle_telegraph_schedule = built.value


func _drain_struggle_telegraphs(now_us: int) -> void:
	if _struggle_telegraph_schedule == null:
		return
	var due_events: Array = _struggle_telegraph_schedule.drain_through(now_us)
	var revealed_in_batch := {}
	for event in due_events:
		if event.type == &"card_change_revealed":
			revealed_in_batch[int(event.index)] = true
	for event in due_events:
		if event.type == &"cards_will_change" \
				and revealed_in_batch.has(int(event.indices[0])):
			continue
		if event.type == &"card_change_revealed":
			_visible_struggle_cards[event.index] = event.new_card
		_emit(event.type, event.duplicate(true))
	if _struggle_telegraph_schedule.is_complete():
		_struggle_telegraph_schedule = null


func _advance_hooked_cue(now_us: int) -> Dictionary:
	if now_us < _transition_end_us:
		return {}
	_state = STATE_TRANSITION_TO_REEL
	_transition_end_us = _aligned_transition_end(_transition_end_us)
	return _advance_transition_to_reel(now_us)


func _advance_transition_to_reel(now_us: int) -> Dictionary:
	if now_us < _transition_end_us:
		return {}
	_enter_reeling(_transition_end_us)
	return _advance_reeling(now_us)


func _advance_reeling(now_us: int) -> Dictionary:
	var advanced: Dictionary = _core.advance_to(now_us)
	if not advanced.ok:
		return {}
	if not _segment_has_reached_boundary(now_us):
		return advanced
	_context.reel_results = _core.get_segment_result().cards.duplicate(true)
	var integrity := PhaseRulesScript.reel_integrity(_context.reel_results, _settings)
	var result := CatchResultScript.create(
		_context.hidden_fish, _context.rod.id, _context.environment.id,
		_context.cast_distance, integrity, _context.seed
	).snapshot()
	_emit(&"fish_revealed", {"fish_id": result.fish_id})
	_catch_result_for_advance = result.duplicate(true)
	_clear_attempt()
	return advanced


func _advance_state_to(now_us: int) -> Dictionary:
	var merged: Dictionary = {}
	while true:
		var before: Array = _flow_progress_token()
		merged = _merge_rhythm_advances(merged, _advance_state_once(now_us))
		if _state == STATE_BOAT_READY or _flow_progress_token() == before:
			break
	return merged


func _advance_state_once(now_us: int) -> Dictionary:
	if _state == STATE_TRANSITION_TO_CAST:
		return _advance_transition_to_cast(now_us)
	if _state == STATE_CASTING:
		return _advance_cast(now_us)
	if _state == STATE_TRANSITION_TO_WAIT:
		return _advance_transition_to_wait(now_us)
	if _state == STATE_WAITING:
		return _advance_wait(now_us)
	if _state == STATE_TRANSITION_TO_STRUGGLE:
		return _advance_transition_to_struggle(now_us)
	if _state == STATE_STRUGGLING:
		return _advance_struggle(now_us)
	if _state == STATE_HOOKED_CUE:
		return _advance_hooked_cue(now_us)
	if _state == STATE_TRANSITION_TO_REEL:
		return _advance_transition_to_reel(now_us)
	if _state == STATE_REELING:
		return _advance_reeling(now_us)
	return {}


func _flow_progress_token() -> Array:
	var core_id := 0
	var core_state: StringName = &""
	var core_cards := 0
	if _core != null:
		core_id = _core.get_instance_id()
		core_state = _core.get_state()
		core_cards = _core.get_segment_result().get("cards", []).size()
	var wait_elapsed_us := 0
	var struggle_segment_index := -1
	var struggle_results := 0
	if _context != null:
		wait_elapsed_us = _context.wait_elapsed_us
		struggle_segment_index = _context.struggle_segment_index
		struggle_results = _preflight_struggle_result_count_offset + _context.struggle_results.size()
	return [
		_state, core_id, core_state, core_cards,
		_transition_end_us, _active_segment_start_us, _active_segment_end_us,
		_pending_terminal, _pending_terminal_us,
		wait_elapsed_us, struggle_segment_index, struggle_results,
		_pending_struggle_cards,
		_struggle_judgment_tail,
	]


func _merge_rhythm_advances(current: Dictionary, added: Dictionary) -> Dictionary:
	if added.is_empty():
		return current
	if current.is_empty():
		return added.duplicate(true)
	for key in ["hit_feedbacks", "card_results", "count_in_ticks"]:
		if added.has(key):
			if not current.has(key):
				current[key] = []
			current[key].append_array(added[key])
	if added.has("segment_result"):
		current["segment_result"] = added.segment_result.duplicate(true)
	if added.has("ok"):
		current["ok"] = added.ok
	return current


func _prepare_event_timestamp(now_us: int) -> Dictionary:
	if _state == STATE_TRANSITION_TO_CAST and now_us >= _transition_end_us:
		var transition_end_us := _transition_end_us
		_enter_cast(_transition_end_us)
		return {"core": _core, "transition_end_us": transition_end_us}
	elif _state == STATE_TRANSITION_TO_WAIT and now_us >= _transition_end_us:
		var transition_end_us := _transition_end_us
		_enter_wait(_transition_end_us)
		return {"core": _core, "transition_end_us": transition_end_us}
	elif _state == STATE_TRANSITION_TO_REEL and now_us >= _transition_end_us:
		var transition_end_us := _transition_end_us
		_enter_reeling(_transition_end_us)
		return {"core": _core, "transition_end_us": transition_end_us}
	elif _state == STATE_STRUGGLING and _core != null and now_us >= _active_segment_end_us:
		var boundary_us := _active_segment_end_us
		var boundary_rhythm := _advance_state_to(boundary_us)
		return {"core": _core, "transition_end_us": boundary_us, "rhythm": boundary_rhythm}
	return {}


func _prequeue_active_input(event: RefCounted) -> Dictionary:
	var prequeued_core: RefCounted
	var prequeued_recall: RefCounted
	var core_result := {"ok": true, "accepted": false}
	var recall_result := {"ok": true, "accepted": false}
	var crosses_struggle_boundary: bool = _state == STATE_STRUGGLING \
		and _active_segment_end_us >= 0 and event.timestamp_us >= _active_segment_end_us
	var outgoing_hold_core: RefCounted = _outgoing_hold_release_core(event)
	var preserves_outgoing_hold := outgoing_hold_core != null
	if preserves_outgoing_hold:
		prequeued_core = outgoing_hold_core
		core_result = outgoing_hold_core.queue_input(event)
		if not core_result.ok:
			return core_result
	elif (_state == STATE_CASTING or _state == STATE_WAITING or _state == STATE_STRUGGLING \
			or _state == STATE_REELING) and not crosses_struggle_boundary:
		prequeued_core = _core
		core_result = _core.queue_input(event)
		if not core_result.ok:
			return core_result
	if _recall_is_open():
		prequeued_recall = _recall
		recall_result = _recall.queue_input(event)
		if not recall_result.ok:
			return recall_result
	return {
		"ok": true, "core": prequeued_core, "core_result": core_result,
		"preserve_prequeued_core": preserves_outgoing_hold,
		"recall": prequeued_recall, "recall_result": recall_result,
	}


func _outgoing_hold_release_core(event: RefCounted) -> RefCounted:
	if _state != STATE_STRUGGLING or event.edge != &"release":
		return null
	if _struggle_judgment_tail != null \
			and event.timestamp_us <= _raw_hold_release_deadline_us(
				_struggle_judgment_tail, _struggle_judgment_tail_end_us) \
			and _core_has_pending_final_hold_release(_struggle_judgment_tail):
		return _struggle_judgment_tail
	if _active_segment_end_us >= 0 and event.timestamp_us >= _active_segment_end_us \
			and event.timestamp_us <= _raw_hold_release_deadline_us(_core, _active_segment_end_us) \
			and _core_has_pending_final_hold_release(_core):
		return _core
	return null


func _raw_hold_release_deadline_us(core: RefCounted, boundary_us: int) -> int:
	return boundary_us + core._segment.good_window_us + core._segment.latency_offset_us


func _struggle_judgment_tail_advance_us(now_us: int) -> int:
	if _core_has_due_queued_input(_struggle_judgment_tail, now_us):
		return now_us
	var positive_latency_us: int = maxi(0, _struggle_judgment_tail._segment.latency_offset_us)
	return maxi(_struggle_judgment_tail._last_external_us, now_us - positive_latency_us)


func _struggle_judgment_tail_resume_us(now_us: int) -> int:
	var positive_latency_us: int = maxi(0, _struggle_judgment_tail._segment.latency_offset_us)
	var compensated_us: int = now_us - positive_latency_us
	var pause_shifted_us: int = _struggle_judgment_tail._last_external_us + now_us - _paused_at_us
	return maxi(_struggle_judgment_tail._last_external_us, maxi(compensated_us, pause_shifted_us))


func _core_has_due_queued_input(core: RefCounted, now_us: int) -> bool:
	if core == null or core._judge._queued.is_empty():
		return false
	var target_logical_us: int = core._mapping_logical_us + now_us - core._mapping_external_us
	return core._judge._queued[0].raw_timestamp_us <= target_logical_us


func _core_has_pending_final_hold_release(core: RefCounted) -> bool:
	return core != null and core.get_state() == &"running" \
		and not core._segment.cards.is_empty() and core._segment.cards.back() == &"hold" \
		and core._judge._card_index == core._segment.cards.size() - 1 \
		and core._judge._press_obligation_active


func _probe_pending_input(event: RefCounted) -> Dictionary:
	if _pending_terminal != &"hooked":
		return {"ok": true}
	var reel_start_us := _pending_reel_start_us()
	if event.timestamp_us < reel_start_us:
		return {"ok": true}
	var probe := RhythmCore.new(_segment(_context.rod.reel_pattern))
	var started: Dictionary = probe.start(reel_start_us)
	if not started.ok:
		return started
	if event.timestamp_us > reel_start_us:
		var advanced: Dictionary = probe.advance_to(event.timestamp_us - 1)
		if not advanced.ok:
			return advanced
	return probe.queue_input(event)


func _probe_transition_input(event: RefCounted) -> Dictionary:
	if event.timestamp_us <= _transition_end_us:
		return {"ok": true}
	var cards: Array = []
	if _state == STATE_TRANSITION_TO_CAST:
		cards = _context.rod.cast_pattern
	elif _state == STATE_TRANSITION_TO_WAIT:
		cards = _waiting_cards()
	elif _state == STATE_TRANSITION_TO_REEL:
		cards = _context.rod.reel_pattern
	else:
		return {"ok": true}
	var probe := RhythmCore.new(_segment(cards))
	var started: Dictionary = probe.start(_transition_end_us)
	if not started.ok:
		return started
	var advanced: Dictionary = probe.advance_to(event.timestamp_us - 1)
	if not advanced.ok:
		return advanced
	return probe.queue_input(event)


func _trim_rhythm_after_terminal(advanced: Dictionary, terminal_card_index: int) -> Dictionary:
	var trimmed: Dictionary = advanced.duplicate(true)
	trimmed["card_results"] = advanced.get("card_results", []).filter(
		func(card: Dictionary): return int(card.card_index) <= terminal_card_index
	)
	trimmed["hit_feedbacks"] = advanced.get("hit_feedbacks", []).filter(
		func(feedback: Dictionary): return int(feedback.card_index) <= terminal_card_index
	)
	if terminal_card_index < _context.current_cards.size() - 1:
		trimmed["segment_result"] = {}
	return trimmed


func _route_input(event: RefCounted, prequeued: Dictionary) -> Dictionary:
	if not _pending_terminal.is_empty():
		return {"ok": true, "accepted": false}
	if prequeued.get("preserve_prequeued_core", false):
		return prequeued.core_result
	if _state == STATE_CASTING:
		if prequeued.get("core") == _core:
			return prequeued.core_result
		return _core.queue_input(event)
	if _state == STATE_TRANSITION_TO_WAIT:
		if _recall_is_open():
			if prequeued.get("recall") == _recall:
				return prequeued.recall_result
			return _recall.queue_input(event)
		return {"ok": true, "accepted": false}
	if _state == STATE_WAITING:
		var queued_core: Dictionary = prequeued.core_result if prequeued.get("core") == _core else _core.queue_input(event)
		if not queued_core.ok:
			return queued_core
		if _recall_is_open():
			var queued_recall: Dictionary = prequeued.recall_result if prequeued.get("recall") == _recall else _recall.queue_input(event)
			if not queued_recall.ok:
				return queued_recall
		return queued_core
	if _state == STATE_STRUGGLING or _state == STATE_REELING:
		if prequeued.get("core") == _core:
			return prequeued.core_result
		return _core.queue_input(event)
	if _state == STATE_TRANSITION_TO_STRUGGLE and event.timestamp_us <= _transition_end_us:
		if _recall_is_open():
			if prequeued.get("recall") == _recall:
				return prequeued.recall_result
			return _recall.queue_input(event)
	return {"ok": true, "accepted": false}


func _is_harmless_boundary_input(event: RefCounted, prepared: Dictionary, routed: Dictionary) -> bool:
	return routed.error == &"late_adjusted_input" \
		and not prepared.is_empty() \
		and event.timestamp_us == prepared.transition_end_us \
		and prepared.core == _core


func _advance_recall(now_us: int) -> bool:
	if not _recall_is_open():
		return false
	var advanced: Dictionary = _recall.advance_to(now_us)
	if advanced.ok and advanced.matched:
		_clear_attempt()
		_emit(&"line_recalled", {"outcome": &"recalled"})
		return true
	return false


func _enter_cast(start_us: int) -> void:
	_state = STATE_CASTING
	_start_core(_context.rod.cast_pattern, start_us)


func _enter_wait(start_us: int) -> void:
	_state = STATE_WAITING
	_context.wait_started_us = start_us
	_context.wait_elapsed_us = 0
	_scheduler = BiteSchedulerScript.new(_context.environment, _context.seed)
	_start_wait_row(start_us)


func _enter_struggle(start_us: int) -> void:
	_state = STATE_STRUGGLING
	_recall = null
	_context.struggle_segment_index = 0
	_start_core(_context.current_cards, start_us)
	_visible_struggle_cards = _context.current_cards.duplicate(true)
	_emit(&"struggle_started", {"shake_all": true})


func _enter_hooked_cue(hooked_boundary_us: int) -> void:
	if _recall != null:
		_recall.stop()
	_recall = null
	_core = null
	_cancel_struggle_telegraphs()
	_clear_struggle_judgment_tail()
	_active_segment_start_us = -1
	_active_segment_end_us = -1
	_state = STATE_HOOKED_CUE
	_transition_end_us = _hooked_cue_end_us(hooked_boundary_us)
	_emit(&"hooked")


func _enter_reeling(start_us: int) -> void:
	_state = STATE_REELING
	_start_core(_context.rod.reel_pattern, start_us)


func _start_wait_row(start_us: int) -> void:
	_start_core(_waiting_cards(), start_us)


func _waiting_cards() -> Array:
	var cards: Array = []
	for _beat in range(_context.environment.beats_per_segment):
		cards.append(_context.environment.waiting_card)
	return cards


func _start_core(cards: Array, start_us: int) -> void:
	assert(_beat_grid.is_boundary(start_us))
	_context.current_cards = cards.duplicate(true)
	_active_segment_start_us = start_us
	_active_segment_end_us = start_us + cards.size() * _beat_grid.beat_duration_us()
	_core = RhythmCore.new(_segment(cards))
	_core.start(start_us)


func _segment_has_reached_boundary(now_us: int) -> bool:
	return _core != null and _core.get_state() == &"completed" and now_us >= _active_segment_end_us


func _aligned_transition_end(start_boundary_us: int) -> int:
	if _continuous_world_transitions:
		return start_boundary_us
	return _beat_grid.boundary_at_or_after(
		start_boundary_us + _transition_duration_us(_context.environment)
	)


func _segment(cards: Array) -> RefCounted:
	return RhythmSegment.create(
		_context.environment.bpm, cards, _settings.perfect_window_us, _settings.good_window_us,
		_settings.short_click_max_us, _settings.resume_count_in_beats, _settings.latency_offset_us
	).value


func _transition_duration_us(environment: RefCounted) -> int:
	return maxi(_settings.transition_min_us,
		int(round(60_000_000.0 / float(environment.bpm))) * _settings.transition_min_beats)


func _recall_is_open() -> bool:
	return _recall != null and _state in [STATE_TRANSITION_TO_WAIT, STATE_WAITING, STATE_TRANSITION_TO_STRUGGLE] and not _struggle_cutoff_reached


func _accepts_future_input(timestamp_us: int) -> bool:
	if not _pending_terminal.is_empty():
		return _pending_terminal == &"hooked" and timestamp_us >= _pending_reel_start_us()
	if _state == STATE_CASTING or _state == STATE_WAITING or _state == STATE_STRUGGLING or _state == STATE_REELING:
		return true
	if _state == STATE_TRANSITION_TO_WAIT:
		return _recall_is_open() or timestamp_us >= _transition_end_us
	if _state == STATE_TRANSITION_TO_CAST or _state == STATE_TRANSITION_TO_REEL:
		return timestamp_us >= _transition_end_us
	if _state == STATE_TRANSITION_TO_STRUGGLE:
		return true
	if _state == STATE_HOOKED_CUE:
		return timestamp_us >= _aligned_transition_end(_transition_end_us)
	return false


func _pending_reel_start_us() -> int:
	var cue_end_us: int = _hooked_cue_end_us(_pending_terminal_us)
	return _aligned_transition_end(cue_end_us)


func _hooked_cue_end_us(hooked_boundary_us: int) -> int:
	if _continuous_world_transitions:
		return hooked_boundary_us + _beat_grid.beat_duration_us()
	return _beat_grid.boundary_at_or_after(hooked_boundary_us + _settings.hooked_cue_us)


func _terminal_card_boundary_us(card: Dictionary, segment_start_us: int) -> int:
	return segment_start_us + (int(card.card_index) + 1) * _beat_grid.beat_duration_us()


func _preflight_advance(now_us: int) -> Dictionary:
	var due_inputs := _clone_input_events_through(_raw_inputs, now_us)
	_last_preflight_copied_input_count = due_inputs.size()
	var replica := _clone_for_preflight(due_inputs)
	if replica == null:
		return {"ok": false, "error": &"preflight_snapshot_failed"}
	var predicted: Dictionary = replica.advance_to(now_us)
	if not predicted.ok:
		return {"ok": false, "error": predicted.error}
	return {"ok": true}


func _clone_for_preflight(due_inputs: Array[RefCounted]) -> RefCounted:
	# Clone only the current live transaction state; completed attempt history is not replayed.
	var settings_built: Dictionary = _settings_from_snapshot(_settings_snapshot(_settings))
	if not settings_built.ok:
		return null
	var replica := FishingFlow.new(settings_built.value, _catalog)
	replica._is_preflight_replica = true
	replica._state = _state
	replica._context = _clone_context(_context)
	replica._core = _clone_core(_core)
	replica._scheduler = _clone_scheduler(_scheduler, replica._context)
	replica._recall = _clone_recall(_recall, replica._context, replica._settings)
	replica._pending_events = _pending_events.duplicate(true)
	replica._last_advance_us = _last_advance_us
	replica._has_advanced = _has_advanced
	replica._last_queued_input_us = _last_queued_input_us
	replica._has_queued_input = _has_queued_input
	replica._raw_inputs = due_inputs
	replica._transition_end_us = _transition_end_us
	replica._struggle_cutoff_reached = _struggle_cutoff_reached
	replica._paused = _paused
	replica._paused_at_us = _paused_at_us
	replica._catch_result_for_advance = _catch_result_for_advance.duplicate(true)
	replica._beat_grid = _clone_beat_grid(_beat_grid)
	replica._attempt_bpm = _attempt_bpm
	replica._active_segment_start_us = _active_segment_start_us
	replica._active_segment_end_us = _active_segment_end_us
	replica._pending_terminal = _pending_terminal
	replica._pending_terminal_us = _pending_terminal_us
	replica._pending_struggle_cards = _pending_struggle_cards.duplicate(true)
	replica._struggle_telegraph_schedule = (
		_struggle_telegraph_schedule.copy_schedule()
		if _struggle_telegraph_schedule != null else null
	)
	replica._visible_struggle_cards = _visible_struggle_cards.duplicate(true)
	replica._struggle_judgment_tail = _clone_core(_struggle_judgment_tail)
	replica._struggle_judgment_tail_start_us = _struggle_judgment_tail_start_us
	replica._struggle_judgment_tail_end_us = _struggle_judgment_tail_end_us
	replica._preflight_struggle_result_count_offset = (
		_preflight_struggle_result_count_offset
		+ (_context.struggle_results.size() if _context != null else 0)
	)
	replica._continuous_world_transitions = _continuous_world_transitions
	return replica


func _clone_context(source: RefCounted) -> RefCounted:
	if source == null:
		return null
	var copied := FishingAttemptContextScript.new(
		source.environment, source.rod, source.seed, source.player_stamina_max
	)
	copied.cast_distance = source.cast_distance
	copied.hidden_fish = source.hidden_fish.duplicate(true)
	copied.player_stamina = source.player_stamina
	copied.player_stamina_max = source.player_stamina_max
	copied.fish_stamina = source.fish_stamina
	copied.fish_stamina_max = source.fish_stamina_max
	copied.current_cards = source.current_cards.duplicate(true)
	copied.wait_started_us = source.wait_started_us
	copied.wait_elapsed_us = source.wait_elapsed_us
	copied.phase_results = source.phase_results.duplicate(true)
	# Historical struggle cards do not affect future resolution; preserve only their count.
	copied.struggle_results = []
	copied.reel_results = source.reel_results.duplicate(true)
	copied.struggle_segment_index = source.struggle_segment_index
	return copied


func _clone_core(source: RefCounted) -> RefCounted:
	if source == null:
		return null
	var copied := RhythmCore.new(source._segment)
	copied._judge = _clone_judge(source._judge)
	copied._state = source._state
	copied._last_external_us = source._last_external_us
	copied._logical_us = source._logical_us
	copied._mapping_external_us = source._mapping_external_us
	copied._mapping_logical_us = source._mapping_logical_us
	copied._count_in_start_external_us = source._count_in_start_external_us
	copied._count_in_end_external_us = source._count_in_end_external_us
	copied._count_in_beat_us = source._count_in_beat_us
	copied._next_count_in_tick_index = source._next_count_in_tick_index
	copied._in_count_in = source._in_count_in
	return copied


func _clone_judge(source: RefCounted) -> RefCounted:
	if source == null:
		return null
	var copied := RhythmJudgeScript.new(source._segment, source._timeline)
	copied._result_store = RhythmResultStoreScript.new()
	copied._result_store._cards = source._result_store._cards.duplicate(true)
	copied._result_store._frozen = source._result_store._frozen
	copied._queued = []
	for queued in source._queued:
		copied._queued.append({
			"raw_timestamp_us": queued.raw_timestamp_us,
			"event": _clone_input_event(queued.event),
		})
	copied._last_queued_raw_us = source._last_queued_raw_us
	copied._has_queued = source._has_queued
	copied._last_advanced_us = source._last_advanced_us
	copied._has_advanced = source._has_advanced
	copied._key_down = source._key_down
	copied._press_obligation_active = source._press_obligation_active
	copied._card_index = source._card_index
	copied._hit_index = source._hit_index
	copied._grades.assign(source._grades)
	copied._deviations.assign(source._deviations)
	copied._new_feedbacks.assign(source._new_feedbacks.duplicate(true))
	copied._new_card_results.assign(source._new_card_results.duplicate(true))
	return copied


func _clone_recall(source: RefCounted, context: RefCounted, settings: RefCounted) -> RefCounted:
	if source == null or context == null:
		return null
	var copied := ReelSpellRecognizer.new(context.rod, source._bpm, settings)
	copied._beat_us = source._beat_us
	copied._state = source._state
	copied._last_external_us = source._last_external_us
	copied._grid_mapping_external_us = source._grid_mapping_external_us
	copied._grid_mapping_logical_us = source._grid_mapping_logical_us
	copied._next_boundary_logical_us = source._next_boundary_logical_us
	copied._grid_count_in_end_external_us = source._grid_count_in_end_external_us
	copied._grid_in_count_in = source._grid_in_count_in
	copied._paused_grid_logical_us = source._paused_grid_logical_us
	copied._candidates = []
	for candidate in source._candidates:
		copied._candidates.append({
			"core": _clone_core(candidate.core),
			"match_time_us": candidate.match_time_us,
		})
	copied._queued_inputs = _clone_input_events(source._queued_inputs)
	copied._last_queued_input_us = source._last_queued_input_us
	copied._has_queued_input = source._has_queued_input
	copied._matched = source._matched
	return copied


func _clone_scheduler(source: RefCounted, context: RefCounted) -> RefCounted:
	if source == null or context == null:
		return null
	var copied := BiteSchedulerScript.new(context.environment, context.seed)
	copied._rng.state = source._rng.state
	copied._perfect_bonus_us = source._perfect_bonus_us
	return copied


func _clone_beat_grid(source: RefCounted) -> RefCounted:
	if source == null:
		return null
	var copied := FishingBeatGridScript.new()
	copied._origin_external_us = source._origin_external_us
	copied._beat_us = source._beat_us
	copied._absolute_beat_offset = source._absolute_beat_offset
	copied._paused = source._paused
	copied._paused_at_us = source._paused_at_us
	copied._paused_query_external_us = source._paused_query_external_us
	copied._resume_count_in_start_us = source._resume_count_in_start_us
	copied._resume_count_in_end_us = source._resume_count_in_end_us
	return copied


func _clone_input_events(source: Array) -> Array[RefCounted]:
	var copied: Array[RefCounted] = []
	for event in source:
		copied.append(_clone_input_event(event))
	return copied


func _clone_input_events_through(source: Array, now_us: int) -> Array[RefCounted]:
	var copied: Array[RefCounted] = []
	for event in source:
		if event.timestamp_us > now_us:
			break
		copied.append(_clone_input_event(event))
	return copied


func _clone_input_event(event: RefCounted) -> RefCounted:
	return RhythmInputEvent.new(event.timestamp_us, event.edge, event.is_auto_repeat)


func _settings_snapshot(settings: RefCounted) -> Dictionary:
	return {
		"perfect_window_us": settings.perfect_window_us,
		"good_window_us": settings.good_window_us,
		"short_click_max_us": settings.short_click_max_us,
		"resume_count_in_beats": settings.resume_count_in_beats,
		"latency_offset_us": settings.latency_offset_us,
		"transition_min_us": settings.transition_min_us,
		"transition_min_beats": settings.transition_min_beats,
		"hooked_cue_us": settings.hooked_cue_us,
		"player_stamina": settings.player_stamina,
		"perfect_damage": settings.perfect_damage,
		"good_damage": settings.good_damage,
		"base_miss_damage": settings.base_miss_damage,
		"integrity_weights": settings.integrity_weights.duplicate(true),
	}


func _settings_from_snapshot(snapshot: Dictionary) -> Dictionary:
	return FishingFlowSettingsScript.create(
		snapshot.perfect_window_us, snapshot.good_window_us, snapshot.short_click_max_us,
		snapshot.resume_count_in_beats, snapshot.latency_offset_us, snapshot.transition_min_us,
		snapshot.transition_min_beats, snapshot.hooked_cue_us, snapshot.player_stamina,
		snapshot.perfect_damage, snapshot.good_damage, snapshot.base_miss_damage,
		snapshot.integrity_weights
	)


func _record_queued_input(timestamp_us: int) -> void:
	_last_queued_input_us = timestamp_us
	_has_queued_input = true


func _end_escaped() -> void:
	_emit(&"fish_escaped", {"outcome": &"escaped"})
	_clear_attempt()


func _clear_attempt() -> void:
	_context = null
	_core = null
	_clear_struggle_judgment_tail()
	_scheduler = null
	_recall = null
	_raw_inputs.clear()
	_has_queued_input = false
	_struggle_cutoff_reached = false
	_active_segment_start_us = -1
	_active_segment_end_us = -1
	_pending_terminal = &""
	_pending_terminal_us = -1
	_cancel_struggle_telegraphs()
	_state = STATE_BOAT_READY


func _presentation_current_cards() -> Array:
	if _state == STATE_STRUGGLING and not _visible_struggle_cards.is_empty():
		return _visible_struggle_cards.duplicate(true)
	return _context.current_cards.duplicate(true)


func _cancel_struggle_telegraphs(terminal_us: int = -1) -> void:
	if terminal_us >= 0:
		_drain_struggle_telegraphs(terminal_us)
		var retained_events: Array[Dictionary] = []
		for event in _pending_events:
			var event_us := -1
			if event.type == &"cards_will_change":
				event_us = int(event.get("preview_us", -1))
			elif event.type == &"card_change_revealed":
				event_us = int(event.get("reveal_us", -1))
			if event_us <= terminal_us:
				retained_events.append(event)
		_pending_events = retained_events
	_pending_struggle_cards.clear()
	_struggle_telegraph_schedule = null
	_visible_struggle_cards.clear()


func _clear_struggle_judgment_tail() -> void:
	_struggle_judgment_tail = null
	_struggle_judgment_tail_start_us = -1
	_struggle_judgment_tail_end_us = -1


func _emit(type: StringName, payload: Dictionary = {}) -> void:
	var event := {"type": type}
	event.merge(payload, true)
	_pending_events.append(event)


func _advance_result(rhythm: Dictionary = {}, catch_result: Dictionary = {}) -> Dictionary:
	var out := {"ok": true, "state": _state,
		"events": _pending_events.duplicate(true), "rhythm": rhythm.duplicate(true),
		"catch_result": catch_result.duplicate(true)}
	_pending_events.clear()
	return out


func _ratio(value: float, maximum: float) -> float:
	if maximum <= 0.0:
		return 0.0
	return clampf(value / maximum, 0.0, 1.0)


func _copy_catalog(source: Dictionary) -> Dictionary:
	var copied := {}
	for fish_id in source:
		var fish: Variant = source[fish_id]
		if fish is FishDefinition:
			copied[fish_id] = FishDefinition.create(
				fish.id, fish.stability, fish.temperament, fish.stamina_range, fish.size_range,
				fish.weight_range, fish.base_price, fish.mutation_range, fish.gentle_cards.duplicate(true),
				fish.aggressive_cards.duplicate(true)
			).value
		else:
			copied[fish_id] = fish
	return copied
