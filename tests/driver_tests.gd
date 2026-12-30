extends SceneTree
## The driver from the inside: the head gives way and comes to rest, the feet follow the pedals.

var bad := 0


func _init() -> void:
	_go.call_deferred()


func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok   " if ok else "FAIL ", what])
	bad += int(not ok)


func _go() -> void:
	var sim := BuggySim.new(BuggyParams.load_json("res://data/vehicles/buggy.json"), WorldField.new())
	var view := BuggyView.new(sim)
	root.add_child(view)
	var man := view.driver
	# full stop from 6 m/s^2 for a second, then nothing
	var log_ := _swing(man, sim, func(t: float) -> Vector3: return Vector3(0, 0, 6.0) if t < 1.0 else Vector3.ZERO)
	check(log_.low.z < -0.012 and log_.low.z > -0.055, "braking throws the head forward (%.0f mm)" % (log_.low.z * -1000.0))
	check(log_.held.z > log_.low.z * 0.75 and log_.held.z < 0.0, "then the neck holds against it (%.0f mm)" % (log_.held.z * -1000.0))
	check(log_.rest < 0.002, "and it comes to rest (%.1f mm)" % (log_.rest * 1000.0))
	check(log_.fast > 0.05 and log_.fast < 1.0, "the view nods along without whipping round (%.2f rad/s)" % log_.fast)
	check(log_.turns <= 5, "without nodding on (%d turns)" % log_.turns)
	log_ = _swing(man, sim, func(t: float) -> Vector3: return Vector3(7.0, 0, 0) if t < 1.5 else Vector3.ZERO)
	check(log_.low.x < -0.012, "a right-hand bend pushes the head to the left (%.0f mm)" % (log_.low.x * -1000.0))
	log_ = _swing(man, sim, func(t: float) -> Vector3: return Vector3(0, 90.0, 0) if t < 0.08 else Vector3.ZERO)
	check(log_.low.y < -0.010 and log_.low.y > -0.045, "a hard landing presses it down (%.0f mm)" % (log_.low.y * -1000.0))
	# washboard: 12 Hz shaking must not reach the eyes
	log_ = _swing(man, sim, func(t: float) -> Vector3: return Vector3(5.0 * sin(t * 61.0), 15.0 * sin(t * 75.0), 5.0 * sin(t * 83.0)))
	check((log_.high - log_.low).length() < 0.020, "washboard leaves the head calm (%.1f mm)" % ((log_.high - log_.low).length() * 1000.0))
	# pedals
	sim.accel = Vector3.ZERO
	var deep := []
	for gas: float in [0.0, 0.3, 0.6, 1.0]:
		sim.throttle = gas
		for i in 60:
			man.live(1.0 / 60.0, 0.0)
		man._feet()
		deep.append(-man.pedals[2].rotation.x)
	check(deep[0] < 0.01 and absf(deep[1] / deep[3] - 0.3) < 0.02 and absf(deep[2] / deep[3] - 0.6) < 0.02, "the gas pedal goes as deep as the gas (%.2f %.2f %.2f %.2f rad)" % deep)
	sim.throttle = 0.0
	sim.brake = 0.5
	for i in 60:
		man.live(1.0 / 60.0, 0.0)
	man._feet()
	check(absf(-man.pedals[1].rotation.x / Driver.PEDAL - 0.5) < 0.02 and man._foot > 0.99, "half the brake is half the pedal, with the right foot on it")
	sim.brake = 0.0
	# the visor
	man.goggles = 0.0
	man.clods = 0.0
	for i in 60 * 60:
		man.live(1.0 / 60.0, 0.9)
	check(man.goggles > 0.3 and man.clods > 0.1, "a minute of dust dirties the visor (%.2f, lumps %.2f)" % [man.goggles, man.clods])
	man.wipe()
	for i in 90:
		man.live(1.0 / 60.0, 0.0)
	check(man.goggles < 0.1 and man.clods < 0.1 and man.smear > 0.2, "wiping cleans it and leaves streaks")
	_winding(man, sim, view)
	_pace()
	quit(1 if bad > 0 else 0)


## Lock to lock and back: one hand always holds, a hand on the rim goes with it, and neither
## arm is wound up further than an arm goes.
func _winding(man: Driver, sim: BuggySim, view: BuggyView) -> void:
	var loose := 0
	var most := 0.0
	var slid := 0.0
	var let_go := 0
	var off := 0.0
	var before := [0.0, 0.0]
	for i in 60 * 8:
		var t := i / 60.0
		var was := sim.steer
		sim.steer = move_toward(was, [0.6, -0.6, 0.6, 0.0][int(t / 1.5) % 4] if t < 6.0 else 0.0, 1.6 / 60.0)
		man.live(1.0 / 60.0, 0.0)
		view.draw(1.0)
		loose += int(man._free[0] >= 0.0 and man._free[1] >= 0.0)
		for a in 2:
			most = maxf(most, absf(man._at[a]))
			if man._free[a] < 0.0:
				# the fist sits on the rim, 155 mm from the middle of the wheel
				var fist: Vector3 = man.wheel.transform.affine_inverse() * man._arms[a][1].position
				off = maxf(off, absf(Vector2(fist.x, fist.z).length() - 0.155) + absf(fist.y))
				if before[a] < 0.0 and absf(sim.steer - was) > 0.001 and absf(sim.steer) > 0.12:
					slid += float(absf(man._at[a]) > 1.54)
			elif before[a] < 0.0:
				let_go += 1
			before[a] = man._free[a]
	check(let_go >= 6, "from lock to lock the hands take turns (%d new holds)" % let_go)
	check(loose == 0, "one hand always holds the wheel")
	check(off < 0.001, "the hands stay on the rim (%.1f mm off)" % (off * 1000.0))
	check(most < 1.56 and slid < 30.0, "no arm is wound up (%.0f degrees at most, the rim slid for %d frames)" % [rad_to_deg(most), int(slid)])
	check(absf(man._at[0]) < 0.05 and absf(man._at[1]) < 0.05, "driving straight they are back at nine and three o'clock")
	# the visor: the open hand is in front of the eyes, the palm to the glass, and the hand comes back
	man.wipe()
	var near := 1.0
	var flat := 0.0
	for i in 100:
		man.live(1.0 / 60.0, 0.0)
		view.draw(1.0)
		var hand: Glove = man._arms[0][1]
		var tips: Vector3 = (man._body.transform * man._head.transform).affine_inverse() * (hand.transform * hand.pads()) - Driver.EYES
		near = minf(near, absf(tips.z + Driver.LENS) + absf(tips.y)) if absf(tips.x) < 0.05 else near
		flat = maxf(flat, hand.opened)
	check(near < 0.03 and flat > 0.95, "wiping, the flat hand lies on the lens (%.0f mm away, %.0f%% open)" % [near * 1000.0, flat * 100.0])
	check(man.wiping < 0.0 and man._arms[0][1].opened < 0.01, "and closes around the rim again")


## The picture gives way when the graphics chip is late and comes back when it has time.
func _pace() -> void:
	var look := Look.new()
	root.add_child(look)
	look.fixed = false
	var run := func(full: float, seconds: float) -> int:
		var changes := 0
		for i in int(seconds * 60.0):
			var at := look.step
			look.watch(1.0 / 60.0, full * Look.STEPS[look.step])
			changes += int(look.step != at)
		return changes
	run.call(0.010, 5.0)
	check(look.step == 0, "a light picture is drawn in full")
	run.call(0.024, 8.0)
	check(look.step > 0 and look.gpu < Look.BUDGET, "a heavy one gets coarser until it fits (step %d, %.1f ms)" % [look.step, look.gpu * 1000.0])
	var swings: int = run.call(0.0215, 60.0)
	check(swings <= 4, "and does not swing to and fro (%d changes in a minute)" % swings)
	run.call(0.009, 90.0)
	check(look.step == 0, "with time to spare it is fine again")
	look.use(1)
	check(not look._env.volumetric_fog_enabled and not look._env.ssao_enabled, "speed leaves out the costly things")
	look.queue_free()


func _swing(man: Driver, sim: BuggySim, felt: Callable) -> Dictionary:
	man._neck = Vector3.ZERO
	man._neck_v = Vector3.ZERO
	man._braced = Vector3.ZERO
	sim.accel = Vector3.ZERO
	for i in 120:
		man.live(1.0 / 60.0, 0.0)
	var out := {"low": Vector3.ZERO, "high": Vector3.ZERO, "held": Vector3.ZERO, "rest": 0.0, "turns": 0, "fast": 0.0}
	var before := man.eyes().basis
	var way := 0.0
	for i in 60 * 5:
		var t := i / 60.0
		sim.accel = felt.call(t)
		man.live(1.0 / 60.0, 0.0)
		man.pose(Vector3.ZERO)
		var at := man.swing()
		out.low = out.low.min(at)
		out.high = out.high.max(at)
		if i == 58:
			out.held = at
		var now := man.eyes().basis
		out.fast = maxf(out.fast, now.get_rotation_quaternion().angle_to(before.get_rotation_quaternion()) * 60.0)
		before = now
		var v: float = man._neck_v.z
		if absf(v) > 0.01 and v * way < 0.0:
			out.turns += 1
		if absf(v) > 0.01:
			way = v
	out.rest = man._neck.length()
	return out
