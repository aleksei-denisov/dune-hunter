extends SceneTree
## Stays on its wheels and above the ground. One group: add  -- hills | hold | ground | stones
##   godot --headless --path . --script res://tests/stability_tests.gd

const DT := 1.0 / 120.0
var failures := 0


func _init() -> void:
	var groups := {"hills": _hills, "hold": _hold, "ground": _ground, "stones": _stones}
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


## The hardest pulling setup the garage offers: all the grip, all-wheel drive, locked.
func strong() -> BuggyParams:
	var p := BuggyParams.load_json("res://data/vehicles/buggy.json")
	p.tire_mu_front = 1.3
	p.tire_mu_rear = 1.3
	p.drivetrain = "AWD"
	p.center_diff = "locked"
	p.rear_diff = "locked"
	p.front_diff = "torsen"
	p.max_torque = 475.0
	p.torque_rpm = 3000.0
	p.final_drive = 5.6
	p.clearance = 0.45
	return p


## Full gas uphill with the wheel on the lock, from a standing start, in real country.
func _hills() -> void:
	print("Full gas and full lock on 12 .. 30 degree slopes")
	var f := WorldField.new()
	var setups := {"factory": BuggyParams.load_json("res://data/vehicles/buggy.json"), "strongest": strong()}
	for name in setups:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var runs := 0
		var rolled := 0
		for n in 42:
			var c := f.find_region(n % 6, rng.randf_range(-6000, 6000), rng.randf_range(-6000, 6000))
			var spot := Vector2.INF
			for k in 60:
				var at := c + Vector2(rng.randf_range(-400, 400), rng.randf_range(-400, 400))
				var up := f.normal(at.x, at.y, 2.0).y
				if up < cos(deg_to_rad(12)) and up > cos(deg_to_rad(30)):
					spot = at
					break
			if spot == Vector2.INF:
				continue
			var slope := f.normal(spot.x, spot.y, 2.0)
			var s := BuggySim.new(setups[name], f)
			s.place(spot.x, spot.y, atan2(-slope.x, slope.z), 0.05)
			var w := SteeringWheel.new()
			runs += 1
			for i in int(5.0 / DT):
				s.step(DT, 1.0 if i > 60 else 0.0, 0.0, w.update(s, 1.0 if n % 2 == 0 else -1.0, true, DT))
				if s.basis.y.dot(f.normal(s.world_x(), s.world_z(), 1.5)) < 0.25:
					rolled += 1
					break
		check(runs > 20 and rolled <= runs / 8, "%s setup: %d of %d turn over" % [name, rolled, runs])


## One boulder on an even plain.
class Stone extends Ground:
	var r := 1.4
	var side := 0.87          # m from the middle of the buggy: under its right wheels
	func height(x: float, z: float) -> float:
		var d := ((x - side) * (x - side) + (z + 12.0) * (z + 12.0)) / (r * r)
		return (1.0 - d) * r * WorldField.LYING if d < 1.0 else 0.0


## A heavy buggy swallows a stone with its suspension and stays down after a jump.
func _stones() -> void:
	print("Stones and landings")
	var setups := {"factory": BuggyParams.load_json("res://data/vehicles/buggy.json"), "strongest": strong()}
	for name in setups:
		var p: BuggyParams = setups[name]
		for v in [16.0, 24.0]:
			var g := Stone.new()
			var s := BuggySim.new(p, g)
			s.place(0, 0, 0)
			s.roll_at(v)
			var lean := 0.0
			var rise := 0.0
			var air := 0.0
			for i in int(2.6 / DT):
				s.step(DT, 0.15, 0, 0)
				lean = maxf(lean, rad_to_deg(acos(clampf(s.basis.y.y, -1, 1))))
				rise = maxf(rise, s.pos.y - p.cg_height)
				air = maxf(air, s.air_time)
			check(lean < 30.0 and rise < 0.35 and air < 0.05, "%s, a stone of %.0f cm under one side at %.0f km/h: leans %.0f deg, rises %.0f cm, flies %.2f s" % [name, g.r * WorldField.LYING * 100, v * 3.6, lean, rise * 100, air])
		for h in [1.5, 4.0]:
			var s := BuggySim.new(p, Ground.new())
			s.place(0, 0, 0, h)
			s.roll_at(18.0)
			var down := false
			var off := 0.0
			var up := 0.0
			for i in int(4.0 / DT):
				s.step(DT, 0.1, 0, 0)
				down = down or s.fz[0] > 1000.0
				if down:
					off = maxf(off, s.air_time)
					up = maxf(up, s.vel.y)
			check(off < 0.05 and up < 1.6, "%s, from %.1f m: stays on the ground, comes up with %.1f m/s" % [name, h, up])


func _hold() -> void:
	print("Even slopes with the strongest setup")
	for deg in [0, 15, 28]:
		var worst := 1.0
		for speed in [0.0, 10.0, 20.0]:
			var g := Ground.new()
			g.slope = tan(deg_to_rad(deg))
			var s := BuggySim.new(strong(), g)
			s.place(0, 0, 0)
			s.roll_at(speed)
			var w := SteeringWheel.new()
			for i in int(6.0 / DT):
				s.step(DT, 1.0, 0.0, w.update(s, 1.0, true, DT))
				worst = minf(worst, s.basis.y.dot(g.normal(0, 0)))
		check(worst > 0.95, "%d deg: leans %.0f deg at most and slides" % [deg, rad_to_deg(acos(worst))])


func _ground() -> void:
	print("Nothing gets through the ground")
	var p := strong()
	for deg in [0, 30, 55]:
		var low := 9.0
		for k in 6:
			var g := Ground.new()
			g.slope = tan(deg_to_rad(deg))
			var s := BuggySim.new(p, g)
			s.place(0, 0, 0, 2.0)
			s.rot = Quaternion(Vector3(1, 0.3 * k, 0.5).normalized(), k * 1.1)
			s.basis = Basis(s.rot)
			s.vel = Vector3(3, -30, -28)
			for i in int(1.5 / DT):
				s.step(DT, 1.0, 0.0, 0.3)
				low = minf(low, (s.pos.y - g.height(s.world_x(), s.world_z())) * g.normal(0, 0).y)
		check(low > 0.05, "thrown at %d deg with 150 km/h: centre stays %.2f m above" % [deg, low])
	# on its wheels: tyres are pressed flat, but the rims stay on top
	var deepest := 0.0
	var leap := 0.0
	for fall in [6.0, 12.0, 20.0, 30.0]:
		var g := Ground.new()
		var s := BuggySim.new(p, g)
		s.place(0, 0, 0, 1.0)
		s.vel = Vector3(0, -fall, -40)
		var down := false
		for i in int(1.5 / DT):
			s.step(DT, 0.0, 0.0, 0.0)
			down = down or s.landing > 1.0 or s.fz[0] > 1.0
			for w in 4:
				deepest = maxf(deepest, s.radius[w] - (s.pos + s.basis * s._hub_local(w)).y + g.height(0, 0))
			if down:
				leap = maxf(leap, s.vel.y)
	check(deepest < 0.30, "landing at up to 30 m/s the wheels sink %.2f m at most" % deepest)
	check(leap < 3.0, "and it is not thrown back up (%.1f m/s)" % leap)
	# a torn ground is as bad: the picture shows a slope where the wheels find a hole
	var f := WorldField.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst := 0.0
	var where := Vector2.ZERO
	for n in 1200:
		var c := f.find_region([4, 4, 3, 0][n % 4], rng.randf_range(-9000, 9000), rng.randf_range(-9000, 9000)) if n % 40 < 4 else where
		where = c
		var at := c + Vector2(rng.randf_range(-700, 700), rng.randf_range(-700, 700))
		var way := Vector2.from_angle(rng.randf() * TAU)
		var was := f.bare_height(at.x, at.y)
		for i in 60:
			at += way
			var h := f.bare_height(at.x, at.y)
			worst = maxf(worst, absf(h - was))
			was = h
	check(worst < 4.0, "no cliffs torn into the land (steepest %.1f m on one metre)" % worst)
