extends SceneTree
## The endless world. Groups: field | roads | surfaces | highway | tour | tiles | climb | wet | summit1..3
##   godot --headless --path . --script res://tests/world_tests.gd -- roads

const DT := 1.0 / 120.0
var failures := 0


## Level ground of one kind.
class Flat extends Ground:
	var kind: Surface
	var pool := 0.0
	func surface(_x: float, _z: float, _h: float, _up: float, out: Surface) -> void:
		WorldField._become(out, kind)
		out.pool = pool
		out.soak(wet)


## Level, then one even slope up along -Z.
class Slope extends Flat:
	var rise := 0.0
	func height(_x: float, z: float) -> float:
		return -z * rise
	func normal(_x: float, _z: float, _e := 0.3) -> Vector3:
		return Vector3(0, 1, rise).normalized()


func _init() -> void:
	var groups := {"field": _field, "roads": _roads, "surfaces": _surfaces, "highway": _highway, "tour": _tour, "tiles": _tiles, "climb": _climb, "wet": _wet, "gullies": _gullies, "summit1": _summit.bind(1), "summit2": _summit.bind(2), "summit3": _summit.bind(3)}
	var asked := OS.get_cmdline_user_args()
	for name in groups:
		if asked.is_empty() or name in asked:
			groups[name].call()
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func check(ok: bool, msg: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", msg])
	if not ok:
		failures += 1


func new_car(g: Ground) -> BuggySim:
	return BuggySim.new(BuggyParams.load_json("res://data/vehicles/buggy.json"), g)


## All wheels driven, everything locked, the best tyres of the setup window.
func climber(g: Ground) -> BuggySim:
	var s := new_car(g)
	s.p.drivetrain = "AWD"
	s.p.front_diff = "locked"
	s.p.center_diff = "locked"
	s.p.rear_diff = "locked"
	s.p.tire_mu_front = 1.3
	s.p.tire_mu_rear = 1.3
	s.p.final_drive = 5.6
	s.rebuild()
	return s


## Does it pull away on this slope from a standstill?
func climbs(kind: Surface, degrees: float, best: bool, wet := 0.0) -> bool:
	var g := Slope.new()
	g.wet = wet
	g.kind = kind
	g.rise = tan(deg_to_rad(degrees))
	var s := climber(g) if best else new_car(g)
	if not best:
		s.p.drivetrain = "AWD"
		s.rebuild()
	s.place(0, 0, 0, 0.05)
	for i in 40:
		s.step(DT, 0, 1, 0)
	var from := s.pos.z
	for i in 480:
		s.step(DT, 1, 0, 0)
	return from - s.pos.z > 7.0 and s.vx > 1.5 and s.basis.y.y > 0.5


func _gullies() -> void:
	var f := WorldField.new()
	var heart := f.find_region(WorldField.MOUNTAINS, 0, 0)
	var slopes := 0
	var cut := 0
	var deep := 0.0
	var down := 0.0
	var crest := 0.0
	var step := 0.0
	for i in 4000:
		var x := heart.x + (i % 63) * 13.0 - 400.0
		var z := heart.y + (i / 63) * 13.0 - 400.0
		var ridge := f._crest(x, z)
		var g := f.gullies(x, z, ridge, 1.0)
		deep = maxf(deep, g)
		step = maxf(step, absf(f.gullies(x + 0.1, z, f._crest(x + 0.1, z), 1.0) - g))
		var e := Vector2(f._crest(x + 5.0, z) - ridge, f._crest(x, z + 5.0) - ridge) / 5.0
		if 520.0 * ridge * e.length() < 0.16:
			crest = maxf(crest, g)
		elif 520.0 * ridge * e.length() > 0.5:
			slopes += 1
			# across the slope it goes up and down, straight down it hardly changes
			var way := e.normalized() * 4.0
			var side := way.orthogonal()
			var there := x + side.x
			var over := z + side.y
			cut += int(absf(f.gullies(there, over, f._crest(there, over), 1.0) - g) > 0.25)
			there = x + way.x
			over = z + way.y
			down += absf(f.gullies(there, over, f._crest(there, over), 1.0) - g)
	check(deep > 2.0 and deep < 4.0, "gullies up to %.1f m deep" % deep)
	check(cut > slopes * 0.5, "a slope is full of them (%d of %d places)" % [cut, slopes])
	check(down / slopes < 0.30, "they run straight down (%.2f m in 4 m)" % (down / slopes))
	check(crest == 0.0, "none on the crests and in the valleys")
	check(step < 0.12, "no steps in them (%.0f mm in 10 cm)" % (step * 1000.0))


func _climb() -> void:
	print("Uphill from a standstill")
	check(climbs(WorldField.SNOW, 24.0, true), "the best setup climbs 24 degrees of snow")
	check(climbs(WorldField.SNOW, 14.0, false), "the factory buggy with all wheels driven climbs 14 degrees of snow")
	check(not climbs(WorldField.SNOW, 36.0, true), "36 degrees of snow are too much for anyone")
	check(climbs(WorldField.ROCK, 34.0, true), "bare rock holds far better: 34 degrees")
	check(climbs(WorldField.SAND_FIRM, 30.0, true), "firm sand: 30 degrees")


## Looks for a way to a summit and drives it. Not every summit is this easy: the
## one of seed 6 has a traverse of 31 degrees where the simple driver slides off.
func _summit(peak: int) -> void:
	print("Up to a summit")
	var f := WorldField.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6 + peak
	var top := f.find_region(WorldField.MOUNTAINS, rng.randf_range(-9000, 9000), rng.randf_range(-9000, 9000))
	for k in 2000:
		var q := top + Vector2(rng.randfn(), rng.randfn()) * (200.0 if k < 700 else 15.0)
		if f.height(q.x, q.y) > f.height(top.x, top.y):
			top = q
	const N := 121
	const M := 8.0
	var ground := PackedFloat32Array()
	var corner := top - Vector2(N / 2, N / 2) * M
	for z in N:
		for x in N:
			ground.append(f.height(corner.x + x * M, corner.y + z * M))
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(1, 1, N - 2, N - 2)
	grid.update()
	var steep := {}
	var low := Vector2i(1, 1)
	for z in range(1, N - 1):
		for x in range(1, N - 1):
			var i := z * N + x
			var slope := rad_to_deg(atan(Vector2(ground[i + 1] - ground[i - 1], ground[i + N] - ground[i - N]).length() / (2.0 * M)))
			steep[Vector2i(x, z)] = slope
			grid.set_point_weight_scale(Vector2i(x, z), 1.0 + pow(slope / 11.0, 6.0))
			if (x == 1 or z == 1 or x == N - 2 or z == N - 2) and ground[i] < ground[low.y * N + low.x]:
				low = Vector2i(x, z)
	var path := grid.get_id_path(low, Vector2i(N / 2, N / 2))
	var s := climber(f)
	# from well below the snow line
	var first := 0
	for i in path.size() - 4:
		if ground[path[i].y * N + path[i].x] < 80.0 and steep[path[i]] < 10.0:
			first = i
	var at := corner + Vector2(path[first]) * M
	var to := corner + Vector2(path[first + 3]) * M
	s.place(at.x, at.y, atan2(to.x - at.x, at.y - to.y), 0.1)
	var next := first + 1
	var time := 0.0
	var snow := 0.0
	var here := at
	while time < 200.0 and here.distance_to(top) > 9.0 and s.basis.y.y > 0.2:
		here = Vector2(s.world_x(), s.world_z())
		for i in range(next, mini(next + 12, path.size())):
			if here.distance_to(corner + Vector2(path[i]) * M) < 13.0:
				next = mini(i + 1, path.size() - 1)
		to = corner + Vector2(path[next]) * M - here
		var turn := wrapf(atan2(to.x, -to.y) - s.heading(), -PI, PI)
		s.step(DT, clampf((9.0 - s.vx) * 0.6, 0.0, 1.0), 0.4 if s.vx > 12.0 else 0.0, HandSteer.angle(s, clampf(turn * 2.0, -1, 1)))
		if s.surfaces[2].name == WorldField.SNOW.name:
			snow += s.speed() * DT
		if maxf(absf(s.pos.x), absf(s.pos.z)) > 512.0:
			s.rebase(roundf(s.pos.x / 512.0) * 512.0, roundf(s.pos.z / 512.0) * 512.0)
		time += DT
	check(here.distance_to(top) <= 9.0, "summit %d: %.0f m up to %.0f m in %.0f s, %.0f m of it on snow (%.0f m left)" % [peak, f.height(top.x, top.y) - f.height(at.x, at.y), f.height(top.x, top.y), time, snow, here.distance_to(top)])


func _field() -> void:
	print("World function")
	var a := WorldField.new()
	var b := WorldField.new()
	var other := WorldField.new(8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := [0, 0, 0, 0, 0, 0]
	var same := true
	var differs := 0
	var sums := true
	var pts := PackedVector2Array()
	for i in 3000:
		pts.append(Vector2(rng.randf_range(-40000, 40000), rng.randf_range(-40000, 40000)))
	var before := PackedFloat64Array()
	for q in pts:
		before.append(a.height(q.x, q.y))
	# the other copy is asked in the opposite order
	for i in range(pts.size() - 1, -1, -1):
		var q := pts[i]
		same = same and b.height(q.x, q.y) == before[i]
		differs += int(absf(other.height(q.x, q.y) - before[i]) > 0.5)
		var w := a.regions(q.x, q.y)
		var sum := 0.0
		for v in w:
			sum += v
		sums = sums and absf(sum - 1.0) < 1e-9
		seen[a.region_at(q.x, q.y)] += 1
	check(same, "the same place is the same whatever the order it is asked in")
	check(differs > 2000, "another seed is another world")
	check(sums, "shares of the regions sum to 1")
	check(seen.min() > 90, "all six regions are common: %s of 3000" % [seen])
	var jump := 0.0
	for q in pts:
		jump = maxf(jump, absf(a.bare_height(q.x + 0.02, q.y) - a.bare_height(q.x, q.y)))
		jump = maxf(jump, absf(a.bare_height(q.x, q.y + 0.02) - a.bare_height(q.x, q.y)))
	check(jump < 0.08, "no steps in the ground (%.3f m over 2 cm at most)" % jump)
	# cell borders of roads, craters, profiles: walk over them in small steps
	var worst := 0.0
	for start in [Vector2(700, 0), Vector2(0, 700), Vector2(900, 333), Vector2(512, 40), Vector2(2100, -1400)]:
		for k in 1200:
			var x: float = start.x - 6.0 + k * 0.01
			worst = maxf(worst, absf(a.bare_height(x + 0.01, start.y) - a.bare_height(x, start.y)))
			worst = maxf(worst, absf(a.bare_height(start.x, start.y - 6.0 + k * 0.01 + 0.01) - a.bare_height(start.x, start.y - 6.0 + k * 0.01)))
	check(worst < 0.05, "no seams at cell borders (%.3f m over 1 cm)" % worst)
	# many threads at once get what one thread gets
	var out := PackedFloat64Array()
	out.resize(pts.size())
	var c := WorldField.new()
	var res := [out]
	var job := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var h := c.height(pts[i].x, pts[i].y)
		if h != before[i]:
			res.append(i), pts.size())
	WorkerThreadPool.wait_for_group_task_completion(job)
	check(res.size() == 1, "worker threads agree with the main thread")
	for kind: int in 6:
		var at := a.find_region(kind, 0, 0)
		check(a.regions(at.x, at.y)[kind] > 0.9, "%s: nearest %.1f km away" % [WorldField.NAMES[kind], at.length() / 1000.0])


func _roads() -> void:
	print("Roads")
	var f := WorldField.new()
	var all := f.net.around(0, 0, 9)
	var kinds := [0, 0, 0]
	var ways := {}
	var metres := 0.0
	var tight := INF
	var headings := [0, 0, 0, 0, 0, 0]
	for e: RoadNet.Edge in all:
		kinds[e.kind] += 1
		metres += e.length
		for w in e.ways:
			ways[w] = ways.get(w, 0) + 1
		for i in e.pts.size() - 1:
			tight = minf(tight, e.step / maxf(absf(e.dirs[i].angle_to(e.dirs[i + 1])), 1e-6))
			headings[int(fposmod(e.dirs[i].angle(), PI) / PI * 5.999)] += 1
	var steps := 0
	for n in headings:
		steps += n
	var area := pow(19 * RoadNet.CELL / 1000.0, 2.0)
	check(kinds[1] > 60 and kinds[2] > 60, "%d dirt, %d asphalt, %.1f km of road per km2" % [kinds[1], kinds[2], metres / 1000.0 / area])
	check(headings.min() > steps / 6 * 0.6 and headings.max() < steps / 6 * 1.5, "no grid: they run in all directions alike %s" % [headings])
	check(ways.get(3, 0) > 30 and ways.get(1, 0) > 3, "roads at their ends meet by %s" % [ways])
	check(tight > 30.0, "the tightest bend has a radius of %.0f m" % tight)
	# another copy, asked from the far end, gives the same roads
	var g := WorldField.new()
	var same := true
	for i in range(all.size() - 1, -1, -7):
		var e := g.net.edge(all[i].to, all[i].from)
		same = same and e.pts == all[i].pts and e.kind == all[i].kind
	check(same, "the net does not depend on the order of asking")
	var steep := 0.0
	var off := 0.0
	var tilt := 0.0
	var wrong := 0
	var grades := []
	for e: RoadNet.Edge in all.slice(0, 90):
		var t := 40.0
		while t < e.length - 40.0:
			var grade := absf(f.road_height(e, t + 2.0) - f.road_height(e, t - 2.0)) / 4.0
			grades.append(grade)
			steep = maxf(steep, grade)
			var at := e.point(t)
			var r := f.roads(at.x, at.y)
			var k := r.edges.find(e)
			if k < 0 or r.dist[k] > 0.3 or absf(r.along[k] - t) > 0.6:
				wrong += 1
			elif r.edges.size() == 1:
				off = maxf(off, absf(f.bare_height(at.x, at.y) - f.road_height(e, t)))
				var side := (e.point(t + 1.0) - e.point(t - 1.0)).normalized().orthogonal() * 3.0
				tilt = maxf(tilt, absf(f.bare_height(at.x + side.x, at.y + side.y) - f.bare_height(at.x - side.x, at.y - side.y)) / 6.0)
			t += 47.0
	grades.sort()
	check(wrong == 0, "every point of a road is found on it")
	check(grades[grades.size() / 2] < 0.06 and steep < 0.42, "slope along the road: usually %.0f%%, at most %.0f%%" % [grades[grades.size() / 2] * 100, steep * 100])
	check(off < 0.02, "the ground follows the road (%.3f m)" % off)
	check(tilt < 0.05, "and lies level across it (%.1f%% at most)" % (tilt * 100))
	# junctions
	var worst := 0.0
	var met := 0
	for e: RoadNet.Edge in all.slice(0, 60):
		for k in f.net.links(e.from):
			var o := f.net.edge(e.from, k)
			met += 1
			worst = maxf(worst, absf(f.road_height(e, 0.0) - f.road_height(o, 0.0 if o.from == e.from else o.length)))
	check(met > 60 and worst < 0.02, "%d pairs of roads meet at one height (%.3f m apart at most)" % [met, worst])
	# no steps when walking across bends, joints and junctions
	var jump := 0.0
	for e: RoadNet.Edge in all.slice(0, 40):
		for t: float in [0.0, 8.0, e.length * 0.4]:
			var c := e.point(t)
			for k in 60:
				var a := Vector2.from_angle(k * 0.7) * (k * 0.9)
				var q := c + a
				var u := Vector2.from_angle(k * 1.9) * 0.02
				jump = maxf(jump, absf(f.bare_height(q.x + u.x, q.y + u.y) - f.bare_height(q.x, q.y)))
	check(jump < 0.06, "no steps beside the roads (%.3f m over 2 cm)" % jump)


func _launch_and_stop(kind: Surface) -> Array:
	var g := Flat.new()
	g.kind = kind
	var s := new_car(g)
	s.place(0, 0, 0)
	for i in 60:
		s.step(DT, 0, 0, 0)
	var t := 0.0
	while s.vx < 50.0 / 3.6 and t < 20.0:
		s.step(DT, 1, 0, 0)
		t += DT
	s.roll_at(20.0)
	var from := s.pos.z
	var guard := 0
	while s.speed() > 0.4 and guard < 2400:
		s.step(DT, 0, 1, 0)
		guard += 1
	var stop := from - s.pos.z
	# coasting
	s.place(0, 0, 0)
	for i in 60:
		s.step(DT, 0, 0, 0)
	s.roll_at(15.0)
	for i in 360:
		s.step(DT, 0, 0, 0)
	return [t, stop, 15.0 - s.vx]


func _surfaces() -> void:
	print("Surfaces under the wheels")
	var r := {}
	for k in ["TARMAC", "CLAY", "GRAVEL", "SAND_FIRM", "SCREE", "SNOW", "ROCK", "GRASS"]:
		var kind: Surface = WorldField[k]
		r[k] = _launch_and_stop(kind)
		print("        %-14s 0-50 km/h %.1f s, stops from 72 km/h in %.0f m, loses %.1f m/s in 3 s of coasting" % [kind.name, r[k][0], r[k][1], r[k][2]])
	check(r.TARMAC[1] < r.GRAVEL[1] and r.GRAVEL[1] < r.SCREE[1] and r.SCREE[1] < r.SNOW[1], "braking: asphalt, gravel, scree, snow, in this order")
	check(r.TARMAC[1] < 25.0 and r.SNOW[1] > 1.4 * r.TARMAC[1], "snow needs far more room than asphalt")
	check(r.SNOW[0] > r.TARMAC[0], "and pulls away slower")
	check(r.TARMAC[2] < r.SAND_FIRM[2], "asphalt rolls easier than sand")
	var f := WorldField.new()
	var s := Surface.new()
	for want in [WorldField.DIRT, WorldField.ASPHALT]:
		var e: RoadNet.Edge = f.find_road(0, 0, want)[0]
		var good := 0
		for k in 100:
			var q := e.point((k + 0.5) / 100.0 * e.length)
			f.surface(q.x, q.y, f.height(q.x, q.y), 1.0, s)
			good += int(s.name == (WorldField.TARMAC.name if want == WorldField.ASPHALT else WorldField.DIRT_ROAD.name))
		check(good > 60, "wheels on the %s feel it (%d%% of the way, the rest is under blown sand or at junctions)" % ["asphalt" if want == 2 else "dirt road", good])
	var at := f.find_region(WorldField.LAKE, 0, 0)
	f.surface(at.x, at.y, f.height(at.x, at.y), 1.0, s)
	check(s.soft < 0.05 and s.crack > 0.0, "a dry lake is hard and cracked (%s)" % s.name)


## Metres to stop from this speed.
func _stop_from(kind: Surface, v: float, wet: float) -> float:
	var g := Flat.new()
	g.kind = kind
	g.wet = wet
	var s := new_car(g)
	s.place(0, 0, 0)
	for i in 60:
		s.step(DT, 0, 0, 0)
	s.roll_at(v)
	var from := s.pos.z
	for i in 2400:
		s.step(DT, 0, 1, 0)
		if s.speed() < 0.4:
			break
	return from - s.pos.z


## What rain does to the ground under the wheels.
func _wet() -> void:
	print("Rain")
	var more := {}
	for k in ["TARMAC", "DIRT_ROAD", "CLAY", "GRAVEL", "SAND_FIRM"]:
		var kind: Surface = WorldField[k]
		var dry := _stop_from(kind, 20.0, 0.0)
		var wet := _stop_from(kind, 20.0, 1.0)
		more[k] = wet / dry
		print("        %-14s stops from 72 km/h in %.0f m dry and %.0f m wet" % [kind.name, dry, wet])
	check(more.TARMAC > 1.2 and more.TARMAC < 1.6, "a wet road is slippery")
	check(more.CLAY > more.DIRT_ROAD and more.DIRT_ROAD > more.GRAVEL and more.GRAVEL < 1.2, "clay turns into grease, gravel hardly cares")
	check(more.SAND_FIRM < 1.05, "wet sand holds as well as dry")
	check(_stop_from(WorldField.TARMAC, 33.0, 1.0) / _stop_from(WorldField.TARMAC, 33.0, 0.0) > more.TARMAC, "the faster, the more the film of water costs")
	var loose := Surface.new()
	WorldField._become(loose, WorldField.SAND_FIRM)
	loose.soft = 0.9
	check(not climbs(loose, 18.0, false) and climbs(loose, 18.0, false, 1.0), "rain packs loose sand: it climbs what it could not when dry")
	var g := Flat.new()
	g.kind = WorldField.TARMAC
	g.wet = 1.0
	g.pool = 1.0
	var s := new_car(g)
	s.place(0, 0, 0)
	for i in 60:
		s.step(DT, 0, 0, 0)
	s.roll_at(25.0)
	s.step(DT, 0, 0, 0)
	var fast := s._afloat[0]
	s.roll_at(6.0)
	s.step(DT, 0, 0, 0)
	check(fast > 0.6 and s._afloat[0] < 0.01, "at 90 km/h it floats on a puddle, at 20 it does not")
	var f := WorldField.new()
	var at := f.find_region(WorldField.LAKE, 0, 0)
	var sand := f.find_region(WorldField.DUNES, 0, 0)
	var here := Surface.new()
	var count := [0, 0, 0]
	for i in 900:
		var d := Vector2(i % 30, i / 30) * 3.1
		for k in 3:
			f.wet = 0.0 if k == 0 else 1.0
			var q: Vector2 = (sand if k == 2 else at) + d
			f.surface(q.x, q.y, f.height(q.x, q.y), f.normal(q.x, q.y).y, here)
			count[k] += int(here.pool > 0.5)
	check(count[0] == 0 and count[1] > 20 and count[1] < 400 and count[2] == 0, "puddles stand on the lake bed in the rain (%d%%), none when dry and none in the dunes" % (count[1] / 9))
	var found := f.find_road(0, 0, WorldField.ASPHALT, -1)
	var road := RoadDriver.new(f, found[0], found[1])
	var c := new_car(f)
	var p := road.point()
	c.place(p.x, p.y, road.heading())
	var away := 0.0
	for i in int(40.0 / DT):
		var limit := 0.0 if road.ended else minf(22.0, road.safe_speed(c, 2.6))
		c.step(DT, 0.6 if c.vx < limit else 0.0, 0.5 if c.vx > limit + 2.0 else 0.0, road.steer(c) * 0.35)
		if maxf(absf(c.pos.x), absf(c.pos.z)) > 512.0:
			c.rebase(roundf(c.pos.x / 512.0) * 512.0, roundf(c.pos.z / 512.0) * 512.0)
		if not road.ended:
			away = maxf(away, f.roads(c.world_x(), c.world_z()).near)
	check(away < 7.0 and c.basis.y.y > 0.9, "a wet road through its puddles at 80 km/h: at most %.1f m from the middle" % away)


## Follow roads for a long time: no jumps in the ground, no flips.
func _highway() -> void:
	print("Driving along roads")
	var f := WorldField.new()
	for want in [[2, -1], [1, -1], [2, WorldField.MOUNTAINS], [1, WorldField.CANYON]]:
		var found := f.find_road(0, 0, want[0], want[1])
		var road := RoadDriver.new(f, found[0], found[1])
		var s := new_car(f)
		var at := road.point()
		s.place(at.x, at.y, road.heading())
		var away := 0.0
		var top := 0.0
		var way := 0.0
		var flips := 0
		var over := 0
		var on := road.edge
		for i in int(45.0 / DT):
			var limit := minf(26.0, road.safe_speed(s, 3.5))
			if road.ended:
				limit = 0.0
			s.step(DT, 0.8 if s.vx < limit else 0.0, 0.7 if s.vx > limit + 2.0 else 0.0, road.steer(s) * 0.35)
			if maxf(absf(s.pos.x), absf(s.pos.z)) > 512.0:
				s.rebase(roundf(s.pos.x / 512.0) * 512.0, roundf(s.pos.z / 512.0) * 512.0)
			if road.edge != on:
				on = road.edge
				over += 1
			if not road.ended:
				away = maxf(away, f.roads(s.world_x(), s.world_z()).near)
			top = maxf(top, s.vx)
			way += s.speed() * DT
			flips += int(s.basis.y.y < 0.3)
		check(away < 7.0 and flips == 0 and (way > 450.0 or road.ended), "%s, %s: %.0f m in 45 s over %d junctions, up to %.0f km/h, at most %.1f m from the middle" % ["asphalt" if want[0] == 2 else "dirt", "anywhere" if want[1] < 0 else WorldField.NAMES[want[1]], way, over, top * 3.6, away])


## Every region cross-country.
func _tour() -> void:
	print("Cross-country")
	var f := WorldField.new()
	for kind: int in 6:
		var at := f.find_region(kind, 0, 0)
		var s := new_car(f)
		at = f.level_spot(at.x, at.y)
		s.place(at.x, at.y, 0.4)
		var idle := 0.0
		var again := 0
		var way := 0.0
		var hit := 0.0
		var broken := false
		var under := 0.0
		for i in int(25.0 / DT):
			var turn := 0.25 * sin(i * DT * 0.7)
			s.step(DT, 0.9 if s.vx < 14.0 else 0.0, 0, turn)
			way += s.speed() * DT
			hit = maxf(hit, s.accel.length() / 9.81)
			broken = broken or not s.pos.is_finite() or s.speed() > 60.0
			under = maxf(under, f.height(s.world_x(), s.world_z()) - s.pos.y)
			# stopped by a wall or a slope too steep: turn downhill and go on
			idle = idle + DT if s.speed() < 1.0 else 0.0
			if idle > 2.0:
				var n := f.normal(s.world_x(), s.world_z(), 3.0)
				s.place(s.world_x(), s.world_z(), atan2(n.x, -n.z))
				idle = 0.0
				again += 1
		check(not broken and way > 60.0 and under < 0.3, "%s: %.0f m in 25 s, hardest hit %.0f g, stuck %d times" % [WorldField.NAMES[kind], way, hit, again])


func _tiles() -> void:
	print("Live terrain")
	var f := WorldField.new()
	var t := Terrain.new(f)
	var each := []
	var worst := 0.0
	for kind: int in 6:
		var at := f.find_region(kind, 0, 0)
		for level: int in [0, 0, 2, 4]:
			var size := Terrain.BASE * (1 << level)
			var out := []
			var k := Vector3i(level, floori(at.x / size) + each.size() % 3, floori(at.y / size))
			var t0 := Time.get_ticks_usec()
			t._build(k, out)
			each.append((Time.get_ticks_usec() - t0) / 1000.0)
			var verts: PackedVector3Array = out[0][Mesh.ARRAY_VERTEX]
			var side := Terrain.QUADS + 3
			for n in range(side + 1, side * side, 37):
				var i := n % side
				if i == 0 or i == side - 1 or n / side == side - 1:
					continue
				worst = maxf(worst, absf(verts[n].y - f.bare_height(k.y * size + verts[n].x, k.z * size + verts[n].z)))
	each.sort()
	check(worst < 0.01, "drawn ground is the ground the wheels feel (%.4f m apart at most)" % worst)
	check(each[-1] < 1500.0, "a tile takes %.0f ms, the slowest %.0f ms (worker thread, while other tests run)" % [each[each.size() / 2], each[-1]])
	t.free()
