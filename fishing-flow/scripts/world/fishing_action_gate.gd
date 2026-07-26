class_name FishingActionGate
extends RefCounted

const OWNER_SAILING := &"sailing"
const OWNER_SELECTION := &"selection"
const OWNER_COUNT_IN := &"count_in"
const OWNER_FLOW := &"flow"
const OWNER_RESULT := &"result"

var _owner: StringName = OWNER_SAILING
var _pending_rod_id: StringName = &""
var _selection_press_seen := false


func begin_selection(rod_id: StringName) -> Dictionary:
	if rod_id.is_empty():
		return {"ok": false, "error": &"invalid_rod"}
	if _owner != OWNER_SAILING:
		return {"ok": false, "error": &"input_owned"}
	_owner = OWNER_SELECTION
	_pending_rod_id = rod_id
	_selection_press_seen = false
	return {"ok": true}


func handle_edge(pressed: bool) -> Dictionary:
	match _owner:
		OWNER_SELECTION:
			if pressed:
				if _selection_press_seen:
					return _ignored(true)
				_selection_press_seen = true
				return {"ok": true, "consumed": true, "kind": &"selection_press"}
			if not _selection_press_seen:
				return _ignored(true)
			var rod_id := _pending_rod_id
			_pending_rod_id = &""
			_selection_press_seen = false
			_owner = OWNER_COUNT_IN
			return {"ok": true, "consumed": true,
				"kind": &"selection_committed", "rod_id": rod_id}
		OWNER_FLOW:
			return {"ok": true, "consumed": true,
				"kind": &"rhythm_press" if pressed else &"rhythm_release"}
		OWNER_COUNT_IN, OWNER_RESULT:
			return _ignored(true)
	return _ignored(false)


func enter_count_in() -> void:
	_owner = OWNER_COUNT_IN
	_clear_selection()


func enter_flow() -> void:
	_owner = OWNER_FLOW
	_clear_selection()


func enter_result() -> void:
	_owner = OWNER_RESULT
	_clear_selection()


func enter_sailing() -> void:
	_owner = OWNER_SAILING
	_clear_selection()


func owner() -> StringName:
	return _owner


func _clear_selection() -> void:
	_pending_rod_id = &""
	_selection_press_seen = false


func _ignored(consumed: bool) -> Dictionary:
	return {"ok": true, "consumed": consumed, "kind": &"ignored"}
