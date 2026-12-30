class_name CrawlerView
extends Node3D
## The carrier as on the photograph: an olive tub with sponsons over the tracks, a slanted cab
## with two windows, a tarpaulin over the bed, six solid wheels and a toothed iron track a
## side. Wheels, sprockets and every link follow the simulation; mud packs on from below.

const HIGH := CrawlerSim.HIGH
const PAINT := Color("5a5b42")
const DARK := Color("42432f")
const CANVAS := Color(0.40, 0.40, 0.31, 0.8)
const IRON := Color("4b4641")
const RUBBER := Color("1f1e1c")
const STEEL := Color("8b8983")
const HUB := 0.32                 # m above the ground, wheel centres at rest
const RIM := 0.285                # m, where the track runs on a wheel
const DRIVE := 0.262              # m, and on the sprocket
const SHOE := 0.028                # m, from the pins down to the wood
const AXLE := Vector2(-2.15, 0.62)
const EYE := Vector3(-0.47, 1.47, -0.93)

var sim: CrawlerSim
var hull := Node3D.new()          # y = 0 where the tracks stand
var grain: Texture2D
var glass: Windscreen
var dash: CrawlerDash
var crust := maxf(float(OS.get_environment("DH_MUD")), 0.16)
var caked := 0.22
var burn := 0.0                   # 0 .. 1, the lamps take a moment
var look := Vector2.ZERO          # rad, where the head is turned: right, up
var _wash := -1.0
var _mired := -1.0                # m, how high the mud has reached on the sides
var _fresh := 1.0                 # how wet the mud on it is
var _paint := ShaderMaterial.new()
var _gear := ShaderMaterial.new()       # tracks and wheels
var _amber := ShaderMaterial.new()
var _panes: Array[ShaderMaterial] = []
var _blades: Array[Node3D] = []
var _hubs: Array[Node3D] = []           # 12 road wheels
var _arms: Array[Node3D] = []
var _drives: Array[Node3D] = []
var _links: Array[MultiMesh] = []
var _many := 0
var _levers: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _stick := Node3D.new()
var _beams: Array[SpotLight3D] = []
var _cloth: ShaderMaterial
var _prev_pos := Vector3.ZERO
var _prev_rot := Quaternion.IDENTITY
var _prev_comp := PackedFloat64Array()
var _prev_run := [0.0, 0.0]
var _shake := Vector3.ZERO
var _shake_v := Vector3.ZERO
var _last_vel := Vector3.ZERO


func _init(car: CrawlerSim, noise: Texture2D) -> void:
	sim = car
	grain = noise
	for m: ShaderMaterial in [_paint, _gear, _amber]:
		m.shader = load("res://scripts/crawler/crawler.gdshader")
		m.set_shader_parameter("grain", grain)
	_amber.set_shader_parameter("lit", Vector3(2.6, 0.75, 0.05))
	hull.position.y = -HIGH
	add_child(hull)
	glass = Windscreen.new(grain)
	add_child(glass)
	_body()
	_load_bed()
	_front()
	_windows()
	_cab()
	_running_gear()
	snap()


# --- helpers ------------------------------------------------------------------------------

## A flat polygon, seen from the side `out`.
static func _plate(k: Parts, p: Array, out: Vector3) -> void:
	var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	if n.length() < 0.5:
		n = (p[2] - p[0]).cross(p[3] - p[0]).normalized()
	if n.dot(out) < 0.0:
		n = -n
	for i in range(1, p.size() - 1):
		k.tri(p[0], p[i], p[i + 1], n, n, n)


## Both sides of the carrier at once: the points are those of the right side.
static func _both(k: Parts, p: Array, out: Vector3) -> void:
	_plate(k, p, out)
	_plate(k, p.map(func(v): return Vector3(-v.x, v.y, v.z)), Vector3(-out.x, out.y, out.z))


## A weld or a bent edge along the points.
static func _bead(k: Parts, p: Array, r := 0.009, both := true) -> void:
	k.pipe(p, r, 0.03, 6)
	if both:
		k.pipe(p.map(func(v): return Vector3(-v.x, v.y, v.z)), r, 0.03, 6)


static func _mix(c: Array, u: float, v: float) -> Vector3:
	return (c[0] as Vector3).lerp(c[1], u).lerp((c[3] as Vector3).lerp(c[2], u), v)


## The outline of a window with round corners: middle and half size in shares of the plate.
static func _hole(mid: Vector2, half: Vector2, a: float) -> Vector2:
	var d := Vector2(cos(a), sin(a))
	return mid + d / pow(pow(absf(d.x) / half.x, 7.0) + pow(absf(d.y) / half.y, 7.0), 1.0 / 7.0)


## A plate with four corners (lower left, lower right, upper right, upper left) and a window.
static func _framed(k: Parts, c: Array, mid: Vector2, half: Vector2, out: Vector3) -> Array:
	var angles := []
	for i in 88:
		angles.append(i * TAU / 88.0)
	for q in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		angles.append(fposmod((q - mid).angle(), TAU))
	angles.sort()
	var n: Vector3 = (c[1] - c[0]).cross(c[3] - c[0]).normalized()
	if n.dot(out) < 0.0:
		n = -n
	var inner := []
	var outer := []
	var loop := []
	for a in angles:
		var h := _hole(mid, half, a)
		var d := Vector2(cos(a), sin(a))
		var t := INF
		if absf(d.x) > 1e-6:
			t = minf(t, ((1.0 if d.x > 0.0 else 0.0) - mid.x) / d.x)
		if absf(d.y) > 1e-6:
			t = minf(t, ((1.0 if d.y > 0.0 else 0.0) - mid.y) / d.y)
		inner.append(_mix(c, h.x, h.y))
		var o := mid + d * t
		outer.append(_mix(c, o.x, o.y))
		loop.append(h)
	for i in angles.size():
		var j := (i + 1) % angles.size()
		k.quad([inner[i], inner[j], outer[j], outer[i]], [n, n, n, n])
	return [inner, loop, n]


## The rubber around a window and the glass in it. half_of: which part of the picture (0, 1), -1 = none.
func _glaze(k: Parts, frame: Array, mid: Vector2, half: Vector2, corners: Array, half_of: int) -> void:
	k.use(RUBBER, 0.85, 0.0, 0.1)
	var ring: Array = frame[0].duplicate()
	ring.append(ring[0])
	for s: float in [-1.0, 1.0]:
		k.pipe(ring.map(func(p): return p + frame[2] * 0.007 * s), 0.011, 0.0, 6)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: Vector3 = frame[2]
	var loop: Array = frame[1]
	var put := func(q: Vector2) -> void:
		var u := (q - mid) / half * 0.5 + Vector2(0.5, 0.5)
		st.set_normal(n)
		st.set_uv(Vector2(u.x if half_of < 0 else (u.x + half_of) * 0.5, 1.0 - u.y))
		st.add_vertex(_mix(corners, q.x, q.y))
	for i in loop.size():
		put.call(mid)
		put.call(loop[i])
		put.call(loop[(i + 1) % loop.size()])
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/crawler/pane.gdshader")
	m.set_shader_parameter("grain", grain)
	m.set_shader_parameter("plain", half_of < 0)
	_panes.append(m)
	st.set_material(m)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull.add_child(node)


# --- the tub --------------------------------------------------------------------------------

func _body() -> void:
	var k := Parts.new()
	k.use(PAINT, 0.62, 0.0, 0.15)
	# between the tracks
	_both(k, [Vector3(0.88, 0.93, -2.60), Vector3(0.88, 0.42, -2.10), Vector3(0.88, 0.38, -1.95), Vector3(0.88, 0.38, 2.32), Vector3(0.88, 0.60, 2.50), Vector3(0.88, 0.98, 2.50)], Vector3.RIGHT)
	_plate(k, [Vector3(-0.88, 0.38, -1.95), Vector3(0.88, 0.38, -1.95), Vector3(0.88, 0.38, 2.32), Vector3(-0.88, 0.38, 2.32)], Vector3.DOWN)
	_plate(k, [Vector3(-0.88, 0.42, -2.10), Vector3(0.88, 0.42, -2.10), Vector3(0.88, 0.38, -1.95), Vector3(-0.88, 0.38, -1.95)], Vector3(0, -1, -0.3))
	_plate(k, [Vector3(-0.88, 0.38, 2.32), Vector3(0.88, 0.38, 2.32), Vector3(0.88, 0.60, 2.50), Vector3(-0.88, 0.60, 2.50)], Vector3(0, -1, 1))
	# rear wall with its door
	_plate(k, [Vector3(-0.88, 0.60, 2.50), Vector3(0.88, 0.60, 2.50), Vector3(0.88, 0.98, 2.50), Vector3(-0.88, 0.98, 2.50)], Vector3.BACK)
	_plate(k, [Vector3(-1.27, 0.98, 2.50), Vector3(1.27, 0.98, 2.50), Vector3(1.20, 1.37, 2.50), Vector3(-1.20, 1.37, 2.50)], Vector3.BACK)
	k.box(Vector3(1.10, 0.62, 0.03), Vector3(0, 0.99, 2.515), 0.012)
	k.use(DARK, 0.6, 0.0, 0.1)
	for x: float in [-0.42, 0.42]:
		k.box(Vector3(0.10, 0.05, 0.03), Vector3(x, 0.74, 2.535), 0.008)
		k.box(Vector3(0.05, 0.12, 0.03), Vector3(x, 1.22, 2.535), 0.008)
	k.use(IRON, 0.55, 0.7, 0.2)
	k.box(Vector3(0.22, 0.14, 0.05), Vector3(0, 0.62, 2.51), 0.01)
	k.pipe([Vector3(-0.05, 0.62, 2.53), Vector3(-0.05, 0.60, 2.62), Vector3(0.05, 0.60, 2.62), Vector3(0.05, 0.62, 2.53)], 0.016, 0.03, 8)
	k.use(PAINT, 0.62, 0.0, 0.1)
	# over the tracks
	_both(k, [Vector3(0.88, 0.98, -2.50), Vector3(1.27, 0.98, -2.42), Vector3(1.27, 0.98, 2.50), Vector3(0.88, 0.98, 2.50)], Vector3.DOWN)
	_both(k, [Vector3(1.27, 0.98, -2.42), Vector3(1.27, 0.98, 2.50), Vector3(1.26, 1.14, 2.50), Vector3(1.26, 1.14, -2.42)], Vector3.RIGHT)
	_bead(k, [Vector3(1.275, 0.985, -2.42), Vector3(1.275, 0.985, 2.50)], 0.012)
	_bead(k, [Vector3(1.262, 1.14, -2.42), Vector3(1.262, 1.14, 0.30)], 0.010)
	for i in 7:
		var z := -2.0 + i * 0.72
		_both(k, [Vector3(1.282, 0.99, z), Vector3(1.282, 0.99, z + 0.03), Vector3(1.272, 1.13, z + 0.03), Vector3(1.272, 1.13, z)], Vector3.RIGHT)
	# behind the cab: the engine under a lid with slots
	_both(k, [Vector3(1.255, 1.14, -0.50), Vector3(1.255, 1.14, 0.38), Vector3(1.14, 1.37, 0.38), Vector3(1.10, 1.46, -0.55)], Vector3.RIGHT)
	_plate(k, [Vector3(-1.10, 1.46, -0.55), Vector3(1.10, 1.46, -0.55), Vector3(1.14, 1.37, 0.38), Vector3(-1.14, 1.37, 0.38)], Vector3.UP)
	_bead(k, [Vector3(1.10, 1.46, -0.55), Vector3(1.14, 1.37, 0.38)], 0.012)
	k.box(Vector3(1.24, 0.035, 0.62), Vector3(0, 1.432, -0.09), 0.012, Basis(Vector3.RIGHT, 0.097))
	k.use(DARK.darkened(0.55), 0.9, 0.0, 0.0)
	for i in 9:
		k.box(Vector3(0.44, 0.012, 0.022), Vector3(-0.30, 1.474 - i * 0.0053, -0.32 + i * 0.055), 0.004)
		k.box(Vector3(0.44, 0.012, 0.022), Vector3(0.30, 1.474 - i * 0.0053, -0.32 + i * 0.055), 0.004)
	# exhaust on the right, wrapped and burnt
	k.use(Color("6a4a38"), 0.85, 0.3, 0.0)
	k.rod(Vector3(0.98, 1.44, -0.30), Vector3(1.00, 1.42, 0.24), 0.052, 14)
	k.pipe([Vector3(0.99, 1.43, 0.22), Vector3(1.00, 1.43, 0.32), Vector3(1.10, 1.47, 0.40)], 0.026, 0.06, 10)
	# tow cable and spade along the left side, a spare link or two on the right
	k.use(IRON, 0.6, 0.7, 0.2)
	k.pipe([Vector3(-1.285, 1.07, -1.72), Vector3(-1.292, 1.10, -1.2), Vector3(-1.292, 1.10, 0.2), Vector3(-1.285, 1.05, 0.9)], 0.013, 0.2, 7)
	k.ring(Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-1.285, 1.06, 0.97)), 0.06, 0.013, 16, 6)
	k.use(Color("7a5a35"), 0.8, 0.0, 0.1)
	k.rod(Vector3(-1.292, 1.045, 1.25), Vector3(-1.292, 1.045, 2.25), 0.016, 10)
	k.use(IRON, 0.5, 0.7, 0.2)
	k.box(Vector3(0.012, 0.17, 0.24), Vector3(-1.292, 1.05, 1.13), 0.005)
	k.node(hull, _paint)


# --- bed and tarpaulin ------------------------------------------------------------------------

func _load_bed() -> void:
	var k := Parts.new()
	k.use(PAINT, 0.62, 0.0, 0.1)
	# benches bulge over the sides, pressed in waves
	for s: float in [-1.0, 1.0]:
		var rows := []
		for i in 57:
			var z := 0.38 + 2.12 * i / 56.0
			var wave := 0.010 * absf(sin((z - 0.38) * PI / 0.265))
			var line := []
			for p in [[1.262, 1.12], [1.300, 1.15], [1.318, 1.21], [1.312, 1.28], [1.275, 1.345], [1.20, 1.375], [1.08, 1.38]]:
				line.append(Vector3((p[0] + wave * smoothstep(1.10, 1.25, p[1])) * s, p[1], z))
			rows.append(line)
		k.skin(rows)
	_both(k, [Vector3(1.262, 1.12, 0.38), Vector3(1.318, 1.21, 0.38), Vector3(1.275, 1.345, 0.38), Vector3(1.08, 1.38, 0.38), Vector3(1.0, 1.14, 0.38)], Vector3.FORWARD)
	_both(k, [Vector3(1.262, 1.12, 2.50), Vector3(1.318, 1.21, 2.50), Vector3(1.275, 1.345, 2.50), Vector3(1.08, 1.38, 2.50), Vector3(1.0, 1.14, 2.50)], Vector3.BACK)
	_plate(k, [Vector3(-1.1, 1.375, 0.38), Vector3(1.1, 1.375, 0.38), Vector3(1.1, 1.375, 2.5), Vector3(-1.1, 1.375, 2.5)], Vector3.UP)
	k.node(hull, _paint)
	# canvas over four hoops: it hangs a little between them and is laced down at the edge
	k = Parts.new()
	k.use(CANVAS, 0.93, 0.0, -0.2)
	var tent := []
	for i in 45:
		var z := 0.44 + 2.02 * i / 44.0
		var u := (z - 0.62) / 1.66
		var ends := smoothstep(0.44, 0.70, z) * smoothstep(2.46, 2.22, z)
		var sag := 0.022 * absf(sin(u * PI * 3.0)) * ends
		var line := []
		for j in 41:
			var t := j / 40.0 * 2.0 - 1.0
			var x := 1.115 * signf(t) * pow(absf(t), 0.80) if absf(t) < 0.80 else signf(t) * lerpf(1.115 * pow(0.80, 0.80), 1.16, (absf(t) - 0.80) / 0.20)
			var top := 1.735 - 0.050 * pow(absf(x) / 0.95, 2.0) - sag
			var y := top if absf(t) < 0.76 else lerpf(top, 1.385, smoothstep(0.76, 1.0, absf(t)))
			y = lerpf(1.385, y, 0.10 + 0.90 * ends)
			y += 0.006 * sin(x * 13.0 + z * 9.0) * ends
			line.append(Vector3(x, y, z))
		tent.append(line)
	k.skin(tent)
	_both(k, [Vector3(1.19, 1.386, 0.42), Vector3(1.19, 1.386, 2.48), Vector3(1.13, 1.41, 2.48), Vector3(1.13, 1.41, 0.42)], Vector3(1, 1, 0))
	k.use(Color(0.20, 0.19, 0.15, 0.8), 0.95, 0.0, -0.2)
	for s: float in [-1.0, 1.0]:
		var rope := []
		for i in 33:
			rope.append(Vector3(s * (1.165 if i % 2 == 0 else 1.255), 1.42 if i % 2 == 0 else 1.365, 0.46 + i * 0.0625))
		k.pipe(rope, 0.0045, 0.0, 5)
	k.node(hull, _paint)


# --- bow, lamps, cab from outside ------------------------------------------------------------

func _front() -> void:
	var k := Parts.new()
	k.use(PAINT, 0.60, 0.0, 0.1)
	_plate(k, [Vector3(-0.88, 0.42, -2.10), Vector3(0.88, 0.42, -2.10), Vector3(0.96, 0.95, -2.62), Vector3(-0.96, 0.95, -2.62)], Vector3(0, -0.6, -1))
	_both(k, [Vector3(0.96, 0.95, -2.62), Vector3(1.24, 0.98, -2.42), Vector3(0.88, 0.98, -2.44), Vector3(0.88, 0.93, -2.60)], Vector3(0.2, -1, -0.5))
	_plate(k, [Vector3(-0.96, 0.95, -2.62), Vector3(0.96, 0.95, -2.62), Vector3(1.02, 1.09, -2.55), Vector3(-1.02, 1.09, -2.55)], Vector3(0, 0.3, -1))
	_both(k, [Vector3(0.96, 0.95, -2.62), Vector3(1.26, 0.98, -2.42), Vector3(1.25, 1.12, -2.38), Vector3(1.02, 1.09, -2.55)], Vector3(0.6, 0.1, -1))
	_plate(k, [Vector3(-1.02, 1.09, -2.55), Vector3(1.02, 1.09, -2.55), Vector3(1.24, 1.14, -2.38), Vector3(1.24, 1.15, -1.86), Vector3(0, 1.16, -1.97), Vector3(-1.24, 1.15, -1.86), Vector3(-1.24, 1.14, -2.38)], Vector3.UP)
	_bead(k, [Vector3(-0.96, 0.95, -2.625), Vector3(0.96, 0.95, -2.625)], 0.014, false)
	_bead(k, [Vector3(0.96, 0.95, -2.625), Vector3(1.265, 0.982, -2.42)], 0.012)
	_bead(k, [Vector3(-1.02, 1.09, -2.553), Vector3(1.02, 1.09, -2.553)], 0.010, false)
	_bead(k, [Vector3(1.02, 1.09, -2.553), Vector3(1.255, 1.135, -2.38), Vector3(1.25, 1.145, -1.9)], 0.010)
	# hatch over the gearbox
	var tilt := Basis(Vector3.RIGHT, 0.10)
	k.box(Vector3(1.02, 0.035, 0.42), Vector3(0, 1.142, -2.26), 0.012, tilt)
	k.box(Vector3(0.94, 0.02, 0.05), Vector3(0, 1.160, -2.26), 0.008, tilt)
	k.use(DARK, 0.6, 0.0, 0.1)
	for x: float in [-0.38, 0.38]:
		k.box(Vector3(0.09, 0.03, 0.05), Vector3(x, 1.168, -2.06), 0.008)
		k.pipe([Vector3(x - 0.06, 1.150, -2.41), Vector3(x - 0.06, 1.180, -2.42), Vector3(x + 0.06, 1.180, -2.42), Vector3(x + 0.06, 1.150, -2.41)], 0.007, 0.02, 6)
	# towing hooks, winch in the bow
	k.use(IRON, 0.5, 0.75, 0.2)
	for x: float in [-0.60, 0.60]:
		k.box(Vector3(0.10, 0.14, 0.05), Vector3(x, 0.80, -2.50), 0.012, Basis(Vector3.RIGHT, 0.78))
		k.pipe([Vector3(x, 0.84, -2.52), Vector3(x, 0.83, -2.64), Vector3(x, 0.74, -2.62), Vector3(x, 0.74, -2.55)], 0.020, 0.05, 9)
	k.box(Vector3(0.34, 0.15, 0.05), Vector3(0, 0.76, -2.46), 0.012, Basis(Vector3.RIGHT, 0.78))
	for y: float in [-0.035, 0.035]:
		k.rod(Vector3(-0.12, 0.76 + y, -2.50 - y * 0.9), Vector3(0.12, 0.76 + y, -2.50 - y * 0.9), 0.020, 12)
	# lamps behind bent bars
	var lens := Parts.new()
	for s: float in [-1.0, 1.0]:
		var at := Vector3(1.04 * s, 1.245, -2.42)
		k.use(PAINT, 0.55, 0.0, 0.0)
		k.lathe([Vector2(-0.085, 0.0), Vector2(-0.080, 0.045), Vector2(-0.05, 0.078), Vector2(0.0, 0.092), Vector2(0.018, 0.092), Vector2(0.018, 0.080)], Transform3D(Basis(Vector3.RIGHT, -PI / 2), at), 22, true)
		k.rod(at + Vector3(0, -0.13, 0.03), at + Vector3(0, -0.07, 0.03), 0.018, 10)
		k.use(Color("6d7475"), 0.10, 0.55, -0.4, 1.0)
		k.lathe([Vector2(0.006, 0.082), Vector2(0.020, 0.060), Vector2(0.026, 0.0)], Transform3D(Basis(Vector3.RIGHT, -PI / 2), at), 22, true)
		k.use(IRON, 0.5, 0.5, 0.0)
		k.pipe([at + Vector3(0.12 * s, -0.11, -0.02), at + Vector3(0.13 * s, 0.06, -0.07), at + Vector3(0.05 * s, 0.13, -0.07), at + Vector3(-0.09 * s, 0.12, -0.05), at + Vector3(-0.13 * s, -0.10, 0.0)], 0.007, 0.05, 7)
		k.use(DARK, 0.55, 0.0, 0.0)
		k.rod(Vector3(1.16 * s, 1.14, -2.33), Vector3(1.16 * s, 1.21, -2.33), 0.034, 12)
		lens.use(Color("e07a14"), 0.25, 0.0, -0.4, 1.0)
		lens.lathe([Vector2(0.0, 0.034), Vector2(0.045, 0.032), Vector2(0.060, 0.022), Vector2(0.064, 0.0)], Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(1.16 * s, 1.21, -2.33)), 14, true)
		# tail lamps
		k.use(Color("7a120c"), 0.3, 0.0, -0.2)
		k.rod(Vector3(1.13 * s, 1.08, 2.50), Vector3(1.13 * s, 1.08, 2.54), 0.045, 14)
		k.use(PAINT, 0.55, 0.0, 0.0)
	# searchlight on the driver's corner of the roof
	var top := Vector3(-0.96, 1.86, -1.44)
	k.rod(Vector3(-0.90, 1.68, -1.44), Vector3(-0.96, 1.80, -1.44), 0.014, 8)
	k.lathe([Vector2(-0.075, 0.0), Vector2(-0.070, 0.045), Vector2(-0.03, 0.075), Vector2(0.018, 0.082), Vector2(0.018, 0.070)], Transform3D(Basis(Vector3.RIGHT, -PI / 2), top), 20, true)
	k.use(Color("6d7475"), 0.10, 0.55, -0.4, 1.0)
	k.lathe([Vector2(0.006, 0.072), Vector2(0.018, 0.05), Vector2(0.022, 0.0)], Transform3D(Basis(Vector3.RIGHT, -PI / 2), top), 20, true)
	k.node(hull, _paint)
	lens.node(hull, _amber)
	_lamp(Vector3(-1.04, 1.25, -2.50), -0.075, 55.0, 34.0)
	_lamp(Vector3(1.04, 1.25, -2.50), -0.075, 55.0, 34.0)
	_lamp(top + Vector3(0, 0, -0.06), -0.05, 95.0, 13.0)
	_beams[0].shadow_enabled = true
	_beams[2].rotation.y = 0.10


func _lamp(at: Vector3, down: float, reach: float, angle: float) -> void:
	var l := SpotLight3D.new()
	l.position = at
	l.rotation.x = down
	l.spot_range = reach
	l.spot_angle = angle
	l.spot_attenuation = 0.9
	l.light_color = Color(1.0, 0.86, 0.64)
	l.light_specular = 0.6
	hull.add_child(l)
	_beams.append(l)


const POST := [Vector3(1.225, 1.15, -1.86), Vector3(0.985, 1.695, -1.50)]       # corner of the cab: foot and head
const MAST := [Vector3(0.0, 1.16, -1.97), Vector3(0.0, 1.71, -1.60)]            # between the windows

func _windows() -> void:
	var k := Parts.new()
	# two windows in front, bent back towards the sides
	for i in 2:
		k.use(PAINT, 0.6, 0.0, 0.0)
		var s := -1.0 if i == 0 else 1.0
		var foot := Vector3(POST[0].x * s, POST[0].y, POST[0].z)
		var head := Vector3(POST[1].x * s, POST[1].y, POST[1].z)
		var c := [foot, MAST[0], MAST[1], head] if i == 0 else [MAST[0], foot, head, MAST[1]]
		var mid := Vector2(0.50, 0.52)
		var half := Vector2(0.435, 0.385)
		var frame := _framed(k, c, mid, half, Vector3(0, 0.4, -1))
		_glaze(k, frame, mid, half, c, i)
		k.use(DARK, 0.6, 0.0, 0.0)
		k.pipe([head + Vector3(0, 0.01, -0.01), (MAST[1] as Vector3) + Vector3(0, 0.012, -0.012)], 0.014, 0.0, 7)
		# a wiper: it swings about its foot in the plane of the glass
		var pivot := Node3D.new()
		var foot_at := _mix(c, 0.5, mid.y - half.y - 0.035)
		var up := (_mix(c, 0.5, 1.0) - _mix(c, 0.5, 0.0)).normalized()
		var out: Vector3 = frame[2]
		pivot.transform = Transform3D(Basis(up.cross(out), up, out), foot_at + out * 0.018)
		hull.add_child(pivot)
		var blade := Parts.new()
		blade.use(Color("1a1a1a"), 0.6, 0.3, -0.5)
		blade.rod(Vector3(0, -0.02, 0.006), Vector3(0, 0.30, 0.012), 0.006, 6)
		blade.box(Vector3(0.014, 0.37, 0.012), Vector3(0, 0.285, 0.002), 0.003)
		blade.node(pivot, _paint)
		_blades.append(pivot)
	k.use(PAINT, 0.6, 0.0, 0.0)
	k.pipe([MAST[0], MAST[1]], 0.022, 0.0, 8)
	# sides with a door each; the lower half of the door is on the sponson
	for s: float in [-1.0, 1.0]:
		k.use(PAINT, 0.6, 0.0, 0.0)
		var c := [Vector3(1.255 * s, 1.14, -1.90), Vector3(1.255 * s, 1.14, -0.50), Vector3(0.985 * s, 1.695, -0.60), Vector3(0.985 * s, 1.695, -1.50)]
		var mid := Vector2(0.50, 0.56)
		var half := Vector2(0.255, 0.285)
		var frame := _framed(k, c, mid, half, Vector3(s, 0.3, 0))
		_glaze(k, frame, mid, half, c, -1)
		var n: Vector3 = frame[2]
		# the gap around the door
		k.use(DARK.darkened(0.6), 0.95, 0.0, 0.2)
		var gap := []
		for q in [Vector2(0.17, 0.02), Vector2(0.17, 0.84), Vector2(0.23, 0.93), Vector2(0.79, 0.93), Vector2(0.86, 0.84), Vector2(0.86, 0.02)]:
			gap.append(_mix(c, q.x, q.y) + n * 0.001)
		gap.push_front(Vector3(1.264 * s, 1.0, gap[0].z))
		gap.append(Vector3(1.264 * s, 1.0, gap[-1].z))
		gap.append(gap[0])
		k.pipe(gap, 0.006, 0.05, 6)
		k.use(DARK, 0.5, 0.2, 0.0)
		for v: float in [0.10, 0.70]:
			k.box(Vector3(0.03, 0.05, 0.12), _mix(c, 0.15, v) + n * 0.012, 0.008, Basis(Vector3.BACK, 0.45 * s))
		k.use(STEEL, 0.4, 0.8, 0.0)
		k.rod(_mix(c, 0.80, 0.20) + n * 0.03, _mix(c, 0.69, 0.20) + n * 0.03, 0.009, 8)
		k.rod(_mix(c, 0.80, 0.20), _mix(c, 0.80, 0.20) + n * 0.035, 0.012, 8)
		k.use(PAINT, 0.6, 0.0, 0.0)
		k.pipe([c[0], c[3]], 0.016, 0.0, 7)
		k.pipe([c[3], c[2], c[1]], 0.014, 0.04, 7)
		# a mirror on a bent arm
		k.use(DARK, 0.6, 0.0, 0.0)
		k.pipe([Vector3(1.15 * s, 1.36, -1.72), Vector3(1.36 * s, 1.40, -1.80), Vector3(1.38 * s, 1.46, -1.80)], 0.008, 0.05, 6)
		k.box(Vector3(0.12, 0.19, 0.02), Vector3(1.38 * s, 1.55, -1.80), 0.008, Basis(Vector3.UP, -0.25 * s))
	# roof with a hatch, rear wall
	k.use(PAINT, 0.6, 0.0, 0.0)
	_both(k, [Vector3(0, 1.71, -1.60), Vector3(0.985, 1.695, -1.50), Vector3(0.985, 1.695, -0.60), Vector3(0, 1.725, -0.60)], Vector3.UP)
	k.box(Vector3(0.52, 0.03, 0.52), Vector3(0.46, 1.725, -1.02), 0.012)
	k.box(Vector3(0.10, 0.025, 0.03), Vector3(0.46, 1.748, -0.80), 0.008)
	_plate(k, [Vector3(-1.255, 1.14, -0.50), Vector3(1.255, 1.14, -0.50), Vector3(0.985, 1.695, -0.60), Vector3(-0.985, 1.695, -0.60)], Vector3.BACK)
	_bead(k, [Vector3(-0.985, 1.70, -0.60), Vector3(0.0, 1.73, -0.60), Vector3(0.985, 1.70, -0.60)], 0.012, false)
	# whip aerial
	k.use(Color("151515"), 0.5, 0.3, -0.6)
	k.rod(Vector3(0.90, 1.70, -0.70), Vector3(0.90, 1.78, -0.70), 0.018, 8)
	k.rod(Vector3(0.90, 1.78, -0.70), Vector3(0.93, 2.95, -0.60), 0.004, 5, 0.002)
	k.node(hull, _paint)


# --- inside ------------------------------------------------------------------------------------

func _cab() -> void:
	var k := Parts.new()
	var wall := Color("6f7260")
	k.use(Color("2a2a28"), 0.9, 0.0, -1.0)
	_plate(k, [Vector3(-0.87, 0.62, -1.95), Vector3(0.87, 0.62, -1.95), Vector3(0.87, 0.62, -0.52), Vector3(-0.87, 0.62, -0.52)], Vector3.UP)
	k.use(wall, 0.6, 0.0, -1.0)
	# firewall towards the engine, with its warm cover between the seats
	_plate(k, [Vector3(-0.87, 0.62, -0.53), Vector3(0.87, 0.62, -0.53), Vector3(0.87, 0.99, -0.53), Vector3(-0.87, 0.99, -0.53)], Vector3.FORWARD)
	_plate(k, [Vector3(-1.23, 0.99, -0.53), Vector3(1.23, 0.99, -0.53), Vector3(1.23, 1.14, -0.53), Vector3(0.97, 1.68, -0.62), Vector3(-0.97, 1.68, -0.62), Vector3(-1.23, 1.14, -0.53)], Vector3.FORWARD)
	k.box(Vector3(0.40, 0.52, 0.80), Vector3(0.02, 0.88, -0.92), 0.05)
	_both(k, [Vector3(0.87, 0.62, -1.95), Vector3(0.87, 0.62, -0.52), Vector3(0.87, 0.99, -0.52), Vector3(0.87, 0.99, -1.95)], Vector3.LEFT)
	_both(k, [Vector3(0.87, 0.99, -1.95), Vector3(0.87, 0.99, -0.52), Vector3(1.24, 0.99, -0.52), Vector3(1.24, 0.99, -1.95)], Vector3.UP)
	_both(k, [Vector3(1.245, 0.99, -1.92), Vector3(1.245, 0.99, -0.52), Vector3(1.24, 1.15, -0.52), Vector3(1.24, 1.15, -1.90)], Vector3.LEFT)
	# under the windows: a shelf, then the board that leans towards the driver
	_plate(k, [Vector3(-1.22, 1.145, -1.87), Vector3(1.22, 1.145, -1.87), Vector3(1.20, 1.135, -1.67), Vector3(-1.20, 1.135, -1.67)], Vector3.UP)
	_plate(k, [Vector3(-1.20, 1.135, -1.67), Vector3(1.20, 1.135, -1.67), Vector3(1.20, 0.93, -1.60), Vector3(-1.20, 0.93, -1.60)], Vector3(0, 0.3, 1))
	k.use(Color("1c1c1b"), 0.75, 0.0, -1.0)
	k.pipe([Vector3(-1.20, 1.137, -1.672), Vector3(1.20, 1.137, -1.672)], 0.016, 0.0, 10)
	# seats
	for x: float in [-0.52, 0.56]:
		k.use(Color(0.045, 0.043, 0.040), 0.62, 0.0, -1.0)
		k.box(Vector3(0.50, 0.12, 0.46), Vector3(x, 0.90, -0.90), 0.045)
		k.box(Vector3(0.48, 0.50, 0.10), Vector3(x, 1.18, -0.665), 0.045, Basis(Vector3.RIGHT, -0.12))
		k.use(Color("2a2a28"), 0.8, 0.0, -1.0)
		k.box(Vector3(0.36, 0.22, 0.36), Vector3(x, 0.73, -0.90), 0.02)
	# grab bar for the passenger, switches, a fire extinguisher, a map case
	k.use(STEEL, 0.4, 0.8, -1.0)
	k.pipe([Vector3(0.50, 1.05, -1.64), Vector3(0.50, 1.07, -1.57), Vector3(1.0, 1.07, -1.57), Vector3(1.0, 1.05, -1.64)], 0.011, 0.03, 9)
	for i in 5:
		k.rod(Vector3(-0.70 + i * 0.045, 0.955, -1.612), Vector3(-0.70 + i * 0.045, 0.965, -1.585), 0.005, 8, 0.007)
	k.use(Color("8f1d14"), 0.45, 0.0, -1.0)
	k.rod(Vector3(0.78, 0.66, -1.72), Vector3(0.78, 0.92, -1.72), 0.05, 16)
	# two levers from the floor, the gear lever, pedals
	k.use(DARK, 0.6, 0.0, -1.0)
	for x: float in [-0.66, -0.28]:
		k.box(Vector3(0.06, 0.16, 0.16), Vector3(x, 0.69, -1.36), 0.01)
	k.use(Color("1c1c1b"), 0.8, 0.0, -1.0)
	k.box(Vector3(0.09, 0.012, 0.15), Vector3(-0.34, 0.74, -1.66), 0.004, Basis(Vector3.RIGHT, 0.9))
	k.box(Vector3(0.08, 0.012, 0.09), Vector3(-0.58, 0.76, -1.66), 0.004, Basis(Vector3.RIGHT, 0.9))
	k.node(hull, _paint)
	for i in 2:
		var root := Node3D.new()
		root.position = Vector3(-0.66 if i == 0 else -0.28, 0.76, -1.36)
		hull.add_child(root)
		var l := Parts.new()
		l.use(STEEL, 0.38, 0.85, -1.0)
		l.pipe([Vector3.ZERO, Vector3(0, 0.22, -0.03), Vector3(0, 0.46, 0.03)], 0.011, 0.08, 10)
		l.use(Color("161615"), 0.7, 0.0, -1.0)
		l.lathe([Vector2(0, 0.0), Vector2(0, 0.014), Vector2(0.02, 0.0165), Vector2(0.10, 0.0165), Vector2(0.125, 0.018), Vector2(0.135, 0.010), Vector2(0.137, 0.0)], Parts.along(Vector3(0, 0.40, 0.013), Vector3(0, 0.54, 0.052)), 16)
		l.node(root, _paint)
		_levers.append(root)
	var g := Parts.new()
	g.use(STEEL, 0.38, 0.85, -1.0)
	g.pipe([Vector3.ZERO, Vector3(0, 0.14, 0.0), Vector3(-0.02, 0.30, 0.04)], 0.008, 0.06, 8)
	g.use(Color("161615"), 0.35, 0.0, -1.0)
	g.ball(Transform3D(Basis().scaled(Vector3.ONE * 0.026), Vector3(-0.02, 0.315, 0.042)), 14, 9)
	g.node(_stick, _paint)
	_stick.position = Vector3(-0.08, 0.78, -1.42)
	hull.add_child(_stick)
	_arms_of_driver()
	dash = CrawlerDash.new(sim)
	hull.add_child(dash)


func _arms_of_driver() -> void:
	_cloth = ShaderMaterial.new()
	_cloth.shader = load("res://scripts/game/buggy.gdshader")
	_cloth.set_shader_parameter("grain", grain)
	var hide := NoiseTexture2D.new()
	hide.width = 256
	hide.height = 256
	hide.seamless = true
	hide.generate_mipmaps = true
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	cells.frequency = 0.05
	cells.fractal_octaves = 2
	hide.noise = cells
	_cloth.set_shader_parameter("hide", hide)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var root := Node3D.new()
		hull.add_child(root)
		Glove.new(root, _cloth, s)
		var k := Parts.new()
		k.use(Color(0.13, 0.135, 0.10, 0.8), 0.92, 0.0, -0.5)          # a padded jacket
		var rows := []
		for a in 24:
			var y := lerpf(0.075, 0.50, a / 23.0)
			var r := lerpf(0.040, 0.066, pow(a / 23.0, 0.7)) + 0.0045 * sin(a * 1.9) * smoothstep(0.0, 4.0, float(a))
			var line := []
			for q in 25:
				var t := TAU * (q % 24) / 24.0
				line.append(Vector3(cos(t) * r, y, sin(t) * r * 0.92))
			rows.append(line)
		k.skin(rows)
		k.use(Color(0.10, 0.105, 0.08, 0.7), 0.95, 0.0, -0.5)
		k.lathe([Vector2(0.050, 0.026), Vector2(0.052, 0.036), Vector2(0.085, 0.040)], Transform3D.IDENTITY, 24, true)
		k.node(root, _cloth)
		_hands.append(root)


# --- wheels and tracks ----------------------------------------------------------------------------

func _running_gear() -> void:
	var wheel := Parts.new()
	var turned := Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3.ZERO)       # y of the lathe along x
	wheel.use(RUBBER, 0.9, 0.0, 0.2)
	wheel.lathe([Vector2(-0.065, 0.252), Vector2(-0.065, 0.278), Vector2(-0.055, 0.284), Vector2(0.055, 0.284), Vector2(0.065, 0.278), Vector2(0.065, 0.252)], turned, 40)
	for e: float in [-1.0, 1.0]:
		wheel.use(PAINT.darkened(0.12), 0.65, 0.0, 0.25)
		var face := [Vector2(0.065, 0.254), Vector2(0.060, 0.240), Vector2(0.030, 0.225), Vector2(0.042, 0.150), Vector2(0.062, 0.095), Vector2(0.066, 0.075)]
		wheel.lathe(face if e > 0.0 else face.map(func(p): return Vector2(-p.x, p.y)), turned, 40)
		wheel.use(IRON, 0.5, 0.5, 0.2)
		var cap := [Vector2(0.066, 0.075), Vector2(0.100, 0.066), Vector2(0.112, 0.045), Vector2(0.114, 0.0)]
		wheel.lathe(cap if e > 0.0 else cap.map(func(p): return Vector2(-p.x, p.y)), turned, 24, true)
		for i in 10:
			var a := i * TAU / 10.0
			wheel.rod(Vector3(0.050 * e, cos(a) * 0.115, sin(a) * 0.115), Vector3(0.066 * e, cos(a) * 0.115, sin(a) * 0.115), 0.010, 6)
	var wheel_mesh := wheel.mesh(_gear)
	var tooth := Parts.new()
	tooth.use(IRON, 0.55, 0.7, 0.1)
	for e: float in [-1.0, 1.0]:
		# a toothed ring near either edge of the track, dished in between
		var x := 0.075 * e
		for i in 16:
			var a := (i + 0.5) * TAU / 16.0
			var b := Basis(Vector3.RIGHT, a)
			tooth.box(Vector3(0.022, 0.062, 0.046), Vector3(x, 0, 0) + b * Vector3(0, 0.262, 0), 0.010, b)
		tooth.lathe([Vector2(x - 0.011, 0.150), Vector2(x - 0.011, 0.245), Vector2(x + 0.011, 0.245), Vector2(x + 0.011, 0.150), Vector2(x - 0.011, 0.150)], turned, 32)
		for i in 8:
			var a := i * TAU / 8.0
			tooth.rod(Vector3(x - 0.02 * e, cos(a) * 0.17, sin(a) * 0.17), Vector3(x + 0.024 * e, cos(a) * 0.17, sin(a) * 0.17), 0.013, 6)
	tooth.lathe([Vector2(-0.10, 0.155), Vector2(0.05, 0.155), Vector2(0.085, 0.10), Vector2(0.13, 0.085), Vector2(0.14, 0.0)], turned, 28)
	tooth.lathe([Vector2(-0.14, 0.0), Vector2(-0.13, 0.085), Vector2(-0.085, 0.10), Vector2(-0.05, 0.155)], turned, 28)
	var drive_mesh := tooth.mesh(_gear)
	var bar := Parts.new()
	bar.use(IRON, 0.6, 0.6, 0.1)
	bar.lathe([Vector2(0, 0.0), Vector2(0, 0.048), Vector2(0.95, 0.032), Vector2(1.0, 0.032), Vector2(1.0, 0.0)], Transform3D.IDENTITY, 12)
	var arm_mesh := bar.mesh(_gear)
	# one link: a pressed shoe, open in the middle for the teeth, a rib that bites, two pins
	var shoe := Parts.new()
	shoe.use(IRON, 0.5, 0.75, 0.05)
	for x: float in [-0.120, 0.0, 0.120]:
		shoe.box(Vector3(0.060 if x != 0.0 else 0.100, 0.014, 0.088), Vector3(x, 0.012, 0), 0.004)
	for z: float in [-0.036, 0.036]:
		shoe.box(Vector3(0.300, 0.018, 0.016), Vector3(0, 0.014, z), 0.005)
	shoe.box(Vector3(0.300, 0.030, 0.012), Vector3(0, 0.030, -0.018), 0.004)
	for x: float in [-0.138, -0.046, 0.046, 0.138]:
		shoe.rod(Vector3(x - 0.020, 0.010, 0.050), Vector3(x + 0.020, 0.010, 0.050), 0.013, 7)
	for x: float in [-0.036, 0.036]:                  # horns that keep it on the wheels
		pass
	for x: float in [-0.090, 0.090]:
		shoe.box(Vector3(0.012, 0.055, 0.040), Vector3(x, -0.022, 0), 0.005)
	var shoe_mesh := shoe.mesh(_gear)
	for side in 2:
		var x := CrawlerSim.HALF_TRACK * (1.0 if side else -1.0)
		var d := MeshInstance3D.new()
		d.mesh = drive_mesh
		d.position = Vector3(x, AXLE.y, AXLE.x)
		hull.add_child(d)
		_drives.append(d)
		for w in 6:
			var n := MeshInstance3D.new()
			n.mesh = wheel_mesh
			hull.add_child(n)
			_hubs.append(n)
			var a := MeshInstance3D.new()
			a.mesh = arm_mesh
			hull.add_child(a)
			_arms.append(a)
	_many = roundi(_path(PackedFloat64Array([HUB, HUB, HUB, HUB, HUB, HUB]))[1] / 0.103)
	for side in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shoe_mesh
		mm.instance_count = _many
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.custom_aabb = AABB(Vector3(-1.4, -0.4, -2.7), Vector3(2.8, 1.8, 5.4))
		hull.add_child(node)
		_links.append(mm)


## Where a band around two wheels leaves them, on the side `up` (+1 above, -1 below), in z and y.
static func _tangent(a: Vector2, ra: float, b: Vector2, rb: float, up: float) -> Vector2:
	var d := b - a
	var l := d.length()
	d /= l
	var c := (ra - rb) / l
	var side := Vector2(-d.y, d.x)
	if side.y * up < 0.0:
		side = -side
	return d * c + side * sqrt(maxf(1.0 - c * c, 0.0))


static func _arc(out: PackedVector2Array, c: Vector2, r: float, from: Vector2, to: Vector2, steps: int) -> void:
	# always from the top over the front down, or from below over the rear up: anticlockwise in (z, y)
	var a := from.angle()
	var b := to.angle()
	while b < a:
		b += TAU
	for i in steps + 1:
		out.append(c + Vector2.from_angle(lerpf(a, b, float(i) / steps)) * r)


## The run of the track in (z, y), once around: sprocket, down the front, back along the ground,
## up behind, and forward again on top of the wheels. hubs = height of the six wheels.
## under = trunks below, as (z, y, radius); loose = how much the upper run hangs.
func _path(hubs: PackedFloat64Array, under := PackedVector3Array(), loose := 1.0) -> Array:
	var c: Array[Vector2] = []
	for w in 6:
		c.append(Vector2(CrawlerSim.WHEEL_Z[w], hubs[w]))
	var p := PackedVector2Array()
	var top := _tangent(AXLE, DRIVE, c[1], RIM, 1.0)
	var low := _tangent(AXLE, DRIVE, c[0], RIM, -1.0)
	_arc(p, AXLE, DRIVE, top, low, 9)
	_bend(p, c[0] + low * RIM, c[0], under)
	_arc(p, c[0], RIM, low, Vector2(0, -1), 4)
	for w in range(1, 5):
		_bend(p, c[w] + Vector2(-0.05, -RIM), c[w], under)
		p.append(c[w] + Vector2(-0.05, -RIM))
		p.append(c[w] + Vector2(0.05, -RIM))
	_bend(p, c[5] + Vector2(0, -RIM), c[5], under)
	_arc(p, c[5], RIM, Vector2(0, -1), Vector2(0, 1), 9)
	for w in range(4, 0, -1):
		var q := c[w] + Vector2(0, RIM)
		var last := p[-1]
		p.append((last + q) * 0.5 - Vector2(0, 0.012 * loose))
		p.append(q)
	var end := AXLE + top * DRIVE
	var from := p[-1]
	for t: float in [0.3, 0.6, 0.85, 1.0]:
		p.append(from.lerp(end, t) - Vector2(0, 0.05 * t * (1.0 - t) * 4.0 * 0.6 * loose))
	var long := 0.0
	for i in p.size() - 1:
		long += p[i].distance_to(p[i + 1])
	return [p, long]


## The lower run from the last point to `to`, lifted by the trunks it lies on and held down by
## the wheel before and the one behind (`hub`).
func _bend(p: PackedVector2Array, to: Vector2, hub: Vector2, under: PackedVector3Array) -> void:
	const STEPS := 14
	var from := p[-1]
	var last := hub - Vector2(CrawlerSim.WHEEL_Z[1] - CrawlerSim.WHEEL_Z[0], 0)
	var first := hub.x < CrawlerSim.WHEEL_Z[0] + 0.01
	if first:
		last = AXLE
	else:
		last.y = from.y + RIM
	var y := PackedFloat64Array()
	var low := PackedFloat64Array()
	var high := PackedFloat64Array()
	var any := false
	for i in STEPS + 1:
		var q := from.lerp(to, float(i) / STEPS)
		var floor_ := -9.0
		for t in under:
			var d := q.x - t.x
			var r := t.z + SHOE
			if absf(d) < r:
				floor_ = maxf(floor_, t.y + sqrt(r * r - d * d))
		var roof := 9.0
		for k in 2:
			var round_ := RIM if k or not first else DRIVE
			var middle := hub if k else last
			var d := q.x - middle.x
			if absf(d) < round_:
				roof = minf(roof, middle.y - sqrt(round_ * round_ - d * d))
		any = any or floor_ > q.y
		low.append(floor_)
		high.append(maxf(roof, q.y))
		y.append(q.y)
	if not any:
		return
	for n in 14:
		for i in range(1, STEPS):
			y[i] = minf(maxf((y[i - 1] + y[i + 1]) * 0.5, low[i]), high[i])
	for i in range(1, STEPS):
		p.append(Vector2(lerpf(from.x, to.x, float(i) / STEPS), y[i]))


## The trunks near one track, cut along its middle.
func _trunks_under(side: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var mid := CrawlerSim.HALF_TRACK * (1.0 if side else -1.0)
	for t in sim._logs:
		var a := (t.a - position) * basis
		var b := (t.b - position) * basis
		if absf(b.x - a.x) < 0.3:
			continue
		var u := (mid - a.x) / (b.x - a.x)
		if u < -0.02 or u > 1.02:
			continue
		var c := a.lerp(b, u)
		c.y += HIGH
		if absf(c.z) < 2.7 and c.y + t.r > -0.15:
			out.append(Vector3(c.z, c.y, t.r))
	return out


func _lay_track(side: int, hubs: PackedFloat64Array, run: float) -> void:
	var got := _path(hubs, _trunks_under(side), clampf(CrawlerSim.TIGHT / float(sim.tight[side]), 0.5, 2.2))
	var p: PackedVector2Array = got[0]
	var step: float = got[1] / _many
	var s := fposmod(run, step)
	var x := CrawlerSim.HALF_TRACK * (1.0 if side else -1.0)
	var data := PackedFloat32Array()
	data.resize(_many * 12)
	var i := 0
	var passed := 0.0
	var piece := p[0].distance_to(p[1])
	for n in _many:
		while s > passed + piece and i < p.size() - 2:
			passed += piece
			i += 1
			piece = p[i].distance_to(p[i + 1])
		var t := (p[i + 1] - p[i]) / maxf(piece, 1e-5)
		var at := p[i] + t * (s - passed)
		# x stays, y outwards = (t.y, -t.x) in (z, y), z against the way
		var o := n * 12
		data[o] = 1.0
		data[o + 3] = x
		data[o + 5] = -t.x
		data[o + 6] = -t.y
		data[o + 7] = at.y
		data[o + 9] = t.y
		data[o + 10] = -t.x
		data[o + 11] = at.x
		s += step
	_links[side].buffer = data


# --- every frame ------------------------------------------------------------------------------------

## The place before this tick, for smooth drawing between ticks.
func remember() -> void:
	_prev_pos = sim.pos
	_prev_rot = sim.rot
	_prev_comp = sim.comp.duplicate()
	_prev_run = sim.run.duplicate()


func snap() -> void:
	remember()
	_last_vel = sim.vel
	_shake = Vector3.ZERO
	_shake_v = Vector3.ZERO


func draw(f: float) -> void:
	position = _prev_pos.lerp(sim.pos, f)
	basis = Basis(_prev_rot.slerp(sim.rot, f))
	for side in 2:
		var run: float = lerpf(_prev_run[side], sim.run[side], f)
		var x := CrawlerSim.HALF_TRACK * (1.0 if side else -1.0)
		var hubs := PackedFloat64Array()
		for w in 6:
			var i := side * 6 + w
			var y := HUB + lerpf(_prev_comp[i], sim.comp[i], f) - CrawlerSim.SAG
			hubs.append(y)
			var z: float = CrawlerSim.WHEEL_Z[w]
			_hubs[i].transform = Transform3D(Basis(Vector3.RIGHT, -run / RIM + w * 0.7), Vector3(x, y, z))
			BuggyView._stretch(_arms[i], Vector3(0.86 * signf(x), 0.47, z - 0.30), Vector3(x - 0.05 * signf(x), y, z))
		_drives[side].rotation.x = -run / DRIVE
		_lay_track(side, hubs, run)
	var inv := (global_transform * hull.transform).affine_inverse()
	for m: ShaderMaterial in [_paint, _gear, _amber, _cloth]:
		m.set_shader_parameter("to_car", inv)


## Mud gathers and is washed off, lamps, levers, glass. splashed = 0 .. 1, what lands on it now.
func live(dt: float, splashed: float, on_glass: float, wet_glass: float) -> void:
	var stir: float = (sim.stir[0] + sim.stir[1]) * 0.5
	crust = clampf(crust + dt * (stir * 0.045 + splashed * 0.10 + sim.on_belly * absf(sim.vx) * 0.012), 0.0, 1.0)
	caked = clampf(caked + dt * stir * 0.16, 0.0, 0.72)
	if sim.wade > 0.02:
		var speed := 0.02 + 0.05 * absf(sim.vx)
		caked = maxf(caked - dt * speed * 1.6, 0.05)
		if sim.wade > 0.25:
			crust = maxf(crust - dt * speed * sim.wade, 0.06)
			_mired = maxf(_mired - dt * speed * 0.8, -1.0)
	elif sim.sunk > 0.06:
		_mired = maxf(_mired, minf(sim.sunk + 0.12, _mired + dt * 2.0 if _mired > 0.0 else 0.0))
		_wash = maxf(_wash, sim.wade * 0.95 + 0.25)
	_wash = maxf(_wash - dt * 0.02, -1.0)
	crust = maxf(crust - dt * Look.rain * 0.0010, 0.0)
	caked = maxf(caked - dt * maxf(absf(sim.turn[0]) * CrawlerSim.SPROCKET - 3.0, 0.0) * 0.004, 0.10)
	_fresh = move_toward(_fresh, 1.0, dt * (stir + splashed) * 0.5) if stir + splashed > 0.05 else move_toward(_fresh, maxf(0.35, Look.wet), dt * 0.006)
	for m in [_paint, _gear, _amber]:
		m.set_shader_parameter("crust", crust * (0.35 if m == _gear else 1.0))
		m.set_shader_parameter("caked", caked if m == _gear else 0.0)
		m.set_shader_parameter("wash", _wash)
		m.set_shader_parameter("mired", _mired)
		m.set_shader_parameter("mud_wet", _fresh)
	_cloth.set_shader_parameter("to_sun", Look.to_sun)
	var on := Look.lamps_on()
	burn = move_toward(burn, 1.0 if on else 0.0, dt * 4.0)
	for i in 3:
		_beams[i].light_energy = (28.0 if i < 2 else 60.0) * burn
		_beams[i].visible = burn > 0.01
	_paint.set_shader_parameter("lit", Vector3(6.5, 5.6, 4.0) * burn)
	_amber.set_shader_parameter("lit", Vector3(2.4, 0.65, 0.04) * burn)
	if on_glass > 0.0:
		glass.hit(on_glass * dt, Color(0.115, 0.082, 0.055))
	glass.update(dt, wet_glass)
	for i in _panes.size():
		_panes[i].set_shader_parameter("dirt", glass.picture())
		_panes[i].set_shader_parameter("film", glass.film if i < 2 else clampf(crust * 0.75, 0.0, 0.9))
		_panes[i].set_shader_parameter("drops", clampf(wet_glass, 0.0, 1.0))
	for b in _blades.size():
		var m := _blades[b]
		var home: Basis = m.get_meta("home", m.basis)
		m.set_meta("home", home)
		m.basis = home * Basis(Vector3.BACK, glass.angle)
	for i in 2:
		_levers[i].rotation.x = 0.50 * sim.lever[i] - 0.10
		var t := _levers[i].transform
		var up := t.basis * Vector3(0, 0.96, 0.27).normalized()
		var at := t * Vector3(0, 0.475, 0.034)
		var s := -1.0 if i == 0 else 1.0
		var back := Vector3(0.22 * s, -0.12, 1.0)
		back = (back - up * back.dot(up)).normalized()
		var z := up * -s
		_hands[i].transform = Transform3D(Basis(back.cross(z), back, z), at)
	var gate: Array = {-1: [0.14, 0.18], 1: [-0.05, -0.16], 2: [-0.05, 0.16], 3: [0.05, -0.16], 4: [0.05, 0.16]}[sim.gear]
	_stick.rotation = _stick.rotation.lerp(Vector3(gate[1], 0, -gate[0]) if not sim.shifting() else Vector3.ZERO, 1.0 - exp(-dt * 12.0))
	dash.live(dt)
	_head_moves(dt)


func _head_moves(dt: float) -> void:
	var h := minf(dt, 0.03)
	var push := ((sim.vel - _last_vel) / maxf(dt, 0.001)).limit_length(18.0) * basis
	_last_vel = sim.vel
	_shake_v += (-push * 0.55 - _shake * 210.0 - _shake_v * 17.0) * h
	_shake += _shake_v * h
	_shake = _shake.clamp(Vector3.ONE * -0.05, Vector3.ONE * 0.05)


## Where the driver's eyes are, in the world, before the head turns.
func eyes() -> Transform3D:
	var hum := Vector3(sin(Time.get_ticks_msec() * 0.19), cos(Time.get_ticks_msec() * 0.23), 0) * 0.0004 * (0.4 + sim.effort)
	return global_transform * hull.transform * Transform3D(Basis.IDENTITY, EYE + _shake + hum + Vector3(look.x * 0.06, 0, 0))


## [where the headlights are, which way they shine, how bright 0 .. 1], for rain and fog.
func beam() -> Array:
	var at := _beams[0].global_transform
	return [at.origin, -at.basis.z, burn]
