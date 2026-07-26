@tool
class_name WorldSpaceInfoDisplay3D
extends Node3D

const CARD_SYMBOLS := {
	&"rest": "○",
	&"tap": "●",
	&"double": "●●",
	&"triple": "●●●",
	&"hold": "▬",
}

@export_node_path("Label3D") var title_path: NodePath
@export_node_path("Label3D") var primary_path: NodePath
@export_node_path("Label3D") var secondary_path: NodePath
@export var card_slot_paths: Array[NodePath] = []

var _diagnostics := PackedStringArray()
var _reported := {}


func apply_record(record: Dictionary) -> Dictionary:
	var resolved := _resolve()
	if not resolved.ok:
		_report_once(resolved.error)
		return resolved
	for key in ["title", "primary", "secondary"]:
		if not record.get(key, null) is String:
			return {"ok": false, "error": &"invalid_display_record"}
	var cards: Variant = record.get("cards", null)
	if not cards is Array:
		return {"ok": false, "error": &"invalid_display_record"}
	if cards.size() > resolved.card_slots.size():
		return {"ok": false, "error": &"insufficient_card_slots"}
	var symbols: Array[String] = []
	for card in cards:
		if card not in CARD_SYMBOLS:
			return {"ok": false, "error": &"unknown_card"}
		symbols.append(CARD_SYMBOLS[card])
	resolved.title.text = record.title
	resolved.primary.text = record.primary
	resolved.secondary.text = record.secondary
	for index in resolved.card_slots.size():
		resolved.card_slots[index].text = symbols[index] if index < symbols.size() else ""
	return {"ok": true}


func clear_display() -> Dictionary:
	return apply_record({"title": "", "primary": "", "secondary": "", "cards": []})


func diagnostics() -> PackedStringArray:
	return _diagnostics.duplicate()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if title_path.is_empty() or get_node_or_null(title_path) is not Label3D:
		warnings.append("Assign title_path to a Label3D.")
	if primary_path.is_empty() or get_node_or_null(primary_path) is not Label3D:
		warnings.append("Assign primary_path to a Label3D.")
	if secondary_path.is_empty() or get_node_or_null(secondary_path) is not Label3D:
		warnings.append("Assign secondary_path to a Label3D.")
	if card_slot_paths.is_empty():
		warnings.append("Assign at least one card_slot_paths Label3D.")
	else:
		for index in card_slot_paths.size():
			if get_node_or_null(card_slot_paths[index]) is not Label3D:
				warnings.append("card_slot_paths[%d] must reference a Label3D." % index)
	return warnings


func _resolve() -> Dictionary:
	var warnings := _get_configuration_warnings()
	if not warnings.is_empty():
		return {"ok": false, "error": &"invalid_display_wiring"}
	var slots: Array[Label3D] = []
	for path in card_slot_paths:
		slots.append(get_node(path))
	return {"ok": true, "title": get_node(title_path),
		"primary": get_node(primary_path), "secondary": get_node(secondary_path),
		"card_slots": slots}


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	_diagnostics.append(String(code))
	push_warning("WorldSpaceInfoDisplay3D: %s" % code)
