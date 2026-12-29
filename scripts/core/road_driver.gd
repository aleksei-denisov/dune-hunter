class_name RoadDriver
extends RefCounted
## Follows one road: for tests and the self-check.

var field: WorldField
var axis := 0
var line := 0
var way := 1.0


func _init(world: WorldField, a: int, l: int, direction := 1.0) -> void:
	field = world
	axis = a
	line = l
	way = direction


func point(t: float) -> Vector2:
	var s := field.road_center(axis, line, t)
	return Vector2(t, s) if axis == 0 else Vector2(s, t)


## Heading of the road at t.
func heading(t: float) -> float:
	var d := (point(t + way * 3.0) - point(t)).normalized()
	return atan2(d.x, -d.y)


## Steering input -1 .. 1 towards a point ahead on the road.
func steer(car: BuggySim) -> float:
	var at := Vector2(car.world_x(), car.world_z())
	var t := at.x if axis == 0 else at.y
	var to := point(t + way * (7.0 + 0.75 * car.speed())) - at
	return clampf(wrapf(atan2(to.x, -to.y) - car.heading(), -PI, PI) * 3.0, -1.0, 1.0)


## Speed the bend ahead allows at `lateral` m/s^2.
func safe_speed(car: BuggySim, lateral := 5.0) -> float:
	var t := car.world_x() if axis == 0 else car.world_z()
	var best := 60.0
	for k in 6:
		var u := t + way * k * 14.0
		var turn := absf(wrapf(heading(u + way * 12.0) - heading(u), -PI, PI)) / 12.0
		best = minf(best, sqrt(lateral / maxf(turn, 1e-4)) + k * 2.5)
	return best
