extends GutTest

const PRESENTER_PATH := "res://scripts/dock/warehouse_presenter.gd"
const FISH_IDS: Array[StringName] = [
	&"catfish", &"crucian_carp", &"snakehead", &"stream_trout",
]


class FakeSessionSource extends Node:
	signal session_changed(snapshot: Dictionary)

	var entries: Dictionary = {"ok": true, "entries": []}

	func warehouse_entries() -> Dictionary:
		return entries.duplicate(true)


class FakeModelHost extends Node3D:
	var presented: Array = []
	var present_calls := 0
	var reveal_calls := 0
	var result := {"ok": true}
	var fail_fish_id: StringName = &""
	var fail_discovered := false
	var fail_result: Dictionary = {}
	var queued_results: Array[Dictionary] = []

	func present(fish_id: StringName, discovered: bool) -> Dictionary:
		presented = [fish_id, discovered]
		present_calls += 1
		if not queued_results.is_empty():
			return queued_results.pop_front().duplicate(true)
		if not fail_result.is_empty() and fish_id == fail_fish_id \
				and discovered == fail_discovered:
			return fail_result.duplicate(true)
		return result.duplicate(true)

	func play_reveal() -> void:
		reveal_calls += 1


class FakeInfoDisplay extends Node3D:
	var record: Dictionary = {}
	var apply_calls := 0
	var result := {"ok": true}
	var fail_primary := ""
	var fail_result: Dictionary = {}
	var queued_results: Array[Dictionary] = []

	func apply_record(value: Dictionary) -> Dictionary:
		record = value.duplicate(true)
		apply_calls += 1
		if not queued_results.is_empty():
			return queued_results.pop_front().duplicate(true)
		if not fail_result.is_empty() \
				and value.get("primary", "") == fail_primary:
			return fail_result.duplicate(true)
		return result.duplicate(true)


func _presenter_script() -> Script:
	if not ResourceLoader.exists(PRESENTER_PATH):
		assert_true(false, "WarehousePresenter script must exist")
		return null
	return load(PRESENTER_PATH)


func _rig() -> Dictionary:
	var root := Node3D.new()
	var source := FakeSessionSource.new()
	source.name = "Source"
	root.add_child(source)
	var script := _presenter_script()
	if script == null:
		return {"root": root, "source": source}
	var presenter: Node = script.new()
	presenter.name = "Presenter"
	root.add_child(presenter)
	var slots: Array[Node3D] = []
	var hosts: Array[FakeModelHost] = []
	var displays: Array[FakeInfoDisplay] = []
	var slot_paths: Array[NodePath] = []
	var host_paths: Array[NodePath] = []
	var display_paths: Array[NodePath] = []
	for fish_id in FISH_IDS:
		var slot := Node3D.new()
		slot.name = "%sSlot" % String(fish_id)
		slot.scale = Vector3(1.2, 1.2, 1.2)
		root.add_child(slot)
		var host := FakeModelHost.new()
		host.name = "Host"
		slot.add_child(host)
		var display := FakeInfoDisplay.new()
		display.name = "Display"
		slot.add_child(display)
		slots.append(slot)
		hosts.append(host)
		displays.append(display)
		slot_paths.append(NodePath("../%s" % slot.name))
		host_paths.append(NodePath("../%s/Host" % slot.name))
		display_paths.append(NodePath("../%s/Display" % slot.name))
	presenter.fish_ids = FISH_IDS.duplicate()
	presenter.slot_root_paths = slot_paths
	presenter.model_host_paths = host_paths
	presenter.info_display_paths = display_paths
	presenter.zero_count_scale = 0.75
	return {"root": root, "source": source, "presenter": presenter,
		"slots": slots, "hosts": hosts, "displays": displays}


func _projection_state(rig: Dictionary) -> Array[Dictionary]:
	var state: Array[Dictionary] = []
	for index in rig.slots.size():
		state.append({
			"visible": rig.slots[index].visible,
			"scale": rig.slots[index].scale,
			"presented": rig.hosts[index].presented.duplicate(true),
			"record": rig.displays[index].record.duplicate(true),
		})
	return state


func test_empty_session_hides_every_slot() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": []}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	for slot in rig.slots:
		assert_false(slot.visible)
	rig.root.free()


func test_session_change_projects_model_count_and_preference_cards() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	assert_true(rig.presenter.bind_session(rig.source).ok)
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"snakehead",
		"count": 2,
		"preferred_cards": [&"double", &"triple"],
	}]}
	rig.source.session_changed.emit({})
	var index := FISH_IDS.find(&"snakehead")
	assert_true(rig.slots[index].visible)
	assert_eq(rig.hosts[index].presented, [&"snakehead", true])
	assert_eq(rig.displays[index].record.title, "Snakehead")
	assert_eq(rig.displays[index].record.primary, "×2")
	assert_eq(rig.displays[index].record.cards, [&"double", &"triple"])
	assert_eq(rig.hosts[index].reveal_calls, 1)
	rig.root.free()


func test_refresh_copies_source_entries_and_zero_count_uses_subdued_baseline_scale() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 0, "preferred_cards": [&"hold"],
	}]}
	var source_before: Dictionary = rig.source.entries.duplicate(true)
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_true(rig.presenter.refresh().ok)
	var index := FISH_IDS.find(&"catfish")
	assert_eq(rig.source.entries, source_before)
	assert_true(rig.slots[index].visible)
	assert_true(rig.slots[index].scale.is_equal_approx(Vector3(0.9, 0.9, 0.9)))
	rig.root.free()


func test_unknown_and_duplicate_entries_do_not_partially_replace_current_projection() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"snakehead", "count": 1, "preferred_cards": [&"tap"],
	}]}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	var snakehead_index := FISH_IDS.find(&"snakehead")
	var catfish_index := FISH_IDS.find(&"catfish")
	var displayed_before: Dictionary = rig.displays[snakehead_index].record.duplicate(true)
	rig.source.entries = {"ok": true, "entries": [
		{"fish_id": &"catfish", "count": 3, "preferred_cards": [&"hold"]},
		{"fish_id": &"unknown", "count": 1, "preferred_cards": [&"tap"]},
	]}
	assert_eq(rig.presenter.refresh(), {"ok": false, "error": &"unknown_fish_id"})
	assert_eq(rig.displays[snakehead_index].record, displayed_before)
	assert_false(rig.slots[catfish_index].visible)
	rig.source.entries = {"ok": true, "entries": [
		{"fish_id": &"catfish", "count": 3, "preferred_cards": [&"hold"]},
		{"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"]},
	]}
	assert_eq(rig.presenter.refresh(), {"ok": false, "error": &"duplicate_fish_id"})
	assert_eq(rig.displays[snakehead_index].record, displayed_before)
	assert_false(rig.slots[catfish_index].visible)
	rig.root.free()


func test_unknown_preference_card_preserves_the_entire_previous_projection() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 0, "preferred_cards": [&"hold"],
	}]}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	var before: Array[Dictionary] = _projection_state(rig)
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"snakehead", "count": 2, "preferred_cards": [&"unknown_card"],
	}]}
	assert_eq(rig.presenter.refresh(), {"ok": false, "error": &"unknown_card"})
	assert_eq(_projection_state(rig), before)
	rig.root.free()


func test_model_host_failure_restores_the_entire_stable_projection() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	assert_true(rig.presenter.bind_session(rig.source).ok)
	var before: Array[Dictionary] = _projection_state(rig)
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"],
	}]}
	var host: FakeModelHost = rig.hosts[FISH_IDS.find(&"catfish")]
	host.fail_fish_id = &"catfish"
	host.fail_discovered = true
	host.fail_result = {"ok": false, "error": &"host_failure"}
	assert_eq(rig.presenter.refresh(), {"ok": false, "error": &"host_failure"})
	assert_eq(_projection_state(rig), before)
	rig.root.free()


func test_display_failure_restores_the_entire_stable_projection() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"],
	}]}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	var before: Array[Dictionary] = _projection_state(rig)
	rig.source.entries.entries[0].count = 2
	var display: FakeInfoDisplay = rig.displays[FISH_IDS.find(&"catfish")]
	display.fail_primary = "×2"
	display.fail_result = {"ok": false, "error": &"display_failure"}
	assert_eq(rig.presenter.refresh(), {"ok": false, "error": &"display_failure"})
	assert_eq(_projection_state(rig), before)
	rig.root.free()


func test_clear_commits_an_empty_projection_that_failed_refresh_restores() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"],
	}]}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_true(rig.presenter.clear_warehouse().ok)
	var before: Array[Dictionary] = _projection_state(rig)
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"snakehead", "count": 2,
		"preferred_cards": [&"double", &"triple"],
	}]}
	var host: FakeModelHost = rig.hosts[FISH_IDS.find(&"snakehead")]
	host.fail_fish_id = &"snakehead"
	host.fail_discovered = true
	host.fail_result = {"ok": false, "error": &"host_failure"}
	assert_eq(rig.presenter.refresh(), {"ok": false, "error": &"host_failure"})
	assert_eq(_projection_state(rig), before)
	rig.root.free()


func test_failed_rollback_returns_an_explicit_error_with_both_causes() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"],
	}]}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	rig.source.entries.entries[0].count = 2
	var display: FakeInfoDisplay = rig.displays[FISH_IDS.find(&"catfish")]
	display.queued_results = [
		{"ok": false, "error": &"display_failure"},
		{"ok": false, "error": &"rollback_failure"},
	]
	assert_eq(rig.presenter.refresh(), {
		"ok": false,
		"error": &"warehouse_projection_rollback_failed",
		"cause": &"display_failure",
		"rollback_error": &"rollback_failure",
	})
	rig.root.free()


func test_repeated_bind_disconnects_old_source_and_connects_once() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	var next_source := FakeSessionSource.new()
	rig.root.add_child(next_source)
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"],
	}]}
	next_source.entries = {"ok": true, "entries": [{
		"fish_id": &"stream_trout", "count": 1, "preferred_cards": [&"rest"],
	}]}
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_true(rig.presenter.bind_session(next_source).ok)
	assert_true(rig.presenter.bind_session(next_source).ok)
	var trout_index := FISH_IDS.find(&"stream_trout")
	var calls_before: int = rig.displays[trout_index].apply_calls
	rig.source.session_changed.emit({})
	assert_eq(rig.displays[trout_index].apply_calls, calls_before)
	next_source.session_changed.emit({})
	assert_eq(rig.displays[trout_index].apply_calls, calls_before + 1)
	rig.root.free()


func test_clear_warehouse_hides_slots_without_changing_session_data() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	rig.source.entries = {"ok": true, "entries": [{
		"fish_id": &"catfish", "count": 1, "preferred_cards": [&"tap"],
	}]}
	var source_before: Dictionary = rig.source.entries.duplicate(true)
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_true(rig.slots[FISH_IDS.find(&"catfish")].visible)
	assert_true(rig.presenter.clear_warehouse().ok)
	for slot in rig.slots:
		assert_false(slot.visible)
	assert_eq(rig.source.entries, source_before)
	rig.root.free()


func test_configuration_warnings_name_missing_slot_host_and_display_paths() -> void:
	var script := _presenter_script()
	if script == null:
		return
	var presenter: Node = script.new()
	presenter.fish_ids = FISH_IDS.duplicate()
	var slot_paths: Array[NodePath] = [NodePath("MissingSlot")]
	var host_paths: Array[NodePath] = []
	var display_paths: Array[NodePath] = []
	presenter.slot_root_paths = slot_paths
	presenter.model_host_paths = host_paths
	presenter.info_display_paths = display_paths
	var warnings := "\n".join(presenter._get_configuration_warnings())
	assert_true(warnings.contains("slot_root_paths"))
	assert_true(warnings.contains("model_host_paths"))
	assert_true(warnings.contains("info_display_paths"))
	presenter.free()
