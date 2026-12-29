class_name BuggyView
extends Node3D
## Simple model of the buggy built from tubes and boxes. Wheels, arms and
## shocks follow the simulated hubs, so the suspension at work is visible.

const TUBE := Color("d8402a")
const DARK := Color("26262a")
const STEEL := Color("9aa0a6")
const SPRING := Color("f2c230")

var sim: BuggySim
var _hubs: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _links: Array = []        # per wheel: lower arm x 2, shock body, spring
var _mats := {}
var _shell := Node3D.new()    # frame, engine, seats
var _driver := Node3D.new()
var _flag := Node3D.new()
var _a0 := 1.0                # centre of gravity when the shell was built
var _floor0 := 0.2
var _prev_loose := Vector3.ZERO
var _brake_mat: StandardMaterial3D
# previous tick, for smooth drawing between ticks
var _prev_pos := Vector3.ZERO
var _prev_rot := Quaternion.IDENTITY
var _prev_ext := PackedFloat64Array([0, 0, 0, 0])


func _init(car: BuggySim) -> void:
	sim = car
	_body()
	for i in 4:
		_wheel(i)
	snap()


func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.55
		_mats[c] = m
	return _mats[c]


func _box(parent: Node3D, size: Vector3, at: Vector3, c: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _mat(c)
	n.position = at
	parent.add_child(n)
	return n


## Unit tube along y, stretched by _stretch().
func _tube(parent: Node3D, r: float, c: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 0
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _mat(c)
	parent.add_child(n)
	return n


static func _stretch(n: Node3D, a: Vector3, b: Vector3) -> void:
	var y := b - a
	var x := y.cross(Vector3.FORWARD if absf(y.normalized().z) < 0.9 else Vector3.RIGHT).normalized()
	n.transform = Transform3D(Basis(x, y, x.cross(y.normalized())), (a + b) * 0.5)


func _pipe(a: Vector3, b: Vector3, r := 0.022, c := TUBE) -> void:
	_stretch(_tube(_shell, r, c), a, b)


func _body() -> void:
	add_child(_shell)
	_a0 = sim.p.a()
	_floor0 = sim.p.cg_above_floor
	var p := sim.p
	var y0 := -p.cg_height + p.clearance + 0.04
	var nose := -p.a() - 0.35
	var tail := p.b() + 0.45
	_box(_shell, Vector3(0.74, 0.04, 2.3), Vector3(0, y0, -0.25), DARK)
	_box(_shell, Vector3(0.5, 0.42, 0.62), Vector3(0, y0 + 0.28, p.b() + 0.05), STEEL)          # engine
	_box(_shell, Vector3(0.7, 0.10, 0.30), Vector3(0, y0 + 0.52, p.b() + 0.05), DARK)
	_box(_shell, Vector3(0.5, 0.20, 0.5), Vector3(0, y0 + 0.18, nose + 0.35), TUBE)              # nose
	for s in [-1.0, 1.0]:
		var base_f := Vector3(0.28 * s, y0, nose)
		var knee_f := Vector3(0.40 * s, y0 + 0.42, -0.85)
		var knee_r := Vector3(0.42 * s, y0 + 0.42, 0.72)
		var roof_f := Vector3(0.40 * s, y0 + 1.16, -0.10)
		var roof_r := Vector3(0.40 * s, y0 + 1.12, 0.52)
		var back := Vector3(0.30 * s, y0 + 0.30, tail)
		var low_f := Vector3(0.38 * s, y0, -0.95)
		var low_r := Vector3(0.38 * s, y0, 0.85)
		for pair in [[base_f, low_f], [low_f, low_r], [low_r, back], [base_f, knee_f], [knee_f, knee_r], [knee_f, roof_f],
				[roof_f, roof_r], [roof_r, knee_r], [roof_r, back], [low_f, knee_f], [low_r, knee_r], [knee_r, back]]:
			_pipe(pair[0], pair[1])
		_box(_shell, Vector3(0.36, 0.10, 0.42), Vector3(0.20 * s, y0 + 0.14, 0.18), DARK)      # seats
		_box(_shell, Vector3(0.36, 0.56, 0.10), Vector3(0.20 * s, y0 + 0.42, 0.42), DARK)
		var lamp := _box(_shell, Vector3(0.16, 0.05, 0.03), Vector3(0.22 * s, y0 + 0.34, tail + 0.02), Color("60100c"))
		if _brake_mat == null:
			_brake_mat = StandardMaterial3D.new()
			_brake_mat.albedo_color = Color("60100c")
			_brake_mat.emission = Color("ff2a18")
		lamp.material_override = _brake_mat
	for z in [[0.28, 0.0, nose], [0.40, 1.16, -0.10], [0.40, 1.12, 0.52], [0.40, 0.42, -0.85], [0.30, 0.30, tail]]:
		_pipe(Vector3(-z[0], y0 + z[1], z[2]), Vector3(z[0], y0 + z[1], z[2]))
	# driver: leans from the hips
	_driver.position = Vector3(0, y0 + 0.15, 0.28)
	_shell.add_child(_driver)
	_box(_driver, Vector3(0.34, 0.44, 0.22), Vector3(-0.20, 0.27, 0.0), Color("2f5fb0"))
	var head := SphereMesh.new()
	head.radius = 0.14
	head.height = 0.28
	var helmet := MeshInstance3D.new()
	helmet.mesh = head
	helmet.material_override = _mat(Color("f0f0f0"))
	helmet.position = Vector3(-0.20, 0.65, -0.04)
	_driver.add_child(helmet)
	# whip flag, as on every buggy in the dunes
	_flag.position = Vector3(0.36, y0 + 0.4, tail - 0.1)
	_shell.add_child(_flag)
	_stretch(_tube(_flag, 0.008, STEEL), Vector3.ZERO, Vector3(0, 2.1, 0.2))
	_box(_flag, Vector3(0.01, 0.22, 0.34), Vector3(0, 1.98, 0.37), Color("ff7a1a"))


func _wheel(i: int) -> void:
	var front := i < 2
	var r := sim.radius[i]
	var w := 0.20 if front else 0.34
	var side := 1.0 if i % 2 == 1 else -1.0
	var hub := Node3D.new()
	add_child(hub)
	var spin := Node3D.new()
	hub.add_child(spin)
	for part in [[r - 0.03, w, DARK], [r * 0.52, w + 0.03, STEEL]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[0]
		mesh.height = part[1]
		mesh.radial_segments = 20
		mesh.rings = 0
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = _mat(part[2])
		m.rotation.z = PI / 2
		spin.add_child(m)
	# paddles at the back, a ribbed tread in front: spinning is easy to see
	var n := 10 if not front else 14
	for k in n:
		var a := k * TAU / n
		var lug := _box(spin, Vector3(w, 0.06 if not front else 0.03, 0.035), Vector3(0, cos(a), sin(a)) * (r - 0.02), Color("3a3a40"))
		lug.rotation.x = a
	for k in 5:
		var a := k * TAU / 5
		var spoke := _box(spin, Vector3(0.02, r * 0.9, 0.05), Vector3(side * (w * 0.5 + 0.02), 0, 0), TUBE)
		spoke.rotation.x = a
	_hubs.append(hub)
	_spinners.append(spin)
	_links.append([_tube(self, 0.022, STEEL), _tube(self, 0.022, STEEL), _tube(self, 0.03, STEEL), _tube(self, 0.055, SPRING)])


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
	_driver.position.y = _shell_floor() + 0.15 + clampf(l.y, -0.05, 0.08)
	_flag.rotation = Vector3(l.z * 4.5, 0, -l.x * 4.5)
	_brake_mat.emission_enabled = sim.brake > 0.05
	var y0 := -sim.p.cg_height + sim.p.clearance + 0.04
	for i in 4:
		var local := sim.hub_local(i)
		local.y += sim.ext[i] - lerpf(_prev_ext[i], sim.ext[i], f)
		_hubs[i].position = local
		_hubs[i].rotation.y = -sim.steer if i < 2 else 0.0
		_spinners[i].rotation.x = -sim.spin_angle[i]
		var side := 1.0 if i % 2 == 1 else -1.0
		var inner := local - Vector3(side * 0.14, 0, 0)
		_stretch(_links[i][0], Vector3(side * 0.34, y0 + 0.04, local.z - 0.26), inner)
		_stretch(_links[i][1], Vector3(side * 0.34, y0 + 0.04, local.z + 0.26), inner)
		var top := Vector3(side * 0.36, y0 + 0.62, local.z)
		_stretch(_links[i][2], inner, top)
		_stretch(_links[i][3], inner.lerp(top, 0.42), inner.lerp(top, 0.95))


## Floor of the frame in the shell.
func _shell_floor() -> float:
	return 0.04 - _floor0
