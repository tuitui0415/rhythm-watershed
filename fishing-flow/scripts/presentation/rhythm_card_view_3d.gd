class_name RhythmCardView3D
extends Node3D

const RhythmSegment = preload("res://scripts/rhythm/rhythm_segment.gd")

@export_node_path("Node3D") var animated_root_path: NodePath
@export_node_path("Node3D") var rest_visual_path: NodePath
@export_node_path("Node3D") var tap_visual_path: NodePath
@export_node_path("Node3D") var double_visual_path: NodePath
@export_node_path("Node3D") var triple_visual_path: NodePath
@export_node_path("Node3D") var hold_visual_path: NodePath
@export_node_path("Node3D") var hold_fill_path: NodePath
@export var color_target_paths: Array[NodePath] = []
@export var anticipation_scale := 1.12
@export var beat_scale := 1.18
@export var anticipation_lift := 0.12
@export var motion_seconds := 0.10
@export var change_preview_offset := 0.12
@export var change_preview_rotation_degrees := 4.0
@export_range(1, 8, 1) var change_preview_cycles := 3
@export var change_preview_fallback_seconds := 0.4
@export var perfect_color := Color("5fe3c0")
@export var good_color := Color("f4c95d")
@export var miss_color := Color("ef6f6c")

var card_index := -1
var card_type: StringName = &""
var hold_progress := 0.0
var last_animation: StringName = &""

var _animated_root: Node3D
var _hold_fill: Node3D
var _color_materials: Array[StandardMaterial3D] = []
var _base_position := Vector3.ZERO
var _base_rotation := Vector3.ZERO
var _base_scale := Vector3.ONE
var _base_hold_fill_scale := Vector3.ONE
var _motion_tween: Tween
var _change_preview_tween: Tween
var _card_base_position := Vector3.ZERO
var _card_base_rotation := Vector3.ZERO


func configure(value_card_type: StringName, value_card_index: int) -> bool:
	if value_card_type not in RhythmSegment.VALID_CARDS:
		push_warning("RhythmCardView3D: unknown card type '%s'" % value_card_type)
		return false
	var resolved := _resolve_configuration()
	if not resolved.ok:
		push_warning("RhythmCardView3D: %s" % "; ".join(resolved.errors))
		return false
	var color_materials := _duplicate_color_materials(resolved.color_targets)
	var visuals: Dictionary = resolved.visuals
	for visual_value in visuals.values():
		var visual: Node3D = visual_value
		visual.visible = false
	var selected: Node3D = visuals[value_card_type]
	selected.visible = true
	_animated_root = resolved.animated_root
	_hold_fill = resolved.hold_fill
	_color_materials.assign(color_materials)
	_base_position = _animated_root.position
	_base_rotation = _animated_root.rotation
	_base_scale = _animated_root.scale
	_base_hold_fill_scale = _hold_fill.scale
	_card_base_position = position
	_card_base_rotation = rotation
	card_type = value_card_type
	card_index = value_card_index
	hold_progress = 0.0
	last_animation = &""
	_restore_base_transform()
	set_hold_progress(0.0)
	_set_glow(false)
	return true


func set_hold_progress(ratio: float) -> void:
	hold_progress = clampf(ratio, 0.0, 1.0)
	if _hold_fill == null:
		return
	_hold_fill.scale = Vector3(
		_base_hold_fill_scale.x * hold_progress,
		_base_hold_fill_scale.y,
		_base_hold_fill_scale.z
	)


func play_anticipation() -> void:
	if not _is_configured():
		return
	last_animation = &"anticipate"
	_set_glow(true)
	_play_motion(
		_base_position + Vector3.UP * anticipation_lift,
		_base_scale * anticipation_scale,
		motion_seconds
	)


func play_anticipate() -> void:
	play_anticipation()


func play_beat() -> void:
	if not _is_configured():
		return
	last_animation = &"beat"
	_play_motion(_base_position, _base_scale * beat_scale, motion_seconds * 0.5)


func play_change_preview(duration_seconds: float = -1.0) -> Tween:
	if not _is_configured():
		return null
	_stop_change_preview()
	last_animation = &"change_preview"
	if not is_inside_tree():
		return null
	var total := (
		duration_seconds if duration_seconds > 0.0 else change_preview_fallback_seconds
	)
	var half_steps := maxi(change_preview_cycles, 1) * 2
	var step_seconds := total / float(half_steps + 1)
	_change_preview_tween = create_tween()
	_change_preview_tween.set_trans(Tween.TRANS_SINE)
	_change_preview_tween.set_ease(Tween.EASE_IN_OUT)
	for step in half_steps:
		var direction := 1.0 if step % 2 == 0 else -1.0
		var target_position := (
			_card_base_position + Vector3.RIGHT * change_preview_offset * direction
		)
		var target_rotation := _card_base_rotation
		target_rotation.z += deg_to_rad(change_preview_rotation_degrees) * direction
		_change_preview_tween.tween_property(self, "position", target_position, step_seconds)
		_change_preview_tween.parallel().tween_property(
			self, "rotation", target_rotation, step_seconds)
	_change_preview_tween.tween_property(
		self, "position", _card_base_position, step_seconds)
	_change_preview_tween.parallel().tween_property(
		self, "rotation", _card_base_rotation, step_seconds)
	_change_preview_tween.finished.connect(_finish_change_preview, CONNECT_ONE_SHOT)
	return _change_preview_tween


func play_subdivision(subdivision_index: int, subdivision_count: int) -> void:
	if not _is_configured() or subdivision_index <= 0:
		return
	if (card_type == RhythmSegment.CARD_DOUBLE and subdivision_count != 2) \
			or (card_type == RhythmSegment.CARD_TRIPLE and subdivision_count != 3):
		return
	last_animation = &"subdivision"
	_play_motion(_base_position, _base_scale * 1.06, motion_seconds * 0.35)


func play_hit(is_valid: bool) -> void:
	if not _is_configured():
		return
	last_animation = &"hit" if is_valid else &"hit_invalid"
	var press := Vector3(1.0, 0.88 if is_valid else 0.94, 1.0)
	_play_motion(_base_position - Vector3.UP * (0.03 if is_valid else 0.06), _base_scale * press, motion_seconds)


func play_confirm(grade: StringName) -> void:
	if not _is_configured():
		return
	_set_glow(false)
	match grade:
		RhythmSegment.GRADE_PERFECT:
			last_animation = &"confirm_perfect"
			_set_color(perfect_color)
			_play_motion(_base_position + Vector3.UP * 0.08, _base_scale * 1.22, motion_seconds)
		RhythmSegment.GRADE_GOOD:
			last_animation = &"confirm_good"
			_set_color(good_color)
			_play_motion(_base_position + Vector3.UP * 0.04, _base_scale * 1.10, motion_seconds)
		RhythmSegment.GRADE_MISS:
			last_animation = &"confirm_miss"
			_set_color(miss_color)
			_play_motion(_base_position - Vector3.UP * 0.12, _base_scale * Vector3(0.96, 0.84, 0.96), motion_seconds)


func play_entrance() -> Tween:
	if not _is_configured():
		return null
	last_animation = &"entrance"
	var start_scale := _base_scale * 0.82
	_animated_root.scale = start_scale
	return _play_motion(_base_position, _base_scale, motion_seconds)


func play_exit() -> Tween:
	if not _is_configured():
		return null
	_stop_change_preview()
	last_animation = &"exit"
	return _play_motion(_base_position - Vector3.UP * 0.08, _base_scale * 0.80, motion_seconds)


func _get_configuration_warnings() -> PackedStringArray:
	return _configuration_errors()


func _resolve_configuration() -> Dictionary:
	var errors := _configuration_errors()
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var visuals := {
		RhythmSegment.CARD_REST: get_node(rest_visual_path) as Node3D,
		RhythmSegment.CARD_TAP: get_node(tap_visual_path) as Node3D,
		RhythmSegment.CARD_DOUBLE: get_node(double_visual_path) as Node3D,
		RhythmSegment.CARD_TRIPLE: get_node(triple_visual_path) as Node3D,
		RhythmSegment.CARD_HOLD: get_node(hold_visual_path) as Node3D,
	}
	var targets: Array[GeometryInstance3D] = []
	for path in color_target_paths:
		targets.append(get_node(path) as GeometryInstance3D)
	return {
		"ok": true,
		"animated_root": get_node(animated_root_path) as Node3D,
		"hold_fill": get_node(hold_fill_path) as Node3D,
		"visuals": visuals,
		"color_targets": targets,
	}


func _configuration_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	_append_missing_node_error(errors, animated_root_path, &"animated_root_path", Node3D)
	_append_missing_node_error(errors, rest_visual_path, &"rest_visual_path", Node3D)
	_append_missing_node_error(errors, tap_visual_path, &"tap_visual_path", Node3D)
	_append_missing_node_error(errors, double_visual_path, &"double_visual_path", Node3D)
	_append_missing_node_error(errors, triple_visual_path, &"triple_visual_path", Node3D)
	_append_missing_node_error(errors, hold_visual_path, &"hold_visual_path", Node3D)
	_append_missing_node_error(errors, hold_fill_path, &"hold_fill_path", Node3D)
	if color_target_paths.is_empty():
		errors.append("Assign at least one color_target_paths entry.")
	else:
		for index in color_target_paths.size():
			var target := get_node_or_null(color_target_paths[index]) as GeometryInstance3D
			if target == null:
				errors.append("Assign a valid color_target_paths[%d]." % index)
			elif not _has_usable_color_material(target):
				errors.append("color_target_paths[%d] needs a StandardMaterial3D material override or surface material." % index)
	if (
		change_preview_offset <= 0.0 or change_preview_rotation_degrees <= 0.0
		or change_preview_cycles <= 0 or change_preview_fallback_seconds <= 0.0
	):
		errors.append("Use positive change-preview offset, rotation, cycles, and fallback duration.")
	return errors


func _append_missing_node_error(errors: PackedStringArray, path: NodePath,
		property_name: StringName, expected_type: Variant) -> void:
	if path.is_empty() or not is_instance_of(get_node_or_null(path), expected_type):
		errors.append("Assign a valid %s." % property_name)


func _is_configured() -> bool:
	return _animated_root != null and _hold_fill != null


func _has_usable_color_material(target: GeometryInstance3D) -> bool:
	if target.material_override is StandardMaterial3D:
		return true
	var mesh_target := target as MeshInstance3D
	if mesh_target == null or mesh_target.mesh == null:
		return false
	for surface_index in mesh_target.mesh.get_surface_count():
		if mesh_target.get_active_material(surface_index) is StandardMaterial3D:
			return true
	return false


func _duplicate_color_materials(targets: Array[GeometryInstance3D]) -> Array[StandardMaterial3D]:
	var materials: Array[StandardMaterial3D] = []
	for target in targets:
		if target.material_override is StandardMaterial3D:
			target.material_override = target.material_override.duplicate()
			materials.append(target.material_override as StandardMaterial3D)
			continue
		var mesh_target := target as MeshInstance3D
		for surface_index in mesh_target.mesh.get_surface_count():
			var source := mesh_target.get_active_material(surface_index) as StandardMaterial3D
			if source == null:
				continue
			var copied := source.duplicate() as StandardMaterial3D
			mesh_target.set_surface_override_material(surface_index, copied)
			materials.append(copied)
	return materials


func _restore_base_transform() -> void:
	if _animated_root == null:
		return
	_animated_root.position = _base_position
	_animated_root.rotation = _base_rotation
	_animated_root.scale = _base_scale


func _stop_change_preview() -> void:
	if _change_preview_tween != null:
		_change_preview_tween.kill()
		_change_preview_tween = null
	position = _card_base_position
	rotation = _card_base_rotation


func _finish_change_preview() -> void:
	position = _card_base_position
	rotation = _card_base_rotation
	_change_preview_tween = null


func _play_motion(target_position: Vector3, target_scale: Vector3, duration: float) -> Tween:
	if _motion_tween != null:
		_motion_tween.kill()
		_motion_tween = null
	if not is_inside_tree():
		_animated_root.position = target_position
		_animated_root.scale = target_scale
		return null
	_motion_tween = create_tween()
	_motion_tween.set_trans(Tween.TRANS_QUAD)
	_motion_tween.set_ease(Tween.EASE_OUT)
	_motion_tween.set_parallel(true)
	_motion_tween.tween_property(_animated_root, "position", target_position, duration * 0.5)
	_motion_tween.tween_property(_animated_root, "scale", target_scale, duration * 0.5)
	_motion_tween.chain().set_parallel(true)
	_motion_tween.tween_property(_animated_root, "position", _base_position, duration * 0.5)
	_motion_tween.tween_property(_animated_root, "scale", _base_scale, duration * 0.5)
	return _motion_tween


func _set_color(color: Color) -> void:
	for material in _color_materials:
		material.albedo_color = color


func _set_glow(enabled: bool) -> void:
	for material in _color_materials:
		material.emission_enabled = enabled
		if enabled:
			material.emission = Color.WHITE
