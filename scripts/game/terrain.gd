class_name Terrain
extends Node3D
## Endless ground mesh. A quadtree of tiles around the camera: 1 m grid next
## to the buggy, up to 16 m far away. Tiles are built on worker threads from
## DuneField as you drive, and freed behind you. Nothing is saved.

const QUADS := 64             # per tile side
const BASE := 64.0            # m, size of the finest tile
const LEVELS := 5             # 64 .. 1024 m
const ROOTS := 2              # coarse tiles kept on every side
const SPLIT := 1.15           # a tile splits when the camera is closer than this many sizes
const JOBS := 4               # tiles built at once
const ATTACH_PER_FRAME := 2

var field: DuneField
var origin_x := 0.0
var origin_z := 0.0
var _tiles := {}              # Vector3i(level, ix, iz) -> MeshInstance3D
var _jobs := {}               # Vector3i -> [task id, result array]
var _wanted := {}
var _queue: Array = []
var _last := Vector2(INF, INF)
var _indices := PackedInt32Array()
var _material: ShaderMaterial
var _tuft: ArrayMesh


func _init(dunes: DuneField) -> void:
	field = dunes
	_material = ShaderMaterial.new()
	_material.shader = load("res://scripts/game/sand.gdshader")
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	tex.noise = n
	_material.set_shader_parameter("grain", tex)
	var side := QUADS + 3
	for z in side - 1:
		for x in side - 1:
			var a := z * side + x
			_indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	_tuft = _make_tuft()


func ready_ratio() -> float:
	if _wanted.is_empty():
		return 0.0
	var n := 0
	for k in _wanted:
		if _tiles.has(k):
			n += 1
	return float(n) / _wanted.size()


func rebase(dx: float, dz: float) -> void:
	origin_x += dx
	origin_z += dz
	for k in _tiles:
		_place(k)


func _place(k: Vector3i) -> void:
	var size := BASE * (1 << k.x)
	_tiles[k].position = Vector3(k.y * size - origin_x, 0, k.z * size - origin_z)


## Call every frame with the camera's world position.
func update(x: float, z: float) -> void:
	_collect()
	if Vector2(x, z).distance_to(_last) > 8.0:
		_last = Vector2(x, z)
		_wanted = {}
		var size := BASE * (1 << (LEVELS - 1))
		var cx := floori(x / size)
		var cz := floori(z / size)
		for iz in range(cz - ROOTS, cz + ROOTS + 1):
			for ix in range(cx - ROOTS, cx + ROOTS + 1):
				_select(LEVELS - 1, ix, iz, x, z)
		_queue = []
		for k in _wanted:
			if not _tiles.has(k) and not _jobs.has(k):
				_queue.append(k)
		_queue.sort_custom(func(a, b): return _distance(a, x, z) < _distance(b, x, z))
		_drop_old()
	while _jobs.size() < JOBS and not _queue.is_empty():
		var k: Vector3i = _queue.pop_front()
		var out := []
		_jobs[k] = [WorkerThreadPool.add_task(_build.bind(k, out)), out]


static func _distance(k: Vector3i, x: float, z: float) -> float:
	var size := BASE * (1 << k.x)
	var dx := maxf(absf(x - (k.y + 0.5) * size) - size * 0.5, 0.0)
	var dz := maxf(absf(z - (k.z + 0.5) * size) - size * 0.5, 0.0)
	return maxf(dx, dz)


func _select(level: int, ix: int, iz: int, x: float, z: float) -> void:
	var k := Vector3i(level, ix, iz)
	if level > 0 and _distance(k, x, z) < BASE * (1 << level) * SPLIT * 0.5:
		for c in 4:
			_select(level - 1, ix * 2 + (c & 1), iz * 2 + (c >> 1), x, z)
	else:
		_wanted[k] = true


func _collect() -> void:
	var added := 0
	for k in _jobs.keys():
		if added >= ATTACH_PER_FRAME:
			break
		if not WorkerThreadPool.is_task_completed(_jobs[k][0]):
			continue
		WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
		var out: Array = _jobs[k][1]
		_jobs.erase(k)
		if not _wanted.has(k):
			continue
		_attach(k, out)
		added += 1
	if added > 0:
		_drop_old()


func _attach(k: Vector3i, out: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[0])
	mesh.surface_set_material(0, _material)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if k.x > 1:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_tiles[k] = node
	_place(k)
	var plants: Array = out[1]
	if not plants.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tuft
		mm.instance_count = plants.size()
		for i in plants.size():
			mm.set_instance_transform(i, plants[i])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(inst)


## Old tiles stay until everything that replaces them is there, so no holes.
func _drop_old() -> void:
	for k in _tiles.keys():
		if _wanted.has(k):
			continue
		var covered := true
		for w in _wanted:
			if not _tiles.has(w) and _overlap(k, w):
				covered = false
				break
		if covered:
			_tiles[k].queue_free()
			_tiles.erase(k)


static func _overlap(a: Vector3i, b: Vector3i) -> bool:
	if a.x < b.x:
		return _overlap(b, a)
	var d := a.x - b.x
	return (b.y >> d) == a.y and (b.z >> d) == a.z


## Worker thread: mesh arrays and plants of one tile.
func _build(k: Vector3i, out: Array) -> void:
	var size := BASE * (1 << k.x)
	var step := size / QUADS
	var x0 := k.y * size
	var z0 := k.z * size
	var side := QUADS + 3
	var h := PackedFloat32Array()
	h.resize(side * side)
	for j in side:
		for i in side:
			h[j * side + i] = field.height(x0 + (i - 1) * step, z0 + (j - 1) * step)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(side * side)
	normals.resize(side * side)
	colors.resize(side * side)
	for j in side:
		for i in side:
			# the outer ring is a skirt: the edge again, pulled down, hides cracks between levels
			var ci := clampi(i, 1, QUADS + 1)
			var cj := clampi(j, 1, QUADS + 1)
			var c := cj * side + ci
			var n := j * side + i
			var skirt := step * 0.7 if ci != i or cj != j else 0.0
			var x := (ci - 1) * step
			var z := (cj - 1) * step
			verts[n] = Vector3(x, h[c] - skirt, z)
			normals[n] = Vector3(h[c - 1] - h[c + 1], 2.0 * step, h[c - side] - h[c + side]).normalized()
			colors[n] = Color(field.softness(x0 + x, z0 + z), 0, 0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	out.append(arrays)
	out.append(_plants(k, x0, z0) if k.x < 3 else [])


## Dry grass on firm ground: something to judge speed and distance by.
func _plants(k: Vector3i, x0: float, z0: float) -> Array:
	var list := []
	var rng := RandomNumberGenerator.new()
	var cells := 1 << k.x
	for cz in cells:
		for cx in cells:
			rng.seed = hash(Vector2i(k.y * cells + cx, k.z * cells + cz))
			for i in 14:
				var x := cx * BASE + rng.randf() * BASE
				var z := cz * BASE + rng.randf() * BASE
				var s := rng.randf_range(0.5, 1.3)
				var a := rng.randf() * TAU
				if field.softness(x0 + x, z0 + z) < 0.34:
					list.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * s), Vector3(x, field.height(x0 + x, z0 + z) - 0.03, z)))
	return list


static func _make_tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a := i * TAU / 9.0
		var out := Vector3(cos(a), 0, sin(a))
		var w := Vector3(-out.z, 0, out.x) * 0.035
		st.set_normal(Vector3.UP)
		st.add_vertex(out * 0.05 - w)
		st.add_vertex(out * 0.05 + w)
		st.add_vertex(out * (0.22 + 0.1 * (i % 3)) + Vector3.UP * (0.55 - 0.1 * (i % 3)))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("8a7b3f")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	return st.commit()


func _exit_tree() -> void:
	for k in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
	_jobs.clear()
