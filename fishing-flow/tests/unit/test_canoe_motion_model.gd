extends GutTest

const Model = preload("res://scripts/world/canoe_motion_model.gd")
const TUNING := {
	"forward_accel": 4.0,
	"reverse_accel": 2.0,
	"drag": 1.0,
	"max_forward_speed": 6.0,
	"max_reverse_speed": 2.0,
	"turn_speed": 1.5,
	"turn_speed_floor": 0.15,
}


func test_virtual_steps_accelerate_drag_and_turn() -> void:
	var forward: Dictionary = Model.step(0.0, 0.0, Vector2(0.0, 1.0), 0.5, TUNING)
	assert_almost_eq(forward.speed, 2.0, 0.0001)
	var turning: Dictionary = Model.step(forward.speed, 0.0, Vector2(1.0, 0.0), 0.5, TUNING)
	assert_gt(turning.heading, 0.0)
	var coast: Dictionary = Model.step(turning.speed, turning.heading, Vector2.ZERO, 0.5, TUNING)
	assert_lt(coast.speed, turning.speed)


func test_reverse_acceleration_clamps_to_configured_limit() -> void:
	var state := {"speed": 0.0, "heading": 0.0}
	for unused in 10:
		state = Model.step(state.speed, state.heading, Vector2(0.0, -1.0), 0.5, TUNING)
	assert_eq(state.speed, -2.0)


func test_stop_gate_uses_absolute_speed() -> void:
	assert_true(Model.is_stopped(0.04, 0.05))
	assert_true(Model.is_stopped(-0.04, 0.05))
	assert_false(Model.is_stopped(0.06, 0.05))
