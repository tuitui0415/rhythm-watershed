class_name FishPresentationPreviewTreeFactory
extends RefCounted

const Host = preload("res://scripts/presentation/fish_model_host_3d.gd")
const InfoDisplay = preload(
	"res://scripts/presentation/world_space_info_display_3d.gd")
const HoverFeedback = preload(
	"res://scripts/presentation/world_hover_feedback_3d.gd")
const ConfirmationFeedback = preload(
	"res://scripts/presentation/world_confirmation_feedback_3d.gd")
const CameraController = preload(
	"res://scripts/presentation/camera_transition_controller.gd")
const PreviewController = preload(
	"res://scripts/editor/fish_presentation_preview_controller.gd")

const CATALOG_PATH := "res://data/demo_fish_presentation_catalog.tres"
const FISH := [
	{"id": &"catfish", "node": "Catfish", "count": 2,
		"cards": [&"hold", &"double"]},
	{"id": &"crucian_carp", "node": "CrucianCarp", "count": 3,
		"cards": [&"rest", &"tap"]},
	{"id": &"snakehead", "node": "Snakehead", "count": 1,
		"cards": [&"double", &"triple"]},
	{"id": &"stream_trout", "node": "StreamTrout", "count": 4,
		"cards": [&"tap", &"rest"]},
]


static func build() -> Dictionary:
	var catalog: Resource = load(CATALOG_PATH)
	if catalog == null or not catalog.validate().ok:
		return {"ok": false, "error": &"invalid_presentation_catalog"}
	var root := Node3D.new()
	root.name = "FishPresentationPreview"
	var critical_nodes: Array[Node] = []

	var camera := Camera3D.new()
	camera.name = "PreviewCamera"
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 2.8, 13.0))
	camera.current = true
	camera.fov = 58.0
	root.add_child(camera)

	var light := DirectionalLight3D.new()
	light.name = "KeyLight"
	light.rotation = Vector3(-0.75, -0.5, 0)
	light.light_energy = 1.3
	light.shadow_enabled = true
	root.add_child(light)

	var camera_controller: Node = CameraController.new()
	camera_controller.name = "CameraTransition"
	camera_controller.camera_path = NodePath("../PreviewCamera")
	camera_controller.process_automatically = true
	root.add_child(camera_controller)
	critical_nodes.append(camera_controller)

	var preview_controller: Node = PreviewController.new()
	preview_controller.name = "PreviewController"
	preview_controller.camera_controller_path = NodePath("../CameraTransition")
	preview_controller.overview_transform = camera.transform
	root.add_child(preview_controller)

	var displays := Node3D.new()
	displays.name = "Displays"
	root.add_child(displays)
	var host_paths: Array[NodePath] = []
	var display_paths: Array[NodePath] = []
	var confirmation_paths: Array[NodePath] = []
	var focus_transforms: Array[Transform3D] = []
	var sample_records: Array[Dictionary] = []

	for index in FISH.size():
		var record: Dictionary = FISH[index]
		var entry := _build_fish_entry(record, catalog)
		entry.name = record.node
		entry.position.x = -4.5 + index * 3.0
		displays.add_child(entry)
		host_paths.append(NodePath(
			"../Displays/%s/VisualRoot/FishHost" % record.node))
		display_paths.append(NodePath(
			"../Displays/%s/InfoDisplay" % record.node))
		confirmation_paths.append(NodePath(
			"../Displays/%s/Confirmation" % record.node))
		focus_transforms.append(Transform3D(
			Basis.IDENTITY, Vector3(entry.position.x, 1.25, 5.2)))
		sample_records.append({
			"fish_id": record.id,
			"count": record.count,
			"preferred_cards": record.cards.duplicate(),
		})
		var hover: Node = entry.get_node("Hover")
		var area: Area3D = entry.get_node("InteractionArea")
		area.mouse_entered.connect(hover.set_hovered.bind(true))
		area.mouse_exited.connect(hover.set_hovered.bind(false))
		area.input_event.connect(
			preview_controller._on_fish_input_event.bind(index))
		for node in [
			entry.get_node("VisualRoot/FishHost"),
			entry.get_node("InfoDisplay"),
			hover,
			entry.get_node("Confirmation"),
		]:
			critical_nodes.append(node)

	preview_controller.fish_host_paths.assign(host_paths)
	preview_controller.info_display_paths.assign(display_paths)
	preview_controller.confirmation_paths.assign(confirmation_paths)
	preview_controller.focus_transforms.assign(focus_transforms)
	preview_controller.configure_sample_records(sample_records)

	var return_built := _build_return_object()
	var return_object: Node3D = return_built.root
	root.add_child(return_object)
	preview_controller.return_confirmation_path = NodePath(
		"../ReturnObject/Confirmation")
	return_built.area.mouse_entered.connect(
		return_built.hover.set_hovered.bind(true))
	return_built.area.mouse_exited.connect(
		return_built.hover.set_hovered.bind(false))
	return_built.area.input_event.connect(
		preview_controller._on_return_input_event)
	critical_nodes.append(return_built.hover)
	critical_nodes.append(return_built.confirmation)
	critical_nodes.append(preview_controller)

	_set_owner_recursive(root, root)
	return {"ok": true, "root": root, "critical_nodes": critical_nodes}


static func _build_fish_entry(record: Dictionary,
		catalog: Resource) -> Node3D:
	var entry := Node3D.new()
	var visual := Node3D.new()
	visual.name = "VisualRoot"
	entry.add_child(visual)

	var plinth := _mesh_instance("Plinth", _box_mesh(Vector3(2.45, 0.26, 1.45)),
		Color("34424a"))
	plinth.position.y = -0.88
	visual.add_child(plinth)

	var host: Node3D = Host.new()
	host.name = "FishHost"
	host.position.y = -0.05
	host.catalog = catalog
	host.fish_id = record.id
	host.discovered = true
	host.auto_refresh_on_ready = false
	var model_root := Node3D.new()
	model_root.name = "ModelRoot"
	host.add_child(model_root)
	host.model_container_path = NodePath("ModelRoot")
	visual.add_child(host)
	host.refresh_model()

	var display: Node3D = InfoDisplay.new()
	display.name = "InfoDisplay"
	display.position = Vector3(0, 1.25, 0)
	entry.add_child(display)
	_add_info_labels(display)
	display.apply_record({
		"title": _display_name(record.id),
		"primary": "×%d" % record.count,
		"secondary": "",
		"cards": record.cards,
	})

	var hover: Node3D = HoverFeedback.new()
	hover.name = "Hover"
	hover.target_path = NodePath("../VisualRoot")
	entry.add_child(hover)
	hover.configure()

	var confirmation: Node3D = ConfirmationFeedback.new()
	confirmation.name = "Confirmation"
	confirmation.target_path = NodePath("../VisualRoot")
	entry.add_child(confirmation)
	confirmation.configure()

	var area := Area3D.new()
	area.name = "InteractionArea"
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 2.5, 1.7)
	collision.shape = box
	area.add_child(collision)
	entry.add_child(area)
	return entry


static func _add_info_labels(display: Node3D) -> void:
	var title := _label("Title", "", Vector3(0, 0.28, 0), 48)
	var primary := _label("Primary", "", Vector3(0, -0.12, 0), 34)
	var secondary := _label("Secondary", "", Vector3(0, -0.4, 0), 28)
	display.add_child(title)
	display.add_child(primary)
	display.add_child(secondary)
	var card_paths: Array[NodePath] = []
	for index in 2:
		var card := _label("Card%d" % index, "",
			Vector3(-0.28 + index * 0.56, -0.72, 0), 42)
		display.add_child(card)
		card_paths.append(NodePath(card.name))
	display.title_path = NodePath("Title")
	display.primary_path = NodePath("Primary")
	display.secondary_path = NodePath("Secondary")
	display.card_slot_paths.assign(card_paths)


static func _build_return_object() -> Dictionary:
	var root := Node3D.new()
	root.name = "ReturnObject"
	root.position = Vector3(-6.3, 2.4, 0)
	var visual := Node3D.new()
	visual.name = "VisualRoot"
	root.add_child(visual)
	var disc := _mesh_instance("ReturnDisc", _sphere_mesh(0.42),
		Color("e0aa48"))
	visual.add_child(disc)
	var label := _label("ReturnSymbol", "↩", Vector3(0, 0, 0.44), 54)
	visual.add_child(label)
	var hover: Node3D = HoverFeedback.new()
	hover.name = "Hover"
	hover.target_path = NodePath("../VisualRoot")
	root.add_child(hover)
	hover.configure()
	var confirmation: Node3D = ConfirmationFeedback.new()
	confirmation.name = "Confirmation"
	confirmation.target_path = NodePath("../VisualRoot")
	root.add_child(confirmation)
	confirmation.configure()
	var area := Area3D.new()
	area.name = "InteractionArea"
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := SphereShape3D.new()
	shape.radius = 0.6
	collision.shape = shape
	area.add_child(collision)
	root.add_child(area)
	return {"root": root, "area": area, "hover": hover,
		"confirmation": confirmation}


static func _label(node_name: String, text: String, position: Vector3,
		font_size: int) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.text = text
	label.position = position
	label.font_size = font_size
	label.outline_size = 10
	label.modulate = Color("f5f0dc")
	label.outline_modulate = Color("172027")
	label.double_sided = true
	return label


static func _mesh_instance(node_name: String, mesh: Mesh,
		color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	return node


static func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _sphere_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


static func _display_name(fish_id: StringName) -> String:
	return String(fish_id).replace("_", " ").capitalize()


static func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for child in node.get_children():
		child.owner = owner_root
		_set_owner_recursive(child, owner_root)
