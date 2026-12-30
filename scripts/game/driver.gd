class_name Driver
extends Node3D
## The man at the wheel: motocross helmet and goggles, overalls, belts, gloves, boots.
## The hands hold the rim and let go only for the shifter, the hand brake and to wipe the
## goggles; the feet work the pedals; the head looks into the bend and stays level longer
## than the car does. Everything is placed from the belly of the buggy, nose along -z.

const SUIT := Color("1f3f78")
const SUIT_DARK := Color("16181d")
const WHITE := Color("e8e4da")
const RED := Color("b8281a")
const BLACK := Color("17171a")
# alpha tells the shader what it is made of: 0.8 cloth, 0.7 knitted, 0.9 leather, 1 anything else
const CLOTH := Color(0.140, 0.225, 0.375, 0.8)
const CLOTH_DARK := Color(0.082, 0.088, 0.105, 0.8)
const CLOTH_WHITE := Color(0.80, 0.78, 0.73, 0.8)
const KNIT := Color(0.070, 0.074, 0.088, 0.7)
const LEATHER := Color(0.300, 0.280, 0.250, 0.9)
const LEATHER_DARK := Color(0.105, 0.102, 0.105, 0.9)
const THREAD := Color("9a9484")                     # on the gloves
const THREAD_BLUE := Color("5f7796")                # on the overalls

const HIP := Vector3(-0.185, 0.20, 0.26)
const SHOULDER := Vector3(0.168, 0.395, 0.030)     # on the body, x by side
const NECK := Vector3(0.0, 0.490, 0.030)
const EYES := Vector3(0.0, 0.135, -0.105)          # from the neck
const UPPER := 0.300                               # m, bones of the arm
const FORE := 0.275
const THIGH := 0.47
const SHIN := 0.46
const WRIST := Vector3(0.037, 0.058, 0.066)        # from the middle of the fist, z down the bar
const BACK := 0.92                                 # rad, holding the rim the back of the hand turns to the driver by this
const PEDAL := 0.42                                # rad, travel of a pedal
const RATIO := 4.4                                 # turns of the steering wheel for one of the front wheels: 150 degrees to the lock
const LENS := 0.072                                # m, from the eyes to the glass of the goggles
const WIPE := 1.35                                 # s, from the wheel over the goggles and back
const LOW := -0.10                                 # rad below the middle of the wheel

var sim: BuggySim
var look := Vector2.ZERO          # rad, where the player turns the head: right, up
var goggles := 0.0                # 0 clean .. 1 blind, dust on the lens
var caked := float(OS.get_environment("DH_MUD"))        # 0 .. 1, share of it that is mud or snow: at 1 nothing is seen any more
var clods := 0.0                  # 0 .. 1, dirt that hit the lens in lumps
var water := 0.0                  # 0 .. 1, a gush of water running down the lens
var quick := 0.0                  # 0 digging slowly: lumps fly .. 1 at speed: fine dust
var wiping := -1.0                # 0 .. 1 while the hand goes over the goggles
var wheel: Node3D                 # steering wheel, y towards the driver
var lever: Node3D                 # shifter, knob at KNOB
var brakes: Array[Node3D] = []    # cutting brakes
var pedals: Array[Node3D] = []    # clutch, brake, gas

var _mat: Material
var _body := Node3D.new()
var _head := Node3D.new()
var _hidden: Array[MeshInstance3D] = []            # not seen with the driver's own eyes
var _arms: Array = []             # [sleeve, fist]
var _legs: Array = []             # [trouser leg, boot]
var _gaze := Vector2.ZERO         # rad, where the driver looks by themselves: right, up
var _gaze_v := Vector2.ZERO
var _neck := Vector3.ZERO         # m, how far the head has swung against the shoulders
var _neck_v := Vector3.ZERO
var _braced := Vector3.ZERO       # m/s^2, the load the neck muscles have got used to
var _life := 0.0                  # s, breathing
var _shift := 0.0                 # 0 hand on the wheel .. 1 on the lever
var _hold := 0.0                  # s the hand still has to stay there
var _pull := 0.0                  # hand brake
var _gear := 1
var _foot := 0.0                  # right foot: 0 gas .. 1 brake
var _press := [0.0, 0.0, 0.0]
var muted := false
var _wipe := 0.0
var _rubbing := AudioStreamPlayer.new()
var _at: Array[float] = [0.0, 0.0]                 # rad, where the hands hold the rim, 0 = nine and three o'clock, to the right
var _free: Array[float] = [-1.0, -1.0]             # 0 .. 1 while a hand reaches for another place on the rim
var _to: Array[float] = [0.0, 0.0]
var _from: Array[float] = [0.0, 0.0]
var _turned := 0.0                                 # rad, the steering wheel


func _init(car: BuggySim, material: Material) -> void:
	sim = car
	_mat = material
	_gear = sim.gear
	goggles = 0.5 * float(OS.get_environment("DH_DUST"))
	clods = goggles
	_body.position = HIP
	add_child(_body)
	_rubbing.stream = _rub_sound()
	_rubbing.volume_db = -11.0
	add_child(_rubbing)
	_head.position = NECK
	_body.add_child(_head)
	_torso()
	_helmet()
	for s: float in [-1.0, 1.0]:
		_arms.append(_arm(s))
		_legs.append(_leg(s))


# --- the model

func _oval(y: float, w: float, d: float, z: float, square := 0.8) -> Array:
	var row := []
	for i in 33:
		var a := TAU * i / 32
		row.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), square) * w, y, z + signf(sin(a)) * pow(absf(sin(a)), square) * d))
	return row


func _torso() -> void:
	var k := Parts.new()
	k.use(CLOTH, 0.90, 0.0, 0.05)
	k.skin([_oval(-0.06, 0.150, 0.115, 0.00), _oval(0.02, 0.165, 0.125, 0.00), _oval(0.10, 0.152, 0.116, -0.004), _oval(0.17, 0.150, 0.110, -0.002), _oval(0.25, 0.163, 0.114, 0.006),
			_oval(0.33, 0.176, 0.117, 0.014), _oval(0.39, 0.176, 0.106, 0.024), _oval(0.43, 0.150, 0.088, 0.032), _oval(0.462, 0.105, 0.072, 0.036), _oval(0.485, 0.068, 0.066, 0.034)])
	k.use(KNIT, 0.92)
	k.skin([_oval(0.470, 0.074, 0.074, 0.034, 1.0), _oval(0.515, 0.064, 0.067, 0.030, 1.0), _oval(0.518, 0.056, 0.058, 0.030, 1.0)])      # collar
	k.skin([_oval(0.51, 0.052, 0.055, 0.028, 1.0), _oval(0.60, 0.056, 0.060, 0.012, 1.0)])      # balaclava
	k.use(SUIT_DARK, 0.6)
	k.box(Vector3(0.006, 0.30, 0.004), Vector3(0.0, 0.29, -0.104), 0.002, Basis(Vector3.RIGHT, 0.02))     # zip
	for s: float in [-1.0, 1.0]:
		k.use(CLOTH, 0.90, 0.0, 0.05)
		k.ball(Transform3D(Basis(Vector3.BACK, -0.45 * s).scaled(Vector3(0.076, 0.070, 0.074)), Vector3(0.166 * s, 0.392, 0.030)), 18, 12)
		k.use(WHITE, 0.88)
		k.skin([[Vector3(0.150 * s, 0.05, 0.062), Vector3(0.166 * s, 0.05, 0.0), Vector3(0.150 * s, 0.05, -0.062)], [Vector3(0.140 * s, 0.17, 0.062), Vector3(0.154 * s, 0.17, 0.0), Vector3(0.140 * s, 0.17, -0.062)],
				[Vector3(0.158 * s, 0.30, 0.070), Vector3(0.176 * s, 0.30, 0.01), Vector3(0.158 * s, 0.30, -0.055)]])
		# head restraint: a yoke of carbon over the shoulders, belts on top of it
		k.use(BLACK, 0.35, 0.1)
		k.skin([[Vector3(0.050 * s, 0.360, -0.096), Vector3(0.100 * s, 0.360, -0.092)], [Vector3(0.052 * s, 0.430, -0.066), Vector3(0.106 * s, 0.424, -0.062)], [Vector3(0.062 * s, 0.482, -0.010), Vector3(0.112 * s, 0.462, -0.006)],
				[Vector3(0.068 * s, 0.500, 0.060), Vector3(0.112 * s, 0.476, 0.064)], [Vector3(0.050 * s, 0.500, 0.130), Vector3(0.100 * s, 0.470, 0.136)]])
		k.use(RED, 0.86)
		_belt(k, [Vector3(0.078 * s, 0.500, 0.17), Vector3(0.090 * s, 0.505, 0.06), Vector3(0.086 * s, 0.486, -0.008), Vector3(0.079 * s, 0.434, -0.069), Vector3(0.074 * s, 0.362, -0.103), Vector3(0.060 * s, 0.22, -0.118), Vector3(0.022 * s, 0.085, -0.126)], Vector3.RIGHT, 0.046)
		_belt(k, [Vector3(0.020 * s, 0.070, -0.128), Vector3(0.080 * s, 0.052, -0.123), Vector3(0.140 * s, 0.030, -0.080), Vector3(0.172 * s, 0.000, 0.00), Vector3(0.178 * s, -0.04, 0.05)], Vector3.UP, 0.046)
		k.use(Color("c3c6c8"), 0.3, 0.95)
		k.box(Vector3(0.056, 0.030, 0.008), Vector3(0.063 * s, 0.245, -0.121), 0.003, Basis(Vector3.BACK, 0.12 * s))
	_belt(k, [Vector3(0, 0.07, -0.130), Vector3(0, 0.0, -0.135), Vector3(0, -0.05, -0.12)], Vector3.RIGHT, 0.044)
	k.use(Color("c3c6c8"), 0.25, 0.95)
	k.rod(Vector3(0, 0.077, -0.122), Vector3(0, 0.077, -0.142), 0.030, 22)
	k.use(RED, 0.4)
	k.box(Vector3(0.050, 0.011, 0.007), Vector3(0, 0.077, -0.144), 0.003, Basis(Vector3.BACK, 0.5))
	# patches
	k.use(WHITE, 0.85)
	k.box(Vector3(0.060, 0.022, 0.003), Vector3(0.122, 0.330, -0.088), 0.001, Basis(Vector3.UP, -0.5) * Basis(Vector3.RIGHT, 0.05))
	k.use(Color("e2a21a"), 0.85)
	k.box(Vector3(0.042, 0.030, 0.003), Vector3(-0.122, 0.330, -0.088), 0.001, Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.05))
	k.node(_body, _mat)


## A strap through the points, its width along `wide`.
func _belt(k: Parts, points: Array, wide: Vector3, w: float) -> void:
	var a := []
	var b := []
	for i in points.size():
		var p: Vector3 = points[i]
		a.append(p - wide * w * 0.5)
		b.append(p + wide * w * 0.5)
	k.skin([a, b])


## Outer skin of the helmet: az = 0 straight ahead, el up. Longer than wide, with a chin bar.
static func _shell_at(az: float, el: float, off := 0.0) -> Vector3:
	var out := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	var r := 1.0 / sqrt(pow(out.x / 0.124, 2.0) + pow(out.y / (0.142 if out.y > 0.0 else 0.150), 2.0) + pow(out.z / 0.152, 2.0))
	var ahead := pow(maxf(cos(az), 0.0), 1.5)
	r += 0.066 * ahead * smoothstep(-0.05, -0.50, el) * smoothstep(-1.20, -0.75, el)     # chin bar
	r -= 0.012 * smoothstep(0.7, 1.6, absf(az)) * smoothstep(2.6, 1.7, absf(az)) * smoothstep(0.1, -0.5, el)
	return out * (r + off)


## Edge of the opening: 0 inside .. 1 on the rim.
static func _window(az: float, el: float) -> float:
	return pow(pow(absf(az) / 1.08, 4.0) + pow(absf(el - 0.03) / 0.38, 4.0), 0.25)


func _helmet() -> void:
	var c := Vector3(0, 0.130, -0.010)
	var k := Parts.new()
	# the shell, coloured by zones, leaving the opening free
	var na := 72
	var ne := 40
	for j in ne:
		for i in na:
			var a0 := -PI + TAU * i / na
			var a1 := -PI + TAU * (i + 1) / na
			var e0 := lerpf(-0.98, PI / 2, float(j) / ne)
			var e1 := lerpf(-0.98, PI / 2, float(j + 1) / ne)
			if _window((a0 + a1) * 0.5, (e0 + e1) * 0.5) < 1.0:
				continue
			var q := [[a0, e0], [a1, e0], [a1, e1], [a0, e1]]
			for v in q:           # pull the ragged edge onto the rim
				var w := _window(v[0], v[1])
				if w < 1.0 and w > 0.5:
					v[0] /= w
					v[1] = 0.03 + (v[1] - 0.03) / w
			k.use(WHITE, 0.16, 0.0, -0.1)
			k.quad(q.map(func(v): return c + _shell_at(v[0], v[1])), q.map(func(v): return _normal(v[0], v[1])))
	# stripes: one over the top, two along each side that rise to the back
	for band in [[0.0, 0.021, SUIT, 0.0010], [0.021, 0.031, RED, 0.0010]]:
		k.use(band[2], 0.16, 0.0, -0.1)
		for s: float in [-1.0, 1.0]:
			var rows := []
			for i in 41:
				var t := lerpf(0.50, PI + 0.75, i / 40.0)
				var row := []
				for x: float in [band[0] * s, (band[0] + band[1]) * 0.5 * s, band[1] * s]:
					var flat := Vector2(cos(t), sin(t))
					var az := atan2(x, flat.x * 0.14) if absf(flat.x) > 0.001 else PI / 2 * signf(x + 0.0001)
					var el := atan2(flat.y * 0.14, Vector2(x, flat.x * 0.14).length())
					row.append(c + _shell_at(az, el, band[3]))
				rows.append(row)
			k.skin(rows)
	for band in [[-0.17, 0.06, RED], [-0.26, 0.05, SUIT]]:
		k.use(band[2], 0.16, 0.0, -0.1)
		for s: float in [-1.0, 1.0]:
			var rows := []
			for i in 25:
				var t := i / 24.0
				var az := lerpf(1.28, PI, t) * s
				var el: float = band[0] - 0.18 + 0.30 * t
				var wide: float = band[1] * (0.35 + 0.65 * t) * 0.5
				rows.append([c + _shell_at(az, el - wide, 0.0010), c + _shell_at(az, el, 0.0012), c + _shell_at(az, el + wide, 0.0010)])
			k.skin(rows)
	# rubber trim around the opening and the lower edge
	k.use(BLACK, 0.7)
	_hoop(k, c, 1.0, 0.003, 0.0052)
	var edge := []
	for i in 49:
		edge.append(c + _shell_at(-PI + TAU * i / 48, -0.98, -0.003))
	k.pipe(edge, 0.006, 0.0, 8)
	k.use(SUIT_DARK, 0.95)
	k.ball(Transform3D(Basis().scaled(Vector3(0.108, 0.122, 0.120)), c), 24, 16)        # lining
	# vents in the chin bar, screws of the peak
	for i in 3:
		k.use(BLACK, 0.8)
		for s: float in [-1.0, 1.0]:
			var p := _shell_at(0.16 * s + 0.12 * i * s, -0.62, 0.0)
			k.box(Vector3(0.013, 0.026, 0.008), c + p, 0.003, Basis(Vector3.UP, -(0.16 + 0.12 * i) * s) * Basis(Vector3.RIGHT, 0.25))
	# peak: a thin arched blade with ribs
	k.use(WHITE, 0.2, 0.0, -0.05)
	for under in 2:
		var rows := []
		for i in 9:
			var u := lerpf(-1.0, 1.0, i / 8.0)
			var row := []
			for j in 9:
				var v := j / 8.0
				var root := c + _shell_at(u * 0.92 * lerpf(1.0, 0.8, v), 0.66 - 0.10 * u * u, 0.004)
				row.append(root + Vector3(0, 0.020 * sin(v * PI * 0.55) + 0.012 * v - 0.026 * u * u * v - 0.004 * under, -0.128 * v * (1.0 - 0.28 * u * u)))
			rows.append(row)
		k.skin(rows)
		k.use(BLACK, 0.6)
	k.use(RED, 0.2, 0.0, -0.05)
	for s: float in [-1.0, 1.0]:
		var rib := []
		for j in 7:
			var v := j / 6.0
			rib.append(c + _shell_at(0.42 * s * lerpf(1.0, 0.8, v), 0.64, 0.005) + Vector3(0, 0.020 * sin(v * PI * 0.55) + 0.012 * v - 0.006 * v + 0.001, -0.124 * v))
		k.pipe(rib, 0.0042, 0.0, 6)
		k.use(Color("c3c6c8"), 0.3, 0.9)
		var at := c + _shell_at(1.25 * s, 0.42, 0.0)
		k.rod(at - _normal(1.25 * s, 0.42) * 0.004, at + _normal(1.25 * s, 0.42) * 0.005, 0.009, 14)
		k.use(RED, 0.2, 0.0, -0.05)
	# goggles: strap around the shell, frame, mirrored lens
	k.use(BLACK, 0.88)
	for s: float in [-1.0, 1.0]:
		var up := []
		var low := []
		for i in 15:
			var a := lerpf(1.02, PI, i / 14.0) * s
			up.append(c + _shell_at(a, 0.14, 0.003))
			low.append(c + _shell_at(a, -0.10, 0.003))
		k.skin([low, up])
	var lens := func(u: float, v: float, off: float) -> Vector3:
		var a := u * 0.80
		var y := v * 0.044 + 0.016 * exp(-pow(u / 0.20, 2.0)) * maxf(-v, 0.0)       # room for the nose
		return c + Vector3(sin(a) * (0.112 + off), 0.004 + y, -cos(a) * (0.112 + off) - 0.022)
	k.use(Color("d8860f"), 0.04, 0.92, -0.45)
	var lr := []
	for i in 21:
		var u := lerpf(-1.0, 1.0, i / 20.0)
		var tall := pow(1.0 - pow(absf(u), 5.0), 0.35) if absf(u) < 1.0 else 0.0
		var row := []
		for j in 9:
			row.append(lens.call(u, lerpf(-1.0, 1.0, j / 8.0) * tall, 0.004))
		lr.append(row)
	k.skin(lr)
	k.use(BLACK, 0.55)
	var loop := []
	for i in 49:
		var t := TAU * i / 48
		loop.append(lens.call(signf(cos(t)) * pow(absf(cos(t)), 0.55) * 1.04, signf(sin(t)) * pow(absf(sin(t)), 0.7) * 1.06, 0.001))
	k.pipe(loop, 0.0085, 0.0, 8)
	k.use(RED, 0.4)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0.010, 0.036, 0.022), lens.call(1.10 * s, 0.0, 0.004), 0.003, Basis(Vector3.UP, -0.9 * s))
	_hidden.append(k.node(_head, _mat))


static func _normal(az: float, el: float) -> Vector3:
	var e := 0.02
	var n := (_shell_at(az + e, el) - _shell_at(az - e, el)).cross(_shell_at(az, minf(el + e, PI / 2)) - _shell_at(az, el - e))
	var out := _shell_at(az, el)
	if n.length_squared() < 1e-14:
		return out.normalized()
	return n.normalized() * (1.0 if n.dot(out) > 0.0 else -1.0)


func _hoop(k: Parts, c: Vector3, at: float, off: float, r: float) -> void:
	var path := []
	for i in 65:
		var t := TAU * i / 64
		var a := signf(cos(t)) * pow(absf(cos(t)), 0.5)
		var e := signf(sin(t)) * pow(absf(sin(t)), 0.5)
		path.append(c + _shell_at(a * 1.08 * at, 0.03 + e * 0.38 * at, off))
	k.pipe(path, r, 0.0, 8)


## A sleeve or trouser leg of heavy cloth along y; r = [height, radius] pairs. The folds are
## laid one by one: deep ones in the crook of the joint, long slanting ones that pull away from
## it, rings where the cloth bunches at the cuff. x is the axis of the joint, +z its inside.
## `paint` (y, angle) picks the cloth; returns a function that gives points on the surface.
func _sleeve(k: Parts, r: Array, joint: float, deep: float, seed_: int, rows_: int, around: int, paint: Callable) -> Callable:
	var from: float = r[0][0]
	var to: float = r[-1][0]
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_
	var folds := []          # [y, angle, half the angle, slope m/rad, depth, width]
	for i in 11:             # crook
		var y := (i - 5) * 0.0135 + dice.randf_range(-0.004, 0.004)
		folds.append([joint + y, PI / 2 + dice.randf_range(-0.5, 0.5), dice.randf_range(0.8, 1.5), y * dice.randf_range(0.3, 0.9), deep * dice.randf_range(0.7, 1.25) * exp(-pow(y / 0.07, 2.0)), dice.randf_range(0.0050, 0.0080)])
	for i in 26:             # pulled away from the joint
		var up := -1.0 if i % 2 == 0 else 1.0
		folds.append([joint + up * dice.randf_range(0.05, 0.20), dice.randf_range(-PI, PI), dice.randf_range(0.6, 1.4), dice.randf_range(0.012, 0.050) * (1.0 if dice.randf() < 0.5 else -1.0), deep * dice.randf_range(0.45, 1.0), dice.randf_range(0.0075, 0.0150)])
	for i in 7:              # cuff
		folds.append([to - 0.012 - i * 0.0125 + dice.randf_range(-0.003, 0.003), dice.randf_range(-PI, PI), dice.randf_range(1.3, 2.8), dice.randf_range(-0.008, 0.008), deep * dice.randf_range(0.45, 0.85) * (1.0 - i / 9.0), dice.randf_range(0.0050, 0.0075)])
	var height := func(y: float, a: float) -> float:
		var d := 0.0
		for f in folds:
			var off: float = y - f[0]
			if absf(off) > 0.075 + 4.0 * f[5]:
				continue
			var da := wrapf(a - f[1], -PI, PI)
			var reach := absf(da) / float(f[2])
			if reach >= 1.0:
				continue
			var u: float = (off - f[3] * da - 0.004 * sin(da * 2.3 + f[0] * 90.0)) / f[5]
			if absf(u) > 4.0:
				continue
			# a round ridge and beside it a sharp valley
			d += f[4] * pow(1.0 - reach * reach, 1.5) * (exp(-u * u * 0.8) - 0.85 * exp(-pow((u - 1.55) * 1.5, 2.0)))
		return d
	var place := func(y: float, a: float, off: float) -> Array:
		var j := 0
		while j < r.size() - 2 and y > r[j + 1][0]:
			j += 1
		var base := lerpf(r[j][1], r[j + 1][1], smoothstep(0.0, 1.0, (y - r[j][0]) / (r[j + 1][0] - r[j][0])))
		var d: float = height.call(y, a)
		# two sewn seams, front and back, draw the cloth in
		var seam := minf(absf(wrapf(a - 0.35, -PI, PI)), absf(wrapf(a - 0.35 - PI, -PI, PI))) * base
		d -= 0.0012 * exp(-pow(seam / 0.0022, 2.0))
		var rr := base + d + off
		return [Vector3(cos(a) * rr, y, sin(a) * rr), d]
	var skin_ := []
	var shades := []
	for i in rows_ + 1:
		var y := lerpf(from, to, float(i) / rows_)
		var row := []
		var shade := []
		for q in around + 1:
			var at: Array = place.call(y, TAU * (q % around) / around, 0.0)
			row.append(at[0])
			shade.append(clampf(1.0 + at[1] / deep * 0.60, 0.30, 1.35))     # little light gets into a fold, its ridge is worn
		skin_.append(row)
		shades.append(shade)
	k.skin(skin_, func(i: int, q: int) -> void: paint.call(lerpf(from, to, (i + 0.5) / rows_), TAU * (q + 0.5) / around), shades)
	return func(y: float, a: float, off: float) -> Vector3: return place.call(y, a, off)[0]


## A row of stitches along the points.
static func _stitch(k: Parts, points: Array, long := 0.0034, gap := 0.0020, r := 0.00055, thread := THREAD) -> void:
	k.use(thread, 0.85, 0.0, 0.1)
	var need := gap
	var start := Vector3.ZERO
	var sewing := false
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var l := a.distance_to(b)
		var at := 0.0
		while l - at >= need:
			at += need
			var p := a.lerp(b, at / l)
			if sewing:
				k.rod(start, p, r, 5)
				need = gap
			else:
				start = p
				need = long
			sewing = not sewing
		need -= l - at


func _arm(s: float) -> Array:
	var k := Parts.new()
	var end := UPPER + FORE - 0.050
	# knitted gusset along the underside, a white band around the upper arm
	var cloth := func(y: float, a: float) -> void:
		if absf(wrapf(a - PI * (0.5 - 0.5 * s) - 0.6 * s, -PI, PI)) < 0.40 and y > UPPER + 0.03:
			k.use(KNIT, 0.95, 0.0, 0.05)
		elif y > 0.100 and y < 0.132:
			k.use(CLOTH_WHITE, 0.88)
		else:
			k.use(CLOTH, 0.90, 0.0, 0.05)
	var at := _sleeve(k, [[-0.02, 0.062], [0.08, 0.060], [0.20, 0.054], [UPPER, 0.051], [UPPER + 0.07, 0.050], [UPPER + 0.16, 0.045], [end - 0.02, 0.0385], [end, 0.0335]], UPPER, 0.0056, 11 + int(s), 150, 56, cloth)
	for side: float in [0.35, 0.35 + PI]:
		for beside: float in [-0.0042, 0.0042]:
			var line := []
			for i in 90:
				var y := lerpf(UPPER - 0.05, end - 0.02, i / 89.0)
				line.append(at.call(y, side + beside / 0.045, 0.0003))
			_stitch(k, line, 0.0036, 0.0020, 0.0005, THREAD_BLUE)
	# the glove goes on over the cuff: knitted wrist, bound edge, strap with its tab
	var f := UPPER + FORE
	var cuff := []
	var dark := []
	for i in 37:
		var y := lerpf(f - 0.068, f + 0.026, i / 36.0)
		var base := 0.0
		var shape := [[-0.068, 0.0352], [-0.066, 0.0382], [-0.060, 0.0384], [-0.045, 0.0352], [-0.022, 0.0300], [0.004, 0.0265], [0.018, 0.0230], [0.026, 0.0140]]
		for j in shape.size() - 1:
			if y - f >= shape[j][0] - 1e-6:
				base = lerpf(shape[j][1], shape[j + 1][1], clampf((y - f - shape[j][0]) / (shape[j + 1][0] - shape[j][0]), 0.0, 1.0))
		var row := []
		var shade := []
		for q in 41:
			var a := TAU * (q % 40) / 40
			var d := 0.0009 * sin((y - f) * 520.0 + 1.3 * sin(a * 2.0 + s) + 0.8 * sin(a * 3.0)) * smoothstep(-0.062, -0.050, y - f)
			row.append(Vector3(cos(a) * (base + d), y, sin(a) * (base + d)))
			shade.append(1.0 + d * 260.0)
		cuff.append(row)
		dark.append(shade)
	k.skin(cuff, func(i: int, _q: int) -> void:
		if i < 3:
			k.use(LEATHER_DARK, 0.60)
		else:
			k.use(LEATHER, 0.62), dark)
	var ring := []
	for q in 49:
		ring.append(Vector3(cos(TAU * q / 48) * 0.0378, f - 0.0565, sin(TAU * q / 48) * 0.0378))
	_stitch(k, ring)
	k.use(Color(0.50, 0.070, 0.050, 0.8), 0.80)
	k.lathe([Vector2(f - 0.036, 0.0325), Vector2(f - 0.0355, 0.0347), Vector2(f - 0.034, 0.0353), Vector2(f - 0.019, 0.0319), Vector2(f - 0.0175, 0.0310), Vector2(f - 0.017, 0.0285)], Transform3D.IDENTITY, 40, true)
	var tab := []             # hook and loop, laid over the strap on the back of the wrist
	for i in 9:
		var y := lerpf(f - 0.0375, f - 0.0155, i / 8.0)
		var row := []
		for q in 13:
			var a := PI * (0.5 + 0.0 * s) + PI + lerpf(-0.62, 0.62, q / 12.0)
			var edge := maxf(absf(i / 4.0 - 1.0), absf(q / 6.0 - 1.0))
			var rr := lerpf(0.0357, 0.0318, i / 8.0) + 0.0016 * (1.0 - smoothstep(0.75, 1.0, edge)) - 0.0004
			row.append(Vector3(cos(a) * rr, y, sin(a) * rr))
		tab.append(row)
	k.use(LEATHER_DARK, 0.62)
	k.skin(tab)
	return [k.limb(self, _mat, UPPER), Glove.new(self, _mat, s)]


func _leg(s: float) -> Array:
	var k := Parts.new()
	# a quilted patch over the knee
	var cloth := func(y: float, a: float) -> void:
		if absf(wrapf(a + PI / 2, -PI, PI)) < 0.85 and y > THIGH - 0.10 and y < THIGH + 0.10:
			k.use(CLOTH_DARK, 0.92, 0.0, 0.1)
		else:
			k.use(CLOTH, 0.90, 0.0, 0.1)
	var on := _sleeve(k, [[-0.04, 0.090], [0.10, 0.088], [0.25, 0.080], [THIGH - 0.06, 0.069], [THIGH, 0.068], [THIGH + 0.08, 0.064], [THIGH + 0.20, 0.060]], THIGH, 0.0072, 23 + int(s), 130, 52, cloth)
	for i in 6:
		var line := []
		for q in 15:
			line.append(on.call(THIGH - 0.10 + i * 0.04, -PI / 2 + lerpf(-0.84, 0.84, q / 14.0), 0.0005))
		_stitch(k, line, 0.0040, 0.0024, 0.0006, THREAD_BLUE)
	for beside: float in [-0.06, 0.06]:
		var line := []
		for i in 70:
			line.append(on.call(lerpf(0.06, THIGH + 0.12, i / 69.0), 0.35 + beside + (PI if s < 0.0 else 0.0), 0.0004))
		_stitch(k, line, 0.0040, 0.0024, 0.0006, THREAD_BLUE)
	# tall boot with buckles
	var at := func(p: Vector2) -> Vector2: return p + Vector2(THIGH, 0)
	k.use(Color(0.150, 0.138, 0.130, 0.9), 0.58)
	k.lathe([Vector2(0.15, 0.054), Vector2(0.151, 0.067), Vector2(0.24, 0.064), Vector2(0.36, 0.052), Vector2(0.43, 0.050), Vector2(SHIN + 0.02, 0.046), Vector2(SHIN + 0.04, 0.0)].map(at), Transform3D.IDENTITY, 24, true)
	for y: float in [0.20, 0.27, 0.34]:
		k.use(RED, 0.4)
		k.ring(Transform3D(Basis.IDENTITY, Vector3(0, THIGH + y, 0)), 0.0665 - (y - 0.15) * 0.05, 0.004, 24, 6)
	var out := [k.limb(self, _mat, THIGH, 0.08)]
	k = Parts.new()               # foot, toes along -z, ankle at the origin
	k.use(Color(0.150, 0.138, 0.130, 0.9), 0.58)
	var rows := []
	for q in [[0.055, 0.036, -0.030, 0.045], [0.030, 0.044, -0.022, 0.056], [-0.020, 0.044, -0.020, 0.054], [-0.070, 0.045, -0.036, 0.040], [-0.120, 0.049, -0.048, 0.028], [-0.165, 0.046, -0.054, 0.022], [-0.190, 0.030, -0.058, 0.014]]:
		var row := []
		for i in 21:
			var a := TAU * i / 20
			row.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.7) * q[1], q[2] + signf(sin(a)) * pow(absf(sin(a)), 0.7) * q[3], q[0]))
		rows.append(row)
	k.skin(rows)
	k.use(Color("5a5347"), 0.85)
	k.box(Vector3(0.090, 0.016, 0.235), Vector3(0, -0.078, -0.066), 0.007)
	out.append(k.node(self, _mat))
	return out


# --- the movements

## Every frame. dt in s, raised = how much dust is in the air, mud = wet earth from the front
## wheels, splash = water from them, both 0 .. 1.
func live(dt: float, raised: float, mud := 0.0, splash := 0.0) -> void:
	if sim.gear != _gear:
		_gear = sim.gear
		_hold = 0.24
	_hold = maxf(_hold - dt, 0.0)
	var on_brake := sim.handbrake > 0.1
	_shift = move_toward(_shift, 1.0 if _hold > 0.0 and not on_brake else 0.0, dt * 6.5)
	_pull = move_toward(_pull, 1.0 if on_brake else 0.0, dt * 7.0)
	# a leg presses and gives way softly; the pedals go as deep as gas and brake really are
	var brake := sim.brake
	if sim.abs_on and brake > 0.05:           # the brake pedal kicks back while ABS works
		brake -= 0.22 * (1.0 - minf(minf(sim.abs_mod[0], sim.abs_mod[1]), minf(sim.abs_mod[2], sim.abs_mod[3])))
	_press[0] = move_toward(_press[0], 1.0 if _hold > 0.08 else 0.0, dt * 9.0)
	_press[1] = lerpf(_press[1], brake, 1.0 - exp(-dt * 22.0))
	_press[2] = lerpf(_press[2], sim.throttle, 1.0 - exp(-dt * 22.0))
	_foot = move_toward(_foot, 1.0 if sim.brake > 0.03 else 0.0, dt * 6.0)
	_head_moves(dt)
	# at speed the air is full of fine dust, slowly digging wheels throw grains and lumps
	quick = smoothstep(4.0, 20.0, sim.speed())
	goggles = minf(goggles + raised * dt * lerpf(0.022, 0.034, quick) * (1.0 - 0.6 * goggles), 1.0)
	clods = minf(clods + maxf(raised - 0.35 - 0.9 * Look.storm, 0.0) * dt * lerpf(0.060, 0.014, quick) * (1.0 - 0.5 * clods), 1.0)
	clods = minf(clods + mud * dt * 0.055 * (1.0 - 0.6 * clods), 1.0)
	caked = minf(caked + mud * dt * 0.075, 1.0)
	if sim.landing > 2.0:
		clods = minf(clods + sim.landing * 0.010, 1.0)
	# water comes in a gush, runs down within a second or two and takes some of the dirt along
	water = clampf(water + splash * dt * 5.0 - dt * (0.35 + 0.5 * water), 0.0, 1.0)
	goggles = maxf(goggles - (Look.rain * 0.010 + water * 0.045) * dt, 0.0)
	clods = maxf(clods - (Look.rain * 0.004 + water * 0.030) * dt, 0.0)
	caked = maxf(caked - (Look.rain * 0.002 + water * 0.020) * dt, 0.0)
	if wiping >= 0.0:
		var before := wiping
		wiping += dt / WIPE
		if wiping >= 1.0:
			wiping = -1.0
		if before < 0.74 and (wiping >= 0.74 or wiping < 0.0):          # the glove is off the lens
			# the glove takes a part and smears the rest; on a wet lens it mostly smears
			var wet := clampf(maxf(Look.rain * 0.75, water * 1.5), 0.0, 1.0)
			goggles *= lerpf(0.62, 0.80, wet)
			clods *= lerpf(0.55, 0.74, wet)
			caked *= lerpf(0.45, 0.60, wet)
	_wipe = smoothstep(0.0, 0.25, wiping) * (1.0 - smoothstep(0.73, 1.0, wiping)) if wiping >= 0.0 else 0.0
	_wind(dt)


## Winding the wheel. A hand goes with the rim as far as the arm likes, then it lets go and
## takes hold again further back, while the other one keeps turning. Small turns need no
## new hold, and driving straight on both hands settle at nine and three o'clock.
func _wind(dt: float) -> void:
	const UP := 1.30              # rad, how far a hand goes up over the top
	const DOWN := 0.80            # and down towards the lap
	var now := sim.steer * RATIO
	var by := now - _turned
	_turned = now
	var off: Array[float] = [_wipe, maxf(_shift, _pull)]
	for a in 2:
		if off[a] > 0.02:         # busy elsewhere, comes back to its own place
			_at[a] = 0.0
			_free[a] = -1.0
		elif _free[a] >= 0.0:
			_free[a] += dt / 0.24
			_at[a] = lerpf(_from[a], _to[a], smoothstep(0.0, 1.0, _free[a]))
			if _free[a] >= 1.0:
				_free[a] = -1.0
		else:
			_at[a] = clampf(_at[a] + by, -1.55, 1.55)       # at the very end the rim slides through
	var late := [0.0, 0.0]
	for a in 2:
		var up := _at[a] * (1.0 if a == 0 else -1.0)        # the left hand goes up when the wheel turns right
		late[a] = maxf(up / UP, -up / DOWN)
	var pick := 0 if late[0] > late[1] else 1
	var other := 1 - pick
	if _free[pick] < 0.0 and _free[other] < 0.0 and off[pick] <= 0.02 and off[other] <= 0.02:
		var to := 0.0
		if late[pick] > 1.0:
			var rising := _at[pick] * (1.0 if pick == 0 else -1.0) > 0.0
			to = -signf(_at[pick]) * (0.45 if rising else 0.95)
		elif absf(now) > 0.30 or absf(_at[pick]) < 0.30:
			for a in 2:
				_at[a] = move_toward(_at[a], 0.0, dt * 0.5) if absf(now) < 0.5 else _at[a]
			return
		_from[pick] = _at[pick]
		_to[pick] = to
		_free[pick] = 0.0


## The head is five kilos with the helmet on a neck that gives way and pulls back. A jolt or a
## stab at the brake throws it; if the load lasts, the muscles take it and lean against it.
## The eyes turn by themselves: into the bend, along the slide, down to the landing.
func _head_moves(dt: float) -> void:
	var felt := sim.accel.limit_length(70.0)
	_braced = _braced.lerp(felt, 1.0 - exp(-dt * 2.2))
	var push := -(felt - _braced * Vector3(0.65, 0.5, 0.60)) * 0.62
	const STIFF := Vector3(150.0, 560.0, 135.0)      # 1/s^2: 2 Hz to the sides, 4 Hz up and down
	const DAMP := Vector3(14.5, 26.0, 13.5)          # well damped, one swing and it is quiet
	var steps := clampi(ceili(dt * 240.0), 1, 24)
	var h := minf(dt, 0.1) / steps
	for i in steps:
		_neck_v += (push - _neck * STIFF - _neck_v * DAMP) * h
		_neck += _neck_v * h
	var want := Vector2(clampf(sim.steer * 0.75, -0.55, 0.55), clampf(-sim.accel.z * 0.004, -0.04, 0.03))
	if sim.vx > 4.0:
		want.x += clampf(atan2(sim.vy, sim.vx) * 0.6, -0.4, 0.4)
	if sim.air_time > 0.2:
		want.y += clampf(sim.vel.y * 0.022, -0.17, 0.03)
	h = minf(dt, 0.05)
	_gaze_v += ((want - _gaze) * 56.0 - _gaze_v * 15.0) * h      # a head starts and stops softly
	_gaze += _gaze_v * h
	_life += dt * (1.0 + 0.6 * clampf(sim.speed() / 30.0, 0.0, 1.0))


## Where the head has swung to, m. The neck does not stretch any further than this.
func swing() -> Vector3:
	var most := Vector3(0.060, 0.040, 0.065)
	var n := _neck / most
	return Vector3(n.x / sqrt(1.0 + n.x * n.x), n.y / sqrt(1.0 + n.y * n.y), n.z / sqrt(1.0 + n.z * n.z)) * most + Vector3(0, 0.0012 * sin(_life * 1.7), 0)


## Nod and tilt that go with it, rad: x nose up, z to the left.
func _tilt() -> Vector3:
	var at := swing()
	# the head goes to meet the glove and is drawn along by it
	var met := _wipe * 0.05
	var drawn := (smoothstep(0.40, 0.55, wiping) - smoothstep(0.70, 0.95, wiping)) * 0.05 if wiping >= 0.0 else 0.0
	return Vector3(-met + at.z * 2.2 + 0.0025 * sin(_life * 1.7 + 0.6) + 0.002 * sin(_life * 0.61), drawn + 0.0025 * sin(_life * 0.43),
			-at.x * 2.4 - clampf(_braced.x * 0.011, -0.11, 0.11) + 0.002 * sin(_life * 0.37))


func wipe() -> void:
	if wiping < 0.0:
		wiping = 0.0
		if is_inside_tree() and not muted:
			_rubbing.play()


## l = how far the loose masses have moved, m.
func pose(l: Vector3) -> void:
	_body.position = HIP + Vector3(l.x * 0.35, clampf(l.y, -0.05, 0.08), 0.0)
	_body.rotation = Vector3(l.z * 2.2, 0, -l.x * 2.2)
	var tilt := _tilt()
	_head.position = NECK + swing()
	_head.basis = Basis(Vector3.UP, -_gaze.x - clampf(look.x, -1.2, 1.2) + tilt.y) * Basis.from_euler(Vector3(_gaze.y + tilt.x + clampf(look.y, -0.6, 0.6), 0, tilt.z - _body.rotation.z * 0.5))
	_hands()
	_feet()


func _hands() -> void:
	for a in 2:
		var s := -1.0 if a == 0 else 1.0
		# at nine and three o'clock, just above the side spokes
		var at := (PI - LOW if s < 0.0 else LOW) + _at[a] - sim.steer * RATIO
		var reach := sin(PI * clampf(_free[a], 0.0, 1.0))
		var open := 0.62 * reach
		var out := Vector3(cos(at), 0.0, sin(at))
		var grip := wheel.transform * Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), out * (0.155 + 0.030 * reach) + Vector3.UP * 0.052 * reach)
		if s > 0.0 and _shift > 0.0:
			# palm down on the knob
			var knob := lever.transform * Transform3D(Basis.IDENTITY, Vector3(-0.02, 0.375, -0.043))
			grip = _way(grip, Transform3D(Basis(Vector3(0.25, 1.0, 0.0).normalized(), Vector3(0.0, 0.0, 1.0), Vector3(1.0, -0.25, 0.0).normalized()).orthonormalized(), knob.origin), _shift, Vector3(0, 0.05, 0.03))
			open = maxf(open, 0.55 * sin(PI * _shift) + 0.22 * _shift)
		if s > 0.0 and _pull > 0.0:
			var rod: Transform3D = brakes[1].transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.25, -0.10))
			grip = _way(grip, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), rod.origin), _pull, Vector3(0.02, 0.05, 0.03))
			open = maxf(open, 0.55 * sin(PI * _pull))
		if s < 0.0 and _wipe > 0.0:
			open = maxf(open, smoothstep(0.05, 0.55, _wipe))
			grip = _way(grip, _body.transform * _head.transform * _on_lens(_arms[a][1]), _wipe, Vector3(-0.05, -0.02, -0.10))
		_arms[a][1].bend(open)
		var shoulder := _body.transform * Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
		# turn the fist around the bar: the forearm goes on where the back of the hand ends,
		# the wrist only bent back as in any firm grip, so its back faces the driver
		var way := Vector3(0.0 if s < 0.0 else 0.12, -1.0, 0.0)      # elbows hang; the left one has to stay inside the cage
		if s < 0.0:
			way += Vector3(-0.35, 0.25, -0.35) * _wipe
		var to_elbow := grip.basis.inverse() * (_joint(shoulder, grip.origin, UPPER, FORE + 0.08, way) - grip.origin)
		var away := (maxf(_shift, _pull) if s > 0.0 else _wipe)      # off the rim
		var lean := lerpf(-BACK, clampf(atan2(to_elbow.x, to_elbow.y) * 0.6, -0.6, 0.6) if s > 0.0 else 0.0, away)
		grip.basis = grip.basis * Basis(Vector3.BACK, -lean)
		var wrist := grip * Vector3(WRIST.x, WRIST.y, WRIST.z * s)
		var elbow := _joint(shoulder, wrist, UPPER, FORE, way)
		_bend(_arms[a][0], shoulder, elbow, wrist, UPPER, FORE)
		_arms[a][1].transform = grip


## 1 = the glove is right in front of the eyes.
func near() -> float:
	return smoothstep(0.35, 0.85, _wipe)


## Leather on plastic, heard through the bones: dull noise that follows the speed of the glove.
static func _rub_sound() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var n := int(22050 * WIPE)
	var d := PackedByteArray()
	d.resize(n * 2)
	var low := 0.0
	var mid := 0.0
	for i in n:
		var w := float(i) / n
		var press := smoothstep(0.20, 0.23, w) * exp(-pow((w - 0.30) / 0.07, 2.0)) * 0.7 + exp(-pow((w - 0.59) / 0.115, 2.0)) * (1.0 - smoothstep(0.72, 0.76, w))
		var tone := 0.10 + 0.16 * press
		low += (rng.randf_range(-1, 1) - low) * tone
		mid += (low - mid) * 0.02
		var grit := 1.0 + 0.5 * sin(i * 0.021 + 3.0 * sin(i * 0.0013))
		var tap := exp(-pow((w - 0.215) / 0.006, 2.0)) * sin(i * 0.032) * 0.35
		d.encode_s16(i * 2, int(clampf((low - mid) * press * grit * 1.5 + tap, -1, 1) * 30000))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = 22050
	out.data = d
	return out


## Where the finger tips are on the lens, in m from the middle of the view: they land in the
## middle, press on to the right and are drawn back over the whole lens to the left.
func rub() -> Vector2:
	var w := maxf(wiping, 0.0)
	var x := lerpf(0.010, 0.088, smoothstep(0.20, 0.40, w))
	x = lerpf(x, -0.135, smoothstep(0.42, 0.76, w))
	return Vector2(x, 0.004 + 0.010 * sin(w * 9.0))


## The flat left hand with its pads on the goggles, seen from the neck.
func _on_lens(hand: Glove) -> Transform3D:
	var tips := rub()
	var up := 0.30 + 0.9 * tips.x                  # rad, the arm swings around the elbow
	var h := Vector3(cos(up), sin(up), 0.0)
	# the back of the hand looks forward, the heel stands off the lens a little
	var back := Vector3(0, 0, -1).rotated(h.cross(Vector3(0, 0, -1)).normalized(), 0.16)
	var along := h.rotated(h.cross(Vector3(0, 0, -1)).normalized(), 0.16)
	var flat := hand.points()
	var b := Basis(back, along, back.cross(along)) * Basis(Vector3.RIGHT, flat, Vector3.RIGHT.cross(flat)).inverse()
	return Transform3D(b, EYES + Vector3(tips.x, tips.y, -LENS) - b * hand.pads())


## From the wheel to somewhere else in an arc.
static func _way(a: Transform3D, b: Transform3D, t: float, lift: Vector3) -> Transform3D:
	var e := smoothstep(0.0, 1.0, t)
	var m := a.interpolate_with(b, e)
	m.origin += lift * sin(e * PI)
	return m


func _feet() -> void:
	for i in pedals.size():
		pedals[i].rotation.x = -PEDAL * _press[i]
	for a in 2:
		var s := -1.0 if a == 0 else 1.0
		var x: float = -0.30 if a == 0 else lerpf(-0.12, -0.21, smoothstep(0.0, 1.0, _foot))
		var press: float = _press[0] if a == 0 else maxf(_press[2] * (1.0 - _foot), _press[1] * _foot)
		press = press if a == 0 else clampf(press, 0.0, 1.0)
		var lift := 0.035 * sin(_foot * PI) if a == 1 else 0.0
		var ankle := Vector3(x, 0.115 + 0.010 * press + lift, -0.665 - 0.047 * press + lift)      # the heel stays on the floor
		var hip := HIP + Vector3(0.085 * s, 0.055, -0.03)
		var knee := _joint(hip, ankle, THIGH, SHIN, Vector3(0.42 * s, 1.0, 0.0))
		var leg: Array = _legs[a]
		_bend(leg[0], hip, knee, ankle, THIGH, SHIN)
		leg[1].transform = Transform3D(Basis(Vector3.UP, 0.10 * -s) * Basis(Vector3.RIGHT, 0.80 - 0.22 * press), ankle)


## Elbow or knee between a and b, bent towards `way`.
static func _joint(a: Vector3, b: Vector3, l1: float, l2: float, way: Vector3) -> Vector3:
	var gap := b - a
	var d := clampf(gap.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var dir := gap.normalized()
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var high := sqrt(maxf(l1 * l1 - along * along, 0.0))
	return a + dir * along + (way - dir * way.dot(dir)).normalized() * high


## Both halves of a limb share the axis of the joint, so the cloth is not wrung.
static func _bend(limb: Skeleton3D, a: Vector3, joint: Vector3, b: Vector3, l1: float, l2: float) -> void:
	var u := (joint - a).normalized()
	var v := (b - joint).normalized()
	var axis := u.cross(v)
	axis = axis.normalized() if axis.length_squared() > 1e-6 else u.cross(Vector3.FORWARD).normalized()
	limb.set_bone_pose(0, Transform3D(Basis(axis, u * (a.distance_to(joint) / l1), axis.cross(u)), a))
	limb.set_bone_pose(1, Transform3D(Basis(axis, v * (joint.distance_to(b) / l2), axis.cross(v)), joint))


## Seen with the driver's own eyes the helmet is only a shadow.
func from_inside(on: bool) -> void:
	for n in _hidden:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Where the eyes are, in the world, and where they look without the player's own look around,
## which comes on top of it. The eyes hold still what the head does only in part, and part of
## the slope is taken back: a driver keeps the horizon more level than the car.
func eyes() -> Transform3D:
	var car := global_basis.orthonormalized()
	var hold := 1.0 - smoothstep(0.7, 1.3, car.y.angle_to(Vector3.UP))         # not in a roll over
	var level := Basis(Vector3.BACK, -clampf(asin(clampf(car.x.y, -1.0, 1.0)) * 0.45, -0.22, 0.22) * hold) \
			* Basis(Vector3.RIGHT, -clampf(asin(clampf(-car.z.y, -1.0, 1.0)) * 0.22, -0.12, 0.12) * hold)
	var tilt := _tilt()
	var face := Basis(Vector3.UP, -_gaze.x + tilt.y) * Basis.from_euler(Vector3(_gaze.y - 0.135 + tilt.x * 0.45, 0, tilt.z * 0.65))
	return Transform3D(car * level * face, _head.global_transform * EYES)


## The goggles sit on foam and lag behind the head a little: right and down, in half screens.
func slip() -> Vector2:
	var pushed := (smoothstep(0.22, 0.34, wiping) * 0.010 - smoothstep(0.42, 0.52, wiping) * 0.024) * (1.0 - smoothstep(0.72, 0.84, wiping)) if wiping >= 0.0 else 0.0
	return Vector2(clampf(-_neck_v.x * 0.018, -0.016, 0.016) + pushed, clampf(_neck_v.y * 0.030, -0.022, 0.022) - absf(pushed) * 0.3)
