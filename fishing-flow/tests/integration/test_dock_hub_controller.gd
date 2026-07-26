extends GutTest

const HUB_SCRIPT := preload("res://scripts/dock/dock_hub_controller.gd")


func _has_property(object: Object, property_name: StringName) -> bool:
	for property in object.get_property_list():
		if property.name == property_name:
			return true
	return false


func _rig() -> Dictionary:
	var root := Node3D.new()
	var camera_parent := Node3D.new()
	camera_parent.name = "CameraParent"
	root.add_child(camera_parent)
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera_parent.add_child(camera)

	var camera_controller := CameraTransitionController.new()
	camera_controller.name = "CameraTransition"
	camera_controller.camera_path = NodePath("../CameraParent/Camera")
	camera_controller.transition_seconds = 0.6
	root.add_child(camera_controller)

	var anchor_parent := Node3D.new()
	anchor_parent.name = "CameraAnchors"
	root.add_child(anchor_parent)
	for view_id in [&"overview", &"map", &"warehouse", &"shop", &"canoe"]:
		var anchor := Marker3D.new()
		anchor.name = String(view_id).capitalize()
		anchor.transform = Transform3D(Basis.IDENTITY,
			Vector3(float(anchor_parent.get_child_count()), 0.0, 0.0))
		anchor_parent.add_child(anchor)

	var returns := {}
	for view_id in [&"map", &"warehouse", &"shop", &"canoe"]:
		var return_target := Area3D.new()
		return_target.name = "%sReturn" % String(view_id).capitalize()
		root.add_child(return_target)
		returns[view_id] = return_target
	var boarding_target := Area3D.new()
	boarding_target.name = "BoardingTarget"
	root.add_child(boarding_target)
	var primaries: Array[Area3D] = []
	for view_id in [&"map", &"warehouse", &"shop", &"canoe"]:
		var primary := Area3D.new()
		primary.name = "%sPrimary" % String(view_id).capitalize()
		primary.collision_layer = 1 << primaries.size()
		root.add_child(primary)
		primaries.append(primary)

	var hub := HUB_SCRIPT.new()
	hub.name = "DockHub"
	hub.camera_controller_path = NodePath("../CameraTransition")
	hub.overview_anchor_path = NodePath("../CameraAnchors/Overview")
	hub.map_anchor_path = NodePath("../CameraAnchors/Map")
	hub.warehouse_anchor_path = NodePath("../CameraAnchors/Warehouse")
	hub.shop_anchor_path = NodePath("../CameraAnchors/Shop")
	hub.canoe_anchor_path = NodePath("../CameraAnchors/Canoe")
	if _has_property(hub, &"controlled_camera_path"):
		hub.set(&"controlled_camera_path", NodePath("../CameraParent/Camera"))
	for view_id in returns:
		var property_name := StringName("%s_return_path" % view_id)
		if _has_property(hub, property_name):
			hub.set(property_name,
				NodePath("../%sReturn" % String(view_id).capitalize()))
	if _has_property(hub, &"boarding_target_path"):
		hub.set(&"boarding_target_path", NodePath("../BoardingTarget"))
	hub.primary_target_paths = [
		^"../MapPrimary",
		^"../WarehousePrimary",
		^"../ShopPrimary",
		^"../CanoePrimary",
	]
	root.add_child(hub)
	add_child(root)
	assert_true(hub.resolve_references())
	return {
		"root": root,
		"hub": hub,
		"camera_controller": camera_controller,
		"camera": camera,
		"camera_parent": camera_parent,
		"anchor_parent": anchor_parent,
		"returns": returns,
		"primaries": primaries,
		"boarding_target": boarding_target,
		"canoe_return": returns[&"canoe"],
	}


func test_view_commits_only_after_transition_endpoint() -> void:
	var rig := _rig()
	assert_eq(rig.hub.current_view(), &"overview")
	assert_true(rig.hub.request_view(&"warehouse").ok)
	assert_eq(rig.hub.current_view(), &"overview")
	assert_eq(rig.hub.request_view(&"shop").error, &"transition_locked")
	assert_true(rig.camera_controller.advance_virtual(0.6).ok)
	assert_eq(rig.hub.current_view(), &"warehouse")
	rig.root.free()


func test_every_focus_can_return_to_overview() -> void:
	for view_id in [&"map", &"warehouse", &"shop", &"canoe"]:
		var rig := _rig()
		assert_true(rig.hub.request_view(view_id).ok)
		rig.camera_controller.advance_virtual(0.6)
		assert_eq(rig.hub.current_view(), view_id)
		assert_true(rig.hub.return_to_overview().ok)
		rig.camera_controller.advance_virtual(0.6)
		assert_eq(rig.hub.current_view(), &"overview")
		rig.root.free()


func test_invalid_view_and_incomplete_wiring_are_stable() -> void:
	var hub := HUB_SCRIPT.new()
	assert_eq(hub.request_view(&"unknown").error, &"unknown_view")
	assert_eq(hub.request_view(&"map").error, &"invalid_wiring")
	assert_false(hub._get_configuration_warnings().is_empty())
	assert_eq(hub.diagnostics(), PackedStringArray(["invalid_wiring"]))
	assert_eq(hub.request_view(&"map").error, &"invalid_wiring")
	assert_eq(hub.diagnostics(), PackedStringArray(["invalid_wiring"]))
	hub.free()


func test_failed_request_keeps_stable_and_pending_views_unchanged() -> void:
	var rig := _rig()
	rig.hub.map_anchor_path = NodePath()
	assert_eq(rig.hub.request_view(&"map").error, &"invalid_wiring")
	assert_eq(rig.hub.current_view(), &"overview")
	assert_true(rig.hub.request_view(&"warehouse").ok)
	rig.camera_controller.advance_virtual(0.6)
	assert_eq(rig.hub.current_view(), &"warehouse")
	rig.root.free()


func test_only_committed_focus_return_is_visible_and_pickable() -> void:
	var rig := _rig()
	for property_name in [
		&"map_return_path",
		&"warehouse_return_path",
		&"shop_return_path",
		&"canoe_return_path",
	]:
		assert_true(_has_property(rig.hub, property_name), property_name)
	if not _has_property(rig.hub, &"map_return_path"):
		rig.root.free()
		return
	for return_target in rig.returns.values():
		assert_false(return_target.visible)
		assert_false(return_target.input_ray_pickable)
	for view_id in [&"map", &"warehouse", &"shop", &"canoe"]:
		assert_true(rig.hub.request_view(view_id).ok)
		for return_target in rig.returns.values():
			assert_false(return_target.input_ray_pickable)
		assert_true(rig.camera_controller.advance_virtual(0.6).ok)
		for return_view_id in rig.returns:
			var return_target: Area3D = rig.returns[return_view_id]
			assert_eq(return_target.visible, return_view_id == view_id)
			assert_eq(return_target.input_ray_pickable,
				return_view_id == view_id)
		assert_true(rig.hub.return_to_overview().ok)
		for return_target in rig.returns.values():
			assert_false(return_target.input_ray_pickable)
		assert_true(rig.camera_controller.advance_virtual(0.6).ok)
		for return_target in rig.returns.values():
			assert_false(return_target.visible)
			assert_false(return_target.input_ray_pickable)
	rig.root.free()


func test_primary_targets_are_pickable_only_in_stable_overview() -> void:
	var rig := _rig()
	for primary in rig.primaries:
		assert_true(primary.input_ray_pickable)
		assert_ne(primary.collision_layer, 0)
	assert_true(rig.hub.request_view(&"canoe").ok)
	for primary in rig.primaries:
		assert_false(primary.input_ray_pickable)
		assert_eq(primary.collision_layer, 0)
	assert_true(rig.camera_controller.advance_virtual(0.6).completed)
	for primary in rig.primaries:
		assert_false(primary.input_ray_pickable)
		assert_eq(primary.collision_layer, 0)
	assert_true(rig.hub.return_to_overview().ok)
	assert_true(rig.camera_controller.advance_virtual(0.6).completed)
	for index in rig.primaries.size():
		assert_true(rig.primaries[index].input_ray_pickable)
		assert_eq(rig.primaries[index].collision_layer, 1 << index)
	rig.root.free()


func test_cancelled_view_transition_restores_stable_overview_primary_ownership() \
		-> void:
	var rig := _rig()
	assert_true(rig.hub.request_view(&"canoe").ok)
	for primary in rig.primaries:
		assert_false(primary.input_ray_pickable)
		assert_eq(primary.collision_layer, 0)
	assert_true(rig.camera_controller.cancel_transition().ok)
	await get_tree().process_frame
	assert_eq(rig.hub.current_view(), &"overview")
	for index in rig.primaries.size():
		assert_true(rig.primaries[index].input_ray_pickable)
		assert_eq(rig.primaries[index].collision_layer, 1 << index)
	for return_target in rig.returns.values():
		assert_false(return_target.visible)
		assert_false(return_target.input_ray_pickable)
	assert_false(rig.boarding_target.visible)
	assert_false(rig.boarding_target.input_ray_pickable)
	rig.root.free()


func test_anchor_global_transform_is_converted_to_camera_parent_space() -> void:
	var unwired := HUB_SCRIPT.new()
	assert_has(unwired._get_configuration_warnings(),
		"Assign controlled_camera_path to a Camera3D.")
	unwired.free()

	var rig := _rig()
	assert_true(_has_property(rig.hub, &"controlled_camera_path"))
	if not _has_property(rig.hub, &"controlled_camera_path"):
		rig.root.free()
		return
	rig.camera_parent.transform = Transform3D(
		Basis.from_euler(Vector3(0.0, 0.35, -0.1)),
		Vector3(4.0, 1.0, -2.0))
	rig.anchor_parent.transform = Transform3D(
		Basis.from_euler(Vector3(-0.2, -0.25, 0.05)),
		Vector3(-3.0, 2.0, 5.0))
	var anchor: Node3D = rig.anchor_parent.get_node(^"Warehouse")
	var expected: Transform3D = rig.camera_parent.global_transform.affine_inverse() \
		* anchor.global_transform
	assert_true(rig.hub.request_view(&"warehouse").ok)
	assert_true(rig.camera_controller.advance_virtual(0.6).ok)
	assert_eq(rig.camera.transform, expected)
	rig.root.free()


func test_boarding_requires_stable_canoe_focus() -> void:
	var rig := _rig()
	assert_true(_has_property(rig.hub, &"boarding_target_path"))
	if not _has_property(rig.hub, &"boarding_target_path"):
		rig.root.free()
		return
	var requests := []
	rig.hub.boarding_requested.connect(func() -> void: requests.append(true))
	assert_eq(rig.hub.request_boarding().error, &"canoe_not_focused")
	assert_true(rig.hub.request_view(&"canoe").ok)
	assert_false(rig.boarding_target.visible)
	assert_false(rig.boarding_target.input_ray_pickable)
	rig.camera_controller.advance_virtual(0.6)
	assert_true(rig.boarding_target.visible)
	assert_true(rig.boarding_target.input_ray_pickable)
	assert_true(rig.hub.request_boarding().ok)
	assert_eq(requests.size(), 1)
	rig.root.free()


func test_boarding_target_is_inactive_during_transitions_and_outside_canoe_focus() -> void:
	var rig := _rig()
	assert_true(_has_property(rig.hub, &"boarding_target_path"))
	if not _has_property(rig.hub, &"boarding_target_path"):
		rig.root.free()
		return
	assert_false(rig.boarding_target.visible)
	assert_false(rig.boarding_target.input_ray_pickable)
	assert_true(rig.hub.request_view(&"canoe").ok)
	assert_false(rig.boarding_target.visible)
	assert_false(rig.boarding_target.input_ray_pickable)
	assert_eq(rig.hub.request_boarding().error, &"canoe_not_focused")
	rig.camera_controller.advance_virtual(0.6)
	assert_true(rig.boarding_target.visible)
	assert_true(rig.boarding_target.input_ray_pickable)
	assert_true(rig.hub.return_to_overview().ok)
	assert_false(rig.boarding_target.input_ray_pickable)
	rig.camera_controller.advance_virtual(0.6)
	assert_false(rig.boarding_target.visible)
	assert_false(rig.boarding_target.input_ray_pickable)
	rig.root.free()


func test_disabled_interaction_blocks_views_returns_and_boarding() -> void:
	var rig := _rig()
	assert_true(_has_property(rig.hub, &"boarding_target_path"))
	if not _has_property(rig.hub, &"boarding_target_path"):
		rig.root.free()
		return
	assert_true(rig.hub.request_view(&"canoe").ok)
	rig.camera_controller.advance_virtual(0.6)
	rig.hub.set_interaction_enabled(false)
	assert_false(rig.hub.interaction_enabled())
	assert_eq(rig.hub.request_boarding().error, &"interaction_disabled")
	assert_eq(rig.hub.return_to_overview().error, &"interaction_disabled")
	assert_false(rig.boarding_target.input_ray_pickable)
	assert_false(rig.canoe_return.input_ray_pickable)
	for primary in rig.primaries:
		assert_false(primary.input_ray_pickable)
		assert_eq(primary.collision_layer, 0)
	assert_eq(rig.hub.current_view(), &"canoe")
	rig.root.free()


func test_reenabled_interaction_keeps_targets_inactive_during_transition() -> void:
	var rig := _rig()
	assert_true(rig.hub.request_view(&"canoe").ok)
	assert_true(rig.camera_controller.advance_virtual(0.6).ok)
	assert_true(rig.hub.return_to_overview().ok)
	rig.hub.set_interaction_enabled(false)
	rig.hub.set_interaction_enabled(true)
	for return_target in rig.returns.values():
		assert_false(return_target.visible)
		assert_false(return_target.input_ray_pickable)
	assert_false(rig.boarding_target.visible)
	assert_false(rig.boarding_target.input_ray_pickable)
	rig.root.free()


func test_primary_target_wiring_requires_four_area_paths() -> void:
	var rig := _rig()
	var hub: DockHubController = rig.hub
	hub.primary_target_paths = []
	assert_has(hub._get_configuration_warnings(),
		"Assign primary_target_paths to exactly four Area3D nodes.")
	hub.primary_target_paths = [
		^"../MapPrimary",
		^"../WarehousePrimary",
		^"../ShopPrimary",
	]
	assert_has(hub._get_configuration_warnings(),
		"Assign primary_target_paths to exactly four Area3D nodes.")
	hub.primary_target_paths = [
		^"../MapPrimary",
		^"../WarehousePrimary",
		^"../ShopPrimary",
		^"../CameraParent",
	]
	assert_has(hub._get_configuration_warnings(),
		"Every primary_target_paths entry must be an Area3D.")
	hub.primary_target_paths = [
		^"../MapPrimary",
		^"../MapPrimary",
		^"../ShopPrimary",
		^"../CanoePrimary",
	]
	assert_has(hub._get_configuration_warnings(),
		"primary_target_paths must reference four distinct Area3D nodes.")
	assert_eq(hub.request_view(&"canoe").error, &"invalid_wiring")
	rig.root.free()
