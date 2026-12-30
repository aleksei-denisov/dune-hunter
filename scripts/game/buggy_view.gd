class_name BuggyView
extends Node3D
## The buggy: a two-seat sand rail with an air-cooled flat four behind the axle.
## Wheels, arms, shocks and drive shafts follow the simulated hubs, the driver holds
## the wheel and is thrown about in the belts, belts and pulleys turn with the engine,
## and dust of the colour of the ground settles on everything.

const PAINT := Color("c4301c")
const TRIM := Color("e8e4da")
const BLACK := Color("1b1b1d")
const RUBBER := Color("222120")
const ALU := Color("c3c6c8")
const CAST := Color("8d8f90")
const CHROME := Color("e6e8ea")
const SPRING := Color("e9b41c")
const SUIT := Color("24457f")
const CLOTH := Color("2b2b2f")

var sim: BuggySim
var dust := float(OS.get_environment("DH_DUST"))      # 0 .. 1 on the paintwork
var to_car := Transform3D.IDENTITY     # world to the buggy, y = 0 at its belly
var _dust_color := Color(0.5, 0.35, 0.2)
var _hubs: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _links: Array = []        # per wheel, see _wheel
var _shell := Node3D.new()    # frame, engine, seats
var _driver := Node3D.new()
var _flag := Node3D.new()
var _helmet: MeshInstance3D
var _wheel_node := Node3D.new()      # steering wheel
var _pulleys: Array[Node3D] = []
var _engine := Node3D.new()
var _arms: Array = []
var _a0 := 1.0                # centre of gravity when the shell was built
var _floor0 := 0.2
var _turn := 0.0
var _prev_loose := Vector3.ZERO
var _mat := ShaderMaterial.new()
var _brake_mat: ShaderMaterial
var _units := {}
# previous tick, for smooth drawing between ticks
var _prev_pos := Vector3.ZERO
var _prev_rot := Quaternion.IDENTITY
var _prev_ext := PackedFloat64Array([0, 0, 0, 0])


func _init(car: BuggySim) -> void:
	sim = car
	_mat.shader = load("res://scripts/game/buggy.gdshader")
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	var n := FastNoiseLite.new()
	n.frequency = 0.025
	n.fractal_octaves = 5
	tex.noise = n
	_mat.set_shader_parameter("grain", tex)
	_brake_mat = _mat.duplicate()
	add_child(_shell)
	_a0 = sim.p.a()
	_floor0 = sim.p.cg_above_floor
	_frame()
	_cockpit()
	_motor()
	_person()
	for i in 4:
		_wheel(i)
	snap()


## Everything in the shell is placed from the belly: y = 0 is the floor.
func _y0() -> float:
	return -sim.p.cg_height + sim.p.clearance + 0.04


static func _sides(points: Array, s: float) -> Array:
	return points.map(func(p): return Vector3(p.x * s, p.y, p.z))


func _shell_node() -> Node3D:
	var n := Node3D.new()
	n.position.y = _y0()
	_shell.add_child(n)
	return n


func _frame() -> void:
	var root := _shell_node()
	var nose := -sim.p.a() - 0.35
	var axle := sim.p.b()
	var tail := axle + 0.45
	var hub := -sim.p.a()
	var k := Parts.new()
	k.use(PAINT, 0.32, 0.0)
	for s: float in [-1.0, 1.0]:
		# lower rail, belt line, cage and the stays behind it
		k.pipe(_sides([Vector3(0.0, 0.0, nose - 0.02), Vector3(0.20, 0, nose), Vector3(0.36, 0, -0.95), Vector3(0.38, 0, 0.85), Vector3(0.33, 0.16, tail), Vector3(0.0, 0.16, tail + 0.36)], s), 0.024, 0.12)
		k.pipe(_sides([Vector3(0.0, 0.17, nose - 0.02), Vector3(0.20, 0.17, nose), Vector3(0.38, 0.42, -0.85), Vector3(0.42, 0.44, 0.55), Vector3(0.36, 0.42, tail), Vector3(0.0, 0.42, tail + 0.36)], s), 0.022, 0.12)
		k.pipe(_sides([Vector3(0.37, 0, -0.92), Vector3(0.38, 0.42, -0.85), Vector3(0.40, 1.16, -0.12), Vector3(0.41, 1.14, 0.52), Vector3(0.36, 0.62, axle), Vector3(0.36, 0.42, tail)], s), 0.024, 0.14)
		for pair in [[Vector3(0.37, 0, -0.92), Vector3(0.42, 0.44, 0.0)], [Vector3(0.42, 0.44, 0.0), Vector3(0.38, 0, 0.55)],
				[Vector3(0.41, 0.80, 0.54), Vector3(0.38, 0.0, 0.85)], [Vector3(0.36, 0.62, axle), Vector3(0.37, 0.05, axle - 0.18)],
				[Vector3(0.36, 0.62, axle), Vector3(0.34, 0.12, axle + 0.38)], [Vector3(0.20, 0, nose), Vector3(0.20, 0.17, nose)],
				[Vector3(0.33, 0.16, tail), Vector3(0.36, 0.42, tail)], [Vector3(0.28, 0.0, hub), Vector3(0.36, 0.62, hub)],
				[Vector3(0.36, 0.62, hub), Vector3(0.385, 0.45, -0.82)], [Vector3(0.36, 0.62, hub), Vector3(0.21, 0.17, nose + 0.03)],
				[Vector3(0.40, 1.15, -0.10), Vector3(-0.41, 1.14, 0.52)], [Vector3(0.41, 0.46, 0.55), Vector3(-0.2 + 0.2 * s, 0.80, 0.54)]]:
			k.pipe(_sides(pair, s), 0.016, 0.0, 8)
		# rails that carry the arms
		for z: float in [hub, axle]:
			k.pipe(_sides([Vector3(0.33, 0.02, z - 0.32), Vector3(0.33, 0.02, z + 0.26)], s), 0.020, 0.0)
			k.pipe(_sides([Vector3(0.34, 0.25, z - 0.30), Vector3(0.34, 0.25, z + 0.24)], s), 0.018, 0.0)
			for e: float in [-0.28, 0.22]:
				k.pipe(_sides([Vector3(0.33, 0.02, z + e), Vector3(0.34, 0.25, z + e), Vector3(0.36, 0.60, z)], s), 0.014, 0.05, 8)
		# gussets where the pipes meet
		for g in [Vector3(0.40, 1.13, -0.16), Vector3(0.41, 1.10, 0.52), Vector3(0.38, 0.40, -0.84)]:
			k.box(Vector3(0.006, 0.10, 0.10), Vector3(g.x * s, g.y, g.z), 0.002, Basis(Vector3.RIGHT, 0.75))
	# hoop behind the seats, bars across
	k.pipe([Vector3(-0.38, 0, 0.55), Vector3(-0.42, 0.44, 0.55), Vector3(-0.41, 1.14, 0.52), Vector3(0.41, 1.14, 0.52), Vector3(0.42, 0.44, 0.55), Vector3(0.38, 0, 0.55)], 0.024, 0.13)
	for b in [[0.41, 0.80, 0.54, 0.020], [0.40, 1.155, -0.12, 0.024], [0.38, 0.43, -0.85, 0.022], [0.36, 0.62, hub, 0.022], [0.36, 0.62, axle, 0.020],
			[0.37, 0.0, -0.92, 0.020], [0.38, 0.0, 0.55, 0.020], [0.38, 0.0, 0.85, 0.020], [0.28, 0.0, hub, 0.020]]:
		k.pipe([Vector3(-b[0], b[1], b[2]), Vector3(b[0], b[1], b[2])], b[3], 0.0)
	# front bumper hoop
	k.use(BLACK, 0.45, 0.2)
	k.pipe([Vector3(-0.24, 0.02, nose + 0.05), Vector3(-0.24, 0.05, nose - 0.13), Vector3(-0.17, 0.24, nose - 0.16), Vector3(0.17, 0.24, nose - 0.16), Vector3(0.24, 0.05, nose - 0.13), Vector3(0.24, 0.02, nose + 0.05)], 0.019, 0.07)
	k.pipe([Vector3(-0.235, 0.07, nose - 0.13), Vector3(0.235, 0.07, nose - 0.13)], 0.015, 0.0, 8)
	# belly plate and floor
	k.use(CAST, 0.55, 0.8, 0.5)
	k.box(Vector3(0.70, 0.008, 1.72), Vector3(0, -0.022, -0.10), 0.003)
	k.box(Vector3(0.44, 0.008, 0.95), Vector3(0, -0.018, nose + 0.50), 0.003)
	k.use(Color("6f7274"), 0.5, 0.75, 0.3)
	for i in 9:
		for j in 5:         # tread plate in the footwell
			k.box(Vector3(0.030, 0.003, 0.006), Vector3(-0.30 + j * 0.15 + (i % 2) * 0.06, -0.015, -0.90 + i * 0.09), 0.001, Basis(Vector3.UP, 0.8 if (i + j) % 2 == 0 else -0.8))
	_nose(k, nose)
	# side skins with a white stripe
	for s: float in [-1.0, 1.0]:
		k.use(PAINT, 0.26, 0.0)
		k.skin([_sides([Vector3(0.375, 0.02, -0.86), Vector3(0.398, 0.20, -0.86), Vector3(0.385, 0.40, -0.82)], s), _sides([Vector3(0.390, 0.02, -0.3), Vector3(0.425, 0.21, -0.3), Vector3(0.41, 0.41, -0.3)], s),
				_sides([Vector3(0.395, 0.02, 0.3), Vector3(0.435, 0.21, 0.3), Vector3(0.425, 0.42, 0.3)], s), _sides([Vector3(0.385, 0.02, 0.54), Vector3(0.425, 0.21, 0.54), Vector3(0.42, 0.42, 0.54)], s)])
		k.use(TRIM, 0.3, 0.0)
		k.skin([_sides([Vector3(0.4005, 0.17, -0.85), Vector3(0.4015, 0.225, -0.85)], s), _sides([Vector3(0.4215, 0.17, -0.3), Vector3(0.4275, 0.225, -0.3)], s), _sides([Vector3(0.4295, 0.17, 0.3), Vector3(0.4375, 0.225, 0.3)], s)])
		k.use(CHROME, 0.3, 0.9)
		for z: float in [-0.80, -0.45, -0.10, 0.25, 0.50]:
			for y: float in [0.045, 0.385]:
				k.rod(Vector3((0.385 + 0.03 * y) * s, y, z), Vector3((0.402 + 0.03 * y) * s, y, z), 0.007, 6)
	_lamps(k, nose, tail)
	k.node(root, _mat)
	_numbers(root)
	# whip flag, as on every buggy in the dunes
	_flag.position = Vector3(0.36, 0.44, tail - 0.1)
	root.add_child(_flag)
	var f := Parts.new()
	f.use(TRIM, 0.4)
	f.pipe([Vector3.ZERO, Vector3(0, 1.0, 0.05), Vector3(0, 2.1, 0.2)], 0.006, 0.3, 6)
	f.use(CHROME, 0.3, 0.9)
	f.rod(Vector3(0, -0.03, 0), Vector3(0, 0.12, 0.004), 0.013, 10)
	f.use(Color("ff6a10"), 0.8, 0.0, -0.4)
	var rows := []
	for i in 7:
		var t := i / 6.0
		var x := sin(t * 5.0) * 0.03 * t
		rows.append([Vector3(x, 2.08 - 0.11 * t, 0.198 + 0.34 * t), Vector3(x + 0.005, 1.97, 0.19 + 0.34 * t), Vector3(x, 1.86 + 0.11 * t, 0.176 + 0.34 * t)])
	f.skin(rows)
	f.node(_flag, _mat)


## Glass fibre nose between the rails, from the bumper to the dashboard.
func _nose(k: Parts, nose: float) -> void:
	var rows := []
	for i in 13:
		var t := i / 12.0
		var z := lerpf(nose + 0.01, -0.70, t)
		var wide := lerpf(0.17, 0.365, smoothstep(0.0, 1.0, t * 1.05)) * (0.72 if i == 0 else 1.0)
		var high := lerpf(0.13, 0.50, pow(t, 0.8)) * (0.72 if i == 0 else 1.0)
		var row := []
		for j in 25:
			var a := PI * j / 24.0
			row.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.55) * wide, 0.02 + pow(sin(a), 0.62) * high, z))
		rows.append(row)
	for part in [[0, 10, PAINT], [10, 11, TRIM], [11, 13, BLACK], [13, 14, TRIM], [14, 24, PAINT]]:
		k.use(part[2], 0.24, 0.0)
		k.skin(rows.map(func(r): return r.slice(part[0], part[1] + 1)))
	k.use(PAINT, 0.3)
	var front: Array = rows[0]
	for j in 24:
		var n := Vector3(0, 0, -1)
		k.tri(Vector3(0, 0.05, nose + 0.0), front[j], front[j + 1], n, n, n)
	# air scoop and catches
	k.use(BLACK, 0.6)
	k.box(Vector3(0.20, 0.035, 0.16), Vector3(0, 0.435, -1.02), 0.015, Basis(Vector3.RIGHT, 0.32))
	k.use(CHROME, 0.25, 0.95)
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.80, -1.45]:
			k.rod(Vector3(0.17 * s, 0.30 if z < -1.0 else 0.47, z), Vector3(0.175 * s, 0.33 if z < -1.0 else 0.50, z), 0.012, 10)


func _lamps(k: Parts, nose: float, tail: float) -> void:
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.27 * s, 0.66, nose + 0.24)
		k.use(BLACK, 0.5, 0.3)
		k.lathe([Vector2(0.10, 0.0), Vector2(0.10, 0.03), Vector2(0.05, 0.075), Vector2(-0.01, 0.092), Vector2(-0.02, 0.092), Vector2(-0.02, 0.082)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 22)
		k.rod(at + Vector3(0, -0.08, 0.03), at + Vector3(0.04 * s, -0.10, 0.10), 0.012, 8)
		k.use(Color("dfe6ea"), 0.08, 0.6, -0.6)
		k.lathe([Vector2(-0.018, 0.083), Vector2(-0.030, 0.055), Vector2(-0.034, 0.0)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 22, true)
	# light bar on the roof
	k.use(BLACK, 0.4, 0.4)
	k.box(Vector3(0.66, 0.065, 0.06), Vector3(0, 1.215, -0.14), 0.012)
	for i in 5:
		k.box(Vector3(0.62, 0.05, 0.004), Vector3(0, 1.215, -0.105 + i * 0.008), 0.001)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0.012, 0.09, 0.05), Vector3(0.34 * s, 1.195, -0.13), 0.003)
	k.use(Color("e4ecef"), 0.08, 0.7, -0.6)
	for i in 10:
		k.box(Vector3(0.054, 0.048, 0.008), Vector3(-0.27 + i * 0.06, 1.215, -0.171), 0.006)
	var rear := Parts.new()
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.34 * s, 0.50, tail + 0.02)
		k.use(BLACK, 0.5)
		k.lathe([Vector2(-0.04, 0.0), Vector2(-0.04, 0.035), Vector2(0.0, 0.048), Vector2(0.012, 0.048)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 16)
		rear.use(Color("7a100c"), 0.12, 0.0, -0.5, 1.0)
		rear.lathe([Vector2(0.008, 0.044), Vector2(0.020, 0.038), Vector2(0.024, 0.0)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 16, true)
	var n := rear.node(_shell, _brake_mat)
	n.position.y = _y0()


func _numbers(root: Node3D) -> void:
	var plate := Parts.new()
	plate.use(TRIM, 0.45)
	for s: float in [-1.0, 1.0]:
		plate.box(Vector3(0.008, 0.22, 0.26), Vector3(0.455 * s, 0.63, 0.30), 0.003)
		plate.pipe([Vector3(0.445 * s, 0.52, 0.22), Vector3(0.42 * s, 0.44, 0.22)], 0.006, 0.0, 6)
		plate.pipe([Vector3(0.445 * s, 0.52, 0.38), Vector3(0.42 * s, 0.44, 0.38)], 0.006, 0.0, 6)
		var text := TextMesh.new()
		text.text = "27"
		text.font_size = 40
		text.pixel_size = 0.0042
		text.depth = 0.002
		var m := StandardMaterial3D.new()
		m.albedo_color = BLACK
		m.roughness = 0.6
		text.material = m
		var n := MeshInstance3D.new()
		n.mesh = text
		n.position = Vector3(0.4605 * s, 0.63, 0.30)
		n.rotation.y = PI / 2 * s
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(n)
	plate.node(root, _mat)


func _cockpit() -> void:
	var root := _shell_node()
	var k := Parts.new()
	for s: float in [-1.0, 1.0]:
		var x := 0.20 * s
		var lean := Basis(Vector3.RIGHT, 0.20)
		k.use(CLOTH, 0.92, 0.0, 0.15)
		k.box(Vector3(0.33, 0.09, 0.44), Vector3(x, 0.13, 0.12), 0.035, Basis(Vector3.RIGHT, 0.12))
		k.box(Vector3(0.32, 0.62, 0.07), Vector3(x, 0.45, 0.41), 0.03, lean)
		for e: float in [-1.0, 1.0]:
			k.box(Vector3(0.055, 0.13, 0.42), Vector3(x + 0.160 * e, 0.17, 0.12), 0.025, Basis(Vector3.RIGHT, 0.12))
			k.box(Vector3(0.055, 0.46, 0.13), Vector3(x + 0.160 * e, 0.42, 0.355), 0.025, lean)
			k.box(Vector3(0.045, 0.15, 0.11), Vector3(x + 0.130 * e, 0.74, 0.43), 0.02, lean)
		k.use(PAINT, 0.85, 0.0, 0.1)
		for i in 5:       # stitched middle
			k.box(Vector3(0.20, 0.075, 0.02), Vector3(x, 0.28 + i * 0.082, 0.343 + i * 0.0165), 0.009, lean)
		for i in 4:
			k.box(Vector3(0.20, 0.02, 0.08), Vector3(x, 0.183 - i * 0.010, 0.24 - i * 0.088), 0.009, Basis(Vector3.RIGHT, 0.12))
		k.use(TRIM, 0.7)
		k.box(Vector3(0.13, 0.03, 0.006), Vector3(x, 0.745, 0.385), 0.002, lean)
		# harness lying in the empty seat, or behind the driver
		k.use(Color("b3201a"), 0.8)
		for e: float in [-1.0, 1.0]:
			k.box(Vector3(0.045, 0.40, 0.006), Vector3(x + 0.07 * e, 0.52, 0.352), 0.002, lean)
			k.box(Vector3(0.045, 0.005, 0.20), Vector3(x + 0.07 * e, 0.79, 0.49), 0.002, Basis(Vector3.RIGHT, 0.1))
	k.use(CHROME, 0.25, 0.95)
	k.box(Vector3(0.06, 0.02, 0.06), Vector3(0.20, 0.20, 0.27), 0.008)
	# dashboard with gauges
	k.use(BLACK, 0.7, 0.1)
	k.box(Vector3(0.72, 0.17, 0.05), Vector3(0, 0.50, -0.72), 0.02, Basis(Vector3.RIGHT, -0.25))
	for i in 4:
		var at := Vector3([-0.29, -0.13, 0.03, 0.13][i], 0.515, -0.690)
		var r: float = [0.055, 0.055, 0.032, 0.032][i]
		var xf := Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.25), at)
		k.use(CHROME, 0.2, 0.95)
		k.lathe([Vector2(0.0, r), Vector2(0.014, r), Vector2(0.016, r * 0.93), Vector2(0.010, r * 0.88)], xf, 20)
		k.use(Color("f3f1e6"), 0.5, 0.0, -0.5)
		k.lathe([Vector2(0.010, r * 0.88), Vector2(0.010, 0.0)], xf, 20)
		k.use(Color("d02010"), 0.5, 0.0, -0.5)
		k.box(Vector3(0.004, 0.003, r * 0.7), xf * Vector3(r * 0.2, 0.013, r * 0.2), 0.001, xf.basis * Basis(Vector3.UP, 0.8 + i))
	k.use(Color("c02818"), 0.4)
	for i in 4:
		k.rod(Vector3(0.20 + i * 0.035, 0.475, -0.70), Vector3(0.20 + i * 0.035, 0.480, -0.665), 0.007, 8)
	# shifter, cutting brake, grab bar, pedals
	k.use(CHROME, 0.25, 0.95)
	k.pipe([Vector3(0.0, 0.0, -0.12), Vector3(0.0, 0.18, -0.10), Vector3(-0.02, 0.36, -0.16)], 0.008, 0.05, 8)
	for s: float in [-1.0, 1.0]:
		k.pipe([Vector3(0.03 * s + 0.06, 0.02, 0.10), Vector3(0.03 * s + 0.06, 0.30, -0.02)], 0.007, 0.0, 8)
	k.pipe([Vector3(0.08, 0.60, -0.68), Vector3(0.08, 0.66, -0.56), Vector3(0.32, 0.66, -0.56), Vector3(0.32, 0.60, -0.68)], 0.012, 0.05, 8)
	k.use(BLACK, 0.5)
	k.ball(Transform3D(Basis().scaled(Vector3.ONE * 0.026), Vector3(-0.02, 0.375, -0.163)), 12, 8)
	for s: float in [-1.0, 1.0]:
		k.rod(Vector3(0.03 * s + 0.06, 0.22, 0.015), Vector3(0.03 * s + 0.06, 0.32, -0.028), 0.014, 10)
	for i in 3:
		k.use(ALU, 0.5, 0.8)
		k.box(Vector3(0.055, 0.08, 0.01), Vector3(-0.30 + i * 0.09, 0.16, -1.02), 0.003, Basis(Vector3.RIGHT, -0.4))
	# fire extinguisher on the hoop, fuel tank behind the seats
	k.use(Color("b81812"), 0.25)
	k.lathe([Vector2(0, 0), Vector2(0, 0.045), Vector2(0.01, 0.052), Vector2(0.24, 0.052), Vector2(0.28, 0.025), Vector2(0.30, 0.02)], Transform3D(Basis(Vector3.FORWARD, 0.0), Vector3(0.0, 0.10, 0.50)), 18)
	k.use(BLACK, 0.5)
	k.box(Vector3(0.05, 0.035, 0.03), Vector3(0.0, 0.415, 0.50), 0.008)
	k.use(ALU, 0.28, 0.95)
	k.lathe([Vector2(-0.30, 0.0), Vector2(-0.30, 0.10), Vector2(-0.285, 0.125), Vector2(-0.27, 0.13), Vector2(0.27, 0.13), Vector2(0.285, 0.125), Vector2(0.30, 0.10), Vector2(0.30, 0.0)], Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.60, 0.79)), 26)
	k.rod(Vector3(0.18, 0.71, 0.79), Vector3(0.18, 0.755, 0.79), 0.032, 16)
	k.use(BLACK, 0.6)
	for x: float in [-0.17, 0.10]:
		k.ring(Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(x, 0.60, 0.79)), 0.131, 0.006, 26, 5)
	k.use(CHROME, 0.4, 0.6)
	k.box(Vector3(0.05, 0.045, 0.006), Vector3(-0.03, 0.65, 0.915), 0.002, Basis(Vector3.RIGHT, -0.4))
	k.node(root, _mat)
	# steering wheel and column
	var column := Parts.new()
	column.use(BLACK, 0.4, 0.4)
	column.rod(Vector3(-0.20, 0.40, -0.78), Vector3(-0.20, 0.515, -0.43), 0.016, 10)
	column.node(root, _mat)
	_wheel_node.position = Vector3(-0.20, 0.52, -0.42)
	_wheel_node.basis = Basis(Vector3.RIGHT, PI / 2 - 0.32)      # y points at the driver
	root.add_child(_wheel_node)
	var w := Parts.new()
	w.use(BLACK, 0.85)
	w.ring(Transform3D.IDENTITY, 0.155, 0.015, 30, 8)
	w.use(ALU, 0.35, 0.9)
	for a in [0.0, TAU / 3, TAU * 2 / 3]:
		w.box(Vector3(0.12, 0.005, 0.026), Vector3(cos(a + PI / 2), 0, sin(a + PI / 2)) * 0.09, 0.002, Basis(Vector3.UP, -a - PI / 2))
	w.use(PAINT, 0.4)
	w.lathe([Vector2(-0.02, 0.035), Vector2(0.012, 0.035), Vector2(0.02, 0.025), Vector2(0.02, 0.0)], Transform3D.IDENTITY, 16)
	w.use(Color("f0c020"), 0.6)
	w.box(Vector3(0.018, 0.033, 0.034), Vector3(0, 0, -0.155), 0.008)
	w.node(_wheel_node, _mat)


## Air-cooled flat four behind the axle, gearbox in front of it.
func _motor() -> void:
	var root := _shell_node()
	root.add_child(_engine)
	var axle := sim.p.b()
	var z := axle + 0.42            # middle of the engine
	var k := Parts.new()
	k.use(CAST, 0.6, 0.75, 0.1)
	k.lathe([Vector2(-0.42, 0.0), Vector2(-0.42, 0.05), Vector2(-0.30, 0.07), Vector2(-0.27, 0.115), Vector2(-0.12, 0.135), Vector2(0.02, 0.135), Vector2(0.08, 0.12), Vector2(0.16, 0.19), Vector2(0.21, 0.20), Vector2(0.21, 0.0)],
			Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.22, axle)), 20)
	for i in 5:        # ribs of the bell housing
		k.box(Vector3(0.012, 0.30, 0.10), Vector3(0, 0.22, axle + 0.12), 0.003, Basis(Vector3.BACK, i * PI / 5))
	for s: float in [-1.0, 1.0]:
		k.lathe([Vector2(0.10, 0.09), Vector2(0.15, 0.085), Vector2(0.17, 0.06), Vector2(0.20, 0.055), Vector2(0.20, 0.0)], Transform3D(Basis(Vector3.FORWARD, PI / 2 * s), Vector3(0, 0.22, axle)), 18)
	k.box(Vector3(0.25, 0.30, 0.40), Vector3(0, 0.22, z), 0.04)
	k.box(Vector3(0.31, 0.05, 0.36), Vector3(0, 0.07, z), 0.015)
	for i in 7:
		k.box(Vector3(0.29, 0.02, 0.006), Vector3(0, 0.040, z - 0.15 + i * 0.05), 0.002)
	for s: float in [-1.0, 1.0]:
		for dz: float in [-0.105, 0.105]:
			k.use(Color("77797a"), 0.65, 0.6, 0.1)
			k.rod(Vector3(0.11 * s, 0.23, z + dz), Vector3(0.31 * s, 0.23, z + dz), 0.062, 14)
			for i in 9:        # cooling fins
				k.rod(Vector3((0.135 + i * 0.018) * s, 0.23, z + dz), Vector3((0.141 + i * 0.018) * s, 0.23, z + dz), 0.088, 16)
		k.use(CAST, 0.5, 0.8)
		k.box(Vector3(0.075, 0.17, 0.42), Vector3(0.335 * s, 0.235, z), 0.015)
		for i in 5:
			k.box(Vector3(0.079, 0.008, 0.424), Vector3(0.335 * s, 0.175 + i * 0.03, z), 0.002)
		k.use(CHROME, 0.18, 1.0)
		k.box(Vector3(0.06, 0.115, 0.40), Vector3(0.395 * s, 0.21, z), 0.022)
		k.use(BLACK, 0.4, 0.4)
		k.pipe([Vector3(0.43 * s, 0.15, z), Vector3(0.43 * s, 0.27, z)], 0.004, 0.0, 6)
		# intake: runners, carburettor, filter
		k.use(ALU, 0.4, 0.9)
		for dz: float in [-0.105, 0.105]:
			k.pipe([Vector3(0.325 * s, 0.31, z + dz), Vector3(0.315 * s, 0.38, z + dz * 0.8), Vector3(0.295 * s, 0.43, z + dz * 0.35)], 0.021, 0.05, 10)
		k.box(Vector3(0.10, 0.09, 0.13), Vector3(0.29 * s, 0.475, z), 0.015)
		k.use(Color("a8894a"), 0.4, 0.8)
		for dz: float in [-0.03, 0.03]:
			k.rod(Vector3(0.345 * s, 0.47, z + dz), Vector3(0.352 * s, 0.47, z + dz), 0.012, 8)
		k.use(CHROME, 0.2, 1.0)
		k.lathe([Vector2(0.52, 0.0), Vector2(0.52, 0.074), Vector2(0.532, 0.076), Vector2(0.534, 0.066)], Transform3D(Basis.IDENTITY, Vector3(0.29 * s, 0, z)), 22)
		k.lathe([Vector2(0.594, 0.066), Vector2(0.597, 0.076), Vector2(0.608, 0.074), Vector2(0.614, 0.05), Vector2(0.614, 0.0)], Transform3D(Basis.IDENTITY, Vector3(0.29 * s, 0, z)), 22)
		k.use(Color("a3271a"), 0.95, 0.0, 0.3)
		for i in 26:
			var a := i * TAU / 26
			k.box(Vector3(0.012, 0.062, 0.007), Vector3(0.29 * s + cos(a) * 0.066, 0.564, z + sin(a) * 0.066), 0.001, Basis(Vector3.UP, -a))
		# headers sweep back under the bumper into the collector
		k.use(Color("9c8a78"), 0.42, 0.85)
		for dz: float in [-0.105, 0.105]:
			k.pipe([Vector3(0.345 * s, 0.16, z + dz), Vector3(0.36 * s, 0.085, z + dz + 0.02), Vector3((0.32 + dz * 0.3) * s, 0.06 + dz * 0.25, z + 0.30), Vector3((0.05 + (0.03 if dz > 0 else 0.0)) * s, 0.10 + dz * 0.3, z + 0.40), Vector3(0.028 * s, 0.13 + dz * 0.25, z + 0.44)], 0.019, 0.09, 10)
	k.use(Color("7d6f66"), 0.4, 0.85)
	k.lathe([Vector2(0, 0.0), Vector2(0, 0.055), Vector2(0.05, 0.058), Vector2(0.11, 0.034), Vector2(0.18, 0.034), Vector2(0.21, 0.062), Vector2(0.52, 0.062), Vector2(0.55, 0.036), Vector2(0.62, 0.036), Vector2(0.62, 0.030), Vector2(0.50, 0.028)],
			Parts.along(Vector3(0.0, 0.13, z + 0.42), Vector3(0.0, 0.62, z + 0.60)), 20)
	# cooling: shroud with the fan, tin around the cylinders
	k.use(BLACK, 0.35, 0.3)
	k.box(Vector3(0.60, 0.16, 0.13), Vector3(0, 0.44, z - 0.20), 0.05)
	k.lathe([Vector2(-0.07, 0.0), Vector2(-0.07, 0.165), Vector2(-0.05, 0.185), Vector2(0.05, 0.185), Vector2(0.07, 0.17), Vector2(0.07, 0.125)], Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.56, z - 0.20)), 28)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0.20, 0.012, 0.38), Vector3(0.225 * s, 0.335, z), 0.004)
	# alternator on its stand, distributor, coil, leads
	k.use(ALU, 0.45, 0.85)
	k.rod(Vector3(0, 0.56, z - 0.13), Vector3(0, 0.56, z + 0.10), 0.066, 18)
	k.box(Vector3(0.10, 0.14, 0.10), Vector3(0, 0.43, z), 0.015)
	for i in 10:
		var a := i * TAU / 10
		k.box(Vector3(0.012, 0.03, 0.012), Vector3(cos(a) * 0.05, 0.56 + sin(a) * 0.05, z + 0.104), 0.002, Basis(Vector3.BACK, a))
	k.use(BLACK, 0.4)
	k.rod(Vector3(-0.09, 0.36, z + 0.12), Vector3(-0.10, 0.45, z + 0.13), 0.033, 14)
	k.rod(Vector3(0.10, 0.42, z + 0.13), Vector3(0.21, 0.42, z + 0.13), 0.026, 14)
	k.use(Color("d8a010"), 0.6)
	for s: float in [-1.0, 1.0]:
		for dz: float in [-0.105, 0.105]:
			k.pipe([Vector3(-0.10 + 0.015 * s, 0.45, z + 0.13 + dz * 0.1), Vector3(-0.09 + 0.07 * s, 0.50, z + 0.12), Vector3(0.20 * s, 0.375, z + dz * 0.6 + 0.03), Vector3(0.315 * s, 0.325, z + dz * 0.45)], 0.0045, 0.06, 6)
	k.use(CHROME, 0.2, 1.0)
	k.rod(Vector3(0.11, 0.34, z + 0.17), Vector3(0.13, 0.46, z + 0.19), 0.024, 14)       # oil filler
	k.node(_engine, _mat)
	# what turns: fan, both pulleys
	for spec in [[Vector3(0, 0.22, z + 0.235), 0.082, 1.0], [Vector3(0, 0.56, z + 0.135), 0.052, 1.58], [Vector3(0, 0.56, z - 0.135), 0.0, 1.58]]:
		var n := Node3D.new()
		n.position = spec[0]
		n.set_meta("ratio", spec[2])
		_engine.add_child(n)
		_pulleys.append(n)
		var w := Parts.new()
		var xf := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
		if spec[1] > 0.0:
			var r: float = spec[1]
			w.use(ALU, 0.3, 0.95)
			w.lathe([Vector2(-0.016, 0.02), Vector2(-0.016, r + 0.006), Vector2(-0.010, r + 0.006), Vector2(0.0, r - 0.012), Vector2(0.010, r + 0.006), Vector2(0.016, r + 0.006), Vector2(0.016, r - 0.012), Vector2(0.004, r * 0.7), Vector2(0.012, 0.02), Vector2(0.022, 0.016), Vector2(0.022, 0.0)], xf, 26)
			w.use(BLACK, 0.6)
			for i in 5:
				var a := i * TAU / 5
				w.rod(Vector3(cos(a) * r * 0.55, sin(a) * r * 0.55, 0.004), Vector3(cos(a) * r * 0.55, sin(a) * r * 0.55, 0.011), r * 0.15, 10)
		else:
			w.use(ALU, 0.4, 0.8)
			w.rod(Vector3(0, 0, -0.01), Vector3(0, 0, 0.02), 0.05, 14)
			for i in 14:
				var a := i * TAU / 14
				w.box(Vector3(0.075, 0.022, 0.003), Vector3(cos(a) * 0.082, sin(a) * 0.082, 0.0), 0.001, Basis(Vector3.BACK, a) * Basis(Vector3.RIGHT, 0.6))
		w.node(n, _mat)
	# the belt runs around both
	var belt := Parts.new()
	belt.use(BLACK, 0.8)
	var loop := []
	for i in 13:
		var a := PI + PI * i / 12.0
		loop.append(Vector3(cos(a) * 0.076, 0.22 + sin(a) * 0.076, 0))
	for i in 13:
		var a := PI * i / 12.0
		loop.append(Vector3(cos(a) * 0.046, 0.56 + sin(a) * 0.046, 0))
	loop.append(loop[0])
	for i in loop.size() - 1:
		var p: Vector3 = loop[i]
		var q: Vector3 = loop[i + 1]
		var out := Vector3((q - p).y, -(q - p).x, 0).normalized()
		var d := Vector3(0, 0, 0.006)
		belt.quad([p - d + out * 0.005, q - d + out * 0.005, q + d + out * 0.005, p + d + out * 0.005], [out, out, out, out])
		for e: float in [-1.0, 1.0]:
			var n := Vector3(0, 0, e)
			belt.quad([p + d * e, q + d * e, q + d * e + out * 0.005, p + d * e + out * 0.005], [n, n, n, n])
	var b := belt.node(_engine, _mat)
	b.position.z = z + 0.235
	# lower and upper pulley share one plane
	_pulleys[0].position.z = z + 0.235
	_pulleys[1].position.z = z + 0.235
	var shaft := Parts.new()
	shaft.use(CAST, 0.4, 0.8)
	shaft.rod(Vector3(0, 0.56, z + 0.09), Vector3(0, 0.56, z + 0.225), 0.012, 8)
	shaft.node(_engine, _mat)


## Driver on the left seat: leans from the hips, the arms reach for the steering wheel.
func _person() -> void:
	var root := _shell_node()
	_driver.position = Vector3(-0.20, 0.17, 0.26)
	root.add_child(_driver)
	var k := Parts.new()
	k.use(SUIT, 0.88, 0.0, 0.05)
	var rows := []
	for r in [[0.00, 0.150, 0.115, 0.00], [0.10, 0.145, 0.110, -0.005], [0.22, 0.160, 0.115, 0.005], [0.33, 0.180, 0.120, 0.02], [0.41, 0.178, 0.105, 0.035], [0.455, 0.120, 0.080, 0.045], [0.485, 0.062, 0.062, 0.045], [0.52, 0.055, 0.058, 0.04]]:
		var row := []
		for i in 21:
			var a := TAU * i / 20
			row.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.8) * r[1], r[0], r[3] + signf(sin(a)) * pow(absf(sin(a)), 0.8) * r[2]))
		rows.append(row)
	k.skin(rows)
	for s: float in [-1.0, 1.0]:
		k.ball(Transform3D(Basis().scaled(Vector3(0.068, 0.065, 0.068)), Vector3(0.175 * s, 0.395, 0.03)), 12, 8)
		k.use(TRIM, 0.85)
		k.box(Vector3(0.012, 0.18, 0.16), Vector3(0.168 * s, 0.20, 0.0), 0.005)
		k.use(Color("b3201a"), 0.75)       # shoulder belts
		k.pipe([Vector3(0.065 * s, 0.455, 0.12), Vector3(0.068 * s, 0.475, 0.03), Vector3(0.062 * s, 0.37, -0.108), Vector3(0.045 * s, 0.20, -0.122), Vector3(0.01 * s, 0.09, -0.125)], 0.014, 0.05, 6)
		k.pipe([Vector3(0.0, 0.08, -0.125), Vector3(0.13 * s, 0.05, -0.085), Vector3(0.165 * s, 0.02, 0.04)], 0.014, 0.04, 6)
		k.use(SUIT, 0.88, 0.0, 0.05)
	k.use(CHROME, 0.25, 0.95)
	k.rod(Vector3(0, 0.085, -0.120), Vector3(0, 0.085, -0.142), 0.026, 14)
	k.node(_driver, _mat)
	# helmet with a peak, chin guard and goggles
	var h := Parts.new()
	var head := Vector3(0, 0.62, 0.005)
	h.use(TRIM, 0.18, 0.0, -0.1)
	h.ball(Transform3D(Basis().scaled(Vector3(0.128, 0.140, 0.152)), head), 26, 16, -0.75, 1.0)
	h.use(PAINT, 0.18, 0.0, -0.1)
	for s: float in [-1.0, 1.0]:
		var stripe := []
		for i in 13:
			var a := lerpf(0.55, 2.9, i / 12.0)
			var row := []
			for w in [0.025, 0.06]:
				var x: float = w * s
				var e := sqrt(1.0 - pow(x / 0.1295, 2.0))
				row.append(head + Vector3(x, sin(a) * 0.1418 * e, -cos(a) * 0.1538 * e))
			stripe.append(row)
		h.skin(stripe)
	h.use(TRIM, 0.2)
	h.pipe([head + Vector3(-0.112, -0.055, -0.03), head + Vector3(-0.095, -0.085, -0.13), head + Vector3(0, -0.088, -0.195), head + Vector3(0.095, -0.085, -0.13), head + Vector3(0.112, -0.055, -0.03)], 0.030, 0.08, 10)
	h.use(BLACK, 0.5)
	h.box(Vector3(0.07, 0.022, 0.012), head + Vector3(0, -0.085, -0.212), 0.005)
	h.box(Vector3(0.212, 0.085, 0.09), head + Vector3(0, 0.005, -0.098), 0.03)
	h.use(Color("38506a"), 0.05, 0.85, -0.5)
	h.box(Vector3(0.165, 0.058, 0.05), head + Vector3(0, 0.005, -0.128), 0.022)
	h.use(PAINT, 0.25)
	h.box(Vector3(0.20, 0.010, 0.15), head + Vector3(0, 0.095, -0.175), 0.004, Basis(Vector3.RIGHT, 0.22))
	h.use(BLACK, 0.7)
	h.rod(Vector3(0, 0.50, 0.03), Vector3(0, 0.56, 0.02), 0.058, 14)
	_helmet = h.node(_driver, _mat)
	# legs stay on the pedals
	var legs := Parts.new()
	for s: float in [-1.0, 1.0]:
		legs.use(SUIT, 0.88, 0.0, 0.1)
		var hip := Vector3(-0.20 + 0.075 * s, 0.24, 0.20)
		var knee := Vector3(-0.21 + 0.10 * s, 0.37, -0.32)
		var foot := Vector3(-0.21 + 0.075 * s, 0.10, -0.82)
		legs.lathe([Vector2(-0.04, 0.0), Vector2(-0.03, 0.05), Vector2(0.0, 0.082), Vector2(0.25, 0.074), Vector2(0.50, 0.058), Vector2(0.56, 0.045), Vector2(0.585, 0.0)], Parts.along(hip, knee), 14, true)
		legs.lathe([Vector2(-0.04, 0.0), Vector2(-0.03, 0.045), Vector2(0.0, 0.058), Vector2(0.14, 0.060), Vector2(0.42, 0.042), Vector2(0.55, 0.042), Vector2(0.55, 0.0)], Parts.along(knee, foot), 14, true)
		legs.use(BLACK, 0.7)
		legs.box(Vector3(0.085, 0.085, 0.12), foot + Vector3(0, -0.02, 0.0), 0.03)
		legs.box(Vector3(0.09, 0.055, 0.21), foot + Vector3(0, 0.0, -0.12), 0.022, Basis(Vector3.RIGHT, 0.75))
	legs.node(root, _mat)
	for s: float in [-1.0, 1.0]:
		var arm := []
		for spec in [[0.056, 0.046], [0.045, 0.032]]:
			var l := Parts.new()
			l.use(SUIT, 0.88, 0.0, 0.05)
			l.lathe([Vector2(-0.06, 0.0), Vector2(-0.04, spec[0] * 0.75), Vector2(0.0, spec[0]), Vector2(0.4, spec[0] * 0.98), Vector2(1.0, spec[1]), Vector2(1.05, spec[1] * 0.7), Vector2(1.07, 0.0)], Transform3D.IDENTITY, 12, true)
			arm.append(l.node(root, _mat))
		var g := Parts.new()
		g.use(BLACK, 0.75)
		g.ball(Transform3D(Basis().scaled(Vector3(0.036, 0.042, 0.048)), Vector3.ZERO), 12, 8)
		for i in 4:
			g.ball(Transform3D(Basis().scaled(Vector3(0.026, 0.011, 0.013)), Vector3(-0.004 * s, 0.018, -0.028 + i * 0.019)), 8, 6)
		g.use(PAINT, 0.7)
		g.rod(Vector3(0, -0.02, 0), Vector3(0, -0.075, 0), 0.036, 12)
		arm.append(g.node(root, _mat))
		_arms.append(arm)


## Unit parts along y that _stretch() pulls between two points.
func _unit(what: String) -> ArrayMesh:
	if _units.has(what):
		return _units[what]
	var k := Parts.new()
	match what:
		"arm":
			k.use(PAINT, 0.35)
			k.pipe([Vector3.ZERO, Vector3.UP], 0.019, 0.0, 10)
		"thin":
			k.use(CHROME, 0.3, 0.95)
			k.pipe([Vector3.ZERO, Vector3.UP], 0.011, 0.0, 8)
		"shaft":
			k.use(CAST, 0.4, 0.9, 0.2)
			k.pipe([Vector3.ZERO, Vector3.UP], 0.016, 0.0, 10)
			k.use(BLACK, 0.7, 0.0, 0.2)
			for e: float in [0.0, 1.0]:       # rubber boots over the joints
				var p := []
				for i in 9:
					var t := i / 8.0
					p.append(Vector2(absf(e - 0.26 * t), lerpf(0.058, 0.022, t) + (0.006 if i % 2 == 0 else -0.003)))
				k.lathe(p if e == 0.0 else p.map(func(q): return q), Transform3D.IDENTITY, 14)
		"shock":
			k.use(ALU, 0.3, 0.9)
			k.pipe([Vector3.ZERO, Vector3.UP], 0.031, 0.0, 14)
			k.use(PAINT, 0.4)
			k.lathe([Vector2(0.0, 0.03), Vector2(0.0, 0.052), Vector2(0.06, 0.054), Vector2(0.08, 0.032)], Transform3D.IDENTITY, 16)
			k.use(BLACK, 0.4, 0.5)
			k.pipe([Vector3(0.0, 0.10, 0.062), Vector3(0.0, 0.92, 0.062)], 0.024, 0.0, 12)       # reservoir
			for y: float in [0.25, 0.75]:
				k.box(Vector3(0.05, 0.05, 0.09), Vector3(0, y, 0.035), 0.008)
		"rod":
			k.use(CHROME, 0.12, 1.0, -0.2)
			k.pipe([Vector3.ZERO, Vector3.UP], 0.013, 0.0, 10)
		"spring":
			k.use(SPRING, 0.4)
			k.coil(0.050, 0.0075, 8.0, 0.34)
	_units[what] = k.mesh(_mat)
	return _units[what]


func _link(what: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = _unit(what)
	add_child(n)
	return n


static func _stretch(n: Node3D, a: Vector3, b: Vector3) -> void:
	var t := Parts.along(a, b)
	t.basis.y *= a.distance_to(b)
	n.transform = t


func _wheel(i: int) -> void:
	var front := i < 2
	var side := 1.0 if i % 2 == 1 else -1.0
	var hub := Node3D.new()
	add_child(hub)
	var spin := Node3D.new()
	hub.add_child(spin)
	var name_ := "wheel_front" if front else "wheel_rear"
	if not _units.has(name_):
		_units[name_] = _tyre_and_rim(sim.radius[i], 0.20 if front else 0.34, front).mesh(_mat)
	var m := MeshInstance3D.new()
	m.mesh = _units[name_]
	m.rotation.y = 0.0 if side > 0.0 else PI       # the good side looks out
	spin.add_child(m)
	# upright and caliper do not turn with the wheel
	var k := Parts.new()
	var w := 0.20 if front else 0.34
	var inner := -side * (w * 0.5 + 0.02)
	k.use(CAST, 0.45, 0.85)
	k.rod(Vector3(inner - side * 0.05, 0, 0), Vector3(inner + side * 0.05, 0, 0), 0.05, 16)
	k.box(Vector3(0.05, 0.24, 0.06), Vector3(inner - side * 0.02, 0.02, 0), 0.015)
	k.use(PAINT, 0.3)
	k.box(Vector3(0.06, 0.11, 0.06), Vector3(inner + side * 0.005, 0.03, 0.115), 0.012)
	k.use(BLACK, 0.6)
	k.pipe([Vector3(inner, 0.09, 0.12), Vector3(inner - side * 0.10, 0.17, 0.08), Vector3(inner - side * 0.22, 0.13, 0.03)], 0.005, 0.06, 6)
	k.node(hub, _mat)
	_hubs.append(hub)
	_spinners.append(spin)
	var links := {}
	for what in ["low_f:arm", "low_r:arm", "up_f:arm", "up_r:arm", "rod:rod", "shock:shock", "spring:spring", "drive:shaft", "tie:thin"]:
		links[what.get_slice(":", 0)] = _link(what.get_slice(":", 1))
	links["tie"].visible = front
	_links.append(links)


## Tyre with sidewall ribs and tread blocks on a beadlock rim. x points out of the car.
func _tyre_and_rim(r: float, w: float, front: bool) -> Parts:
	var k := Parts.new()
	var xf := Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3.ZERO)      # y of the profile runs along x
	var h := w * 0.5
	var rim := r * 0.56
	var base := r - 0.022
	k.use(RUBBER, 0.9, 0.0, 0.25)
	var half := [Vector2(h * 0.70, rim - 0.012), Vector2(h * 0.86, rim + 0.004), Vector2(h * 0.95, rim + 0.030), Vector2(h * 1.02, lerpf(rim, base, 0.42)), Vector2(h * 1.03, lerpf(rim, base, 0.47)), Vector2(h * 1.02, lerpf(rim, base, 0.52)),
			Vector2(h * 0.99, lerpf(rim, base, 0.72)), Vector2(h * 0.90, lerpf(rim, base, 0.91)), Vector2(h * 0.72, base - 0.004), Vector2(h * 0.35, base)]
	var profile := []
	for p in half:
		profile.append(Vector2(-p.x, p.y))
	for j in range(half.size() - 1, -1, -1):
		profile.append(half[j])
	k.lathe(profile, xf, 40, true)
	k.use(RUBBER.lightened(0.03), 0.92, 0.0, 0.45)
	var around := 20 if front else 22
	var rows := [-0.62, 0.0, 0.62] if front else [-0.74, -0.27, 0.27, 0.74]
	for a in around:
		for j in rows.size():
			var x: float = rows[j] * h
			var t := (a + (0.5 if j % 2 == 0 else 0.0)) * TAU / around
			var edge := absf(rows[j]) > 0.5
			var long := r * TAU / around * (0.52 if edge else 0.62)
			var out := Vector3(0, cos(t), sin(t))
			var turn := Basis(Vector3.RIGHT, t) * Basis(Vector3.UP, 0.32 * signf(rows[j] + 0.01) if not edge else 0.10 * signf(rows[j]))
			k.box(Vector3(h * (0.40 if edge else (0.50 if front else 0.42)), 0.034, long), Vector3(x, 0, 0) + out * (r - 0.017 - (0.006 if edge else 0.0)), 0.006, turn)
		# shoulder lugs run down the sidewall
		for s: float in [-1.0, 1.0]:
			var t := (a + 0.5) * TAU / around
			k.box(Vector3(0.014, 0.05, r * TAU / around * 0.42), Vector3(s * h * 0.955, 0, 0) + Vector3(0, cos(t), sin(t)) * lerpf(rim, base, 0.84), 0.004, Basis(Vector3.RIGHT, t))
	# rim: barrel, beadlock ring with bolts, six double spokes
	k.use(ALU, 0.30, 0.9, 0.05)
	k.lathe([Vector2(-h * 0.92, rim + 0.012), Vector2(-h * 0.94, rim - 0.004), Vector2(-h * 0.80, rim - 0.016), Vector2(-h * 0.4, rim - 0.045), Vector2(h * 0.5, rim - 0.045), Vector2(h * 0.86, rim - 0.018)], xf, 34)
	k.use(BLACK, 0.35, 0.5, 0.05)
	k.lathe([Vector2(h * 0.84, rim - 0.030), Vector2(h * 0.97, rim - 0.030), Vector2(h * 1.00, rim - 0.022), Vector2(h * 1.00, rim + 0.010), Vector2(h * 0.95, rim + 0.016)], xf, 34)
	k.use(CHROME, 0.25, 1.0)
	for a in 20:
		var t := a * TAU / 20
		var at := Vector3(h, cos(t) * (rim - 0.006), sin(t) * (rim - 0.006))
		k.rod(at - Vector3(0.004, 0, 0), at + Vector3(0.006, 0, 0), 0.0065, 6)
	k.use(ALU, 0.28, 0.9, 0.05)
	var face := h * 0.62
	for a in 6:
		for e: float in [-1.0, 1.0]:
			var t := a * TAU / 6 + e * 0.14
			var from := Vector3(face, cos(t) * 0.045, sin(t) * 0.045)
			var to := Vector3(h * 0.80, cos(t + e * 0.05) * (rim - 0.030), sin(t + e * 0.05) * (rim - 0.030))
			var b := Parts.along(from, to)
			k.box(Vector3(0.020, from.distance_to(to), 0.026), (from + to) * 0.5, 0.006, b.basis)
	k.lathe([Vector2(-h * 0.2, 0.062), Vector2(face - 0.01, 0.066), Vector2(face + 0.010, 0.058), Vector2(face + 0.014, 0.034), Vector2(face + 0.034, 0.030), Vector2(face + 0.040, 0.022), Vector2(face + 0.040, 0.0)], xf, 22)
	k.use(CHROME, 0.2, 1.0)
	for a in 5:
		var t := a * TAU / 5
		var at := Vector3(face + 0.008, cos(t) * 0.046, sin(t) * 0.046)
		k.rod(at, at + Vector3(0.018, 0, 0), 0.0085, 6)
	# brake disc inside
	k.use(Color("a5a19b"), 0.28, 0.95, -0.1)
	k.lathe([Vector2(-h * 0.92, 0.055), Vector2(-h * 0.92, 0.140), Vector2(-h * 0.92 + 0.012, 0.140), Vector2(-h * 0.92 + 0.012, 0.055)], xf, 30)
	k.use(PAINT, 0.4)
	k.rod(Vector3(h * 0.86, 0, rim - 0.045), Vector3(h * 0.86 + 0.02, 0, rim - 0.045), 0.005, 6)       # valve
	return k


func snap() -> void:
	remember()
	draw(1.0)


## Call before every physics tick.
func remember() -> void:
	_prev_pos = sim.pos
	_prev_rot = sim.rot
	_prev_loose = sim.loose
	for i in 4:
		_prev_ext[i] = sim.ext[i]


func rebase(dx: float, dz: float) -> void:
	_prev_pos -= Vector3(dx, 0, dz)


## f = position between the previous tick (0) and the current one (1).
func draw(f: float) -> void:
	transform = Transform3D(Basis(_prev_rot.slerp(sim.rot, f)), _prev_pos.lerp(sim.pos, f))
	_shell.position = Vector3(0, _floor0 - sim.p.cg_above_floor, _a0 - sim.p.a())
	# the driver is thrown about in the belts, the whip bends much further
	var l := _prev_loose.lerp(sim.loose, f)
	_driver.rotation = Vector3(l.z * 2.6, 0, -l.x * 2.6)
	_driver.position.y = 0.17 + clampf(l.y, -0.05, 0.08)
	_flag.rotation = Vector3(l.z * 4.5, 0, -l.x * 4.5)
	_wheel_node.basis = Basis(Vector3.RIGHT, PI / 2 - 0.32) * Basis(Vector3.UP, -sim.steer * 2.6)
	_reach()
	_brake_mat.set_shader_parameter("lit", Vector3(6.0, 0.5, 0.25) if sim.brake > 0.05 else Vector3(0.25, 0.01, 0.005))
	var y0 := _y0()
	var drive := y0 + 0.22
	for i in 4:
		var local := sim.hub_local(i)
		local.y += sim.ext[i] - lerpf(_prev_ext[i], sim.ext[i], f)
		_hubs[i].position = local
		_hubs[i].rotation.y = -sim.steer if i < 2 else 0.0
		_spinners[i].rotation.x = -sim.spin_angle[i]
		var side := 1.0 if i % 2 == 1 else -1.0
		var n: Dictionary = _links[i]
		var inner := local - Vector3(side * (0.13 if i < 2 else 0.20), 0, 0)
		var low := inner + Vector3(0, -0.09, 0)
		var high := inner + Vector3(0, 0.12, 0)
		_stretch(n.low_f, Vector3(side * 0.33, y0 + 0.02, local.z - 0.26), low)
		_stretch(n.low_r, Vector3(side * 0.33, y0 + 0.02, local.z + 0.20), low)
		_stretch(n.up_f, Vector3(side * 0.34, y0 + 0.25, local.z - 0.16), high)
		_stretch(n.up_r, Vector3(side * 0.34, y0 + 0.25, local.z + 0.14), high)
		# coil-over from the lower arm to the tower
		var foot := low.lerp(Vector3(side * 0.33, y0 + 0.02, local.z), 0.18) + Vector3(0, 0.02, 0)
		var top := Vector3(side * 0.37, y0 + 0.62, local.z)
		var dir := (top - foot).normalized()
		_stretch(n.rod, foot, top)
		_stretch(n.shock, top, top - dir * 0.24)
		_stretch(n.spring, foot + dir * 0.05, top - dir * 0.04)
		n.drive.visible = i > 1 or sim.p.drivetrain != "RWD"
		_stretch(n.drive, Vector3(side * 0.17, drive if i > 1 else y0 + 0.14, local.z), inner)
		if i < 2:
			var arm := Vector3(0, 0.0, 0.11).rotated(Vector3.UP, -sim.steer)
			_stretch(n.tie, Vector3(side * 0.20 + sim.steer * 0.10, y0 + 0.14, local.z + 0.12), inner + arm)
	to_car = Transform3D(Basis.IDENTITY, Vector3(0, -y0, 0)) * transform.affine_inverse()
	_mat.set_shader_parameter("to_car", to_car)
	_brake_mat.set_shader_parameter("to_car", to_car)


## Both hands on the wheel, elbows out and down. They let go and grab again past half a turn.
func _reach() -> void:
	for a in 2:
		var s := -1.0 if a == 0 else 1.0
		var turned := clampf(sim.steer * 2.6, -1.3, 1.3)
		var at := (PI if s < 0.0 else 0.0) + 0.25 * s - turned
		var rim := Vector3(cos(at), 0.0, sin(at)) * 0.155
		var hand := _wheel_node.position + Basis(Vector3.RIGHT, PI / 2 - 0.32) * (rim + Vector3(0, 0.012, 0))
		var shoulder := _driver.transform * Vector3(0.175 * s, 0.395, 0.03)
		var gap := hand.distance_to(shoulder)
		var bone := maxf(0.33, gap * 0.505)
		var bend := sqrt(maxf(bone * bone - gap * gap * 0.25, 0.0))
		var dir := (hand - shoulder).normalized()
		var hang := Vector3(0.55 * s, -1.0, 0.0)
		hang = (hang - dir * hang.dot(dir)).normalized()
		var elbow := (hand + shoulder) * 0.5 + hang * bend
		_stretch(_arms[a][0], shoulder, elbow)
		_stretch(_arms[a][1], elbow, hand)
		_arms[a][2].transform = Transform3D(Parts.along(elbow, hand).basis, hand)


## Seen from the driver's eyes the helmet is only a shadow.
func from_inside(on: bool) -> void:
	_helmet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Every frame: engine at work, dust settling. dt in s.
func live(dt: float) -> void:
	_turn = fmod(_turn + minf(sim.rpm / 60.0 * TAU, 40.0) * dt, TAU * 50.0)
	for p in _pulleys:
		p.rotation.z = -_turn * float(p.get_meta("ratio"))
	var shake := 0.0012 * clampf(1.6 - sim.rpm / 3500.0, 0.25, 1.0)
	_engine.position = Vector3(sin(_turn * 7.1), cos(_turn * 9.3), 0) * shake
	_engine.rotation.z = -sim.throttle * 0.012
	var up := 0.0
	var seen := Color(0, 0, 0)
	var touching := 0
	for i in 4:
		if not sim.grounded(i):
			continue
		var s := sim.surfaces[i]
		touching += 1
		seen += s.color
		up += s.dust * clampf(sim.speed() / 22.0 + absf(sim.slip_speed[i]) / 12.0, 0.0, 1.6) * 0.25
	if touching > 0:
		seen = seen / touching
		if up > 0.05:
			var c := seen.lerp(Color(0.62, 0.52, 0.40), 0.25) * 0.80
			_dust_color = _dust_color.lerp(c, 1.0 - exp(-dt * up * 0.10))
		dust += (1.0 - dust) * up * dt * 0.030
		if up < 0.05 and sim.speed() > 14.0:       # clean tarmac: the wind takes the loose part
			dust = move_toward(dust, minf(dust, 0.30), dt * 0.012)
	if sim.landing > 2.0:
		dust = minf(dust + sim.landing * 0.001, 1.0)
	for m in [_mat, _brake_mat]:
		m.set_shader_parameter("dust", dust)
		m.set_shader_parameter("dust_color", Vector3(_dust_color.r, _dust_color.g, _dust_color.b))
