extends GutTest

const FLOW_PATH := "res://scripts/application/demo_game_flow_controller.gd"
const CameraTransition := preload(
	"res://scripts/presentation/camera_transition_controller.gd")
const Docking := preload("res://scripts/dock/docking_controller.gd")
const Session := preload(
	"res://scripts/application/fishing_session_coordinator.gd")
const CONTENT := preload("res://data/demo_strategy_catalog.tres")


class CountingCameraTransition extends CameraTransition:
	var advance_calls := 0

	func advance_virtual(delta: float) -> Dictionary:
		advance_calls += 1
		return super.advance_virtual(delta)


class FakeCanoeController extends Node:
	var enabled := true

	func set_control_enabled(value: bool) -> void:
		enabled = value

	func current_speed() -> float:
		return 0.0


class FakeWorldController extends Node:
	@warning_ignore("unused_signal")
	signal catch_ready(result: Dictionary)

	var dock_allowed := true
	var fishing_state: StringName = &"sailing"
	var can_dock_calls := 0
	var configured_owned_rods: Array[StringName] = []

	func can_dock() -> bool:
		can_dock_calls += 1
		return dock_allowed

	func configure_owned_rods(rod_ids: Array) -> Dictionary:
		configured_owned_rods.assign(rod_ids)
		return {"ok": true}


class FakeDockHub extends Node:
	@warning_ignore("unused_signal")
	signal boarding_requested

	var view: StringName = &"canoe"
	var enabled := true
	var overview_transform := Transform3D(
		Basis.IDENTITY, Vector3(0.0, 4.0, 8.0))
	var return_requests := 0
	var return_result_override: Dictionary = {}
	var _camera_controller: Node
	var _return_pending := false

	func configure_camera(value: Node) -> void:
		_camera_controller = value
		var callback := Callable(self, "_on_camera_transition_completed")
		if not value.is_connected(&"transition_completed", callback):
			value.connect(&"transition_completed", callback)

	func current_view() -> StringName:
		return view

	func set_interaction_enabled(value: bool) -> void:
		enabled = value

	func interaction_enabled() -> bool:
		return enabled

	func return_to_overview() -> Dictionary:
		return_requests += 1
		if not return_result_override.is_empty():
			return return_result_override.duplicate(true)
		var started: Dictionary = _camera_controller.request_transition(
			overview_transform)
		if started.get("ok", false):
			_return_pending = true
		return started

	func _on_camera_transition_completed() -> void:
		if _return_pending:
			_return_pending = false
			view = &"overview"


class FakeWarehousePresenter extends Node:
	var bind_count := 0
	var refresh_count := 0
	var bind_result := {"ok": true}
	var _source: Node

	func bind_session(source: Node) -> Dictionary:
		bind_count += 1
		if not bind_result.get("ok", false):
			return bind_result.duplicate(true)
		_source = source
		var callback := Callable(self, "_on_session_changed")
		if not source.is_connected(&"session_changed", callback):
			source.connect(&"session_changed", callback)
		return refresh()

	func refresh() -> Dictionary:
		refresh_count += 1
		return {"ok": true}

	func _on_session_changed(_snapshot: Dictionary) -> void:
		refresh()


class FakeShopPresenter extends FakeWarehousePresenter:
	pass


class ControllableSession extends Node:
	@warning_ignore("unused_signal")
	signal session_changed(snapshot: Dictionary)

	var world: Node
	var attach_result := {"ok": true}
	var detach_result := {"ok": true}
	var attach_calls := 0
	var detach_calls := 0
	var owned_rod_ids: Array[StringName] = [&"steady"]

	func initialize_session() -> Dictionary:
		return {"ok": true}

	func attach_world(value: Node) -> Dictionary:
		attach_calls += 1
		if not attach_result.get("ok", false):
			return attach_result.duplicate(true)
		world = value
		return {"ok": true}

	func detach_world(value: Node = null) -> Dictionary:
		detach_calls += 1
		if not detach_result.get("ok", false):
			return detach_result.duplicate(true)
		if value != null and value != world:
			return {"ok": false, "error": &"world_mismatch"}
		world = null
		return {"ok": true}

	func active_world() -> Node:
		return world

	func warehouse_entries() -> Dictionary:
		return {"ok": true, "entries": []}

	func session_snapshot() -> Dictionary:
		return {"owned_rod_ids": owned_rod_ids.duplicate()}


class IncompleteCameraController extends Node:
	@warning_ignore("unused_signal")
	signal transition_completed

	func request_transition(_finish: Transform3D) -> Dictionary:
		return {"ok": true}

	func advance_virtual(_delta: float) -> Dictionary:
		return {"ok": true}

	func cancel_transition() -> Dictionary:
		return {"ok": true}

	func reset_controller(_stable: Transform3D) -> Dictionary:
		return {"ok": true}


class IncompleteSession extends Node:
	func initialize_session() -> Dictionary:
		return {"ok": true}

	func attach_world(_world: Node) -> Dictionary:
		return {"ok": true}

	func detach_world(_world: Node = null) -> Dictionary:
		return {"ok": true}

	func active_world() -> Node:
		return null


func _flow_script() -> Script:
	if not ResourceLoader.exists(FLOW_PATH):
		assert_true(false, "DemoGameFlowController script must exist")
		return null
	return load(FLOW_PATH)


func _has_property(object: Object, property_name: StringName) -> bool:
	for property in object.get_property_list():
		if property.name == property_name:
			return true
	return false


func _pack_world() -> PackedScene:
	var world_root := Node3D.new()
	world_root.name = "FishingWorld"
	var canoe := CharacterBody3D.new()
	canoe.name = "Canoe"
	world_root.add_child(canoe)
	canoe.owner = world_root
	var canoe_controller := FakeCanoeController.new()
	canoe_controller.name = "Controller"
	canoe.add_child(canoe_controller)
	canoe_controller.owner = world_root
	var camera_rig := Node3D.new()
	camera_rig.name = "CameraRig"
	canoe.add_child(camera_rig)
	camera_rig.owner = world_root
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera_rig.add_child(camera)
	camera.owner = world_root
	var runtime := Node.new()
	runtime.name = "Runtime"
	world_root.add_child(runtime)
	runtime.owner = world_root
	var world_controller := FakeWorldController.new()
	world_controller.name = "WorldController"
	runtime.add_child(world_controller)
	world_controller.owner = world_root
	var packed := PackedScene.new()
	assert_eq(packed.pack(world_root), OK)
	world_root.free()
	return packed


func _rig(scene: PackedScene = null, warehouse_bind_result: Dictionary = {},
		session_override: Node = null) -> Dictionary:
	var root := Node3D.new()
	root.name = "Root"
	add_child_autofree(root)

	var dock_visual := Node3D.new()
	dock_visual.name = "DockVisual"
	root.add_child(dock_visual)
	var runtime_parent := Node3D.new()
	runtime_parent.name = "FishingRuntime"
	root.add_child(runtime_parent)
	var sailing_proxy := Node3D.new()
	sailing_proxy.name = "SailingDockProxy"
	sailing_proxy.visible = false
	root.add_child(sailing_proxy)
	var dock_camera := Camera3D.new()
	dock_camera.name = "DockCamera"
	dock_camera.transform = Transform3D(
		Basis.IDENTITY, Vector3(1.0, 2.0, 3.0))
	root.add_child(dock_camera)
	var boarding_anchor := Marker3D.new()
	boarding_anchor.name = "BoardingAnchor"
	boarding_anchor.transform = Transform3D(
		Basis.IDENTITY, Vector3(9.0, 2.0, -1.0))
	root.add_child(boarding_anchor)

	var boarding_camera_controller := CameraTransition.new()
	boarding_camera_controller.name = "BoardingCameraTransition"
	boarding_camera_controller.camera_path = ^"../DockCamera"
	boarding_camera_controller.transition_seconds = 1.0
	boarding_camera_controller.process_automatically = false
	root.add_child(boarding_camera_controller)
	var dock_return_camera_controller := CountingCameraTransition.new()
	dock_return_camera_controller.name = "DockReturnCameraTransition"
	dock_return_camera_controller.camera_path = ^"../DockCamera"
	dock_return_camera_controller.transition_seconds = 1.0
	dock_return_camera_controller.process_automatically = false
	root.add_child(dock_return_camera_controller)
	var dock_hub := FakeDockHub.new()
	dock_hub.name = "DockHub"
	root.add_child(dock_hub)
	dock_hub.configure_camera(dock_return_camera_controller)

	var trigger := Area3D.new()
	trigger.name = "DockingTrigger"
	root.add_child(trigger)
	var alignment_target := Marker3D.new()
	alignment_target.name = "AlignmentTarget"
	alignment_target.transform = Transform3D(
		Basis.IDENTITY, Vector3(12.0, 0.0, -4.0))
	root.add_child(alignment_target)
	var disembark_target := Area3D.new()
	disembark_target.name = "DisembarkTarget"
	root.add_child(disembark_target)
	var docking := Docking.new()
	docking.name = "Docking"
	docking.trigger_path = ^"../DockingTrigger"
	docking.alignment_target_path = ^"../AlignmentTarget"
	docking.disembark_target_path = ^"../DisembarkTarget"
	docking.alignment_seconds = 1.0
	docking.process_automatically = false
	root.add_child(docking)

	var session: Node
	if session_override == null:
		session = Session.new()
		session.strategy_catalog = CONTENT
	else:
		session = session_override
	session.name = "Session"
	root.add_child(session)
	var warehouse := FakeWarehousePresenter.new()
	warehouse.name = "Warehouse"
	if not warehouse_bind_result.is_empty():
		warehouse.bind_result = warehouse_bind_result.duplicate(true)
	root.add_child(warehouse)
	var shop := FakeShopPresenter.new()
	shop.name = "Shop"
	root.add_child(shop)

	var script := _flow_script()
	if script == null:
		return {"root": root}
	var flow: Node = script.new()
	flow.name = "Flow"
	flow.dock_hub_path = ^"../DockHub"
	flow.boarding_camera_controller_path = ^"../BoardingCameraTransition"
	flow.dock_return_camera_controller_path = \
		^"../DockReturnCameraTransition"
	flow.dock_camera_path = ^"../DockCamera"
	flow.boarding_anchor_path = ^"../BoardingAnchor"
	flow.dock_visual_root_path = ^"../DockVisual"
	if _has_property(flow, &"sailing_dock_proxy_path"):
		flow.set(&"sailing_dock_proxy_path", ^"../SailingDockProxy")
	flow.fishing_runtime_parent_path = ^"../FishingRuntime"
	flow.docking_controller_path = ^"../Docking"
	flow.session_coordinator_path = ^"../Session"
	flow.warehouse_presenter_path = ^"../Warehouse"
	if _has_property(flow, &"shop_presenter_path"):
		flow.set(&"shop_presenter_path", ^"../Shop")
	flow.fishing_world_scene = scene if scene != null else _pack_world()
	flow.process_automatically = false
	root.add_child(flow)
	return {
		"root": root,
		"flow": flow,
		"dock_visual": dock_visual,
		"sailing_proxy": sailing_proxy,
		"runtime_parent": runtime_parent,
		"dock_camera": dock_camera,
		"boarding_anchor": boarding_anchor,
		"boarding_camera_controller": boarding_camera_controller,
		"dock_return_camera_controller": dock_return_camera_controller,
		"dock_hub": dock_hub,
		"docking": docking,
		"session": session,
		"warehouse": warehouse,
		"shop": shop,
	}


func _boarded_rig(session_override: Node = null) -> Dictionary:
	var rig := _rig(null, {}, session_override)
	if not rig.has("flow"):
		return rig
	assert_true(rig.flow.request_boarding().ok)
	var endpoint: Dictionary = rig.flow.advance_virtual(1.0)
	assert_true(endpoint.ok)
	assert_eq(rig.flow.current_state(), &"sailing")
	rig.world = rig.session.active_world()
	rig.world_root = rig.runtime_parent.get_child(0)
	rig.canoe = rig.world_root.get_node(^"Canoe")
	rig.canoe_controller = rig.world_root.get_node(^"Canoe/Controller")
	rig.fishing_camera = rig.world_root.get_node(^"Canoe/CameraRig/Camera3D")
	return rig


func _return_to_dock(rig: Dictionary) -> void:
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).ok)
	assert_true(rig.flow.request_disembarking().ok)
	assert_true(rig.flow.advance_virtual(1.0).ok)
	assert_eq(rig.flow.current_state(), &"dock")


func test_boarding_creates_world_only_after_camera_endpoint() -> void:
	var rig := _rig()
	if not rig.has("flow"):
		return
	assert_eq(rig.flow.current_state(), &"dock")
	assert_true(rig.flow.request_boarding().ok)
	assert_eq(rig.flow.current_state(), &"boarding")
	assert_eq(rig.runtime_parent.get_child_count(), 0)
	assert_true(rig.flow.advance_virtual(0.5).ok)
	assert_eq(rig.runtime_parent.get_child_count(), 0)
	assert_true(rig.flow.advance_virtual(0.5).ok)
	assert_eq(rig.flow.current_state(), &"sailing")
	assert_eq(rig.runtime_parent.get_child_count(), 1)
	assert_not_null(rig.session.active_world())
	assert_eq(rig.session.active_world().configured_owned_rods, [&"steady"])
	assert_false(rig.dock_visual.visible)
	assert_eq(rig.warehouse.bind_count, 1)
	assert_true(_has_property(rig.flow, &"shop_presenter_path"))
	if _has_property(rig.flow, &"shop_presenter_path"):
		assert_eq(rig.shop.bind_count, 1)


func test_boarding_requires_stable_canoe_focus_and_ignores_repeats() -> void:
	var rig := _rig()
	if not rig.has("flow"):
		return
	rig.dock_hub.view = &"overview"
	assert_eq(rig.flow.request_boarding().error, &"canoe_not_focused")
	rig.dock_hub.view = &"canoe"
	assert_true(rig.flow.request_boarding().ok)
	assert_false(rig.dock_hub.enabled)
	assert_eq(rig.flow.request_boarding().error, &"transition_in_progress")
	assert_eq(rig.runtime_parent.get_child_count(), 0)


func test_formal_attempt_and_result_reject_docking_before_alignment() -> void:
	for fishing_state in [&"fishing", &"result"]:
		var rig := _boarded_rig()
		if not rig.has("flow"):
			return
		rig.world.fishing_state = fishing_state
		rig.world.dock_allowed = false
		var body_before: Transform3D = rig.canoe.global_transform
		assert_eq(rig.flow.request_docking().error,
			&"formal_attempt_active")
		assert_eq(rig.world.can_dock_calls, 1)
		assert_eq(rig.flow.current_state(), &"sailing")
		assert_true(rig.canoe_controller.enabled)
		assert_eq(rig.canoe.global_transform, body_before)


func test_catch_survives_disembark_and_second_boarding() -> void:
	var rig := _boarded_rig()
	if not rig.has("flow"):
		return
	rig.world.catch_ready.emit({
		"fish_id": &"crucian_carp", "weight": 1.2, "sale_price": 1})
	var refreshes_before_return: int = rig.warehouse.refresh_count
	_return_to_dock(rig)
	assert_eq(rig.runtime_parent.get_child_count(), 0)
	assert_null(rig.session.active_world())
	assert_eq(rig.session.session_snapshot().inventory_fish.size(), 1)
	assert_eq(rig.warehouse.refresh_count, refreshes_before_return + 1)
	rig.dock_hub.view = &"canoe"
	assert_true(rig.flow.request_boarding().ok)
	assert_true(rig.flow.advance_virtual(1.0).ok)
	assert_eq(rig.session.session_snapshot().inventory_fish.size(), 1)
	assert_eq(rig.runtime_parent.get_child_count(), 1)


func test_second_boarding_uses_a_fresh_world_owner() -> void:
	var rig := _boarded_rig()
	if not rig.has("flow"):
		return
	var first_world_id: int = rig.session.active_world().get_instance_id()
	_return_to_dock(rig)
	rig.dock_hub.view = &"canoe"
	assert_true(rig.flow.request_boarding().ok)
	assert_true(rig.flow.advance_virtual(1.0).ok)
	assert_ne(rig.session.active_world().get_instance_id(), first_world_id)


func test_missing_scene_restores_canoe_focus_after_endpoint() -> void:
	var rig := _rig()
	if not rig.has("flow"):
		return
	rig.flow.fishing_world_scene = null
	var camera_start: Transform3D = rig.dock_camera.transform
	assert_true(rig.flow.request_boarding().ok)
	var failed: Dictionary = rig.flow.advance_virtual(1.0)
	assert_eq(failed.error, &"missing_fishing_world_scene")
	assert_eq(rig.flow.current_state(), &"dock")
	assert_eq(rig.dock_camera.transform, camera_start)
	assert_true(rig.dock_hub.enabled)
	assert_true(rig.dock_visual.visible)
	assert_false(rig.sailing_proxy.visible)
	assert_eq(rig.runtime_parent.get_child_count(), 0)


func test_invalid_relative_path_restores_once_and_reports_once() -> void:
	var rig := _rig()
	if not rig.has("flow"):
		return
	rig.flow.world_controller_relative_path = ^"Missing/WorldController"
	var camera_start: Transform3D = rig.dock_camera.transform
	for index in 2:
		assert_true(rig.flow.request_boarding().ok)
		var failed: Dictionary = rig.flow.advance_virtual(1.0)
		assert_eq(failed.error, &"invalid_world_controller_relative_path")
		assert_eq(rig.flow.current_state(), &"dock")
		assert_eq(rig.dock_camera.transform, camera_start)
	assert_eq(rig.flow.diagnostics(),
		PackedStringArray(["invalid_world_controller_relative_path"]))


func test_docking_failure_restores_sailing_control() -> void:
	var rig := _boarded_rig()
	if not rig.has("flow"):
		return
	rig.docking.unbind_runtime()
	var failed: Dictionary = rig.flow.request_docking()
	assert_eq(failed.error, &"runtime_not_bound")
	assert_eq(rig.world.can_dock_calls, 1)
	assert_eq(rig.flow.current_state(), &"sailing")
	assert_true(rig.canoe_controller.enabled)
	assert_eq(rig.dock_hub.return_requests, 0)


func test_return_without_catch_keeps_empty_session() -> void:
	var rig := _boarded_rig()
	if not rig.has("flow"):
		return
	_return_to_dock(rig)
	assert_eq(rig.session.session_snapshot().inventory_fish.size(), 0)
	assert_eq(rig.runtime_parent.get_child_count(), 0)


func test_duplicate_attach_and_refresh_do_not_duplicate_flow_catch() -> void:
	var rig := _boarded_rig()
	if not rig.has("flow"):
		return
	assert_true(rig.session.attach_world(rig.world).ok)
	assert_true(rig.session.attach_world(rig.world).ok)
	rig.world.catch_ready.emit({
		"fish_id": &"stream_trout", "weight": 1.1, "sale_price": 1})
	assert_true(rig.warehouse.refresh().ok)
	assert_true(rig.warehouse.refresh().ok)
	assert_eq(rig.session.session_snapshot().inventory_fish.size(), 1)
	assert_eq(rig.warehouse.bind_count, 1)


func test_exported_dependencies_and_relative_paths_warn_when_unwired() -> void:
	var script := _flow_script()
	if script == null:
		return
	var flow: Node = script.new()
	var warnings := "\n".join(flow._get_configuration_warnings())
	for property_name in [
		"dock_hub_path",
		"boarding_camera_controller_path",
		"dock_return_camera_controller_path",
		"dock_camera_path",
		"boarding_anchor_path",
		"dock_visual_root_path",
		"sailing_dock_proxy_path",
		"fishing_runtime_parent_path",
		"docking_controller_path",
		"session_coordinator_path",
		"warehouse_presenter_path",
		"shop_presenter_path",
		"fishing_world_scene",
		"world_controller_relative_path",
		"canoe_body_relative_path",
		"canoe_controller_relative_path",
		"fishing_camera_relative_path",
	]:
		assert_true(warnings.contains(property_name), property_name)
	flow.free()


func test_every_invalid_relative_path_warns_with_a_configured_scene() -> void:
	var script := _flow_script()
	if script == null:
		return
	var flow: Node = script.new()
	flow.fishing_world_scene = _pack_world()
	flow.world_controller_relative_path = ^"Missing/World"
	flow.canoe_body_relative_path = ^"Missing/Canoe"
	flow.canoe_controller_relative_path = ^"Missing/Controller"
	flow.fishing_camera_relative_path = ^"Missing/Camera"
	var warnings := "\n".join(flow._get_configuration_warnings())
	for property_name in [
		"world_controller_relative_path",
		"canoe_body_relative_path",
		"canoe_controller_relative_path",
		"fishing_camera_relative_path",
	]:
		assert_true(warnings.contains(property_name), property_name)
	flow.free()


func test_locked_boarding_camera_is_left_untouched() -> void:
	var rig := _rig()
	if not rig.has("flow"):
		return
	var unrelated_finish := Transform3D(
		Basis.IDENTITY, Vector3(-7.0, 3.0, 2.0))
	assert_true(rig.boarding_camera_controller.request_transition(
		unrelated_finish).ok)
	var camera_before: Transform3D = rig.dock_camera.transform
	assert_true(rig.boarding_camera_controller.is_interaction_locked())
	var rejected: Dictionary = rig.flow.request_boarding()
	assert_eq(rejected, {"ok": false, "error": &"transition_locked"})
	assert_eq(rig.flow.current_state(), &"dock")
	assert_true(rig.dock_hub.enabled)
	assert_eq(rig.dock_camera.transform, camera_before)
	assert_true(rig.boarding_camera_controller.is_interaction_locked())
	assert_eq(rig.runtime_parent.get_child_count(), 0)
	var remaining: Dictionary = \
		rig.boarding_camera_controller.advance_virtual(1.0)
	assert_true(remaining.get("completed", false))
	if remaining.get("completed", false):
		assert_eq(rig.dock_camera.transform, unrelated_finish)


func test_ordinary_dock_return_completion_cannot_complete_flow_state() -> void:
	var rig := _rig()
	if not rig.has("flow"):
		return
	assert_ne(rig.boarding_camera_controller,
		rig.dock_return_camera_controller)
	assert_true(rig.dock_hub.return_to_overview().ok)
	assert_true(
		rig.dock_return_camera_controller.advance_virtual(1.0).completed)
	assert_eq(rig.dock_hub.view, &"overview")
	assert_eq(rig.flow.current_state(), &"dock")
	assert_eq(rig.runtime_parent.get_child_count(), 0)
	assert_null(rig.session.active_world())


func test_automatic_flow_process_does_not_advance_dock_owned_return() -> void:
	var rig := _boarded_rig()
	if not rig.has("flow"):
		return
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_true(rig.flow.request_disembarking().ok)
	assert_true(rig.dock_return_camera_controller.is_interaction_locked())
	var calls_before: int = rig.dock_return_camera_controller.advance_calls
	rig.flow.process_automatically = true

	rig.flow._process(0.3)

	assert_eq(rig.dock_return_camera_controller.advance_calls, calls_before)
	assert_true(rig.dock_return_camera_controller.is_interaction_locked())
	assert_eq(rig.flow.current_state(), &"disembarking")


func test_failed_warehouse_bind_can_be_repaired_and_retried() -> void:
	var rig := _rig(null, {
		"ok": false, "error": &"warehouse_temporarily_unavailable"})
	if not rig.has("flow"):
		return
	assert_eq(rig.warehouse.bind_count, 1)
	var still_failed: Dictionary = rig.flow.request_boarding()
	assert_eq(still_failed, {
		"ok": false, "error": &"warehouse_temporarily_unavailable"})
	assert_eq(rig.flow.current_state(), &"dock")
	assert_eq(rig.warehouse.bind_count, 2)
	rig.warehouse.bind_result = {"ok": true}
	assert_true(rig.flow.request_boarding().ok)
	assert_eq(rig.flow.current_state(), &"boarding")
	assert_eq(rig.warehouse.bind_count, 3)


func test_contract_warnings_require_camera_lock_and_session_projection() -> void:
	var script := _flow_script()
	if script == null:
		return
	var root := Node.new()
	var camera := IncompleteCameraController.new()
	camera.name = "Camera"
	root.add_child(camera)
	var session := IncompleteSession.new()
	session.name = "Session"
	root.add_child(session)
	var flow: Node = script.new()
	flow.name = "Flow"
	flow.boarding_camera_controller_path = ^"../Camera"
	flow.dock_return_camera_controller_path = ^"../Camera"
	flow.session_coordinator_path = ^"../Session"
	root.add_child(flow)
	var warnings := "\n".join(flow._get_configuration_warnings())
	assert_true(warnings.contains("boarding_camera_controller_path"))
	assert_true(warnings.contains("dock_return_camera_controller_path"))
	assert_true(warnings.contains("session_coordinator_path"))
	root.free()


func test_detach_failure_keeps_aligned_docking_atomic_and_retryable() -> void:
	var session := ControllableSession.new()
	var rig := _boarded_rig(session)
	if not rig.has("flow"):
		return
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	var dock_camera_before: Transform3D = rig.dock_camera.transform
	session.detach_result = {"ok": false, "error": &"detach_failed"}
	var rejected: Dictionary = rig.flow.request_disembarking()
	assert_eq(rejected, {"ok": false, "error": &"detach_failed"})
	assert_eq(rig.flow.current_state(), &"docking")
	assert_eq(session.active_world(), rig.world)
	assert_eq(session.detach_calls, 1)
	assert_eq(rig.dock_hub.return_requests, 0)
	assert_eq(rig.dock_hub.view, &"canoe")
	assert_false(rig.dock_visual.visible)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.fishing_camera.current)
	assert_eq(rig.dock_camera.transform, dock_camera_before)
	session.detach_result = {"ok": true}
	assert_true(rig.flow.request_disembarking().ok)
	assert_null(session.active_world())
	assert_eq(session.detach_calls, 2)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_eq(session.detach_calls, 2)
	assert_eq(rig.flow.current_state(), &"dock")


func test_failed_return_request_reattaches_world_and_can_retry() -> void:
	var session := ControllableSession.new()
	var rig := _boarded_rig(session)
	if not rig.has("flow"):
		return
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	rig.dock_hub.return_result_override = {
		"ok": false, "error": &"return_transition_failed"}
	var rejected: Dictionary = rig.flow.request_disembarking()
	assert_eq(rejected, {
		"ok": false, "error": &"return_transition_failed"})
	assert_eq(rig.flow.current_state(), &"docking")
	assert_eq(session.detach_calls, 1)
	assert_eq(session.attach_calls, 2)
	assert_eq(session.active_world(), rig.world)
	assert_false(rig.dock_visual.visible)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.fishing_camera.current)
	rig.dock_hub.return_result_override = {}
	assert_true(rig.flow.request_disembarking().ok)
	assert_null(session.active_world())
	assert_eq(session.detach_calls, 2)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_eq(session.detach_calls, 2)
	assert_eq(rig.flow.current_state(), &"dock")


func test_disembarking_rejects_a_mismatched_active_world_atomically() -> void:
	var session := ControllableSession.new()
	var rig := _boarded_rig(session)
	if not rig.has("flow"):
		return
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	var unexpected_world := FakeWorldController.new()
	rig.root.add_child(unexpected_world)
	session.world = unexpected_world
	var dock_camera_before: Transform3D = rig.dock_camera.transform
	var rejected: Dictionary = rig.flow.request_disembarking()
	assert_eq(rejected, {
		"ok": false, "error": &"active_world_mismatch"})
	assert_eq(rig.flow.current_state(), &"docking")
	assert_eq(session.detach_calls, 0)
	assert_eq(rig.dock_hub.return_requests, 0)
	assert_false(rig.dock_visual.visible)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.fishing_camera.current)
	assert_eq(rig.dock_camera.transform, dock_camera_before)


func test_transition_failure_propagates_failed_reattach_until_recovery() -> void:
	var session := ControllableSession.new()
	var rig := _boarded_rig(session)
	if not rig.has("flow"):
		return
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_true(rig.flow.request_disembarking().ok)
	assert_null(session.active_world())
	assert_true(rig.dock_return_camera_controller.is_interaction_locked())
	assert_false(rig.boarding_camera_controller.is_interaction_locked())
	session.attach_result = {
		"ok": false, "error": &"reattach_temporarily_failed"}
	var failed: Dictionary = rig.flow.advance_virtual(-0.1)
	assert_eq(failed, {
		"ok": false, "error": &"reattach_temporarily_failed"})
	assert_eq(rig.flow.current_state(), &"disembarking")
	assert_null(session.active_world())
	assert_false(rig.dock_return_camera_controller.is_interaction_locked())
	assert_false(rig.boarding_camera_controller.is_interaction_locked())
	assert_false(rig.dock_visual.visible)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.fishing_camera.current)
	assert_eq(rig.flow.diagnostics(),
		PackedStringArray(["reattach_temporarily_failed"]))
	if failed.get("error", &"") != &"reattach_temporarily_failed" \
			or rig.flow.current_state() != &"disembarking":
		return

	session.attach_result = {"ok": true}
	var return_advances_before_recovery: int = \
		rig.dock_return_camera_controller.advance_calls
	rig.flow.process_automatically = true
	rig.flow._process(0.3)
	assert_eq(rig.dock_return_camera_controller.advance_calls,
		return_advances_before_recovery)
	assert_eq(rig.flow.current_state(), &"docking")
	assert_eq(session.active_world(), rig.world)
	assert_eq(rig.flow.diagnostics(),
		PackedStringArray(["reattach_temporarily_failed"]))
	assert_true(rig.flow.request_disembarking().ok)
	assert_null(session.active_world())
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_eq(rig.flow.current_state(), &"dock")


func test_sailing_dock_proxy_tracks_the_fishing_world_lifetime() -> void:
	var script := _flow_script()
	if script == null:
		return
	var probe: Node = script.new()
	var has_proxy_path := _has_property(probe, &"sailing_dock_proxy_path")
	probe.free()
	assert_true(has_proxy_path, "sailing_dock_proxy_path must exist")
	if not has_proxy_path:
		return
	var rig := _rig()
	assert_false(rig.sailing_proxy.visible)
	assert_true(rig.flow.request_boarding().ok)
	assert_true(rig.flow.advance_virtual(0.5).ok)
	assert_false(rig.sailing_proxy.visible)
	assert_true(rig.flow.advance_virtual(0.5).completed)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.flow.request_docking().ok)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.flow.request_disembarking().ok)
	assert_true(rig.sailing_proxy.visible)
	assert_true(rig.flow.advance_virtual(1.0).completed)
	assert_false(rig.sailing_proxy.visible)
