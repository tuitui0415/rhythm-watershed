@tool
class_name FishingSessionCoordinator
extends Node

const Store = preload("res://scripts/application/session_progress_store.gd")
const Shop = preload("res://scripts/application/shop_transaction_service.gd")
const Queries = preload("res://scripts/application/dock_strategy_queries.gd")

signal session_changed(snapshot: Dictionary)

@export_node_path("Node") var world_controller_path: NodePath
@export var strategy_catalog: Resource

var _world: Node
var _store: RefCounted
var _shop: RefCounted
var _reported_runtime_error := false


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var initialized := initialize_session()
	if not initialized.ok:
		_report_runtime_error_once()
		return
	if world_controller_path.is_empty():
		return
	var configured_world := get_node_or_null(world_controller_path)
	if configured_world == null or not attach_world(configured_world).ok:
		_report_runtime_error_once()


func resolve_references() -> bool:
	if not initialize_session().ok:
		return false
	if world_controller_path.is_empty():
		return true
	var configured_world := get_node_or_null(world_controller_path)
	if configured_world == null:
		return false
	return attach_world(configured_world).ok


func initialize_session() -> Dictionary:
	if strategy_catalog == null or not strategy_catalog.has_method(&"validate") \
			or not strategy_catalog.validate().get("ok", false):
		_store = null
		_shop = null
		return {"ok": false, "error": &"invalid_strategy_catalog"}
	if _store == null:
		_create_session()
	return {"ok": true}


func attach_world(world: Node) -> Dictionary:
	if _store == null:
		var initialized := initialize_session()
		if not initialized.ok:
			return initialized
	if world == null or not world.has_signal(&"catch_ready"):
		return {"ok": false, "error": &"invalid_world_controller"}
	if _world == world:
		return {"ok": true}
	if _world != null:
		detach_world(_world)
	_world = world
	var callback := Callable(self, "_on_catch_ready")
	if not _world.is_connected(&"catch_ready", callback):
		_world.connect(&"catch_ready", callback)
	return {"ok": true}


func detach_world(world: Node = null) -> Dictionary:
	if _world == null:
		return {"ok": true}
	if world != null and world != _world:
		return {"ok": false, "error": &"world_mismatch"}
	var callback := Callable(self, "_on_catch_ready")
	if _world.is_connected(&"catch_ready", callback):
		_world.disconnect(&"catch_ready", callback)
	_world = null
	return {"ok": true}


func active_world() -> Node:
	return _world


func reset_session_for_test() -> void:
	_store = null
	_shop = null
	initialize_session()


func session_snapshot() -> Dictionary:
	return _store.snapshot() if _store != null else {}


func sell_fish(catch_uid: int) -> Dictionary:
	if _shop == null:
		return {"ok": false, "error": &"session_not_ready"}
	var result: Dictionary = _shop.sell_fish(catch_uid)
	if result.get("ok", false):
		session_changed.emit(session_snapshot())
	return result


func buy_rod(rod_id: StringName) -> Dictionary:
	if _shop == null:
		return {"ok": false, "error": &"session_not_ready"}
	var result: Dictionary = _shop.buy_rod(rod_id)
	if result.get("ok", false):
		session_changed.emit(session_snapshot())
	return result


func map_entries() -> Dictionary:
	if _store == null:
		return {"ok": false, "error": &"session_not_ready"}
	var entries: Array[Dictionary] = []
	for environment in strategy_catalog.environments().values():
		var entry: Dictionary = Queries.common_fish(
			environment, session_snapshot().discovered_fish_ids)
		if not entry.get("ok", false):
			return entry
		entries.append(entry)
	return {"ok": true, "entries": entries}


func warehouse_entries() -> Dictionary:
	if _store == null:
		return {"ok": false, "error": &"session_not_ready"}
	return Queries.warehouse_entries(session_snapshot(), strategy_catalog.fish_catalog())


func shop_fish_entries() -> Dictionary:
	if _store == null:
		return {"ok": false, "error": &"session_not_ready"}
	return Queries.shop_fish_entries(session_snapshot())


func rod_entries() -> Dictionary:
	if _store == null:
		return {"ok": false, "error": &"session_not_ready"}
	return Queries.rod_entries(session_snapshot(), strategy_catalog.rods(),
		strategy_catalog.rod_prices())


func _create_session() -> void:
	_store = Store.new([&"steady"])
	_shop = Shop.new(_store, strategy_catalog.rod_prices())


func _on_catch_ready(result: Dictionary) -> void:
	if _store == null:
		return
	var accepted: Dictionary = _store.accept_catch(result)
	if accepted.get("ok", false):
		session_changed.emit(session_snapshot())


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not world_controller_path.is_empty():
		var world: Node = get_node_or_null(world_controller_path)
		if world == null or not world.has_signal(&"catch_ready"):
			warnings.append("Assign world_controller_path to a node exposing catch_ready.")
	if strategy_catalog == null or not strategy_catalog.has_method(&"validate"):
		warnings.append("Assign a valid FishingDemoStrategyCatalog resource.")
	elif not strategy_catalog.validate().get("ok", false):
		warnings.append("The strategy catalog must pass validate().")
	return warnings


func _report_runtime_error_once() -> void:
	if _reported_runtime_error:
		return
	_reported_runtime_error = true
	push_error("FishingSessionCoordinator: assign a catch_ready world controller and valid strategy catalog.")
