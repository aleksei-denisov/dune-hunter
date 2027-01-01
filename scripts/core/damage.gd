class_name Damage
extends RefCounted
## What is broken on the buggy, and what that does to the drive.
##
## The simulation says after every tick how hard each wheel, strut, half shaft and point of the
## frame was hit; here it turns into bent arms, blown shock absorbers, flat tyres, lost wheels,
## a leaking engine and dents. All of it goes back into the same physics: a bent arm makes the
## wheel point elsewhere, a flat tyre is a softer spring with less grip, and so on.
## Nothing is left to chance: the same blow does the same damage.
##
## Wheels: 0 FL, 1 FR, 2 RL, 3 RR. Places on the body: x right, y up from the belly, z back from
## the centre of gravity.

## What 100 % is, times what the parts were first made for: driven in by the player, for a buggy that jumps.
const MADE := {"shafts": 2.5, "box": 1.1, "arms": 3.0, "springs": 3.0, "tyres": 2.5, "engine": 4.0, "frame": 3.5}

enum {OFF, GENTLE, REAL}
enum {WHOLE, BARE, NONE}      # a wheel with its tyre, only the rim, nothing at all
const LEVELS := ["Нет", "Щадящие", "Реалистичные"]
const WHEELS := ["переднее левое", "переднее правое", "заднее левое", "заднее правое"]
const SPARE := [1.0, 1.55, 1.0]          # how much more everything takes

# Where things begin to give
const ARM_FROM := 45000.0      # N at the wheel, the part along the ground counts more
const ARM_SPAN := 48000.0      # N more and the arm is torn off
const KICK := 1.6
const SHOCK_FROM := 6.0        # m/s into the bump stop
const SHOCK_SPAN := 6.0
const PINCH := 0.158           # m the tyre is pressed in when the rim cuts it on hard ground
const SHAFT := 4000.0          # Nm a half shaft carries for ever
const FRAME_FROM := 3.2        # m/s of a point of the frame into the ground
const FRAME_SPAN := 9.0
const HOT := 125.0             # °C of the oil, the lamp comes on; 80 to 105 is normal for an air-cooled flat four
const BURNS := 145.0           # the valves go
const SEIZES := 160.0
const RUNS := 0.38             # share of the cylinders without which it does not turn: two of four are needed
const DENTS := 8
const DISC := 2300.0           # J per degree of a brake disc
const FADES := 380.0           # °C of the disc
const PLATE := 4200.0          # J per degree of the clutch
const CHARS := 280.0           # °C of the clutch
const SPLASH := 0.6            # of a soaked plug per second in a deep puddle
const BOX := 1.9               # times the engine's torque, more hurts the teeth

## A dent: what lies around `at` is pushed by `push`.
class Dent extends RefCounted:
	var at := Vector3.ZERO
	var push := Vector3.ZERO
	var wide := 0.4

var level := REAL
var strength := {"shafts": 1.0, "box": 1.0, "arms": 1.0, "springs": 1.0, "tyres": 1.0, "engine": 1.0, "frame": 1.0}      # of MADE, set by the player
var frozen := false           # on the proving ground: it drives as it is, nothing gets worse
var hits := []                # for tests: [what, where, how hard]

# --- wheels ---
var arm := PackedFloat64Array([0, 0, 0, 0])       # 0 straight .. 1 torn off
var toe := PackedFloat64Array([0, 0, 0, 0])       # rad, positive to the right
var camber := PackedFloat64Array([0, 0, 0, 0])    # rad, for the eye, positive = the top leans to the right
var shock := PackedFloat64Array([1, 1, 1, 1])     # damping that is left
var weeps := PackedFloat64Array([0, 0, 0, 0])     # of it lost per second
var air := PackedFloat64Array([1, 1, 1, 1])       # in the tyre
var hole := PackedFloat64Array([0, 0, 0, 0])      # of it lost per second
var tread := PackedFloat64Array([1, 1, 1, 1])     # driven flat, a tyre comes to pieces
var rim := PackedFloat64Array([0, 0, 0, 0])       # out of true
var foot := PackedInt32Array([WHOLE, WHOLE, WHOLE, WHOLE])
var shaft := PackedFloat64Array([1, 1, 1, 1])     # 0 = broken

# --- engine ---
var oil := 1.0
var drip := 0.0               # of it lost per second
var fan := 1.0                # cooling that is left
var heat := 80.0              # °C
var engine := 1.0             # 0 = seized

# --- body ---
var disc := PackedFloat64Array([25, 25, 25, 25])  # °C
var fluid := PackedFloat64Array([1, 1])           # in the brake lines, front and rear
var bleeds := PackedFloat64Array([0, 0])          # of it lost per second
var plate := 60.0              # °C of the clutch
var lining := 1.0              # what is left of it
var cogs := PackedFloat64Array([1, 1, 1, 1, 1, 1, 1, 1])   # teeth of each gear, 0 = reverse
var play := 0.0                # rad in the steering

# more of the engine
var belt := 1.0                # of the fan, 0 = gone
var cyl := PackedFloat64Array([1, 1, 1, 1])        # what the valves of each cylinder still hold
var lead := PackedFloat64Array([1, 1, 1, 1])       # its ignition lead: on the plug or off
var filter := 1.0              # how freely it breathes
var turbine := 1.0             # of the turbo
var damp := PackedFloat64Array([0, 0])             # water on the plugs, left and right, dries by itself
var outside := 25.0            # °C of the air
var stalled := false           # it does not run, though it is not seized
var crank := 0.0               # s the starter has been turning
var _weak := 0.0               # s it has been dying at idle
var _cycle := 0.0              # of the four strokes, 0 .. 1
# more of the suspension
var coil := PackedFloat64Array([1, 1, 1, 1])       # springs, 0 = broken
var mount := PackedFloat64Array([1, 1, 1, 1])      # what holds the coil-over to the frame, 0 = torn off
var rod := PackedFloat64Array([1, 1, 1, 1])        # tie rods, only in front; 0 = broken
var bearing := PackedFloat64Array([1, 1, 1, 1])
var bar := PackedFloat64Array([1, 1])              # links of the anti-roll bars
var wander := PackedFloat64Array([0, 0, 0, 0])     # rad, where a wheel without its rod has turned to
var _slips := 0.0              # s until a worn gear jumps out again

var dents: Array[Dent] = []
var lost := {}                # parts that have come off: lamp_l, lamp_r, bar, plate_l, plate_r, bumper, flag
var loose := {}               # how much each of them has had
var visor := 0.0              # cracks
var scraped := 0.0            # 0 .. 1, metal on hard ground now
var news: Array[String] = []  # to tell the driver
var bang := 0.0               # the hardest blow since the sound asked last
var serial := 0               # changes when something changes for the eye

var _peak := []               # per wheel: what this very blow has done so far
var _rest := PackedFloat64Array([0, 0, 0, 0])     # s since the last hard moment of a wheel
var _felt := PackedFloat64Array()                 # the same for the points of the frame
var _calm := PackedFloat64Array()
var _told := {}


func _init(how := REAL) -> void:
	level = how
	for i in 4:
		_peak.append({"arm": 0.0, "shock": 0.0, "pinch": 0.0, "coil": 0.0, "hub": 0.0})


func copy() -> Damage:
	var d := Damage.new(level)
	d.strength = strength.duplicate()
	for k in ["arm", "toe", "camber", "shock", "weeps", "air", "hole", "tread", "rim", "foot", "shaft", "disc", "fluid", "bleeds", "cogs", "cyl", "lead", "coil", "mount", "rod", "bearing", "bar", "wander", "damp"]:
		d.set(k, get(k).duplicate())
	for k in ["oil", "drip", "fan", "heat", "engine", "visor", "plate", "lining", "play", "belt", "filter", "turbine", "outside"]:
		d.set(k, get(k))
	d.dents = dents.duplicate()
	d.lost = lost.duplicate()
	d.stalled = d.fires() < RUNS
	d.frozen = true
	return d


const KEPT := ["arm", "toe", "camber", "shock", "weeps", "air", "hole", "tread", "rim", "foot", "shaft", "fluid", "bleeds", "cogs", "cyl", "lead", "coil", "mount", "rod", "bearing", "bar"]
const KEPT_ALSO := ["oil", "drip", "fan", "engine", "visor", "lining", "play", "belt", "filter", "turbine"]


## Everything that is broken, for the next ride. Heat is not kept, it cools overnight.
func pack() -> Dictionary:
	var d := {"dents": dents.map(func(q): return [q.at, q.push, q.wide]), "lost": lost.keys()}
	for k in KEPT + KEPT_ALSO:
		d[k] = get(k)
	return d


## From a file, so nothing in it is taken on trust. Afterwards BuggySim.rebuild().
func unpack(d: Dictionary) -> void:
	for k in KEPT:
		var now = get(k)
		var was = d.get(k)
		if typeof(was) == typeof(now) and was.size() == now.size():
			var fine := true
			for x in was:
				fine = fine and is_finite(x) and absf(x) <= 2.0
			if fine:
				set(k, was.duplicate())
	for k in KEPT_ALSO:
		if d.get(k) is float and is_finite(d[k]):
			set(k, clampf(d[k], 0.0, 1.0))
	play = minf(play, 0.06)
	for i in 4:
		foot[i] = clampi(foot[i], WHOLE, NONE)
	dents.clear()
	var old = d.get("dents")
	if old is Array:
		for q in old.slice(0, DENTS):
			if q is Array and q.size() == 3 and q[0] is Vector3 and q[1] is Vector3 and q[2] is float and q[0].is_finite() and q[1].is_finite():
				var n := Dent.new()
				n.at = q[0]
				n.push = q[1].limit_length(0.15)
				n.wide = clampf(q[2], 0.1, 1.0)
				dents.append(n)
	lost.clear()
	var gone = d.get("lost")
	if gone is Array:
		for k in gone:
			if k in ["lamp_l", "lamp_r", "bar", "plate_l", "plate_r", "bumper", "flag", "belt", "pipe"]:
				lost[k] = true
	serial += 1


# --- what it does to the drive --------------------------------------------------

func grip(i: int) -> float:
	match foot[i]:
		BARE:
			return 0.55
		NONE:
			return 0.40
	return lerpf(0.78, 1.0, air[i]) * (1.0 - 0.10 * rim[i])


## How much more a tyre has to slip before it holds: without air it squirms.
func squirm(i: int) -> float:
	return lerpf(1.9, 1.0, air[i]) if foot[i] == WHOLE else 1.2


## Added rolling resistance.
func drag(i: int, soft: float) -> float:
	match foot[i]:
		BARE:
			return 0.08 + 0.14 * soft
		NONE:
			return 0.34 + 0.25 * soft
	return 0.11 * (1.0 - air[i])


## Where a wheel points, rad, positive to the right: the bent arm, and a flat front tyre drags its
## wheel back as far as the play in the rods allows.
func aim(i: int) -> float:
	var out := -1.0 if i % 2 == 0 else 1.0
	return (wander[i] if is_loose(i) else 0.0) + toe[i] + (out * 0.028 * (1.0 - air[i]) if i < 2 and foot[i] == WHOLE else 0.0)


func is_cut(i: int) -> bool:
	return shaft[i] <= 0.0


## A front wheel nobody steers any more.
func is_loose(i: int) -> bool:
	return i < 2 and rod[i] <= 0.0


## Share of the spring that is left: a broken one is shorter and has lost its preload.
func springs(i: int) -> float:
	return 0.0 if mount[i] <= 0.0 else 0.38 if coil[i] <= 0.0 else 1.0


## What one cylinder gives, 0 .. 1: 0 and 1 on the right, 2 and 3 on the left. Water reaches the
## lower plug of a side first, the other one only when it stays in it.
func fires_in(k: int) -> float:
	var far := 0.5 if k % 2 == 0 else 0.85
	return cyl[k] * lead[k] * (1.0 - smoothstep(far, far + 0.1, damp[1 - k / 2]))


## Cylinders that work, 0 .. 1.
func fires() -> float:
	return (fires_in(0) + fires_in(1) + fires_in(2) + fires_in(3)) * 0.25


## Share of its idle speed that it still holds.
func idles() -> float:
	var gaps := 1.0 - fires()
	return 1.0 - gaps * (0.35 + 0.25 * sin(_cycle * TAU) + 0.5 * minf(_weak / 2.5, 1.0))


## Hot discs hold less.
func fade(i: int) -> float:
	return lerpf(1.0, 0.45, smoothstep(FADES, FADES + 270.0, disc[i]))


## What the pedal still does to a wheel.
func bite(i: int) -> float:
	return fade(i) * smoothstep(0.25, 0.75, fluid[i / 2])


## Torque the clutch carries, as a share of the engine's best.
func holds() -> float:
	return 1.6 * lerpf(0.15, 1.0, smoothstep(0.0, 0.7, lining)) * lerpf(1.0, 0.6, smoothstep(CHARS, CHARS + 220.0, plate))


## It does not run: seized or stalled.
func is_dead() -> bool:
	return engine <= 0.0 or stalled


## Revolutions of an engine that does not run: none, or the starter's.
func turned() -> float:
	return 0.0 if engine <= 0.0 or crank <= 0.0 else 210.0 + 50.0 * sin(crank * 38.0)


func stout(part: String) -> float:
	return strength[part] * MADE[part]


## What is left of the oil pressure.
func pressure() -> float:
	return smoothstep(0.06, 0.45, oil)


## Share of its power the engine still makes.
func power() -> float:
	if is_dead():
		return 0.0
	var turns := fires() * 1.25 - 0.25              # the dead ones have to be dragged along
	return maxf(turns, 0.0) * lerpf(0.45, 1.0, smoothstep(0.0, 0.8, filter)) * (0.96 if lost.has("pipe") else 1.0) * lerpf(0.35, 1.0, smoothstep(0.0, 0.9, engine)) * (1.0 - 0.45 * smoothstep(HOT, HOT + 45.0, heat))


## What arrives at the clutch. A cylinder that does not fire leaves a hole in every second turn: at low
## revolutions the whole buggy jerks with it, higher up it runs into one.
func pull(torque: float, rpm := 3000.0, h := 0.0) -> float:
	if torque <= 0.0:
		return torque
	var gaps := 1.0 - fires()
	_cycle = fmod(_cycle + rpm / 120.0 * h, 1.0)
	return torque * power() * (1.0 + 1.1 * gaps * smoothstep(4200.0, 1500.0, rpm) * sin(_cycle * TAU))


## From the setup or a file: only known parts, only sensible numbers.
func strengthen(part: String, times) -> void:
	if strength.has(part) and (times is float or times is int) and is_finite(times):
		strength[part] = clampf(times, 0.5, 4.0)


# --- what happens to it -----------------------------------------------------------

func _say(key: String, text: String) -> void:
	if not _told.has(key):
		_told[key] = true
		news.append(text)


func live(car: BuggySim, dt: float) -> void:
	scraped = 0.0
	if level == OFF and not frozen:
		_warm(car, dt)
	if level == OFF or frozen:
		return
	if hits.size() > 200:
		hits = hits.slice(100)
	_run_engine(car, dt)
	_turn_over(car, dt)
	var spare: float = SPARE[level]
	var fast := car.speed()
	for i in 4:
		air[i] = maxf(air[i] - hole[i] * dt, 0.0)
		shock[i] = maxf(shock[i] - weeps[i] * dt, 0.0)
		_wheel(car, i, dt, spare)
		if foot[i] == WHOLE and air[i] < 0.12 and car.grounded(i) and level == REAL:
			tread[i] -= absf(car.omega[i]) * car.radius[i] * dt / 3500.0 * (1.0 + fast / 12.0)
			if tread[i] <= 0.0:
				foot[i] = BARE
				serial += 1
				_say("bare%d" % i, "Шину разорвало: %s" % WHEELS[i])
				car.rebuild()
		if foot[i] != WHOLE and car.grounded(i):
			scraped = maxf(scraped, _hard(car, i) * smoothstep(1.0, 12.0, fast))
	_body(car, dt, spare * stout("frame"))
	_brakes(car, dt)
	_gears(car, dt, spare * stout("box"))
	_breathe(car, dt, spare * stout("engine"))


## Belt, plugs, filter, turbo.
func _breathe(car: BuggySim, dt: float, spare: float) -> void:
	_soak(car, dt)
	if is_dead():
		return
	var rev := car.rpm / car.p.redline
	if belt > 0.0:
		if rev > 0.93:
			belt -= dt / 900.0 / spare * (3.0 if heat > HOT else 1.0)
		if belt <= 0.0:
			_snap_belt()
	# dust sucked in, more of it when it lies on its roof
	var dusty := 0.0
	for i in 4:
		if car.grounded(i):
			dusty += 0.25 * car.surfaces[i].dust * clampf(car.speed() / 22.0 + absf(car.slip_speed[i]) / 12.0, 0.0, 1.5)
	filter -= dt * (dusty / 2700.0 + (0.05 if car.basis.y.y < 0.0 and car.frame_contact > 0.0 else 0.0)) / spare
	filter = maxf(filter, 0.05 if level == REAL else 0.5)
	if filter < 0.45:
		_say("filter", "Фильтр забит пылью: мотору нечем дышать")
	if car.p.boost_bar > 0.0 and turbine > 0.0 and car.boost > 0.1:
		var worn := (0.03 * (1.0 - pressure()) + 0.02 * smoothstep(HOT, HOT + 30.0, heat)) * minf(car.boost, 2.0)
		turbine = maxf(turbine - worn * dt / spare, 0.0 if level == REAL else 0.4)
		if turbine <= 0.0:
			serial += 1
			bang = maxf(bang, 0.4)
			_say("turbo", "Турбина сгорела")
	# too hot for long: the valves burn, one cylinder after the other
	if heat > BURNS:
		for k in [2, 0, 3, 1]:
			if cyl[k] > 0.0 and (level == REAL or cyl.count(0.0) < 1):
				cyl[k] = maxf(cyl[k] - (heat - BURNS) / 220.0 * dt / spare, 0.0)
				if cyl[k] <= 0.0:
					serial += 1
					_say("cyl%d" % cyl.count(0.0), "Прогорел клапан: работает цилиндров %d" % working())
				break


## Water the wheels throw at the engine. The caps on the leads keep splashes out: it takes deep puddles
## at speed, one after the other, and a hot engine dries quickly.
func _soak(car: BuggySim, dt: float) -> void:
	for s in 2:
		var wet := 0.0
		for i in [s, s + 2]:
			if car.grounded(i):
				wet += (0.35 if i < 2 else 0.65) * car.surfaces[i].pool
		var dries := 0.02 + 0.05 * smoothstep(50.0, 100.0, heat)
		damp[s] = clampf(damp[s] + (SPLASH * wet * smoothstep(8.0, 20.0, car.speed()) - dries) * dt, 0.0, 1.0)
	var most := maxf(damp[0], damp[1])
	if most > 0.55:
		_say("damp", "Залило свечу: мотор троит, пока не просохнет")
	elif most <= 0.1:
		_told.erase("damp")


func working() -> int:
	return roundi(fires() * 4.0)


## On two cylinders it only lives on the gas, on one it does not run. Gas turns the starter.
func _turn_over(car: BuggySim, dt: float) -> void:
	if engine <= 0.0:
		return
	if not stalled:
		var weak := fires() < 0.6 and car.throttle < 0.08 and car.rpm < 1.3 * car.p.idle_rpm
		_weak = _weak + dt if weak else maxf(_weak - 2.0 * dt, 0.0)
		if fires() < RUNS or _weak > 3.0:
			stalled = true
			crank = 0.0
			_weak = 0.0
			_told.erase("starts")
			news.append("Мотор заглох: работает цилиндров %d" % working() if fires() < RUNS else "Мотор заглох. Нажми газ, чтобы завести")
		return
	if car.throttle < 0.1:
		crank = 0.0
		return
	crank += dt
	if fires() >= RUNS:
		if crank > 0.7 + 1.6 * (1.0 - fires()):
			stalled = false
			crank = 0.0
	elif crank > 2.5:
		_say("starts", "Не заводится: свечи ещё мокрые" if fires_dry() >= RUNS else "Не заводится: нужен ремонт мотора")


func _snap_belt() -> void:
	belt = 0.0
	lost["belt"] = true
	bang = maxf(bang, 0.3)
	serial += 1
	_say("belt", "Порвался ремень вентилятора: мотор не охлаждается")


## A hard blow shakes a lead off its plug.
func _shake_lead(by: float) -> void:
	loose["lead"] = float(loose.get("lead", 0.0)) + by
	if loose["lead"] < 1.0:
		return
	loose["lead"] = 0.0
	for k in [1, 3, 0, 2]:
		if lead[k] > 0.0 and lead.count(0.0) < (2 if level == REAL else 1):
			lead[k] = 0.0
			serial += 1
			_say("lead%d" % lead.count(0.0), "Слетел провод со свечи: работает цилиндров %d" % working())
			return


func _brakes(car: BuggySim, dt: float) -> void:
	var cool := 1.0 - exp(-dt / lerpf(170.0, 55.0, smoothstep(0.0, 25.0, car.speed())))
	var top := 0.0
	for i in 4:
		disc[i] = lerpf(disc[i], 25.0, cool) + car.rubbed[i] / DISC
		top = maxf(top, disc[i])
	if top > FADES + 60.0:
		_say("fade", "Тормоза перегрелись: дай им остыть")
	elif top < FADES - 100.0:
		_told.erase("fade")
	for a in 2:
		if bleeds[a] > 0.0 and fluid[a] > 0.0:       # every push of the pedal pumps more out
			fluid[a] = maxf(fluid[a] - bleeds[a] * dt * (0.15 + car.brake), 0.0)
			if fluid[a] < 0.6:
				_say("line%d" % a, "Педаль проваливается: %s тормоза" % ["передние", "задние"][a])


func _gears(car: BuggySim, dt: float, spare: float) -> void:
	plate = lerpf(plate, 60.0, 1.0 - exp(-dt / 45.0)) + car.burnt / PLATE
	if plate > CHARS:
		lining = maxf(lining - (plate - CHARS) / 9000.0 * dt / spare, 0.0 if level == REAL else 0.5)
		_say("clutch", "Сцепление горит: отпусти газ")
	elif plate < CHARS - 80.0:
		_told.erase("clutch")
	if car.gear == 0:
		return
	var g := clampi(car.gear, 0, cogs.size() - 1)
	var over := car.carried / (car.p.max_torque * car.p.boost_factor(car.boost) * BOX * spare) - 1.0
	if over > 0.0:
		cogs[g] = maxf(cogs[g] - dt * 4.0 * over, 0.0 if level == REAL else 0.4)
	_slips -= dt
	if cogs[g] < 0.4 and car.throttle > 0.5 and _slips <= 0.0 and not car.shifting():
		_slips = 2.0 + 14.0 * cogs[g]
		car.drop_gear()
		bang = maxf(bang, 0.3)
		_say("gear%d" % g, "Выбивает передачу: %s" % ("задняя" if g == 0 else str(g)))


## 1 on rock and asphalt, less where the ground gives.
static func _hard(car: BuggySim, i: int) -> float:
	return 1.0 - clampf((car.surfaces[i].roll - 0.4) / 0.6, 0.0, 1.0)


func _wheel(car: BuggySim, i: int, dt: float, spare: float) -> void:
	var had: Dictionary = _peak[i]
	_rest[i] += dt
	if car.jolt[i] > 14000.0 or car.slam[i] > 1.5:
		_rest[i] = 0.0
	elif _rest[i] > 0.12:
		had.arm = 0.0
		had.shock = 0.0
		had.pinch = 0.0
		had.coil = 0.0
		had.hub = 0.0
	# the arm: a blow against the wheel from the front bends it sooner than one from below
	var force := car.jolt[i] + KICK * car.kick[i]
	var bend := pow(maxf(force / (spare * stout("arms")) - ARM_FROM, 0.0) / ARM_SPAN, 1.25)
	bend = maxf(bend, maxf(car.slam[i] / (spare * stout("arms")) - 9.0, 0.0) / 18.0)
	if bend > had.arm:
		strain(car, i, bend - had.arm, car.kick[i] > 0.35 * car.jolt[i])
		had.arm = bend
	_hang(car, i, dt, had, force / (spare * stout("arms")), spare)
	if foot[i] == NONE:
		return
	var blow := maxf(car.slam[i] / (spare * stout("springs")) - SHOCK_FROM, 0.0) / SHOCK_SPAN
	if blow > had.shock:
		var by: float = blow - had.shock
		had.shock = blow
		hits.append(["shock", i, blow])
		bang = maxf(bang, by * 0.7)
		weeps[i] += 0.006 * by
		shock[i] = maxf(shock[i] - 0.85 * by, 0.0)
		serial += 1
		if blow > 0.12:
			_say("shock%d" % i, "Течёт амортизатор: %s" % WHEELS[i])
	if foot[i] == WHOLE and air[i] > 0.0:
		# the rim cuts the tyre on what does not give: rock, asphalt, a stone in the sand
		var firm := maxf(_hard(car, i), smoothstep(11000.0, 24000.0, car.kick[i]))
		var cut := maxf(car.crush[i] / lerpf(1.0, spare * stout("tyres"), 0.4) - PINCH, 0.0) / 0.05 * firm
		if cut > had.pinch:
			var by: float = cut - had.pinch
			had.pinch = cut
			hits.append(["tyre", i, cut])
			rim[i] = minf(rim[i] + 0.45 * by, 1.0)
			serial += 1
			if cut > 0.25:
				hole[i] = minf(hole[i] + 0.02 + 0.45 * by * by, 1.5)
				_say("tyre%d" % i, "Прокол: %s" % WHEELS[i])
	# the half shaft tires above what it is made for
	if shaft[i] > 0.0 and car.twist[i] > SHAFT * spare * stout("shafts"):
		shaft[i] -= dt * 60.0 * pow(car.twist[i] / (SHAFT * spare * stout("shafts")) - 1.0, 2.0) * (1.0 if level == REAL else 0.35)
		if shaft[i] <= 0.0:
			shaft[i] = 0.0
			hits.append(["shaft", i, car.twist[i]])
			bang = 1.0
			serial += 1
			_say("shaft%d" % i, "Лопнула полуось: %s" % WHEELS[i])


## Spring, upper mount and wheel bearing.
func _hang(car: BuggySim, i: int, dt: float, had: Dictionary, force: float, spare: float) -> void:
	var fall := maxf(car.slam[i] / (spare * stout("springs")) - 7.0, 0.0)
	if fall > had.coil:
		var by: float = fall - had.coil
		had.coil = fall
		if coil[i] > 0.0 and mount[i] > 0.0:
			coil[i] = maxf(coil[i] - by / 13.0, 0.0)
			if coil[i] <= 0.0:
				bang = 1.0
				serial += 1
				_say("coil%d" % i, "Лопнула пружина: %s" % WHEELS[i])
		if mount[i] > 0.0:
			mount[i] = maxf(mount[i] - maxf(fall - 4.0, 0.0) / 9.0 * minf(by / 3.0, 1.0), 0.0 if level == REAL else 0.3)
			if mount[i] <= 0.0:
				bang = 1.0
				serial += 1
				_say("mount%d" % i, "Оторвало амортизатор: %s" % WHEELS[i])
		if i > 1:
			_shake_lead(by * 0.12)
	if foot[i] == NONE:
		return
	var hit := maxf(force - 42000.0, 0.0) / 60000.0
	if hit > had.hub:
		bearing[i] -= 0.7 * (hit - had.hub)
		had.hub = hit
	if bearing[i] < 0.6 and car.grounded(i):           # once it has play it eats itself up
		bearing[i] -= absf(car.omega[i]) * car.radius[i] * dt / (6000.0 + 24000.0 * bearing[i]) / (spare * stout("arms"))
		_say("hub%d" % i, "Гудит ступица: %s" % WHEELS[i])
	bearing[i] = maxf(bearing[i], 0.0 if level == REAL else 0.25)
	if bearing[i] <= 0.0:
		foot[i] = NONE
		shaft[i] = 0.0
		serial += 1
		bang = 1.0
		_say("off%d" % i, "Ступица развалилась, колесо отлетело: %s" % WHEELS[i])
		car.rebuild()


## Bend the arm of a wheel by a share of what it takes to tear it off.
func strain(car: BuggySim, i: int, by: float, from_front := true) -> void:
	if foot[i] == NONE or by <= 0.0:
		return
	arm[i] += by
	bang = maxf(bang, by * 1.5)
	hits.append(["arm", i, by])
	var out := -1.0 if i % 2 == 0 else 1.0
	# hit from the front the wheel turns out, pushed up from below it turns in
	toe[i] = clampf(toe[i] + (out if from_front else -out) * by * (0.20 if i < 2 else 0.11), -0.20, 0.20)
	camber[i] = clampf(camber[i] - out * by * 0.42, -0.34, 0.34)
	rim[i] = minf(rim[i] + 0.5 * by, 1.0)
	serial += 1
	if i < 2:
		play = minf(play + 0.05 * by, 0.05)
		if play > 0.012:
			_say("play", "Люфт в руле")
	if i < 2 and rod[i] > 0.0 and from_front:
		rod[i] = maxf(rod[i] - 1.5 * by, 0.0 if level == REAL else 0.3)
		if rod[i] <= 0.0 and arm[i] < 1.0:
			wander[i] = 0.0
			_say("rod%d" % i, "Лопнула рулевая тяга: %s" % WHEELS[i])
	if arm[i] > 0.35 and bar[i / 2] > 0.0:
		bar[i / 2] = 0.0
		_say("bar%d" % (i / 2), "Сломан стабилизатор: %s" % ["передний", "задний"][i / 2])
	if arm[i] > 0.6:                 # the hose tears with it
		bleeds[i / 2] = maxf(bleeds[i / 2], 0.25)
	if arm[i] > 0.10:
		_say("arm%d" % i, "Погнут рычаг: %s" % WHEELS[i])
	if arm[i] >= 1.0:
		if level == REAL:
			foot[i] = NONE
			shaft[i] = 0.0
			shock[i] = minf(shock[i], 0.1)
			news.erase("Погнут рычаг: %s" % WHEELS[i])
			_say("off%d" % i, "Оторвало колесо: %s" % WHEELS[i])
			car.rebuild()
		arm[i] = 1.0


func _run_engine(car: BuggySim, dt: float) -> void:
	_warm(car, dt)
	if is_dead():
		return
	var rev := clampf(car.rpm / car.p.redline, 0.0, 1.1)
	oil = maxf(oil - drip * dt * (0.35 + 0.65 * rev), 0.0)
	if heat > HOT:
		_say("hot", "Мотор перегрелся: сбрось газ")
	elif heat < HOT - 15.0:
		_told.erase("hot")
	var wear := maxf(heat - SEIZES, 0.0) / 400.0 + 0.022 * (1.0 - pressure()) * rev
	engine = maxf(engine - wear * dt / stout("engine"), 0.0 if level == REAL else 0.4)
	if engine <= 0.0:
		serial += 1
		_say("dead", "Мотор заклинило")


## The oil gets hot with the work the engine does and with its friction, with or without damage. Air takes
## the heat away: a little by itself, more on the move, most of it from the fan, which turns with the
## engine. So it runs hot on a long climb at low speed and cools on the flat; one that does not run
## only cools down.
func _warm(car: BuggySim, dt: float) -> void:
	var rev := clampf(car.rpm / car.p.redline, 0.0, 1.1) if not is_dead() else 0.0
	var gain := 0.0
	if rev > 0.0:
		var work := car.throttle * rev * fires() * (1.0 + 0.5 * (car.p.boost_factor(car.boost) - 1.0))
		gain = 0.05 + 0.25 * rev + 0.47 * work + 0.55 * rev * (1.0 - pressure())
	var cooler := 1.0 + 0.3 * car.p.boost_bar               # a turbo comes with a bigger one
	var flap := lerpf(0.35, 1.0, smoothstep(55.0, 85.0, heat))        # the thermostat holds the air back
	var blown := 0.0065 * rev * fan * flap * cooler if belt > 0.0 else 0.0
	var lost_to_air := 0.0008 + 0.0014 * smoothstep(2.0, 25.0, car.speed()) * cooler + blown + 0.00006 * maxf(heat - HOT, 0.0)
	heat += (gain - lost_to_air * (heat - outside)) * dt


## Points of the frame, see BuggySim.rebuild(): left then right nose, belly, belly behind, engine
## guard, side, roof, roof behind; then the outside of each wheel.
func _body(car: BuggySim, dt: float, spare: float) -> void:
	var n := car.knock.size()
	if _felt.size() != n:
		_felt.resize(n)
		_calm.resize(n)
	var give := (_hard(car, 0) + _hard(car, 1) + _hard(car, 2) + _hard(car, 3)) * 0.25
	for j in n:
		_calm[j] += dt
		if car.knock[j] > 0.3:
			_calm[j] = 0.0
			if car.frame_contact > 0.0:
				scraped = maxf(scraped, give * smoothstep(1.0, 12.0, car.speed()))
		elif _calm[j] > 0.15:
			_felt[j] = 0.0
		var e := maxf(car.knock[j] / spare - FRAME_FROM, 0.0) / FRAME_SPAN * lerpf(0.75, 1.0, give)
		if e <= _felt[j]:
			continue
		var by := e - _felt[j]
		_felt[j] = e
		hits.append(["frame", j, e])
		bang = maxf(bang, by * 2.0)
		if j >= 14:
			if car.basis.y.y < 0.6:        # rolling over its wheels
				strain(car, j - 14, 0.5 * by, false)
			continue
		_dent(car, j, by)
		_shake_off(car, j, by)


func _dent(car: BuggySim, j: int, by: float) -> void:
	var at: Vector3 = car._frame_points[j] - Vector3(0, car.p.clearance - car.p.cg_height + 0.04, 0)
	var push: Vector3 = (car._frame_n[j] * car.basis) * (0.30 * by)
	var here: Dent = null
	for d in dents:
		if d.at.distance_to(at) < 0.30:
			here = d
	if here == null:
		if dents.size() >= DENTS:
			return
		here = Dent.new()
		here.at = at
		here.wide = 0.50 if j % 7 > 3 else 0.42
		dents.append(here)
	here.push = (here.push + push).limit_length(0.15)
	serial += 1


func _hurt(part: String, by: float, text := "") -> void:
	loose[part] = float(loose.get(part, 0.0)) + by
	if loose[part] >= 1.0 and not lost.has(part):
		lost[part] = true
		serial += 1
		if text != "":
			_say(part, text)


func _shake_off(car: BuggySim, j: int, by: float) -> void:
	var side := "l" if j < 7 else "r"
	var fr := 0 if j < 7 else 1
	match j % 7:
		0:       # nose
			_hurt("bumper", 2.0 * by)
			_hurt("lamp_" + side, 4.0 * by, "Разбита фара")
			strain(car, fr, 0.15 * by)
		1:
			strain(car, fr, 0.10 * by)
		2, 3:    # under the engine
			drip = minf(drip + 0.016 * maxf(by - 0.12, 0.0), 0.05)
			if drip > 0.0015:
				_say("oil", "Пробит картер: уходит масло")
			_shake_lead(1.4 * by)
			_hurt("pipe", 1.3 * by, "Оторвало выхлоп")
			if j % 7 == 3:
				if belt > 0.0:
					belt -= 1.2 * by
					if belt <= 0.0:
						_snap_belt()
				fan = maxf(fan - 0.35 * by, 0.25)
		4:
			_hurt("plate_" + side, 4.0 * by)
		5:
			_hurt("bar", 3.5 * by, "Разбита люстра на крыше")
			_hurt("flag", 5.0 * by)
			_hurt("lamp_" + side, 1.0 * by, "Разбита фара")
			visor = minf(visor + 1.6 * by, 1.0)
		6:
			_hurt("flag", 5.0 * by)
			_hurt("bar", 1.0 * by, "Разбита люстра на крыше")
			fan = maxf(fan - 0.9 * by, 0.25)
			visor = minf(visor + 1.0 * by, 1.0)


# --- repair -------------------------------------------------------------------------

func is_whole() -> bool:
	return faults().is_empty()


## Where the mechanic has to go for it: one of the wheels, the engine or the body.
static func place_of(key: String) -> String:
	if key in ["dents", "visor", "parts"]:
		return "body"
	var i := key.right(1)
	if not i.is_valid_int():
		return "wheel0" if key == "play" else "engine"
	if key.begins_with("bar") or key.begins_with("brake"):
		return "wheel%d" % (int(i) * 2)
	return "wheel" + i


## Where there is something to do, in the order of the work. only = keys of faults(), none = all of them.
func jobs(only := []) -> Array[String]:
	var out: Array[String] = []
	for f in faults():
		var at := place_of(f.key)
		if (only.is_empty() or f.key in only) and not at in out:
			out.append(at)
	out.sort_custom(func(a, b): return ORDER.find(a) < ORDER.find(b))
	return out


const ORDER := ["wheel0", "wheel1", "wheel2", "wheel3", "engine", "body"]
const OF_WHEEL := ["tyre", "arm", "rod", "hub", "shock", "spring", "shaft"]
const OF_ENGINE := ["motor", "oil", "belt", "valves", "leads", "filter", "turbo", "pipe", "fan", "clutch", "gears"]


## One of jobs() is done, with everything there or only what was asked for. The simulation has to be
## rebuilt afterwards.
func mend(job: String, only := []) -> void:
	if not only.is_empty():
		for key in only:
			if place_of(key) == job:
				fix(key)
	elif job == "engine":
		for key in OF_ENGINE:
			fix(key)
	elif job == "body":
		for key in ["dents", "visor", "parts"]:
			fix(key)
	else:
		var i := int(job.right(1))
		for key in OF_WHEEL:
			fix(key + str(i))
		if i % 2 == 0:
			fix("bar%d" % (i / 2))
			fix("brake%d" % (i / 2))
		if i == 0:
			fix("play")
	if job == "engine":          # it has had time to cool and to dry
		heat = minf(heat, 90.0)
		plate = 60.0
		damp.fill(0.0)
		_told.erase("hot")
		_told.erase("damp")
		if engine > 0.0 and fires() >= RUNS:
			stalled = false
	serial += 1


## One thing from faults().
func fix(key: String) -> void:
	var i := int(key.right(1)) if key.right(1).is_valid_int() else 0
	var told := [key]
	match key.rstrip("0123"):
		"wheel":
			for part in OF_WHEEL:
				fix(part + str(i))
			told = ["off%d" % i]
		"tyre":
			foot[i] = WHOLE
			air[i] = 1.0
			tread[i] = 1.0
			hole[i] = 0.0
			rim[i] = 0.0
			told.append("bare%d" % i)
		"arm":
			arm[i] = 0.0
			toe[i] = 0.0
			camber[i] = 0.0
		"rod":
			rod[i] = 1.0
			wander[i] = 0.0
		"hub":
			bearing[i] = 1.0
		"shock":
			shock[i] = 1.0
			weeps[i] = 0.0
		"spring":
			coil[i] = 1.0
			mount[i] = 1.0
			told = ["coil%d" % i, "mount%d" % i]
		"shaft":
			shaft[i] = 1.0
		"bar":
			bar[i] = 1.0
		"brake":
			fluid[i] = 1.0
			bleeds[i] = 0.0
			told = ["line%d" % i, "fade"]
			for k in 2:
				disc[i * 2 + k] = 25.0
		"play":
			play = 0.0
		"motor":
			engine = 1.0
			told = ["dead"]
		"oil":
			oil = 1.0
			drip = 0.0
		"belt":
			belt = 1.0
			lost.erase("belt")
		"valves":
			cyl.fill(1.0)
			told = ["cyl1", "cyl2", "cyl3", "cyl4"]
		"leads":
			lead.fill(1.0)
			loose.erase("lead")
			told = ["lead1", "lead2"]
		"filter":
			filter = 1.0
		"turbo":
			turbine = 1.0
		"pipe":
			lost.erase("pipe")
			loose.erase("pipe")
		"fan":
			fan = 1.0
		"clutch":
			lining = 1.0
		"gears":
			cogs.fill(1.0)
			told = range(8).map(func(g): return "gear%d" % g)
		"dents":
			dents.clear()
		"visor":
			visor = 0.0
		"parts":
			for k in lost.keys():
				if not k in ["belt", "pipe"]:
					told.append(k)
					lost.erase(k)
					loose.erase(k)
	for k in told:
		_told.erase(k)


## Without the water on them.
func fires_dry() -> float:
	return (cyl[0] * lead[0] + cyl[1] * lead[1] + cyl[2] * lead[2] + cyl[3] * lead[3]) * 0.25


func _lost_outside() -> int:
	return lost.size() - int(lost.has("belt")) - int(lost.has("pipe"))


func mend_all() -> void:
	for j in ORDER:
		mend(j)
	loose.clear()
	news.clear()


## All that is broken. key = for fix(), text = on the inspection sheet, bad = 0 .. 1, wheel = where it is
## written, -1 below the drawing. This list alone decides what is whole, what is ringed and what can be repaired.
func faults() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var add := func(key: String, text: String, bad: float, wheel := -1) -> void:
		out.append({"key": key, "text": text, "bad": bad, "wheel": wheel})
	for i in 4:
		if foot[i] == NONE:
			add.call("wheel%d" % i, "нет колеса", 1.0, i)
			continue
		if foot[i] == BARE:
			add.call("tyre%d" % i, "нет шины", 1.0, i)
		elif air[i] < 0.99 or hole[i] > 0.0:
			add.call("tyre%d" % i, "спущено" if air[i] < 0.3 else "травит, %d%%" % roundi(air[i] * 100.0), 1.0 - 0.6 * air[i], i)
		elif rim[i] > 0.15:
			add.call("tyre%d" % i, "диск бьёт", 0.3, i)
		if arm[i] > 0.02:
			add.call("arm%d" % i, "гнутый рычаг", clampf(arm[i] * 1.6, 0.2, 1.0), i)
		if shock[i] < 0.95 or weeps[i] > 0.0:
			add.call("shock%d" % i, "амортизатор %d%%" % roundi(shock[i] * 100.0), 1.0 - shock[i] * 0.8, i)
		if mount[i] <= 0.0:
			add.call("spring%d" % i, "стойка оторвана", 1.0, i)
		elif coil[i] <= 0.0:
			add.call("spring%d" % i, "пружина лопнула", 0.95, i)
		elif coil[i] < 0.6 or mount[i] < 0.5:
			add.call("spring%d" % i, "пружина устала" if coil[i] < 0.6 else "стойка надорвана", 0.4, i)
		if is_loose(i):
			add.call("rod%d" % i, "тяга лопнула", 1.0, i)
		elif rod[i] < 0.6:
			add.call("rod%d" % i, "тяга погнута", 0.4, i)
		if bearing[i] < 0.8:
			add.call("hub%d" % i, "ступица гудит", 1.0 - bearing[i], i)
		if shaft[i] <= 0.0:
			add.call("shaft%d" % i, "полуось лопнула", 1.0, i)
		elif shaft[i] < 0.7:
			add.call("shaft%d" % i, "полуось устала", 0.5, i)
	if engine <= 0.0:
		add.call("motor", "мотор заклинило", 1.0)
	elif engine < 0.95:
		add.call("motor", "мотор изношен, %d%%" % roundi(engine * 100.0), 1.0 - engine)
	var burnt := 0
	for v in cyl:
		burnt += int(v < 0.9)
	if burnt > 0:
		add.call("valves", "прогорели клапаны: %d" % burnt, 0.6 + 0.1 * burnt)
	if lead.has(0.0):
		add.call("leads", "слетели провода свечей: %d" % lead.count(0.0), 0.6)
	if drip > 0.0 or oil < 0.95:
		add.call("oil", "масла %d%%" % roundi(oil * 100.0), 1.0 - 0.8 * oil)
	if belt <= 0.0:
		add.call("belt", "нет ремня", 0.95)
	elif belt < 0.5:
		add.call("belt", "ремень истёрт", 0.4)
	if filter < 0.7:
		add.call("filter", "фильтр забит", 1.0 - filter)
	if turbine < 0.9:
		add.call("turbo", "турбина сгорела" if turbine <= 0.0 else "турбина %d%%" % roundi(turbine * 100.0), 1.0 - 0.6 * turbine)
	if lost.has("pipe"):
		add.call("pipe", "нет выхлопа", 0.5)
	if fan < 0.95:
		add.call("fan", "обдув %d%%" % roundi(fan * 100.0), 1.0 - fan)
	if lining < 0.95:
		add.call("clutch", "сцепление %d%%" % roundi(lining * 100.0), 1.0 - lining)
	var worst := 0
	for g in cogs.size():
		if cogs[g] < cogs[worst]:
			worst = g
	if cogs[worst] < 0.7:
		add.call("gears", ("задняя передача" if worst == 0 else "%d-я передача" % worst) + (" вылетает" if cogs[worst] < 0.4 else " шумит"), 1.0 - cogs[worst])
	for a in 2:
		if bar[a] < 1.0:
			add.call("bar%d" % a, ["передний", "задний"][a] + " стабилизатор сломан", 0.6)
		if fluid[a] < 0.98 or bleeds[a] > 0.0:
			add.call("brake%d" % a, ["передние", "задние"][a] + " тормоза текут", 0.9)
	if play > 0.008:
		add.call("play", "люфт руля", play * 20.0)
	if visor > 0.05:
		add.call("visor", "визор треснул", visor)
	if not dents.is_empty():
		add.call("dents", "рама помята", 0.4)
	if _lost_outside() > 0:
		add.call("parts", "потеряно деталей: %d" % _lost_outside(), 0.4)
	return out
