class_name CrawlerSim
extends RefCounted
## A light tracked carrier: 3.75 t empty, 115 hp, front sprockets, six road wheels a side on
## torsion bars, side clutches and brakes for steering, and it swims.
##
##   * the body has 6 degrees of freedom; every road wheel has its own spring. The track is a
##     band under tension around the wheels: what it presses on between two of them lifts both
##   * a trunk meets the round wheels and the band between them, so every wheel climbs it in
##     its turn, and the grousers bite into the wood
##   * every track is a row of 15 patches from the sprocket down the front slope, along the
##     ground and up again. Each patch sinks into its own soil: elastic at first, then the
##     soil flows (Bingham: only above the pressure it can bear, and slowly). So it sinks when
##     it stands and stays on top when it keeps moving
##   * grip comes from shearing the soil (Janosi-Hanamoto): the shear grows along the track
##     from front to rear, and is limited by cohesion and friction of what is under it
##   * a slipping track digs; in deep mud the belly comes to rest on it, takes the load off the
##     tracks and sticks
##   * hull in water: buoyancy of ten columns, drag, and the tracks paddle
##   * engine, main clutch, four gears, side clutches and brakes are solved together
##
## Metres, seconds, newtons, radians. Axes as in Godot: x right, y up, -z forward.
## Dimensions, weight, power, top speed and ground pressure are those of the GAZ-71 (GT-SM);
## springs, gears, soil and water are chosen by reason and by the tests.

const G := 9.81
const SUBSTEPS := 4

# body
const MASS := 4700.0                       # with crew, fuel, winch and most of a tonne on the bed
const INERTIA := Vector3(11900.0, 13400.0, 3500.0)
const HIGH := 0.86                         # m, centre of gravity above the ground
const HALF_TRACK := 1.09                   # m, middle of a track from the middle
const BELLY := 0.38                        # m above the ground

# tracks: z and height above the ground of the patches, way the face looks (z, y)
const WHEEL_Z := [-1.55, -0.90, -0.25, 0.40, 1.05, 1.70]
const WHEEL_R := 0.31
const PATCHES := 15                        # a side: 2 front slope, 1 nose, 6 wheels, 5 between, 1 rear
const WIDE := 0.30                         # m
const PITCH := 0.325                       # m of track per patch
const SPROCKET := 0.25                     # m
const TRACK_MASS := 340.0                  # kg a side with everything that turns

const SPRING := 41000.0                    # N/m a wheel
const DAMPER := 3700.0
const SAG := 0.094                         # m at rest
const TRAVEL := 0.22
const STOP := 420000.0
const TIGHT := 9500.0                      # N, tension of the band at rest
const AXLE := Vector2(-2.15, 0.62)         # sprocket: z, height above the ground
const DRUM := 0.29                         # m, sprocket with the track on it
const WOOD_K := 330000.0                   # N/m, rubber and steel on a trunk
const BITE := 0.92                         # grousers across the grain of a trunk
const BITE_SIDE := 0.66

# engine and gears
const TORQUE := [[500, 150], [800, 215], [1200, 250], [1700, 276], [2200, 284], [2700, 275], [3200, 252], [3400, 150], [3550, 0], [4000, -80]]
const GEARS := [6.55, 3.09, 1.71, 1.0]
const REVERSE := 7.77
const FINAL := 6.03
const EFF := 0.84
const IDLE := 620.0
const ENGINE_J := 0.55
const SHIFT := 0.55                        # s
const SIDE_CLUTCH := 10500.0               # Nm at the sprocket
const SIDE_BRAKE := 9000.0
const FOOT := 0.33                         # share of it that the pedal uses: both sides at once
const WINCH_PULL := 30000.0                # N
const WINCH_SPEED := 0.32                  # m/s
const WINCH_LONG := 45.0


## The ground under one patch.
class Soil extends RefCounted:
	var deep := 0.0        # m of mud
	var wet := 0.0
	var rock := 0.0
	var pressed := 0.0     # m so far
	var k := 1.0e6         # Pa/m, elastic
	var bear := 1.0e5      # Pa, holds this much without flowing
	var flow := 1.0e5      # Pa s/m
	var coh := 0.0         # Pa
	var tan_ := 0.6
	var shear := 0.03      # m


var map: BogMap
var logs: LogPile
var trees: Forest               # null in tests without a forest

# --- body ---
var pos := Vector3.ZERO
var rot := Quaternion.IDENTITY
var basis := Basis.IDENTITY
var vel := Vector3.ZERO
var ang := Vector3.ZERO         # body frame

# --- controls ---
var throttle := 0.0
var brake := 0.0
var lever := [0.0, 0.0]         # left, right: 0 .. 0.5 lets the clutch go, 0.5 .. 1 brakes
var gear := 1                   # -1, 1 .. 4
var manual := false
var rpm := IDLE
var stalled := false

# --- tracks: 0 left, 1 right ---
var turn := [0.0, 0.0]          # rad/s of the sprockets
var run := [0.0, 0.0]           # m the track has moved, for drawing
var comp := PackedFloat64Array()        # wheel springs pressed in, 12
var _load := PackedFloat64Array()       # N on every patch, 30
var _shear := PackedVector2Array()      # m the soil has been sheared (along, across)
var _soil: Array[Soil] = []
var _height := PackedFloat64Array()     # ground under every patch
var _normal := PackedVector3Array()
var _belly_h := PackedFloat64Array()
var _belly_n := PackedVector3Array()
var _belly_soil: Array[Soil] = []
var _spots := PackedVector3Array()      # patches in the body frame at rest
var _face := PackedVector3Array()       # outward normals there
var _along := PackedVector3Array()      # way of the track there (towards the front)
var _stamp := 0
var _pressed_by := PackedFloat64Array()
var _shaft := 0.0               # rad/s behind the gearbox
var _shift := 0.0
var _hold := 0.0
var _need := 0.0                # N, what it takes to go on
var _logs: Array[LogPile.Trunk] = []
# trunks where they cross a track, in the body frame
var _cut_n := 0
var _cut_log: Array[LogPile.Trunk] = []
var _cut_side := PackedInt32Array()
var _cut_z := PackedFloat64Array()
var _cut_y := PackedFloat64Array()
var _cut_r := PackedFloat64Array()
var _cut_u := PackedFloat64Array()      # where along the trunk
var _cut_load := PackedFloat64Array()   # N, all wheels and the band together
var _cut_at := PackedVector2Array()     # z, y of the load, times the load
var _cut_out := PackedVector2Array()    # its direction, times the load
var _lift := PackedFloat64Array()       # N, what the band does to every wheel
var _trees: Array = []
var _hull := PackedVector3Array()
var _hull_h := PackedFloat64Array()

# --- winch ---
var hook := Vector3.INF         # where the cable is tied
var rope := 0.0                 # m let out
var reeling := false
var pull := 0.0                 # N

# --- what others want to know ---
var vx := 0.0
var slip := [0.0, 0.0]          # m/s
var sunk := 0.0                 # m, tracks in the mud, average
var on_belly := 0.0             # 0 .. 1, share of the weight the belly carries
var afloat := 0.0               # 0 .. 1
var wade := 0.0                 # m of water at the hull
var splash := 0.0               # m/s with which the bow went into water or mud
var knock := 0.0                # m/s, blow against something hard
var stir := [0.0, 0.0]          # 0 .. 1, how much mud each track throws
var effort := 0.0               # 0 .. 1 load of the engine
var crack := 0.0                # a tree has just been broken
var felt := 0.0                 # m/s2, blow that goes through the hull in this tick
var clap := 0.0                 # m/s, a wheel or shoe that has just come down on a trunk
var _calm := 0.7                # s, just put down: that is no blow
var on_wood := 0.0              # N, load that rests on trunks
var tight := [TIGHT, TIGHT]     # N, tension of the bands


func _init(on: BogMap, pile: LogPile = null, forest: Forest = null) -> void:
	map = on
	logs = pile
	trees = forest
	for i in 12:
		comp.append(SAG)
	for side in 2:
		var x := HALF_TRACK * (1.0 if side else -1.0)
		var y := -HIGH
		# front to rear: nose, two on the slope, wheels and what hangs between them, rear
		_patch(Vector3(x, y + 0.62, -2.42), Vector3(0, -0.10, -1.0))
		_patch(Vector3(x, y + 0.34, -2.22), Vector3(0, -0.62, -0.78))
		_patch(Vector3(x, y + 0.13, -1.90), Vector3(0, -0.86, -0.50))
		for w in 6:
			_patch(Vector3(x, y, WHEEL_Z[w]), Vector3.DOWN)
			if w < 5:
				_patch(Vector3(x, y + 0.012, (WHEEL_Z[w] + WHEEL_Z[w + 1]) * 0.5), Vector3.DOWN)
		_patch(Vector3(x, y + 0.16, 2.02), Vector3(0, -0.80, 0.60))
	_load.resize(PATCHES * 2)
	_shear.resize(PATCHES * 2)
	_height.resize(PATCHES * 2)
	_normal.resize(PATCHES * 2)
	_pressed_by.resize(PATCHES * 2 + 8)
	for i in PATCHES * 2:
		_soil.append(Soil.new())
	_lift.resize(12)
	_belly_h.resize(10)
	_belly_n.resize(10)
	for i in 10:
		_belly_soil.append(Soil.new())
	for x in [-1.22, 1.22]:
		for z in [-2.45, 2.45]:
			_hull.append(Vector3(x, 0.10, z))
		_hull.append(Vector3(x * 0.8, 0.88, -1.0))
		_hull.append(Vector3(x * 0.95, 0.55, 2.3))
	_hull_h.resize(_hull.size())


func _patch(at: Vector3, face: Vector3) -> void:
	_spots.append(at)
	_face.append(face.normalized())
	_along.append(Vector3(1, 0, 0).cross(face.normalized()))


# --- placing --------------------------------------------------------------------------

func place(x: float, z: float, heading_: float, drop := 0.05) -> void:
	var n := map.normal(x, z, 1.5)
	var f := Vector3(sin(heading_), 0, -cos(heading_))
	var r := f.cross(n).normalized()
	basis = Basis(r, n, r.cross(n)).orthonormalized()
	rot = basis.get_rotation_quaternion()
	var high := map.height(x, z)
	for i in PATCHES * 2:
		var c := basis * (_spots[i] + Vector3(0, HIGH, 0))
		high = maxf(high, map.height(x + c.x, z + c.z) - c.y)
	high = minf(high, map.height(x, z) + 0.6)
	if high < -1.0:
		high = -1.0                # it floats
	pos = Vector3(x, high, z) + n * HIGH + Vector3(0, drop, 0)
	vel = Vector3.ZERO
	ang = Vector3.ZERO
	turn = [0.0, 0.0]
	_shaft = 0.0
	gear = 1
	rpm = IDLE
	stalled = false
	throttle = 0.0
	lever = [0.0, 0.0]
	_calm = 0.7
	comp.fill(SAG)
	_shear.fill(Vector2.ZERO)
	_load.fill(0.0)
	loose()


func heading() -> float:
	return atan2(-basis.z.x, basis.z.z)


func speed() -> float:
	return vel.length()


func gear_label() -> String:
	return "R" if gear < 0 else str(gear)


func shifting() -> bool:
	return _shift > 0.0


## Tilt to the front and to the side, rad.
func lean() -> Vector2:
	return Vector2(asin(clampf(-basis.z.y, -1, 1)), asin(clampf(-basis.x.y, -1, 1)))


# --- winch ------------------------------------------------------------------------------

func bow() -> Vector3:
	return pos + basis * Vector3(0, -0.10, -2.62)


func tie(to: Vector3) -> void:
	hook = to
	rope = bow().distance_to(to)
	reeling = false


func loose() -> void:
	hook = Vector3.INF
	reeling = false
	pull = 0.0


func tied() -> bool:
	return hook != Vector3.INF


# --- gears ------------------------------------------------------------------------------

func ratio() -> float:
	return (-REVERSE if gear < 0 else float(GEARS[gear - 1])) * FINAL


static func torque_at(n: float) -> float:
	for i in range(1, TORQUE.size()):
		if n <= TORQUE[i][0]:
			var a: Array = TORQUE[i - 1]
			var b: Array = TORQUE[i]
			return lerpf(a[1], b[1], clampf((n - a[0]) / float(b[0] - a[0]), 0.0, 1.0))
	return -80.0


func set_gear(g: int) -> void:
	if g == gear or g == 0 or g < -1 or g > 4:
		return
	if (g < 0) != (gear < 0) and absf(vx) > 0.8:
		return
	gear = g
	_shift = SHIFT
	_hold = 1.2


## Up only when the next gear can pull what is needed here: in mud a lost second costs the way.
func _choose_gear(dt: float) -> void:
	_hold -= dt
	if manual or gear < 1 or _shift > 0.0:
		return
	var r: float = GEARS[gear - 1]
	if gear < 4 and rpm > 2750.0 and _hold <= 0.0 and vx > 0.5:
		var n: float = rpm * GEARS[gear] / r
		var there: float = torque_at(n) * GEARS[gear] * FINAL * EFF / SPROCKET
		if there * 0.80 > _need and slip[0] + slip[1] < 0.25 * absf(vx) * 2.0 + 0.4:
			set_gear(gear + 1)
	elif gear > 1 and rpm < (1500.0 if throttle > 0.3 else 1000.0) and _hold <= SHIFT:
		set_gear(gear - 1)
		_hold = 1.8


# --- step -------------------------------------------------------------------------------

## Pedals 0 .. 1, levers 0 .. 1 (left, right).
func step(dt: float, gas: float, stop: float, left: float, right: float) -> void:
	throttle = move_toward(throttle, clampf(gas, 0.0, 1.0), dt * (3.0 if gas > throttle else 6.0))
	brake = move_toward(brake, clampf(stop, 0.0, 1.0), dt * (3.5 if stop > brake else 8.0))
	lever[0] = move_toward(lever[0], clampf(left, 0.0, 1.0), dt * 3.2)
	lever[1] = move_toward(lever[1], clampf(right, 0.0, 1.0), dt * 3.2)
	splash = 0.0
	knock = 0.0
	crack = 0.0
	clap = 0.0
	_feel(dt)
	_choose_gear(dt)
	if _shift > 0.0:
		_shift -= dt
	if logs:
		_logs = logs.near(pos, 3.4)
		logs.sort_out(_logs, dt / SUBSTEPS)
	var h := dt / SUBSTEPS
	var before := vel
	on_wood = 0.0
	for k in SUBSTEPS:
		_substep(h)
		if logs:
			logs.step(h, _logs)
	vx = vel.dot(-basis.z)
	_calm = maxf(_calm - dt, 0.0)
	felt = (vel - before).length() / dt if _calm <= 0.0 else 0.0
	_stamp += 1
	if _stamp % 2 == 0:
		_knead(dt * 2.0)


func _read_soil(x: float, z: float, s: Soil, pressed: float) -> void:
	s.deep = map.deep(x, z)
	s.wet = map.liquid(x, z)
	s.rock = map.rock(x, z)
	s.pressed = pressed
	var w := s.wet
	# what the mud itself can do
	var bear := 62000.0 * exp(-4.17 * pow(w, 1.33)) + 150000.0 * exp(-3.58 * pow(w, 1.57)) * maxf(pressed, 0.0)
	bear *= 1.0 + 0.55 * map.stiff(x, z)       # never the same on both sides: it rocks its way through
	if pressed < 0.0:
		bear *= 0.5                       # heaped up and loose
	var k := lerpf(1.3e6, 0.20e6, minf(w * 1.3, 1.0))
	var coh := lerpf(7000.0, 2900.0, w)
	var tan_ := lerpf(0.76, 0.10, pow(w, 0.85))
	# near its floor the firm ground takes over, smeared with mud
	var through := smoothstep(s.deep - 0.10, s.deep - 0.01, pressed)
	s.bear = lerpf(bear, 700000.0, through * through)
	s.k = lerpf(k, 1.8e6, through)
	s.coh = lerpf(coh, 3800.0, through)
	s.tan_ = lerpf(tan_, lerpf(0.70, 0.46, w), through)
	s.flow = 260000.0 * exp(-4.2 * pow(w, 0.78))
	s.shear = lerpf(0.024, 0.055, w)
	if s.rock > 0.01:
		s.k = lerpf(s.k, 4.0e6, s.rock)
		s.bear = lerpf(s.bear, 3.0e6, s.rock)
		s.coh = lerpf(s.coh, 500.0, s.rock)
		s.tan_ = lerpf(s.tan_, 0.80, s.rock)
		s.shear = lerpf(s.shear, 0.014, s.rock)


## The ground, once a tick.
func _feel(_dt: float) -> void:
	for i in PATCHES * 2:
		var c := pos + basis * _spots[i]
		# a track is as wide as three cells: both edges and the middle
		var side := basis.x * 0.10
		var r0 := map.work.rut(c.x, c.z)
		var r1 := map.work.rut(c.x - side.x, c.z - side.z)
		var r2 := map.work.rut(c.x + side.x, c.z + side.z)
		var pressed := (r0 + r1 + r2) / 3.0
		_height[i] = map.virgin(c.x, c.z) - pressed
		_normal[i] = map.normal(c.x, c.z, 0.30)
		_read_soil(c.x, c.z, _soil[i], pressed)
	for i in 10:
		var c := pos + basis * _belly_spot(i)
		_belly_h[i] = map.height(c.x, c.z)
		_belly_n[i] = map.normal(c.x, c.z, 0.4)
		_read_soil(c.x, c.z, _belly_soil[i], map.virgin(c.x, c.z) - _belly_h[i])
	for i in _hull.size():
		var c := pos + basis * _hull[i]
		_hull_h[i] = map.height(c.x, c.z)
	_trees = trees.near(pos, 3.6) if trees else []


## Belly: two rows of four, and two under the bow.
func _belly_spot(i: int) -> Vector3:
	if i < 8:
		return Vector3(-0.42 if i % 2 == 0 else 0.42, BELLY - HIGH, -1.62 + 1.12 * (i / 2))
	return Vector3(-0.55 if i == 8 else 0.55, BELLY + 0.26 - HIGH, -2.42)


## Everything that pushes on the body in this substep.
var _f := Vector3.ZERO
var _t := Vector3.ZERO


func _apply(f: Vector3, r: Vector3) -> void:
	_f += f
	_t += r.cross(f)


func _substep(h: float) -> void:
	_f = Vector3(0, -MASS * G, 0)
	_t = Vector3.ZERO
	var ang_w := basis * ang
	var up := basis.y
	var right := basis.x
	var ground := [0.0, 0.0]            # N along each track, what the ground gives
	var fluid := 1.0                    # share of the hull out of the water
	var low := map.water(pos.x, pos.z)

	_cut_logs()
	# --- the band between the wheels first, it lifts them; then the wheels ---
	for side in 2:
		var first := side * PATCHES
		var vt: float = turn[side] * SPROCKET
		slip[side] = 0.0
		var firm := 4.0 * float(tight[side]) / 0.65
		for w in 6:
			_lift[side * 6 + w] = 0.0
		_band_on_logs(side)
		for g in 5:
			var i := first + 4 + g * 2
			var at := _spots[i]
			at.y += (comp[side * 6 + g] + comp[side * 6 + g + 1]) * 0.5 - SAG
			var r := basis * at
			var pen := (_height[i] - pos.y - r.y) * _normal[i].y * maxf(up.dot(_normal[i]), 0.0)
			if pen > 0.0:
				var k := _soil[i].k * WIDE * PITCH
				var hang := firm + 420000.0 * pen
				var stiff := k * hang / (k + hang)
				var v := vel + ang_w.cross(r)
				_load[i] = clampf(stiff * pen - v.dot(_normal[i]) * minf(stiff * 0.045, 5200.0), 0.0, 90000.0)
				_lift[side * 6 + g] += _load[i] * 0.5
				_lift[side * 6 + g + 1] += _load[i] * 0.5
			else:
				_load[i] = 0.0
		for w in 6:
			var i := first + 3 + w * 2
			var c := side * 6 + w
			# the wheel hangs SAG lower when nothing presses it in
			var r := basis * (_spots[i] - Vector3(0, SAG, 0))
			var s := _soil[i]
			var cosine := maxf(_normal[i].dot(up), 0.2)
			var pen := (_height[i] - pos.y - r.y) * _normal[i].y / cosine
			var k := s.k * WIDE * PITCH
			var was := comp[c]
			var on := pen > was
			var all := DAMPER / h + SPRING + (k if on else 0.0)
			var sum := DAMPER / h * was + (k * pen if on else 0.0) + _lift[c]
			# trunks under it: springs along the line from trunk to hub
			var hub := Vector2(WHEEL_Z[w], WHEEL_R - HIGH - SAG + was)
			var found := 0
			for q in _cut_n:
				if _cut_side[q] != side:
					continue
				var d := hub - Vector2(_cut_z[q], _cut_y[q])
				var reach := WHEEL_R + _cut_r[q]
				if absf(d.x) >= reach or d.length_squared() >= reach * reach:
					continue
				var far := maxf(d.length(), 0.05)
				var n := d / far
				all += WOOD_K * n.y * n.y
				sum += WOOD_K * n.y * (reach - far + n.y * was)
				found += 1
			var x := sum / all
			if x > TRAVEL:
				x = (sum + STOP * TRAVEL) / (all + STOP)
			x = maxf(x, 0.0)
			comp[c] = x
			_load[i] = maxf(k * (pen - x), 0.0) if on else 0.0
			if found > 0:
				hub.y += x - was
				for q in _cut_n:
					if _cut_side[q] == side:
						_press_log(q, hub, WHEEL_R, WOOD_K)
		_press_drum(side)
		for n in PATCHES:
			var i := first + n
			var wheel := n >= 3 and n <= 13 and n % 2 == 1
			var at := _spots[i]
			if wheel:
				at.y += comp[side * 6 + (n - 3) / 2] - SAG
			elif n > 3 and n < 13:
				at.y += (comp[side * 6 + (n - 4) / 2] + comp[side * 6 + (n - 2) / 2]) * 0.5 - SAG
			var r := basis * at
			var face := basis * _face[i]
			var norm := (_normal[i] - face).normalized() if not wheel else (_normal[i] + up).normalized()
			var v := vel + ang_w.cross(r)
			if n < 3 or n == PATCHES - 1:
				var pen := (_height[i] - pos.y - r.y) * _normal[i].y * maxf(-face.dot(_normal[i]), 0.0)
				if pen > 0.0:
					var s := _soil[i]
					var k := s.k * WIDE * PITCH
					var hang := 95000.0 + 420000.0 * pen
					var stiff := k * hang / (k + hang)
					_load[i] = clampf(stiff * pen - v.dot(norm) * minf(stiff * 0.045, 5200.0), 0.0, 90000.0)
				else:
					_load[i] = 0.0
			var load_n := _load[i]
			if load_n <= 0.0:
				_shear[i] = Vector2.ZERO
				continue
			var s := _soil[i]
			var way := basis * _along[i]
			way = (way - norm * way.dot(norm)).normalized()
			var across := way.cross(norm)
			# how the track moves over the soil
			var vs := Vector2(vt - v.dot(way), -v.dot(across))
			slip[side] += absf(vs.x) / PATCHES
			var before := Vector2.ZERO
			var follows := vt >= 0.0
			if follows and n > 0:
				before = _shear[i - 1]
			elif not follows and n < PATCHES - 1:
				before = _shear[i + 1]
			var j := _shear[i] + (vs - (_shear[i] - before) * (absf(vt) / PITCH)) * h
			j = j.limit_length(s.shear * 4.0)
			_shear[i] = j
			var u := j / s.shear + vs * 0.05 / maxf(s.shear, 0.02) * 0.5
			var big := u.length()
			var hold := s.coh * WIDE * PITCH * minf(load_n / 600.0, 1.0) + load_n * s.tan_
			var f := Vector2.ZERO
			if big > 1e-6:
				f = u / big * hold * (1.0 - exp(-big))
			# in a rut the walls hold the track, and mud drags along its sides
			var buried := clampf(s.pressed, 0.0, 0.6)
			f.y += -v.dot(across) * buried * 900.0
			# grousers throw mud back like paddles: spinning pushes a little, and digs a lot
			f.x += clampf(vs.x, -5.0, 5.0) * s.wet * buried * 480.0
			var drag := buried * PITCH * 2.0 * s.wet * (240.0 + 560.0 * absf(v.dot(way)))
			drag += s.wet * s.wet * minf(s.deep, 0.8) * (80.0 + 300.0 * absf(v.dot(way)))     # stirring it takes power
			var force := norm * load_n + way * f.x + across * f.y - way * drag * clampf(v.dot(way) / 0.2, -1.0, 1.0)
			ground[side] += f.x
			_apply(force, r)

	# --- belly and bow ---
	var carried := 0.0
	for i in 10:
		var bow_ := i >= 8
		var r := basis * _belly_spot(i)
		var n := _belly_n[i]
		var pen := (_belly_h[i] - pos.y - r.y) * n.y
		if pen <= 0.0:
			_pressed_by[PATCHES * 2 + mini(i, 7)] = 0.0
			continue
		var s := _belly_soil[i]
		var norm := (n + basis * Vector3(0, 0.55, 0.83)).normalized() if bow_ else (n + up).normalized()
		var v := vel + ang_w.cross(r)
		var area := 0.78
		var k := minf(s.k, 0.55e6) * area * 0.35
		var press := maxf(k * pen - v.dot(norm) * minf(k * 0.06, 14000.0), 0.0)
		var vt := v - norm * v.dot(norm)
		var hold := press * lerpf(0.42, 0.05, s.wet) + area * 330.0 * s.wet * minf(press / 1500.0, 1.0)
		_apply(norm * press - vt * (hold / maxf(vt.length(), 0.25)), r)
		if not bow_:
			carried += press
			_pressed_by[PATCHES * 2 + i] = press / area
		elif v.z * basis.z.z + v.x * basis.z.x < -1.2 and s.wet > 0.4:
			splash = maxf(splash, v.dot(-basis.z))
	on_belly = lerpf(on_belly, clampf(carried / (MASS * G), 0.0, 1.0), 0.02)

	# --- roof and corners, for when it goes over ---
	for i in _hull.size():
		var r := basis * _hull[i]
		var pen := _hull_h[i] - pos.y - r.y
		if pen > 0.0:
			var v := vel + ang_w.cross(r)
			var press := maxf(90000.0 * pen - 7000.0 * v.y, 0.0)
			_apply(Vector3(0, press, 0) - Vector3(v.x, 0, v.z) * (0.5 * press / maxf(v.length(), 0.4)), r)

	# --- water ---
	var under := 0.0
	if low > 0.0 or pos.y < 1.6:
		var flow := map.current(pos.x, pos.z)
		for iz in 5:
			for side in [-1.0, 1.0]:
				var z := -2.05 + 1.02 * iz
				var bottom := basis * Vector3(side * 0.55, (BELLY if iz > 0 else BELLY + 0.22) - HIGH, z)
				var c := pos + bottom
				if map.height(c.x, c.z) > 0.0:
					continue
				var d := -c.y
				if d <= 0.0:
					continue
				# the tub between the tracks, wider above them
				var volume := 1.02 * (0.86 * minf(d, 1.15) + 0.40 * clampf(d - 0.55, 0.0, 0.6))
				under += minf(d, 1.0) / 10.0
				var v := vel + ang_w.cross(bottom)
				var lift := Vector3(0, volume * 1000.0 * G - v.y * 900.0 * minf(d * 2.0, 1.0), 0)
				_apply(lift, basis * Vector3(side * 0.62, -HIGH + BELLY + d * 0.5, z))
				if iz == 0 and d > 0.1 and vel.dot(-basis.z) > 1.2:
					splash = maxf(splash, vel.dot(-basis.z))
		if under > 0.0:
			var rel := vel - flow
			var vf := rel.dot(-basis.z)
			var vs := rel.dot(right)
			var area := 2.3 * under
			_apply(basis.z * (vf * absf(vf) * 500.0 * 0.85 * area + vf * 160.0 * under), basis * Vector3(0, -0.25, 0))
			_apply(-right * (vs * absf(vs) * 500.0 * 1.1 * 5.0 * under + vs * 700.0 * under), basis * Vector3(0, -0.3, 0))
			_t -= ang_w * 5200.0 * under
			# the lower run paddles, the upper one is covered by the sponsons
			for side in 2:
				var vt: float = turn[side] * SPROCKET
				var rush := vt - vf
				var f := 1150.0 * tanh(rush * absf(rush) / 9.0) * minf(under * 1.4, 1.0)
				var r := basis * Vector3(HALF_TRACK * (1.0 if side else -1.0), -HIGH + 0.2, 0)
				_apply(-basis.z * f, r)
				ground[side] += f
	wade = under
	afloat = 0.0

	_grip_logs(ang_w, ground, h)
	_touch_logs(ang_w)
	_touch_trees(ang_w)

	# --- winch ---
	pull = 0.0
	if tied():
		if reeling:
			rope = maxf(rope - WINCH_SPEED * h, 1.6)
		var r := basis * Vector3(0, -0.10, -2.62)
		var d := hook - pos - r
		var far := d.length()
		if far > rope:
			pull = clampf((far - rope) * 70000.0, 0.0, WINCH_PULL)
			if pull >= WINCH_PULL:
				rope = far - WINCH_PULL / 70000.0       # the drum slips
			_apply(d / far * pull, r)
		else:
			rope = maxf(far, 1.6) if reeling else rope

	for side in 2:                     # driving pulls the band tight, braking lets it hang
		tight[side] = lerpf(tight[side], clampf(TIGHT + 0.45 * ground[side], 4000.0, 26000.0), 0.03)
	_drive(h, ground)

	# --- air is nothing at this speed; integrate ---
	vel += _f / MASS * h
	vel = vel.limit_length(30.0)
	pos += vel * h
	var tb := _t * basis
	ang += (tb - ang.cross(INERTIA * ang)) / INERTIA * h
	ang -= ang * 0.25 * h
	var by := ang.length() * h
	if by > 1e-9:
		rot = (rot * Quaternion(ang.normalized(), by)).normalized()
		basis = Basis(rot)
	# whatever happens, the middle does not go through the floor
	var floor_ := map.firm(pos.x, pos.z) + 0.25
	if pos.y < floor_:
		pos.y = floor_
		vel.y = maxf(vel.y, 0.0)


## Engine, main clutch, shaft, side clutches, brakes: every one an impulse with a limit,
## worked out in turn until they agree.
func _drive(h: float, ground: Array) -> void:
	var g := ratio()
	var we := rpm * TAU / 60.0
	var gas := throttle
	if stalled:
		gas = 0.0
	var idle := clampf((IDLE - rpm) * 1.6, 0.0, 190.0) if not stalled else 0.0
	var friction := 24.0 + rpm * 0.017
	var tq := gas * torque_at(rpm) + maxf(idle, 0.0) - (1.0 - gas) * friction
	we = maxf(we + tq / ENGINE_J * h, 0.0)
	effort = lerpf(effort, gas * clampf(torque_at(rpm) / 284.0, 0.0, 1.0), 0.03)
	var jt := TRACK_MASS * SPROCKET * SPROCKET
	var js := 1.4
	var w := [turn[0], turn[1]]
	for side in 2:
		w[side] -= ground[side] * SPROCKET / jt * h
		var rub := (110.0 + 5.0 * absf(w[side])) / jt * h
		w[side] = move_toward(w[side], 0.0, rub)
	var ws := _shaft
	# main clutch: closes as the engine picks up, opens before it stalls and during a shift
	var grip := smoothstep(700.0, 1250.0, rpm)
	if gas < 0.04 and absf(vx) < 0.35:
		grip = 0.0
	elif gas < 0.04:
		grip = smoothstep(640.0, 900.0, maxf(rpm, absf(ws * g) * 60.0 / TAU))
	if _shift > 0.0:
		grip = 0.0
	var main_max := 420.0 * grip * h
	var side_max := [0.0, 0.0]
	var stop_max := [0.0, 0.0]
	for side in 2:
		side_max[side] = SIDE_CLUTCH * (1.0 - smoothstep(0.04, 0.28, lever[side])) * h
		var foot := maxf(brake * FOOT, smoothstep(0.42, 1.0, lever[side]))
		if gas < 0.04 and absf(vx) < 0.9 and not tied():
			foot = maxf(foot, 0.5)            # stands by itself on a slope
		stop_max[side] = SIDE_BRAKE * foot * h
	var main := 0.0
	var clutch := [0.0, 0.0]
	var stop := [0.0, 0.0]
	var eff := EFF
	for k in 7:
		var j := (we - ws * g) / (1.0 / ENGINE_J + g * g / js)
		var was := main
		main = clampf(main + j, -main_max, main_max)
		we -= (main - was) / ENGINE_J
		ws += (main - was) * g / js * (eff if main * g * ws >= 0.0 else 1.0)
		for side in 2:
			j = (ws - w[side]) / (1.0 / js + 1.0 / jt)
			was = clutch[side]
			clutch[side] = clampf(clutch[side] + j, -side_max[side], side_max[side])
			ws -= (clutch[side] - was) / js
			w[side] += (clutch[side] - was) / jt
			j = w[side] * jt
			was = stop[side]
			stop[side] = clampf(stop[side] + j, -stop_max[side], stop_max[side])
			w[side] -= (stop[side] - was) / jt
	_shaft = ws
	for side in 2:
		turn[side] = w[side]
		run[side] += w[side] * SPROCKET * h
	rpm = clampf(we * 60.0 / TAU, 0.0, 3900.0)
	_need = lerpf(_need, absf(ground[0] + ground[1]), 0.01)


## Where the trunks cross the two tracks now.
func _cut_logs() -> void:
	_cut_n = 0
	if _logs.is_empty():
		return
	_cut_log.clear()
	_cut_side.clear()
	_cut_z.clear()
	_cut_y.clear()
	_cut_r.clear()
	_cut_u.clear()
	_cut_load.clear()
	_cut_at.clear()
	_cut_out.clear()
	var low := -HIGH - SAG - 0.02
	for t in _logs:
		var a := (t.a - pos) * basis
		var b := (t.b - pos) * basis
		if maxf(a.y, b.y) + t.r < low or minf(a.y, b.y) - t.r > 0.2 or minf(a.z, b.z) > 2.6 or maxf(a.z, b.z) < -3.0:
			continue
		var d := b - a
		for side in 2:
			var mid := HALF_TRACK if side else -HALF_TRACK
			var t0 := 0.0
			var t1 := 1.0
			if absf(d.x) > 0.01:
				t0 = (mid - WIDE * 0.5 - a.x) / d.x
				t1 = (mid + WIDE * 0.5 - a.x) / d.x
				if t0 > t1:
					var q := t0
					t0 = t1
					t1 = q
				t0 = maxf(t0, 0.0)
				t1 = minf(t1, 1.0)
			elif absf(a.x - mid) > WIDE * 0.5:
				continue
			if t0 >= t1:
				continue
			# one lying nearly along the track touches in more than one place
			var many := 1 + 2 * int(absf(d.z) * (t1 - t0) > 0.35)
			for m in many:
				var u := lerpf(t0, t1, (m + 0.5) / many)
				var c := a + d * u
				if c.y + t.r < low or c.z < -3.0 or c.z > 2.6:
					continue
				_cut_log.append(t)
				_cut_side.append(side)
				_cut_z.append(c.z)
				_cut_y.append(c.y)
				_cut_r.append(t.r)
				_cut_u.append(u)
				_cut_load.append(0.0)
				_cut_at.append(Vector2.ZERO)
				_cut_out.append(Vector2.ZERO)
				_cut_n += 1


func _load_log(q: int, f: float, n: Vector2) -> void:
	_cut_load[q] += f
	_cut_out[q] += n * f
	_cut_at[q] += (Vector2(_cut_z[q], _cut_y[q]) + n * _cut_r[q]) * f


## A round thing on a trunk.
func _press_log(q: int, hub: Vector2, round_: float, k: float) -> void:
	var d := hub - Vector2(_cut_z[q], _cut_y[q])
	var far := maxf(d.length(), 0.05)
	var pen := round_ + _cut_r[q] - far
	if pen > 0.0:
		_load_log(q, minf(k * pen, 70000.0), d / far)


func _press_drum(side: int) -> void:
	for q in _cut_n:
		if _cut_side[q] == side and _cut_z[q] < -1.5:
			_press_log(q, AXLE - Vector2(0, HIGH), DRUM, WOOD_K)


## The band from the sprocket to the first wheel and from wheel to wheel, bent by trunks.
func _band_on_logs(side: int) -> void:
	if _cut_n == 0:
		return
	var from := AXLE - Vector2(0, HIGH)
	for w in 6:
		var to := Vector2(WHEEL_Z[w], WHEEL_R - HIGH - SAG + comp[side * 6 + w])
		var way := to - from
		var long := way.length()
		way /= long
		var out := Vector2(way.y, -way.x)                 # down and away
		for q in _cut_n:
			if _cut_side[q] != side:
				continue
			var c := Vector2(_cut_z[q], _cut_y[q]) - from
			var u := c.dot(way) / long
			if u <= 0.02 or u >= 0.98:
				continue
			var bend := WHEEL_R + _cut_r[q] - c.dot(out)
			if bend <= 0.0 or bend > 0.6:
				continue
			u = clampf(u, 0.12, 0.88)
			var f := minf(float(tight[side]) * bend / (long * u * (1.0 - u)) + 60000.0 * maxf(bend - 0.04, 0.0), 40000.0)
			_load_log(q, f, -out)
			_lift[side * 6 + w] += f * u * -out.y
			if w > 0:
				_lift[side * 6 + w - 1] += f * (1.0 - u) * -out.y
		from = to


## What rests on a trunk goes into the hull and into the trunk; the grousers hold on to the
## wood like to a rack: they give a little, and slide only above their limit.
func _grip_logs(ang_w: Vector3, ground: Array, h: float) -> void:
	for q in _cut_n:
		var t := _cut_log[q]
		var side := _cut_side[q]
		var load_n := _cut_load[q]
		if load_n < 1.0:
			if t.bitten[side] != _stamp:
				t.bite[side] = Vector2.ZERO
			continue
		on_wood += load_n / SUBSTEPS
		var at := _cut_at[q] / load_n
		var dir := _cut_out[q].normalized()
		var r := basis * Vector3(HALF_TRACK if side else -HALF_TRACK, at.y, at.x)
		var n := basis * Vector3(0, dir.y, dir.x)
		var u := _cut_u[q]
		var axis := t.axis()
		var arm := n * t.r
		var rel := vel + ang_w.cross(r) - t.speed_at(u) - (axis * t.spin).cross(arm)
		var close := -rel.dot(n)
		if t.bitten[side] < _stamp - 6:
			clap = maxf(clap, close + 0.25 * absf(vx))
			if close > 0.6:
				knock = maxf(knock, close)
		load_n = clampf(load_n + close * minf(3200.0, t.mass * 12.0), 0.0, 90000.0)
		var way := basis * Vector3(1, 0, 0).cross(Vector3(0, -dir.y, -dir.x))
		var across := basis.x
		var vs := Vector2(rel.dot(way) - turn[side] * SPROCKET, rel.dot(across))
		var j: Vector2 = t.bite[side]
		j += (vs - j * absf(turn[side]) * SPROCKET / 0.6) * h
		var stiff := 260000.0 if t.fixed else minf(260000.0, t.mass * 1100.0)
		var damp := 2600.0 if t.fixed else minf(2600.0, t.mass * 11.0)
		var f := -(j * stiff + vs * damp)
		var over := Vector2(f.x / (BITE * load_n + 1.0), f.y / (BITE_SIDE * load_n + 1.0)).length()
		if over > 1.0:
			f /= over
			j = -f / stiff
		t.bite[side] = j
		t.bitten[side] = _stamp
		ground[side] += f.x
		var force := way * f.x + across * f.y
		_apply(n * load_n + force, r)
		t.push(u, -n * load_n - force)
		t.twist += arm.cross(-force).dot(axis)


## Lower outline of the hull, seen from the side: point and outward normal (z, y).
const HULL_LINE := [[-2.62, 0.90, -1.0, 0.0], [-2.42, 0.64, -0.83, -0.55], [0.0, 0.38, 0.0, -1.0], [2.5, 0.60, 1.0, 0.0]]


## Trunks against the belly and the bow.
func _touch_logs(ang_w: Vector3) -> void:
	for t in _logs:
		var a := (t.a - pos) * basis
		var b := (t.b - pos) * basis
		if minf(a.y, b.y) > 0.3 or maxf(a.y, b.y) + t.r < BELLY - HIGH:
			continue
		var d := b - a
		var t0 := 0.0
		var t1 := 1.0
		if absf(d.x) > 0.01:
			t0 = (-0.88 - a.x) / d.x
			t1 = (0.88 - a.x) / d.x
			if t0 > t1:
				var q := t0
				t0 = t1
				t1 = q
			t0 = maxf(t0, 0.0)
			t1 = minf(t1, 1.0)
		elif absf(a.x) > 0.88:
			continue
		if t0 >= t1:
			continue
		var best := -INF
		var best_t := 0.0
		var best_n := Vector3.DOWN
		for m: float in ([0.5] if (t1 - t0) * t.long < 0.7 else [0.1, 0.5, 0.9]):
			var u := lerpf(t0, t1, m)
			var q := a + d * u
			if absf(q.z) > 2.9:
				continue
			var out := -INF
			var n := Vector3.DOWN
			for e in HULL_LINE:
				var dist: float = (q.z - e[0]) * e[2] + (q.y + HIGH - e[1]) * e[3]
				if dist > out:
					out = dist
					n = Vector3(0, e[3], e[2])
			var pen := t.r - out
			if pen > best:
				best = pen
				best_t = u
				best_n = n
		if best <= 0.0 or best > 0.55:
			continue
		var n := basis * best_n.normalized()          # from the crawler into the log
		var r := t.at(best_t) - n * (t.r - best) - pos
		var rel := vel + ang_w.cross(r) - t.speed_at(best_t) - (t.axis() * t.spin).cross(-n * t.r)
		var close := rel.dot(n)
		var press := clampf(260000.0 * best + close * (5200.0 if close > 0.0 else 2600.0), 0.0, 85000.0)
		if close > 0.8:
			knock = maxf(knock, close)
		rel -= n * close
		var f := (-rel * (26000.0 if t.fixed else minf(9000.0, 48.0 * t.mass))).limit_length(0.35 * press)
		_apply(-n * press + f, r)
		t.push(best_t, n * press - f)
		t.twist += (-n * t.r).cross(-f).dot(t.axis())


## Trunks that stand. Thin ones break.
func _touch_trees(ang_w: Vector3) -> void:
	for tree in _trees:
		if tree.down:
			continue
		var p := (Vector3(tree.x, pos.y, tree.z) - pos) * basis
		var qx := clampf(p.x, -1.27, 1.27)
		var qz := clampf(p.z, -2.62, 2.62)
		var d := Vector3(p.x - qx, 0, p.z - qz)
		var pen := 0.0
		var n := Vector3.ZERO
		if d.length() > 1e-4:
			pen = tree.r - d.length()
			n = d.normalized()
		else:                            # inside: out the shortest way
			var ox := 1.27 - absf(p.x)
			var oz := 2.62 - absf(p.z)
			pen = tree.r + minf(ox, oz)
			n = Vector3(signf(p.x), 0, 0) if ox < oz else Vector3(0, 0, signf(p.z))
		if pen <= 0.0:
			continue
		n = basis * n
		var r := basis * Vector3(qx, 0.0, qz)
		var v := vel + ang_w.cross(r)
		var close := v.dot(n)
		var press := clampf(220000.0 * pen + 14000.0 * close, 0.0, 160000.0)
		if close > 0.7:
			knock = maxf(knock, close * minf(tree.r * 8.0, 1.0))
		if press > tree.holds:
			press = tree.holds
			if pen > 0.10 or close > 0.4:
				tree.down = true
				tree.way = Vector3(n.x, 0, n.z).normalized()
				crack = maxf(crack, tree.r)
		var vt := v - n * close
		_apply(-n * press - vt * (0.3 * press / maxf(vt.length(), 0.3)), r)


## What the load of this moment does to the mud, 60 times a second.
func _knead(dt: float) -> void:
	sunk = 0.0
	var touching := 0
	for side in 2:
		var first := side * PATCHES
		var half := basis.z * (PITCH * 0.5)
		var spin: float = turn[side] * SPROCKET - vx
		var thrown := 0.0
		for n in PATCHES:
			var i := first + n
			if n == 0 or _load[i] < 50.0:
				continue
			var s := _soil[i]
			touching += 1
			sunk += clampf(s.pressed, 0.0, 2.0)
			if s.rock > 0.6:
				continue
			var press := _load[i] / (WIDE * PITCH)
			var rate := maxf(press - s.bear, 0.0) / s.flow
			# a slipping track carries mud away from under itself
			var dug := 0.0
			if s.pressed < s.deep - 0.02:
				dug = 0.040 * minf(absf(spin), 3.0) * (0.25 + 0.75 * s.wet) * minf(press / 15000.0, 1.0) * (1.0 - 0.85 * smoothstep(0.35, 0.80, s.pressed))
			rate = minf(rate, 1.6) + dug
			var by := minf(rate * dt, 0.05)
			var move := absf(vx) + absf(spin)
			if by < 0.00004 and move < 0.05:
				continue
			var r := basis * _spots[i]
			var c := Vector2(pos.x + r.x, pos.z + r.z)
			var back := Vector2(half.x, half.z)
			var throw := Vector2.ZERO
			if n == PATCHES - 1 and absf(spin) > 0.8:
				throw = Vector2(basis.z.x, basis.z.z) * signf(spin)
			map.work.roll(c - back, c + back, WIDE * 0.5 + 0.02, by, minf(0.03 + 0.05 * move, 0.25) * (0.3 + 0.7 * s.wet), s.deep, throw)
			thrown += s.wet * minf(s.deep * 6.0, 1.0) / PATCHES
		stir[side] = lerpf(stir[side], thrown * minf(absf(turn[side] * SPROCKET) * 0.10 + absf(spin) * 0.35, 1.0), 0.2)
	sunk /= maxf(touching, 1.0)
	# the belly flattens what is between the tracks
	for i in 8:
		var s := _belly_soil[i]
		var press := _pressed_by[PATCHES * 2 + i]
		if press <= 0.0 or (_stamp / 2 + i) % 4 != 0 or s.rock > 0.5:
			continue
		var rate := maxf(press - s.bear * 0.7 - 15000.0 * maxf(s.pressed, 0.0), 0.0) / s.flow     # and it floats in the mud
		if rate * dt < 0.00005:
			continue
		var r := basis * _belly_spot(i)
		var f := Vector2(basis.z.x, basis.z.z) * 0.56
		var c := Vector2(pos.x + r.x, pos.z + r.z)
		map.work.roll(c - f, c + f, 0.42, minf(rate * dt * 4.0, 0.03), 0.02, s.deep, Vector2.ZERO)
