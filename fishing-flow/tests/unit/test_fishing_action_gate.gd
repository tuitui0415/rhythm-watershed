extends GutTest

const Gate = preload("res://scripts/world/fishing_action_gate.gd")


func test_selection_press_and_release_are_both_consumed() -> void:
	var gate := Gate.new()
	assert_eq(gate.begin_selection(&"steady"), {"ok": true})
	assert_eq(gate.handle_edge(true), {
		"ok": true, "consumed": true, "kind": &"selection_press",
	})
	assert_eq(gate.handle_edge(false), {
		"ok": true, "consumed": true, "kind": &"selection_committed", "rod_id": &"steady",
	})
	gate.enter_count_in()
	assert_eq(gate.handle_edge(true).kind, &"ignored")


func test_flow_owner_forwards_press_and_release_but_result_ignores_them() -> void:
	var gate := Gate.new()
	gate.enter_flow()
	assert_eq(gate.handle_edge(true).kind, &"rhythm_press")
	assert_eq(gate.handle_edge(false).kind, &"rhythm_release")
	gate.enter_result()
	assert_eq(gate.handle_edge(true).kind, &"ignored")


func test_selection_rejects_empty_or_wrong_owner_and_commits_once() -> void:
	var gate := Gate.new()
	assert_eq(gate.begin_selection(&""), {"ok": false, "error": &"invalid_rod"})
	gate.enter_count_in()
	assert_eq(gate.begin_selection(&"steady"), {"ok": false, "error": &"input_owned"})
	gate.enter_sailing()
	assert_true(gate.begin_selection(&"steady").ok)
	assert_eq(gate.handle_edge(false).kind, &"ignored")
	assert_eq(gate.handle_edge(true).kind, &"selection_press")
	assert_eq(gate.handle_edge(false).kind, &"selection_committed")
	assert_eq(gate.handle_edge(false).kind, &"ignored")
