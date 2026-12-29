extends SceneTree
## Headless physics and world checks. Run:
##   godot --headless --path . --script res://tests/run_tests.gd
## One group only (they do not depend on each other): add  -- car | weight | sand | world | dunes

const DT := 1.0 / 120.0
var failures := 0
var p: BuggyParams


func _init() -> void:
	p = BuggyParams.load_json("res://data/vehicles/buggy.json")
	var groups := {"car": [_rest, _straight, _brakes, _turning, _air, _drops],
			"weight": [_balance, _heft], "sand": [_slopes, _sand, _rollover, _rebase], "world": [_world], "dunes": [_dunes]}
	var asked := OS.get_cmdline_user_args()
	for name in groups:
		if asked.is_empty() or name in asked:
			for test in groups[name]:
				test.call()
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func check(ok: bool, msg: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", msg])
	if not ok:
		failures += 1


func plane(slope := 0.0, soft := 0.0) -> Ground:
	var g := Ground.new()
	g.slope = slope
	g.soft = soft
	return g


func car(g: Ground, drop := 0.0) -> BuggySim:
	var s := BuggySim.new(p, g)
	s.place(0, 0, 0, drop)
	return s


func run(s: BuggySim, time: float, thr := 0.0, brk := 0.0, st := 0.0) -> void:
	for i in int(time / DT):
		s.step(DT, thr, brk, st)


func _rest() -> void:
	print("At rest")
	var s := car(plane())
	run(s, 4.0)
	var sum := s.fz[0] + s.fz[1] + s.fz[2] + s.fz[3]
	check(absf(sum / (p.mass * 9.81) - 1.0) < 0.01, "wheels carry the weight: %.0f N" % sum)
	check(absf((s.fz[0] + s.fz[1]) / sum - p.front_weight) < 0.01, "front share %.3f" % ((s.fz[0] + s.fz[1]) / sum))
	check(absf(s.pos.y - p.cg_height) < 0.02, "ride height %.3f m" % s.pos.y)
	check(s.compression(0) > 0.2 and s.compression(0) < 0.5, "sag front %.0f%%, rear %.0f%%" % [s.compression(0) * 100, s.compression(2) * 100])
	check(s.speed() < 0.01, "stands still")
	s = car(plane(tan(deg_to_rad(15))))
	run(s, 5.0)
	check(Vector2(s.pos.x, s.pos.z).length() < 0.5, "parked on 15 deg it moved %.2f m" % Vector2(s.pos.x, s.pos.z).length())


func _straight() -> void:
	print("Acceleration, firm sand")
	var free_slip := 0.0
	for aid in [false, true]:
		var s := car(plane(0, 0.15))
		s.tc = aid
		var t := 0.0
		var t60 := -1.0
		var t100 := -1.0
		var slip := 0.0
		while t < 40.0:
			s.step(DT, 1.0, 0.0, 0.0)
			t += DT
			if t < 3.0:
				slip = maxf(slip, s.slip_speed[2])
			if t60 < 0 and s.vx > 60 / 3.6:
				t60 = t
			if t100 < 0 and s.vx > 100 / 3.6:
				t100 = t
		print("  TC %s: 0-60 %.1f s, 0-100 %.1f s, top %.0f km/h in gear %s, launch slip %.1f m/s" % [aid, t60, t100, s.vx * 3.6, s.gear_label(), slip])
		check(t60 > 2.0 and t60 < 5.5, "0-60 km/h")
		check(s.vx * 3.6 > 105 and s.vx * 3.6 < 165, "top speed")
		check((slip < free_slip * 0.6) if aid else (slip > 4.0), "wheelspin at launch")
		free_slip = slip
		check(absf(s.pos.x) < 1.0, "runs straight (%.2f m off)" % s.pos.x)


func _brakes() -> void:
	print("Braking from 80 km/h")
	for aid in [true, false]:
		var s := car(plane(0, 0.15))
		run(s, 0.5)
		s.roll_at(80 / 3.6)
		s.abs_on = aid
		var z0 := s.pos.z
		var locked := false
		var t := 0.0
		while s.vx > 0.3 and t < 20.0:
			s.step(DT, 0.0, 1.0, 0.0)
			t += DT
			locked = locked or (s.omega[0] == 0.0 and s.vx > 5.0)
		check(z0 - s.pos.z > 20 and z0 - s.pos.z < 60, "ABS %s: %.0f m" % [aid, z0 - s.pos.z])
		check(locked != aid, "front wheels locked: %s" % locked)


func _turning() -> void:
	print("Turning")
	var ends := []
	for side in [-1.0, 1.0]:
		var s := car(plane(0, 0.15))
		run(s, 0.5)
		s.roll_at(12.0)
		var roll := 0.0
		for i in int(3.0 / DT):
			s.step(DT, 0.3, 0.0, HandSteer.angle(s, side))
			roll = maxf(roll, absf(s.basis.x.y))
		ends.append(s.pos)
		check(s.pos.x * side > 5.0, "input %+.0f goes to x = %.1f m" % [side, s.pos.x])
		check(s.basis.y.y > 0.9 and roll > 0.01, "body leans %.1f deg and stays on its wheels" % rad_to_deg(asin(roll)))
	check(absf(ends[0].x + ends[1].x) < 0.3 and absf(ends[0].z - ends[1].z) < 0.3, "left and right mirror each other")
	# power slide: a flick with full gas swings the tail out, letting go recovers
	var d := car(plane(0, 0.2))
	run(d, 0.5)
	d.roll_at(13.0)
	var beta := 0.0
	for i in int(2.0 / DT):
		d.step(DT, 1.0, 0.0, HandSteer.angle(d, 1.0))
		beta = maxf(beta, absf(d.drift_angle()))
	check(beta > deg_to_rad(10), "power slide angle %.0f deg" % rad_to_deg(beta))
	for i in int(2.5 / DT):
		d.step(DT, 0.2, 0.0, HandSteer.angle(d, 0.0))
	check(absf(d.drift_angle()) < deg_to_rad(6), "hands off, it straightens to %.1f deg" % rad_to_deg(d.drift_angle()))


func _air() -> void:
	print("In the air")
	var rates := []
	for thr in [0.0, 1.0, -1.0]:
		var s := car(plane(), 60.0)
		s.roll_at(15.0)
		var y0 := s.pos.y
		run(s, 1.0, maxf(thr, 0), maxf(-thr, 0))
		rates.append(s.ang.x)
		if thr == 0.0:
			check(absf(y0 - s.pos.y - 4.905) < 0.12, "falls %.2f m in the first second" % (y0 - s.pos.y))
			check(s.air_time > 0.9, "air time counted")
	check(rates[1] > rates[0] + 0.03, "gas lifts the nose (%.2f rad/s)" % rates[1])
	check(rates[2] < rates[0] - 0.03, "brakes drop it (%.2f rad/s)" % rates[2])


## The centre of gravity follows the loads.
func _balance() -> void:
	print("Moving centre of gravity")
	var s := car(plane(0, 0.1))
	run(s, 2.0)
	check(s.cg_shift.length() < 0.003 and s.loose.length() < 0.005, "at a standstill it is where it should be (%.1f mm)" % (s.cg_shift.length() * 1000))
	s.roll_at(20.0)
	run(s, 0.6, 0, 1.0)
	check(s.cg_shift.z < -0.004, "braking moves it %.1f cm forward" % (-s.cg_shift.z * 100))
	s = car(plane(0, 0.1))
	run(s, 0.5)
	run(s, 0.8, 1.0)
	check(s.cg_shift.z > 0.003, "gas moves it %.1f cm back" % (s.cg_shift.z * 100))
	for side in [-1.0, 1.0]:
		s = car(plane(0, 0.1))
		run(s, 0.5)
		s.roll_at(15.0)
		run(s, 1.0, 0.3, 0, 0.12 * side)
		check(s.cg_shift.x * side < -0.004, "a turn to the %s moves it %.1f cm outwards" % ["right" if side > 0 else "left", absf(s.cg_shift.x) * 100])
	# in the air nothing outside pushes: whatever moves inside, the whole must fly on as it was
	s = car(plane(), 40.0)
	s.roll_at(15.0)
	s.ang = Vector3(0.6, 0.1, 0.3)
	run(s, 0.1)
	var v0 := s.vel + s.basis * s.loose_vel * (p.loose_mass / p.mass)
	var t0 := s.vel.length()
	run(s, 1.2)
	var v1 := s.vel + s.basis * s.loose_vel * (p.loose_mass / p.mass)
	var off := Vector2(v1.x - v0.x, v1.z - v0.z).length()
	check(off < 0.6 and absf(v0.y - v1.y - 1.2 * 9.81) < 0.4, "in flight it falls with 1 g (%.2f m/s), sideways only the air slows it (%.2f of %.0f m/s)" % [v0.y - v1.y, off, t0])
	check(s.ang.length() < 0.75, "and does not start to spin by itself (%.2f rad/s)" % s.ang.length())


## It moves like half a ton and more, not like a model car.
func _heft() -> void:
	print("Weight")
	var spin := []
	var slow := []
	for m in [500.0, 780.0, 1200.0]:
		p.mass = m
		var s := car(plane(), 60.0)
		s.roll_at(15.0)
		run(s, 1.0, 1.0)
		spin.append(s.ang.x)
		s = car(plane(0, 0.1))
		run(s, 0.5)
		s.roll_at(60 / 3.6)       # above that the engine is the limit, not the grip
		var t := 0.0
		while s.vx < 100 / 3.6 and t < 30.0:
			s.step(DT, 1, 0, 0)
			t += DT
		slow.append(t)
	p.mass = 780.0
	check(spin[0] > spin[1] and spin[1] > spin[2], "the heavier, the less gas turns it in the air: %.0f, %.0f, %.0f deg/s" % [rad_to_deg(spin[0]), rad_to_deg(spin[1]), rad_to_deg(spin[2])])
	check(slow[0] < slow[1] and slow[1] < slow[2], "and the slower it goes from 60 to 100 km/h: %.1f, %.1f, %.1f s" % slow)
	# landing: it squats, comes back slowly and does not bounce over its ride height
	var s := car(plane(0, 0.3), 1.5)
	var low := 9.0
	var at_low := 0.0
	var back := -1.0
	var over := 0.0
	for i in int(4.0 / DT):
		s.step(DT, 0, 0, 0)
		if s.pos.y < low:
			low = s.pos.y
			at_low = i * DT
			back = -1.0
			over = 0.0
		else:
			over = maxf(over, s.pos.y - p.cg_height)
			if back < 0.0 and s.pos.y > p.cg_height - 0.03:
				back = i * DT - at_low
	check(low < p.cg_height - 0.25, "after 1.5 m it squats %.0f cm" % ((p.cg_height - low) * 100))
	check(back > 0.35 and over < 0.03, "takes %.2f s to rise again, %.0f mm too far" % [back, over * 1000])


func _drops() -> void:
	print("Drops")
	for h in [0.5, 1.5, 3.0, 6.0]:
		var s := car(plane(0, 0.3), h)
		var peak := 0.0
		var comp := 0.0
		var low := 1.0
		var bounce := 0.0
		var hit := false
		for i in int(5.0 / DT):
			s.step(DT, 0, 0, 0)
			peak = maxf(peak, s.accel.y)
			comp = maxf(comp, s.compression(2))
			low = minf(low, s.pos.y)
			if s.fz[0] > 0.0:
				hit = true
			if hit and i > int(1.8 / DT):
				bounce = maxf(bounce, s.pos.y - p.cg_height)
		print("  %.1f m: %.1f g, rear travel used %.0f%%, lowest CG %.2f m" % [h, peak / 9.81, comp * 100, low])
		check(s.basis.y.y > 0.99 and absf(s.pos.y - p.cg_height) < 0.05 and s.speed() < 0.05, "settles")
		check(low > 0.05, "does not fall through")
		check(bounce < 0.25, "does not pogo (%.2f m)" % bounce)


func _slopes() -> void:
	print("Climbing from a standing start, firm sand")
	var reach := []
	for deg in [10, 18, 34]:
		var s := car(plane(tan(deg_to_rad(deg)), 0.15))
		run(s, 0.5)
		var z0 := s.pos.z
		for i in int(8.0 / DT):
			s.step(DT, 0.7, 0.0, 0.0)
		reach.append(z0 - s.pos.z)
		print("  %d deg: %.1f m in 8 s" % [deg, z0 - s.pos.z])
	check(reach[0] > 40, "climbs 10 deg")
	check(reach[1] > 8, "climbs 18 deg")
	check(reach[2] < 5, "34 deg needs a run-up")
	var r := car(plane(tan(deg_to_rad(34)), 0.15))
	run(r, 0.3)
	r.roll_at(24.0)
	run(r, 2.5, 1.0)
	check(-r.pos.z > 25, "with a run-up it gets %.0f m up 34 deg" % -r.pos.z)


func _sand() -> void:
	print("Soft sand")
	var dist := []
	var dug := []
	for soft in [0.1, 1.0]:
		var s := car(plane(0, soft))
		var d := 0.0
		for i in int(4.0 / DT):
			s.step(DT, 1.0, 0, 0)
			d = maxf(d, s.dig[2])
		dist.append(-s.pos.z)
		dug.append(d)
	print("  4 s of full gas: firm %.0f m (dug %.0f mm), soft %.0f m (dug %.0f mm)" % [dist[0], dug[0] * 1000, dist[1], dug[1] * 1000])
	check(dist[1] < dist[0] * 0.8 and dist[1] > 5, "soft sand holds it back but lets it go")
	check(dug[1] > dug[0] * 1.5, "wheels dig in deeper")


func _rollover() -> void:
	print("Rollover")
	var s := car(plane(0, 0.2), 1.5)
	s.vel = Vector3(9, 0, 0)
	s.ang = Vector3(0, 0, -5.0)
	var low := 9.0
	for i in int(6.0 / DT):
		s.step(DT, 0, 0.5, 0)
		low = minf(low, s.pos.y)
	check(s.pos.is_finite() and s.speed() < 0.5, "tumbles and comes to rest (up.y = %.2f, %.2f m/s)" % [s.basis.y.y, s.speed()])
	check(low > 0.1, "frame keeps it above the sand (%.2f m)" % low)


func _rebase() -> void:
	print("Moving origin")
	var g := DuneField.new()
	var a := BuggySim.new(p, g)
	var b := BuggySim.new(p, g)
	a.place(0, 0, 0.4)
	b.place(0, 0, 0.4)
	for i in int(4.0 / DT):
		if i == 200:
			b.rebase(-2048, 1024)
		a.step(DT, 0.6, 0, 0.05)
		b.step(DT, 0.6, 0, 0.05)
	var off := Vector2(a.world_x() - b.world_x(), a.world_z() - b.world_z()).length()
	check(off < 0.1, "same path after a shift of the origin (%.3f m)" % off)


func _world() -> void:
	print("World")
	var g := DuneField.new()
	var g2 := DuneField.new()
	var steep := []
	var jump := 0.0
	var lo := 1e9
	var hi := -1e9
	var same := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in 20000:
		var x := rng.randf_range(-30000, 30000)
		var z := rng.randf_range(-30000, 30000)
		var h := g.height(x, z)
		same = same and h == g2.height(x, z)
		lo = minf(lo, h)
		hi = maxf(hi, h)
		jump = maxf(jump, absf(g.height(x + 0.05, z) - h))
		steep.append(rad_to_deg(acos(g.normal(x, z).y)))
	steep.sort()
	print("  height %.0f .. %.0f m; slope median %.0f, 90%% %.0f, 99%% %.0f, max %.0f deg" % [lo, hi, steep[10000], steep[18000], steep[19800], steep[-1]])
	check(same, "the same seed gives the same world")
	check(jump < 0.08, "no steps in the ground (%.3f m over 5 cm)" % jump)
	check(steep[18000] > 14 and steep[19800] < 42, "slopes are dune-like")
	check(hi - lo > 40, "big height differences")


## A simple driver crosses the desert in several directions.
func _dunes() -> void:
	print("Driving over dunes, 60 s each")
	var g := DuneField.new()
	var usec := 0
	var ticks := 0
	var jumps := 0
	for dir in 6:
		var s := BuggySim.new(p, g)
		var h := dir * TAU / 6.0
		s.place(dir * 700.0, dir * -400.0, h)
		var x0 := s.world_x()
		var z0 := s.world_z()
		var air := 0.0
		var top := 0.0
		var peak := 0.0
		var ok := true
		var flips := 0
		var over := 0.0
		var stuck := 0.0
		var back := 0.0
		var wait := 0.0
		var backed := 0
		for i in int(60.0 / DT):
			var err := wrapf(h - s.heading(), -PI, PI)
			var thr := 1.0 if s.vx < 19.0 else 0.0
			# stuck in soft sand: back out, then take a run-up, as a driver would
			if back > 0.0:
				back -= DT
				s.set_reverse(back > 0.0)
				thr = 0.6
			elif s.speed() < 0.6 and i > 300:
				wait += DT
				if wait > 1.5:
					back = 4.0
					wait = 0.0
					backed += 1
			var t0 := Time.get_ticks_usec()
			s.step(DT, thr, 0.0, HandSteer.angle(s, clampf(err * 2.0, -1, 1)))
			usec += Time.get_ticks_usec() - t0
			ticks += 1
			if s.landing > 0.0:
				jumps += 1
			air = maxf(air, s.air_time)
			top = maxf(top, s.speed())
			peak = maxf(peak, s.accel.length())
			over = over + DT if s.basis.y.y < 0.3 else 0.0
			stuck = stuck + DT if s.speed() < 0.5 else 0.0
			if over > 1.5:
				flips += 1
				over = 0.0
				s.place(s.world_x(), s.world_z(), h)
			var clear := s.pos.y - g.height(s.world_x(), s.world_z())
			ok = ok and s.pos.is_finite() and clear > -0.1 and clear < 25.0
		var dist := Vector2(s.world_x() - x0, s.world_z() - z0).length()
		print("  %3.0f deg: %4.0f m, top %3.0f km/h, longest air %.1f s, peak %.1f g, flips %d, stuck %.1f s, backed out %d" % [rad_to_deg(h), dist, top * 3.6, air, peak / 9.81, flips, stuck, backed])
		check(ok, "stays on the ground and finite")
		check(dist > 250, "gets somewhere")
	check(jumps > 3, "%d jumps" % jumps)
	var cost := float(usec) / ticks
	print("  one 120 Hz tick costs %.0f us (%.1f%% of real time)" % [cost, cost * 0.012])
	check(cost < 2500, "fast enough")
