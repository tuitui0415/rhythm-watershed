extends GutTest

const FACTORY_PATH := "res://scripts/presentation/procedural_fish_model_factory.gd"
const CONTACT_TOLERANCE := 0.001


func _factory() -> Script:
	if not ResourceLoader.exists(FACTORY_PATH):
		assert_true(false, "ProceduralFishModelFactory script must exist")
		return null
	return load(FACTORY_PATH)


func _profile(shape: StringName) -> Dictionary:
	return {
		"fish_id": StringName("test_%s" % shape),
		"shape": shape,
		"primary_color": Color("8fa88b"),
		"secondary_color": Color("d3c990"),
		"accent_color": Color("d87961"),
		"eye_color": Color("161616"),
		"silhouette_color": Color("26313a"),
		"model_scale": 1.0,
		"display_scale": 1.0,
		"icon_offset": Vector3.ZERO,
		"replacement_scene": null,
	}


func test_every_species_has_the_stable_semantic_tree_and_distinct_identity() -> void:
	var factory := _factory()
	if factory == null:
		return
	var signatures: Array[String] = []
	for shape in [&"carp", &"catfish", &"trout", &"snakehead"]:
		var result: Dictionary = factory.build(_profile(shape))
		assert_true(result.ok)
		var fish: Node3D = result.value
		for group_name in ["Body", "Head", "TailPivot", "Fins", "Eyes"]:
			assert_not_null(fish.get_node_or_null(group_name))
			assert_eq(fish.get_node(group_name).get_class(), "Node3D")
		signatures.append("%s:%s" % [shape, fish.get_meta("shape")])
		fish.free()
	assert_eq(signatures,
		["carp:carp", "catfish:catfish", "trout:trout", "snakehead:snakehead"])


func test_species_details_make_each_silhouette_readable() -> void:
	var factory := _factory()
	if factory == null:
		return
	var carp: Node3D = factory.build(_profile(&"carp")).value
	var carp_core: Node3D = carp.get_node("Body/Core")
	assert_gt(carp_core.scale.y, carp_core.scale.z)
	carp.free()

	var catfish: Node3D = factory.build(_profile(&"catfish")).value
	assert_not_null(catfish.get_node_or_null("SpeciesDetails/BarbelLeft"))
	assert_not_null(catfish.get_node_or_null("SpeciesDetails/BarbelRight"))
	catfish.free()

	var trout: Node3D = factory.build(_profile(&"trout")).value
	assert_not_null(trout.get_node_or_null("SpeciesDetails/Spots/Spot0"))
	assert_not_null(trout.get_node_or_null("TailPivot/TailUpper"))
	assert_not_null(trout.get_node_or_null("TailPivot/TailLower"))
	trout.free()

	var snakehead: Node3D = factory.build(_profile(&"snakehead")).value
	assert_not_null(snakehead.get_node_or_null("SpeciesDetails/Bands/Band0"))
	assert_not_null(snakehead.get_node_or_null("SpeciesDetails/Mouth"))
	snakehead.free()


func test_neutral_silhouette_has_no_species_identity() -> void:
	var factory := _factory()
	if factory == null:
		return
	var silhouette: Node3D = factory.build_silhouette(Color("26313a"))
	assert_true(silhouette.get_meta("silhouette"))
	assert_false(silhouette.has_meta("fish_id"))
	assert_not_null(silhouette.get_node_or_null("Body"))
	assert_null(silhouette.get_node_or_null("SpeciesDetails"))
	silhouette.free()


func _bounds_in_model(model: Node3D, mesh_node: MeshInstance3D) -> AABB:
	var local_transform := mesh_node.transform
	var ancestor := mesh_node.get_parent() as Node3D
	while ancestor != null and ancestor != model:
		local_transform = ancestor.transform * local_transform
		ancestor = ancestor.get_parent() as Node3D
	return local_transform * mesh_node.get_aabb()


func _assert_intersects(model: Node3D, first_path: NodePath,
		second_path: NodePath, message: String) -> void:
	var first := model.get_node(first_path) as MeshInstance3D
	var second := model.get_node(second_path) as MeshInstance3D
	assert_true(
		_bounds_in_model(model, first).grow(CONTACT_TOLERANCE).intersects(
			_bounds_in_model(model, second)),
		message)


func test_every_species_body_connects_to_its_head_and_tail() -> void:
	var factory := _factory()
	if factory == null:
		return
	for shape in [&"carp", &"catfish", &"trout", &"snakehead"]:
		var fish: Node3D = factory.build(_profile(shape)).value
		_assert_intersects(
			fish, ^"Body/Core", ^"Head/Core",
			"%s head must connect to its body" % shape)
		var tail_connected := false
		for child in fish.get_node(^"TailPivot").get_children():
			if child is MeshInstance3D and _bounds_in_model(
					fish, fish.get_node(^"Body/Core")).grow(
						CONTACT_TOLERANCE).intersects(
							_bounds_in_model(fish, child)):
				tail_connected = true
		assert_true(tail_connected, "%s tail must connect to its body" % shape)
		fish.free()


func test_species_surface_details_do_not_float_clear_of_the_fish() -> void:
	var factory := _factory()
	if factory == null:
		return
	var catfish: Node3D = factory.build(_profile(&"catfish")).value
	_assert_intersects(
		catfish, ^"Head/Core", ^"Eyes/EyeLeft",
		"catfish eye must intersect the head surface")
	catfish.free()

	var trout: Node3D = factory.build(_profile(&"trout")).value
	_assert_intersects(
		trout, ^"Body/Core", ^"SpeciesDetails/Spots/Spot0",
		"trout spots must intersect the body surface")
	trout.free()

	var snakehead: Node3D = factory.build(_profile(&"snakehead")).value
	_assert_intersects(
		snakehead, ^"Body/Core", ^"SpeciesDetails/Bands/Band0",
		"snakehead bands must intersect the body surface")
	snakehead.free()
