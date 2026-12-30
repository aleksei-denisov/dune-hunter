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
const LEATHER := Color("4a4640")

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
const SLANT := 0.75                                # rad, the bar runs aslant through the palm, from the first finger to the heel
const LOW := -0.10                                 # rad below the middle of the wheel

var sim: BuggySim
var look := Vector2.ZERO          # rad, where the player turns the head: right, up
var goggles := 0.0                # 0 clean .. 1 blind, dust on the lens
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
var _gaze := Vector2.ZERO
var _shift := 0.0                 # 0 hand on the wheel .. 1 on the lever
var _hold := 0.0                  # s the hand still has to stay there
var _pull := 0.0                  # hand brake
var _gear := 1
var _foot := 0.0                  # right foot: 0 gas .. 1 brake
var _press := [0.0, 0.0, 0.0]
var _wipe := 0.0


func _init(car: BuggySim, material: Material) -> void:
	sim = car
	_mat = material
	_gear = sim.gear
	goggles = 0.5 * float(OS.get_environment("DH_DUST"))
	_body.position = HIP
	add_child(_body)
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
	k.use(SUIT, 0.90, 0.0, 0.05)
	k.skin([_oval(-0.06, 0.150, 0.115, 0.00), _oval(0.02, 0.165, 0.125, 0.00), _oval(0.10, 0.152, 0.116, -0.004), _oval(0.17, 0.150, 0.110, -0.002), _oval(0.25, 0.163, 0.114, 0.006),
			_oval(0.33, 0.176, 0.117, 0.014), _oval(0.39, 0.176, 0.106, 0.024), _oval(0.43, 0.150, 0.088, 0.032), _oval(0.462, 0.105, 0.072, 0.036), _oval(0.485, 0.068, 0.066, 0.034)])
	k.use(SUIT_DARK, 0.92)
	k.skin([_oval(0.470, 0.074, 0.074, 0.034, 1.0), _oval(0.515, 0.064, 0.067, 0.030, 1.0), _oval(0.518, 0.056, 0.058, 0.030, 1.0)])      # collar
	k.skin([_oval(0.51, 0.052, 0.055, 0.028, 1.0), _oval(0.60, 0.056, 0.060, 0.012, 1.0)])      # balaclava
	k.use(SUIT_DARK, 0.6)
	k.box(Vector3(0.006, 0.30, 0.004), Vector3(0.0, 0.29, -0.104), 0.002, Basis(Vector3.RIGHT, 0.02))     # zip
	for s: float in [-1.0, 1.0]:
		k.use(SUIT, 0.90, 0.0, 0.05)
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


## Cloth along y with folds that gather at the joint; r = [height, radius] pairs.
func _sleeve(k: Parts, r: Array, joint: float, folds: float, seed_ := 0.0) -> void:
	var rows := []
	var n := 72
	var from: float = r[0][0]
	var to: float = r[-1][0]
	for i in n + 1:
		var y := lerpf(from, to, float(i) / n)
		var j := 0
		while j < r.size() - 2 and y > r[j + 1][0]:
			j += 1
		var base := lerpf(r[j][1], r[j + 1][1], smoothstep(0.0, 1.0, (y - r[j][0]) / (r[j + 1][0] - r[j][0])))
		var bunch := 0.30 + 0.9 * exp(-pow((y - joint) / 0.09, 2.0)) + 0.6 * smoothstep(to - 0.10, to, y)
		var row := []
		for q in 33:
			var a := TAU * q / 32
			var fold := sin(y * 135.0 + 1.5 * sin(a + seed_) + seed_) * (0.55 + 0.45 * cos(a * 2.0 + seed_ + y * 16.0)) + 0.5 * sin(y * 61.0 - 2.0 * cos(a) + seed_)
			var rr := base * (1.0 + folds * bunch * fold)
			row.append(Vector3(cos(a) * rr, y, sin(a) * rr))
		rows.append(row)
	k.skin(rows)


func _arm(s: float) -> Array:
	var k := Parts.new()
	k.use(SUIT, 0.90, 0.0, 0.05)
	_sleeve(k, [[-0.02, 0.062], [0.08, 0.060], [0.20, 0.054], [UPPER, 0.050], [UPPER + 0.07, 0.049], [UPPER + 0.16, 0.043], [UPPER + FORE - 0.050, 0.0345]], UPPER, 0.030, s)
	k.use(WHITE, 0.88)
	k.lathe([Vector2(0.10, 0.0590), Vector2(0.102, 0.0625), Vector2(0.128, 0.0610), Vector2(0.130, 0.0570)], Transform3D.IDENTITY, 28)
	# gauntlet of the glove over the cuff
	var f := UPPER + FORE
	k.use(LEATHER, 0.62)
	k.lathe([Vector2(f - 0.066, 0.0340), Vector2(f - 0.065, 0.0375), Vector2(f - 0.045, 0.0350), Vector2(f - 0.022, 0.0300), Vector2(f + 0.004, 0.0265), Vector2(f + 0.018, 0.0230), Vector2(f + 0.026, 0.014)], Transform3D.IDENTITY, 28, true)
	k.use(RED, 0.6)
	k.lathe([Vector2(f - 0.034, 0.0320), Vector2(f - 0.033, 0.0342), Vector2(f - 0.018, 0.0308), Vector2(f - 0.017, 0.0280)], Transform3D.IDENTITY, 28)
	return [k.limb(self, _mat, UPPER), _fist(s).node(self, _mat)]


## One outline across the hand: u from the knuckles to the wrist, `half` its width and
## thickness. `from`..`to` are the parts of the circle to draw, `off` lies over the skin.
static func _hand_row(t: float, u: float, from := 0.0, to := TAU, off := 0.0, n := 28) -> Array:
	const SHAPE := [[0.000, 0.0330, 0.0120, 0.0400], [0.012, 0.0365, 0.0165, 0.0425], [0.030, 0.0385, 0.0185, 0.0430], [0.050, 0.0390, 0.0200, 0.0415], [0.070, 0.0385, 0.0215, 0.0375], [0.088, 0.0375, 0.0215, 0.0315], [0.106, 0.0370, 0.0205, 0.0275], [0.122, 0.0370, 0.0200, 0.0260]]
	var at := Vector2(-0.016, 0.0)      # y, z down the bar
	var way := Vector2.RIGHT
	var steps := 16
	for i in steps:
		var slant := lerpf(0.30, SLANT, smoothstep(0.0, 0.050, u * (i + 0.5) / steps))
		at += Vector2(cos(slant), sin(slant)) * u / steps
	var here := lerpf(0.30, SLANT, smoothstep(0.0, 0.050, u))
	way = Vector2(cos(here), sin(here))
	var j := 0
	while j < SHAPE.size() - 2 and u > SHAPE[j + 1][0]:
		j += 1
	var f := clampf((u - SHAPE[j][0]) / (SHAPE[j + 1][0] - SHAPE[j][0]), 0.0, 1.0)
	var x := lerpf(SHAPE[j][1], SHAPE[j + 1][1], f)
	var thick := lerpf(SHAPE[j][2], SHAPE[j + 1][2], f)
	var half := lerpf(SHAPE[j][3], SHAPE[j + 1][3], f)
	var row := []
	for i in n + 1:
		var a := lerpf(from, to, float(i) / n)
		var c := cos(a)
		var w := signf(sin(a)) * pow(absf(sin(a)), 0.75)
		# the back arches over the middle finger and falls off to the little one
		var high := signf(c) * pow(absf(c), 0.85) * (thick + off) - 0.0035 * maxf(-w, 0.0) * maxf(c, 0.0)
		var side := w * (half + off)
		row.append(Vector3(x + high, at.x + way.y * side, (-at.y + way.x * side) * t))
	return row


## A gloved hand closed around a bar. Origin in the bar, x out over the back of the hand,
## y to the wrist, thumb up along the bar (which is -z .. +z by side).
func _fist(s: float) -> Parts:
	var t := -s                   # sign of "up" along z
	var k := Parts.new()
	k.use(LEATHER, 0.62)
	var rows := []
	for i in 25:
		rows.append(_hand_row(t, 0.122 * (24 - i) / 24.0))
	k.skin(rows)
	# four fingers: from the knuckles over the outer side, around the far side of the bar, tips in the palm
	for i in 4:
		var z: float = [0.0300, 0.0102, -0.0096, -0.0280][i] * t
		var r: float = [0.0104, 0.0108, 0.0104, 0.0092][i]
		var g: float = [0.98, 1.03, 0.99, 0.90][i]
		var shift := 0.31 * z * t        # the row of knuckles runs across the hand, not across the bar
		var path := []
		for q in [[0.0400, 0.020, 1.0], [0.0405, 0.000, 1.0], [0.0335, -0.0175, 0.75], [0.0170, -0.0270, 0.35], [-0.0030, -0.0270, 0.0], [-0.0165, -0.0205, 0.0], [-0.0230, -0.0105, 0.0]]:
			path.append(Vector3(q[0] * g, q[1] * g + shift * q[2], z))
		_tube(k, path, [r * 1.05, r * 1.14, r * 1.06, r * 1.08, r, r * 0.96, r * 0.88])
		# the knuckle under the leather
		k.ball(Transform3D(Basis(Vector3.BACK, 0.35).scaled(Vector3(0.0110, 0.0150, r * 1.02)), Vector3(0.0440 * g, 0.0010 + shift, z)), 18, 12)
	# thumb: over the near side of the bar, bent at the joint, its tip hooked on the inner side
	_tube(k, [Vector3(0.0360, 0.0660, -0.036 * t), Vector3(0.0330, 0.0560, -0.012 * t), Vector3(0.0270, 0.0450, 0.012 * t), Vector3(0.0130, 0.0370, 0.029 * t), Vector3(-0.0040, 0.0305, 0.037 * t), Vector3(-0.0170, 0.0215, 0.040 * t)],
			[0.0180, 0.0190, 0.0165, 0.0138, 0.0128, 0.0110])
	# the skin between it and the first finger
	_tube(k, [Vector3(0.0340, 0.044, 0.000), Vector3(0.0340, 0.032, 0.016 * t), Vector3(0.0370, 0.014, 0.028 * t)], [0.0180, 0.0155, 0.0115])
	# a sewn-on panel over the back with a stripe
	k.use(SUIT_DARK, 0.78)
	rows = []
	for i in 9:
		rows.append(_hand_row(t, lerpf(0.074, 0.030, i / 8.0), -0.95, 0.80, 0.0012, 14))
	k.skin(rows)
	k.use(RED, 0.65)
	for band in [[-0.42, -0.20], [0.06, 0.28]]:
		rows = []
		for i in 9:
			rows.append(_hand_row(t, lerpf(0.071, 0.033, i / 8.0), band[0], band[1], 0.0022, 6))
		k.skin(rows)
	return k


## A soft tube through the points with its own radius at each, round at the far end.
static func _tube(k: Parts, points: Array, radii: Array) -> void:
	var rows := []
	var steps := (points.size() - 1) * 4
	var side := Vector3.ZERO
	for i in steps + 5:
		var u := minf(i / 4.0, points.size() - 1.0)
		var j := mini(int(u), points.size() - 2)
		var f := u - j
		var a: Vector3 = points[j]
		var b: Vector3 = points[j + 1]
		var before: Vector3 = points[j - 1] if j > 0 else a * 2.0 - b
		var after: Vector3 = points[j + 2] if j + 2 < points.size() else b * 2.0 - a
		var c := a.cubic_interpolate(b, before, after, f)
		var way := (a.cubic_interpolate(b, before, after, minf(f + 0.05, 1.0)) - a.cubic_interpolate(b, before, after, f - 0.05)).normalized()
		var r := lerpf(radii[j], radii[j + 1], f)
		if i > steps:                   # the tip
			var w := (i - steps) / 4.0 * PI / 2.0
			c += way * r * sin(w)
			r = maxf(r * cos(w), 0.0002)
		side = (side - way * side.dot(way)) if i > 0 else way.cross(Vector3(0.31, 0.52, 0.79))
		side = side.normalized()
		var up := way.cross(side)
		var row := []
		for q in 19:
			var v := TAU * q / 18
			row.append(c + (side * cos(v) + up * sin(v)) * r)
		rows.append(row)
	k.skin(rows)


func _leg(s: float) -> Array:
	var k := Parts.new()
	k.use(SUIT, 0.90, 0.0, 0.1)
	_sleeve(k, [[-0.04, 0.090], [0.10, 0.088], [0.25, 0.079], [THIGH - 0.06, 0.067], [THIGH, 0.066], [THIGH + 0.08, 0.063], [THIGH + 0.20, 0.060]], THIGH, 0.028, s * 2.0)
	# tall boot with buckles
	var at := func(p: Vector2) -> Vector2: return p + Vector2(THIGH, 0)
	k.use(BLACK, 0.55)
	k.lathe([Vector2(0.15, 0.054), Vector2(0.151, 0.067), Vector2(0.24, 0.064), Vector2(0.36, 0.052), Vector2(0.43, 0.050), Vector2(SHIN + 0.02, 0.046), Vector2(SHIN + 0.04, 0.0)].map(at), Transform3D.IDENTITY, 24, true)
	for y: float in [0.20, 0.27, 0.34]:
		k.use(RED, 0.4)
		k.ring(Transform3D(Basis.IDENTITY, Vector3(0, THIGH + y, 0)), 0.0665 - (y - 0.15) * 0.05, 0.004, 24, 6)
	var out := [k.limb(self, _mat, THIGH, 0.08)]
	k = Parts.new()               # foot, toes along -z, ankle at the origin
	k.use(BLACK, 0.55)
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

## Every frame. dt in s, raised = how much dust is in the air.
func live(dt: float, raised: float) -> void:
	if sim.gear != _gear:
		_gear = sim.gear
		_hold = 0.24
	_hold = maxf(_hold - dt, 0.0)
	var on_brake := sim.handbrake > 0.1
	_shift = move_toward(_shift, 1.0 if _hold > 0.0 and not on_brake else 0.0, dt * 6.5)
	_pull = move_toward(_pull, 1.0 if on_brake else 0.0, dt * 7.0)
	_press[0] = move_toward(_press[0], 1.0 if _hold > 0.08 else 0.0, dt * 9.0)
	_press[1] = move_toward(_press[1], sim.brake, dt * 7.0)
	_press[2] = move_toward(_press[2], sim.throttle, dt * 7.0)
	_foot = move_toward(_foot, 1.0 if sim.brake > 0.05 else 0.0, dt * 7.0)
	# eyes on the way out of the bend, and into a slide
	var want := clampf(sim.steer * 0.75, -0.55, 0.55)
	if sim.vx > 4.0:
		want += clampf(atan2(sim.vy, sim.vx) * 0.6, -0.4, 0.4)
	_gaze.x = lerpf(_gaze.x, want, 1.0 - exp(-dt * 4.5))
	_gaze.y = lerpf(_gaze.y, clampf(-sim.accel.z * 0.006, -0.06, 0.05), 1.0 - exp(-dt * 6.0))
	goggles = minf(goggles + raised * dt * 0.012, 1.0)
	if wiping >= 0.0:
		wiping += dt / 0.75
		if wiping >= 1.0:
			wiping = -1.0
			goggles *= 0.12
	_wipe = move_toward(_wipe, 1.0 if wiping >= 0.0 and wiping < 0.8 else 0.0, dt * 6.0)


func wipe() -> void:
	if wiping < 0.0:
		wiping = 0.0


## l = how far the loose masses have moved, m.
func pose(l: Vector3) -> void:
	_body.position = HIP + Vector3(l.x * 0.35, clampf(l.y, -0.05, 0.08), 0.0)
	_body.rotation = Vector3(l.z * 2.2, 0, -l.x * 2.2)
	# the neck gives way, then holds against it
	_head.basis = Basis(Vector3.UP, -_gaze.x - clampf(look.x, -1.2, 1.2)) * Basis.from_euler(Vector3(_gaze.y + l.z * 1.2 + clampf(look.y, -0.6, 0.6), 0, -l.x * 1.5 - sim.steer * 0.12))
	_hands()
	_feet()


func _hands() -> void:
	for a in 2:
		var s := -1.0 if a == 0 else 1.0
		# at nine and three o'clock, just above the side spokes; in tight bends the rim slides through
		var turned := sim.steer * 2.6
		var at := (PI - LOW if s < 0.0 else LOW) + clampf(turned, -0.85, 0.85) - turned
		var out := Vector3(cos(at), 0.0, sin(at))
		var grip := wheel.transform * Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), out * 0.155)
		if s > 0.0 and _shift > 0.0:
			# palm down on the knob
			var knob := lever.transform * Transform3D(Basis.IDENTITY, Vector3(-0.02, 0.375, -0.043))
			grip = _way(grip, Transform3D(Basis(Vector3(0.25, 1.0, 0.0).normalized(), Vector3(0.0, 0.0, 1.0), Vector3(1.0, -0.25, 0.0).normalized()).orthonormalized(), knob.origin), _shift, Vector3(0, 0.05, 0.03))
		if s > 0.0 and _pull > 0.0:
			var rod: Transform3D = brakes[1].transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.25, -0.10))
			grip = _way(grip, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), rod.origin), _pull, Vector3(0.02, 0.05, 0.03))
		if s < 0.0 and _wipe > 0.0:
			# the glove goes across the goggles, palm to the lens
			var sweep := lerpf(-0.085, 0.075, smoothstep(0.12, 0.80, maxf(wiping, 0.0)) if wiping >= 0.0 else 1.0)
			var face := _body.transform * _head.transform * Transform3D(Basis(Vector3(0, 0, -1), Vector3(-0.75, -0.66, 0), Vector3(-0.66, 0.75, 0)).orthonormalized(), Vector3(sweep, 0.125, -0.185))
			grip = _way(grip, face, _wipe, Vector3(-0.04, 0.02, -0.06))
		var shoulder := _body.transform * Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
		# turn the fist around the bar: the forearm goes on where the back of the hand ends,
		# the wrist only bent back as in any firm grip, so its back faces the driver
		var way := Vector3(0.0 if s < 0.0 else 0.12, -1.0, 0.0)      # elbows hang; the left one has to stay inside the cage
		var to_elbow := grip.basis.inverse() * (_joint(shoulder, grip.origin, UPPER, FORE + 0.08, way) - grip.origin)
		var away := (maxf(_shift, _pull) if s > 0.0 else _wipe)      # off the rim
		var lean := lerpf(-BACK, clampf(atan2(to_elbow.x, to_elbow.y) * 0.6, -0.6, 0.6), away)
		grip.basis = grip.basis * Basis(Vector3.BACK, -lean)
		var wrist := grip * Vector3(WRIST.x, WRIST.y, WRIST.z * s)
		var elbow := _joint(shoulder, wrist, UPPER, FORE, way)
		_bend(_arms[a][0], shoulder, elbow, wrist, UPPER, FORE)
		_arms[a][1].transform = grip


## From the wheel to somewhere else in an arc.
static func _way(a: Transform3D, b: Transform3D, t: float, lift: Vector3) -> Transform3D:
	var e := smoothstep(0.0, 1.0, t)
	var m := a.interpolate_with(b, e)
	m.origin += lift * sin(e * PI)
	return m


func _feet() -> void:
	for i in pedals.size():
		pedals[i].rotation.x = -0.32 * _press[i]
	for a in 2:
		var s := -1.0 if a == 0 else 1.0
		var x: float = -0.30 if a == 0 else lerpf(-0.12, -0.21, smoothstep(0.0, 1.0, _foot))
		var press: float = _press[0] if a == 0 else maxf(_press[2] * (1.0 - _foot), _press[1] * _foot)
		var lift := 0.035 * sin(_foot * PI) if a == 1 else 0.0
		var ankle := Vector3(x, 0.115 + lift, -0.665 - 0.022 * press + lift)
		var hip := HIP + Vector3(0.085 * s, 0.055, -0.03)
		var knee := _joint(hip, ankle, THIGH, SHIN, Vector3(0.42 * s, 1.0, 0.0))
		var leg: Array = _legs[a]
		_bend(leg[0], hip, knee, ankle, THIGH, SHIN)
		leg[1].transform = Transform3D(Basis(Vector3.UP, 0.10 * -s) * Basis(Vector3.RIGHT, 0.80 - 0.32 * press), ankle)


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


## Where the eyes are, in the world. The direction is where the head would point without
## the player's own look around, which comes on top of it.
func eyes() -> Transform3D:
	var face := Basis(Vector3.UP, -_gaze.x) * Basis.from_euler(Vector3(_gaze.y * 0.5 - 0.135, 0, _body.rotation.z * 0.5 - sim.steer * 0.06))
	return Transform3D(global_basis.orthonormalized() * face, _head.global_transform * EYES)
