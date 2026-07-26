extends GutTest

const PRESENTER_PATH := "res://scripts/dock/dock_shop_presenter.gd"


class FakeSession extends Node:
	signal session_changed(snapshot: Dictionary)

	var fish: Array[Dictionary] = [
		{"catch_uid": 1, "fish_id": &"catfish",
			"weight": 2.5, "sale_price": 2},
		{"catch_uid": 2, "fish_id": &"crucian_carp",
			"weight": 1.1, "sale_price": 1},
	]
	var coins := 0
	var responsive_owned := false
	var sold_ids: Array[int] = []
	var purchase_requests: Array[StringName] = []

	func shop_fish_entries() -> Dictionary:
		return {"ok": true, "entries": fish.duplicate(true)}

	func rod_entries() -> Dictionary:
		return {"ok": true, "entries": [
			{"rod_id": &"responsive", "specialist_cards": [&"double", &"triple"],
				"damage_multiplier": 1.55, "price": 1,
				"owned": responsive_owned},
			{"rod_id": &"steady", "specialist_cards": [&"tap", &"hold"],
				"damage_multiplier": 1.35, "price": 0, "owned": true},
		]}

	func session_snapshot() -> Dictionary:
		return {"coins": coins}

	func sell_fish(catch_uid: int) -> Dictionary:
		for index in fish.size():
			if int(fish[index].catch_uid) != catch_uid:
				continue
			var sold: Dictionary = fish.pop_at(index)
			coins += int(sold.sale_price)
			sold_ids.append(catch_uid)
			session_changed.emit(session_snapshot())
			return {"ok": true, "value": sold, "coins": coins}
		return {"ok": false, "error": &"unknown_catch"}

	func buy_rod(rod_id: StringName) -> Dictionary:
		purchase_requests.append(rod_id)
		if rod_id != &"responsive":
			return {"ok": false, "error": &"already_owned"}
		if responsive_owned:
			return {"ok": false, "error": &"already_owned"}
		if coins < 1:
			return {"ok": false, "error": &"insufficient_coins"}
		coins -= 1
		responsive_owned = true
		session_changed.emit(session_snapshot())
		return {"ok": true, "rod_id": rod_id, "coins": coins}


class FakeFeedback extends Node:
	var successes := 0
	var failures := 0

	func play_success() -> bool:
		successes += 1
		return true

	func play_failure() -> bool:
		failures += 1
		return true


func _presenter_script() -> Script:
	if not ResourceLoader.exists(PRESENTER_PATH):
		assert_true(false, "DockShopPresenter script must exist")
		return null
	return load(PRESENTER_PATH)


func _rig() -> Dictionary:
	var root := Node3D.new()
	var records := Node3D.new()
	records.name = "Records"
	root.add_child(records)
	var till := Area3D.new()
	till.name = "Till"
	root.add_child(till)
	var responsive := Area3D.new()
	responsive.name = "Responsive"
	root.add_child(responsive)
	var steady := Area3D.new()
	steady.name = "Steady"
	root.add_child(steady)
	var coins := Label3D.new()
	coins.name = "Coins"
	root.add_child(coins)
	var responsive_label := Label3D.new()
	responsive_label.name = "ResponsiveLabel"
	root.add_child(responsive_label)
	var steady_label := Label3D.new()
	steady_label.name = "SteadyLabel"
	root.add_child(steady_label)
	var till_feedback := FakeFeedback.new()
	till_feedback.name = "TillFeedback"
	root.add_child(till_feedback)
	var rod_feedback := FakeFeedback.new()
	rod_feedback.name = "RodFeedback"
	root.add_child(rod_feedback)
	var source := FakeSession.new()
	source.name = "Session"
	root.add_child(source)
	var script := _presenter_script()
	if script == null:
		return {"root": root}
	var presenter: Node = script.new()
	presenter.name = "Presenter"
	root.add_child(presenter)
	presenter.fish_records_root_path = ^"../Records"
	presenter.till_area_path = ^"../Till"
	presenter.coins_label_path = ^"../Coins"
	presenter.rod_ids.assign([&"steady", &"responsive"])
	presenter.rod_area_paths.assign([^"../Steady", ^"../Responsive"])
	presenter.rod_label_paths.assign(
		[^"../SteadyLabel", ^"../ResponsiveLabel"])
	presenter.till_feedback_path = ^"../TillFeedback"
	presenter.rod_feedback_path = ^"../RodFeedback"
	return {"root": root, "presenter": presenter, "source": source,
		"records": records, "coins": coins,
		"responsive_label": responsive_label,
		"till_feedback": till_feedback, "rod_feedback": rod_feedback}


func test_select_then_till_sells_only_the_exact_fish_and_updates_coins() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_eq(rig.presenter.record_count(), 2)
	assert_eq(rig.coins.text, "0 coin")
	assert_true(rig.presenter.select_fish(2).ok)
	assert_eq(rig.source.fish.size(), 2)
	assert_true(rig.presenter.confirm_sale().ok)
	assert_eq(rig.source.sold_ids, [2])
	assert_eq(rig.presenter.record_count(), 1)
	assert_eq(rig.coins.text, "1 coin")
	assert_eq(rig.till_feedback.successes, 1)
	rig.root.free()


func test_purchase_rejects_no_funds_then_marks_responsive_owned() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_eq(rig.presenter.request_rod_purchase(&"responsive"),
		{"ok": false, "error": &"insufficient_coins"})
	assert_eq(rig.rod_feedback.failures, 1)
	assert_true(rig.presenter.select_fish(1).ok)
	assert_true(rig.presenter.confirm_sale().ok)
	assert_true(rig.presenter.request_rod_purchase(&"responsive").ok)
	assert_true(rig.source.responsive_owned)
	assert_true(rig.responsive_label.text.contains("Owned"))
	assert_eq(rig.coins.text, "1 coin")
	assert_eq(rig.rod_feedback.successes, 1)
	rig.root.free()


func test_invalid_selection_and_missing_confirmation_are_atomic() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	assert_true(rig.presenter.bind_session(rig.source).ok)
	assert_eq(rig.presenter.select_fish(99),
		{"ok": false, "error": &"unknown_catch"})
	assert_eq(rig.presenter.confirm_sale(),
		{"ok": false, "error": &"no_selected_fish"})
	assert_eq(rig.source.fish.size(), 2)
	assert_eq(rig.till_feedback.failures, 1)
	rig.root.free()
