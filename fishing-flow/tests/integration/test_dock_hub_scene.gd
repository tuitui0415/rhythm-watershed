extends GutTest

const SCENE_PATH := "res://scenes/dock_hub.tscn"
const SAFE_VIEWPORT_MARGIN := 0.12
const FORBIDDEN_SCRIPTS := [
	preload("res://scripts/world/fishing_world_controller.gd"),
	preload("res://scripts/rhythm/world_beat_clock.gd"),
	preload("res://scripts/application/fishing_session_coordinator.gd"),
]


func _assert_target_center_in_safe_viewport(
		camera: Camera3D, target: Node3D, label: String) -> void:
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var safe_minimum := viewport_size * SAFE_VIEWPORT_MARGIN
	var safe_maximum := viewport_size * (1.0 - SAFE_VIEWPORT_MARGIN)
	assert_true(camera.is_position_in_frustum(target.global_position),
		"%s must be inside the active camera frustum" % label)
	var screen_position := camera.unproject_position(target.global_position)
	assert_true(screen_position.x >= safe_minimum.x,
		"%s must clear the viewport left margin" % label)
	assert_true(screen_position.x <= safe_maximum.x,
		"%s must clear the viewport right margin" % label)
	assert_true(screen_position.y >= safe_minimum.y,
		"%s must clear the viewport top margin" % label)
	assert_true(screen_position.y <= safe_maximum.y,
		"%s must clear the viewport bottom margin" % label)


func _projected_mesh_width(camera: Camera3D, root: Node3D) -> float:
	var minimum_x := INF
	var maximum_x := -INF
	for candidate in [root] + root.find_children(
			"*", "MeshInstance3D", true, false):
		if not candidate is MeshInstance3D:
			continue
		var mesh_node := candidate as MeshInstance3D
		var bounds := mesh_node.get_aabb()
		for x in [bounds.position.x, bounds.end.x]:
			for y in [bounds.position.y, bounds.end.y]:
				for z in [bounds.position.z, bounds.end.z]:
					var world_position := mesh_node.global_transform * Vector3(
						x, y, z)
					if camera.is_position_behind(world_position):
						continue
					var screen_position := camera.unproject_position(
						world_position)
					minimum_x = minf(minimum_x, screen_position.x)
					maximum_x = maxf(maximum_x, screen_position.x)
	if not is_finite(minimum_x) or not is_finite(maximum_x):
		return 0.0
	return maximum_x - minimum_x


func _scene() -> Node3D:
	var packed := load(SCENE_PATH) as PackedScene
	assert_not_null(packed)
	if packed == null:
		return null
	return packed.instantiate()


func test_scene_has_the_approved_spatial_targets() -> void:
	var packed := load(SCENE_PATH) as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var root := packed.instantiate()
	var warehouse: Node3D = root.get_node(^"World/Warehouse")
	var shop: Node3D = root.get_node(^"World/Shop")
	var map_sign: Node3D = root.get_node(^"World/MapSign")
	var canoe: Node3D = root.get_node(^"World/Canoe")
	assert_lt(warehouse.position.x, 0.0)
	assert_gt(shop.position.x, 0.0)
	assert_lt(map_sign.position.x, 0.0)
	assert_gt(map_sign.position.z, warehouse.position.z)
	assert_almost_eq(canoe.position.x, 0.0, 0.01)
	assert_lt(canoe.position.z, warehouse.position.z)
	root.free()


func test_scene_exposes_four_targets_five_anchors_and_local_returns() -> void:
	var root := _scene()
	if root == null:
		return
	for path in [
		^"World/Warehouse/InteractionArea",
		^"World/Shop/InteractionArea",
		^"World/MapSign/InteractionArea",
		^"World/Canoe/InteractionArea",
	]:
		assert_true(root.has_node(path))
	for view_name in ["Overview", "Map", "Warehouse", "Shop", "Canoe"]:
		assert_true(root.has_node(NodePath("CameraAnchors/%s" % view_name)))
	var return_count := 0
	for node in root.find_children("*", "", true, false):
		if node.is_in_group(&"dock_return_target"):
			return_count += 1
	assert_eq(return_count, 4)
	root.free()


func test_canoe_focus_has_distinct_return_and_boarding_targets() -> void:
	var dock := _scene()
	if dock == null:
		return
	var return_target := dock.get_node_or_null(^"World/Canoe/ReturnTarget")
	var boarding_target := dock.get_node_or_null(^"World/Canoe/BoardingTarget")
	assert_not_null(return_target)
	assert_not_null(boarding_target)
	assert_ne(return_target, boarding_target)
	dock.free()


func test_warehouse_has_four_fixed_strategy_slots() -> void:
	var dock := _scene()
	if dock == null:
		return
	for fish_id in ["Catfish", "CrucianCarp", "Snakehead", "StreamTrout"]:
		var slot := dock.get_node_or_null(NodePath(
			"World/Warehouse/Displays/%s" % fish_id))
		assert_not_null(slot, fish_id)
		if slot == null:
			continue
		assert_not_null(slot.get_node_or_null(^"ModelHost"), fish_id)
		assert_not_null(slot.get_node_or_null(^"ModelHost/ModelContainer"),
			fish_id)
		var display := slot.get_node_or_null(^"InfoDisplay")
		assert_not_null(display, fish_id)
		if display != null:
			assert_not_null(display.get_node_or_null(^"Title"), fish_id)
			assert_not_null(display.get_node_or_null(^"Count"), fish_id)
			assert_not_null(display.get_node_or_null(^"Secondary"), fish_id)
			assert_not_null(display.get_node_or_null(^"Card1"), fish_id)
			assert_not_null(display.get_node_or_null(^"Card2"), fish_id)
	dock.free()


func test_discovered_warehouse_fish_are_readable_in_the_focused_view() -> void:
	var dock := _scene()
	if dock == null:
		return
	add_child_autofree(dock)
	await get_tree().process_frame
	for entry in [
		["Catfish", &"catfish"],
		["CrucianCarp", &"crucian_carp"],
		["Snakehead", &"snakehead"],
		["StreamTrout", &"stream_trout"],
	]:
		var slot: Node3D = dock.get_node(NodePath(
			"World/Warehouse/Displays/%s" % entry[0]))
		assert_true(slot.get_node(^"ModelHost").present(entry[1], true).ok)
		slot.visible = true
	assert_true(dock.request_view(&"warehouse").ok)
	assert_true(dock.get_node(^"CameraTransition").advance_virtual(
		0.6).completed)
	await get_tree().process_frame
	var camera: Camera3D = dock.get_node(^"HubCamera")
	for slot_name in [
		"Catfish", "CrucianCarp", "Snakehead", "StreamTrout",
	]:
		var model_container: Node3D = dock.get_node(NodePath(
			"World/Warehouse/Displays/%s/ModelHost/ModelContainer"
			% slot_name))
		assert_gte(model_container.scale.x, 1.35,
			"%s fish model needs a readable warehouse display scale"
			% slot_name)
		assert_gte(_projected_mesh_width(camera, model_container), 140.0,
			"%s fish model must remain readable after returning to dock"
			% slot_name)


func test_scene_preserves_the_approved_strategy_boundaries() -> void:
	var root := _scene()
	if root == null:
		return
	var empty_display: Node3D = root.get_node(^"World/Warehouse/EmptyDisplay")
	assert_true(empty_display.visible)
	assert_true(root.has_node(^"World/MapSign/UnknownLake"))
	assert_true(root.has_node(^"World/MapSign/UnknownRiver"))
	assert_eq(root.get_node(^"World/Shop/RodDisplays").get_child_count(), 2)
	assert_true(root.has_node(^"World/Shop/RodDisplays/SteadyRod"))
	assert_true(root.has_node(^"World/Shop/RodDisplays/ResponsiveRod"))
	for node in [root] + root.find_children("*", "", true, false):
		assert_false(node.get_script() in FORBIDDEN_SCRIPTS, node.name)
	root.free()


func test_shop_scene_wires_interactive_fish_till_and_rods() -> void:
	var root := _scene()
	if root == null:
		return
	for path in [
		^"World/Shop/FishRecords",
		^"World/Shop/Till",
		^"World/Shop/Coins",
		^"World/Shop/RodDisplays/SteadyRod/PurchaseArea",
		^"World/Shop/RodDisplays/ResponsiveRod/PurchaseArea",
		^"World/Shop/Presenter",
	]:
		assert_not_null(root.get_node_or_null(path), String(path))
	var presenter: Node = root.get_node(^"World/Shop/Presenter")
	assert_eq(presenter._get_configuration_warnings(), PackedStringArray())
	assert_false(root.has_node(^"World/Shop/DisplayAdapter"))
	root.free()


func test_scene_wiring_has_no_configuration_warnings() -> void:
	var root := _scene()
	if root == null:
		return
	var scripted_nodes: Array[Node] = [
		root,
		root.get_node(^"CameraTransition"),
	]
	scripted_nodes.append(
		root.get_node(^"World/Warehouse/WarehousePresenter"))
	scripted_nodes.append(root.get_node(^"World/Shop/Presenter"))
	scripted_nodes.append(root.get_node(^"World/Shop/TillFeedback"))
	scripted_nodes.append(root.get_node(^"World/Shop/RodFeedback"))
	for fish_id in ["Catfish", "CrucianCarp", "Snakehead", "StreamTrout"]:
		var slot := root.get_node(NodePath(
			"World/Warehouse/Displays/%s" % fish_id))
		scripted_nodes.append(slot.get_node(^"ModelHost"))
		scripted_nodes.append(slot.get_node(^"InfoDisplay"))
	for target_name in ["Warehouse", "Shop", "MapSign", "Canoe"]:
		var target := root.get_node(NodePath("World/%s" % target_name))
		scripted_nodes.append(target.get_node(^"HoverFeedback"))
		scripted_nodes.append(target.get_node(^"AmbientMotion"))
	var boarding_target := root.get_node(^"World/Canoe/BoardingTarget")
	scripted_nodes.append(boarding_target.get_node(^"HoverFeedback"))
	for node in scripted_nodes:
		assert_eq(node._get_configuration_warnings(), PackedStringArray(),
			node.name)
	for view_name in ["Overview", "Map", "Warehouse", "Shop", "Canoe"]:
		assert_true(root.get_node(
			NodePath("CameraAnchors/%s" % view_name)) is Node3D)
	for target_name in ["Warehouse", "Shop", "MapSign", "Canoe"]:
		var target := root.get_node(NodePath("World/%s" % target_name))
		for area_name in ["InteractionArea", "ReturnTarget"]:
			var area := target.get_node(NodePath(area_name)) as Area3D
			assert_not_null(area)
			var collision := area.get_node(^"CollisionShape3D") \
				as CollisionShape3D
			assert_not_null(collision)
			assert_not_null(collision.shape)
			assert_false(collision.disabled)
	var boarding_collision := boarding_target.get_node(
		^"CollisionShape3D") as CollisionShape3D
	assert_not_null(boarding_collision)
	assert_not_null(boarding_collision.shape)
	assert_false(boarding_collision.disabled)
	root.free()


func test_focused_shop_actions_are_framed_and_first_physics_hits() -> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().physics_frame
	assert_true(root.request_view(&"shop").ok)
	assert_true(root.get_node(^"CameraTransition").advance_virtual(0.6).completed)
	await get_tree().physics_frame

	var camera: Camera3D = root.get_node(^"HubCamera")
	var primary: Area3D = root.get_node(^"World/Shop/InteractionArea")
	assert_false(primary.input_ray_pickable)
	assert_eq(primary.collision_layer, 0)
	for path in [
		^"World/Shop/Till",
		^"World/Shop/RodDisplays/SteadyRod/PurchaseArea",
		^"World/Shop/RodDisplays/ResponsiveRod/PurchaseArea",
	]:
		var target: Area3D = root.get_node(path)
		assert_true(target.input_ray_pickable, String(path))
		_assert_target_center_in_safe_viewport(camera, target, String(path))
		var direction := camera.global_position.direction_to(
			target.global_position)
		var query := PhysicsRayQueryParameters3D.create(
			camera.global_position,
			target.global_position + direction * 0.5)
		query.collide_with_areas = true
		query.collide_with_bodies = false
		var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
		assert_false(hit.is_empty(), String(path))
		assert_eq(hit.get("collider"), target,
			"%s must be the first pickable area" % path)


func test_ambient_motion_targets_independent_bubbles_and_rod_displays() -> void:
	var root := _scene()
	if root == null:
		return
	var warehouse: Node3D = root.get_node(^"World/Warehouse")
	assert_true(warehouse.has_node(^"BubblePresentationRoot"))
	if not warehouse.has_node(^"BubblePresentationRoot"):
		root.free()
		return
	var bubble_root: Node3D = warehouse.get_node(^"BubblePresentationRoot")
	assert_gt(bubble_root.get_child_count(), 0)
	var warehouse_motion: Node3D = warehouse.get_node(^"AmbientMotion")
	assert_eq(warehouse_motion.get_node(warehouse_motion.target_path),
		bubble_root)
	var shop: Node3D = root.get_node(^"World/Shop")
	var shop_motion: Node3D = shop.get_node(^"AmbientMotion")
	assert_eq(shop_motion.get_node(shop_motion.target_path),
		shop.get_node(^"RodDisplays"))
	root.free()


func test_primary_targets_and_local_returns_drive_the_approved_views() -> void:
	var left_click := InputEventMouseButton.new()
	left_click.button_index = MOUSE_BUTTON_LEFT
	left_click.pressed = true
	var target_views := {
		"Warehouse": &"warehouse",
		"Shop": &"shop",
		"MapSign": &"map",
		"Canoe": &"canoe",
	}
	for target_name in target_views:
		var root := _scene()
		if root == null:
			return
		add_child(root)
		var target: Node3D = root.get_node(
			NodePath("World/%s" % target_name))
		var camera_controller: Node = root.get_node(^"CameraTransition")
		target.get_node(^"InteractionArea").input_event.emit(
			null, left_click, Vector3.ZERO, Vector3.UP, 0)
		assert_true(camera_controller.advance_virtual(0.6).ok)
		assert_eq(root.current_view(), target_views[target_name])
		target.get_node(^"ReturnTarget").input_event.emit(
			null, left_click, Vector3.ZERO, Vector3.UP, 0)
		assert_true(camera_controller.advance_virtual(0.6).ok)
		assert_eq(root.current_view(), &"overview")
		root.free()


func test_local_return_is_first_physics_hit_from_each_focused_view() -> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().physics_frame
	var camera: Camera3D = root.get_node(^"HubCamera")
	var transition: Node = root.get_node(^"CameraTransition")
	var target_anchors := {
		"Warehouse": &"warehouse",
		"Shop": &"shop",
		"MapSign": &"map",
		"Canoe": &"canoe",
	}
	for target_name in target_anchors:
		assert_true(root.request_view(target_anchors[target_name]).ok)
		assert_true(transition.advance_virtual(0.6).completed)
		await get_tree().physics_frame
		var return_target: Area3D = root.get_node(NodePath(
			"World/%s/ReturnTarget" % target_name))
		assert_eq(root.current_view(), target_anchors[target_name])
		assert_true(return_target.visible,
			"%s return must be visible in its committed focused view" % target_name)
		assert_true(return_target.input_ray_pickable,
			"%s return must be pickable in its committed focused view" % target_name)
		_assert_target_center_in_safe_viewport(
			camera, return_target, "%s local return" % target_name)
		var direction := camera.global_position.direction_to(
			return_target.global_position)
		var query := PhysicsRayQueryParameters3D.create(
			camera.global_position,
			return_target.global_position + direction * 0.5)
		query.collide_with_areas = true
		query.collide_with_bodies = false
		var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
		assert_false(hit.is_empty(), target_name)
		assert_eq(hit.get("collider"), return_target,
			"%s local return must be the first pickable area" % target_name)
		assert_true(root.return_to_overview().ok)
		assert_true(transition.advance_virtual(0.6).completed)
		await get_tree().physics_frame
		assert_eq(root.current_view(), &"overview")


func test_boarding_target_is_first_physics_hit_in_stable_canoe_focus() -> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().physics_frame
	assert_true(root.request_view(&"canoe").ok)
	assert_true(root.get_node(^"CameraTransition").advance_virtual(0.6).completed)
	await get_tree().physics_frame

	var anchor: Node3D = root.get_node(^"CameraAnchors/Canoe")
	var primary: Area3D = root.get_node(^"World/Canoe/InteractionArea")
	var boarding: Area3D = root.get_node(^"World/Canoe/BoardingTarget")
	var direction := anchor.global_position.direction_to(boarding.global_position)
	var query := PhysicsRayQueryParameters3D.create(
		anchor.global_position,
		boarding.global_position + direction * 0.5)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := root.get_world_3d().direct_space_state.intersect_ray(query)

	assert_false(hit.is_empty())
	assert_eq(hit.get("collider"), boarding)
	assert_false(primary.input_ray_pickable)
	assert_eq(primary.collision_layer, 0)
	assert_true(boarding.input_ray_pickable)


func test_overview_frames_and_first_hits_all_four_primary_targets() -> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().physics_frame
	var camera: Camera3D = root.get_node(^"HubCamera")
	var overview: Node3D = root.get_node(^"CameraAnchors/Overview")
	camera.global_transform = overview.global_transform
	var primary_paths := [
		^"World/Warehouse/InteractionArea",
		^"World/Shop/InteractionArea",
		^"World/MapSign/InteractionArea",
		^"World/Canoe/InteractionArea",
	]
	for path in primary_paths:
		var primary: Area3D = root.get_node(path)
		_assert_target_center_in_safe_viewport(
			camera, primary, "%s overview target" % path)
		var direction := overview.global_position.direction_to(
			primary.global_position)
		var query := PhysicsRayQueryParameters3D.create(
			overview.global_position,
			primary.global_position + direction * 0.5)
		query.collide_with_areas = true
		query.collide_with_bodies = false
		var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
		assert_false(hit.is_empty(), String(path))
		var first_collider: Area3D = hit.get("collider")
		assert_eq(hit.get("collider"), primary,
			"%s must be the first pickable overview area; got %s" % [
				path,
				String(first_collider.get_path())
					if first_collider != null else "",
			])


func test_each_local_return_has_connected_hover_feedback() -> void:
	var root := _scene()
	if root == null:
		return
	for target_name in ["Warehouse", "Shop", "MapSign", "Canoe"]:
		var return_target: Area3D = root.get_node(NodePath(
			"World/%s/ReturnTarget" % target_name))
		var has_visual := return_target.has_node(^"VisualRoot")
		var has_feedback := return_target.has_node(^"HoverFeedback")
		assert_true(has_visual, "%s return needs a visual root" % target_name)
		assert_true(has_feedback,
			"%s return needs hover feedback" % target_name)
		if not has_visual or not has_feedback:
			continue
		var visual_root: Node3D = return_target.get_node(^"VisualRoot")
		var feedback: Node3D = return_target.get_node(^"HoverFeedback")
		assert_eq(feedback._get_configuration_warnings(),
			PackedStringArray(), target_name)
		assert_true(feedback.configure().ok, target_name)
		var baseline := visual_root.transform
		return_target.mouse_entered.emit()
		feedback.advance_virtual(float(feedback.get("response_seconds")))
		assert_ne(visual_root.transform, baseline,
			"%s return hover must animate" % target_name)
		return_target.mouse_exited.emit()
		feedback.advance_virtual(float(feedback.get("response_seconds")))
		assert_eq(visual_root.transform, baseline,
			"%s return hover exit must restore baseline" % target_name)
	root.free()


func test_canoe_focus_keeps_return_and_boarding_inside_safe_viewport() -> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().process_frame
	var camera: Camera3D = root.get_node(^"HubCamera")
	var transition: Node = root.get_node(^"CameraTransition")
	assert_true(root.request_view(&"canoe").ok)
	assert_true(transition.advance_virtual(0.6).completed)
	await get_tree().process_frame
	var canoe_return: Area3D = root.get_node(
		^"World/Canoe/ReturnTarget")
	var boarding: Area3D = root.get_node(
		^"World/Canoe/BoardingTarget")
	assert_true(canoe_return.input_ray_pickable)
	assert_true(boarding.input_ray_pickable)
	_assert_target_center_in_safe_viewport(
		camera, canoe_return, "canoe local return")
	_assert_target_center_in_safe_viewport(
		camera, boarding, "canoe boarding target")
