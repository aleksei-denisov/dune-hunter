class_name SteeringWheel
extends RefCounted
## A real steering wheel: it can be turned to the lock at any speed, and it has
## a mind of its own. The side force of the front tyres acts behind the steering
## axis (caster trail plus the tyre's own trail) and turns the wheels towards
## where the buggy is going. Let go in a slide and it countersteers by itself;
## let go in a bend and it comes back to the middle.
##
## The hands are a torque with a limit, so a hard landing on one wheel kicks.

const INERTIA := 6.0          # kg m^2 at the front wheels, steering wheel included
const DAMPING := 42.0         # Nms/rad
const FRICTION := 7.0         # Nm
const TYRE_TRAIL := 0.030     # m, fades out as the tyre slides
const GRIP := 4200.0          # Nm/rad, how firmly the hands hold the wanted angle
const HAND_TORQUE := 420.0    # Nm at the front wheels, about 28 Nm at the rim

var rate := 0.0               # rad/s
var aligning := 0.0           # Nm, what the tyres do to the wheel
var _target := 0.0
var _held := false


func reset() -> void:
	rate = 0.0
	_target = 0.0
	_held = false


## hands: -1 .. 1. keys = true: a pressed key keeps turning the wheel at hand
## speed, releasing it lets go. keys = false: a stick, its position is the
## wheel's position and the middle lets go. Returns the front wheel angle.
func update(car: BuggySim, hands: float, keys: bool, dt: float) -> float:
	var p := car.p
	var angle := car.steer
	aligning = 0.0
	for i in 2:
		var peak := p.tire_alpha_peak_front * car.peak[i]
		var tyre := TYRE_TRAIL * maxf(0.0, 1.0 - absf(car.alpha[i]) / (2.5 * peak))
		aligning -= car.fy_w[i] * (p.caster_trail + tyre)
	aligning = clampf(aligning, -900.0, 900.0)
	if car.vx < -0.5:
		aligning = -260.0 * angle     # backwards the trail would throw the wheel over: the driver holds it
	var torque := aligning
	var held := absf(hands) > 0.01
	if held:
		if not _held:
			_target = angle
		if keys:
			_target = move_toward(_target, hands * p.max_steer, p.hand_speed * dt)
		else:
			_target = move_toward(_target, hands * p.max_steer, p.hand_speed * 2.5 * dt)
		torque += clampf(GRIP * (_target - angle) - 260.0 * rate, -HAND_TORQUE, HAND_TORQUE)
	_held = held
	rate += torque / INERTIA * dt
	rate *= 1.0 / (1.0 + DAMPING / INERTIA * dt)
	rate = move_toward(rate, 0.0, FRICTION / INERTIA * dt)
	rate = clampf(rate, -p.steer_rate, p.steer_rate)
	angle += rate * dt
	if absf(angle) > p.max_steer:
		angle = signf(angle) * p.max_steer
		rate = 0.0
	return angle
