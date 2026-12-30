class_name Terrain
extends Node3D
## Endless ground mesh. A quadtree of tiles around the camera: 1 m grid next
## to the buggy, up to 16 m far away. Tiles are built on worker threads from
## WorldField as you drive, and freed behind you. Nothing is saved.

const QUADS := 64             # per tile side
const BASE := 64.0            # m, size of the finest tile
const LEVELS := 6             # 64 .. 2048 m
const ROOTS := 2              # coarse tiles kept on every side
const SPLIT := 1.15           # a tile splits when the camera is closer than this many sizes
const ATTACH_PER_FRAME := 2
enum {TUFT, BUSH, STONE}

var field: WorldField
var _at_once := clampi(OS.get_processor_count() - 2, 2, 6)     # tiles built at the same time
var origin_x := 0.0
var origin_z := 0.0
var _tiles := {}              # Vector3i(level, ix, iz) -> MeshInstance3D
var _jobs := {}               # Vector3i -> [task id, result array]
var _wanted := {}
var _queue: Array = []
var _last := Vector2(INF, INF)
var _indices := PackedInt32Array()
var _material: ShaderMaterial
var _meshes: Array[ArrayMesh] = []


func _init(world: WorldField) -> void:
	field = world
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
	for t in ["t_sand:sand", "t_soil:soil", "c_soil:soil_color", "t_mud:mud", "t_rock:rock"]:
		_material.set_shader_parameter(t.get_slice(":", 0), load("res://assets/textures/%s.png" % t.get_slice(":", 1)))
	var side := QUADS + 3
	for z in side - 1:
		for x in side - 1:
			var a := z * side + x
			_indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	_meshes = [_blades(9, 0.22, 0.55, 0.035), _blades(22, 0.45, 0.95, 0.05), _stone()]


func ready_ratio() -> float:
	if _wanted.is_empty():
		return 0.0
	var n := 0
	for k in _wanted:
		if _tiles.has(k):
			n += 1
	return float(n) / _wanted.size()


## The finest ground is drawn at this place.
func is_fine(x: float, z: float) -> bool:
	return _tiles.has(Vector3i(0, floori(x / BASE), floori(z / BASE)))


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
	while _jobs.size() < _at_once and not _queue.is_empty():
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
	var four := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	var format := 0
	if out[0][Mesh.ARRAY_CUSTOM0] != null:
		format = (four << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (four << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (four << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[0], [], {}, format)
	mesh.surface_set_material(0, _material)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if k.x > 1:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_tiles[k] = node
	_place(k)
	for list in out[1]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[list[0]]
		mm.instance_count = list[1].size()
		for i in list[1].size():
			mm.set_instance_transform(i, list[1][i])
			mm.set_instance_color(i, list[2][i])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		if list[0] != STONE or k.x > 0:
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
	var shares := []
	var lines: Array[RoadNet.Hit] = []
	shares.resize(side * side)
	lines.resize(side * side)
	for j in side:
		for i in side:
			var c := j * side + i
			var x := x0 + (i - 1) * step
			var z := z0 + (j - 1) * step
			shares[c] = field.regions(x, z)
			lines[c] = field.roads(x, z)
			h[c] = field._with_roads(x, z, field._land(x, z, shares[c], lines[c]), lines[c])
	# up to four roads can be drawn on one tile: the closest ones, asphalt first
	var worth := {}
	for r in lines:
		for q in r.edges.size():
			var e := r.edges[q]
			worth[e] = minf(worth.get(e, INF), r.dist[q] - (30.0 if e.kind == RoadNet.ASPHALT else 0.0))
	var drawn := worth.keys().filter(func(e): return worth[e] < 1.5 * step + 10.0)
	drawn.sort_custom(func(a, b): return worth[a] < worth[b])
	drawn = drawn.slice(0, 4)
	# asphalt lies on top where they meet
	drawn.sort_custom(func(a, b): return a.kind < b.kind)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var lat := PackedFloat32Array()        # metres from the middle of every road
	var along := PackedFloat32Array()      # metres to its nearer end, negative past it
	var kinds := PackedFloat32Array()      # 0 none, 1 dirt, 2 asphalt, 3 asphalt that runs on through its end
	for a in [verts, normals, colors, uv, uv2]:
		a.resize(side * side)
	for a in [lat, along, kinds]:
		a.resize(side * side * 4)
	var s := Surface.new()
	for j in side:
		for i in side:
			# the outer ring is a skirt: the edge again, pulled down, hides cracks between levels
			var ci := clampi(i, 1, QUADS + 1)
			var cj := clampi(j, 1, QUADS + 1)
			var c := cj * side + ci
			var n := j * side + i
			var skirt := step * 1.2 if ci != i or cj != j else 0.0
			var x := (ci - 1) * step
			var z := (cj - 1) * step
			verts[n] = Vector3(x, h[c] - skirt, z)
			normals[n] = Vector3(h[c - 1] - h[c + 1], 2.0 * step, h[c - side] - h[c + side]).normalized()
			field.surface_of(x0 + x, z0 + z, h[c], normals[n].y, shares[c], lines[c], s, false)
			colors[n] = Color(s.color, s.snow)
			uv[n] = Vector2(s.ripple, s.crack)
			uv2[n] = Vector2(s.cover, s.rock)
			if drawn.is_empty():
				continue
			var r := lines[c]
			for q in 4:
				var v := n * 4 + q
				lat[v] = 1000.0
				along[v] = -100000.0
				if q >= drawn.size():
					continue
				var e: RoadNet.Edge = drawn[q]
				kinds[v] = e.kind
				var at := r.edges.find(e)
				if at >= 0:
					var t := r.along[at]
					lat[v] = r.lat[at]
					along[v] = minf(t, e.length - t)
					if e.kind == RoadNet.ASPHALT and e.ways[0 if t < e.length * 0.5 else 1] == 2:
						kinds[v] = 3.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	if not drawn.is_empty():
		arrays[Mesh.ARRAY_CUSTOM0] = lat
		arrays[Mesh.ARRAY_CUSTOM1] = along
		arrays[Mesh.ARRAY_CUSTOM2] = kinds
	arrays[Mesh.ARRAY_INDEX] = _indices
	out.append(arrays)
	out.append(_scatter(k, x0, z0, size) if k.x < 3 else [])


## Grass, bushes and the boulders the wheels feel: [mesh index, transforms, colours].
func _scatter(k: Vector3i, x0: float, z0: float, size: float) -> Array:
	var lists := [[TUFT, [], []], [BUSH, [], []], [STONE, [], []]]
	var rng := RandomNumberGenerator.new()
	var cells := 1 << k.x
	for cz in cells:
		for cx in cells:
			rng.seed = hash(Vector2i(k.y * cells + cx, k.z * cells + cz))
			var w := field.regions(x0 + (cx + 0.5) * BASE, z0 + (cz + 0.5) * BASE)
			var tries := int(12 + 75 * w[WorldField.STEPPE] + 10 * w[WorldField.ROCKY])
			for i in tries:
				var x := (cx + rng.randf()) * BASE
				var z := (cz + rng.randf()) * BASE
				var s := rng.randf_range(0.5, 1.3)
				var a := rng.randf() * TAU
				var luck := rng.randf()
				var at := field.regions(x0 + x, z0 + z)
				# nothing grows on the lake, in high mountains or on roads
				var chance := at[WorldField.STEPPE] + 0.5 * at[WorldField.ROCKY] + 0.45 * at[WorldField.CANYON] + 0.4 * at[WorldField.MOUNTAINS]
				if at[WorldField.DUNES] > 0.3:
					chance += at[WorldField.DUNES] * (1.0 if field.dunes.softness(x0 + x, z0 + z) < 0.34 else 0.0)
				var r := field.roads(x0 + x, z0 + z)
				if luck > chance or r.near < 6.0:
					continue
				var y := field.bare_height(x0 + x, z0 + z)
				if at[WorldField.MOUNTAINS] > 0.5 and y > 80.0:
					continue
				var green := at[WorldField.STEPPE]
				var list: Array = lists[1] if luck < chance * 0.16 else lists[0]
				list[1].append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * s), Vector3(x, y - 0.03, z)))
				list[2].append(Color("8a7b3f").lerp(Color("7f8a3a"), green * rng.randf()).srgb_to_linear())
	var b := WorldField.BOULDER
	for cz in range(floori(z0 / b), floori((z0 + size) / b) + 1):
		for cx in range(floori(x0 / b), floori((x0 + size) / b) + 1):
			var st := field.boulder(cx, cz)
			if st.x < x0 or st.y < z0 or st.x >= x0 + size or st.y >= z0 + size or st.w > 0.72:
				continue
			var w := field.regions(st.x, st.y)
			if w[WorldField.DUNES] + w[WorldField.LAKE] >= 0.95:
				continue
			var tall := field.boulder_height(st.z, st.w, field.boulder_density(w, field.roads(st.x, st.y), field.river(st.x, st.y)))
			if tall < 0.05:
				continue
			var n := field.normal_bare(st.x, st.y)
			var basis_ := Basis(Vector3(st.z, -st.z * n.x / n.y, 0), Vector3(0, tall, 0), Vector3(0, -st.z * n.z / n.y, st.z))
			lists[2][1].append(Transform3D(basis_, Vector3(st.x - x0, field.bare_height(st.x, st.y), st.y - z0)))
			lists[2][2].append((Color("8d857a").lerp(Color("a85a38"), w[WorldField.CANYON]) * (0.8 + 0.4 * st.w)).srgb_to_linear())
	return lists.filter(func(l): return not l[1].is_empty())


static func _blades(count: int, spread: float, tall: float, wide: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var a := i * TAU / count * 1.0 + (i % 2) * 0.3
		var out := Vector3(cos(a), 0, sin(a))
		var w := Vector3(-out.z, 0, out.x) * wide
		st.set_normal(Vector3.UP)
		st.add_vertex(out * 0.05 - w)
		st.add_vertex(out * 0.05 + w)
		st.add_vertex(out * (spread + 0.1 * (i % 3)) + Vector3.UP * tall * (1.0 - 0.18 * (i % 3)))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	return st.commit()


## The same dome the physics uses, with a rough skin.
static func _stone() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings := 6
	var around := 14
	var at := func(r: int, a: int) -> Vector3:
		var d := float(r) / rings
		var wob := 1.0 + 0.09 * sin(a * 2.4 + r * 1.7) if r > 0 else 1.0
		var t := (a % around) * TAU / around + r * 0.35
		return Vector3(cos(t) * d * wob, 1.0 - d * d - (0.12 if r == rings else 0.0), sin(t) * d * wob)
	for r in rings:
		for a in around:
			for v in [at.call(r, a), at.call(r + 1, a), at.call(r + 1, a + 1), at.call(r, a), at.call(r + 1, a + 1), at.call(r, a + 1)]:
				st.add_vertex(v)
	st.generate_normals()
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/stone.gdshader")
	m.set_shader_parameter("t_rock", load("res://assets/textures/rock.png"))
	st.set_material(m)
	return st.commit()


func _exit_tree() -> void:
	for k in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
	_jobs.clear()
