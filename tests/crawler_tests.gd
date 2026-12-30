extends SceneTree
## The crawler without a picture. Run one group or all:
##   godot --headless --path . --script res://tests/crawler_tests.gd -- drive

const DT := 1.0 / 120.0
var failures := 0
var map: BogMap


## A map that is the same everywhere.
class Plain extends BogMap:
	var mud_ := 0.05
	var wet_ := 0.2
	var rock_ := 0.0
	var rise := 0.0
	var level := 5.0

	func _init() -> void:
		work = Mudwork.new(self)

	func virgin(_x: float, z: float) -> float:
		return level + (384.0 - z) * rise

	func height(x: float, z: float) -> float:
		return virgin(x, z) - work.rut(x, z)

	func firm(x: float, z: float) -> float:
		return virgin(x, z) - mud_

	func deep(_x: float, _z: float) -> float:
		return mud_

	func liquid(_x: float, _z: float) -> float:
		return wet_

	func rock(_x: float, _z: float) -> float:
		return rock_

	func current(_x: float, _z: float) -> Vector3:
		return Vector3.ZERO

	func stiff(_x: float, _z: float) -> float:
		return 0.0


func check(ok: bool, msg: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", msg])
	if not ok:
		failures += 1


func plain(mud: float, wet: float, rock := 0.0, rise := 0.0, level := 5.0) -> CrawlerSim:
	var m := Plain.new()
	m.mud_ = mud
	m.wet_ = wet
	m.rock_ = rock
	m.rise = rise
	m.level = level
	var s := CrawlerSim.new(m)
	s.place(384, 384, 0.0)
	return s


func go(s: CrawlerSim, time: float, gas := 1.0, stop := 0.0, left := 0.0, right := 0.0) -> void:
	for i in int(time / DT):
		s.step(DT, gas, stop, left, right)


func _init() -> void:
	var want := OS.get_cmdline_user_args()
	for g in ["rest", "drive", "turn", "slope", "mud", "swim", "logs", "gat", "grip", "weight", "speed", "free", "road"]:
		if want.is_empty() or g in want:
			print("Crawler: " + g)
			call("_" + g)
	print("FAILED %d" % failures if failures else "all ok")
	quit(1 if failures else 0)


func _rest() -> void:
	var s := plain(0.05, 0.2)
	go(s, 4.0, 0.0)
	var n := 0.0
	for f in s._load:
		n += f
	check(absf(n / (CrawlerSim.MASS * 9.81) - 1.0) < 0.03, "the ground carries its weight: %.0f of %.0f N" % [n, CrawlerSim.MASS * 9.81])
	check(s.speed() < 0.01 and s.ang.length() < 0.01, "stands still, %.4f m/s" % s.speed())
	check(absf(s.pos.y - 5.0 - CrawlerSim.HIGH) < 0.08, "sits level, middle %.2f m high" % (s.pos.y - 5.0))
	check(absf(s.lean().x) < 0.03, "nose %.1f degrees" % rad_to_deg(s.lean().x))
	var deep := plain(0.05, 0.2, 0.0, 0.45)
	go(deep, 6.0, 0.0)
	check(deep.speed() < 0.03, "holds itself on a slope of 24 degrees, %.3f m/s" % deep.speed())


func _drive() -> void:
	var s := plain(0.04, 0.05)
	go(s, 4.0)
	check(s.vx > 2.0, "after 4 s %.0f km/h, gear %s" % [s.vx * 3.6, s.gear_label()])
	go(s, 36.0)
	check(s.vx * 3.6 > 38.0 and s.vx * 3.6 < 56.0, "top speed on firm ground %.0f km/h in gear %s (the real one: 50)" % [s.vx * 3.6, s.gear_label()])
	var z := s.pos.z
	var t := 0.0
	while s.vx > 0.1 and t < 15.0:
		go(s, DT, 0.0, 1.0)
		t += DT
	check(z - s.pos.z < 30.0, "stops within %.0f m" % (z - s.pos.z))
	s.set_gear(-1)
	go(s, 5.0)
	check(s.vx < -1.0, "reverses at %.1f km/h" % (s.vx * 3.6))


func _turn() -> void:
	var s := plain(0.05, 0.2)
	go(s, 3.0)
	var h := s.heading()
	go(s, 2.0, 1.0, 0.0, 0.0, 1.0)
	var by := wrapf(s.heading() - h, -PI, PI)
	check(by > 0.6, "right lever turns right by %.0f degrees in 2 s" % rad_to_deg(by))
	check(absf(s.lean().y) < 0.2, "and it stays flat")
	s = plain(0.05, 0.2)
	go(s, 3.0)
	h = s.heading()
	go(s, 2.0, 1.0, 0.0, 0.3, 0.0)
	var little := wrapf(s.heading() - h, -PI, PI)
	check(little < -0.03 and little > -1.2, "a clutch let go turns gently, %.0f degrees" % rad_to_deg(little))
	s = plain(0.04, 0.05)
	go(s, 25.0)
	var v := s.vx
	go(s, 3.0, 1.0, 0.0, 1.0, 0.0)
	check(s.basis.y.y > 0.93, "full lever at %.0f km/h does not tip it over" % (v * 3.6))


func _slope() -> void:
	for k in [[30.0, 0.0, 0.2, true], [35.0, 1.0, 0.0, true], [48.0, 1.0, 0.0, false], [22.0, 0.0, 0.55, true]]:
		var s := plain(0.12, k[2], k[1], tan(deg_to_rad(k[0])))
		go(s, 9.0)
		var up := s.vx > 0.8
		check(up == k[3], "%d degrees on %s: %.1f km/h" % [k[0], "rock" if k[1] > 0.5 else ("wet clay" if k[2] > 0.4 else "earth"), s.vx * 3.6])
		check(s.basis.y.y > 0.5, "without falling over backwards")


func _mud() -> void:
	var last := 99.0
	for k in [[0.3, 0.45], [0.6, 0.7], [0.85, 0.8], [1.1, 0.9]]:
		var s := plain(k[0], k[1])
		go(s, 10.0)
		var cut := ""
		for n in range(-9, 10):
			var here := s.pos + s.basis * Vector3(n * 0.2, 0, 5.0)
			cut += " %3.0f" % (s.map.work.rut(here.x, here.z) * 100.0)
		print("        5 m behind it, cm:" + cut)
		print("        mud %.2f m, liquid %.2f: %.1f km/h, gear %s, slip %.1f m/s, sunk %.2f m, belly %.0f %%, engine %.0f" % [k[0], k[1], s.vx * 3.6, s.gear_label(), s.slip[0], s.sunk, s.on_belly * 100.0, s.rpm])
		check(s.vx * 3.6 < last + 0.5, "deeper mud is slower")
		last = s.vx * 3.6
	var a := plain(0.9, 0.85)
	go(a, 20.0, 0.0)
	var b := plain(0.7, 0.75)
	go(b, 8.0)
	var c0 := plain(0.7, 0.75)
	go(c0, 20.0, 0.0)
	a = c0
	check(a.sunk > 0.25 and b.sunk > 0.25, "standing it sinks %.2f m, on the move %.2f m" % [a.sunk, b.sunk])
	check(a.map.work.rut(384 + 1.09, 384) > 0.06, "a rut stays, %.2f m" % a.map.work.rut(384 + 1.09, 384))
	check(a.map.work.rut(384 + 1.09 + 0.25, 384) < 0.0, "and the mud swells up beside it")
	# the winch
	var c := plain(1.3, 1.0)
	go(c, 5.0)
	var stuck := c.vx
	c.tie(c.bow() + Vector3(0, 0.5, -30))
	c.reeling = true
	var z := c.pos.z
	go(c, 12.0, 0.6)
	check(z - c.pos.z > 1.5, "the winch pulls it %.1f m out of the worst (alone %.2f m/s)" % [z - c.pos.z, stuck])


func _swim() -> void:
	var s := plain(0.1, 0.5, 0.0, 0.0, -3.0)
	s.place(384, 384, 0.0)
	go(s, 6.0, 0.0)
	check(s.pos.y > -0.5 and s.pos.y < 0.6, "floats, middle at %.2f m" % s.pos.y)
	check(absf(s.lean().x) < 0.12 and absf(s.lean().y) < 0.05, "level: nose %.1f, side %.1f degrees" % [rad_to_deg(s.lean().x), rad_to_deg(s.lean().y)])
	go(s, 20.0)
	check(s.vx * 3.6 > 3.5 and s.vx * 3.6 < 8.0, "swims at %.1f km/h (the real one: 5 to 6), gear %s" % [s.vx * 3.6, s.gear_label()])
	var h := s.heading()
	go(s, 5.0, 1.0, 0.0, 1.0, 0.0)
	check(wrapf(s.heading() - h, -PI, PI) < -0.15, "turns in the water, %.0f degrees" % rad_to_deg(wrapf(s.heading() - h, -PI, PI)))


func _logs() -> void:
	for r in [0.12, 0.20]:
		var m := Plain.new()
		m.mud_ = 0.08
		m.wet_ = 0.3
		var pile := _pile(m, r)
		var s := CrawlerSim.new(m, pile)
		s.place(384, 384, 0.0)
		var top := 0.0
		var deep := 0.0
		for i in int(9.0 / DT):
			s.step(DT, 0.5, 0.0, 0.0, 0.0)
			top = maxf(top, s.pos.y)
			deep = maxf(deep, inside(s, pile))
		check(deep < 0.05, "the trunk presses %.1f cm into the wheels at most" % (deep * 100.0))
		check(s.pos.z < 384 - 7.0, "climbs over a trunk of %d cm, rises %.2f m" % [r * 200, top - 5.0 - CrawlerSim.HIGH])
		check(s.basis.y.y > 0.9 and s.speed() < 12.0, "and stays on its tracks")
		var t: LogPile.Trunk = pile.all[0]
		check(t.a.is_finite() and t.a.distance_to(Vector3(380.8, 5, 378)) < 6.0, "the trunk stays near")


func _pile(m: BogMap, r: float) -> LogPile:
	var pile: LogPile = Empty.new(m)
	pile._lay(384, 377.5, PI * 0.5, 6.0, r, false, true, 0.0)
	return pile


class Empty extends LogPile:
	func _init(on: BogMap) -> void:
		map = on


## How deep the trunks are inside the wheels and the sprockets, m. The most of all.
static func inside(s: CrawlerSim, pile: LogPile) -> float:
	var worst := 0.0
	for t in pile.all:
		var a := (t.a - s.pos) * s.basis
		var b := (t.b - s.pos) * s.basis
		if absf(b.x - a.x) < 0.5:
			continue
		for side in 2:
			var u := (CrawlerSim.HALF_TRACK * (1.0 if side else -1.0) - a.x) / (b.x - a.x)
			if u < 0.0 or u > 1.0:
				continue
			var c := a.lerp(b, u)
			for w in 6:
				var hub := Vector2(CrawlerSim.WHEEL_Z[w], CrawlerSim.WHEEL_R - CrawlerSim.HIGH + s.comp[side * 6 + w] - CrawlerSim.SAG)
				worst = maxf(worst, CrawlerSim.WHEEL_R + t.r - hub.distance_to(Vector2(c.z, c.y)))
	return worst


## The log road: trunks side by side in the bog.
func _gat() -> void:
	var m := Plain.new()
	m.mud_ = 0.5
	m.wet_ = 0.6
	var pile: LogPile = Empty.new(m)
	for n in 66:
		pile._lay(384 + 0.1 * sin(n * 2.1), 388.0 - n * 0.31, PI * 0.5 + 0.06 * sin(n * 1.3), 4.4, 0.10 + 0.05 * absf(sin(n * 5.3)), true, false, 0.55)
	var s := CrawlerSim.new(m, pile)
	s.place(384, 384, 0.0)
	var deep := 0.0
	var t := 0.0
	var slid := 0.0
	var n := 0
	while s.pos.z > 369.0 and t < 25.0:
		s.step(DT, 0.35, 0.0, 0.0, 0.0)
		deep = maxf(deep, inside(s, pile))
		if s.pos.z < 376.0:
			slid += absf(s.turn[0] * CrawlerSim.SPROCKET - s.vx)
			n += 1
		t += DT
	check(s.pos.z <= 369.0, "over the log road in %.1f s, %.1f km/h" % [t, s.vx * 3.6])
	check(deep < 0.045, "trunks press %.1f cm into the wheels at most" % (deep * 100.0))
	check(slid / maxf(n, 1) < 0.15, "the track does not slide on them: %.2f m/s" % (slid / maxf(n, 1)))
	go(s, 3.0, 0.0, 1.0)
	check(s.speed() < 0.03, "it stands on the logs, %.3f m/s" % s.speed())


## How hard it can pull, and how well it holds against a push from the side.
func _grip() -> void:
	for k in [["firm earth", 0.04, 0.1, 0.0, 0.70], ["wet clay", 0.15, 0.5, 0.0, 0.45], ["rock", 0.0, 0.0, 1.0, 0.60]]:
		var s := plain(k[1], k[2], k[3])
		go(s, 1.0, 0.0)
		s.manual = true
		s.tie(s.bow() + Vector3(0, 0, 9.0))      # a rope to something behind
		s.hook = Vector3.INF
		var most := 0.0
		for i in int(5.0 / DT):
			var back := (384.0 - 1.5 - s.pos.z) * 60000.0
			s.vel.z += clampf(back, 0.0, 60000.0) / CrawlerSim.MASS * DT
			s.step(DT, 1.0, 0.0, 0.0, 0.0)
			if i > int(3.0 / DT):
				most += clampf(back, 0.0, 60000.0) / int(2.0 / DT)
		check(most / (CrawlerSim.MASS * 9.81) > k[4], "pulls %.2f of its weight on %s" % [most / (CrawlerSim.MASS * 9.81), k[0]])
		print("        slip %.1f m/s, engine %.0f" % [s.slip[0], s.rpm])
		s = plain(k[1], k[2], k[3])
		go(s, 1.0, 0.0)
		var side := 0.0
		while side < 1.6 and absf(s.pos.x - 384.0) < 0.25:
			side += DT * 0.25
			s.vel.x += side * 9.81 * DT
			s.step(DT, 0.0, 0.0, 0.0, 0.0)
		check(side > k[4], "holds %.2f of its weight from the side" % side)


## Mass that is felt: it dives, rocks, comes down hard, and does not turn on the spot like a toy.
func _weight() -> void:
	var s := plain(0.04, 0.1)
	go(s, 1.5, 0.0)
	var rest := s.lean().x
	var up := 0.0
	for i in int(2.5 / DT):
		s.step(DT, 1.0, 0.0, 0.0, 0.0)
		up = maxf(up, s.lean().x - rest)
	go(s, 6.0)
	var v := s.vx
	var down := 0.0
	var t := 0.0
	while s.vx > 0.1 and t < 12.0:
		s.step(DT, 0.0, 1.0, 0.0, 0.0)
		down = minf(down, s.lean().x - rest)
		t += DT
	check(up > deg_to_rad(0.7), "the nose rises %.1f degrees when it pulls away" % rad_to_deg(up))
	check(down < -deg_to_rad(1.5), "and dives %.1f when it brakes" % rad_to_deg(-down))
	check(v / t > 2.5 and v / t < 5.5, "brakes with %.1f m/s2" % (v / t))
	s = plain(0.04, 0.1)
	go(s, 1.5, 0.0)
	s.pos.y += 0.35
	var hard := 0.0
	var low := 9.0
	var swings := 0
	var last := 0.0
	var level := s.pos.y - 0.35
	for i in int(4.0 / DT):
		s.step(DT, 0.0, 0.0, 0.0, 0.0)
		var n := 0.0
		for f in s._load:
			n += f
		hard = maxf(hard, n)
		low = minf(low, s.pos.y - level)
		if s.vel.y * last < 0.0 and absf(s.pos.y - level) > 0.002:
			swings += 1
		if absf(s.vel.y) > 0.005:
			last = s.vel.y
	check(low < -0.07 and low > -0.25, "dropped from 35 cm it goes %.0f cm into its springs" % (-low * 100.0))
	check(hard / (CrawlerSim.MASS * 9.81) > 2.0, "and lands with %.1f times its weight" % (hard / (CrawlerSim.MASS * 9.81)))
	check(swings >= 2 and swings <= 6, "rocks %d times and is still" % swings)


func _speed() -> void:
	var s := plain(0.6, 0.7)
	go(s, 1.0)
	var t := Time.get_ticks_usec()
	go(s, 3.0)
	var one := (Time.get_ticks_usec() - t) / 360.0
	check(one < 4000.0, "one step takes %.2f ms, there are 8.3" % (one * 0.001))
	var m := Plain.new()
	m.mud_ = 0.5
	m.wet_ = 0.6
	var pile: LogPile = Empty.new(m)
	for n in 40:
		pile._lay(384, 388.0 - n * 0.31, PI * 0.5, 4.4, 0.13, true, false, 0.55)
	s = CrawlerSim.new(m, pile)
	s.place(384, 384, 0.0)
	go(s, 0.5, 0.4)
	t = Time.get_ticks_usec()
	go(s, 2.0, 0.4)
	one = (Time.get_ticks_usec() - t) / 240.0
	check(one < 5000.0, "and %.2f ms on a log road" % (one * 0.001))


## The whole loop with a simple driver: every place has to be reached.
## Straight into the taiga from places far from the road, round the trees and nothing else.
func _free() -> void:
	var m := BogMap.new()
	var forest := Forest.new(m)
	var mud := 0
	var land := 0
	for z in range(20, 750, 6):
		for x in range(20, 750, 6):
			if m.virgin(x, z) > 0.3:
				land += 1
				mud += int(m.deep(x, z) > 0.36 and m.liquid(x, z) > 0.5)
	print("        deep mud on %.0f %% of the land, %d trees" % [100.0 * mud / land, forest.all.size()])
	check(mud > land * 0.18, "there is mud everywhere")
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var far := PackedFloat32Array()
	var ruts := PackedFloat32Array()
	var under := PackedFloat32Array()
	while far.size() < 9:
		var x := dice.randf_range(60, 700)
		var z := dice.randf_range(300, 700)
		if m.virgin(x, z) < 0.8 or absf(m.road_at(x, z).x) < 25.0 or not forest.near(Vector3(x, 0, z), 3.5).is_empty():
			continue
		var s := CrawlerSim.new(m, null, forest)
		s.place(x, z, dice.randf() * TAU)
		var want := s.heading()
		var way := 0.0
		var last := s.pos
		var deepest := 0.0
		for i in int(22.0 / DT):
			if i % 24 == 0:                     # look for the freest way
				var best := INF
				for k in range(-6, 7):
					var h := want + k * 0.2
					var d := Vector2(sin(h), -cos(h))
					var bad := absf(k) * 0.25
					for t: Forest.Stem in forest.near(s.pos, 13.0):
						var q := Vector2(t.x - s.pos.x, t.z - s.pos.z)
						var u := q.dot(d)
						if not t.down and t.r > 0.06 and u > 0.0 and absf(q.x * d.y - q.y * d.x) < 1.75:
							bad += 9.0 / maxf(u - 1.0, 0.5)
					if bad < best:
						best = bad
						s.set_meta("to", h)
			var err := wrapf(float(s.get_meta("to")) - s.heading(), -PI, PI)
			s.step(DT, clampf((4.5 - s.vx) * 1.2, 0.0, 1.0), 0.0, clampf(-err * 2.4, 0.0, 1.0), clampf(err * 2.4, 0.0, 1.0))
			way += Vector2(s.pos.x - last.x, s.pos.z - last.z).length()
			last = s.pos
			deepest = maxf(deepest, s.sunk)
		var back := s.pos + s.basis * Vector3(1.09, 0, 2.6)
		print("        from (%3.0f, %3.0f): %3.0f m in 22 s, sank %.2f at most, rut %.2f, now %.1f km/h" % [x, z, way, deepest, m.work.rut(back.x, back.z), s.vx * 3.6])
		far.append(way)
		under.append(deepest)
	far.sort()
	under.sort()
	check(far[2] > 12.0 and far[4] > 20.0, "one can leave the road anywhere: half get %.0f m in 22 s, the worst %.0f" % [far[4], far[0]])
	check(under[4] > 0.15, "and it wades in mud: half sink over %.2f m" % under[4])


func _road() -> void:
	var m := BogMap.new()
	var forest := Forest.new(m)
	var s := CrawlerSim.new(m, LogPile.new(m), forest)
	var from := 3.0
	var to := 896.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("from="):
			from = float(a.substr(5))
		elif a.begins_with("to="):
			to = float(a.substr(3))
	var d := CrawlerDriver.new(s, m, from)
	s.place(m.road[int(from)].x, m.road[int(from)].z, m.road_heading(from))
	var time := 0.0
	var note := 0.0
	var lost := 0.0
	var pulled := 0.0
	var worst := 1.0
	while d.at < to and time < 420.0:
		d.drive(DT)
		if time > note:
			note += 10.0
			print("        %4.0f s  at %3.0f (%.0f, %.0f)  %.1f km/h  gear %s  sunk %.2f  belly %.0f%%  water %.2f  nose %.0f  %s" % [time, d.at, s.pos.x, s.pos.z, s.vx * 3.6, s.gear_label(), s.sunk, s.on_belly * 100, s.wade, rad_to_deg(s.lean().x), "WINCH" if s.tied() else ""])
		time += DT
		pulled += DT if s.tied() else 0.0
		worst = minf(worst, s.basis.y.y)
		lost = maxf(lost, d.off)
	check(d.at >= to, "drove from %.0f to %.0f of %d in %.0f s, %.0f s of that on the winch" % [from, d.at, m.road.size(), time, pulled])
	var ruts := PackedFloat32Array()
	for i in range(int(from) + 5, int(d.at) - 5):
		var f := Vector3(sin(m.road_heading(i)), 0, -cos(m.road_heading(i)))
		var most := 0.0
		for n in 40:
			var q := m.road[i] + Vector3(-f.z, 0, f.x) * (n * 0.1 - 2.0)
			most = maxf(most, m.work.rut(q.x, q.z))
		ruts.append(most)
	ruts.sort()
	if ruts.size() > 3:
		print("        ruts: a quarter under %.2f m, half under %.2f, the deepest quarter over %.2f, %.2f at most" % [ruts[ruts.size() / 4], ruts[ruts.size() / 2], ruts[ruts.size() * 3 / 4], ruts[-1]])
	check(worst > 0.55, "never on its side, the most it leant was %.0f degrees" % rad_to_deg(acos(worst)))
