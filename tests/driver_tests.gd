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
	quit(1 if bad > 0 else 0)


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
