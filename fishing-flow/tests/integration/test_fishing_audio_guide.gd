extends GutTest

const FishingAudioGuideScript = preload("res://scripts/presentation/fishing_audio_guide.gd")


func test_fallback_streams_are_cached_mono_16_bit_clicks_with_distinct_cues() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	var beat := guide.stream_for_cue(&"beat") as AudioStreamWAV
	var second_beat := guide.stream_for_cue(&"beat") as AudioStreamWAV
	var downbeat := guide.stream_for_cue(&"downbeat") as AudioStreamWAV
	assert_not_null(beat)
	assert_eq(beat, second_beat)
	assert_ne(beat, downbeat)
	assert_eq(beat.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_eq(beat.mix_rate, 44_100)
	assert_false(beat.stereo)
	assert_gt(beat.data.size(), 0)
	assert_lte(beat.get_length(), 0.045)
	var input_kick := guide.stream_for_cue(&"input_kick") as AudioStreamWAV
	var hold_kick := guide.stream_for_cue(&"hold_kick") as AudioStreamWAV
	assert_eq(input_kick, guide.stream_for_cue(&"input_kick"))
	assert_ne(input_kick, hold_kick)
	assert_eq(input_kick.get_length(), 0.09)
	assert_gt(hold_kick.get_length(), 0.074)
	assert_lt(hold_kick.get_length(), 0.076)
	assert_ne(input_kick.data.decode_s16(2 * 2), 0)
	assert_ne(hold_kick.data.decode_s16(2 * 2), 0)


func test_volume_hierarchy_keeps_metronome_quietest() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	assert_lt(guide.beat_volume_db, guide.downbeat_volume_db)
	assert_lt(guide.beat_volume_db, guide.input_volume_db)
	assert_lt(guide.beat_volume_db, guide.input_kick_volume_db)
	assert_lt(guide.beat_volume_db, guide.hold_kick_volume_db)
	assert_lt(guide.input_kick_volume_db, guide.outcome_volume_db)
	assert_lt(guide.hold_kick_volume_db, guide.outcome_volume_db)
	assert_lt(guide.beat_volume_db, guide.phase_volume_db)
	assert_lt(guide.beat_volume_db, guide.outcome_volume_db)
	assert_lt(guide.sailing_beat_volume_db, guide.beat_volume_db)
	guide.phase_volume_db = guide.beat_volume_db - 1.0
	assert_true("Keep beat_volume_db lower than the downbeat, input, phase, and outcome volumes." in guide._get_configuration_warnings())
	guide.phase_volume_db = -9.0
	guide.input_kick_volume_db = guide.outcome_volume_db
	assert_true("Keep input_kick_volume_db and hold_kick_volume_db lower than outcome_volume_db." in guide._get_configuration_warnings())
	guide.input_kick_volume_db = -7.0
	guide.hold_kick_volume_db = guide.outcome_volume_db
	assert_true("Keep input_kick_volume_db and hold_kick_volume_db lower than outcome_volume_db." in guide._get_configuration_warnings())


func test_world_beats_are_quieter_while_sailing_and_keep_absolute_identity() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_world_beats([
		{"absolute_beat": 12, "timestamp_us": 5_000_000, "bpm": 72.0, "beat_us": 833_333},
	], true)
	guide.apply_world_beats([
		{"absolute_beat": 13, "timestamp_us": 5_833_333, "bpm": 72.0, "beat_us": 833_333},
	], false)
	assert_signal_emit_count(guide, "cue_requested", 2)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[2], guide.sailing_beat_volume_db)
	assert_eq(get_signal_parameters(guide, "cue_requested", 1)[2], guide.beat_volume_db)


func test_commands_and_events_keep_non_input_cues_without_timers() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_commands([
		{"type": &"beat", "absolute_beat": 8, "card_index": 0, "is_downbeat": true},
		{"type": &"hit", "card_index": 0, "hit_index": 0, "is_valid": true},
		{"type": &"confirm", "card_index": 0, "grade": &"perfect"},
		{"type": &"phase_changed", "state": &"struggle"},
	])
	guide.apply_events([
		{"type": &"fish_bite"}, {"type": &"hooked"}, {"type": &"line_recalled"},
		{"type": &"fish_revealed"}, {"type": &"fish_escaped"},
	])
	assert_signal_emit_count(guide, "cue_requested", 7)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[0], &"downbeat")
	assert_eq(get_signal_parameters(guide, "cue_requested", 1)[0], &"phase")
	assert_eq(get_signal_parameters(guide, "cue_requested", 2)[0], &"bite")
	assert_eq(get_signal_parameters(guide, "cue_requested", 3)[0], &"hooked")
	assert_eq(get_signal_parameters(guide, "cue_requested", 4)[0], &"reel")
	assert_eq(get_signal_parameters(guide, "cue_requested", 5)[0], &"catch")
	assert_eq(get_signal_parameters(guide, "cue_requested", 6)[0], &"escape")
	assert_false(guide.has_node("Timer"))


func test_press_audio_is_immediate_and_judgment_does_not_duplicate_it() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_player_input({"edge": &"press", "card_type": &"tap",
		"timestamp_us": 0, "beat_duration_us": 1_000_000})
	guide.apply_commands([
		{"type": &"hit", "card_index": 0, "hit_index": 0, "is_valid": true},
		{"type": &"confirm", "card_index": 0, "grade": &"perfect"},
	])
	assert_signal_emit_count(guide, "cue_requested", 1)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[0], &"input_kick")


func test_hold_audio_repeats_and_release_stops() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_player_input({"edge": &"press", "card_type": &"hold",
		"timestamp_us": 0, "beat_duration_us": 1_000_000})
	assert_signal_emit_count(guide, "cue_requested", 1)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[0], &"hold_kick")
	guide.advance_input_audio(500_000)
	assert_signal_emit_count(guide, "cue_requested", 3)
	assert_eq(get_signal_parameters(guide, "cue_requested", 1)[0], &"hold_kick")
	assert_eq(get_signal_parameters(guide, "cue_requested", 2)[0], &"hold_kick")
	guide.apply_player_input({"edge": &"release", "card_type": &"hold",
		"timestamp_us": 600_000, "beat_duration_us": 1_000_000})
	assert_signal_emit_count(guide, "cue_requested", 3)
	guide.advance_input_audio(2_000_000)
	assert_signal_emit_count(guide, "cue_requested", 3)


func test_reset_input_audio_stops_active_hold_cadence() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_player_input({"edge": &"press", "card_type": &"hold",
		"timestamp_us": 0, "beat_duration_us": 1_000_000})
	var channel := guide.get_node("HoldInputChannel") as AudioStreamPlayer
	assert_true(channel.playing)
	guide.reset_input_audio()
	assert_false(channel.playing)
	guide.advance_input_audio(1_000_000)
	assert_signal_emit_count(guide, "cue_requested", 1)


func test_assigned_input_kick_streams_and_volumes_reach_their_playback_channels() -> void:
	var guide := FishingAudioGuideScript.new()
	var input_assigned := AudioStreamWAV.new()
	var hold_assigned := AudioStreamWAV.new()
	guide.input_kick_stream = input_assigned
	guide.hold_kick_stream = hold_assigned
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_player_input({"edge": &"press", "card_type": &"tap",
		"timestamp_us": 0, "beat_duration_us": 1_000_000})
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[0], &"input_kick")
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[1], input_assigned)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[2], guide.input_kick_volume_db)
	assert_eq((guide.get_node("InputChannel") as AudioStreamPlayer).stream, input_assigned)
	guide.reset_input_audio()
	guide.apply_player_input({"edge": &"press", "card_type": &"hold",
		"timestamp_us": 0, "beat_duration_us": 1_000_000})
	assert_eq(get_signal_parameters(guide, "cue_requested", 1)[0], &"hold_kick")
	assert_eq(get_signal_parameters(guide, "cue_requested", 1)[1], hold_assigned)
	assert_eq(get_signal_parameters(guide, "cue_requested", 1)[2], guide.hold_kick_volume_db)
	assert_eq((guide.get_node("HoldInputChannel") as AudioStreamPlayer).stream, hold_assigned)


func test_same_batch_hooked_and_terminal_cues_keep_distinct_playback_channels() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	guide.apply_events([{"type": &"hooked"}, {"type": &"fish_revealed"}])
	var hooked_channel := guide.get_node_or_null("HookedChannel") as AudioStreamPlayer
	assert_not_null(hooked_channel)
	if hooked_channel == null:
		return
	var outcome_channel := guide.get_node("OutcomeChannel") as AudioStreamPlayer
	assert_ne(hooked_channel, outcome_channel)
	assert_eq(hooked_channel.stream, guide.stream_for_cue(&"hooked"))
	assert_eq(outcome_channel.stream, guide.stream_for_cue(&"catch"))


func test_assigned_stream_overrides_fallback_and_uses_cue_volume() -> void:
	var guide := FishingAudioGuideScript.new()
	var assigned := AudioStreamWAV.new()
	guide.hooked_stream = assigned
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_events([{"type": &"hooked"}])
	assert_eq(guide.stream_for_cue(&"hooked"), assigned)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[1], assigned)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[2], guide.outcome_volume_db)


func test_each_exported_stream_overrides_its_matching_fallback() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	var streams: Array[AudioStreamWAV] = []
	for cue_id in [&"beat", &"downbeat", &"input", &"input_kick", &"hold_kick", &"phase", &"bite", &"hooked", &"reel", &"catch", &"escape"]:
		var stream := AudioStreamWAV.new()
		streams.append(stream)
		guide.set("%s_stream" % cue_id, stream)
		assert_eq(guide.stream_for_cue(cue_id), stream)


func test_malformed_and_unknown_messages_are_ignored() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	watch_signals(guide)
	guide.apply_commands([null, [], {"type": &"unknown"}, {"type": &"beat"}])
	guide.apply_events([null, [], {"type": &"unknown"}, {"type": &"hooked", "extra": true}])
	assert_signal_emit_count(guide, "cue_requested", 1)
	assert_eq(get_signal_parameters(guide, "cue_requested", 0)[0], &"hooked")


func test_repeated_ready_keeps_the_same_six_channels() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	var initial_channels := guide.get_children().filter(func(child: Node) -> bool: return child is AudioStreamPlayer)
	guide._ready()
	var repeated_channels := guide.get_children().filter(func(child: Node) -> bool: return child is AudioStreamPlayer)
	assert_eq(initial_channels.size(), 6)
	assert_eq(repeated_channels.size(), 6)
	assert_eq(initial_channels, repeated_channels)
	assert_eq(guide.find_children("*", "Timer", true, false).size(), 0)
	for channel_value in repeated_channels:
		var channel := channel_value as AudioStreamPlayer
		assert_eq(channel.get_signal_connection_list(&"finished").size(), 0)


func test_ordinary_beat_signal_precedes_playback() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	var signal_state := {"playing": true}
	guide.cue_requested.connect(func(_cue_id: StringName, _stream: AudioStream, _volume_db: float) -> void:
		signal_state.playing = (guide.get_node("BeatChannel") as AudioStreamPlayer).playing
	)
	guide.apply_commands([{"type": &"beat", "absolute_beat": 9, "card_index": 1, "is_downbeat": false}])
	assert_false(signal_state.playing)


func test_every_fallback_cue_has_distinct_linearly_decaying_pcm() -> void:
	var guide := FishingAudioGuideScript.new()
	add_child_autofree(guide)
	var data_by_cue: Dictionary = {}
	for cue_id in [&"beat", &"downbeat", &"input", &"input_kick", &"hold_kick", &"phase", &"bite", &"hooked", &"reel", &"catch", &"escape"]:
		data_by_cue[cue_id] = (guide.stream_for_cue(cue_id) as AudioStreamWAV).data
	for first_cue in data_by_cue:
		for second_cue in data_by_cue:
			if first_cue != second_cue:
				assert_ne(data_by_cue[first_cue], data_by_cue[second_cue])
	var beat_data := data_by_cue[&"beat"] as PackedByteArray
	assert_gt(absi(beat_data.decode_s16(0)), absi(beat_data.decode_s16(44 * 2)))
	assert_gt(absi(beat_data.decode_s16(44 * 2)), absi(beat_data.decode_s16(88 * 2)))
