class_name HandSteer
extends RefCounted
## The driver's hands, from pixel-racing: turns an input of -1 (left) .. 1
## (right) into a front wheel angle.
##
## The input asks for a curve, not an angle: full lock is the tightest curve
## the tyres can hold at this speed. The wheels are aimed from where the front
## axle travels, so with the keys released the buggy runs straight, and in a
## slide the wheels turn into it, as a real steering wheel does when let go.

const TIGHTEST := 4.8           # m, turning radius at walking pace
const SLOW := 4.0               # m/s, below this the wheels simply point into the curve
const ASK := 1.35               # full lock asks for more than the tyres have, to provoke a slide
const YAW_GAIN := 0.10


static func angle(car: BuggySim, input: float) -> float:
	var p := car.p
	var v := Vector2(car.vx, car.vy).length()
	var plain := atan(p.wheelbase / TIGHTEST) * input
	if car.gear < 0 or car.vx < SLOW * 0.5:
		return plain
	if car.fz[0] + car.fz[1] < 200.0:
		# front wheels in the air: point them where the buggy is flying
		return clampf(atan2(car.vy, car.vx) + 0.25 * input, -p.max_steer, p.max_steer)
	var curve := input * minf(1.0 / TIGHTEST, ASK * p.tire_mu_front * (car.surfaces[0].grip + car.surfaces[1].grip) * 0.5 * BuggySim.G / (v * v))
	var peak := p.tire_alpha_peak_front * (car.peak[0] + car.peak[1]) * 0.55
	var force := p.mass * v * v * curve * p.b() / p.wheelbase
	var slip := clampf(force / car.front_cornering_stiffness() + YAW_GAIN * (v * curve - car.yaw_rate), -peak, peak)
	var travel := atan2(car.vy + p.a() * car.yaw_rate, maxf(car.vx, 1.0))
	return lerpf(plain, travel + slip, smoothstep(SLOW * 0.5, SLOW * 1.5, v))
