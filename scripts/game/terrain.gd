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
enum {TUFT, BUSH, STONE}      # plants come in three grades of detail: mesh = kind + 3 * level
const PATCHES := 3            # the plants of a tile are drawn in 3 x 3 patches, those out of sight not at all
const FINE := 34.0            # m to the middle of a patch: so far every blade is drawn, then the grade below

var _thin := false             # fewer plants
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
var plants := ShaderMaterial.new()       # shared by all grass, see plant.gdshader
var _patches := FastNoiseLite.new()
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
	tex.noise = WorldField.stain_noise()
	_material.set_shader_parameter("grain", tex)
	for t in ["t_sand:sand", "t_soil:soil", "c_soil:soil_color", "t_mud:mud", "t_rock:rock"]:
		_material.set_shader_parameter(t.get_slice(":", 0), load("res://assets/textures/%s.png" % t.get_slice(":", 1)))
	var side := QUADS + 3
	for z in side - 1:
		for x in side - 1:
			var a := z * side + x
			_indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	plants.shader = load("res://scripts/game/plant.gdshader")
	_patches.seed = 21
	_patches.frequency = 0.035
	_patches.fractal_octaves = 3
	_meshes = [_clump(32, 2, 0.0056, 1), _shrub(44, 10, 0.042, 2), _stone(), _clump(12, 1, 0.0110, 1), _shrub(24, 6, 0.065, 2), null, _clump(6, 1, 0.0200, 1), _shrub(12, 5, 0.095, 2)]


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


## Fewer plants and coarser ones, for a graphics chip that has enough to do.
func thin(on: bool) -> void:
	if on == _thin:
		return
	_thin = on
	for inst in find_children("*", "MultiMeshInstance3D", true, false):
		_grade(inst)


func _grade(inst: MultiMeshInstance3D) -> void:
	var kind: int = inst.get_meta("plant", -1)
	if kind < 0:
		return
	inst.multimesh.visible_instance_count = ceili(inst.multimesh.instance_count * 0.5) if _thin else -1
	var so_far := FINE * 0.6 if _thin else FINE
	if kind == 1:
		inst.visibility_range_end = so_far
	elif kind == 2:
		inst.visibility_range_begin = so_far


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
		var kind: int = list[0]
		var inst := _many(_meshes[kind], kind != STONE, list[1])
		if k.x > 0 or kind == TUFT:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(inst)
		if kind != STONE:
			inst.set_meta("plant", 1 if k.x == 0 else 0)
			_grade(inst)
		if k.x == 0 and kind != STONE:
			var plain := _many(_meshes[kind + 3], true, list[1])
			plain.cast_shadow = inst.cast_shadow
			inst.visibility_range_end_margin = 1.5
			plain.visibility_range_begin_margin = 1.5
			plain.set_meta("plant", 2)
			_grade(plain)
			node.add_child(plain)
		if kind == TUFT:
			# a few broad blades are enough for the shadow
			var shade := _many(_meshes[TUFT + 6], true, list[1])
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shade.set_meta("plant", 0)
			_grade(shade)
			node.add_child(shade)


static func _many(mesh: Mesh, plant: bool, data: PackedFloat32Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not plant
	mm.use_custom_data = plant
	mm.mesh = mesh
	mm.instance_count = data.size() / 16
	mm.buffer = data
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	return inst


## Places and colours the way the graphics card wants them: 16 numbers each.
static func _packed(at: Array, colors: Array) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(at.size() * 16)
	for i in at.size():
		var t: Transform3D = at[i]
		var c: Color = colors[i]
		var o := i * 16
		for row in 3:
			data[o + row * 4] = t.basis.x[row]
			data[o + row * 4 + 1] = t.basis.y[row]
			data[o + row * 4 + 2] = t.basis.z[row]
			data[o + row * 4 + 3] = t.origin[row]
		data[o + 12] = c.r
		data[o + 13] = c.g
		data[o + 14] = c.b
		data[o + 15] = c.a
	return data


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
	out.append(_scatter(k, x0, z0, size, h) if k.x < 3 else [])


## Height of the drawn ground inside a tile.
static func _drawn(h: PackedFloat32Array, size: float, x: float, z: float) -> float:
	var side := QUADS + 3
	var u := clampf(x / size * QUADS, 0.0, QUADS - 0.001)
	var v := clampf(z / size * QUADS, 0.0, QUADS - 0.001)
	var c := (int(v) + 1) * side + int(u) + 1
	return lerpf(lerpf(h[c], h[c + 1], u - int(u)), lerpf(h[c + side], h[c + side + 1], u - int(u)), v - int(v))


## Grass, bushes and the boulders the wheels feel: [mesh index, packed places and colours].
func _scatter(k: Vector3i, x0: float, z0: float, size: float, h: PackedFloat32Array) -> Array:
	var lists := [[TUFT + 3 * k.x, [], []], [BUSH + 3 * k.x, [], []], [STONE, [], []]]
	var rng := RandomNumberGenerator.new()
	var cells := 1 << k.x
	for cz in cells:
		for cx in cells:
			rng.seed = hash(Vector2i(k.y * cells + cx, k.z * cells + cz))
			var w := field.regions(x0 + (cx + 0.5) * BASE, z0 + (cz + 0.5) * BASE)
			# further away the same plants, only fewer of them
			var tries := int((40 + 800 * w[WorldField.STEPPE] + 70 * w[WorldField.ROCKY] + 40 * w[WorldField.CANYON]) * [1.0, 0.40, 0.13][k.x])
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
				chance *= 1.25 * smoothstep(-0.12, 0.25, _patches.get_noise_2d(x0 + x, z0 + z))
				if luck > chance:
					continue
				var r := field.roads(x0 + x, z0 + z)
				if r.near < 5.0 or (r.near < 7.0 and s > 0.8):
					continue
				if at[WorldField.MOUNTAINS] > 0.5 and _drawn(h, size, x, z) > 80.0:
					continue
				var green := at[WorldField.STEPPE]
				var bush := luck < chance * (0.02 + 0.10 * (1.0 - green))
				var list: Array = lists[1] if bush else lists[0]
				# grass grows in company
				rng.seed = hash(Vector4(cx + k.y * cells, cz + k.z * cells, i, 1))
				for m in 1 if bush else 1 + int(rng.randf() * (3.0 + 10.0 * green)):
					var q := Vector2(x, z)
					var t := s
					if m > 0:
						q += Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 1.9
						t *= rng.randf_range(0.55, 1.05)
						q = q.clamp(Vector2.ZERO, Vector2(size, size))
					list[1].append(Transform3D(Basis(Vector3.UP, a + m * 2.4).scaled(Vector3.ONE * t), Vector3(q.x, _drawn(h, size, q.x, q.y) - 0.02, q.y)))
					list[2].append(Color(rng.randf(), green, rng.randf()))
				rng.seed = hash(Vector4(cx + k.y * cells, cz + k.z * cells, i, 2))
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
	var out := []
	for l in lists:
		if l[0] == STONE:
			if not l[1].is_empty():
				out.append([STONE, _packed(l[1], l[2])])
			continue
		var patches := []
		for i in PATCHES * PATCHES:
			patches.append([[], []])
		for i in l[1].size():
			var o: Vector3 = l[1][i].origin
			var p: Array = patches[mini(int(o.x / size * PATCHES), PATCHES - 1) + PATCHES * mini(int(o.z / size * PATCHES), PATCHES - 1)]
			p[0].append(l[1][i])
			p[1].append(l[2][i])
		for p in patches:
			if not p[0].is_empty():
				out.append([l[0], _packed(p[0], p[1])])
	return out


## One tuft: blades that lean outwards and droop, a few of them stalks with ears.
func _clump(count: int, parts: int, wide: float, luck: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = luck
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var foot := out.rotated(Vector3.UP, rng.randf_range(-1.0, 1.0)) * 0.10 * sqrt(rng.randf())
		var tall := 0.62 * rng.randf_range(0.45, 1.0)
		var lean := rng.randf_range(0.15, 0.9)
		var half := Vector3(-out.z, 0, out.x) * wide * rng.randf_range(0.7, 1.2)
		var shade := rng.randf()
		var at := func(t: float, e: float) -> void:
			var bow := lean * t * t * 0.55
			var tip := t >= 0.999
			var p := foot + out * bow * tall + Vector3.UP * tall * (t - 0.28 * lean * t * t)
			var w := Vector3.ZERO if tip else half * (1.0 - 0.6 * t) * e
			st.set_normal((Vector3.UP * (0.5 + 0.5 * bow) - out * (0.6 - t * 0.5) + half.normalized() * e * 0.4).normalized())
			st.set_color(Color(shade, t, 0.0))
			st.set_uv(Vector2(w.x, w.z))
			st.set_uv2(Vector2(foot.x, foot.z))
			st.add_vertex(p + w)
		for k in parts:
			var t0 := float(k) / parts
			var t1 := float(k + 1) / parts
			for v in [[t0, -1.0], [t0, 1.0], [t1, 1.0]] + ([] if k == parts - 1 else [[t0, -1.0], [t1, 1.0], [t1, -1.0]]):
				at.call(v[0], v[1])
	st.set_material(plants)
	return st.commit()


func _shrub(twigs: int, leaves: int, leaf: float, luck: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = luck
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2.ZERO)
	st.set_uv2(Vector2.ZERO)
	var any := func() -> Vector3: return Vector3(rng.randfn(), rng.randfn(), rng.randfn())
	for i in twigs:
		var a := rng.randf() * TAU
		var out := rng.randf_range(0.25, 1.0)
		var tip := Vector3(cos(a), 0, sin(a)) * out * 0.62 + Vector3.UP * rng.randf_range(0.30, 0.85) * sqrt(1.15 - out * out * 0.8)
		var side := tip.cross(Vector3(0.3, 1, 0.2)).normalized() * 0.006
		for v in [-side, side, tip]:
			st.set_normal(side.cross(tip).normalized())
			st.set_color(Color(0.2, clampf(v.y, 0, 1), 1.0))
			st.add_vertex(v)
		for k in leaves:
			var t := rng.randf_range(0.35, 1.0)
			var c: Vector3 = tip * t + any.call() * 0.05
			var u: Vector3 = any.call().normalized() * leaf
			var w := u.cross(any.call()).normalized() * leaf * 0.35
			st.set_normal((c.normalized() + u.cross(w).normalized() * 0.5).normalized())
			st.set_color(Color(rng.randf(), clampf(0.35 + 0.65 * t, 0, 1), 0.5))
			for v in [Vector3.ZERO, u * 0.5 + w, u, Vector3.ZERO, u, u * 0.5 - w]:
				st.add_vertex(Vector3(c.x, maxf(c.y, 0.02), c.z) + v)
	st.set_material(plants)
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
