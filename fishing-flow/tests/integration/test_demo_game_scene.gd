extends GutTest

const SCENE_PATH := "res://scenes/demo_game.tscn"
const SAFE_VIEWPORT_MARGIN := 0.12


class FakeCatchWorld extends Node:
	signal catch_ready(result: Dictionary)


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


func _scene() -> Node3D:
	assert_true(ResourceLoader.exists(SCENE_PATH),
		"DemoGame scene must exist.")
	if not ResourceLoader.exists(SCENE_PATH):
		return null
	var packed := load(SCENE_PATH) as PackedScene
	assert_not_null(packed)
	if packed == null:
		return null
	return packed.instantiate()


func test_demo_root_has_persistent_semantic_tree_and_clean_wiring() -> void:
	var root := _scene()
	if root == null:
		return
	for path in [
		^"DockHub",
		^"FishingRuntime",
		^"SailingDockProxy",
		^"SailingDockProxy/DockSilhouette",
		^"SailingDockProxy/LampLandmark",
		^"SailingDockProxy/DockingZone",
		^"SailingDockProxy/AlignmentTarget",
		^"SailingDockProxy/DisembarkTarget",
		^"BoardingCameraTransition",
		^"DockingController",
		^"SessionCoordinator",
		^"DemoGameFlowController",
	]:
		assert_not_null(root.get_node_or_null(path), String(path))
	assert_false(root.get_node(^"SailingDockProxy").visible)
	var disembark_target: Area3D = root.get_node(
		^"SailingDockProxy/DisembarkTarget")
	assert_false(disembark_target.visible)
	assert_false(disembark_target.input_ray_pickable)
	for node in [root] + root.find_children("*", "", true, false):
		if node.get_script() != null \
				and node.has_method(&"_get_configuration_warnings"):
			assert_eq(node._get_configuration_warnings(),
				PackedStringArray(), String(node.name))
	root.free()


func test_fishing_world_is_configured_as_a_resource_not_an_initial_child() \
		-> void:
	var root := _scene()
	if root == null:
		return
	var runtime: Node3D = root.get_node(^"FishingRuntime")
	var flow: Node = root.get_node(^"DemoGameFlowController")
	assert_eq(runtime.get_child_count(), 0)
	assert_not_null(flow.fishing_world_scene)
	assert_eq(flow.shop_presenter_path,
		^"../DockHub/World/Shop/Presenter")
	if flow.fishing_world_scene != null:
		assert_eq(flow.fishing_world_scene.resource_path,
			"res://scenes/fishing_world_slice.tscn")
	root.free()


func test_one_real_virtual_boarding_creates_one_fishing_world_instance() \
		-> void:
	var root := _scene()
	if root == null:
		return
	var dock: Node = root.get_node(^"DockHub")
	var dock_transition: Node = dock.get_node(^"CameraTransition")
	var boarding_transition: Node = root.get_node(
		^"BoardingCameraTransition")
	var docking_controller: Node = root.get_node(^"DockingController")
	var flow: Node = root.get_node(^"DemoGameFlowController")
	var runtime: Node3D = root.get_node(^"FishingRuntime")
	var session: Node = root.get_node(^"SessionCoordinator")
	dock_transition.process_automatically = false
	boarding_transition.process_automatically = false
	docking_controller.process_automatically = false
	flow.process_automatically = false
	add_child_autofree(root)
	await get_tree().process_frame

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).ok)
	assert_eq(dock.current_view(), &"canoe")
	assert_true(dock.request_boarding().ok)
	assert_eq(flow.current_state(), &"boarding")
	var halfway: Dictionary = flow.advance_virtual(0.5)
	assert_true(halfway.ok)
	assert_false(halfway.completed)
	assert_eq(runtime.get_child_count(), 0)
	var completed: Dictionary = flow.advance_virtual(0.5)
	assert_true(completed.ok)
	assert_true(completed.completed)
	assert_eq(flow.current_state(), &"sailing")
	assert_eq(runtime.get_child_count(), 1)
	if runtime.get_child_count() == 1:
		var fishing_world: Node = runtime.get_child(0)
		assert_eq(session.active_world(),
			fishing_world.get_node(^"Runtime/WorldController"))


func test_aligned_disembark_target_is_eligible_and_wired_to_flow() -> void:
	var root := _scene()
	if root == null:
		return
	var dock: Node = root.get_node(^"DockHub")
	var dock_transition: Node = dock.get_node(^"CameraTransition")
	var boarding_transition: Node = root.get_node(
		^"BoardingCameraTransition")
	var docking_controller: Node = root.get_node(^"DockingController")
	var flow: Node = root.get_node(^"DemoGameFlowController")
	var trigger: Area3D = root.get_node(^"SailingDockProxy/DockingZone")
	var original_layer := trigger.collision_layer
	dock_transition.process_automatically = false
	boarding_transition.process_automatically = false
	docking_controller.process_automatically = false
	flow.process_automatically = false
	add_child_autofree(root)
	await get_tree().process_frame

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).completed)
	assert_true(dock.request_boarding().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	assert_eq(flow.current_state(), &"sailing")
	assert_true(flow.request_docking().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	await get_tree().physics_frame

	var world: Node3D = root.get_node(^"FishingRuntime").get_child(0)
	var camera: Camera3D = world.get_node(^"Canoe/CameraRig/Camera3D")
	var disembark: Area3D = root.get_node(
		^"SailingDockProxy/DisembarkTarget")
	var disembark_clicks := [0]
	var requests := [0]
	disembark.input_event.connect(func(_event_camera: Node, event: InputEvent,
			_event_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
		if event is InputEventMouseButton and event.pressed:
			disembark_clicks[0] += 1)
	docking_controller.disembark_requested.connect(func() -> void: requests[0] += 1)

	assert_false(trigger.input_ray_pickable)
	assert_eq(trigger.collision_layer, original_layer)
	assert_true(disembark.visible)
	assert_true(disembark.input_ray_pickable)
	_assert_target_center_in_safe_viewport(
		camera, disembark, "aligned disembark target")
	flow.process_automatically = true
	flow._process(1.0 / 60.0)
	flow.process_automatically = false
	assert_eq(flow.current_state(), &"docking")
	assert_true(disembark.visible)
	assert_true(disembark.input_ray_pickable)
	var click := InputEventMouseButton.new()
	click.device = InputEvent.DEVICE_ID_MOUSE
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT
	click.pressed = true
	disembark.input_event.emit(camera, click, disembark.global_position,
		Vector3.UP, 0)
	assert_eq(disembark_clicks[0], 1)
	assert_eq(requests[0], 1)
	assert_eq(flow.current_state(), &"disembarking")


func test_real_virtual_round_trip_returns_to_a_clean_dock_state() -> void:
	var root := _scene()
	if root == null:
		return
	var dock: Node = root.get_node(^"DockHub")
	var dock_transition: Node = dock.get_node(^"CameraTransition")
	var boarding_transition: Node = root.get_node(
		^"BoardingCameraTransition")
	var docking_controller: Node = root.get_node(^"DockingController")
	var flow: Node = root.get_node(^"DemoGameFlowController")
	var runtime: Node3D = root.get_node(^"FishingRuntime")
	var session: Node = root.get_node(^"SessionCoordinator")
	var sailing_proxy: Node3D = root.get_node(^"SailingDockProxy")
	var warehouse: Node = root.get_node(
		^"DockHub/World/Warehouse/WarehousePresenter")
	dock_transition.process_automatically = false
	boarding_transition.process_automatically = false
	docking_controller.process_automatically = false
	flow.process_automatically = false
	add_child_autofree(root)
	await get_tree().process_frame

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).completed)
	assert_true(dock.request_boarding().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	assert_eq(flow.current_state(), &"sailing")
	assert_true(flow.request_docking().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	assert_eq(flow.current_state(), &"docking")
	assert_true(flow.request_disembarking().ok)
	var returned: Dictionary = flow.advance_virtual(0.6)
	assert_true(returned.ok)
	assert_true(returned.get("completed", false))
	assert_eq(flow.current_state(), &"dock")
	assert_eq(runtime.get_child_count(), 0)
	assert_null(session.active_world())
	assert_false(sailing_proxy.visible)
	assert_true(dock.interaction_enabled())
	assert_eq(dock.current_view(), &"overview")
	assert_true(warehouse.refresh().ok)
	assert_eq(flow.diagnostics(), PackedStringArray())


func test_real_scene_projects_catch_and_zero_count_discovery_in_warehouse() \
		-> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().process_frame
	var session: Node = root.get_node(^"SessionCoordinator")
	var world := FakeCatchWorld.new()
	root.add_child(world)
	assert_true(session.attach_world(world).ok)
	var empty_display: Node3D = root.get_node(
		^"DockHub/World/Warehouse/EmptyDisplay")
	var slot: Node3D = root.get_node(
		^"DockHub/World/Warehouse/Displays/CrucianCarp")
	var count: Label3D = slot.get_node(^"InfoDisplay/Count")
	assert_false(slot.visible)
	assert_true(empty_display.visible)

	world.catch_ready.emit({
		"fish_id": &"crucian_carp",
		"weight": 1.25,
		"sale_price": 1,
	})
	assert_true(slot.visible)
	assert_eq(count.text, "×1")
	assert_false(empty_display.visible)
	var uid: int = session.session_snapshot().inventory_fish[0].catch_uid
	assert_true(session.sell_fish(uid).ok)
	assert_true(slot.visible)
	assert_eq(count.text, "×0")
	assert_false(empty_display.visible)


func test_playable_world_catch_survives_return_and_projects_to_warehouse() \
		-> void:
	var root := _scene()
	if root == null:
		return
	var dock: Node = root.get_node(^"DockHub")
	var dock_transition: Node = dock.get_node(^"CameraTransition")
	var boarding_transition: Node = root.get_node(
		^"BoardingCameraTransition")
	var docking_controller: Node = root.get_node(^"DockingController")
	var game_flow: Node = root.get_node(^"DemoGameFlowController")
	var runtime: Node3D = root.get_node(^"FishingRuntime")
	var session: Node = root.get_node(^"SessionCoordinator")
	dock_transition.process_automatically = false
	boarding_transition.process_automatically = false
	docking_controller.process_automatically = false
	game_flow.process_automatically = false
	add_child_autofree(root)
	await get_tree().process_frame

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).completed)
	assert_true(dock.request_boarding().ok)
	assert_true(game_flow.advance_virtual(1.0).completed)
	var world_root: Node3D = runtime.get_child(0)
	var content: Node = world_root.get_node(^"Runtime/Content")
	var world: Node = world_root.get_node(^"Runtime/WorldController")
	var playable_ids: Array = content.catalog().keys()
	assert_false(playable_ids.is_empty())
	if playable_ids.is_empty():
		return
	var fish_id: StringName = playable_ids[0]
	world.call(&"_enter_result", &"caught", {
		"fish_id": fish_id,
		"weight": 1.25,
		"sale_price": 1,
	}, 1_000_000)
	assert_eq(session.session_snapshot().inventory_fish.size(), 1)
	var warehouse_result: Dictionary = session.warehouse_entries()
	assert_true(warehouse_result.ok)
	if not warehouse_result.ok:
		return
	assert_eq(warehouse_result.entries[0].fish_id, fish_id)
	world.call(&"advance_for_test", 1_000_000)
	assert_true(game_flow.request_docking().ok)
	assert_true(game_flow.advance_virtual(1.0).completed)
	assert_true(game_flow.request_disembarking().ok)
	assert_true(game_flow.advance_virtual(0.6).completed)
	assert_false(root.get_node(
		^"DockHub/World/Warehouse/EmptyDisplay").visible)
	assert_eq(game_flow.current_state(), &"dock")


func test_real_scene_shop_sells_exact_fish_and_buys_responsive_rod() -> void:
	var root := _scene()
	if root == null:
		return
	add_child_autofree(root)
	await get_tree().process_frame
	var session: Node = root.get_node(^"SessionCoordinator")
	var shop: Node = root.get_node(^"DockHub/World/Shop/Presenter")
	var world := FakeCatchWorld.new()
	root.add_child(world)
	assert_true(session.attach_world(world).ok)
	world.catch_ready.emit({
		"fish_id": &"crucian_carp",
		"weight": 1.25,
		"sale_price": 1,
	})
	var uid: int = session.session_snapshot().inventory_fish[0].catch_uid
	assert_eq(shop.record_count(), 1)
	assert_true(shop.select_fish(uid).ok)
	assert_true(shop.confirm_sale().ok)
	assert_eq(shop.record_count(), 0)
	assert_eq(session.session_snapshot().coins, 1)
	assert_true(shop.request_rod_purchase(&"responsive").ok)
	assert_eq(session.session_snapshot().coins, 0)
	assert_true(&"responsive" in session.session_snapshot().owned_rod_ids)
	assert_true(root.get_node(
		^"DockHub/World/Shop/RodDisplays/ResponsiveRod/PriceLabel"
		).text.contains("Owned"))


func test_purchased_rod_appears_on_the_next_boarding_only() -> void:
	var root := _scene()
	if root == null:
		return
	var dock: Node = root.get_node(^"DockHub")
	var dock_transition: Node = dock.get_node(^"CameraTransition")
	var boarding_transition: Node = root.get_node(
		^"BoardingCameraTransition")
	var docking_controller: Node = root.get_node(^"DockingController")
	var flow: Node = root.get_node(^"DemoGameFlowController")
	var runtime: Node3D = root.get_node(^"FishingRuntime")
	var session: Node = root.get_node(^"SessionCoordinator")
	var shop: Node = root.get_node(^"DockHub/World/Shop/Presenter")
	dock_transition.process_automatically = false
	boarding_transition.process_automatically = false
	docking_controller.process_automatically = false
	flow.process_automatically = false
	add_child_autofree(root)
	await get_tree().process_frame

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).completed)
	assert_true(dock.request_boarding().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	var first_world: Node3D = runtime.get_child(0)
	assert_true(first_world.get_node(^"Canoe/Rods/Steady").visible)
	assert_false(first_world.get_node(^"Canoe/Rods/Responsive").visible)
	assert_true(flow.request_docking().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	assert_true(flow.request_disembarking().ok)
	assert_true(flow.advance_virtual(0.6).completed)

	var catch_source := FakeCatchWorld.new()
	root.add_child(catch_source)
	assert_true(session.attach_world(catch_source).ok)
	catch_source.catch_ready.emit({
		"fish_id": &"crucian_carp",
		"weight": 1.25,
		"sale_price": 1,
	})
	var uid: int = session.session_snapshot().inventory_fish[0].catch_uid
	assert_true(shop.select_fish(uid).ok)
	assert_true(shop.confirm_sale().ok)
	assert_true(shop.request_rod_purchase(&"responsive").ok)
	assert_true(session.detach_world(catch_source).ok)

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).completed)
	assert_true(dock.request_boarding().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	var second_world: Node3D = runtime.get_child(0)
	assert_true(second_world.get_node(^"Canoe/Rods/Steady").visible)
	assert_true(second_world.get_node(^"Canoe/Rods/Responsive").visible)


func test_automatic_flow_process_does_not_double_advance_dock_return() -> void:
	var root := _scene()
	if root == null:
		return
	var dock: Node = root.get_node(^"DockHub")
	var dock_transition: Node = dock.get_node(^"CameraTransition")
	var flow: Node = root.get_node(^"DemoGameFlowController")
	var dock_camera: Camera3D = dock.get_node(^"HubCamera")
	assert_true(dock_transition.process_automatically)
	assert_true(flow.process_automatically)
	dock_transition.set_process(false)
	flow.set_process(false)
	add_child_autofree(root)
	await get_tree().process_frame

	assert_true(dock.request_view(&"canoe").ok)
	assert_true(dock_transition.advance_virtual(0.6).completed)
	assert_true(dock.request_boarding().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	assert_true(flow.request_docking().ok)
	assert_true(flow.advance_virtual(1.0).completed)
	assert_true(flow.request_disembarking().ok)
	var return_start: Transform3D = dock_camera.transform

	flow._process(0.3)

	assert_eq(dock_camera.transform, return_start)
	assert_true(dock_transition.is_interaction_locked())
	assert_eq(flow.current_state(), &"disembarking")
	var first_owner_step: Dictionary = dock_transition.advance_virtual(0.3)
	assert_true(first_owner_step.ok)
	assert_false(first_owner_step.get("completed", false))
	assert_eq(flow.current_state(), &"disembarking")
	var second_owner_step: Dictionary = dock_transition.advance_virtual(0.3)
	assert_true(second_owner_step.ok)
	assert_true(second_owner_step.get("completed", false))
	assert_eq(flow.current_state(), &"dock")
