class_name FishingInputMapDefaults
extends RefCounted

const ACTION_FISHING := &"fishing_action"
const ACTION_FORWARD := &"canoe_forward"
const ACTION_REVERSE := &"canoe_reverse"
const ACTION_LEFT := &"canoe_turn_left"
const ACTION_RIGHT := &"canoe_turn_right"


static func ensure_defaults(save_project_settings := false) -> Dictionary:
	var changed := false
	for definition in _definitions():
		var action: StringName = definition.action
		var default_event: InputEvent = definition.event
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			changed = true
		if not _has_matching_event(action, default_event):
			InputMap.action_add_event(action, default_event)
			changed = true
		if _sync_project_setting(action):
			changed = true
	if changed and save_project_settings:
		var saved := ProjectSettings.save()
		if saved != OK:
			return {"ok": false, "error": &"project_settings_save_failed", "code": saved}
	return {"ok": true, "changed": changed}


static func _sync_project_setting(action: StringName) -> bool:
	var setting_name := "input/%s" % action
	var events := InputMap.action_get_events(action).duplicate(true)
	var desired := {
		"deadzone": InputMap.action_get_deadzone(action),
		"events": events,
	}
	var current: Variant = ProjectSettings.get_setting(setting_name, null)
	if current is Dictionary and _settings_match(current, desired):
		return false
	ProjectSettings.set_setting(setting_name, desired)
	return true


static func _settings_match(current: Dictionary, desired: Dictionary) -> bool:
	if not is_equal_approx(float(current.get("deadzone", -1.0)), float(desired.deadzone)):
		return false
	var current_events: Variant = current.get("events", [])
	if not current_events is Array or current_events.size() != desired.events.size():
		return false
	for index in current_events.size():
		if not current_events[index] is InputEvent \
				or not current_events[index].is_match(desired.events[index], true):
			return false
	return true


static func count_default_event(action: StringName) -> int:
	var expected := _default_for(action)
	if expected == null or not InputMap.has_action(action):
		return 0
	var count := 0
	for event in InputMap.action_get_events(action):
		if event.is_match(expected, true):
			count += 1
	return count


static func _has_matching_event(action: StringName, expected: InputEvent) -> bool:
	for event in InputMap.action_get_events(action):
		if event.is_match(expected, true):
			return true
	return false


static func _default_for(action: StringName) -> InputEvent:
	for definition in _definitions():
		if definition.action == action:
			return definition.event
	return null


static func _definitions() -> Array[Dictionary]:
	return [
		{"action": ACTION_FISHING, "event": _physical_key(KEY_SPACE)},
		{"action": ACTION_FORWARD, "event": _physical_key(KEY_W)},
		{"action": ACTION_REVERSE, "event": _physical_key(KEY_S)},
		{"action": ACTION_LEFT, "event": _physical_key(KEY_A)},
		{"action": ACTION_RIGHT, "event": _physical_key(KEY_D)},
	]


static func _physical_key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	return event
