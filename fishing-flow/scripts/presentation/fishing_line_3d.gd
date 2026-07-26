class_name FishingLine3D
extends MeshInstance3D

@export_node_path("Node3D") var rod_tip_path: NodePath
@export_node_path("Node3D") var float_path: NodePath
@export var line_color := Color(0.93, 0.95, 0.88, 0.9)
@export_range(0.1, 8.0, 0.1) var line_width := 1.0

var _rod_tip: Node3D
var _float: Node3D
var _last_tip := Vector3.INF
var _last_float := Vector3.INF
var _reported_wiring := false


func _ready() -> void:
	if not _resolve_references(true):
		return
	visible = _float.visible
	if not visible:
		return
	redraw()


func _process(_delta: float) -> void:
	if not _resolve_references(true):
		return
	visible = _float.visible
	if not visible:
		return
	if not _rod_tip.global_position.is_equal_approx(_last_tip) \
			or not _float.global_position.is_equal_approx(_last_float):
		redraw()


func redraw() -> void:
	if not _resolve_references(true):
		return
	var immediate := mesh as ImmediateMesh
	if immediate == null:
		immediate = ImmediateMesh.new()
		mesh = immediate
	immediate.clear_surfaces()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var from := to_local(_rod_tip.global_position)
	var to := to_local(_float.global_position)
	var direction := (to - from).normalized()
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.000001:
		side = direction.cross(Vector3.RIGHT)
	side = side.normalized() * line_width * 0.006
	immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for vertex in [from - side, from + side, to - side, to + side]:
		immediate.surface_set_color(line_color)
		immediate.surface_add_vertex(vertex)
	immediate.surface_end()
	_last_tip = _rod_tip.global_position
	_last_float = _float.global_position


func _resolve_references(report_runtime: bool) -> bool:
	_rod_tip = get_node_or_null(rod_tip_path) as Node3D
	_float = get_node_or_null(float_path) as Node3D
	var valid := _rod_tip != null and _float != null
	if valid:
		_reported_wiring = false
	elif report_runtime and not _reported_wiring:
		_reported_wiring = true
		push_error("FishingLine3D: rod_tip_path and float_path must point to Node3D endpoints.")
	return valid


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if rod_tip_path.is_empty() or not get_node_or_null(rod_tip_path) is Node3D:
		warnings.append("Assign rod_tip_path to a Node3D endpoint.")
	if float_path.is_empty() or not get_node_or_null(float_path) is Node3D:
		warnings.append("Assign float_path to a Node3D endpoint.")
	if line_width <= 0.0:
		warnings.append("line_width must be positive.")
	return warnings
