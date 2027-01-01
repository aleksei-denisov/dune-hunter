extends SceneTree
## What breaks, when, and what it does to the driving. One group: add  -- blows | drive | engine | levels | wear | motor | heat | springs
##   godot --headless --path . --script res://tests/damage_tests.gd

const DT := 1.0 / 120.0
var failures := 0


func _init() -> void:
	var groups := {"blows": _blows, "drive": _drive, "engine": _engine, "levels": _levels, "wear": _wear, "motor": _motor, "heat": _warmth, "springs": _springs}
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


class Stone extends Ground:
	var r := 1.4
	func height(x: float, z: float) -> float:
		var d := ((x - 0.87) * (x - 0.87) + (z + 12.0) * (z + 12.0)) / (r * r)
		return (1.0 - d) * r * WorldField.LYING if d < 1.0 else 0.0


func car(ground: Ground = null, level := Damage.REAL, awd := false, as_sold := false) -> BuggySim:
	var p := BuggyParams.load_json("res://data/vehicles/buggy.json")
	if awd:
		p.drivetrain = "AWD"
		p.center_diff = "locked"
		p.rear_diff = "locked"
	var s := BuggySim.new(p, ground if ground else Ground.new())
	s.harm = Damage.new(level)
	if not as_sold:          # what breaks how is tried on parts as weak as the first ones
		weaken(s.harm)
	s.place(0, 0, 0)
	return s


func weaken(harm: Damage, times := 1.0) -> void:
	for part in harm.strength:
		harm.strength[part] = times / Damage.MADE[part]


func run(s: BuggySim, seconds: float, gas := 0.0, brake := 0.0) -> void:
	for i in int(seconds / DT):
		s.step(DT, gas, brake, 0.0)


func drop(h: float, level := Damage.REAL) -> BuggySim:
	var s := car(null, level)
	s.place(0, 0, 0, h)
	s.roll_at(18)
	run(s, 3.0, 0.5)
	return s


## The strongest setup jumps with the gas open, everything but the shafts is mended in between.
func hard_landings(most: int, shafts := 1.0) -> BuggySim:
	var p := BuggyParams.load_json("res://data/vehicles/buggy.json")
	p.tire_mu_front = 1.3
	p.tire_mu_rear = 1.3
	p.drivetrain = "AWD"
	p.center_diff = "locked"
	p.rear_diff = "locked"
	p.max_torque = 475.0
	p.torque_rpm = 3000.0
	p.final_drive = 5.6
	var s := BuggySim.new(p, Ground.new())
	s.harm = Damage.new()
	weaken(s.harm)
	s.harm.strength.shafts = shafts / Damage.MADE.shafts
	for n in most:
		s.place(0, 0, 0, 2.5)
		s.roll_at(18)
		s.harm.arm.fill(0.0)
		s.harm.shock.fill(1.0)
		s.harm.weeps.fill(0.0)
		run(s, 2.0, 1.0)
		if s.harm.shaft.has(0.0):
			break
	return s


func hit(r: float, v: float, level := Damage.REAL) -> BuggySim:
	var g := Stone.new()
	g.r = r
	var s := car(g, level)
	s.roll_at(v)
	run(s, 2.5, 0.15)
	return s


func _blows() -> void:
	print("Blows")
	check(drop(1.5).harm.is_whole(), "a jump from 1.5 m does no harm")
	var hard := drop(6.0).harm
	check(hard.shock.has(1.0) == false and not hard.is_whole(), "from 6 m every shock suffers")
	check(hard.faults() == drop(6.0).harm.faults(), "the same blow does the same harm")
	check(hit(0.6, 16.0).harm.is_whole(), "a low stone at 58 km/h is swallowed")
	var mid := hit(1.0, 24.0).harm
	check(mid.arm[1] > 0.0 or mid.hole[1] > 0.0, "a knee-high one at 86 km/h bends or punctures the right side")
	check(mid.arm[0] == 0.0 and mid.arm[2] == 0.0, "and leaves the left wheels alone")
	var torn := hit(2.0, 34.0)
	check(torn.harm.foot.has(Damage.NONE), "a big one at 122 km/h tears a wheel off")
	check(torn.pos.is_finite() and torn.vel.is_finite(), "and nothing explodes")
	# hard starts again and again, half shafts carrying everything
	var s := car(null, Damage.REAL, true)
	run(s, 60.0, 1.0)
	check(not s.harm.shaft.has(0.0), "a minute of full gas breaks no half shaft")
	check(hard_landings(30).harm.shaft.count(1.0) == 4, "nor do thirty landings on full gas with locked diffs")
	check(hard_landings(60, 0.6).harm.shaft.has(0.0), "shafts of 60 % strength snap that way")
	_steep()
	_jumps()


## What broke them for the player: all wheels, all locked, a turbo, and uphill on full gas.
func _steep() -> void:
	var f := WorldField.new()
	var c := f.find_region(3, 100, 200)
	var p := BuggyParams.load_json("res://data/vehicles/buggy.json")
	for q in [["tire_mu_front", 1.3], ["tire_mu_rear", 1.3], ["drivetrain", "AWD"], ["center_diff", "locked"], ["rear_diff", "locked"], ["front_diff", "torsen"], ["max_torque", 490.0], ["torque_rpm", 2300.0], ["boost_bar", 0.8], ["clearance", 0.45], ["max_power_hp", 284.0]]:
		p.set(q[0], q[1])
	for k in 400:
		var at := c + Vector2(sin(k * 7.1), cos(k * 3.3)) * 400.0
		var n := f.normal(at.x, at.y, 2.0)
		if n.y < cos(deg_to_rad(20)) and n.y > cos(deg_to_rad(28)):
			var s := BuggySim.new(p, f)
			s.harm = Damage.new()
			s.place(at.x, at.y, atan2(-n.x, n.z), 0.05)
			run(s, 20.0, 1.0)
			check(not s.harm.hits.any(func(q): return q[0] == "shaft"), "a climb with the strongest setup breaks none either")
			return
	check(false, "a steep slope is found")


## As it is sold: built for jumping.
func _jumps() -> void:
	for h: float in [2.0, 4.0]:
		var s := car(null, Damage.REAL, false, true)
		for n in 12:
			s.place(0, 0, 0, h)
			s.roll_at(22)
			run(s, 2.5, 0.6)
		check(s.harm.is_whole(), "a dozen jumps from %.0f m leave it whole" % h)
	var far := car(null, Damage.REAL, false, true)
	for n in 6:
		far.place(0, 0, 0, 14.0)
		far.roll_at(25)
		run(far, 3.0)
	check(not far.harm.is_whole(), "falling from 14 m six times does not (%s)" % ", ".join(far.harm.faults().map(func(f): return f.text)))


func _drive() -> void:
	print("Driving on with it")
	var s := car()
	s.harm.air[1] = 0.0
	s.harm.serial += 1
	s.roll_at(18)
	run(s, 3.0, 0.3)
	var aside := s.pos.x
	check(aside > 0.5, "a flat right front tyre pulls to the right (%.1f m)" % aside)
	s = car()
	s.harm.strain(s, 1, 1.2)
	check(s.harm.foot[1] == Damage.NONE, "a wheel is off")
	run(s, 8.0, 0.6)
	check(s.speed() > 4.0 and s.basis.y.y > 0.7, "on three wheels it still drives: %.0f km/h" % (s.speed() * 3.6))
	s = car()
	s.harm.shaft[2] = 0.0
	s.harm.shaft[3] = 0.0
	run(s, 4.0, 1.0)
	check(s.speed() < 1.0, "with both rear half shafts broken it stays where it is")
	s = car(null, Damage.REAL, true)
	s.harm.shaft[2] = 0.0
	run(s, 6.0, 1.0)
	check(s.speed() > 10.0, "with one of four broken and all wheels driven it goes on: %.0f km/h" % (s.speed() * 3.6))
	var whole := car()
	var soft := car()
	for i in 4:
		soft.harm.shock[i] = 0.05
	var swing := [0.0, 0.0]
	for i in int(4.0 / DT):
		for k in 2:
			var c: BuggySim = [whole, soft][k]
			if i == 0:
				c.place(0, 0, 0, 0.6)
			c.step(DT, 0.0, 0.0, 0.0)
			if i > 180:
				swing[k] += absf(c.vel.y) * DT
	check(swing[1] > swing[0] * 2.0, "without damping it goes on bouncing (%.2f m against %.2f)" % [swing[1], swing[0]])


func _engine() -> void:
	print("Engine without oil")
	var s := car()
	s.harm.oil = 0.05
	var took := 0.0
	var hottest := 0.0
	while took < 240.0 and not s.harm.is_dead():
		run(s, 1.0, 1.0)
		took += 1.0
		hottest = maxf(hottest, s.harm.heat)
	check(s.harm.is_dead() and took > 5.0, "it seizes after %.0f s of full gas, not at once" % took)
	check(s.harm.pressure() == 0.0 or s.rpm == 0.0, "then it stands still")
	s.harm.mend_all()
	s.rebuild()
	s.place(0, 0, 0)
	run(s, 5.0, 1.0)
	check(s.speed() > 12.0, "and after the repair it pulls again")
	s = car()
	run(s, 120.0, 1.0)
	check(s.harm.is_whole(), "a whole engine stands two minutes of full gas (%.0f degrees)" % s.harm.heat)


func stop_from(s: BuggySim, v: float) -> float:
	s.place(0, 0, 0)
	s.roll_at(v)
	var t := 0.0
	while s.speed() > 1.0 and t < 25.0:
		s.step(DT, 0.0, 1.0, 0.0)
		t += DT
	return t


func _wear() -> void:
	print("Brakes, clutch, gearbox, steering, and the next ride")
	var s := car()
	var cold := stop_from(s, 27.0)
	check(s.harm.disc[0] > 60.0 and s.harm.disc[0] < 250.0, "one hard stop warms the front discs to %.0f degrees" % s.harm.disc[0])
	s.harm.disc.fill(700.0)
	var hot := stop_from(s, 27.0)
	check(hot > cold * 1.2, "red hot brakes need %.1f s instead of %.1f" % [hot, cold])
	run(s, 240.0)
	check(s.harm.disc[0] < 250.0 and s.harm.is_whole(), "standing still they cool down, nothing has to be repaired")
	s = car()
	s.harm.strain(s, 1, 0.7)
	for n in 6:
		stop_from(s, 15.0)
	check(s.harm.fluid[0] < 0.25 and s.harm.fluid[1] == 1.0 and s.harm.bite(0) == 0.0, "a torn hose empties the front circuit only")
	s = car()
	run(s, 60.0, 1.0)
	check(s.harm.lining == 1.0, "full gas on the road does not touch the clutch")
	run(s, 100.0, 1.0, 1.0)
	check(s.harm.lining < 0.8 and s.harm.plate > Damage.CHARS, "held on the brake with full gas it burns (%.0f%% left)" % (s.harm.lining * 100.0))
	s = car()
	s.harm.lining = 0.0
	run(s, 6.0, 1.0)
	var weak := s.speed()
	s = car()
	run(s, 6.0, 1.0)
	check(weak < 0.7 * s.speed() and weak > 1.0, "a burnt one hardly pulls: %.0f km/h instead of %.0f" % [weak * 3.6, s.speed() * 3.6])
	s = car()
	s.harm.cogs.fill(0.2)
	run(s, 6.0, 1.0)
	check(s.harm.news.any(func(t): return t.begins_with("Выбивает")) and s.speed() > 5.0, "worn gears jump out, but it drives")
	s = car()
	s.harm.play = 0.04
	s.step(DT, 0.0, 0.0, 0.03)
	for i in 60:
		s.step(DT, 0.0, 0.0, 0.03)
	check(s.rack == 0.0 and s.steer > 0.02, "in the play of the rods the steering does nothing")
	s = hit(2.0, 34.0)
	var file := ConfigFile.new()
	file.parse(_written(s.harm.pack()))
	var next := car()
	next.harm.unpack(file.get_value("damage", "state"))
	next.rebuild()
	# as text: writing rounds the last digit
	check(str(next.harm.faults()) == str(s.harm.faults()) and next.radius == s.radius, "written to the file and read again it is just as broken")
	next = car()
	next.harm.unpack({"arm": "x", "foot": PackedInt32Array([9]), "dents": [1, [2]], "oil": NAN, "lost": 5, "air": PackedFloat64Array([NAN, 1, 1, 1])})
	check(next.harm.is_whole(), "nonsense in the file breaks nothing")


func _written(state: Dictionary) -> String:
	var file := ConfigFile.new()
	file.set_value("damage", "state", state)
	return file.encode_to_text()


func pulls(s: BuggySim, seconds := 6.0) -> float:
	run(s, seconds, 1.0)
	return s.speed()


func _motor() -> void:
	print("What else goes wrong with the engine")
	var fresh := pulls(car())
	var s := car()
	s.harm.cyl[1] = 0.0
	var three := pulls(s)
	check(three < 0.95 * fresh and three > 0.6 * fresh, "on three cylinders: %.0f km/h instead of %.0f" % [three * 3.6, fresh * 3.6])
	s = car()
	s.harm.filter = 0.1
	check(pulls(s) < 0.9 * fresh, "a clogged filter costs power")
	s = car()
	s.harm._snap_belt()
	run(s, 150.0, 1.0)
	check(s.harm.heat > Damage.HOT, "without the fan belt it overheats (%.0f degrees)" % s.harm.heat)
	run(s, 60.0, 1.0)
	check(s.harm.fires_dry() < 1.0, "and goes on until a valve burns")
	s.harm.mend("engine")
	check(s.harm.is_whole() and not s.harm.lost.has("belt"), "the engine job puts all of it right")
	s = car()
	s.p.boost_bar = 0.9
	run(s, 4.0, 1.0)
	var blown := s.boost
	s.harm.turbine = 0.0
	run(s, 4.0, 1.0)
	check(blown > 0.3 and s.boost < 0.05, "a burnt turbo makes no boost")
	_misses()


## One cylinder after the other falls out.
func _misses() -> void:
	var s := car()
	run(s, 3.0)
	var idle := s.rpm
	s.harm.lead[1] = 0.0
	run(s, 10.0)
	check(not s.harm.stalled and s.rpm < 0.97 * idle, "three cylinders idle, but lower and uneven (%.0f and %.0f)" % [s.rpm, idle])
	s.harm.lead[3] = 0.0
	var two := pulls(s, 8.0)
	check(two > 2.0 and not s.harm.stalled, "two still pull on the gas: %.0f km/h" % (two * 3.6))
	run(s, 40.0, 0.0, 1.0)
	check(s.harm.stalled and s.rpm == 0.0, "but die at idle")
	run(s, 0.8, 0.5)
	check(s.rpm > 100.0 and s.rpm < 400.0, "gas turns the starter (%.0f rpm)" % s.rpm)
	run(s, 4.0, 1.0)
	check(not s.harm.stalled and s.speed() > 1.0, "and it catches again")
	s.harm.cyl[0] = 0.0
	run(s, 30.0, 1.0)
	check(s.harm.stalled and s.speed() < 1.0, "on one it stops, however long the starter turns")
	s.harm.cyl.fill(0.0)
	s.harm.heat = 130.0
	var before := s.harm.heat
	run(s, 20.0, 1.0)
	check(s.harm.heat < before and s.harm.power() == 0.0, "with none it makes neither power nor heat")
	check(s.harm.jobs() == (["engine"] as Array[String]), "it is on the sheet")
	s.harm.mend("engine", ["leads"])
	check(s.harm.stalled and s.harm.faults().size() == 1 and s.harm.faults()[0].key == "valves", "only the leads are put back: the valves stay burnt")
	s.harm.mend("engine", ["valves"])
	run(s, 3.0, 1.0)
	check(s.harm.is_whole() and s.speed() > 3.0, "with the valves as well it runs")


func _warmth() -> void:
	print("Heat and water")
	_puddles()
	var s := car(null, Damage.REAL, false, true)
	run(s, 300.0)
	check(s.harm.heat > 60.0 and s.harm.heat < 95.0, "at idle %.0f degrees" % s.harm.heat)
	run(s, 400.0, 0.45)
	check(s.harm.heat > 70.0 and s.harm.heat < 105.0, "on an easy ride %.0f" % s.harm.heat)
	run(s, 500.0, 1.0)
	check(s.harm.heat > 95.0 and s.harm.heat < Damage.HOT and s.harm.is_whole(), "flat out %.0f, and nothing suffers" % s.harm.heat)
	var t := s.harm.heat
	s.harm.stalled = true
	s.harm.cyl.fill(0.0)
	run(s, 300.0)
	check(s.harm.heat < t - 10.0 and s.harm.heat > 50.0, "switched off it cools slowly: %.0f after five minutes" % s.harm.heat)
	s = car(null, Damage.REAL, false, true)
	s.p.boost_bar = 0.9
	run(s, 400.0, 1.0)
	check(s.harm.heat > 95.0 and s.harm.heat < Damage.HOT, "with a turbo flat out %.0f" % s.harm.heat)
	s.harm._snap_belt()
	var most := 0.0
	var sick := 0.0
	for n in 240:
		run(s, 1.0, 1.0)
		most = maxf(most, s.harm.heat)
		if sick == 0.0 and s.harm.fires() < 1.0:
			sick = n
	check(most < 185.0 and sick > 30.0 and s.harm.fires() < 0.8, "without the belt: valves suffer after %.0f s, after four minutes %.1f cylinders are left, never above %.0f" % [sick, s.harm.fires() * 4.0, most])


class Lake extends Ground:
	var deep := 1.0
	var every := 0.0
	func surface(x: float, z: float, h: float, up: float, out: Surface) -> void:
		super(x, z, h, up, out)
		out.pool = deep if every == 0.0 or fposmod(z, every) < 6.0 else 0.0


func _puddles() -> void:
	var l := Lake.new()
	l.every = 60.0
	var s := car(l, Damage.REAL, false, true)
	s.roll_at(16)
	run(s, 60.0, 0.5)
	check(s.harm.fires() == 1.0, "a puddle now and then does not reach the plugs (%.2f)" % s.harm.damp[0])
	l = Lake.new()
	s = car(l, Damage.REAL, false, true)
	s.harm.damp.fill(0.7)
	check(is_equal_approx(s.harm.fires(), 0.5) and s.harm.is_whole(), "soaked: the lower plug of each side is out")
	l.deep = 0.0
	run(s, 30.0, 0.3)
	check(s.harm.fires() == 1.0 and s.harm.is_whole(), "they dry by themselves")


func _springs() -> void:
	print("What else goes wrong with the suspension")
	var s := car()
	run(s, 2.0)
	var level := s.ext[1]
	s.harm.coil[1] = 0.0
	run(s, 3.0)
	check(s.ext[1] < level - 0.03, "a broken spring lets its corner down by %.0f cm" % ((level - s.ext[1]) * 100.0))
	s.harm.mount[1] = 0.0
	run(s, 3.0)
	check(s.ext[1] < s.p.bump_stop_length + 0.02 and s.pos.is_finite(), "a coil-over torn off leaves it on the bump stop")
	s.roll_at(15)
	run(s, 4.0, 0.3)
	check(s.basis.y.y > 0.8 and s.speed() > 5.0, "it can be driven like that")
	s = car()
	s.harm.rod[1] = 0.0
	s.roll_at(10)
	for i in 240:
		s.step(DT, 0.3, 0.0, 0.25)
	var half := absf(s.yaw_rate)
	var both := car()
	both.roll_at(10)
	for i in 240:
		both.step(DT, 0.3, 0.0, 0.25)
	check(half < 0.95 * absf(both.yaw_rate) and half > 0.05, "with one tie rod broken it still turns, but worse (%.2f and %.2f rad/s)" % [half, absf(both.yaw_rate)])
	s = car()
	s.harm.bearing[2] = 0.3
	s.roll_at(20)
	var far := 0.0
	while far < 20000.0 and s.harm.foot[2] == Damage.WHOLE:
		run(s, 1.0, 0.5)
		far += s.speed()
	check(far > 500.0 and far < 20000.0, "a dry hub loses its wheel after %.1f km" % (far / 1000.0))
	check(s.harm.faults().any(func(q): return q.wheel == 2), "and it is on the sheet")
	s.harm.mend_all()
	check(s.harm.is_whole(), "repaired")
	s = car()
	for n in 12:
		s.place(0, 0, 0, 7.0)
		run(s, 2.0)
	check(s.harm.coil.has(0.0) or s.harm.mount.has(0.0), "a dozen drops from 7 m break a spring or its mount")


func _levels() -> void:
	print("Levels and repair")
	var none := hit(2.0, 34.0, Damage.OFF)
	check(none.harm.is_whole(), "switched off nothing breaks")
	var bare := Stone.new()
	bare.r = 2.0
	var plain := car(bare)
	plain.harm = null
	plain.roll_at(34.0)
	run(plain, 2.5, 0.15)
	check(plain.pos.is_equal_approx(none.pos), "and it drives exactly as before")
	var worst := 0
	for v in [24.0, 34.0, 45.0]:
		worst += int(hit(2.0, v, Damage.GENTLE).harm.foot.has(Damage.NONE))
	check(worst == 0, "gentle: no wheel comes off")
	var g := Stone.new()
	g.r = 1.4
	var tough := car(g)
	for part in tough.harm.strength:
		tough.harm.strength[part] = 4.0 / Damage.MADE[part]
	tough.roll_at(24.0)
	run(tough, 2.5, 0.15)
	check(tough.harm.is_whole() and not hit(1.4, 24.0).harm.is_whole(), "four times as strong it takes a stone that breaks the factory one")
	tough.harm.strengthen("arms", NAN)
	tough.harm.strengthen("wings", 2.0)
	tough.harm.strengthen("arms", 99)
	check(tough.harm.strength.arms == 4.0 and tough.harm.strength.size() == 7 and tough.harm.copy().strength == tough.harm.strength, "nonsense is not taken")
	var s := hit(2.0, 34.0)
	var frozen := s.harm.copy()
	check(not frozen.is_whole() and frozen.faults() == s.harm.faults(), "a copy for the proving ground is just as broken")
	var before := frozen.faults()
	var c := car()
	c.harm = frozen
	c.rebuild()
	c.place(0, 0, 0, 8.0)
	run(c, 3.0, 0.5)
	check(frozen.faults() == before, "and does not get worse there")
	var guard := 0
	while not s.harm.jobs().is_empty() and guard < 10:
		s.harm.mend(s.harm.jobs()[0])
		guard += 1
	check(s.harm.is_whole() and s.harm.faults().is_empty(), "job by job everything is repaired (%d jobs)" % guard)
	var fresh := car()
	s.rebuild()
	s.ground = fresh.ground
	s.place(0, 0, 0)
	run(s, 1.0)
	for x in [s, fresh]:
		x.place(0, 0, 0)
		x.roll_at(5.0)
	run(s, 5.0, 1.0)
	run(fresh, 5.0, 1.0)
	check(absf(s.speed() - fresh.speed()) < 0.3, "it runs like a new one (%.1f and %.1f m/s)" % [s.speed(), fresh.speed()])
