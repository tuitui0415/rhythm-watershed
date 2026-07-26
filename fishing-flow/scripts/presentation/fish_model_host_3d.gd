@tool
class_name FishModelHost3D
extends Node3D

const Factory = preload("res://scripts/presentation/procedural_fish_model_factory.gd")

@export var catalog: Resource
@export_node_path("Node3D") var model_container_path: NodePath
@export var fish_id: StringName
@export var discovered := false
@export var auto_refresh_on_ready := true
@export_range(0.05, 2.0, 0.01) var reveal_seconds := 0.24

var _diagnostics := PackedStringArray()
var _reported := {}
var _model_container: Node3D
var _reveal_elapsed := 0.0
var _reveal_baseline := Vector3.ONE
var _reveal_active := false


func _ready() -> void:
	if auto_refresh_on_ready:
		refresh_model()


func _process(delta: float) -> void:
	advance_virtual(delta)


func present(value_fish_id: StringName,
		value_discovered: bool) -> Dictionary:
	fish_id = value_fish_id
	discovered = value_discovered
	return refresh_model()


func refresh_model() -> Dictionary:
	var resolved := _resolve_container()
	if not resolved.ok:
		_report_once(resolved.error)
		return resolved
	_model_container = resolved.value
	_clear_model()
	if not discovered:
		_model_container.add_child(_silhouette())
		return {"ok": true, "source": &"silhouette"}
	if catalog == null or not catalog.has_method("profile"):
		_report_once(&"invalid_catalog")
		_model_container.add_child(_silhouette())
		return {"ok": false, "error": &"invalid_catalog"}
	var found: Dictionary = catalog.profile(fish_id)
	if not found.ok:
		_report_once(found.error)
		_model_container.add_child(_silhouette())
		return found
	var profile: Dictionary = found.value
	var replacement: Variant = profile.get("replacement_scene", null)
	if replacement != null:
		var instance: Node = replacement.instantiate()
		if not instance is Node3D:
			instance.free()
			_report_once(&"replacement_root_not_node3d")
			_model_container.add_child(_silhouette(profile.silhouette_color))
			return {"ok": false, "error": &"replacement_root_not_node3d"}
		instance.set_meta("replacement_scene", true)
		instance.set_meta("fish_id", fish_id)
		_model_container.add_child(instance)
		return {"ok": true, "source": &"replacement"}
	var built: Dictionary = Factory.build(profile)
	if not built.ok:
		_report_once(built.error)
		_model_container.add_child(_silhouette(profile.silhouette_color))
		return built
	_model_container.add_child(built.value)
	return {"ok": true, "source": &"procedural"}


func play_reveal() -> void:
	if _model_container == null or _model_container.get_child_count() == 0:
		return
	var model: Node3D = _model_container.get_child(0)
	_reveal_baseline = model.scale
	_reveal_elapsed = 0.0
	_reveal_active = true
	model.scale = _reveal_baseline * 0.82


func advance_virtual(delta: float) -> void:
	if not _reveal_active or _model_container == null \
			or _model_container.get_child_count() == 0:
		return
	var model: Node3D = _model_container.get_child(0)
	_reveal_elapsed = minf(_reveal_elapsed + maxf(delta, 0.0), reveal_seconds)
	var ratio := 1.0 if reveal_seconds <= 0.0 else _reveal_elapsed / reveal_seconds
	var emphasis := 1.0 + sin(ratio * PI) * 0.12
	model.scale = _reveal_baseline * lerpf(0.82, emphasis, ratio)
	if ratio >= 1.0:
		model.scale = _reveal_baseline
		_reveal_active = false


func diagnostics() -> PackedStringArray:
	return _diagnostics.duplicate()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if catalog == null or not catalog.has_method("profile"):
		warnings.append("Assign a FishPresentationCatalog resource.")
	if model_container_path.is_empty() \
			or get_node_or_null(model_container_path) is not Node3D:
		warnings.append("Assign model_container_path to a Node3D.")
	return warnings


func _resolve_container() -> Dictionary:
	if model_container_path.is_empty():
		return {"ok": false, "error": &"missing_model_container"}
	var candidate := get_node_or_null(model_container_path)
	if not candidate is Node3D:
		return {"ok": false, "error": &"invalid_model_container"}
	return {"ok": true, "value": candidate}


func _clear_model() -> void:
	_reveal_active = false
	for child in _model_container.get_children():
		_model_container.remove_child(child)
		child.free()


func _silhouette(color: Color = Color("26313a")) -> Node3D:
	return Factory.build_silhouette(color)


func _report_once(code: StringName) -> void:
	if _reported.has(code):
		return
	_reported[code] = true
	_diagnostics.append(String(code))
	push_warning("FishModelHost3D: %s" % code)
