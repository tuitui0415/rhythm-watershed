extends GutTest

const Model = preload("res://scripts/presentation/fishing_tension_model.gd")


func test_equilibrium_direction_and_low_stamina_amplification() -> void:
	assert_almost_eq(Model.evaluate(1.0, 0.5, 0.0, 0.0, 0.2, 2.0).equilibrium,
		1.0 / 3.0, 0.0001)
	var fish_hit: Dictionary = Model.evaluate(0.8, 0.8, 0.0, -0.1, 0.2, 2.0)
	var player_hit: Dictionary = Model.evaluate(0.8, 0.8, -0.1, 0.0, 0.2, 2.0)
	assert_gt(fish_hit.impulse, 0.0)
	assert_lt(player_hit.impulse, 0.0)
	var late: Dictionary = Model.evaluate(0.1, 0.1, 0.0, -0.1, 0.2, 2.0)
	assert_gt(absf(late.impulse), absf(fish_hit.impulse))


func test_terminal_positions_are_exact_and_inputs_are_clamped() -> void:
	assert_eq(Model.evaluate(0.0, 0.4, 0.0, 0.0, 0.2, 2.0).equilibrium, -1.0)
	assert_eq(Model.evaluate(0.4, 0.0, 0.0, 0.0, 0.2, 2.0).equilibrium, 1.0)
	var clamped: Dictionary = Model.evaluate(3.0, -2.0, 0.0, -99.0, 100.0, 4.0)
	assert_eq(clamped.equilibrium, 1.0)
	assert_eq(clamped.impulse, 1.0)
