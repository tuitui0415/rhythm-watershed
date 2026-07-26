@tool
class_name FishPresentationPreviewController
extends Node

const Formatter = preload(
	"res://scripts/presentation/world_strategy_info_formatter.gd")

@export var camera_controller_path: NodePath
@export var return_confirmation_path: NodePath
@export var fish_host_paths: Array[NodePath] = []
@export var info_display_paths: Array[NodePath] = []
@export var confirmation_paths: Array[NodePath] = []
@export var focus_transforms: Array[Transform3D] = []
@export var overview_transform := Transform3D.IDENTITY
@export_range(0.0, 4.0, 0.1) var midpoint_lift := 1.2
@export_tool_button("Focus Catfish", "Callable") \
	var focus_catfish: Callable = _focus_catfish
@export_tool_button("Focus Crucian Carp", "Callable") \
	var focus_crucian_carp: Callable = _focus_crucian_carp
@export_tool_button("Focus Snakehead", "Callable") \
	var focus_snakehead: Callable = _focus_snakehead
@export_tool_button("Focus Stream Trout", "Callable") \
	var focus_stream_trout: Callable = _focus_stream_trout
@export_tool_button("Return Overview", "Callable") \
	var return_overview: Callable = _return_overview

var sample_records: Array[Dictionary] = []


func configure_sample_records(records: Array[Dictionary]) -> void:
	sample_records.clear()
	for record in records:
		sample_records.append(record.duplicate(true))


func select_fish(index: int) -> Dictionary:
	var resolved := _resolve()
	if not resolved.ok:
		return resolved
	if resolved.camera.is_interaction_locked():
		return {"ok": false, "error": &"interaction_locked"}
	if index < 0 or index >= fish_host_paths.size():
		return {"ok": false, "error": &"invalid_fish_index"}
	var host: Node = get_node(fish_host_paths[index])
	var display: Node = get_node(info_display_paths[index])
	var confirmation: Node = get_node(confirmation_paths[index])
	var record: Dictionary = sample_records[index].duplicate(true)
	var presented: Dictionary = host.present(record.fish_id, true)
	if not presented.ok:
		return presented
	var formatted: Dictionary = Formatter.format_warehouse_entry(record)
	if not formatted.ok:
		return formatted
	var displayed: Dictionary = display.apply_record(formatted.value)
	if not displayed.ok:
		return displayed
	host.play_reveal()
	confirmation.play_reveal()
	var camera: Camera3D = get_node(resolved.camera.camera_path)
	var midpoint := camera.transform.interpolate_with(focus_transforms[index], 0.5)
	midpoint.origin.y += midpoint_lift
	return resolved.camera.request_transition(
		focus_transforms[index], midpoint, true)


func return_to_overview() -> Dictionary:
	var resolved := _resolve()
	if not resolved.ok:
		return resolved
	if resolved.camera.is_interaction_locked():
		return {"ok": false, "error": &"interaction_locked"}
	var camera: Camera3D = get_node(resolved.camera.camera_path)
	var midpoint := camera.transform.interpolate_with(overview_transform, 0.5)
	midpoint.origin.y += midpoint_lift
	var result: Dictionary = resolved.camera.request_transition(
		overview_transform, midpoint, true)
	if result.ok and resolved.return_confirmation != null:
		resolved.return_confirmation.play_success()
	return result


func _focus_catfish() -> void:
	select_fish(0)


func _focus_crucian_carp() -> void:
	select_fish(1)


func _focus_snakehead() -> void:
	select_fish(2)


func _focus_stream_trout() -> void:
	select_fish(3)


func _return_overview() -> void:
	return_to_overview()


func _on_fish_input_event(_camera: Node, event: InputEvent,
		_event_position: Vector3, _normal: Vector3, _shape_index: int,
		index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		select_fish(index)


func _on_return_input_event(_camera: Node, event: InputEvent,
		_event_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		return_to_overview()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if camera_controller_path.is_empty() \
			or get_node_or_null(camera_controller_path) == null:
		warnings.append("Assign camera_controller_path.")
	if return_confirmation_path.is_empty() \
			or get_node_or_null(return_confirmation_path) == null:
		warnings.append("Assign return_confirmation_path.")
	var count := fish_host_paths.size()
	if count == 0 or info_display_paths.size() != count \
			or confirmation_paths.size() != count \
			or focus_transforms.size() != count \
			or sample_records.size() != count:
		warnings.append("Fish preview arrays must have one aligned entry per fish.")
	else:
		for index in count:
			if get_node_or_null(fish_host_paths[index]) == null \
					or get_node_or_null(info_display_paths[index]) == null \
					or get_node_or_null(confirmation_paths[index]) == null:
				warnings.append("Preview entry %d has an invalid node path." % index)
	return warnings


func _resolve() -> Dictionary:
	var warnings := _get_configuration_warnings()
	if not warnings.is_empty():
		return {"ok": false, "error": &"invalid_preview_wiring"}
	return {"ok": true, "camera": get_node(camera_controller_path),
		"return_confirmation": get_node(return_confirmation_path)}
