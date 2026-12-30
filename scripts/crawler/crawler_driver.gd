class_name CrawlerDriver
extends RefCounted
## Follows the winter road by itself, for the tests and the pictures. Uses the winch when stuck.

var sim: CrawlerSim
var map: BogMap
var at := 0.0                 # how far along the road
var off := 0.0
var _stuck := 0.0
var _winched := 0.0
var _back := 0.0


func _init(car: CrawlerSim, on: BogMap, from := 0.0) -> void:
	sim = car
	map = on
	at = from


func drive(dt: float) -> void:
	var n := map.road.size()
	var p := Vector2(sim.pos.x, sim.pos.z)
	while at < n - 1:
		var q := map.road[int(at) % n]
		var next := map.road[(int(at) + 1) % n]
		if p.distance_squared_to(Vector2(next.x, next.z)) < p.distance_squared_to(Vector2(q.x, q.z)):
			at += 1.0
		else:
			break
	var aim := map.road[(int(at) + 4) % n]
	off = Vector2(map.road[int(at) % n].x, map.road[int(at) % n].z).distance_to(p)
	var want := atan2(aim.x - p.x, -(aim.z - p.y))
	var err := wrapf(want - sim.heading(), -PI, PI)
	var down := -sim.lean().x
	var fast := 5.5 if absf(err) < 0.2 else 2.5
	if down > 0.12:
		fast = 3.0
	var gas := clampf((fast - sim.vx) * 1.2, 0.0, 1.0)
	var stop := clampf((sim.vx - fast - 0.8) * 0.5, 0.0, 1.0)
	var steer := clampf(err * 2.6, -1.0, 1.0)
	if absf(steer) < 0.10:
		steer = 0.0
	if sim.vx < 0.25 and not sim.tied():
		_stuck += dt
	else:
		_stuck = maxf(_stuck - dt * 2.0, 0.0)
	if _stuck > 4.0 and sim.trees and _back <= 0.0:
		var ahead := Vector3(aim.x - p.x, 0, aim.z - p.y)
		var tree := sim.trees.anchor(sim.bow(), ahead, CrawlerSim.WINCH_LONG)
		_stuck = 0.0
		if tree and _winched <= 0.0:
			sim.tie(Vector3(tree.x, tree.y + 0.7, tree.z))
			sim.reeling = true
			_winched = 14.0
		else:
			_back = 2.5
			_winched = 0.0
	if sim.tied():
		_winched -= dt
		if _winched <= 0.0 or sim.bow().distance_to(sim.hook) < 4.0 or sim.vx > 1.6:
			sim.loose()
			_winched = 0.0
	if _back > 0.0:
		_back -= dt
		if sim.gear > 0:
			sim.set_gear(-1)
		sim.step(dt, 0.8, 0.0, 0.0, 0.0)
		if _back <= 0.0:
			sim.set_gear(1)
		return
	if sim.gear < 0:
		sim.set_gear(1)
	sim.step(dt, gas, stop, maxf(-steer, 0.0), maxf(steer, 0.0))
