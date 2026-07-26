@tool
class_name DockShopPresenter
extends Node

const Formatter = preload(
	"res://scripts/presentation/world_strategy_info_formatter.gd")
const CARD_SYMBOLS := {
	&"rest": "○",
	&"tap": "●",
	&"double": "●●",
	&"triple": "●●●",
	&"hold": "▬",
}

@export_node_path("Node3D") var fish_records_root_path: NodePath
@export_node_path("Area3D") var till_area_path: NodePath
@export_node_path("Label3D") var coins_label_path: NodePath
@export var rod_ids: Array[StringName] = []
@export var rod_area_paths: Array[NodePath] = []
@export var rod_label_paths: Array[NodePath] = []
@export_node_path("Node") var till_feedback_path: NodePath
@export_node_path("Node") var rod_feedback_path: NodePath
@export_range(0.5, 2.0, 0.05) var record_width := 1.5
@export_range(0.25, 1.0, 0.05) var record_height := 0.62

var _source: Node
var _records_root: Node3D
var _till_area: Area3D
var _coins_label: Label3D
var _rod_areas := {}
var _rod_labels := {}
var _till_feedback: Node
var _rod_feedback: Node
var _fish_entries := {}
var _record_nodes := {}
var _selected_catch_uid := -1


func bind_session(source: Node) -> Dictionary:
	if not _valid_source(source):
		return {"ok": false, "error": &"invalid_session_source"}
	var resolved := _resolve()
	if not resolved.ok:
		return resolved
	if _source != source:
		_disconnect_source()
		_source = source
	var callback := Callable(self, "_on_session_changed")
	if not _source.is_connected(&"session_changed", callback):
		_source.connect(&"session_changed", callback)
	_connect_inputs()
	return refresh()


func refresh() -> Dictionary:
	if _source == null:
		return {"ok": false, "error": &"session_not_bound"}
	var fish_result: Variant = _source.call(&"shop_fish_entries")
	var rod_result: Variant = _source.call(&"rod_entries")
	var snapshot: Variant = _source.call(&"session_snapshot")
	if not fish_result is Dictionary or not fish_result.get("ok", false) \
			or not fish_result.get("entries", null) is Array:
		return {"ok": false, "error": &"invalid_shop_fish_entries"}
	if not rod_result is Dictionary or not rod_result.get("ok", false) \
			or not rod_result.get("entries", null) is Array:
		return {"ok": false, "error": &"invalid_shop_rod_entries"}
	if not snapshot is Dictionary or not snapshot.get("coins", null) is int:
		return {"ok": false, "error": &"invalid_session_snapshot"}
	var planned_fish := _plan_fish(fish_result.entries)
	if not planned_fish.ok:
		return planned_fish
	var planned_rods := _plan_rods(rod_result.entries)
	if not planned_rods.ok:
		return planned_rods
	_fish_entries = planned_fish.entries
	if not _fish_entries.has(_selected_catch_uid):
		_selected_catch_uid = -1
	_rebuild_fish_records()
	_coins_label.text = "%d coin" % int(snapshot.coins)
	for rod_id in rod_ids:
		_rod_labels[rod_id].text = _rod_text(planned_rods.entries[rod_id])
	return {"ok": true}


func select_fish(catch_uid: int) -> Dictionary:
	if not _fish_entries.has(catch_uid):
		return {"ok": false, "error": &"unknown_catch"}
	_selected_catch_uid = catch_uid
	_refresh_record_selection()
	return {"ok": true, "catch_uid": catch_uid}


func confirm_sale() -> Dictionary:
	if _selected_catch_uid <= 0:
		_play_feedback(_till_feedback, false)
		return {"ok": false, "error": &"no_selected_fish"}
	var result: Dictionary = _source.call(&"sell_fish", _selected_catch_uid)
	_play_feedback(_till_feedback, result.get("ok", false))
	if result.get("ok", false):
		_selected_catch_uid = -1
		refresh()
	return result


func request_rod_purchase(rod_id: StringName) -> Dictionary:
	if rod_id not in rod_ids:
		return {"ok": false, "error": &"unknown_rod"}
	var result: Dictionary = _source.call(&"buy_rod", rod_id)
	_play_feedback(_rod_feedback, result.get("ok", false))
	if result.get("ok", false):
		refresh()
	return result


func record_count() -> int:
	return _fish_entries.size()


func selected_catch_uid() -> int:
	return _selected_catch_uid


func _exit_tree() -> void:
	_disconnect_source()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if fish_records_root_path.is_empty() \
			or get_node_or_null(fish_records_root_path) is not Node3D:
		warnings.append("Assign fish_records_root_path to a Node3D.")
	if till_area_path.is_empty() \
			or get_node_or_null(till_area_path) is not Area3D:
		warnings.append("Assign till_area_path to an Area3D.")
	if coins_label_path.is_empty() \
			or get_node_or_null(coins_label_path) is not Label3D:
		warnings.append("Assign coins_label_path to a Label3D.")
	if rod_ids.is_empty() or rod_area_paths.size() != rod_ids.size() \
			or rod_label_paths.size() != rod_ids.size():
		warnings.append(
			"rod_ids, rod_area_paths, and rod_label_paths must have equal nonzero size.")
	else:
		for index in rod_ids.size():
			if rod_ids[index].is_empty() \
					or get_node_or_null(rod_area_paths[index]) is not Area3D \
					or get_node_or_null(rod_label_paths[index]) is not Label3D:
				warnings.append("Every rod entry requires an ID, Area3D, and Label3D.")
				break
	for entry in [
		[till_feedback_path, "till_feedback_path"],
		[rod_feedback_path, "rod_feedback_path"],
	]:
		var target := get_node_or_null(entry[0]) \
			if not (entry[0] as NodePath).is_empty() else null
		if target == null or not target.has_method(&"play_success") \
				or not target.has_method(&"play_failure"):
			warnings.append(
				"Assign %s to a success/failure feedback node." % entry[1])
	return warnings


func _resolve() -> Dictionary:
	if not _get_configuration_warnings().is_empty():
		return {"ok": false, "error": &"invalid_shop_wiring"}
	_records_root = get_node(fish_records_root_path)
	_till_area = get_node(till_area_path)
	_coins_label = get_node(coins_label_path)
	_till_feedback = get_node(till_feedback_path)
	_rod_feedback = get_node(rod_feedback_path)
	_rod_areas.clear()
	_rod_labels.clear()
	for index in rod_ids.size():
		_rod_areas[rod_ids[index]] = get_node(rod_area_paths[index])
		_rod_labels[rod_ids[index]] = get_node(rod_label_paths[index])
	return {"ok": true}


func _connect_inputs() -> void:
	var till_callback := Callable(self, "_on_till_input_event")
	if not _till_area.is_connected(&"input_event", till_callback):
		_till_area.connect(&"input_event", till_callback)
	for rod_id in rod_ids:
		var callback := Callable(self, "_on_rod_input_event").bind(rod_id)
		var area: Area3D = _rod_areas[rod_id]
		if not area.is_connected(&"input_event", callback):
			area.connect(&"input_event", callback)


func _plan_fish(entries: Array) -> Dictionary:
	var planned := {}
	for value in entries:
		if not value is Dictionary:
			return {"ok": false, "error": &"invalid_shop_fish_entry"}
		var formatted: Dictionary = Formatter.format_shop_fish_entry(value)
		var catch_uid := int(value.get("catch_uid", -1))
		if not formatted.ok or catch_uid <= 0 or planned.has(catch_uid):
			return {"ok": false, "error": &"invalid_shop_fish_entry"}
		planned[catch_uid] = formatted.value
	return {"ok": true, "entries": planned}


func _plan_rods(entries: Array) -> Dictionary:
	var planned := {}
	for value in entries:
		if not value is Dictionary:
			return {"ok": false, "error": &"invalid_shop_rod_entry"}
		var formatted: Dictionary = Formatter.format_rod_entry(value)
		var rod_id: StringName = value.get("rod_id", &"")
		if not formatted.ok or rod_id not in rod_ids or planned.has(rod_id):
			return {"ok": false, "error": &"invalid_shop_rod_entry"}
		planned[rod_id] = formatted.value
	if planned.size() != rod_ids.size():
		return {"ok": false, "error": &"missing_shop_rod_entry"}
	return {"ok": true, "entries": planned}


func _rebuild_fish_records() -> void:
	for child in _records_root.get_children():
		_records_root.remove_child(child)
		child.free()
	_record_nodes.clear()
	var ids: Array = _fish_entries.keys()
	ids.sort()
	var rows := maxi(1, ceili(float(ids.size()) / 2.0))
	var y_spacing := minf(0.78, 1.7 / float(maxi(rows - 1, 1)))
	for index in ids.size():
		var catch_uid: int = ids[index]
		var area := _build_record(catch_uid, _fish_entries[catch_uid])
		@warning_ignore("integer_division")
		var row: int = index / 2
		var column := index % 2
		area.position = Vector3(
			-0.82 if column == 0 else 0.82,
			1.95 - float(row) * y_spacing,
			0.05)
		_records_root.add_child(area)
		_record_nodes[catch_uid] = area
	_refresh_record_selection()


func _build_record(catch_uid: int, record: Dictionary) -> Area3D:
	var area := Area3D.new()
	area.name = "Catch%d" % catch_uid
	area.set_meta("catch_uid", catch_uid)
	var panel := MeshInstance3D.new()
	panel.name = "Panel"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(record_width, record_height, 0.08)
	panel.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("6f5540")
	material.roughness = 0.8
	panel.material_override = material
	area.add_child(panel)
	area.set_meta("panel", panel)
	var label := Label3D.new()
	label.name = "Label"
	label.position.z = 0.06
	label.pixel_size = 0.003
	label.outline_size = 6
	label.font_size = 25
	label.text = "%s\n%s · %s" % [
		record.title, record.primary, record.secondary]
	area.add_child(label)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(record_width, record_height, 0.12)
	collision.shape = shape
	area.add_child(collision)
	area.input_event.connect(
		Callable(self, "_on_record_input_event").bind(catch_uid))
	return area


func _refresh_record_selection() -> void:
	for catch_uid in _record_nodes:
		var area: Area3D = _record_nodes[catch_uid]
		var selected := int(catch_uid) == _selected_catch_uid
		area.scale = Vector3.ONE * (1.08 if selected else 1.0)
		var panel: MeshInstance3D = area.get_meta("panel")
		var material := panel.material_override as StandardMaterial3D
		material.albedo_color = Color("f1ce74") \
			if selected else Color("6f5540")


func _rod_text(record: Dictionary) -> String:
	var symbols: Array[String] = []
	for card in record.cards:
		symbols.append(CARD_SYMBOLS.get(card, "?"))
	return "%s\n%s  %s\n%s" % [
		record.title,
		" ".join(symbols),
		record.primary,
		record.secondary,
	]


func _play_feedback(feedback: Node, success: bool) -> void:
	feedback.call(&"play_success" if success else &"play_failure")


func _on_record_input_event(_camera: Node, event: InputEvent,
		_position: Vector3, _normal: Vector3, _shape_index: int,
		catch_uid: int) -> void:
	if _is_left_press(event):
		select_fish(catch_uid)


func _on_till_input_event(_camera: Node, event: InputEvent,
		_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	if _is_left_press(event):
		confirm_sale()


func _on_rod_input_event(_camera: Node, event: InputEvent,
		_position: Vector3, _normal: Vector3, _shape_index: int,
		rod_id: StringName) -> void:
	if _is_left_press(event):
		request_rod_purchase(rod_id)


func _is_left_press(event: InputEvent) -> bool:
	return event is InputEventMouseButton \
		and event.button_index == MOUSE_BUTTON_LEFT and event.pressed


func _on_session_changed(_snapshot: Dictionary) -> void:
	refresh()


func _disconnect_source() -> void:
	if _source == null:
		return
	var callback := Callable(self, "_on_session_changed")
	if is_instance_valid(_source) and _source.is_connected(
			&"session_changed", callback):
		_source.disconnect(&"session_changed", callback)
	_source = null


func _valid_source(source: Node) -> bool:
	if source == null or not source.has_signal(&"session_changed"):
		return false
	for method_name in [
		&"shop_fish_entries", &"rod_entries", &"session_snapshot",
		&"sell_fish", &"buy_rod",
	]:
		if not source.has_method(method_name):
			return false
	return true
