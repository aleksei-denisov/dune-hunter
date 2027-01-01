class_name BuggyView
extends Node3D
## The buggy: a two-seat sand rail with an air-cooled flat four behind the axle.
## Wheels, arms, shocks and drive shafts follow the simulated hubs, the driver holds
## the wheel and is thrown about in the belts, belts and pulleys turn with the engine,
## and dust of the colour of the ground settles on everything.

const WHEEL_TILT := 0.55      # rad, the steering wheel lies back by this
const PAINT := Color("c4301c")
const TRIM := Color("e8e4da")
const BLACK := Color("1b1b1d")
const RUBBER := Color("222120")
const ALU := Color("c3c6c8")
const CAST := Color("8d8f90")
const CHROME := Color("e6e8ea")
const SPRING := Color("e9b41c")
const CLOTH := Color("2b2b2f")

var sim: BuggySim
var dust := float(OS.get_environment("DH_DUST"))      # 0 .. 1 on the paintwork
var to_car := Transform3D.IDENTITY     # world to the buggy, y = 0 at its belly
var _dust_color := Color(0.5, 0.35, 0.2)
var crust := float(OS.get_environment("DH_MUD"))     # 0 .. 1, mud or snow packed on everything
var crust_color := Color(0.16, 0.085, 0.045)
var _crust_wet := 1.0
signal washed
const WASH := 12.0            # s from the roof to the wheels
var washing := -1.0           # 0 .. 1 while the hose is on it
var _soaked := 0.0
var _hurry := false
var washer: Washer
var _hubs: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _links: Array = []        # per wheel, see _wheel
var _shell := Node3D.new()    # frame, engine, seats
var driver: Driver
var grain: Texture2D
var gauges: Gauges
var clods: Clods
var on_show := false                   # on the proving ground of the setup: it stays as clean as it is
var _beams: Array[Light3D] = []        # headlights, light bar, tail light, glow of the instruments
var _burn := 0.0                       # 0 .. 1, the lamps take a moment
var _flag := Node3D.new()
var harm := Damage.new(Damage.OFF)     # of the player's own buggy, also while a copy of it is on the proving ground
var wreck: Wreck
signal mended
signal struck(kind: int)               # a sound of the repair: 0 = nut runner, 1 = hammer
var mending := -1.0                    # s since the repair began
var _jobs: Array[String] = []
var _job := 0
var _job_t := 0.0
var _was_t := 0.0
var _stands: Array[Node3D] = []         # what it stands on meanwhile: [foot, post] four times
var _lift := 0.0                       # 0 .. 1, up on the jack
var _straight := 0.0                   # 0 .. 1, how far the dents are beaten out
var _parts := {}                       # name -> [nodes that come off together]
var _homes := {}                       # node -> its place on the buggy
var _off := {}                         # parts that are off now
var _feet := PackedInt32Array([0, 0, 0, 0])
var _tyres: Array[MeshInstance3D] = []
var _rims: Array[MeshInstance3D] = []
var _known := -1                       # Damage.serial when it was last drawn
var _lever := Node3D.new()           # shifter
var _cutters: Array[Node3D] = []     # cutting brakes
var _pedals: Array[Node3D] = []
var _wheel_node := Node3D.new()      # steering wheel
var _pulleys: Array[Node3D] = []
var _engine := Node3D.new()
var _a0 := 1.0                # centre of gravity when the shell was built
var _floor0 := 0.2
var _turn := 0.0
var _prev_loose := Vector3.ZERO
var _mat := ShaderMaterial.new()
var _brake_mat: ShaderMaterial
var _ground := Color(0.5, 0.38, 0.25)   # colour of the ground around, slowly
var _sunny := 1.0                       # 0 = the buggy stands in the shade of a hill
var _look_up := 0.0                     # s until that is checked again
var _in_sun := true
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
	grain = tex
	_mat.set_shader_parameter("grain", tex)
	_mat.set_shader_parameter("to_sun", Look.to_sun)
	var hide := NoiseTexture2D.new()          # leather: small cells with furrows between them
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
	_mat.set_shader_parameter("hide", hide)
	_brake_mat = _mat.duplicate()
	add_child(_shell)
	_a0 = sim.p.a()
	_floor0 = sim.p.cg_above_floor
	_frame()
	_cockpit()
	_motor()
	_person()
	clods = Clods.new(sim, _shell, _y0(), range(4).map(func(i): return sim.hub_local(i)), grain)
	_shell.add_child(clods)
	clods.throw_on(dust, _dust_color.darkened(0.3))
	for i in 4:
		_wheel(i)
	wreck = Wreck.new(sim)
	add_child(wreck)
	_jacks()
	washer = Washer.new(grain)       # from the start, so that its shaders are ready when it is wanted
	add_child(washer)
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
	var hoop := Parts.new()
	hoop.use(BLACK, 0.45, 0.2)
	hoop.pipe([Vector3(-0.24, 0.02, nose + 0.05), Vector3(-0.24, 0.05, nose - 0.13), Vector3(-0.17, 0.24, nose - 0.16), Vector3(0.17, 0.24, nose - 0.16), Vector3(0.24, 0.05, nose - 0.13), Vector3(0.24, 0.02, nose + 0.05)], 0.019, 0.07)
	hoop.pipe([Vector3(-0.235, 0.07, nose - 0.13), Vector3(0.235, 0.07, nose - 0.13)], 0.015, 0.0, 8)
	_part("bumper", hoop.split(0.15).node(root, _mat))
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
	_lamps(root, k, nose, tail)
	k.split(0.16).node(root, _mat).set_instance_shader_parameter("bends", 1.0)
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
	_part("flag", f.node(_flag, _mat), false)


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


## A part that can come off. Several nodes may go under one name.
func _part(name_: String, node: MeshInstance3D, with_frame := true) -> void:
	if not _parts.has(name_):
		_parts[name_] = []
	_parts[name_].append(node)
	_homes[node] = node.position
	if with_frame and node.material_override == null and not (node.mesh is TextMesh):
		node.set_instance_shader_parameter("bends", 1.0)


func _lamps(root: Node3D, frame: Parts, nose: float, tail: float) -> void:
	for s: float in [-1.0, 1.0]:
		var k := Parts.new()
		var at := Vector3(0.27 * s, 0.66, nose + 0.24)
		k.use(BLACK, 0.5, 0.3)
		k.lathe([Vector2(0.10, 0.0), Vector2(0.10, 0.03), Vector2(0.05, 0.075), Vector2(-0.01, 0.092), Vector2(-0.02, 0.092), Vector2(-0.02, 0.082)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 22)
		k.rod(at + Vector3(0, -0.08, 0.03), at + Vector3(0.04 * s, -0.10, 0.10), 0.012, 8)
		k.use(Color("dfe6ea"), 0.08, 0.6, -0.6, 1.0)
		k.lathe([Vector2(-0.018, 0.083), Vector2(-0.030, 0.055), Vector2(-0.034, 0.0)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 22, true)
		_part("lamp_l" if s < 0.0 else "lamp_r", k.node(root, _mat))
	# light bar on the roof
	var k := Parts.new()
	k.use(BLACK, 0.4, 0.4)
	k.box(Vector3(0.66, 0.065, 0.06), Vector3(0, 1.215, -0.14), 0.012)
	for i in 5:
		k.box(Vector3(0.62, 0.05, 0.004), Vector3(0, 1.215, -0.105 + i * 0.008), 0.001)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0.012, 0.09, 0.05), Vector3(0.34 * s, 1.195, -0.13), 0.003)
	k.use(Color("e4ecef"), 0.08, 0.7, -0.6, 0.7)
	for i in 10:
		k.box(Vector3(0.054, 0.048, 0.008), Vector3(-0.27 + i * 0.06, 1.215, -0.171), 0.006)
	_part("bar", k.split(0.15).node(root, _mat))
	k = frame
	var rear := Parts.new()
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.34 * s, 0.50, tail + 0.02)
		k.use(BLACK, 0.5)
		k.lathe([Vector2(-0.04, 0.0), Vector2(-0.04, 0.035), Vector2(0.0, 0.048), Vector2(0.012, 0.048)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 16)
		rear.use(Color("7a100c"), 0.12, 0.0, -0.5, 1.0)
		rear.lathe([Vector2(0.008, 0.044), Vector2(0.020, 0.038), Vector2(0.024, 0.0)], Transform3D(Basis(Vector3.RIGHT, PI / 2), at), 16, true)
	var n := rear.node(_shell, _brake_mat)
	n.position.y = _y0()
	# the light itself: two lamps close together throw one beam, the bar on the roof lights the sides
	var far := _spot(Vector3(0, _y0() + 0.66, nose + 0.10), -0.040, 120.0, 21.0, Color(1.0, 0.93, 0.80))
	far.shadow_enabled = true
	far.shadow_bias = 0.06
	far.spot_angle_attenuation = 0.55
	var wide := _spot(Vector3(0, _y0() + 1.15, nose + 0.05), -0.20, 42.0, 58.0, Color(0.93, 0.96, 1.0))
	wide.spot_angle_attenuation = 0.8
	var red := OmniLight3D.new()
	red.light_color = Color(1.0, 0.10, 0.04)
	red.omni_range = 5.0
	red.position = Vector3(0, _y0() + 0.50, tail + 0.30)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.42)
	glow.omni_range = 1.1
	glow.position = Vector3(-0.05, _y0() + 0.62, -0.52)
	for l in [red, glow]:
		l.light_specular = 0.2
		_shell.add_child(l)
		_beams.append(l)
	for l in _beams:
		l.hide()


func _spot(at: Vector3, down: float, reach: float, angle: float, color: Color) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.position = at
	l.rotation.x = down
	l.spot_range = reach
	l.spot_angle = angle
	l.spot_attenuation = 0.9
	l.light_color = color
	l.light_specular = 0.6
	_shell.add_child(l)
	_beams.append(l)
	return l


## Every frame: the lamps go on and off, and the dash glows with them.
func _light_up(dt: float) -> void:
	var on := Look.lamps_on()
	_burn = move_toward(_burn, 1.0 if on else 0.0, dt * 5.0)
	var stop := sim.brake > 0.05
	var left := 0.0 if _off.has("lamp_l") else 1.0
	var right := 0.0 if _off.has("lamp_r") else 1.0
	_beams[0].light_energy = 75.0 * _burn * (left + right)
	_beams[0].position.x = 0.27 * (right - left)
	_beams[1].light_energy = 0.0 if _off.has("bar") else 11.0 * _burn
	_beams[2].light_energy = (0.30 if stop else 0.035) * _burn
	_beams[3].light_energy = 0.09 * _burn * (1.0 - Look.level)
	for l in _beams:
		l.visible = l.light_energy > 0.001
	_mat.set_shader_parameter("lit", Vector3(7.0, 6.5, 5.6) * _burn)
	_mat.set_shader_parameter("to_sun", Look.to_sun)
	_brake_mat.set_shader_parameter("lit", Vector3(6.0, 0.5, 0.25) if stop else Vector3(0.25, 0.01, 0.005).lerp(Vector3(1.8, 0.08, 0.03), _burn))


## The ground throws light back in its own colour: on sand warm, on snow bright, in the shade of
## a hill hardly any.
func _bounce(dt: float) -> void:
	var seen := Color(0, 0, 0)
	var touching := 0
	for i in 4:
		if sim.grounded(i):
			seen += sim.surfaces[i].color
			touching += 1
	if touching > 0:
		seen = (seen / touching) * (1.0 - 0.35 * Look.wet)
		_ground = _ground.lerp(seen, 1.0 - exp(-dt * 3.0))
	_look_up -= dt
	if _look_up <= 0.0:
		_look_up = 0.15
		_in_sun = _sees_sun()
	_sunny = move_toward(_sunny, float(_in_sun), dt * 3.0)
	var g := Vector3(_ground.r, _ground.g, _ground.b)
	var sun := Look.beam * maxf(Look.to_sun.y, 0.0) * _sunny
	var sky := Look.dome
	for m in [_mat, _brake_mat]:
		m.set_shader_parameter("ground_sun", g * Vector3(sun.r, sun.g, sun.b))
		m.set_shader_parameter("ground_sky", g * Vector3(sky.r, sky.g, sky.b))


func _sees_sun() -> bool:
	var to := Look.to_sun
	if to.y < 0.01:
		return false
	var d := 6.0
	while d < 400.0:
		var h := sim.pos.y + 1.0 + to.y * d
		if sim.ground.height(sim.world_x() + to.x * d, sim.world_z() + to.z * d) > h:
			return false
		d *= 1.45
	return true


## [where the headlights are, which way they shine, how bright 0 .. 1], for rain and dust.
func beam() -> Array:
	var at := _beams[0].global_transform
	return [at.origin, -at.basis.z, _burn]


func _numbers(root: Node3D) -> void:
	for s: float in [-1.0, 1.0]:
		var plate := Parts.new()
		plate.use(TRIM, 0.45)
		plate.box(Vector3(0.008, 0.22, 0.26), Vector3(0.455 * s, 0.63, 0.40), 0.003)
		plate.pipe([Vector3(0.445 * s, 0.52, 0.32), Vector3(0.42 * s, 0.44, 0.32)], 0.006, 0.0, 6)
		plate.pipe([Vector3(0.445 * s, 0.52, 0.48), Vector3(0.42 * s, 0.44, 0.48)], 0.006, 0.0, 6)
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
		n.position = Vector3(0.4605 * s, 0.63, 0.40)
		n.rotation.y = PI / 2 * s
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(n)
		var side := "plate_l" if s < 0.0 else "plate_r"
		_part(side, plate.node(root, _mat))
		_part(side, n)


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
	gauges = Gauges.new(sim)
	gauges.black_paint = _mat
	root.add_child(gauges)
	for i in 5:
		var at: Vector3 = Gauges.AT[i]
		var r: float = Gauges.R[i]
		var xf := Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.25), at)
		var ring := k if i != 2 else Parts.new()
		ring.use(BLACK, 0.35, 0.3)
		ring.lathe([Vector2(-0.010, r * 1.10), Vector2(0.016, r * 1.10), Vector2(0.020, r * 1.05), Vector2(0.018, r * 0.97), Vector2(0.006, r * 0.95)], xf, 32)
		if i == 2:
			gauges.turbo_case = ring.node(root, _mat)
	# switches
	for i in 4:
		var x := 0.215 + i * 0.030
		k.use(ALU, 0.35, 0.9)
		k.rod(Vector3(x, 0.470, -0.705), Vector3(x, 0.4735, -0.688), 0.008, 12)
		k.pipe([Vector3(x, 0.4735, -0.688), Vector3(x, 0.4735 + (0.012 if i != 2 else -0.004), -0.668)], 0.0032, 0.0, 8)
	# screws, a grab handle under the edge and the loom behind
	k.use(CHROME, 0.3, 0.9)
	for x: float in [-0.345, 0.345]:
		for y: float in [-0.065, 0.065]:
			k.rod(Vector3(x, 0.50 + y, -0.72 + y * -0.25 + 0.024), Vector3(x, 0.50 + y + 0.001, -0.72 + y * -0.25 + 0.029), 0.006, 6)
	k.use(BLACK, 0.7)
	k.pipe([Vector3(-0.30, 0.45, -0.75), Vector3(-0.10, 0.40, -0.77), Vector3(0.06, 0.30, -0.80), Vector3(0.06, 0.02, -0.70)], 0.010, 0.08, 8)
	k.pipe([Vector3(0.28, 0.45, -0.75), Vector3(0.12, 0.42, -0.77), Vector3(0.07, 0.30, -0.80), Vector3(0.07, 0.02, -0.72)], 0.007, 0.08, 8)
	# shifter with its gate and boot, cutting brakes, grab bar, pedals: the moving ones are nodes
	k.use(ALU, 0.45, 0.8)
	k.box(Vector3(0.12, 0.012, 0.15), Vector3(-0.005, 0.012, -0.12), 0.004)
	k.box(Vector3(0.10, 0.05, 0.09), Vector3(0.06, 0.01, 0.10), 0.008)
	k.use(CHROME, 0.25, 0.95)
	k.pipe([Vector3(0.08, 0.60, -0.68), Vector3(0.08, 0.66, -0.56), Vector3(0.32, 0.66, -0.56), Vector3(0.32, 0.60, -0.68)], 0.012, 0.05, 8)
	_lever.position = Vector3(0.0, 0.0, -0.12)
	root.add_child(_lever)
	var m := Parts.new()
	m.use(CHROME, 0.25, 0.95)
	m.pipe([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.18, 0.02), Vector3(-0.02, 0.36, -0.04)], 0.008, 0.05, 12)
	m.use(BLACK, 0.8)
	m.lathe([Vector2(0.015, 0.052), Vector2(0.030, 0.050), Vector2(0.036, 0.038), Vector2(0.046, 0.040), Vector2(0.052, 0.028), Vector2(0.062, 0.030), Vector2(0.070, 0.016), Vector2(0.090, 0.010)], Transform3D.IDENTITY, 20)
	m.use(BLACK, 0.25)
	m.ball(Transform3D(Basis().scaled(Vector3.ONE * 0.026), Vector3(-0.02, 0.375, -0.043)), 20, 14)
	m.node(_lever, _mat)
	for s: float in [-1.0, 1.0]:
		var cut := Node3D.new()
		cut.position = Vector3(0.03 * s + 0.06, 0.02, 0.10)
		root.add_child(cut)
		m = Parts.new()
		m.use(CHROME, 0.25, 0.95)
		m.pipe([Vector3.ZERO, Vector3(0, 0.29, -0.12)], 0.007, 0.0, 10)
		m.use(BLACK, 0.7)
		m.rod(Vector3(0, 0.20, -0.083), Vector3(0, 0.31, -0.128), 0.013, 14)
		m.node(cut, _mat)
		_cutters.append(cut)
	for x: float in [-0.30, -0.21, -0.12]:
		var pedal := Node3D.new()
		pedal.position = Vector3(x, 0.02, -0.825)
		root.add_child(pedal)
		m = Parts.new()
		m.use(ALU, 0.45, 0.85)
		m.rod(Vector3(0, 0, 0), Vector3(0, 0.12, -0.015), 0.008, 10)
		m.box(Vector3(0.060, 0.088, 0.008), Vector3(0, 0.155, 0.0), 0.003, Basis(Vector3.RIGHT, -0.62))
		m.use(BLACK, 0.9)
		for i in 4:
			m.box(Vector3(0.050, 0.008, 0.005), Vector3(0, 0.155, 0.0) + Basis(Vector3.RIGHT, -0.62) * Vector3(0, -0.030 + i * 0.020, 0.005), 0.002, Basis(Vector3.RIGHT, -0.62))
		m.node(pedal, _mat)
		_pedals.append(pedal)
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
	column.rod(Vector3(-0.178, 0.40, -0.78), Vector3(-0.178, 0.551, -0.303), 0.017, 14)
	column.node(root, _mat)
	_wheel_node.position = Vector3(-0.178, 0.575, -0.265)
	_wheel_node.basis = Basis(Vector3.RIGHT, PI / 2 - WHEEL_TILT)      # y points at the driver
	root.add_child(_wheel_node)
	var w := Parts.new()
	w.use(BLACK, 0.85)
	w.ring(Transform3D.IDENTITY, 0.155, 0.015, 60, 14)
	w.use(Color("8a1c14"), 0.8)
	for i in 60:                  # seam on the inner side
		var a := TAU * i / 60
		w.box(Vector3(0.0015, 0.007, 0.0025), Vector3(cos(a), 0, sin(a)) * 0.1405, 0.0005, Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, 0.5))
	# dished spokes with holes: one down, two to the sides under the hands
	for a: float in [PI / 2, 0.32, PI - 0.32]:
		var turn := Basis(Vector3.UP, -a)
		w.use(ALU, 0.35, 0.9)
		w.box(Vector3(0.112, 0.005, 0.032), turn * Vector3(0.090, -0.012, 0), 0.002, turn * Basis(Vector3.BACK, 0.10))
		w.use(BLACK, 0.8)
		for i in 3:
			w.rod(turn * Vector3(0.062 + i * 0.026, -0.0125 + i * 0.0026, 0), turn * Vector3(0.062 + i * 0.026, -0.0085 + i * 0.0026, 0), 0.0092 - i * 0.0012, 16)
	w.use(BLACK, 0.35, 0.4)
	w.lathe([Vector2(-0.045, 0.030), Vector2(-0.020, 0.044), Vector2(-0.008, 0.044), Vector2(-0.006, 0.042), Vector2(-0.006, 0.0)], Transform3D.IDENTITY, 36)      # closed: nothing shines through between button and bolts
	w.use(CHROME, 0.3, 0.9)
	for i in 6:
		var a := TAU * (i + 0.5) / 6
		w.rod(Vector3(cos(a) * 0.036, -0.010, sin(a) * 0.036), Vector3(cos(a) * 0.036, -0.003, sin(a) * 0.036), 0.0042, 6)
	w.use(BLACK, 0.5)
	w.lathe([Vector2(-0.01, 0.027), Vector2(0.004, 0.027), Vector2(0.008, 0.022), Vector2(0.008, 0.0)], Transform3D.IDENTITY, 24)
	w.use(PAINT, 0.35)
	w.lathe([Vector2(0.008, 0.016), Vector2(0.012, 0.015), Vector2(0.013, 0.0)], Transform3D.IDENTITY, 20)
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
	var pipe := Parts.new()
	pipe.use(Color("7d6f66"), 0.4, 0.85)
	pipe.lathe([Vector2(0, 0.0), Vector2(0, 0.055), Vector2(0.05, 0.058), Vector2(0.11, 0.034), Vector2(0.18, 0.034), Vector2(0.21, 0.062), Vector2(0.52, 0.062), Vector2(0.55, 0.036), Vector2(0.62, 0.036), Vector2(0.62, 0.030), Vector2(0.50, 0.028)],
			Parts.along(Vector3(0.0, 0.13, z + 0.42), Vector3(0.0, 0.62, z + 0.60)), 20)
	_part("pipe", pipe.node(_engine, _mat), false)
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
	_part("belt", b, false)
	# lower and upper pulley share one plane
	_pulleys[0].position.z = z + 0.235
	_pulleys[1].position.z = z + 0.235
	var shaft := Parts.new()
	shaft.use(CAST, 0.4, 0.8)
	shaft.rod(Vector3(0, 0.56, z + 0.09), Vector3(0, 0.56, z + 0.225), 0.012, 8)
	shaft.node(_engine, _mat)


## Driver on the left seat: leans from the hips, the arms reach for the steering wheel.
func _person() -> void:
	driver = Driver.new(sim, _mat)
	driver.wheel = _wheel_node
	driver.lever = _lever
	driver.brakes = _cutters
	driver.pedals = _pedals
	_shell_node().add_child(driver)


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
		var both := _tyre_and_rim(sim.p.radius_front if front else sim.p.radius_rear, 0.20 if front else 0.34, front)
		_units[name_] = both[0].mesh(_mat)
		_units[name_ + "_rim"] = both[1].mesh(_mat)
	for what in [name_, name_ + "_rim"]:
		var m := MeshInstance3D.new()
		m.mesh = _units[what]
		m.rotation.y = 0.0 if side > 0.0 else PI       # the good side looks out
		spin.add_child(m)
		(_tyres if what == name_ else _rims).append(m)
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
func _tyre_and_rim(r: float, w: float, front: bool) -> Array[Parts]:
	var k := Parts.new()
	var tyre := k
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
	k = Parts.new()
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
	return [tyre, k]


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
	clods.rebase(dx, dz)
	wreck.rebase(dx, dz)
	_prev_pos -= Vector3(dx, 0, dz)


## f = position between the previous tick (0) and the current one (1).
func draw(f: float) -> void:
	transform = Transform3D(Basis(_prev_rot.slerp(sim.rot, f)), _prev_pos.lerp(sim.pos, f))
	transform.origin.y += 0.34 * _lift
	_shell.position = Vector3(0, _floor0 - sim.p.cg_above_floor, _a0 - sim.p.a())
	# the driver is thrown about in the belts, the whip bends much further
	var l := _prev_loose.lerp(sim.loose, f)
	_flag.rotation = Vector3(l.z * 4.5, 0, -l.x * 4.5)
	_wheel_node.basis = Basis(Vector3.RIGHT, PI / 2 - WHEEL_TILT) * Basis(Vector3.UP, -sim.steer * Driver.RATIO)
	_lever.rotation = Vector3(0.10 if sim.gear % 2 == 0 else -0.10, 0, 0.05 * (1.5 - ceilf(sim.gear * 0.5)))
	for c in _cutters:
		c.rotation.x = 0.35 * sim.handbrake
	driver.pose(l)
	var y0 := _y0()
	var drive := y0 + 0.22
	for i in 4:
		var local := sim.hub_local(i)
		local.y += sim.ext[i] - lerpf(_prev_ext[i], sim.ext[i], f)
		local.y -= 0.20 * _lift
		_hubs[i].position = local
		var turned := sim.rack if i < 2 and not harm.is_loose(i) else 0.0
		_hubs[i].rotation = Vector3(0, -turned - harm.aim(i), -harm.camber[i])
		_spinners[i].basis = Basis(Vector3.RIGHT, -sim.spin_angle[i]) * Basis(Vector3.UP, 0.075 * harm.rim[i] + 0.05 * (1.0 - harm.bearing[i]))
		_soften(i)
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
		if harm.mount[i] <= 0.0:   # torn off above: it lies outwards over the arm and swings
			dir = (dir + Vector3(side * 1.5, 0.12 * sin(sim.ext[i] * 40.0), -0.5)).normalized()
			top = foot + dir * 0.52
		_stretch(n.rod, foot, top)
		_stretch(n.shock, top, top - dir * 0.24)
		if harm.coil[i] <= 0.0:    # broken: what is left of it sits crooked on its seat
			_stretch(n.spring, foot + dir * 0.05, foot + dir * 0.23 + Vector3(0, 0, 0.035))
		else:
			_stretch(n.spring, foot + dir * 0.05, top - dir * 0.04)
		n.drive.visible = i > 1 or sim.p.drivetrain != "RWD"
		var from := Vector3(side * 0.17, drive if i > 1 else y0 + 0.14, local.z)
		if harm.is_cut(i):         # the broken half hangs down and turns with the gearbox
			inner = from + Vector3(side * 0.17, -0.11, 0).rotated(Vector3(side, 0, 0), fmod(sim.turning[i] * 0.02, 0.5))
		_stretch(n.drive, from, inner)
		if i < 2:
			var arm := Vector3(0, 0.0, 0.11).rotated(Vector3.UP, -sim.rack)
			_stretch(n.tie, Vector3(side * 0.20 + sim.steer * 0.10, y0 + 0.14, local.z + 0.12), local - Vector3(side * 0.13, 0, 0) + arm if not harm.is_loose(i) else Vector3(side * 0.42, y0 - 0.10, local.z + 0.20))
	to_car = Transform3D(Basis.IDENTITY, Vector3(0, -y0, 0)) * transform.affine_inverse()
	_mat.set_shader_parameter("to_car", to_car)
	_brake_mat.set_shader_parameter("to_car", to_car)


func dust_color() -> Color:
	return _dust_color.lerp(crust_color, clampf(driver.caked * 1.5, 0.0, 1.0))


## Every frame: engine at work, dust settling. dt in s.
func live(dt: float) -> void:
	var runs := washing < 0.0 and mending < 0.0 and sim.rpm > 1.0            # nobody washes a running engine
	if runs:
		_turn = fmod(_turn + minf(sim.rpm / 60.0 * TAU, 40.0) * dt, TAU * 50.0)
	for p in _pulleys:
		if p == _pulleys[0] or harm.belt > 0.0:
			p.rotation.z = -_turn * float(p.get_meta("ratio"))
	var shake := (0.0012 + 0.010 * (1.0 - harm.fires())) * clampf(1.6 - sim.rpm / 3500.0, 0.25, 1.0)      # on three cylinders it hops
	_engine.position = Vector3(sin(_turn * 7.1), cos(_turn * 9.3), 0) * shake
	_engine.rotation.z = -sim.throttle * 0.012
	_light_up(dt)
	_bounce(dt)
	_wash(dt)
	_mend(dt)
	_break(dt)
	if on_show:
		clods.sim = sim
		clods.live(dt)
		_paint_dust()
		driver.live(dt, 0.0)
		gauges.live(dt)
		return
	var up := 0.0
	var thrown := 0.0
	var mud := 0.0               # wet earth off all wheels, and off the front ones towards the driver
	var at_face := 0.0
	var packed := Color(0, 0, 0)
	var snow := 0.0
	var splash := 0.0
	var seen := Color(0, 0, 0)
	var touching := 0
	for i in 4:
		if not sim.grounded(i):
			continue
		var s := sim.surfaces[i]
		touching += 1
		seen += s.color
		thrown += s.dust * clampf(absf(sim.slip_speed[i]) / 7.0 + sim.speed() / 40.0, 0.0, 1.2) * 0.25
		if sim.ground.wet > 0.0 or s.snow > 0.1:
			var m := s.sticky(sim.ground.wet) * clampf(absf(sim.slip_speed[i]) / 7.0 + sim.speed() / 22.0, 0.0, 1.3)
			mud += m * 0.25
			packed += s.color * m
			snow += s.snow * m
			if i < 2:
				at_face += m * 0.5
				splash += 0.5 * (s.pool * smoothstep(4.0, 14.0, sim.speed()) + 0.12 * s.film * smoothstep(12.0, 28.0, sim.speed()))
		up += s.dust * clampf(sim.speed() / 22.0 + absf(sim.slip_speed[i]) / 12.0, 0.0, 1.6) * 0.25
	up = up * (1.0 - 0.6 * Look.wet) + 0.9 * Look.storm
	if touching > 0:
		seen = seen / touching
		if up > 0.05:
			var c := seen.lerp(Color(0.62, 0.52, 0.40), 0.25) * (0.80 - 0.32 * Look.wet)
			_dust_color = _dust_color.lerp(c, 1.0 - exp(-dt * up * 0.10))
		dust += (1.0 - dust) * (up + 1.6 * mud) * dt * 0.030
		if up < 0.05 and sim.speed() > 14.0:       # clean tarmac: the wind takes the loose part
			dust = move_toward(dust, minf(dust, 0.30), dt * 0.012)
	if mud > 0.01:
		packed /= mud * 4.0
		snow /= mud * 4.0
		packed = packed.lerp(Color(0.30, 0.20, 0.12), 0.25) * 0.62 if snow < 0.5 else Color(0.80, 0.84, 0.90)
		packed.a = 1.0
		var share := 1.0 - exp(-dt * mud * 0.30 / maxf(crust, 0.15))       # the last layer is seen
		crust_color = crust_color.lerp(packed, share)
		_crust_wet = lerpf(_crust_wet, 1.0 - snow, share)
	crust += (1.0 - crust) * mud * dt * 0.075
	# wind, jolts and rain take it off again, on dry ground it crumbles
	_crust_wet = maxf(_crust_wet - (1.0 - Look.wet) * dt * 0.02, 0.0)
	crust = maxf(crust - dt * crust * (0.004 * Look.rain + (0.012 if mud < 0.05 else 0.002) * smoothstep(6.0, 25.0, sim.speed())) - minf(maxf(sim.landing - 3.0, 0.0) * 0.002, 0.03) * crust, 0.0)
	if sim.landing > 2.0:
		dust = minf(dust + sim.landing * 0.001, 1.0)
	_paint_dust()
	# lumps stick while the wheels dig slowly, more so when it is wet, and speed takes them off again
	clods.sim = sim
	var fast := smoothstep(4.0, 16.0, sim.speed())
	clods.throw_on((thrown * (1.0 - 0.92 * fast) * 0.045 + mud * (1.0 - 0.6 * fast) * 0.20) * dt, crust_color if mud > 0.05 else _dust_color.darkened(0.15))
	var jolt := minf(sim.landing * 0.035, 0.4) if sim.landing > 2.0 else (0.04 if sim.bottomed > 1.5 else 0.0)
	clods.shake_off(0.11 * smoothstep(8.0, 30.0, sim.speed()) * dt + jolt, global_transform * _shell.transform)
	clods.live(dt)
	driver.live(dt, up + minf(sim.landing * 0.2, 2.0), minf(at_face, 1.3), minf(splash, 1.0))
	gauges.live(dt)


## The pressure washer goes over it. Called again it hurries.
func wash() -> void:
	if washing >= 0.0:
		_hurry = true
		return
	washing = 0.0
	_hurry = false
	driver.hide()              # nobody sits in it now
	washer.belly = _y0()
	washer.floor_y = sim.hub_local(2).y - sim.radius[2]
	washer.dirt = clampf(maxf(dust * 0.6, crust * 1.3), 0.0, 1.0)
	washer.mud = _dust_color.lerp(crust_color, clampf(crust * 2.0, 0.0, 1.0))
	washer.start(self)


## It stands for another moment, and the water runs off.
func dripped() -> bool:
	return _soaked < 0.94


func _wash(dt: float) -> void:
	_soaked = maxf(_soaked - dt / 40.0, 0.0)
	var jet := Vector4.ZERO
	if washing >= 0.0:
		washing += dt / WASH * (6.0 if _hurry else 1.0)
		jet = Washer.mask(washing)
		washer.spray(washing, dt, get_viewport().get_camera_3d().global_transform)
		clods.rinse(jet, _y0(), global_transform * _shell.transform)
		if washing >= 1.0:
			_washed_off()
			jet = Vector4.ZERO
	else:
		washer.rest(dt, on_show)
	for m in [_mat, _brake_mat]:
		m.set_shader_parameter("jet", jet)
		m.set_shader_parameter("soaked", smoothstep(0.0, 0.6, _soaked))


func _washed_off() -> void:
	washing = -1.0
	_soaked = 1.0
	dust = 0.0
	crust = 0.0
	clods.clear()
	driver.goggles = 0.0
	driver.clods = 0.0
	driver.caked = 0.0
	driver.water = 0.0
	driver.show()
	washed.emit()


# --- damage and repair -------------------------------------------------------------------

## Four axle stands: a foot on three legs and a post that comes out of it.
func _jacks() -> void:
	var foot := Parts.new()
	foot.use(Color("b8301c"), 0.5, 0.3)
	for k in 4:
		var a := k * TAU / 4 + PI / 4
		var out := Vector3(cos(a), 0, sin(a))
		foot.pipe([out * 0.15 + Vector3(0, 0.0, 0), out * 0.035 + Vector3(0, 0.27, 0)], 0.012, 0.0, 6)
		foot.box(Vector3(0.05, 0.008, 0.05), out * 0.15 + Vector3(0, 0.004, 0), 0.002)
	foot.rod(Vector3(0, 0.12, 0), Vector3(0, 0.31, 0), 0.032, 14)
	foot.ring(Transform3D(Basis.IDENTITY, Vector3(0, 0.11, 0)), 0.095, 0.007, 20, 5)
	var post := Parts.new()
	post.use(CAST, 0.4, 0.8)
	post.rod(Vector3(0, -0.5, 0), Vector3(0, -0.02, 0), 0.021, 12)
	for i in 8:
		post.rod(Vector3(0, -0.46 + i * 0.05, 0), Vector3(0, -0.445 + i * 0.05, 0), 0.0245, 12)
	post.box(Vector3(0.10, 0.018, 0.05), Vector3(0, -0.012, 0), 0.004)
	var feet := foot.mesh(_mat)
	var posts := post.mesh(_mat)
	for i in 4:
		for shape in [feet, posts]:
			var n := MeshInstance3D.new()
			n.mesh = shape
			n.hide()
			add_child(n)
			_stands.append(n)


func _stand_it() -> void:
	for i in 4:
		var at := Vector3(0.33 if i % 2 else -0.33, _y0() - 0.03, -0.80 if i < 2 else 0.72)
		var over := (global_transform * at).y - sim.ground.height(sim.origin_x + position.x, sim.origin_z + position.z)
		_stands[i * 2].position = at - Vector3(0, over, 0)
		_stands[i * 2 + 1].position = at
		_stands[i * 2].visible = _lift > 0.25
		_stands[i * 2 + 1].visible = _lift > 0.25


## A tyre without air spreads out on the ground.
func _soften(i: int) -> void:
	var flat := Vector4.ZERO
	if harm.foot[i] == Damage.WHOLE and harm.air[i] < 0.93 and sim.grounded(i) and _lift < 0.05:
		var n: Vector3 = sim._plane_n[i]
		flat = Vector4(n.x, n.y, n.z, clampf(sim.gap[i], sim.radius[i] * 0.55, sim.radius[i]))
	_tyres[i].set_instance_shader_parameter("squash", flat)


## Every frame: what has come off since the last one, the dents, smoke and sparks.
func _break(dt: float) -> void:
	wreck.sim = sim
	_stand_it()
	wreck.live(dt, not on_show)
	if _known != harm.serial:
		var first := _known < 0          # broken since the last ride: nothing flies now
		_known = harm.serial
		for name_ in _parts:
			if harm.lost.has(name_) != _off.has(name_):
				_take(name_, harm.lost.has(name_), first)
		for i in 4:
			var is_now := harm.foot[i]
			if is_now > _feet[i] and not on_show and not first:
				var side := 1.0 if i % 2 == 1 else -1.0
				if is_now == Damage.NONE:
					wreck.throw_off([_rims[i], _tyres[i]] if _feet[i] == Damage.WHOLE else [_rims[i]], sim.p.radius_front if i < 2 else sim.p.radius_rear, true, sim.basis.x * side * 2.0)
				else:
					wreck.throw_off([_tyres[i]], sim.p.radius_front if i < 2 else sim.p.radius_rear, true, sim.basis.x * side)
			_feet[i] = is_now
			_tyres[i].visible = is_now == Damage.WHOLE
			_rims[i].visible = is_now != Damage.NONE
		_show_dents()
	# smoke from the engine, sparks from whatever scrapes along
	var hot := smoothstep(Damage.HOT, Damage.HOT + 35.0, harm.heat)
	var burnt := (1.0 - harm.pressure()) * smoothstep(0.1, 0.6, sim.rpm / sim.p.redline)
	var smokes := maxf(hot, 0.7 * burnt) if not harm.is_dead() else smoothstep(95.0, 150.0, harm.heat)
	var from := Vector3(0, _y0() + 0.55, sim.p.b() + 0.42)
	# what comes out of the exhaust: blue from the turbo, black when it cannot breathe or misses
	var choked := 0.5 * smoothstep(0.55, 0.1, harm.filter)
	var raw := 0.5 * (1.0 - harm.fires())               # petrol that did not burn: pale
	var soot := maxf(choked, raw) * sim.throttle * float(not harm.is_dead())
	var blue := 0.8 * (1.0 - harm.turbine) * (0.3 + 0.7 * sim.throttle) * float(not harm.is_dead() and sim.p.boost_bar > 0.0)
	var black := 0.75 * smoothstep(0.6, 1.0, smokes) * float(harm.engine < 0.5)
	if maxf(soot, blue) > smokes:
		smokes = minf(maxf(soot, blue), 0.6)
		black = 0.85 if soot > blue and choked > raw else 0.0
		from = Vector3(0, _y0() + (0.75 if not harm.lost.has("pipe") else 0.15), sim.p.b() + 1.0)
	if harm.level == Damage.OFF or mending >= 0.0 or washing >= 0.0:
		smokes = 0.0
	wreck.smoke(global_transform * (_shell.position + from), smokes, black)
	var at := Vector3(0, _y0(), 0.5)
	for i in 4:
		if harm.foot[i] != Damage.WHOLE and sim.grounded(i):
			at = sim.hub_local(i) - Vector3(0, sim.radius[i], 0)
	wreck.sparks(global_transform * at, sim.harm.scraped if sim.harm else 0.0)


func _take(name_: String, away: bool, quietly := false) -> void:
	if away:
		_off[name_] = true
		if not on_show and not quietly:
			wreck.throw_off(_parts[name_].filter(func(n): return n.visible), 0.06)
	else:
		_off.erase(name_)
	for n: Node3D in _parts[name_]:
		n.visible = not away
		n.position = _homes[n]


func _show_dents() -> void:
	var at := PackedVector4Array()
	var push := PackedVector4Array()
	for d in harm.dents:
		var by := d.push * (1.0 - _straight)
		at.append(Vector4(d.at.x, d.at.y, d.at.z, d.wide))
		push.append(Vector4(by.x, by.y, by.z, smoothstep(0.0, 0.09, by.length())))
	while at.size() < Damage.DENTS:
		at.append(Vector4(0, 0, 0, 1))
		push.append(Vector4.ZERO)
	for m in [_mat, _brake_mat]:
		m.set_shader_parameter("dent_at", at)
		m.set_shader_parameter("dent_push", push)
		m.set_shader_parameter("dents", harm.dents.size())


const JACK := 0.7             # s up, and down again
var _asked := []
const JOB := 1.9              # s for each

## Repair: up on the jack, one job after the other, down again. False if there is nothing to do.
## only = what the player has marked on the sheet, none = everything.
func mend(only := []) -> bool:
	if mending >= 0.0:
		_hurry = true
		return true
	_asked = only
	_jobs = harm.jobs(only)
	if _jobs.is_empty() or washing >= 0.0:
		return false
	mending = 0.0
	_hurry = false
	_job = 0
	_job_t = 0.0
	_was_t = 0.0
	driver.hide()
	return true


## The setup is closed in the middle of it: the rest is done at once.
func finish() -> void:
	if mending >= 0.0:
		for job in _jobs.slice(_job):
			harm.mend(job, _asked)
		for i in 4:
			_spinners[i].position = Vector3.ZERO
		_job = _jobs.size()
		_mend(0.0)
		_lift = 0.0


func _mend(dt: float) -> void:
	if mending < 0.0:
		_lift = maxf(_lift - dt / JACK, 0.0)
		return
	dt *= 5.0 if _hurry else 1.0
	mending += dt
	if _job >= _jobs.size():
		mending = -1.0
		_straight = 0.0
		wreck.clear()
		driver.show()
		mended.emit()
		return
	_lift = minf(_lift + dt / JACK, 1.0)
	if _lift < 1.0:
		return
	var job := _jobs[_job]
	_job_t += dt / JOB
	var t := minf(_job_t, 1.0)
	if job.begins_with("wheel"):
		_change_wheel(int(job.right(1)), t)
	elif job == "engine":
		_engine.position.y += 0.05 * sin(PI * smoothstep(0.0, 1.0, t))
		_ring(t, [0.12, 0.30, 0.62, 0.80], 0)
	else:
		_ring(t, [0.10, 0.24, 0.38, 0.52], 1)
		_ring(t, [0.90], 0)
		_straight = smoothstep(0.05, 0.60, t)
		_show_dents()
		var away := 1.0 - smoothstep(0.45, 0.92, t)
		for name_ in _off:
			for n: Node3D in _parts[name_]:
				var home: Vector3 = _homes[n]
				var out: Vector3 = home + n.basis * n.get_aabb().get_center()
				n.visible = t > 0.45
				n.position = home + Vector3(signf(out.x) * 0.5 if absf(out.x) > 0.1 else 0.0, 0.35, -0.7 if out.z < -1.0 else 0.0) * away
	_was_t = t
	if _job_t >= 1.0:
		harm.mend(job, _asked)
		_straight = 0.0
		_job += 1
		_job_t = 0.0
		_was_t = 0.0


## The old wheel comes off sideways, the new one goes on and its nuts are driven home.
func _change_wheel(i: int, t: float) -> void:
	var side := 1.0 if i % 2 == 1 else -1.0
	var out := smoothstep(0.10, 0.36, t) if t < 0.42 else 1.0 - smoothstep(0.46, 0.74, t)
	var there := harm.foot[i] != Damage.NONE if t < 0.42 else true
	var renewed := _asked.is_empty() or "tyre%d" % i in _asked or "wheel%d" % i in _asked
	_rims[i].visible = there and out < 0.98
	_tyres[i].visible = _rims[i].visible and (harm.foot[i] == Damage.WHOLE or t >= 0.42 and renewed)
	_spinners[i].position = Vector3(side * 1.1 * out, -0.10 * out, 0)
	if t >= 0.42:         # the arm is new as well
		_hubs[i].rotation = Vector3(0, -sim.steer if i < 2 else 0.0, 0)
		_spinners[i].basis = Basis(Vector3.RIGHT, -0.8 * out)
	_ring(t, [0.03, 0.76, 0.86, 0.95], 0)
	if t >= 1.0:
		_spinners[i].position = Vector3.ZERO


## Sounds at these moments of a job.
func _ring(t: float, when: Array, kind: int) -> void:
	for w in when:
		if _was_t < w and t >= w:
			struck.emit(kind)


func _paint_dust() -> void:
	for m in [_mat, _brake_mat]:
		m.set_shader_parameter("dust", dust)
		m.set_shader_parameter("crust", crust)
		m.set_shader_parameter("crust_color", Vector3(crust_color.r, crust_color.g, crust_color.b))
		m.set_shader_parameter("crust_wet", _crust_wet)
		m.set_shader_parameter("dust_color", Vector3(_dust_color.r, _dust_color.g, _dust_color.b))
