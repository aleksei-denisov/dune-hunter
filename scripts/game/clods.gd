class_name Clods
extends Node3D
## Lumps of earth on the buggy. They grow where slowly digging wheels throw it, and come off
## again at speed or when it lands hard: then they fly for a moment and burst on the ground.
## Two draw calls in all, and a lump is only touched when something happens to it.

const MANY := 380
const LOOSE := 48             # in the air at the same time
const G := 9.81

var sim: BuggySim
var held := 0                 # lumps on the buggy now
var _on := MultiMesh.new()
var _off := MultiMesh.new()
var _off_node := MultiMeshInstance3D.new()
var node := MultiMeshInstance3D.new()     # with those that sit
var _spots: Array[Transform3D] = []      # where one can sit, y away from the metal
var _size := PackedFloat32Array()        # m, of the full lump
var _grown := PackedFloat32Array()       # 0 .. 1
var _color := PackedColorArray()
var _fly := []                           # [slot, place, speed, m, s left, turn]
var _next := 0
var _more := 0.0
var _less := 0.0
var _dice := RandomNumberGenerator.new()


## shell = the parts it can stick to, wheels = where their middles are (in the shell's frame).
func _init(car: BuggySim, shell: Node3D, belly: float, wheels: Array, grain: Texture2D) -> void:
	sim = car
	_dice.seed = 5
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/clod.gdshader")
	m.set_shader_parameter("grain", grain)
	var mesh := lump()
	mesh.surface_set_material(0, m)
	_find_spots(shell, belly, wheels)
	for part in [_on, _off]:
		part.transform_format = MultiMesh.TRANSFORM_3D
		part.use_colors = true
		part.mesh = mesh
		part.instance_count = MANY if part == _on else LOOSE
		for i in part.instance_count:
			part.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 1e-4), Vector3(0, -50, 0)))
			part.set_instance_color(i, Color.WHITE)
	for i in MANY:
		_size.append(0.010 + 0.036 * pow(_dice.randf(), 2.2))
		_grown.append(0.0)
		_color.append(Color.WHITE)
	node.multimesh = _on
	node.hide()
	node.custom_aabb = AABB(Vector3(-2, -2, -3), Vector3(4, 4, 6))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_off_node.multimesh = _off
	_off_node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_off_node.top_level = true
	_off_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_off_node)


## A ball with dents.
static func lump() -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = 9
	n.frequency = 0.9
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 9
	ball.rings = 5
	var st := SurfaceTool.new()
	st.create_from(ball, 0)
	var a := st.commit_to_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var out := v[i] * (1.0 + 0.55 * n.get_noise_3dv(v[i] * 1.2) + 0.3 * n.get_noise_3dv(v[i] * 3.1))
		out.y = maxf(out.y, -0.25) * 0.75
		v[i] = out
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TANGENT] = null
	st = SurfaceTool.new()
	var rough := ArrayMesh.new()
	rough.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	st.create_from(rough, 0)
	st.generate_normals()
	return st.commit()


## Places on the outside, mostly low and behind the wheels.
func _find_spots(shell: Node3D, belly: float, wheels: Array) -> void:
	var faces := []
	var sum := 0.0
	for it: MeshInstance3D in shell.find_children("*", "MeshInstance3D", true, false):
		if not (it.mesh is ArrayMesh) or not it.is_visible():
			continue
		var skip := false
		var xf := Transform3D.IDENTITY
		var up: Node = it
		while up and up != shell:
			skip = skip or up is Driver or up is Gauges
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		if skip:
			continue
		var a: Array = it.mesh.surface_get_arrays(0)
		if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
			continue
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix = a[Mesh.ARRAY_INDEX]
		var many: int = (ix.size() if ix else v.size()) / 3
		for t in many:
			var i0: int = ix[t * 3] if ix else t * 3
			var i1: int = ix[t * 3 + 1] if ix else t * 3 + 1
			var i2: int = ix[t * 3 + 2] if ix else t * 3 + 2
			var at := xf * ((v[i0] + v[i1] + v[i2]) / 3.0)
			var n := (xf.basis * ns[i0]).normalized()
			if absf(at.x) < 0.33 and at.z > -0.95 and at.z < 0.75 and n.y > -0.3:      # inside, where the driver sits
				continue
			if n.x * signf(at.x) < -0.3:
				continue
			var near := 9.0
			for w: Vector3 in wheels:
				near = minf(near, Vector2(at.y - w.y, at.z - w.z - 0.25).length())
			var area := (v[i1] - v[i0]).cross(v[i2] - v[i0]).length() * 0.5
			var weight := area * exp(-near * 1.1 - maxf(at.y - belly, 0.0) * 2.0) * (1.0 if at.y - belly < 0.95 else 0.15)
			# where it is seen: the sides, the nose and the tail, hardly under the floor
			weight *= 0.06 if n.y < -0.5 else 0.25 + maxf(n.x * signf(at.x), 0.0) * 2.0 + absf(n.z) * 0.6
			sum += weight
			faces.append([sum, xf * v[i0], xf * v[i1], xf * v[i2], n])
	for i in MANY:
		if faces.is_empty():                     # no pictures of the parts at hand: along the sills
			_spots.append(Transform3D(Basis(), Vector3((0.4 if i % 2 else -0.4), belly + 0.05, -1.0 + 2.0 * i / MANY)))
			continue
		var want := _dice.randf() * sum
		var lo := 0
		var hi := faces.size() - 1
		while lo < hi:
			var mid := (lo + hi) / 2
			if faces[mid][0] < want:
				lo = mid + 1
			else:
				hi = mid
		var up: Vector3 = faces[lo][4]
		var s := sqrt(_dice.randf())                # anywhere on the face
		var t := _dice.randf()
		var at: Vector3 = faces[lo][1] * (1.0 - s) + faces[lo][2] * s * (1.0 - t) + faces[lo][3] * s * t
		var side := up.cross(Vector3(0.31, 0.77, 0.55)).normalized()
		var b := Basis(side, up, side.cross(up)) * Basis(Vector3.UP, _dice.randf() * TAU)
		_spots.append(Transform3D(b, at))


func _show(i: int) -> void:
	var s := _size[i] * (0.35 + 0.65 * _grown[i]) if _grown[i] > 0.0 else 1e-4
	var b := _spots[i].basis * Basis.from_scale(Vector3(s, s * lerpf(0.75, 0.36, clampf(s * 20.0, 0.0, 1.0)), s * (0.7 + 0.7 * fmod(i * 0.37, 1.0))))
	_on.set_instance_transform(i, Transform3D(b, _spots[i].origin))
	_on.set_instance_color(i, _color[i])


## Earth thrown at the buggy: the share of the lumps that could sit on it.
func throw_on(share: float, color: Color) -> void:
	_more += share * MANY
	while _more >= 1.0:
		_more -= 1.0
		var i := _dice.randi() % MANY
		if _grown[i] <= 0.0:
			held += 1
		_grown[i] = minf(_grown[i] + _dice.randf_range(0.3, 0.8), 1.0)
		_color[i] = color.darkened(_dice.randf_range(0.0, 0.25))
		_show(i)


## Washed: none is left.
func clear() -> void:
	for i in MANY:
		if _grown[i] > 0.0:
			_grown[i] = 0.0
			_show(i)
	held = 0
	_more = 0.0
	_less = 0.0


## Lumps that come off now. at = the frame they sit in.
func shake_off(share: float, at: Transform3D) -> void:
	_less += share * held
	var tries := 0
	while _less >= 1.0 and held > 0 and tries < 400:
		tries += 1
		var i := _dice.randi() % MANY
		if _grown[i] <= 0.0:
			continue
		_less -= 1.0
		_let_go(i, at)


func _let_go(i: int, at: Transform3D) -> void:
	held -= 1
	var place := at * _spots[i].origin
	var out := at.basis * _spots[i].basis.y
	var speed := sim.vel + sim.basis * sim.ang.cross(_spots[i].origin) + out * _dice.randf_range(0.4, 1.6)
	_off.set_instance_color(_next, _color[i])
	_fly = _fly.filter(func(f): return f[0] != _next)
	_fly.append([_next, place, speed, _size[i] * (0.35 + 0.65 * _grown[i]), 2.5, _dice.randf() * TAU])
	_next = (_next + 1) % LOOSE
	_grown[i] = 0.0
	_show(i)


## The washer takes off what its jet has passed. mask: see Washer.mask.
func rinse(mask: Vector4, belly: float, at: Transform3D) -> void:
	for i in MANY:
		if _grown[i] <= 0.0:
			continue
		var p := _spots[i].origin
		var y := p.y - belly - mask.x
		if y > mask.y or (y > -mask.y and (mask.z - p.z) * mask.w > 0.0):
			_let_go(i, at)


func rebase(dx: float, dz: float) -> void:
	for f in _fly:
		f[1] -= Vector3(dx, 0, dz)


func live(dt: float) -> void:
	node.visible = held > 0
	_off_node.visible = not _fly.is_empty()
	for f in _fly:
		f[4] -= dt
		# light and rough: the air stops it much sooner than the buggy
		f[2] += (Vector3(0, -G, 0) - f[2] * f[2].length() * 0.035) * dt
		f[1] += f[2] * dt
		f[5] += dt * 9.0
		var floor_y := sim.ground.height(sim.origin_x + f[1].x, sim.origin_z + f[1].z)
		if f[1].y < floor_y + f[3] * 0.4 and f[2].y < 0.0:
			f[1].y = floor_y + f[3] * 0.4
			f[2] = Vector3(f[2].x * 0.35, -f[2].y * 0.22, f[2].z * 0.35)
			f[3] *= 0.75
		var small: float = f[3] * minf(f[4] * 2.0, 1.0)
		if f[4] <= 0.0:
			small = 1e-4
		_off.set_instance_transform(f[0], Transform3D(Basis(Vector3(0.6, 0.64, 0.48), f[5]).scaled(Vector3.ONE * maxf(small, 1e-4)), f[1]))
	_fly = _fly.filter(func(f): return f[4] > 0.0)
