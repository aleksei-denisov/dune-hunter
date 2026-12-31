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
	check(man.goggles > 0.25 and man.goggles < 0.6, "one wipe mostly smears it (%.2f left)" % man.goggles)
	for k in 4:
		man.wipe()
		for i in 90:
			man.live(1.0 / 60.0, 0.0)
	check(man.goggles < 0.08 and man.clods < 0.08, "after five it is clear (%.2f)" % man.goggles)
	# slowly digging wheels throw lumps, at speed the air is full of fine dust
	var slow := _dirt(man, sim, 2.0)
	var fast := _dirt(man, sim, 25.0)
	check(slow.y > fast.y * 2.0 and fast.x > slow.x, "lumps %.2f at 7 km/h and %.2f at 90, dust %.2f and %.2f" % [slow.y, fast.y, slow.x, fast.x])
	_lumps(sim, view)
	_wet_wipe(man)
	_rain(man, view, sim)
	_caked(man)
	_scales()
	_winding(man, sim, view)
	_pace()
	quit(1 if bad > 0 else 0)


## Half a minute in the same dust at this speed: [film, lumps].
func _dirt(man: Driver, sim: BuggySim, speed: float) -> Vector2:
	man.goggles = 0.0
	man.clods = 0.0
	sim.vel = Vector3(0, 0, -speed)
	for i in 30 * 60:
		man.live(1.0 / 60.0, 1.0)
	sim.vel = Vector3.ZERO
	return Vector2(man.goggles, man.clods)


## Wiping with water on the lens takes less dirt off than wiping it dry, but some.
func _wet_wipe(man: Driver) -> void:
	var left := []
	for gush in [0.0, 1.0]:
		man.goggles = 0.8
		man.clods = 0.8
		man.wipe()
		for i in 90:
			man.water = gush
			man.live(1.0 / 60.0, 0.0)
		left.append(man.clods)
	man.water = 0.0
	check(left[1] > left[0] * 1.15 and left[1] < 0.7, "a wet lens smears more (%.2f of 0.8 left, dry %.2f)" % [left[1], left[0]])


## Driving on through mud or snow the visor closes; the glove opens it again, not at once.
func _caked(man: Driver) -> void:
	var rain := Look.rain
	Look.rain = 1.0
	man.caked = 0.0
	man.water = 0.0
	for i in 25 * 60:
		man.live(1.0 / 60.0, 0.1, 0.7, 0.0)
	var shut := man.caked
	Look.rain = 0.0
	var wipes := 0
	while man.caked > 0.1 and wipes < 20:
		man.wipe()
		for i in 90:
			man.live(1.0 / 60.0, 0.0)
		wipes += 1
	Look.rain = rain
	check(shut > 0.95 and wipes >= 2 and wipes <= 5, "mud shuts the visor in 25 s (%.2f), %d wipes open it" % [shut, wipes])
	check(WorldField.SNOW.sticky(0.0) > 0.7 and WorldField.CLAY.sticky(0.0) == 0.0 and WorldField.CLAY.sticky(1.0) > 0.7, "snow packs on in any weather, clay only when wet")
	man.caked = 0.0


## Mud and water from the wheels: how much of both reaches the visor.
func _rain(man: Driver, view: BuggyView, sim: BuggySim) -> void:
	man.goggles = 0.0
	man.clods = 0.0
	for i in 15 * 60:
		man.live(1.0 / 60.0, 0.1, 0.7, 0.0)
	var mud := man.clods
	man.water = 0.0
	for i in 12:
		man.live(1.0 / 60.0, 0.0, 0.0, 1.0)
	var gush := man.water
	for i in 90:
		man.live(1.0 / 60.0, 0.0, 0.0, 0.0)
	check(mud > 0.3 and gush > 0.6 and man.water < 0.15 and man.clods < mud, "wet earth hits the visor (%.2f), a puddle pours over it (%.2f), runs off (%.2f) and rinses it (%.2f)" % [mud, gush, man.water, man.clods])
	check(WorldField.CLAY.mud(1.0) > WorldField.GRAVEL.mud(1.0) and WorldField.TARMAC.mud(1.0) == 0.0 and WorldField.CLAY.mud(0.0) == 0.0, "mud comes from wet clay, not from asphalt and not when dry")
	# the same drive over a lake bed, dry and in the rain
	var stuck := []
	for wet in [0.0, 1.0]:
		for i in Clods.MANY:
			view.clods._grown[i] = 0.0
		view.clods.held = 0
		sim.ground.wet = wet
		sim.vel = -sim.basis.z * 6.0
		for i in 4:
			WorldField._become(sim.surfaces[i], WorldField.CLAY)
			sim.fz[i] = 3000.0
			sim.slip_speed[i] = 4.0
		for i in 20 * 20:
			view.live(1.0 / 20.0)
		stuck.append(view.clods.held)
	sim.ground.wet = 0.0
	sim.vel = Vector3.ZERO
	check(stuck[1] > stuck[0] * 1.5, "twice the mud on the buggy in the rain (%d lumps, dry %d)" % [stuck[1], stuck[0]])


## Earth sticks to the buggy and comes off again, and what comes off lands and is gone.
func _lumps(sim: BuggySim, view: BuggyView) -> void:
	var c := view.clods
	c.throw_on(0.8, Color(0.4, 0.3, 0.2))
	var full := c.held
	sim.vel = Vector3(0, 0, -25.0)
	for i in 20:
		c.shake_off(0.05, view.transform)
		c.live(1.0 / 60.0)
	var flying := c._fly.size()
	sim.vel = Vector3.ZERO
	for i in 180:
		c.live(1.0 / 60.0)
	check(full > 80 and c.held < full * 0.6 and flying > 10 and c._fly.is_empty(), "lumps stick (%d), come off at speed (%d left) and fall (%d flew)" % [full, c.held, flying])


## The scales of the instruments follow the setup.
func _scales() -> void:
	var p := BuggyParams.load_json("res://data/vehicles/buggy.json")
	var bad_ones := []
	for red: float in [4500.0, 6800.0, 8000.0, 10000.0]:
		for final: float in [2.5, 5.6, 8.0]:
			p.redline = red
			p.final_drive = final
			var s := Gauges.scales(p)
			var top := Bench.top_speed(p)
			if s[1][0] * 1000.0 < red + 500.0 or s[1][0] * 1000.0 > red + 2600.0 or s[0][0] < top or s[0][0] > maxf(top * 1.04 + 60.0, 80.0) or fmod(s[0][0], s[0][1]) > 0.01:
				bad_ones.append([red, final, top, s])
	check(bad_ones.is_empty(), "the scales end a little above the limiter and the top speed %s" % [bad_ones])
	p.boost_bar = 0.0
	var g := Gauges.new(BuggySim.new(p, Ground.new()))
	g.turbo_case = Node3D.new()
	g._fit()
	var without := g._nodes[2].visible or g.turbo_case.visible
	p.boost_bar = 1.2
	g._fit()
	check(not without and g._nodes[2].visible and g._face.scales[2][0] == 2.0, "the boost gauge is there only with a turbo")
	g.turbo_case.free()
	g.free()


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
	run.call(0.024, 8.0)
	var coarse := look.step
	for i in 60 * 90:
		look.watch(1.0 / 60.0, 0.007, false)
	check(coarse > 0 and look.step == coarse, "on the move it does not get finer, that would jolt")
	run.call(0.009, 90.0)
	check(look.step == 0, "but at a standstill it does")
	look.want("grass", 0)
	check(look.mode == -1 and look.wants.grass == 0, "one thing changed makes a mixture of one's own")
	look.want("sharp", 1)
	check(look.step == Look.SHARP[1], "a chosen sharpness stays")
	look.use(1)
	check(look.mode == 1, "a ready set is recognised")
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
