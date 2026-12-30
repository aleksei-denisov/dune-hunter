class_name Bench
extends RefCounted
## The proving ground: short runs over the same track, always driven the same way, so two
## setups can be compared. The setup screen shows them live and measures them in the
## background with the same physics as the game.

const KINDS := ["bumps", "jump", "turn", "start", "stop"]
const LENGTH := {"bumps": 6.0, "jump": 4.6, "turn": 6.0, "start": 6.0, "stop": 4.6}      # s
const SPEED := {"bumps": 12.5, "jump": 16.0, "turn": 14.0, "start": 0.0, "stop": 22.2}   # m/s at the beginning
const DT := 1.0 / 120.0
const LIP := -34.0            # z where the jump ends

# key, name, unit, decimals, +1 = more is better
const ROWS := [
	["to60", "Разгон до 60 км/ч", "с", 1, -1],
	["top", "Максимальная скорость", "км/ч", 0, 1],
	["stop", "Тормозной путь с 60", "м", 1, -1],
	["hold", "Держит в повороте", "g", 2, 1],
	["roll", "Крен в повороте", "°", 1, -1],
	["shake", "Тряска на кочках", "g", 2, -1],
	["contact", "Колёса на земле", "%", 0, 1],
	["hit", "Удар после прыжка", "g", 1, -1],
	["spare", "Запас хода подвески", "%", 0, 1],
	["tip", "Опрокинется на склоне", "°", 0, 1],
]


## Firm sand: even, with a row of bumps, or with a ramp to jump from. The track runs along -z.
class Track extends Ground:
	var kind := ""

	func _init(what := "") -> void:
		kind = what
		soft = 0.12

	func height(x: float, z: float) -> float:
		if kind == "bumps":
			if z > -8.0 or z < -83.0:
				return 0.0
			var u := (-z - 8.0) / 3.0
			var h := 0.13 * (0.5 - 0.5 * cos(u * TAU))
			if u > 10.0:             # then left and right in turn
				var v := 0.13 * (0.5 - 0.5 * cos((u + 0.5) * TAU))
				h = lerpf(h * smoothstep(10.0, 10.5, u) if u < 10.5 else h, v * smoothstep(10.0, 11.0, u), smoothstep(-0.35, 0.35, x))
			return h * (1.0 - smoothstep(24.0, 25.0, u))
		if kind == "jump":
			if z > -22.0 or z < LIP:
				return 0.0 if z > -22.0 else 1.9 * (1.0 - smoothstep(0.0, 0.5, LIP - z))
			var t := (-22.0 - z) / (-22.0 - LIP)
			return 1.9 * t * t * (1.6 - 0.6 * t)
		return 0.0


## One drive over the track.
class Run extends RefCounted:
	var sim: BuggySim
	var kind: String
	var time := 0.0

	func _init(what: String, p: BuggyParams, like: BuggySim = null) -> void:
		kind = what
		sim = BuggySim.new(p, Track.new(what))
		if like:
			sim.diff_on = like.diff_on.duplicate()
			sim.abs_on = like.abs_on
			sim.tc = like.tc
		restart()

	func restart() -> void:
		time = 0.0
		sim.place(0.0, 0.0, 0.0)
		sim.roll_at(SPEED[kind])
		var need := sim.vx / maxf(sim.p.radius_rear, 0.1) * 60.0 / TAU * sim.p.final_drive
		while sim.gear < sim.p.gears.size() and need * float(sim.p.gears[sim.gear - 1]) > sim.p.redline * 0.85:
			sim.gear += 1
		sim.rpm = maxf(need * float(sim.p.gears[sim.gear - 1]), sim.p.idle_rpm)

	func done() -> bool:
		return time >= LENGTH[kind]

	func step() -> void:
		var gas := clampf((SPEED[kind] - sim.vx) * 0.6 + 0.12, 0.0, 1.0)
		var stop := 0.0
		var steer := HandSteer.angle(sim, clampf(-sim.heading() * 3.0 - sim.world_x() * 0.12, -1.0, 1.0))
		match kind:
			"start":
				gas = 1.0 if time > 0.4 else 0.0
			"stop":
				gas = 0.0
				stop = 1.0 if time > 0.5 else 0.0
			"turn":
				if time > 0.8:       # the wheel goes over and stays there: the setup decides what follows
					steer = minf(0.15, sim.p.max_steer) * smoothstep(0.8, 1.3, time)
		sim.step(DT, gas, stop, steer)
		time += DT


## A copy that a worker thread can have for itself.
static func copy(p: BuggyParams) -> BuggyParams:
	var out := BuggyParams.new()
	for d in p.get_property_list():
		if d.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not d.name.begins_with("_") and not d.name in ["cg_height", "shift_up_rpm", "shift_down_rpm"]:
			out.set(d.name, SetupStore._copy(p.get(d.name)))
	return out


## What the run says about the setup, some of ROWS. Takes a fraction of a second.
static func measure(kind: String, p: BuggyParams, like: BuggySim = null) -> Dictionary:
	var run := Run.new(kind, p, like)
	var sim := run.sim
	match kind:
		"start":
			var t := 0.0
			while sim.vx < 60.0 / 3.6 and t < 20.0:
				run.step()
				t += DT
			return {"to60": t - 0.4, "top": top_speed(p), "tip": rad_to_deg(atan(p.track_width * 0.5 / (p.cg_height + 0.02)))}
		"stop":
			sim.roll_at(60.0 / 3.6)
			run.time = 0.5
			var from := sim.world_z()
			while sim.vx > 0.4 and run.time < 12.0:
				run.step()
			return {"stop": from - sim.world_z()}
		"turn":
			var side := 0.0
			var roll := 0.0
			var n := 0
			var front := 0.0
			var rear := 0.0
			while not run.done():
				var v := sim.vel
				run.step()
				if run.time > 1.8 and run.time < 4.5:
					# how hard its way bends, also when it spins
					side += absf(v.x * sim.vel.z - v.z * sim.vel.x) / maxf(v.length(), 1.0) / DT
					roll += absf(rad_to_deg(asin(clampf(sim.basis.x.y, -1.0, 1.0))))
					front += absf(sim.alpha[0] + sim.alpha[1]) * 0.5 / p.tire_alpha_peak_front
					rear += absf(sim.alpha[2] + sim.alpha[3]) * 0.5 / p.tire_alpha_peak_rear
					n += 1
			var spun := absf(sim.drift_angle()) > 0.6 or sim.vx < 4.0 or sim.basis.y.y < 0.5
			return {"hold": minf(side / n / BuggySim.G, 2.0), "roll": roll / n, "balance": 9.0 if spun else (rear - front) / n}
		"bumps":
			var sum := 0.0
			var touch := 0.0
			var n := 0
			while not run.done():
				run.step()
				if sim.world_z() < -10.0:
					sum += pow(sim.accel.y / BuggySim.G - 1.0, 2.0)      # at rest one g is felt
					for i in 4:
						touch += 0.25 if sim.grounded(i) else 0.0
					n += 1
			return {"shake": sqrt(sum / maxi(n, 1)), "contact": 100.0 * touch / maxi(n, 1)}
		"jump":
			var hit := 0.0
			var spare := 1.0
			var flown := false
			while not run.done():
				run.step()
				flown = flown or (sim.world_z() < LIP and sim.air_time > 0.15)
				if flown and sim.air_time <= 0.0:
					hit = maxf(hit, sim.accel.y / BuggySim.G)
				if flown:
					for i in 4:
						spare = minf(spare, 1.0 - sim.compression(i))
			return {"hit": hit, "spare": spare * 100.0}
	return {}


## km/h on firm sand where pull and resistance meet.
static func top_speed(p: BuggyParams) -> float:
	var v := 3.0
	while v < 120.0:
		var pull := 0.0
		for g in p.gears:
			var rpm := v / p.radius_rear * 60.0 / TAU * float(g) * p.final_drive
			if rpm < p.redline:
				rpm = maxf(rpm, 1000.0)
				pull = maxf(pull, p.engine_torque(rpm) * p.boost_factor(p.boost_target(rpm, 1.0)) * float(g) * p.final_drive * p.drivetrain_eff / p.radius_rear)
		if pull < p.mass * BuggySim.G * (p.roll_firm + p.roll_soft * 0.12) + 0.5 * BuggySim.AIR_DENSITY * p.drag_cda * v * v:
			break
		v += 0.25
	return v * 3.6 * 0.925         # wheel slip and squirm take their share, compared with full runs


## In words, how it goes round a bend. b = "balance" of measure().
static func balance_word(b: float) -> String:
	if b > 5.0:
		return "разворачивает"
	if b > 0.12:
		return "корма скользит первой"
	if b < -0.12:
		return "нос скользит первым"
	return "ровно"
