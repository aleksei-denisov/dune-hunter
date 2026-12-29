class_name RoadDriver
extends RefCounted
## Follows roads and goes on over the junctions: for tests and the self-check.

var field: WorldField
var edge: RoadNet.Edge
var forward := true
var at := 0.0                 # m from the start of the edge
var ended := false            # at a dead end


func _init(world: WorldField, e: RoadNet.Edge, start := 0.0, direction := true) -> void:
	field = world
	edge = e
	at = start
	forward = direction


## A point `ahead` metres further on, over junctions too.
func point(ahead := 0.0) -> Vector2:
	var e := edge
	var f := forward
	var t := at + (ahead if f else -ahead)
	for k in 4:
		var over := t - e.length if f else -t
		if over <= 0.0:
			break
		var next := field.net.onward(e, f)
		if next == null:
			t = e.length if f else 0.0
			break
		f = next.from == (e.to if f else e.from)
		e = next
		t = over if f else e.length - over
	return e.point(t)


func heading(ahead := 0.0) -> float:
	var d := (point(ahead + 3.0) - point(ahead - 0.0)).normalized()
	return atan2(d.x, -d.y)


## Find the place on the road next to the buggy.
func locate(car: BuggySim) -> void:
	var here := Vector2(car.world_x(), car.world_z())
	var best := INF
	var base := at
	for k in range(-4, 17):
		var t := base + k * 1.5 * (1.0 if forward else -1.0)
		var d := edge.point(t).distance_to(here)
		if d < best:
			best = d
			at = t
	if (at >= edge.length) if forward else (at <= 0.0):
		var next := field.net.onward(edge, forward)
		if next == null:
			ended = true
			return
		forward = next.from == (edge.to if forward else edge.from)
		edge = next
		at = 0.0 if forward else edge.length


## Steering input -1 .. 1 towards a point ahead on the road.
func steer(car: BuggySim) -> float:
	locate(car)
	var to := point(7.0 + 0.6 * car.speed()) - Vector2(car.world_x(), car.world_z())
	return clampf(wrapf(atan2(to.x, -to.y) - car.heading(), -PI, PI) * 3.0, -1.0, 1.0)


## Speed the bends ahead allow at `lateral` m/s^2.
func safe_speed(_car: BuggySim, lateral := 5.0) -> float:
	var best := 60.0
	for k in 8:
		var u := k * 12.0
		var turn := absf(wrapf(heading(u + 10.0) - heading(u), -PI, PI)) / 10.0
		best = minf(best, sqrt(lateral / maxf(turn, 1e-4)) + k * 2.2)
	return best
