extends SceneTree
## The endless world. Groups: field | roads | surfaces | highway | tour | tiles
##   godot --headless --path . --script res://tests/world_tests.gd -- roads

const DT := 1.0 / 120.0
var failures := 0


## Level ground of one kind.
class Flat extends Ground:
	var kind: Surface
	func surface(_x: float, _z: float, _h: float, _up: float, out: Surface) -> void:
		WorldField._become(out, kind)


func _init() -> void:
	var groups := {"field": _field, "roads": _roads, "surfaces": _surfaces, "highway": _highway, "tour": _tour, "tiles": _tiles}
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
	var kinds := [0, 0, 0]
	for line in range(-200, 200):
		for axis in 2:
			kinds[f.road_kind(axis, line)] += 1
	check(kinds[1] > 200 and kinds[2] > 200, "of 800 lines %d are dirt, %d asphalt, %d empty" % [kinds[1], kinds[2], kinds[0]])
	var steep := 0.0
	var off := 0.0
	var tilt := 0.0
	var grades := []
	for line in [-2, -1, 0, 1, 2]:
		for axis in 2:
			if f.road_kind(axis, line) == WorldField.NO_ROAD:
				continue
			var d := RoadDriver.new(f, axis, line)
			for k in 260:
				var t := -5000.0 + k * 38.7
				var g := absf(f.road_height(axis, line, t + 2.0) - f.road_height(axis, line, t - 2.0)) / 4.0
				grades.append(g)
				steep = maxf(steep, g)
				var at := d.point(t)
				var r := f.roads(at.x, at.y)
				if minf(absf(r.x), absf(r.y)) == absf(r[axis]) and absf(r[1 - axis]) > 90.0:
					off = maxf(off, absf(f.bare_height(at.x, at.y) - f.road_height(axis, line, t)))
					var h := d.heading(t)
					var side := Vector2(cos(h), sin(h)) * 3.0
					tilt = maxf(tilt, absf(f.bare_height(at.x + side.x, at.y + side.y) - f.bare_height(at.x - side.x, at.y - side.y)) / 6.0)
	grades.sort()
	check(grades[grades.size() / 2] < 0.06 and steep < 0.36, "slope along the road: usually %.0f%%, at most %.0f%%" % [grades[grades.size() / 2] * 100, steep * 100])
	check(off < 0.01, "the ground follows the road (%.3f m)" % off)
	check(tilt < 0.15, "and lies level across it (%.1f%% at most)" % (tilt * 100))
	var worst := 0.0
	var met := 0
	for a in range(-3, 4):
		for b in range(-3, 4):
			if f.road_kind(0, a) == 0 or f.road_kind(1, b) == 0:
				continue
			var x := b * WorldField.ROAD
			var z := 0.0
			for k in 60:
				z = f.road_center(0, a, x)
				x = lerpf(x, f.road_center(1, b, z), 0.8)
			met += 1
			worst = maxf(worst, absf(f.road_height(0, a, x) - f.road_height(1, b, z)))
	check(met > 10 and worst < 0.25, "%d crossings: both roads at one height (%.2f m apart at most)" % [met, worst])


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
	check(r.TARMAC[1] < 25.0 and r.SNOW[1] > 1.6 * r.TARMAC[1], "snow needs far more room than asphalt")
	check(r.SNOW[0] > r.TARMAC[0], "and pulls away slower")
	check(r.TARMAC[2] < r.SAND_FIRM[2], "asphalt rolls easier than sand")
	var f := WorldField.new()
	var s := Surface.new()
	for want in [WorldField.DIRT, WorldField.ASPHALT]:
		for line in range(-6, 7):
			if f.road_kind(0, line) != want:
				continue
			var good := 0
			for k in 100:
				var x := k * 61.0
				var z := f.road_center(0, line, x)
				f.surface(x, z, f.height(x, z), 1.0, s)
				good += int(s.name == (WorldField.TARMAC.name if want == WorldField.ASPHALT else WorldField.DIRT_ROAD.name))
			check(good > 60, "wheels on the %s feel it (%d%% of the way, the rest is under blown sand or crossings)" % ["asphalt" if want == 2 else "dirt road", good])
			break
	var at := f.find_region(WorldField.LAKE, 0, 0)
	f.surface(at.x, at.y, f.height(at.x, at.y), 1.0, s)
	check(s.soft < 0.05 and s.crack > 0.0, "a dry lake is hard and cracked (%s)" % s.name)


## Follow roads for a long time: no jumps in the ground, no flips.
func _highway() -> void:
	print("Driving along roads")
	var f := WorldField.new()
	var done := 0
	for line in [0, 1, -1, 2, -2]:
		for axis in 2:
			var kind := f.road_kind(axis, line)
			if kind == WorldField.NO_ROAD or done >= 4:
				continue
			done += 1
			var road := RoadDriver.new(f, axis, line)
			var s := new_car(f)
			var at := road.point(0.0)
			s.place(at.x, at.y, road.heading(0.0))
			var away := 0.0
			var top := 0.0
			var way := 0.0
			var flips := 0
			for i in int(45.0 / DT):
				var limit := minf(27.0, road.safe_speed(s, 4.0))
				s.step(DT, 0.8 if s.vx < limit else 0.0, 0.6 if s.vx > limit + 3.0 else 0.0, road.steer(s) * 0.35)
				if maxf(absf(s.pos.x), absf(s.pos.z)) > 512.0:
					s.rebase(roundf(s.pos.x / 512.0) * 512.0, roundf(s.pos.z / 512.0) * 512.0)
				var r := f.roads(s.world_x(), s.world_z())
				away = maxf(away, absf(r[axis]))
				top = maxf(top, s.vx)
				way += s.speed() * DT
				flips += int(s.basis.y.y < 0.3)
			check(away < 6.0 and flips == 0 and way > 500.0, "%s %d/%d: %.0f m in 45 s, up to %.0f km/h, at most %.1f m from the middle" % ["asphalt" if kind == 2 else "dirt", axis, line, way, top * 3.6, away])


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
