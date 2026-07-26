class_name CanoeMotionModel
extends RefCounted

const REQUIRED_TUNING := [
	"forward_accel", "reverse_accel", "drag", "max_forward_speed",
	"max_reverse_speed", "turn_speed", "turn_speed_floor",
]


static func step(speed: float, heading: float, input_axis: Vector2,
		delta: float, tuning: Dictionary) -> Dictionary:
	for key in REQUIRED_TUNING:
		if not tuning.has(key):
			return {"ok": false, "error": &"invalid_tuning"}
	var step_delta := maxf(delta, 0.0)
	var throttle := clampf(input_axis.y, -1.0, 1.0)
	var next_speed := speed
	if throttle > 0.0:
		next_speed = move_toward(next_speed, float(tuning.max_forward_speed) * throttle,
			float(tuning.forward_accel) * step_delta)
	elif throttle < 0.0:
		next_speed = move_toward(next_speed, float(tuning.max_reverse_speed) * throttle,
			float(tuning.reverse_accel) * step_delta)
	else:
		next_speed = move_toward(next_speed, 0.0, float(tuning.drag) * step_delta)
	next_speed = clampf(next_speed, -absf(float(tuning.max_reverse_speed)),
		absf(float(tuning.max_forward_speed)))
	var speed_ratio := absf(next_speed) / maxf(absf(float(tuning.max_forward_speed)), 0.001)
	var authority := maxf(speed_ratio, maxf(float(tuning.turn_speed_floor), 0.0))
	var turn := clampf(input_axis.x, -1.0, 1.0)
	var next_heading := wrapf(heading + turn * float(tuning.turn_speed) * authority * step_delta, -PI, PI)
	return {"ok": true, "speed": next_speed, "heading": next_heading}


static func is_stopped(speed: float, threshold: float) -> bool:
	return absf(speed) <= maxf(threshold, 0.0)
