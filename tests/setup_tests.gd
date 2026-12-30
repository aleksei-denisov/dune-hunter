extends SceneTree
## Checks of everything the setup window can change. Groups: steer | diffs | engine | live | fuzz
##   godot --headless --path . --script res://tests/setup_tests.gd -- diffs

const DT := 1.0 / 120.0
var failures := 0


func _init() -> void:
	var groups := {"steer": _steer, "diffs": _diffs, "engine": _engine, "live": _live, "fuzz": _fuzz, "bench": _bench}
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


func params(changes := {}) -> BuggyParams:
	var p := BuggyParams.load_json("res://data/vehicles/buggy.json")
	for k in changes:
		p.set(k, changes[k])
	return p


func car(p: BuggyParams, g: Ground = null, speed := 0.0) -> BuggySim:
	if g == null:
		g = Ground.new()
		g.soft = 0.15
	var s := BuggySim.new(p, g)
	s.place(0, 0, 0)
	for i in 90:
		s.step(DT, 0, 0, 0)
	if speed > 0.0:
		s.roll_at(speed)
	return s


## Side slope of loose ice under the left wheels, grip under the right ones.
class Split extends Ground:
	func softness(x: float, z: float) -> float:
		return 1.0 if (x < 0.0) else 0.0


## The left wheels hang over a trench.
class Trench extends Ground:
	var deep := 0.0
	func height(x: float, z: float) -> float:
		return -deep if x < -0.55 and z > -0.4 else 0.0


func _steer() -> void:
	print("Realistic steering")
	for v in [14.0, 30.0]:
		var ends := []
		for side in [-1.0, 1.0]:
			var s := car(params(), null, v)
			var w := SteeringWheel.new()
			for i in int(1.5 / DT):
				s.step(DT, 0.3, 0, w.update(s, side, true, DT))
			ends.append([s.steer, s.pos.x, s.heading()])
		check(ends[1][0] > 0.55 and ends[0][0] < -0.55, "at %.0f km/h the wheels reach full lock (%.0f deg)" % [v * 3.6, rad_to_deg(ends[1][0])])
		check(ends[1][2] > 0.2 and absf(ends[0][1] + ends[1][1]) < 0.3, "it turns %.0f deg in 1.5 s, both sides alike" % rad_to_deg(ends[1][2]))
	var s := car(params(), null, 15.0)
	var w := SteeringWheel.new()
	for i in int(0.6 / DT):
		s.step(DT, 0.3, 0, w.update(s, 1.0, true, DT))
	for i in int(1.0 / DT):
		s.step(DT, 0.3, 0, w.update(s, 0.0, true, DT))
	check(absf(s.steer) < 0.05, "let go, the wheel comes back to %.1f deg" % rad_to_deg(s.steer))
	# handbrake turn, then hands off: the wheels must turn into the slide by themselves
	s = car(params(), null, 15.0)
	w = SteeringWheel.new()
	var beta := 0.0
	var counter := 0.0
	for i in int(5.0 / DT):
		s.handbrake = 1.0 if i > 30 and i < 80 else 0.0
		s.step(DT, 0.4, 0, w.update(s, 1.0 if i < 80 else 0.0, true, DT))
		beta = maxf(beta, absf(s.drift_angle()))
		counter = minf(counter, s.steer)
	check(beta > deg_to_rad(18), "slides at %.0f deg" % rad_to_deg(beta))
	check(counter < deg_to_rad(-12), "countersteers by itself to %.0f deg" % rad_to_deg(counter))
	check(absf(s.drift_angle()) < 0.08 and s.basis.y.y > 0.9, "and straightens out")
	# a held key wins against the self-steering
	s = car(params(), null, 15.0)
	w = SteeringWheel.new()
	for i in int(0.9 / DT):
		s.handbrake = 1.0 if i > 30 and i < 80 else 0.0
		s.step(DT, 0.4, 0, w.update(s, 1.0, true, DT))
	check(s.steer > 0.5, "held in the slide it stays at %.0f deg" % rad_to_deg(s.steer))
	# more caster, faster return
	var back := []
	for trail in [0.01, 0.08]:
		s = car(params({"caster_trail": trail}), null, 12.0)
		w = SteeringWheel.new()
		for i in int(0.5 / DT):
			s.step(DT, 0.3, 0, w.update(s, 1.0, true, DT))
		var t := 0.0
		while s.steer > 0.1 and t < 3.0:
			s.step(DT, 0.3, 0, w.update(s, 0.0, true, DT))
			t += DT
		back.append(t)
	check(back[1] < back[0], "more caster returns faster (%.2f s against %.2f s)" % [back[1], back[0]])


func _pull(p: BuggyParams, g: Ground, on := true, time := 3.0, gas := 0.6) -> Dictionary:
	var s := car(p, g)
	s.diff_on = [on, on, on]
	if g is Trench:       # opens under a buggy that already stands
		g.deep = 3.0
	var dw := 0.0
	var axles := 0.0
	for i in int(time / DT):
		s.step(DT, gas, 0, 0)
		if i > 60:
			dw = maxf(dw, absf(s.omega[2] - s.omega[3]))
			axles = maxf(axles, absf((s.omega[0] + s.omega[1]) * 0.9 - (s.omega[2] + s.omega[3])) * 0.5)
	return {"dist": Vector2(s.pos.x, s.pos.z).length(), "dw": dw, "axles": axles}


func _diffs() -> void:
	print("Differentials, left wheels on loose sand, right on firm")
	var split := Split.new()
	var got := {}
	for kind in ["open", "viscous", "torsen", "lsd", "locked"]:
		got[kind] = _pull(params({"rear_diff": kind, "lsd_preload": 40.0, "lsd_power": 0.15, "torsen_bias": 1.8, "soft_grip_loss": 0.75}), split, true, 3.0, 1.0)
		print("  %-8s %.1f m, left/right difference up to %.1f rad/s" % [kind, got[kind].dist, got[kind].dw])
	check(got.locked.dw < 0.1, "locked: both wheels at one speed")
	check(got.open.dw > 3.0, "open: one wheel spins away")
	for kind in ["viscous", "torsen", "lsd"]:
		check(got[kind].dw < got.open.dw * 0.8 and got[kind].dw > got.locked.dw, "%s is between open and locked" % kind)
	check(got.locked.dist > got.open.dist, "locked pulls better than open")
	var off := _pull(params({"rear_diff": "locked", "soft_grip_loss": 0.75}), split, false, 3.0, 1.0)
	check(absf(off.dist - got.open.dist) < 0.3 and off.dw > 3.0, "switched off it works like an open one")
	print("Rear left wheel in the air over a trench, standing on the other three")
	var air := {}
	for kind in ["open", "torsen", "locked"]:
		air[kind] = _pull(params({"rear_diff": kind, "front_weight": 0.6}), Trench.new(), true, 1.5)
	check(air.locked.dw < 0.1 and air.torsen.dw > 5.0, "torsen lets a hanging wheel spin (%.0f rad/s), a locker does not" % air.torsen.dw)
	print("All-wheel drive")
	var firm := Ground.new()
	firm.soft = 0.6
	firm.slope = 0.2
	var awd := {}
	for kind in ["open", "viscous", "torsen", "lsd", "locked"]:
		awd[kind] = _pull(params({"drivetrain": "AWD", "awd_front_split": 0.5, "center_diff": kind, "max_torque": 540.0, "max_power_hp": 400.0}), firm)
		print("  centre %-8s %.1f m, front/rear difference up to %.1f rad/s" % [kind, awd[kind].dist, awd[kind].axles])
	check(awd.locked.axles < 0.1 and awd.open.axles > 1.0, "centre locker ties the axles together")
	var rwd := _pull(params({"max_torque": 540.0, "max_power_hp": 400.0}), firm)
	check(awd.locked.dist > rwd.dist * 1.3, "uphill in soft sand AWD goes %.0f m, RWD %.0f m" % [awd.locked.dist, rwd.dist])
	var all := car(params({"drivetrain": "AWD", "front_diff": "locked", "center_diff": "locked", "rear_diff": "locked"}), split)
	var worst := 0.0
	for i in 480:
		all.step(DT, 1.0, 0, 0)
		var a := [all.omega[0] * 0.9, all.omega[1] * 0.9, all.omega[2], all.omega[3]]
		worst = maxf(worst, a.max() - a.min())
	check(worst < 0.2, "all three locked: four wheels as one (%.2f rad/s apart)" % worst)
	check(absf(all.rot.length() - 1.0) < 0.001 and all.vx > 5, "and it drives, %.0f km/h" % (all.vx * 3.6))
	# locked rear turns wider at a crawl
	var turn := {}
	for kind in ["open", "locked"]:
		var s := car(params({"rear_diff": kind}), null, 3.0)
		for i in 360:
			s.step(DT, 0.25, 0, 0.5)
		turn[kind] = absf(s.heading())
	check(turn.locked < turn.open, "a locked rear axle turns less (%.0f against %.0f deg)" % [rad_to_deg(turn.locked), rad_to_deg(turn.open)])


func _sprint(p: BuggyParams, to := 100.0) -> float:
	var s := car(p)
	var t := 0.0
	while s.vx < to / 3.6 and t < 30.0:
		s.step(DT, 1.0, 0, 0)
		t += DT
	return t


func _engine() -> void:
	print("Engine, turbo, gears")
	for want in [[225.0, 166.0, 6800.0], [500.0, 450.0, 7500.0], [120.0, 80.0, 6000.0]]:
		var p := params({"max_torque": want[0], "max_power_hp": want[1], "redline": want[2]})
		var k := p.peaks()
		check(absf(k[0] - want[0]) < 3 and absf(k[2] / want[1] - 1.0) < 0.05, "asked %d Nm %d hp, engine makes %d Nm %d hp" % [want[0], want[1], k[0], k[2]])
	check(params({"max_torque": 150.0, "max_power_hp": 600.0}).peaks()[2] < 150, "power the torque cannot give is not made up")
	var turbo := params({"boost_bar": 1.0})
	check(turbo.peaks()[2] > params().peaks()[2] * 1.6, "1 bar: %d hp" % turbo.peaks()[2])
	var lag := {}
	for l in [0.1, 1.0]:
		var s := car(params({"boost_bar": 1.0, "boost_lag": l}), null, 16.0)
		var t := 0.0
		while s.boost < 0.6 and t < 10.0:
			s.step(DT, 1.0, 0, 0)
			t += DT
		lag[l] = t
	check(lag[1.0] > lag[0.1] + 0.3, "turbo lag: 0.6 bar after %.1f s or %.1f s" % [lag[0.1], lag[1.0]])
	var base := _sprint(params())
	var strong := _sprint(params({"drivetrain": "AWD", "max_torque": 450.0, "max_power_hp": 400.0}))
	check(strong < base * 0.75, "0-100: factory %.1f s, 400 hp AWD %.1f s" % [base, strong])
	var top := {}
	for fd in [4.6, 8.0]:
		var s := car(params({"final_drive": fd}))
		var hi := 0.0
		for i in int(25.0 / DT):
			s.step(DT, 1.0, 0, 0)
			hi = maxf(hi, s.rpm)
		top[fd] = s.vx * 3.6
		check(hi < s.p.redline + 301, "rev limiter holds (%.0f rpm)" % hi)
	check(top[8.0] < top[4.6] - 20, "short final drive: %.0f instead of %.0f km/h" % [top[8.0], top[4.6]])
	for gears in [[2.8, 1.6, 1.0], [3.6, 2.5, 1.9, 1.5, 1.2, 1.0], [4.5, 1.5, 0.7]]:
		var s := car(params({"gears": gears}))
		var shifts := 0
		var last := 1
		for i in int(20.0 / DT):
			s.step(DT, 1.0, 0, 0)
			if s.gear != last:
				shifts += 1
				last = s.gear
		check(shifts <= gears.size() + 1 and s.vx > 15, "%d gears: %d shifts without hunting, %.0f km/h" % [gears.size(), shifts, s.vx * 3.6])


func _live() -> void:
	print("Changes while standing and driving")
	var s := car(params())
	var y0 := s.pos.y
	s.p.clearance = 0.55
	s.rebuild()
	for i in 360:
		s.step(DT, 0, 0, 0)
	check(absf(s.pos.y - y0 - 0.15) < 0.02 and s.speed() < 0.02, "clearance +15 cm lifts it %.0f cm" % ((s.pos.y - y0) * 100))
	s.p.clearance = 0.25
	s.rebuild()
	for i in 360:
		s.step(DT, 0, 0, 0)
	check(absf(s.pos.y - s.p.cg_height) < 0.03, "and lowers it again (%.2f m)" % s.pos.y)
	var dive := {}
	for k in [6000.0, 30000.0]:
		var c := car(params({"spring_front": k, "spring_rear": k}), null, 20.0)
		var low := 0.0
		for i in 90:
			c.step(DT, 0, 1.0, 0)
			low = maxf(low, c.basis.z.y)
		dive[k] = low
	check(dive[30000.0] < dive[6000.0] * 0.7, "stiff springs dive %.1f deg, soft ones %.1f" % [rad_to_deg(dive[30000.0]), rad_to_deg(dive[6000.0])])
	var bounce := {}
	for r in [300.0, 3000.0]:
		var c := BuggySim.new(params({"damper_rebound_front": r, "damper_rebound_rear": r}), Ground.new())
		c.place(0, 0, 0, 1.0)
		var up := 0.0
		for i in 600:
			c.step(DT, 0, 0, 0)
			if i > 90:
				up = maxf(up, c.vel.y)
		bounce[r] = up
	check(bounce[3000.0] < bounce[300.0] * 0.6, "firm rebound: comes back up at %.2f m/s, soft at %.2f" % [bounce[3000.0], bounce[300.0]])
	print("Saving")
	var file := "user://test_setups.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var p := params()
	var a := SetupStore.new(p, Garage.keys(), file, Garage.limits())
	p.boost_bar = 0.8
	p.gears.append(0.9)
	p.rear_diff = "torsen"
	p.real_steering = false
	a.keep_current(p)
	a.save_slot("Моя 2", p)
	var q := params()
	var b := SetupStore.new(q, Garage.keys(), file, Garage.limits())
	b.load_current(q)
	check(q.boost_bar == 0.8 and q.gears.size() == 5 and q.rear_diff == "torsen" and not q.real_steering, "settings survive a restart")
	check(b.find("Моя 1") == null and b.find("Моя 2") != null, "own slots")
	b.apply(q, {})
	check(q.gears.size() == 4 and b.changed(q).is_empty(), "back to factory")
	b.apply(q, {"gears": "x", "mass": 5, "clearance": "y", "redline": 7000})
	check(q.gears.size() == 4 and q.mass == 450 and q.clearance == 0.4 and q.redline == 7000, "damaged values are skipped, impossible ones brought into range")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	# start on firm level sand, as the game does: rear drive cannot leave a soft slope
	var field := DuneField.new()
	var at := Vector2(300, 200)
	while field.softness(at.x, at.y) > 0.25 or field.normal(at.x, at.y, 2.0).y < 0.997:
		at.x += 7.0
	for name in a.presets:
		var unknown: Array = a.presets[name].keys().filter(func(k): return not a.factory.has(k))
		check(unknown.is_empty(), "preset %s has known settings only" % name)
		b.apply(q, a.presets[name])
		var c := BuggySim.new(q, DuneField.new())
		c.place(at.x, at.y, 1.0)
		var flips := 0
		for i in int(20.0 / DT):
			c.step(DT, 1.0 if c.vx < 18 else 0.0, 0, HandSteer.angle(c, clampf(wrapf(1.0 - c.heading(), -PI, PI) * 2, -1, 1)))
			if c.basis.y.y < 0 and c.speed() < 1:
				flips += 1
				c.place(c.world_x(), c.world_z(), 1.0)
		var d := Vector2(c.world_x() - at.x, c.world_z() - at.y).length()
		check(c.pos.is_finite() and d > 100, "%s: %.0f m over dunes in 20 s, %d flips" % [name, d, flips])


## The test track has to tell setups apart the way a real one does.
func _bench() -> void:
	print("Test track of the setup screen")
	var tried := {"factory": {}, "stiff": {"spring_front": 20000.0, "spring_rear": 24000.0}, "heavy": {"mass": 1900.0}, "weak brakes": {"brake_force": 4500.0}, "strong": {"max_torque": 480.0, "max_power_hp": 380.0}, "long travel": {"travel_front": 0.75, "travel_rear": 0.84}}
	var out := {}
	for n in tried:
		var p := params()
		for k in tried[n]:
			p.set(k, tried[n][k])
		out[n] = {}
		for k in Bench.KINDS:
			out[n].merge(Bench.measure(k, p))
	var f: Dictionary = out["factory"]
	check(out["stiff"].roll < f.roll - 0.5, "stiffer springs lean less: %.1f against %.1f degrees" % [out["stiff"].roll, f.roll])
	check(out["heavy"].to60 > f.to60 + 0.3 and out["heavy"].stop > f.stop, "a heavy one is slower: %.1f against %.1f s" % [out["heavy"].to60, f.to60])
	check(out["weak brakes"].stop > f.stop * 1.2, "weak brakes need longer: %.1f against %.1f m" % [out["weak brakes"].stop, f.stop])
	check(out["strong"].top > f.top + 6.0, "more power is faster: %.0f against %.0f km/h" % [out["strong"].top, f.top])
	check(out["long travel"].spare > f.spare + 10.0, "more travel leaves more to spare: %.0f against %.0f %%" % [out["long travel"].spare, f.spare])
	var again := Bench.measure("jump", params())
	check(is_equal_approx(again.hit, f.hit) and is_equal_approx(again.spare, f.spare), "the same setup gives the same figures")
	var run := Bench.Run.new("start", params())
	run.sim.roll_at(f.top / 3.6 * 0.95)
	run.sim.gear = run.sim.p.gears.size()
	for i in 120 * 15:
		run.step()
	check(absf(run.sim.vx * 3.6 - f.top) < 10.0, "top speed %.0f km/h, driven %.0f" % [f.top, run.sim.vx * 3.6])


## Any combination the sliders allow has to stay finite, settle and drive.
func _fuzz() -> void:
	print("Random settings from the whole range")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var field := DuneField.new()
	var broken := 0
	var restless := 0
	var fast := 0.0
	var rows := []
	for t in [Garage.SUSPENSION, Garage.ENGINE, Garage.DRIVE, Garage.STEERING]:
		for r in t:
			if r.size() > 1:
				rows.append(r)
	for n in 60:
		var p := params()
		for r in rows:
			var edge := rng.randf()
			p.set(r[0], r[2] if edge < 0.2 else (r[3] if edge > 0.8 else rng.randf_range(r[2], r[3])))
		p.drivetrain = Garage.DRIVES.keys()[rng.randi() % 3]
		for d in ["front_diff", "center_diff", "rear_diff"]:
			p.set(d, Garage.DIFFS.keys()[rng.randi() % 5])
		p.final_drive = rng.randf_range(2.5, 8.0)
		var flat := car(p)
		for i in 480:
			flat.step(DT, 0, 0, 0)
		if flat.speed() > 0.05 or flat.basis.y.y < 0.98 or flat.ang.length() > 0.05:
			restless += 1
			print("  restless #%d: %.2f m/s, up %.2f, clearance %.2f, travel %.2f/%.2f" % [n, flat.speed(), flat.basis.y.y, p.clearance, p.travel_front, p.travel_rear])
		var s := BuggySim.new(p, field)
		s.place(n * 211.0, n * -97.0, n)
		var w := SteeringWheel.new()
		for i in int(8.0 / DT):
			var hands := signf(sin(i * 0.013 + n)) if i % 300 < 120 else 0.0
			s.handbrake = 1.0 if i % 500 > 460 else 0.0
			s.step(DT, 1.0, 1.0 if i % 700 > 620 else 0.0, w.update(s, hands, true, DT))
			fast = maxf(fast, s.speed())
			var clear := s.pos.y - field.height(s.world_x(), s.world_z())
			if not s.pos.is_finite() or not s.ang.is_finite() or s.speed() > 90 or clear < -0.3 or s.ang.length() > 40:
				broken += 1
				print("  broken #%d at %.1f s: %.0f m/s, spin %.0f, clear %.2f" % [n, i * DT, s.speed(), s.ang.length(), clear])
				break
	check(broken == 0, "60 buggies over dunes for 8 s each, fastest %.0f km/h" % (fast * 3.6))
	check(restless == 0, "all stand still on flat ground")
