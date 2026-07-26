extends GutTest

const FishingFlowScript = preload("res://scripts/fishing/fishing_flow.gd")
const FishBehaviorScript = preload("res://scripts/fishing/fish_behavior.gd")
const FishDefinitionScript = preload("res://scripts/fishing/fish_definition.gd")
const FishingEnvironmentScript = preload("res://scripts/fishing/fishing_environment.gd")
const FishingFlowSettingsScript = preload("res://scripts/fishing/fishing_flow_settings.gd")
const FishingRodScript = preload("res://scripts/fishing/fishing_rod.gd")
const RhythmInputEvent = preload("res://scripts/rhythm/rhythm_input_event.gd")
const FishingBeatGridScript = preload("res://scripts/rhythm/fishing_beat_grid.gd")

const TRANSITION_US := 2_000_000
const CAST_START_US := TRANSITION_US
const WAIT_START_US := 8_000_000
const BITE_US := 12_000_000
const STRUGGLE_START_US := 14_000_000


func fish(stamina: float = 100.0, stability: float = 1.0) -> RefCounted:
	var built := FishDefinitionScript.create(&"carp", stability, 1.0, Vector2(stamina, stamina), Vector2(1.0, 1.0),
		Vector2(2.0, 2.0), 10, Vector2i(1, 1), [&"rest"], [&"double"])
	assert_true(built.ok)
	return built.value


func environment() -> RefCounted:
	var built := FishingEnvironmentScript.create(&"lake", 60, 4, &"tap", 0, 4_000_000, 0, 0.0, 0.0, 0.0,
		{&"carp": 1.0})
	assert_true(built.ok)
	return built.value


func steady_rod() -> RefCounted:
	var built := FishingRodScript.create(&"steady", [&"hold", &"rest", &"tap", &"tap"],
		[&"tap", &"tap", &"hold", &"rest"], [&"tap"], 1.5)
	assert_true(built.ok)
	return built.value


func settings(player_stamina: float = 100.0, count_in_beats: int = 0) -> RefCounted:
	var built := FishingFlowSettingsScript.create(50_000, 100_000, 150_000, count_in_beats, 0, 2_000_000, 2,
		750_000, player_stamina, 10.0, 5.0, 5.0, {&"perfect": 1.0, &"good": 0.75, &"miss": 0.5})
	assert_true(built.ok)
	return built.value


func make_flow(stamina: float = 100.0, player_stamina: float = 100.0, stability: float = 1.0, count_in_beats: int = 0) -> RefCounted:
	return FishingFlowScript.new(settings(player_stamina, count_in_beats), {&"carp": fish(stamina, stability)})


func edge(flow: RefCounted, at_us: int, input_edge: StringName) -> Dictionary:
	return flow.queue_input(RhythmInputEvent.new(at_us, input_edge))


func queue_perfect_cast(flow: RefCounted) -> void:
	for event in [
		[CAST_START_US, &"press"], [CAST_START_US + 1_000_000, &"release"],
		[CAST_START_US + 2_000_000, &"press"], [CAST_START_US + 2_010_000, &"release"],
		[CAST_START_US + 3_000_000, &"press"], [CAST_START_US + 3_010_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})


func enter_struggle(flow: RefCounted) -> void:
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(TRANSITION_US).state, &"casting")
	queue_perfect_cast(flow)
	assert_eq(flow.advance_to(CAST_START_US + 4_000_000).state, &"transition_to_wait")
	assert_eq(flow.advance_to(WAIT_START_US).state, &"waiting")
	assert_eq(flow.advance_to(BITE_US).state, &"transition_to_struggle")


func queue_perfect_taps(flow: RefCounted, start_us: int, cards: int = 4) -> void:
	for index in cards:
		assert_eq(edge(flow, start_us + index * 1_000_000, &"press"), {"ok": true, "accepted": true})
		assert_eq(edge(flow, start_us + index * 1_000_000 + 10_000, &"release"), {"ok": true, "accepted": true})


func telegraph_event_time_us(event: Dictionary) -> int:
	if event.type == &"cards_will_change":
		return int(event.preview_us)
	if event.type == &"card_change_revealed":
		return int(event.reveal_us)
	return -1


func external_cast_result() -> Dictionary:
	return {"cards": [
		{"grade": &"perfect"}, {"grade": &"perfect"},
		{"grade": &"perfect"}, {"grade": &"good"},
	]}


func begin_external_wait(flow: RefCounted) -> void:
	var grid: RefCounted = FishingBeatGridScript.create_aligned(10_000_000, 60, 100).value
	assert_true(flow.begin_after_cast(10_000_000, environment(), steady_rod(), 42,
		external_cast_result(), grid).ok)


func test_external_flow_enters_struggle_at_wait_boundary_without_dead_beat() -> void:
	var flow := make_flow()
	begin_external_wait(flow)
	var crossed: Dictionary = flow.advance_to(14_000_000)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow.timing_snapshot(14_000_000).absolute_beat, 104)
	assert_eq(flow.timing_snapshot(14_000_000).segment_start_beat, 104)
	assert_true(crossed.events.any(func(event: Dictionary) -> bool:
		return event.type == &"struggle_started"))


func test_external_flow_hooked_cue_uses_one_world_beat_then_reel_starts() -> void:
	var flow := make_flow(10.0)
	begin_external_wait(flow)
	assert_eq(flow.advance_to(14_000_000).state, &"struggling")
	assert_eq(edge(flow, 14_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 14_010_000, &"release"), {"ok": true, "accepted": true})
	var hooked: Dictionary = flow.advance_to(15_000_000)
	assert_eq(hooked.state, &"hooked_cue")
	assert_true(hooked.events.any(func(event: Dictionary) -> bool:
		return event.type == &"hooked"))
	assert_eq(flow.advance_to(15_999_999).state, &"hooked_cue")
	assert_eq(flow.advance_to(16_000_000).state, &"reeling")
	assert_eq(flow.timing_snapshot(16_000_000).segment_start_beat, 106)


func test_cutoff_enters_struggle_exactly_with_unchanged_wait_row_and_closed_recall() -> void:
	var flow := make_flow()
	enter_struggle(flow)
	assert_eq(flow.advance_to(STRUGGLE_START_US - 1).state, &"transition_to_struggle")
	var entered: Dictionary = flow.advance_to(STRUGGLE_START_US)
	assert_eq(entered.events, [{"type": &"struggle_started", "shake_all": true}])
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow._context.struggle_segment_index, 0)
	assert_eq(flow.public_snapshot().current_cards, [&"tap", &"tap", &"tap", &"tap"])
	assert_false(flow._recall_is_open())


func test_timing_snapshot_reports_shared_grid_and_active_struggle_row() -> void:
	var flow := make_flow()
	enter_struggle(flow)
	assert_eq(flow.advance_to(STRUGGLE_START_US).state, &"struggling")
	assert_eq(flow.timing_snapshot(14_500_000), {
		"ok": true, "state": &"struggling", "bpm": 60,
		"beat_us": 1_000_000, "absolute_beat": 14,
		"beat_progress": 0.5, "is_boundary": false,
		"segment_start_beat": 14, "card_index": 0,
		"cards": [&"tap", &"tap", &"tap", &"tap"],
	})
	var changed: Dictionary = flow.timing_snapshot(14_500_000)
	changed.cards[0] = &"changed"
	assert_eq(flow.timing_snapshot(14_500_000).cards, [&"tap", &"tap", &"tap", &"tap"])


func test_future_struggle_batch_queued_before_cutoff_is_judged_after_recall_closes() -> void:
	var flow := make_flow()
	enter_struggle(flow)
	for index in 4:
		assert_eq(edge(flow, STRUGGLE_START_US + index * 1_000_000 + 1, &"press"), {"ok": true, "accepted": true})
		assert_eq(edge(flow, STRUGGLE_START_US + index * 1_000_000 + 10_001, &"release"), {"ok": true, "accepted": true})
		assert_eq(flow.get_state(), &"transition_to_struggle")
	var advanced: Dictionary = flow.advance_to(STRUGGLE_START_US + 3_010_001)
	var stamina_events: Array = advanced.events.filter(func(event): return event.type == &"stamina_changed")
	assert_eq(advanced.events[0], {"type": &"struggle_started", "shake_all": true})
	assert_eq(stamina_events.size(), 4)
	assert_eq(flow._context.struggle_results.size(), 4)
	assert_true(flow._context.struggle_results.all(func(card): return card.grade == &"perfect"))
	assert_eq(flow._context.fish_stamina, 40.0)


func test_changed_cards_preview_two_beats_and_reveal_half_a_beat_later() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	var old_cards := [&"tap", &"tap", &"tap", &"tap"]
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	var expected: Array = FishBehaviorScript.next_cards(
		old_cards, flow._context.hidden_fish, 42, 1)
	var segment_end_us := STRUGGLE_START_US + 4_000_000
	for index in expected.size():
		if expected[index] == old_cards[index]:
			continue
		var activation_us := segment_end_us + index * 1_000_000
		var preview_us := activation_us - 2_000_000
		var preview: Dictionary = flow.advance_to(preview_us)
		assert_true(preview.events.any(func(event: Dictionary) -> bool:
			return event.type == &"cards_will_change" and event.indices == [index]))
		assert_eq(flow.timing_snapshot(preview_us).cards[index], old_cards[index])
		var revealed: Dictionary = flow.advance_to(preview_us + 500_000)
		assert_true(revealed.events.any(func(event: Dictionary) -> bool:
			return event.type == &"card_change_revealed" and event.index == index))
		assert_eq(flow.timing_snapshot(preview_us + 500_000).cards[index], expected[index])


func test_row_boundary_uses_next_core_cards_but_keeps_future_positions_hidden() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	var old_cards := [&"tap", &"tap", &"tap", &"tap"]
	var expected := FishBehaviorScript.next_cards(
		old_cards, flow._context.hidden_fish, 42, 1)
	flow.advance_to(16_000_000)
	flow.advance_to(16_500_000)
	flow.advance_to(17_000_000)
	flow.advance_to(17_500_000)
	var boundary_us := STRUGGLE_START_US + 4_000_000
	flow.advance_to(boundary_us)
	assert_eq(flow._context.current_cards, expected)
	assert_eq(flow.public_snapshot().current_cards,
		flow.timing_snapshot(boundary_us).cards)
	assert_eq(flow.timing_snapshot(boundary_us).cards[2], old_cards[2])
	assert_eq(flow.timing_snapshot(boundary_us).cards[3], old_cards[3])
	var public_cards: Array = flow.public_snapshot().current_cards
	var timing_cards: Array = flow.timing_snapshot(boundary_us).cards
	public_cards[2] = &"changed"
	timing_cards[3] = &"changed"
	assert_eq(flow.public_snapshot().current_cards,
		flow.timing_snapshot(boundary_us).cards)
	assert_eq(flow._context.current_cards, expected)


func test_large_advance_reveals_without_emitting_an_already_expired_preview() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	var expected := FishBehaviorScript.next_cards(
		[&"tap", &"tap", &"tap", &"tap"], flow._context.hidden_fish, 42, 1)
	var advanced: Dictionary = flow.advance_to(16_500_000)
	assert_false(advanced.events.any(func(event: Dictionary) -> bool:
		return event.type == &"cards_will_change" and event.indices == [0]))
	assert_eq(advanced.events.filter(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0).size(), 1)
	assert_eq(flow.public_snapshot().current_cards[0], expected[0])


func test_pending_terminal_drains_reveal_only_when_its_time_arrives() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	flow.advance_to(16_000_000)
	assert_not_null(flow._struggle_telegraph_schedule)
	flow._context.fish_stamina = 1.0
	assert_eq(edge(flow, 16_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 16_010_000, &"release"), {"ok": true, "accepted": true})
	var terminal_pending: Dictionary = flow.advance_to(16_010_000)
	assert_eq(flow._pending_terminal, &"hooked")
	assert_eq(flow._pending_terminal_us, 17_000_000)
	assert_false(terminal_pending.events.any(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed"),
		"terminal detection must not emit a reveal before its own timestamp")
	assert_not_null(flow._struggle_telegraph_schedule)
	assert_eq(flow.advance_to(16_499_999).events, [])
	var revealed: Dictionary = flow.advance_to(16_500_000)
	assert_eq(revealed.events.filter(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0 \
			and event.reveal_us == 16_500_000
	).size(), 1)
	assert_not_null(flow._struggle_telegraph_schedule)
	var terminal: Dictionary = flow.advance_to(17_000_000)
	assert_eq(terminal.state, &"hooked_cue")
	assert_false(terminal.events.any(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0),
		"the reveal delivered at 16.5 seconds must not be emitted again")
	assert_true(terminal.events.any(func(event: Dictionary) -> bool:
		return event.type == &"cards_will_change" and event.preview_us == 17_000_000))
	assert_null(flow._struggle_telegraph_schedule)


func test_terminal_cutoff_keeps_domain_event_order_and_discards_future_telegraphs() -> void:
	var flow := make_flow(100.0, 11.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	flow.advance_to(16_000_000)
	assert_true(flow._struggle_telegraph_schedule.entries().any(func(entry: Dictionary) -> bool:
		return entry.preview_us > 17_000_000 or entry.reveal_us > 17_000_000),
		"the fixture must contain events beyond the terminal cutoff")
	var escaped: Dictionary = flow.advance_to(17_000_000)
	assert_eq(escaped.state, &"boat_ready")
	var telegraphs: Array = escaped.events.filter(func(event: Dictionary) -> bool:
		return event.type in [&"cards_will_change", &"card_change_revealed"])
	assert_eq(telegraphs.map(func(event: Dictionary) -> int:
		return telegraph_event_time_us(event)), [16_500_000, 17_000_000],
		"only the ordered telegraphs at or before the exact cutoff are delivered once")
	var domain_event_types: Array = escaped.events.filter(func(event: Dictionary) -> bool:
		return event.type not in [&"cards_will_change", &"card_change_revealed"]
	).map(func(event: Dictionary) -> StringName: return event.type)
	assert_eq(domain_event_types, [&"stamina_changed", &"fish_escaped"])


func test_large_cross_row_escape_trims_only_telegraphs_after_terminal_boundary() -> void:
	var flow := make_flow(1_000.0, 21.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	const TERMINAL_US := 19_000_000
	var escaped: Dictionary = flow.advance_to(23_000_000)
	assert_eq(escaped.state, &"boat_ready")
	assert_true(escaped.events.any(func(event: Dictionary) -> bool:
		return event.type == &"fish_escaped"))
	var telegraphs: Array = escaped.events.filter(func(event: Dictionary) -> bool:
		return event.type in [&"cards_will_change", &"card_change_revealed"])
	assert_true(telegraphs.any(func(event: Dictionary) -> bool:
		return telegraph_event_time_us(event) < TERMINAL_US),
		"valid telegraphs before the terminal boundary must remain deliverable")
	assert_false(telegraphs.any(func(event: Dictionary) -> bool:
		return telegraph_event_time_us(event) > TERMINAL_US),
		"the same returned batch must not expose telegraphs after escape")


func test_large_nonterminal_cross_row_advance_keeps_future_telegraphs() -> void:
	var flow := make_flow(1_000.0, 1_000.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	var advanced: Dictionary = flow.advance_to(23_000_000)
	assert_eq(advanced.state, &"struggling")
	var telegraphs: Array = advanced.events.filter(func(event: Dictionary) -> bool:
		return event.type in [&"cards_will_change", &"card_change_revealed"])
	assert_true(telegraphs.any(func(event: Dictionary) -> bool:
		return telegraph_event_time_us(event) == 19_500_000))
	assert_true(telegraphs.any(func(event: Dictionary) -> bool:
		return telegraph_event_time_us(event) == 23_000_000))


func test_pause_resume_shifts_telegraphs_without_rerolling_targets() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	flow.advance_to(16_000_000)
	var targets: Array = flow._pending_struggle_cards.duplicate(true)
	var before_entries: Array = flow._struggle_telegraph_schedule.entries()
	assert_eq(flow.pause(16_250_000, true).state, &"struggling")
	assert_true(flow.resume(18_250_000, true).ok)
	assert_eq(flow._pending_struggle_cards, targets)
	var shifted_entries: Array = flow._struggle_telegraph_schedule.entries()
	assert_eq(shifted_entries.size(), before_entries.size())
	for index in shifted_entries.size():
		assert_eq(shifted_entries[index].new_card, before_entries[index].new_card)
		assert_eq(shifted_entries[index].preview_us,
			before_entries[index].preview_us + 2_000_000)
		assert_eq(shifted_entries[index].reveal_us,
			before_entries[index].reveal_us + 2_000_000)
	assert_false(flow.advance_to(18_499_999).events.any(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0))
	assert_true(flow.advance_to(18_500_000).events.any(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0))


func test_preflight_replica_drains_its_schedule_without_mutating_live_visibility() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	flow.advance_to(16_000_000)
	var live_cursor: int = flow._struggle_telegraph_schedule._cursor
	var live_cards: Array = flow.public_snapshot().current_cards
	var no_inputs: Array[RefCounted] = []
	var replica: RefCounted = flow._clone_for_preflight(no_inputs)
	var predicted: Dictionary = replica.advance_to(16_500_000)
	assert_true(predicted.events.any(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0))
	assert_eq(flow._struggle_telegraph_schedule._cursor, live_cursor)
	assert_eq(flow.public_snapshot().current_cards, live_cards)
	assert_ne(replica.public_snapshot().current_cards, live_cards)
	var committed: Dictionary = flow.advance_to(16_500_000)
	assert_eq(committed.events.filter(func(event: Dictionary) -> bool:
		return event.type == &"card_change_revealed" and event.index == 0).size(), 1)


func test_unchanged_next_row_starts_immediately_without_preview_beat() -> void:
	var unchanged_built: Dictionary = FishDefinitionScript.create(&"carp", 0.0, 1.0,
		Vector2(100.0, 100.0), Vector2(1.0, 1.0), Vector2(2.0, 2.0), 10,
		Vector2i(0, 0), [&"tap"], [&"double"])
	assert_true(unchanged_built.ok)
	var flow := FishingFlowScript.new(settings(), {&"carp": unchanged_built.value})
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	var preview: Dictionary = flow.advance_to(17_000_000)
	assert_false(preview.events.any(func(event: Dictionary) -> bool:
		return event.type == &"cards_will_change"))
	assert_eq(flow.public_snapshot().current_cards, [&"tap", &"tap", &"tap", &"tap"])
	assert_eq(edge(flow, 18_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 18_010_000, &"release"), {"ok": true, "accepted": true})
	var crossed: Dictionary = flow.advance_to(18_010_000)
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow.timing_snapshot(18_000_000).segment_start_beat, 18)
	var feedbacks: Array = crossed.rhythm.get("hit_feedbacks", [])
	assert_eq(feedbacks.size(), 1)
	if feedbacks.is_empty():
		return
	assert_eq(feedbacks.back().card_index, 0)


func test_final_hold_does_not_delay_the_next_struggle_row_boundary() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._context.current_cards = [&"tap", &"tap", &"tap", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	assert_eq(edge(flow, 17_000_000, &"press"), {"ok": true, "accepted": true})
	var crossed: Dictionary = flow.advance_to(18_000_000)
	assert_eq(crossed.state, &"struggling")
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow.timing_snapshot(18_000_000).segment_start_beat, 18)
	assert_eq(flow.timing_snapshot(18_000_000).card_index, 0)


func test_final_hold_release_at_the_row_boundary_is_judged_before_rollover() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._context.current_cards = [&"tap", &"tap", &"tap", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	assert_eq(edge(flow, 17_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 18_000_000, &"release"), {"ok": true, "accepted": true})
	flow.advance_to(18_000_000)
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow._context.struggle_results.size(), 4)
	if flow._context.struggle_results.size() != 4:
		return
	assert_eq(flow._context.struggle_results.back().grade, &"perfect")


func test_final_hold_resolves_at_row_boundary_and_late_release_is_unscored() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"tap", &"tap", &"tap", &"tap"]
	assert_eq(edge(flow, 17_000_000, &"press"), {"ok": true, "accepted": true})
	var fish_before_boundary: float = flow._context.fish_stamina
	var crossed: Dictionary = flow.advance_to(18_000_000)
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow.timing_snapshot(18_000_000).segment_start_beat, 18)
	assert_eq(flow._context.struggle_results.size(), 4)
	assert_eq(flow._context.struggle_results.back().grade, &"perfect")
	assert_eq(flow._context.struggle_results.back().deviations_us, [0])
	assert_eq(flow._context.fish_stamina, fish_before_boundary - 10.0)
	assert_eq(crossed.rhythm.get("card_results", []).size(), 1)
	var fish_after_boundary: float = flow._context.fish_stamina
	assert_eq(edge(flow, 18_050_000, &"release"), {"ok": true, "accepted": true})
	var released: Dictionary = flow.advance_to(18_050_000)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow._context.fish_stamina, fish_after_boundary)
	assert_eq(released.rhythm.get("card_results", []).size(), 0)


func test_final_hold_release_before_boundary_misses_immediately_once() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"rest", &"rest", &"rest", &"rest"]
	assert_eq(edge(flow, 17_000_000, &"press"), {"ok": true, "accepted": true})
	var player_before_release: float = flow._context.player_stamina
	assert_eq(edge(flow, 17_999_999, &"release"), {"ok": true, "accepted": true})
	var released: Dictionary = flow.advance_to(17_999_999)
	assert_eq(flow._context.struggle_results.size(), 4)
	assert_eq(flow._context.struggle_results.back().grade, &"miss")
	assert_eq(flow._context.struggle_results.back().failure_reason, &"hold_early_release")
	var expected_miss_damage: float = flow._settings.base_miss_damage \
		* flow._context.hidden_fish.weight_multiplier
	assert_eq(flow._context.player_stamina, player_before_release - expected_miss_damage)
	assert_eq(released.rhythm.get("card_results", []).size(), 1)
	flow.advance_to(18_000_000)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow.advance_to(18_200_000).rhythm.get("card_results", []).size(), 0)


func test_final_hold_latency_offset_only_adjusts_the_press_grade() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._settings.latency_offset_us = 100_000
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"rest", &"rest", &"rest", &"rest"]
	assert_eq(edge(flow, 17_100_000, &"press"), {"ok": true, "accepted": true})
	var fish_before_boundary: float = flow._context.fish_stamina
	var crossed: Dictionary = flow.advance_to(18_000_000)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow.timing_snapshot(18_000_000).segment_start_beat, 18)
	assert_eq(flow._context.struggle_results.size(), 4)
	assert_eq(flow._context.struggle_results.back().card_type, &"hold")
	assert_eq(flow._context.struggle_results.back().grade, &"perfect")
	assert_eq(flow._context.struggle_results.back().deviations_us, [0])
	assert_eq(flow._context.fish_stamina, fish_before_boundary - 10.0)
	assert_eq(crossed.rhythm.get("card_results", []).size(), 1)
	assert_null(flow._struggle_judgment_tail)


func test_final_hold_latency_adjusted_early_release_still_misses() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._settings.latency_offset_us = 100_000
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"rest", &"rest", &"rest", &"rest"]
	assert_eq(edge(flow, 17_100_000, &"press"), {"ok": true, "accepted": true})
	var player_before_release: float = flow._context.player_stamina
	assert_eq(edge(flow, 17_999_999, &"release"), {"ok": true, "accepted": true})
	var released: Dictionary = flow.advance_to(17_999_999)
	assert_eq(flow._context.struggle_results.size(), 4)
	assert_eq(flow._context.struggle_results.back().failure_reason, &"hold_early_release")
	var expected_miss_damage: float = flow._settings.base_miss_damage \
		* flow._context.hidden_fish.weight_multiplier
	assert_eq(flow._context.player_stamina, player_before_release - expected_miss_damage)
	assert_eq(released.rhythm.get("card_results", []).size(), 1)


func test_final_hold_latency_compensation_routes_a_future_release_across_the_boundary() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._settings.latency_offset_us = 100_000
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"rest", &"rest", &"rest", &"rest"]
	assert_eq(edge(flow, 17_100_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 18_150_000, &"release"), {"ok": true, "accepted": true})
	var released: Dictionary = flow.advance_to(18_150_000)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow.timing_snapshot(18_150_000).segment_start_beat, 18)
	assert_eq(flow._context.struggle_results.size(), 4)
	if flow._context.struggle_results.size() != 4:
		return
	assert_eq(flow._context.struggle_results.back().card_type, &"hold")
	assert_eq(flow._context.struggle_results.back().grade, &"perfect")
	assert_eq(flow._context.struggle_results.back().deviations_us, [0])
	assert_eq(released.rhythm.get("card_results", []).size(), 1)


func test_terminal_fourth_card_delivers_exact_preview_then_clears_next_row() -> void:
	var flow := make_flow(40.0, 100.0, 0.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._context.hidden_fish.mutation_range = Vector2i(4, 4)
	flow._context.rod.specialist_cards = [&"hold"]
	for index in 4:
		assert_eq(edge(flow, STRUGGLE_START_US + index * 1_000_000 + 1, &"press"), {"ok": true, "accepted": true})
		assert_eq(edge(flow, STRUGGLE_START_US + index * 1_000_000 + 10_001, &"release"), {"ok": true, "accepted": true})
	var preview: Dictionary = flow.advance_to(17_000_000)
	assert_true(preview.events.any(func(event: Dictionary) -> bool:
		return event.type == &"cards_will_change"))
	var terminal: Dictionary = flow.advance_to(18_000_000)
	assert_eq(terminal.state, &"hooked_cue")
	assert_eq(flow._context.struggle_segment_index, 0)
	var telegraphs: Array = terminal.events.filter(func(event: Dictionary) -> bool:
		return event.type in [&"cards_will_change", &"card_change_revealed"]
	)
	assert_eq(telegraphs.map(func(event: Dictionary) -> int:
		return telegraph_event_time_us(event)), [17_500_000, 18_000_000])
	assert_eq(telegraphs.back().indices, [2],
		"the index-2 preview due exactly at the fourth-card terminal boundary must be delivered")
	var domain_event_types: Array = terminal.events.filter(func(event: Dictionary) -> bool:
		return event.type not in [&"cards_will_change", &"card_change_revealed"]
	).map(func(event: Dictionary) -> StringName: return event.type)
	assert_eq(domain_event_types, [&"stamina_changed", &"hooked"])
	assert_true(flow._pending_struggle_cards.is_empty())


func test_large_struggle_advance_matches_each_repeated_segment_boundary() -> void:
	var large := make_flow(1_000.0, 1_000.0, 0.0)
	var stepped := make_flow(1_000.0, 1_000.0, 0.0)
	enter_struggle(large)
	enter_struggle(stepped)
	large.advance_to(STRUGGLE_START_US)
	stepped.advance_to(STRUGGLE_START_US)
	var expected_events: Array = []
	expected_events.append_array(stepped.advance_to(18_000_000).events)
	expected_events.append_array(stepped.advance_to(19_000_000).events)
	expected_events.append_array(stepped.advance_to(23_000_000).events)
	var advanced: Dictionary = large.advance_to(23_000_000)
	assert_eq(advanced.events, expected_events)
	assert_eq(large._context.struggle_segment_index, 2)
	assert_eq(large._context.struggle_results, stepped._context.struggle_results)
	assert_eq(large.public_snapshot().current_cards, stepped.public_snapshot().current_cards)
	assert_eq(large._context.player_stamina, stepped._context.player_stamina)
	assert_eq(large.advance_to(23_000_000).events, [])


func test_player_terminal_short_circuits_completed_card_batch_and_escapes_without_catch() -> void:
	var large := make_flow(100.0, 5.0)
	var stepped := make_flow(100.0, 5.0)
	enter_struggle(large)
	enter_struggle(stepped)
	large.advance_to(STRUGGLE_START_US)
	stepped.advance_to(STRUGGLE_START_US)
	var expected_events: Array = []
	var stepped_card: Dictionary = stepped.advance_to(14_999_999)
	expected_events.append_array(stepped_card.events)
	assert_eq(stepped._context.struggle_results.size(), 1)
	var stepped_terminal: Dictionary = stepped.advance_to(15_000_000)
	expected_events.append_array(stepped_terminal.events)
	var escaped: Dictionary = large.advance_to(18_000_000)
	assert_eq(escaped.state, &"boat_ready")
	assert_eq(escaped.events, expected_events)
	assert_eq(escaped.events, [
		{"type": &"stamina_changed", "player_stamina": 0.0, "fish_stamina": 100.0,
			"player_ratio": 0.0, "fish_ratio": 1.0,
			"player_delta_ratio": -1.0, "fish_delta_ratio": 0.0},
		{"type": &"fish_escaped", "outcome": &"escaped"},
	])
	assert_eq(escaped.catch_result, {})
	assert_eq(stepped_terminal.rhythm, {})
	assert_eq(escaped.rhythm, stepped_card.rhythm)
	assert_eq(escaped.rhythm.card_results.size(), 1)
	assert_eq(escaped.rhythm.segment_result, {})
	assert_eq(large.public_snapshot().fish_id, &"")
	assert_eq(large.timing_snapshot(18_500_000), {
		"ok": true, "state": &"boat_ready", "bpm": 60,
		"beat_us": 1_000_000, "absolute_beat": 18,
		"beat_progress": 0.5, "is_boundary": false,
		"segment_start_beat": -1, "card_index": -1, "cards": [],
	})


func test_hooked_reel_reveals_once_and_cannot_escape() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	queue_perfect_taps(flow, STRUGGLE_START_US, 1)
	assert_eq(flow.advance_to(STRUGGLE_START_US + 10_000).events, [
		{"type": &"stamina_changed", "player_stamina": 100.0, "fish_stamina": 0.0,
			"player_ratio": 1.0, "fish_ratio": 0.0,
			"player_delta_ratio": 0.0, "fish_delta_ratio": -1.0},
	])
	assert_eq(edge(flow, STRUGGLE_START_US + 500_000, &"press"), {"ok": true, "accepted": false})
	assert_eq(flow.advance_to(STRUGGLE_START_US + 999_999).events, [])
	assert_eq(flow.advance_to(STRUGGLE_START_US + 1_000_000).events, [{"type": &"hooked"}])
	assert_eq(flow.get_state(), &"hooked_cue")
	assert_eq(flow.public_snapshot().fish_id, &"")
	assert_null(flow._core)
	var cue_end := STRUGGLE_START_US + 2_000_000
	assert_eq(flow.advance_to(cue_end).state, &"transition_to_reel")
	assert_eq(flow.advance_to(cue_end + TRANSITION_US).state, &"reeling")
	assert_eq(flow.public_snapshot().current_cards, steady_rod().reel_pattern)
	assert_eq(flow.public_snapshot().fish_id, &"")
	var settled: Dictionary = flow.advance_to(cue_end + TRANSITION_US + 4_000_000)
	assert_eq(settled.events.back().type, &"fish_revealed")
	assert_ne(settled.catch_result.get("fish_id", &""), &"")
	assert_eq(flow.timing_snapshot(cue_end + TRANSITION_US + 4_500_000).cards, [])
	var copied: Dictionary = settled.catch_result.duplicate(true)
	copied.gentle_cards[0] = &"changed"
	assert_eq(flow.advance_to(cue_end + TRANSITION_US + 4_000_001).catch_result, {})


func test_preflight_preserves_hooked_cue_settings_boundary() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	queue_perfect_taps(flow, STRUGGLE_START_US, 1)
	assert_eq(flow.advance_to(14_010_000).events.back().type, &"stamina_changed")
	assert_eq(flow._pending_terminal, &"hooked")
	assert_eq(flow.advance_to(15_000_000).state, &"hooked_cue")
	assert_eq(flow._transition_end_us, 16_000_000)
	flow._settings.hooked_cue_us = 10_000_000
	assert_eq(flow.advance_to(16_000_000).state, &"transition_to_reel")
	assert_eq(flow._transition_end_us, 18_000_000)
	assert_eq(edge(flow, 18_000_000, &"press"), {"ok": true, "accepted": true})
	var advanced: Dictionary = flow.advance_to(18_000_000)
	assert_true(advanced.ok)
	assert_eq(advanced.get("state", &""), &"reeling")


func test_future_reel_batch_queued_during_hooked_cue_ignores_pre_reel_edges_and_catches() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	queue_perfect_taps(flow, STRUGGLE_START_US, 1)
	assert_eq(flow.advance_to(STRUGGLE_START_US + 10_000).state, &"struggling")
	assert_eq(flow.advance_to(STRUGGLE_START_US + 1_000_000).state, &"hooked_cue")
	var cue_end := STRUGGLE_START_US + 2_000_000
	var reel_start := cue_end + TRANSITION_US
	for event in [
		[STRUGGLE_START_US + 1_100_000, &"press"], [STRUGGLE_START_US + 1_110_000, &"release"],
		[cue_end + 100_000, &"press"], [cue_end + 110_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": false})
	for event in [
		[reel_start, &"press"], [reel_start + 10_000, &"release"],
		[reel_start + 1_000_000, &"press"], [reel_start + 1_010_000, &"release"],
		[reel_start + 2_000_000, &"press"], [reel_start + 3_000_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})
		assert_eq(flow.get_state(), &"hooked_cue")
	assert_eq(flow._raw_inputs.size(), 6)
	var caught: Dictionary = flow.advance_to(reel_start + 4_000_000)
	assert_eq(caught.state, &"boat_ready")
	assert_eq(caught.events.back().type, &"fish_revealed")
	assert_eq(caught.catch_result.fish_id, &"carp")


func test_terminal_input_and_future_reel_pattern_in_one_batch_are_all_delivered() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	for event in [
		[STRUGGLE_START_US, &"press"], [STRUGGLE_START_US + 10_000, &"release"],
		[18_000_000, &"press"], [18_010_000, &"release"],
		[19_000_000, &"press"], [19_010_000, &"release"],
		[20_000_000, &"press"], [21_000_000, &"release"],
	]:
		assert_eq(edge(flow, event[0], event[1]), {"ok": true, "accepted": true})
	var caught: Dictionary = flow.advance_to(22_000_000)
	assert_eq(caught.state, &"boat_ready")
	assert_eq(caught.events.map(func(event): return event.type), [
		&"stamina_changed", &"hooked", &"fish_revealed",
	])
	assert_eq(caught.catch_result.fish_id, &"carp")
	assert_eq(caught.catch_result.integrity, 1.0)
	assert_eq(flow._raw_inputs, [])


func test_pending_future_reel_input_before_the_open_window_is_ignored() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._settings.latency_offset_us = 200_000
	assert_eq(edge(flow, 14_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 14_010_000, &"release"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(14_010_000).events.back().type, &"stamina_changed")
	assert_eq(edge(flow, 18_000_000, &"press"), {"ok": true, "accepted": true})
	var advanced: Dictionary = flow.advance_to(18_000_000)
	assert_true(advanced.ok)
	assert_eq(advanced.state, &"reeling")
	assert_eq(advanced.events.map(func(event): return event.type), [&"hooked"])
	assert_eq(flow.get_state(), &"reeling")
	assert_eq(flow._core.get_state(), &"running")
	assert_eq(flow._core.get_segment_result(), {})
	assert_eq(flow._raw_inputs, [])


func test_pending_future_reel_probe_matches_missed_first_reel_card_without_mutation() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	flow._settings.latency_offset_us = 200_000
	assert_eq(edge(flow, 14_000_000, &"press"), {"ok": true, "accepted": true})
	assert_eq(edge(flow, 14_010_000, &"release"), {"ok": true, "accepted": true})
	assert_eq(flow.advance_to(14_010_000).events.back().type, &"stamina_changed")
	assert_eq(edge(flow, 19_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_pending_us: int = flow._pending_terminal_us
	var before_core: RefCounted = flow._core
	var before_core_last_us: int = before_core._last_external_us
	var before_core_result: Dictionary = before_core.get_segment_result()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	assert_eq(flow.advance_to(19_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_eq(flow._pending_terminal_us, before_pending_us)
	assert_eq(flow._core, before_core)
	assert_eq(flow._core._last_external_us, before_core_last_us)
	assert_eq(flow._core.get_segment_result(), before_core_result)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)


func test_hooked_cue_future_reel_preflight_does_not_commit_missed_first_card() -> void:
	var flow := make_flow(1.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	queue_perfect_taps(flow, STRUGGLE_START_US, 1)
	assert_eq(flow.advance_to(14_010_000).events.back().type, &"stamina_changed")
	assert_eq(flow.advance_to(15_000_000).state, &"hooked_cue")
	flow._settings.latency_offset_us = 200_000
	assert_eq(edge(flow, 19_000_000, &"press"), {"ok": true, "accepted": true})
	var before_snapshot: Dictionary = flow.public_snapshot()
	var before_events: Array = flow._pending_events.duplicate(true)
	var before_raw: Array = flow._raw_inputs.duplicate()
	var before_last_advance_us: int = flow._last_advance_us
	var before_transition_end_us: int = flow._transition_end_us
	assert_eq(flow.advance_to(19_000_000), {"ok": false, "error": &"late_adjusted_input"})
	assert_eq(flow.get_state(), &"hooked_cue")
	assert_eq(flow.public_snapshot(), before_snapshot)
	assert_eq(flow._pending_events, before_events)
	assert_eq(flow._raw_inputs, before_raw)
	assert_eq(flow._last_advance_us, before_last_advance_us)
	assert_eq(flow._transition_end_us, before_transition_end_us)
	assert_null(flow._core)
	assert_null(flow._recall)


func test_prequeued_future_input_dropped_by_escape_does_not_route_or_pop_again() -> void:
	var flow := make_flow(100.0, 5.0)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	assert_eq(edge(flow, 18_000_000, &"press"), {"ok": true, "accepted": true})
	var escaped: Dictionary = flow.advance_to(18_000_000)
	assert_eq(escaped.state, &"boat_ready")
	assert_eq(escaped.events, [
		{"type": &"stamina_changed", "player_stamina": 0.0, "fish_stamina": 100.0,
			"player_ratio": 0.0, "fish_ratio": 1.0,
			"player_delta_ratio": -1.0, "fish_delta_ratio": 0.0},
		{"type": &"fish_escaped", "outcome": &"escaped"},
	])
	assert_eq(escaped.rhythm.card_results.size(), 1)
	assert_eq(escaped.rhythm.segment_result, {})
	assert_eq(flow._raw_inputs, [])


func test_pause_freezes_transition_wait_and_cue_without_entering_pause_after_terminal_advance() -> void:
	var transition_flow := make_flow(100.0, 100.0, 1.0, 2)
	assert_true(transition_flow.begin(0, environment(), steady_rod(), 42).ok)
	var paused_transition: Dictionary = transition_flow.pause(1_000_000, true)
	assert_eq(paused_transition, {"ok": true, "state": &"transition_to_cast", "events": [{"type": &"environment_locked", "environment_id": &"lake", "rod_id": &"steady", "seed": 42}], "rhythm": {}, "catch_result": {}})
	assert_eq(edge(transition_flow, 1_000_001, &"press"), {"ok": true, "accepted": false})
	assert_eq(transition_flow.advance_to(5_000_000), {"ok": true, "state": &"transition_to_cast", "events": [], "rhythm": {}, "catch_result": {}})
	assert_eq(transition_flow.pause(5_000_000, true), {"ok": false, "error": &"already_paused"})
	assert_true(transition_flow.resume(6_000_000, true).ok)
	assert_eq(transition_flow.advance_to(8_999_999).state, &"transition_to_cast")
	assert_eq(transition_flow.advance_to(9_000_000).state, &"casting")

	var wait_flow := make_flow(100.0, 100.0, 1.0, 2)
	enter_struggle(wait_flow)
	assert_eq(wait_flow.pause(BITE_US, true).state, &"transition_to_struggle")
	assert_true(wait_flow.resume(BITE_US + 1_000_000, true).ok)
	assert_eq(wait_flow.advance_to(STRUGGLE_START_US + 2_999_999).state, &"transition_to_struggle")
	assert_eq(wait_flow.advance_to(STRUGGLE_START_US + 3_000_000).state, &"struggling")

	var terminal_flow := make_flow(100.0, 5.0)
	enter_struggle(terminal_flow)
	terminal_flow.advance_to(STRUGGLE_START_US)
	var terminal: Dictionary = terminal_flow.pause(STRUGGLE_START_US + 3_999_999, true)
	assert_eq(terminal.state, &"boat_ready")
	assert_eq(terminal.events.back(), {"type": &"fish_escaped", "outcome": &"escaped"})
	assert_eq(terminal_flow.pause(STRUGGLE_START_US + 3_999_999, true), {"ok": false, "error": &"not_running"})


func test_pause_freezes_waiting_core_and_hooked_cue_then_resume_uses_count_in() -> void:
	var wait_flow := make_flow(100.0, 100.0, 1.0, 2)
	assert_true(wait_flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(wait_flow.advance_to(TRANSITION_US).state, &"casting")
	queue_perfect_cast(wait_flow)
	assert_eq(wait_flow.advance_to(CAST_START_US + 4_000_000).state, &"transition_to_wait")
	assert_eq(wait_flow.advance_to(WAIT_START_US).state, &"waiting")
	assert_eq(wait_flow.pause(WAIT_START_US + 500_000, true).state, &"waiting")
	assert_eq(wait_flow._core.get_state(), &"paused")
	var paused_timing: Dictionary = wait_flow.timing_snapshot(WAIT_START_US + 500_000)
	assert_eq(edge(wait_flow, WAIT_START_US + 500_001, &"press"), {"ok": true, "accepted": false})
	assert_eq(wait_flow.advance_to(WAIT_START_US + 5_000_000), {"ok": true, "state": &"waiting", "events": [], "rhythm": {}, "catch_result": {}})
	assert_eq(wait_flow.timing_snapshot(WAIT_START_US + 5_000_000), paused_timing)
	assert_true(wait_flow.resume(WAIT_START_US + 6_000_000, true).ok)
	assert_eq(wait_flow._core.get_state(), &"running")
	assert_eq(wait_flow.timing_snapshot(WAIT_START_US + 6_000_000), paused_timing)
	assert_eq(wait_flow.timing_snapshot(WAIT_START_US + 7_000_000), paused_timing)
	assert_eq(wait_flow.advance_to(WAIT_START_US + 7_999_999).events, [])
	assert_eq(wait_flow.advance_to(WAIT_START_US + 8_000_000).events, [])
	assert_eq(wait_flow.advance_to(19_499_999).events, [])
	assert_eq(wait_flow.advance_to(19_500_000).events, [
		{"type": &"waiting_progressed", "effective_wait_us": 4_000_000, "min_wait_us": 0, "max_wait_us": 4_000_000},
		{"type": &"fish_bite"},
	])

	var cue_flow := make_flow(1.0, 100.0, 1.0, 2)
	enter_struggle(cue_flow)
	cue_flow.advance_to(STRUGGLE_START_US)
	queue_perfect_taps(cue_flow, STRUGGLE_START_US, 1)
	cue_flow.advance_to(STRUGGLE_START_US + 10_000)
	cue_flow.advance_to(STRUGGLE_START_US + 1_000_000)
	var paused_at := STRUGGLE_START_US + 1_100_000
	assert_eq(cue_flow.pause(paused_at, true).state, &"hooked_cue")
	assert_eq(cue_flow.advance_to(paused_at + 5_000_000).state, &"hooked_cue")
	assert_true(cue_flow.resume(paused_at + 6_000_000, true).ok)
	var cue_end := STRUGGLE_START_US + 10_000_000
	assert_eq(cue_flow.advance_to(cue_end - 1).state, &"hooked_cue")
	assert_eq(cue_flow.advance_to(cue_end).state, &"transition_to_reel")


func test_pause_shifts_pending_terminal_to_the_same_shifted_grid_boundary() -> void:
	var flow := make_flow(1.0, 100.0, 1.0, 2)
	enter_struggle(flow)
	flow.advance_to(STRUGGLE_START_US)
	queue_perfect_taps(flow, STRUGGLE_START_US, 1)
	assert_eq(flow.advance_to(STRUGGLE_START_US + 10_000).events, [
		{"type": &"stamina_changed", "player_stamina": 100.0, "fish_stamina": 0.0,
			"player_ratio": 1.0, "fish_ratio": 0.0,
			"player_delta_ratio": 0.0, "fish_delta_ratio": -1.0},
	])
	assert_eq(flow.pause(STRUGGLE_START_US + 500_000, true).state, &"struggling")
	assert_true(flow.resume(STRUGGLE_START_US + 6_500_000, true).ok)
	assert_eq(flow.advance_to(22_999_999).state, &"struggling")
	assert_eq(flow.advance_to(23_000_000).events, [{"type": &"hooked"}])


func test_pause_after_final_hold_boundary_has_no_outgoing_judgment_tail() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._settings.latency_offset_us = 100_000
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"rest", &"rest", &"rest", &"rest"]
	assert_eq(edge(flow, 17_100_000, &"press"), {"ok": true, "accepted": true})
	var crossed: Dictionary = flow.advance_to(18_000_000)
	assert_eq(crossed.rhythm.get("card_results", []).size(), 1)
	assert_eq(flow._context.struggle_results.back().grade, &"perfect")
	assert_null(flow._struggle_judgment_tail)
	var paused: Dictionary = flow.pause(18_150_000)
	assert_eq(paused.state, &"struggling")
	assert_eq(flow._core.get_state(), &"paused")
	var frozen_timing: Dictionary = flow.timing_snapshot(18_150_000)
	assert_eq(frozen_timing.segment_start_beat, 18)
	assert_eq(frozen_timing.card_index, 0)
	assert_eq(flow.advance_to(20_150_000).events, [])
	assert_eq(flow.timing_snapshot(20_150_000), frozen_timing)
	assert_true(flow.resume(20_150_000).ok)
	assert_eq(flow._active_segment_start_us, 20_000_000)
	assert_eq(flow._active_segment_end_us, 24_000_000)
	assert_null(flow._struggle_judgment_tail)
	assert_eq(flow.timing_snapshot(20_150_000), frozen_timing)


func test_pause_reset_before_hold_tail_misses_at_the_shifted_tail() -> void:
	var flow := make_flow(100.0, 100.0, 0.0)
	enter_struggle(flow)
	flow._settings.latency_offset_us = 100_000
	flow._context.current_cards = [&"rest", &"rest", &"rest", &"hold"]
	flow.advance_to(STRUGGLE_START_US)
	flow.advance_to(17_000_000)
	flow._pending_struggle_cards = [&"rest", &"rest", &"rest", &"rest"]
	assert_eq(edge(flow, 17_100_000, &"press"), {"ok": true, "accepted": true})
	flow.advance_to(17_500_000)
	var player_before_pause: float = flow._context.player_stamina
	assert_true(flow.pause(17_500_000, true).ok)
	var frozen_timing: Dictionary = flow.timing_snapshot(17_500_000)
	var resumed: Dictionary = flow.resume(18_500_000, true)
	assert_eq(resumed, {"ok": true})
	assert_false(flow._paused)
	assert_eq(flow.timing_snapshot(18_500_000), frozen_timing)
	var resolved: Dictionary = flow.advance_to(19_000_000)
	assert_eq(flow.get_state(), &"struggling")
	assert_eq(flow._context.struggle_segment_index, 1)
	assert_eq(flow._context.struggle_results.size(), 4)
	assert_eq(flow._context.struggle_results.back().failure_reason, &"hold_early_release")
	var expected_miss_damage: float = flow._settings.base_miss_damage \
		* flow._context.hidden_fish.weight_multiplier
	assert_eq(flow._context.player_stamina, player_before_pause - expected_miss_damage)
	assert_eq(resolved.rhythm.get("card_results", []).size(), 1)
	assert_eq(resolved.events.filter(func(event: Dictionary) -> bool:
		return event.type == &"stamina_changed").size(), 1)
	assert_null(flow._struggle_judgment_tail)


func test_pause_during_resume_count_in_keeps_flow_deadline_on_core_mapping() -> void:
	var flow := make_flow(100.0, 100.0, 1.0, 2)
	assert_true(flow.begin(0, environment(), steady_rod(), 42).ok)
	assert_eq(flow.advance_to(TRANSITION_US).state, &"casting")
	queue_perfect_cast(flow)
	assert_eq(flow.advance_to(CAST_START_US + 4_000_000).state, &"transition_to_wait")
	assert_eq(flow.advance_to(WAIT_START_US).state, &"waiting")
	assert_eq(flow.pause(8_500_000, true).state, &"waiting")
	var frozen: Dictionary = flow.timing_snapshot(8_500_000)
	assert_true(flow.resume(14_000_000, true).ok)
	assert_eq(flow.timing_snapshot(15_000_000), frozen)
	assert_eq(flow.pause(15_000_000, true).state, &"waiting")
	assert_eq(flow.timing_snapshot(19_000_000), frozen)
	assert_true(flow.resume(20_000_000, true).ok)
	assert_eq(flow._active_segment_end_us, 25_500_000)
	assert_eq(flow.timing_snapshot(21_000_000), frozen)
	assert_eq(flow.advance_to(25_499_999).events, [])
	assert_eq(flow.advance_to(25_500_000).events, [
		{"type": &"waiting_progressed", "effective_wait_us": 4_000_000, "min_wait_us": 0, "max_wait_us": 4_000_000},
		{"type": &"fish_bite"},
	])
