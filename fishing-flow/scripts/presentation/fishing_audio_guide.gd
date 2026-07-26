class_name FishingAudioGuide
extends Node

const InputAudioScheduler = preload("res://scripts/presentation/rhythm_input_audio_scheduler.gd")

signal cue_requested(cue_id: StringName, stream: AudioStream, volume_db: float)

const FALLBACK_MIX_RATE := 44_100
const FALLBACK_DURATION_S := 0.03

@export var beat_stream: AudioStream
@export var downbeat_stream: AudioStream
@export var input_stream: AudioStream
@export var input_kick_stream: AudioStream
@export var hold_kick_stream: AudioStream
@export var phase_stream: AudioStream
@export var bite_stream: AudioStream
@export var hooked_stream: AudioStream
@export var reel_stream: AudioStream
@export var catch_stream: AudioStream
@export var escape_stream: AudioStream
@export var beat_volume_db := -18.0
@export var sailing_beat_volume_db := -24.0
@export var downbeat_volume_db := -12.0
@export var input_volume_db := -6.0
@export var input_kick_volume_db := -7.0
@export var hold_kick_volume_db := -8.0
@export var phase_volume_db := -9.0
@export var outcome_volume_db := -3.0

var _fallback_streams: Dictionary = {}
var _channels: Dictionary = {}
var _input_scheduler := InputAudioScheduler.new()


func _ready() -> void:
	_ensure_channels()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if beat_volume_db >= downbeat_volume_db or beat_volume_db >= input_volume_db \
			or beat_volume_db >= input_kick_volume_db or beat_volume_db >= hold_kick_volume_db \
			or beat_volume_db >= phase_volume_db or beat_volume_db >= outcome_volume_db:
		warnings.append("Keep beat_volume_db lower than the downbeat, input, phase, and outcome volumes.")
	if input_kick_volume_db >= outcome_volume_db or hold_kick_volume_db >= outcome_volume_db:
		warnings.append("Keep input_kick_volume_db and hold_kick_volume_db lower than outcome_volume_db.")
	if sailing_beat_volume_db >= beat_volume_db:
		warnings.append("Keep sailing_beat_volume_db lower than beat_volume_db.")
	return warnings


func stream_for_cue(cue_id: StringName) -> AudioStream:
	var assigned := _assigned_stream_for_cue(cue_id)
	if assigned != null:
		return assigned
	if not _fallback_streams.has(cue_id):
		_fallback_streams[cue_id] = _build_fallback_stream(cue_id)
	return _fallback_streams[cue_id]


func apply_commands(commands: Array) -> void:
	for command_value in commands:
		if not command_value is Dictionary:
			continue
		var command: Dictionary = command_value
		match command.get("type", &""):
			&"beat":
				if command.get("absolute_beat") is int and command.get("card_index") is int and command.get("is_downbeat") is bool:
					_request_cue(&"downbeat" if command.is_downbeat else &"beat")
			&"phase_changed":
				if command.get("state") is StringName:
					_request_cue(&"phase")


func apply_events(events: Array) -> void:
	for event_value in events:
		if not event_value is Dictionary:
			continue
		var semantic_event: Dictionary = event_value
		match semantic_event.get("type", &""):
			&"fish_bite":
				_request_cue(&"bite")
			&"hooked":
				_request_cue(&"hooked")
			&"line_recalled":
				_request_cue(&"reel")
			&"fish_revealed":
				_request_cue(&"catch")
			&"fish_escaped":
				_request_cue(&"escape")


func apply_world_beats(beats: Array, sailing: bool) -> void:
	for value in beats:
		if not value is Dictionary:
			continue
		if not value.get("absolute_beat") is int or not value.get("timestamp_us") is int:
			continue
		_request_cue(&"beat", sailing_beat_volume_db if sailing else beat_volume_db)


func apply_player_input(message: Dictionary) -> void:
	_play_input_cues(_input_scheduler.apply_input(message))


func advance_input_audio(now_us: int) -> void:
	_play_input_cues(_input_scheduler.advance_to(now_us))


func reset_input_audio() -> void:
	_input_scheduler.reset()
	var channel := _channels.get(&"hold_kick") as AudioStreamPlayer
	if channel != null:
		channel.stop()


func _ensure_channels() -> void:
	_add_channel(&"beat", &"BeatChannel")
	_add_channel(&"input", &"InputChannel")
	_add_channel(&"hold_kick", &"HoldInputChannel")
	_add_channel(&"phase", &"PhaseChannel")
	_add_channel(&"hooked", &"HookedChannel")
	_add_channel(&"outcome", &"OutcomeChannel")


func _add_channel(channel_id: StringName, node_name: StringName) -> void:
	var existing := get_node_or_null(NodePath(node_name)) as AudioStreamPlayer
	if existing == null:
		existing = AudioStreamPlayer.new()
		existing.name = node_name
		add_child(existing)
	_channels[channel_id] = existing


func _request_cue(cue_id: StringName, volume_override: Variant = null) -> void:
	_ensure_channels()
	var stream := stream_for_cue(cue_id)
	var channel := _channels[_channel_for_cue(cue_id)] as AudioStreamPlayer
	var volume_db := float(volume_override) if volume_override is float or volume_override is int \
		else _volume_for_cue(cue_id)
	channel.stream = stream
	channel.volume_db = volume_db
	cue_requested.emit(cue_id, stream, volume_db)
	channel.play()


func _play_input_cues(result: Dictionary) -> void:
	if not result.get("ok", false):
		return
	for cue in result.get("cues", []):
		if cue is Dictionary and cue.get("cue_id") is StringName:
			_request_cue(cue.cue_id)


func _channel_for_cue(cue_id: StringName) -> StringName:
	if cue_id == &"beat" or cue_id == &"downbeat":
		return &"beat"
	if cue_id == &"input" or cue_id == &"input_kick" or cue_id == &"reel":
		return &"input"
	if cue_id == &"hold_kick":
		return &"hold_kick"
	if cue_id == &"phase":
		return &"phase"
	if cue_id == &"hooked":
		return &"hooked"
	return &"outcome"


func _volume_for_cue(cue_id: StringName) -> float:
	match cue_id:
		&"beat":
			return beat_volume_db
		&"downbeat":
			return downbeat_volume_db
		&"input", &"reel":
			return input_volume_db
		&"input_kick":
			return input_kick_volume_db
		&"hold_kick":
			return hold_kick_volume_db
		&"phase":
			return phase_volume_db
	return outcome_volume_db


func _assigned_stream_for_cue(cue_id: StringName) -> AudioStream:
	match cue_id:
		&"beat": return beat_stream
		&"downbeat": return downbeat_stream
		&"input": return input_stream
		&"input_kick": return input_kick_stream
		&"hold_kick": return hold_kick_stream
		&"phase": return phase_stream
		&"bite": return bite_stream
		&"hooked": return hooked_stream
		&"reel": return reel_stream
		&"catch": return catch_stream
		&"escape": return escape_stream
	return null


func _build_fallback_stream(cue_id: StringName) -> AudioStreamWAV:
	if cue_id == &"input_kick":
		return _build_kick_stream(72.0, 0.09)
	if cue_id == &"hold_kick":
		return _build_kick_stream(62.0, 0.075)
	var profile := _fallback_profile(cue_id)
	var peak_amplitude := float(profile.amplitude)
	var period := int(profile.period)
	var sample_count := int(round(FALLBACK_MIX_RATE * FALLBACK_DURATION_S))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for sample_index in sample_count:
		var progress := float(sample_index) / float(sample_count)
		var polarity: float = 1.0 if sample_index % period < int(period / 2.0) else -1.0
		var amplitude: float = peak_amplitude * (1.0 - progress) * polarity
		data.encode_s16(sample_index * 2, int(clampf(amplitude, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = FALLBACK_MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


func _build_kick_stream(frequency_hz: float, duration_s: float) -> AudioStreamWAV:
	var sample_count := int(round(FALLBACK_MIX_RATE * duration_s))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for index in sample_count:
		var progress := float(index) / float(sample_count)
		var phase := TAU * frequency_hz * float(index) / float(FALLBACK_MIX_RATE)
		var envelope := (1.0 - progress) * (1.0 - progress)
		data.encode_s16(index * 2, int(sin(phase) * envelope * 0.62 * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = FALLBACK_MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


func _fallback_profile(cue_id: StringName) -> Dictionary:
	match cue_id:
		&"beat": return {"amplitude": 0.18, "period": 44}
		&"downbeat": return {"amplitude": 0.32, "period": 28}
		&"input": return {"amplitude": 0.52, "period": 18}
		&"phase": return {"amplitude": 0.40, "period": 24}
		&"bite": return {"amplitude": 0.60, "period": 16}
		&"hooked": return {"amplitude": 0.68, "period": 14}
		&"reel": return {"amplitude": 0.48, "period": 20}
		&"catch": return {"amplitude": 0.76, "period": 10}
		&"escape": return {"amplitude": 0.64, "period": 12}
	return {"amplitude": 0.36, "period": 22}
