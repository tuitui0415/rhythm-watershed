@tool
class_name DockShopDisplayAdapter
extends Node

@export var record_source: FishingDemoStrategyCatalog
@export_node_path("Label3D") var steady_label_path: NodePath
@export_node_path("Label3D") var responsive_label_path: NodePath

var _display_records: Array[Dictionary] = []
var _diagnostics := PackedStringArray()
var _reported := {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	refresh()


func refresh() -> Dictionary:
	var resolved := _resolve()
	if not resolved.ok:
		_report_once(resolved.error)
		return resolved
	var records: Array = record_source.rod_records.duplicate(true)
	var by_id := {}
	for candidate in records:
		if not candidate is Dictionary:
			return {"ok": false, "error": &"invalid_shop_record"}
		var rod_id: StringName = candidate.get("id", &"")
		var price := int(candidate.get("price", -1))
		if rod_id.is_empty() or price < 0 or by_id.has(rod_id):
			return {"ok": false, "error": &"invalid_shop_record"}
		by_id[rod_id] = {"rod_id": rod_id, "price": price}
	if not by_id.has(&"steady") or not by_id.has(&"responsive"):
		return {"ok": false, "error": &"missing_demo_rod_record"}
	_display_records = [
		by_id[&"responsive"].duplicate(true),
		by_id[&"steady"].duplicate(true),
	]
	resolved.steady_label.text = _label_text(by_id[&"steady"])
	resolved.responsive_label.text = _label_text(by_id[&"responsive"])
	return {"ok": true}


func display_records() -> Array[Dictionary]:
	var copied: Array[Dictionary] = []
	for record in _display_records:
		copied.append(record.duplicate(true))
	return copied


func diagnostics() -> PackedStringArray:
	return _diagnostics.duplicate()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if record_source == null:
		warnings.append("Assign record_source to a FishingDemoStrategyCatalog.")
	if steady_label_path.is_empty() \
			or get_node_or_null(steady_label_path) is not Label3D:
		warnings.append("Assign steady_label_path to a Label3D.")
	if responsive_label_path.is_empty() \
			or get_node_or_null(responsive_label_path) is not Label3D:
		warnings.append("Assign responsive_label_path to a Label3D.")
	return warnings


func _resolve() -> Dictionary:
	if not _get_configuration_warnings().is_empty():
		return {"ok": false, "error": &"invalid_shop_display_wiring"}
	return {
		"ok": true,
		"steady_label": get_node(steady_label_path),
		"responsive_label": get_node(responsive_label_path),
	}


func _label_text(record: Dictionary) -> String:
	return "%s\n%d coin" % [
		String(record.rod_id).capitalize(),
		int(record.price),
	]


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	_diagnostics.append(String(code))
	push_warning("DockShopDisplayAdapter: %s" % code)
