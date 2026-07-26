@tool
class_name CaughtFishResultPresenter3D
extends Node

@export_node_path("Node") var model_host_path: NodePath
@export_node_path("Label3D") var weight_label_path: NodePath
@export_node_path("Label3D") var price_label_path: NodePath


func present(catch_result: Dictionary) -> Dictionary:
	if not _valid_catch(catch_result):
		return {"ok": false, "error": &"invalid_catch_result"}
	var resolved := _resolve()
	if not resolved.ok:
		return resolved
	var model_result: Dictionary = resolved.model_host.call(
		&"present", catch_result.fish_id, true)
	if not model_result.get("ok", false):
		return model_result
	resolved.weight_label.text = "%.2f kg" % float(catch_result.weight)
	resolved.price_label.text = "%d coin" % int(catch_result.sale_price)
	resolved.model_host.call(&"play_reveal")
	return {"ok": true}


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var host := get_node_or_null(model_host_path) \
		if not model_host_path.is_empty() else null
	if host == null or not host.has_method(&"present") \
			or not host.has_method(&"play_reveal"):
		warnings.append(
			"Assign model_host_path to a node exposing present() and play_reveal().")
	if weight_label_path.is_empty() \
			or get_node_or_null(weight_label_path) is not Label3D:
		warnings.append("Assign weight_label_path to a Label3D.")
	if price_label_path.is_empty() \
			or get_node_or_null(price_label_path) is not Label3D:
		warnings.append("Assign price_label_path to a Label3D.")
	return warnings


func _resolve() -> Dictionary:
	if not _get_configuration_warnings().is_empty():
		return {"ok": false, "error": &"invalid_caught_result_wiring"}
	return {
		"ok": true,
		"model_host": get_node(model_host_path),
		"weight_label": get_node(weight_label_path),
		"price_label": get_node(price_label_path),
	}


func _valid_catch(value: Dictionary) -> bool:
	var fish_id: Variant = value.get("fish_id", null)
	var weight: Variant = value.get("weight", null)
	var sale_price: Variant = value.get("sale_price", null)
	return fish_id is StringName and not fish_id.is_empty() \
		and (weight is int or weight is float) \
		and is_finite(float(weight)) and float(weight) > 0.0 \
		and sale_price is int and int(sale_price) >= 1
