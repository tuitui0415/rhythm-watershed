extends GutTest

const PRESENTER_PATH := \
	"res://scripts/presentation/caught_fish_result_presenter_3d.gd"


class FakeModelHost extends Node3D:
	var presented: Array = []
	var reveal_calls := 0

	func present(fish_id: StringName, discovered: bool) -> Dictionary:
		presented = [fish_id, discovered]
		return {"ok": true}

	func play_reveal() -> void:
		reveal_calls += 1


func _presenter_script() -> Script:
	if not ResourceLoader.exists(PRESENTER_PATH):
		assert_true(false, "CaughtFishResultPresenter3D script must exist")
		return null
	return load(PRESENTER_PATH)


func _rig() -> Dictionary:
	var root := Node3D.new()
	var host := FakeModelHost.new()
	host.name = "ModelHost"
	root.add_child(host)
	var weight := Label3D.new()
	weight.name = "Weight"
	root.add_child(weight)
	var price := Label3D.new()
	price.name = "Price"
	root.add_child(price)
	var script := _presenter_script()
	if script == null:
		return {"root": root}
	var presenter: Node = script.new()
	presenter.name = "Presenter"
	root.add_child(presenter)
	presenter.model_host_path = NodePath("../ModelHost")
	presenter.weight_label_path = NodePath("../Weight")
	presenter.price_label_path = NodePath("../Price")
	return {"root": root, "presenter": presenter, "host": host,
		"weight": weight, "price": price}


func test_valid_catch_reveals_species_weight_and_price() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	var result: Dictionary = rig.presenter.present({
		"fish_id": &"snakehead",
		"weight": 3.276,
		"sale_price": 4,
	})
	assert_true(result.ok)
	assert_eq(rig.host.presented, [&"snakehead", true])
	assert_eq(rig.host.reveal_calls, 1)
	assert_eq(rig.weight.text, "3.28 kg")
	assert_eq(rig.price.text, "4 coin")
	rig.root.free()


func test_invalid_catch_does_not_replace_the_current_result() -> void:
	var rig := _rig()
	if not rig.has("presenter"):
		rig.root.free()
		return
	assert_true(rig.presenter.present({
		"fish_id": &"catfish", "weight": 1.5, "sale_price": 2}).ok)
	var before := {
		"presented": rig.host.presented.duplicate(),
		"weight": rig.weight.text,
		"price": rig.price.text,
		"reveal_calls": rig.host.reveal_calls,
	}
	assert_eq(rig.presenter.present({
		"fish_id": &"", "weight": 0.0, "sale_price": 0}),
		{"ok": false, "error": &"invalid_catch_result"})
	assert_eq(rig.host.presented, before.presented)
	assert_eq(rig.weight.text, before.weight)
	assert_eq(rig.price.text, before.price)
	assert_eq(rig.host.reveal_calls, before.reveal_calls)
	rig.root.free()


func test_configuration_warnings_require_all_three_targets() -> void:
	var script := _presenter_script()
	if script == null:
		return
	var presenter: Node = script.new()
	assert_eq(presenter._get_configuration_warnings(), PackedStringArray([
		"Assign model_host_path to a node exposing present() and play_reveal().",
		"Assign weight_label_path to a Label3D.",
		"Assign price_label_path to a Label3D.",
	]))
	presenter.free()
