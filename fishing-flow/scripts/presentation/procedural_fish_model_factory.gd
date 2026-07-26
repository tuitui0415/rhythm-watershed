class_name ProceduralFishModelFactory
extends RefCounted


static func build(profile: Dictionary) -> Dictionary:
	var shape: StringName = profile.get("shape", &"")
	if shape not in [&"carp", &"catfish", &"trout", &"snakehead"]:
		return {"ok": false, "error": &"unsupported_shape"}
	for color_key in [
		"primary_color", "secondary_color", "accent_color", "eye_color",
	]:
		if not profile.get(color_key, null) is Color:
			return {"ok": false, "error": &"invalid_color"}
	var root := Node3D.new()
	root.name = "FishModel"
	root.set_meta("fish_id", profile.get("fish_id", &""))
	root.set_meta("shape", shape)
	var groups := _add_groups(root, true)
	match shape:
		&"carp":
			_build_carp(groups, profile)
		&"catfish":
			_build_catfish(groups, profile)
		&"trout":
			_build_trout(groups, profile)
		&"snakehead":
			_build_snakehead(groups, profile)
	root.scale = Vector3.ONE * float(profile.get("model_scale", 1.0))
	return {"ok": true, "value": root}


static func build_silhouette(color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "FishSilhouette"
	root.set_meta("silhouette", true)
	var groups := _add_groups(root, false)
	_add_ellipsoid(groups.body, "Core", Vector3.ZERO,
		Vector3(1.25, 0.56, 0.42), color)
	_add_ellipsoid(groups.head, "Core", Vector3(1.05, 0.02, 0),
		Vector3(0.5, 0.47, 0.4), color)
	_add_box(groups.tail, "Tail", Vector3(-1.38, 0, 0),
		Vector3(0.55, 0.68, 0.08), color, Vector3(0, 0, 0.15))
	_add_box(groups.fins, "FinTop", Vector3(-0.2, 0.57, 0),
		Vector3(0.55, 0.22, 0.05), color)
	_add_eye_pair(groups.eyes, color, Vector3(1.24, 0.18, 0.31))
	return root


static func _add_groups(root: Node3D, include_details: bool) -> Dictionary:
	var result := {}
	for entry in [
		["body", "Body"], ["head", "Head"], ["tail", "TailPivot"],
		["fins", "Fins"], ["eyes", "Eyes"],
	]:
		var group := Node3D.new()
		group.name = entry[1]
		root.add_child(group)
		result[entry[0]] = group
	if include_details:
		var details := Node3D.new()
		details.name = "SpeciesDetails"
		root.add_child(details)
		result.details = details
	return result


static func _build_carp(groups: Dictionary, profile: Dictionary) -> void:
	_add_ellipsoid(groups.body, "Core", Vector3.ZERO,
		Vector3(1.25, 0.76, 0.4), profile.primary_color)
	_add_ellipsoid(groups.head, "Core", Vector3(1.0, 0.02, 0),
		Vector3(0.52, 0.55, 0.38), profile.secondary_color)
	_add_box(groups.tail, "Tail", Vector3(-1.38, 0, 0),
		Vector3(0.5, 0.78, 0.08), profile.accent_color,
		Vector3(0, 0, 0.12))
	_add_box(groups.fins, "FinTop", Vector3(-0.1, 0.74, 0),
		Vector3(0.75, 0.22, 0.05), profile.accent_color)
	_add_box(groups.fins, "FinSide", Vector3(0.25, -0.1, 0.38),
		Vector3(0.42, 0.08, 0.35), profile.accent_color)
	_add_eye_pair(groups.eyes, profile.eye_color, Vector3(1.25, 0.2, 0.3))


static func _build_catfish(groups: Dictionary, profile: Dictionary) -> void:
	_add_ellipsoid(groups.body, "Core", Vector3(-0.25, 0, 0),
		Vector3(1.55, 0.48, 0.42), profile.primary_color)
	_add_ellipsoid(groups.head, "Core", Vector3(1.02, -0.04, 0),
		Vector3(0.72, 0.38, 0.57), profile.secondary_color)
	_add_box(groups.tail, "Tail", Vector3(-1.72, 0, 0),
		Vector3(0.56, 0.62, 0.08), profile.accent_color)
	_add_box(groups.fins, "FinTop", Vector3(-0.45, 0.48, 0),
		Vector3(0.58, 0.18, 0.05), profile.accent_color)
	_add_eye_pair(groups.eyes, profile.eye_color, Vector3(1.3, 0.13, 0.42))
	_add_barbel(groups.details, "BarbelLeft", Vector3(1.55, -0.08, 0.34),
		Vector3(0, 0, -0.55), profile.accent_color)
	_add_barbel(groups.details, "BarbelRight", Vector3(1.55, -0.08, -0.34),
		Vector3(0, 0, 0.55), profile.accent_color)


static func _build_trout(groups: Dictionary, profile: Dictionary) -> void:
	_add_ellipsoid(groups.body, "Core", Vector3(-0.1, 0, 0),
		Vector3(1.48, 0.52, 0.39), profile.primary_color)
	_add_ellipsoid(groups.head, "Core", Vector3(1.12, 0.01, 0),
		Vector3(0.58, 0.43, 0.35), profile.secondary_color)
	_add_box(groups.tail, "TailUpper", Vector3(-1.62, 0.24, 0),
		Vector3(0.58, 0.38, 0.07), profile.accent_color,
		Vector3(0, 0, -0.35))
	_add_box(groups.tail, "TailLower", Vector3(-1.62, -0.24, 0),
		Vector3(0.58, 0.38, 0.07), profile.accent_color,
		Vector3(0, 0, 0.35))
	_add_box(groups.fins, "FinTop", Vector3(-0.25, 0.52, 0),
		Vector3(0.55, 0.18, 0.05), profile.accent_color)
	_add_eye_pair(groups.eyes, profile.eye_color, Vector3(1.35, 0.16, 0.27))
	var spots := Node3D.new()
	spots.name = "Spots"
	groups.details.add_child(spots)
	for index in 6:
		var x := -0.75 + float(index % 3) * 0.55
		var y := 0.16 + float(index) / 3.0 * 0.18
		_add_sphere(spots, "Spot%d" % index, Vector3(x, y, 0.38),
			0.075, profile.accent_color)


static func _build_snakehead(groups: Dictionary, profile: Dictionary) -> void:
	_add_ellipsoid(groups.body, "Core", Vector3(-0.25, 0, 0),
		Vector3(1.72, 0.48, 0.5), profile.primary_color)
	_add_ellipsoid(groups.head, "Core", Vector3(1.18, 0, 0),
		Vector3(0.72, 0.48, 0.5), profile.secondary_color)
	_add_box(groups.tail, "Tail", Vector3(-1.88, 0, 0),
		Vector3(0.58, 0.58, 0.08), profile.accent_color)
	_add_box(groups.fins, "FinTop", Vector3(-0.2, 0.48, 0),
		Vector3(1.2, 0.16, 0.05), profile.accent_color)
	_add_eye_pair(groups.eyes, profile.eye_color, Vector3(1.48, 0.17, 0.36))
	var bands := Node3D.new()
	bands.name = "Bands"
	groups.details.add_child(bands)
	for index in 3:
		_add_box(bands, "Band%d" % index,
			Vector3(-0.85 + index * 0.65, 0.02, 0.5),
			Vector3(0.16, 0.58, 0.025), profile.accent_color,
			Vector3(0, 0, -0.22))
	_add_box(groups.details, "Mouth", Vector3(1.72, -0.12, 0),
		Vector3(0.08, 0.08, 0.55), profile.eye_color)


static func _add_ellipsoid(parent: Node3D, node_name: String,
		position: Vector3, half_extents: Vector3,
		color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var node := _mesh_instance(parent, node_name, mesh, position, color)
	node.scale = half_extents * 2.0
	return node


static func _add_sphere(parent: Node3D, node_name: String,
		position: Vector3, radius: float, color: Color) -> MeshInstance3D:
	return _add_ellipsoid(
		parent, node_name, position, Vector3.ONE * radius, color)


static func _add_box(parent: Node3D, node_name: String, position: Vector3,
		size: Vector3, color: Color,
		rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := _mesh_instance(parent, node_name, mesh, position, color)
	node.rotation = rotation
	return node


static func _add_barbel(parent: Node3D, node_name: String,
		position: Vector3, rotation: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.018
	mesh.bottom_radius = 0.025
	mesh.height = 0.8
	mesh.radial_segments = 6
	var node := _mesh_instance(parent, node_name, mesh, position, color)
	node.rotation = rotation
	return node


static func _add_eye_pair(parent: Node3D, color: Color,
		anchor: Vector3) -> void:
	_add_sphere(parent, "EyeLeft", anchor, 0.105, color)
	var other := anchor
	other.z *= -1.0
	_add_sphere(parent, "EyeRight", other, 0.105, color)


static func _mesh_instance(parent: Node3D, node_name: String,
		mesh: PrimitiveMesh, position: Vector3, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.72
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.position = position
	parent.add_child(node)
	return node
