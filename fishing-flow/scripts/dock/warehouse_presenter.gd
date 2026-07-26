@tool
class_name WarehousePresenter
extends Node

const FISH_IDS: Array[StringName] = [
	&"catfish", &"crucian_carp", &"snakehead", &"stream_trout",
]
const Formatter = preload("res://scripts/presentation/world_strategy_info_formatter.gd")
const InfoDisplay = preload("res://scripts/presentation/world_space_info_display_3d.gd")

@export var fish_ids: Array[StringName] = []
@export var slot_root_paths: Array[NodePath] = []
@export var model_host_paths: Array[NodePath] = []
@export var info_display_paths: Array[NodePath] = []
@export_node_path("Node3D") var empty_display_path: NodePath
@export_range(0.5, 1.0, 0.01) var zero_count_scale := 0.86

var _source: Node
var _baseline_scales := {}
var _last_successful_projection := {}
var _has_successful_projection := false
var _reported := {}


func bind_session(source: Node) -> Dictionary:
	if source == null or not source.has_method(&"warehouse_entries") \
			or not source.has_signal(&"session_changed"):
		return {"ok": false, "error": &"invalid_session_source"}
	if _source != source:
		_disconnect_source()
		_source = source
	var callback := Callable(self, "_on_session_changed")
	if not _source.is_connected(&"session_changed", callback):
		_source.connect(&"session_changed", callback)
	return refresh()


func refresh() -> Dictionary:
	var resolved := _resolve_slots()
	if not resolved.ok:
		_report_once(resolved.error)
		return resolved
	if _source == null:
		return {"ok": false, "error": &"session_not_bound"}
	var source_result: Variant = _source.warehouse_entries()
	if not source_result is Dictionary:
		return {"ok": false, "error": &"invalid_warehouse_entries"}
	var copied_result: Dictionary = source_result.duplicate(true)
	if not copied_result.get("ok", false):
		return copied_result
	if not copied_result.get("entries", null) is Array:
		return {"ok": false, "error": &"invalid_warehouse_entries"}
	var planned := _plan_projection(copied_result.entries.duplicate(true), resolved)
	if not planned.ok:
		return planned
	return _commit_projection(resolved, planned.entries)


func clear_warehouse() -> Dictionary:
	var resolved := _resolve_slots()
	if not resolved.ok:
		_report_once(resolved.error)
		return resolved
	return _commit_projection(resolved, _empty_projection())


func _exit_tree() -> void:
	_disconnect_source()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if fish_ids != FISH_IDS:
		warnings.append("fish_ids must match the fixed four-fish warehouse order.")
	if slot_root_paths.size() != FISH_IDS.size():
		warnings.append("slot_root_paths must contain one Node3D path per fish_id.")
	if model_host_paths.size() != FISH_IDS.size():
		warnings.append("model_host_paths must contain one FishModelHost3D path per fish_id.")
	if info_display_paths.size() != FISH_IDS.size():
		warnings.append("info_display_paths must contain one WorldSpaceInfoDisplay3D path per fish_id.")
	if not empty_display_path.is_empty() \
			and get_node_or_null(empty_display_path) is not Node3D:
		warnings.append("Assign empty_display_path to a Node3D when used.")
	var limit := mini(fish_ids.size(), FISH_IDS.size())
	for index in limit:
		if index < slot_root_paths.size() \
				and get_node_or_null(slot_root_paths[index]) is not Node3D:
			warnings.append("slot_root_paths[%d] must reference a Node3D." % index)
		if index < model_host_paths.size():
			var host := get_node_or_null(model_host_paths[index])
			if host == null or not host.has_method(&"present"):
				warnings.append("model_host_paths[%d] must reference a FishModelHost3D." % index)
		if index < info_display_paths.size():
			var display := get_node_or_null(info_display_paths[index])
			if display == null or not display.has_method(&"apply_record"):
				warnings.append("info_display_paths[%d] must reference a WorldSpaceInfoDisplay3D." % index)
	return warnings


func _resolve_slots() -> Dictionary:
	if not _get_configuration_warnings().is_empty():
		return {"ok": false, "error": &"invalid_warehouse_wiring"}
	var slots: Array = []
	var by_id := {}
	for index in FISH_IDS.size():
		var root: Node3D = get_node(slot_root_paths[index])
		var key := root.get_instance_id()
		if not _baseline_scales.has(key):
			_baseline_scales[key] = root.scale
		var slot := {
			"root": root,
			"host": get_node(model_host_paths[index]),
			"display": get_node(info_display_paths[index]),
			"baseline_scale": _baseline_scales[key],
		}
		slots.append(slot)
		by_id[fish_ids[index]] = slot
	return {
		"ok": true,
		"slots": slots,
		"by_id": by_id,
		"empty_display": get_node_or_null(empty_display_path) as Node3D,
	}


func _plan_projection(entries: Array, resolved: Dictionary) -> Dictionary:
	var planned := _empty_projection()
	var seen := {}
	for value in entries:
		if not value is Dictionary:
			return {"ok": false, "error": &"invalid_warehouse_entry"}
		var entry: Dictionary = value.duplicate(true)
		var fish_id: Variant = entry.get("fish_id", &"")
		if not fish_id is StringName or not resolved.by_id.has(fish_id):
			return {"ok": false, "error": &"unknown_fish_id"}
		if seen.has(fish_id):
			return {"ok": false, "error": &"duplicate_fish_id"}
		seen[fish_id] = true
		var formatted: Dictionary = Formatter.format_warehouse_entry(entry)
		if not formatted.ok:
			return formatted
		for card in formatted.value.cards:
			if card not in InfoDisplay.CARD_SYMBOLS:
				return {"ok": false, "error": &"unknown_card"}
		planned[fish_id] = {
			"record": formatted.value.duplicate(true),
			"count": int(entry.count),
			"discovered": true,
			"visible": true,
		}
	return {"ok": true, "entries": planned}


func _apply_projection(resolved: Dictionary, planned: Dictionary) -> Dictionary:
	for slot in resolved.slots:
		slot.root.visible = false
	var has_discovery := false
	for fish_id in fish_ids:
		var slot: Dictionary = resolved.by_id[fish_id]
		var projection: Dictionary = planned[fish_id]
		var visible := bool(projection.visible)
		has_discovery = has_discovery or visible
		var scale_factor := zero_count_scale \
			if visible and projection.count == 0 else 1.0
		slot.root.scale = slot.baseline_scale * scale_factor
		var model_result: Dictionary = slot.host.present(
			fish_id, bool(projection.discovered))
		if not model_result.ok:
			return model_result
		var display_result: Dictionary = slot.display.apply_record(projection.record)
		if not display_result.ok:
			return display_result
		slot.root.visible = visible
	if resolved.empty_display != null:
		resolved.empty_display.visible = not has_discovery
	return {"ok": true}


func _empty_projection() -> Dictionary:
	var planned := {}
	for fish_id in fish_ids:
		planned[fish_id] = {
			"record": {
				"title": "",
				"primary": "",
				"secondary": "",
				"cards": [],
			},
			"count": 0,
			"discovered": false,
			"visible": false,
		}
	return planned


func _commit_projection(resolved: Dictionary, planned: Dictionary) -> Dictionary:
	var applied := _apply_projection(resolved, planned)
	if applied.ok:
		_play_increased_reveals(resolved, planned)
		_last_successful_projection = planned.duplicate(true)
		_has_successful_projection = true
		return {"ok": true}
	if not _has_successful_projection:
		return applied
	var rollback := _apply_projection(
		resolved, _last_successful_projection.duplicate(true))
	if rollback.ok:
		return applied
	var failure := {
		"ok": false,
		"error": &"warehouse_projection_rollback_failed",
		"cause": applied.get("error", &"projection_apply_failed"),
		"rollback_error": rollback.get("error", &"projection_rollback_failed"),
	}
	_report_once(failure.error)
	return failure


func _play_increased_reveals(resolved: Dictionary, planned: Dictionary) -> void:
	for fish_id in fish_ids:
		var projection: Dictionary = planned[fish_id]
		var previous: Dictionary = _last_successful_projection.get(fish_id, {})
		if int(projection.count) <= int(previous.get("count", 0)):
			continue
		var host: Node = resolved.by_id[fish_id].host
		if host.has_method(&"play_reveal"):
			host.call(&"play_reveal")


func _disconnect_source() -> void:
	if _source == null:
		return
	var callback := Callable(self, "_on_session_changed")
	if is_instance_valid(_source) and _source.is_connected(&"session_changed", callback):
		_source.disconnect(&"session_changed", callback)
	_source = null


func _on_session_changed(_snapshot: Dictionary) -> void:
	refresh()


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	push_warning("WarehousePresenter: %s" % code)
