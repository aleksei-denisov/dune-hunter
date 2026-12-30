class_name ForestView
extends Node3D
## Draws the forest: full trees close by, two crossed pictures of them further away, and dead
## grass around the camera. Trees that have been run over tip over and stay down.

const PART := 48.0            # m, trees drawn together
const NEAR := 62.0            # m, full trees up to here
const PATCH := 12.0           # m of grass made at once
const GRASS := 42.0           # m around the camera

var forest: Forest
var map: BogMap
var _falling: Array = []
var _many := {}               # [kind, part] -> [near MultiMesh, far MultiMesh]
var _patches := {}
var _tuft: ArrayMesh
var _jobs := {}


func _init(trees: Forest, grain: Texture2D) -> void:
	forest = trees
	map = trees.map
	var skins := []
	for k in [["twigs", "birch_far", Vector3(0.3, 0.28, 0.25), 1.0, 0.35], ["bough", "spruce_far", Vector3(0.085, 0.062, 0.048), 0.0, 0.55], ["twigs", "birch_far", Vector3(0.12, 0.11, 0.10), 0.0, 0.35], ["twigs", "twigs", Vector3(0.09, 0.07, 0.06), 0.0, 0.35]]:
		var both := []
		for i in 2:
			var m := ShaderMaterial.new()
			m.shader = load("res://scripts/crawler/tree.gdshader")
			m.set_shader_parameter("card", load("res://assets/textures/%s.png" % k[i]))
			m.set_shader_parameter("grain", grain)
			m.set_shader_parameter("bark", k[2])
			m.set_shader_parameter("white", k[3])
			m.set_shader_parameter("soft", k[4])
			both.append(m)
		skins.append(both)
	var full := [_birch(skins[0][0]), _spruce(skins[1][0]), _snag(skins[2][0]), _sapling(skins[3][0])]
	var flat := [_crossed(0.25, skins[0][1]), _crossed(0.25, skins[1][1]), full[2], _crossed(0.5, skins[3][1])]
	var groups := {}
	for t in forest.all:
		var key := Vector3i(t.kind, floori(t.x / PART), floori(t.z / PART))
		if not groups.has(key):
			groups[key] = []
		t.tag = groups[key].size()
		groups[key].append(t)
	for key: Vector3i in groups:
		var pair := []
		for far in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = (flat if far else full)[key.x]
			mm.instance_count = groups[key].size()
			for t: Forest.Stem in groups[key]:
				mm.set_instance_transform(t.tag, _stand(t))
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			var reach := 110.0 if key.x == Forest.SAPLING else 900.0
			if far == 0:
				node.visibility_range_end = NEAR if key.x != Forest.SNAG else 160.0
				node.visibility_range_end_margin = 3.0
			else:
				if key.x == Forest.SNAG:
					node.free()
					pair.append(null)
					continue
				node.visibility_range_begin = NEAR
				node.visibility_range_begin_margin = 3.0
				node.visibility_range_end = reach
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			pair.append(mm)
		_many[key] = pair
	_tuft = _straw(grain)


static func _stand(t: Forest.Stem) -> Transform3D:
	var b := Basis(Vector3.UP, t.turn).scaled(Vector3.ONE * t.tall)
	if t.fell > 0.0:
		var axis := Vector3.UP.cross(t.way).normalized()
		b = Basis(axis, t.fell) * b
	return Transform3D(b, Vector3(t.x, t.y - 0.08, t.z))


func fell(t: Forest.Stem) -> void:
	t.fell = 0.02
	_falling.append([t, 0.35])


func live(dt: float, eye: Vector3) -> void:
	for f in _falling:
		var t: Forest.Stem = f[0]
		var lies := 1.50 if t.kind != Forest.SAPLING else 1.42
		f[1] += (0.6 + 9.0 / t.tall * sin(t.fell)) * dt
		t.fell += f[1] * dt
		if t.fell > lies:
			t.fell = lies
			f[1] *= -0.12
			if absf(f[1]) < 0.05:
				f[0] = null
		var pair: Array = _many[Vector3i(t.kind, floori(t.x / PART), floori(t.z / PART))]
		for mm in pair:
			if mm:
				mm.set_instance_transform(t.tag, _stand(t))
	_falling = _falling.filter(func(f): return f[0] != null)
	_grow(eye)


# --- meshes, 1 m tall ---------------------------------------------------------------

static func _trunk(st: SurfaceTool, r: float, tall: float, bend: float, sides := 7, rings := 7) -> void:
	var at := func(i: int, k: int) -> void:
		var t := float(i) / rings
		var a := float(k) / sides * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var flare := 1.0 + 0.55 * exp(-t * 28.0)
		st.set_normal(out)
		st.set_color(Color(0.0, t, t * t))
		st.set_uv(Vector2(float(k) / sides, t * tall * 14.0))
		st.add_vertex(Vector3(bend * t * t, t * tall, 0) + out * r * flare * (1.0 - 0.93 * t))
	for i in rings:
		for k in sides:
			for v in [[i, k], [i, k + 1], [i + 1, k + 1], [i, k], [i + 1, k + 1], [i + 1, k]]:
				at.call(v[0], v[1])


## A picture that stands on its lower edge at `foot`, grows along `way`, sagging by `droop`.
static func _card(st: SurfaceTool, foot: Vector3, way: Vector3, side: Vector3, long: float, wide: float, droop: float, shade: float, turned := false) -> void:
	var n := way.cross(side).normalized()
	if n.y < 0.0:
		n = -n
	var rows := []
	for i in 3:
		var t := i / 2.0
		var c := foot + way * long * t + Vector3.DOWN * droop * t * t
		rows.append([c - side * wide * 0.5, c + side * wide * 0.5, t])
	for i in 2:
		for v in [[i, 0], [i, 1], [i + 1, 1], [i, 0], [i + 1, 1], [i + 1, 0]]:
			var t: float = rows[v[0]][2]
			st.set_normal(n)
			st.set_color(Color(1.0, clampf(shade + 0.35 * t, 0.0, 1.0), 0.3 + foot.y))
			st.set_uv(Vector2(v[1], t if turned else 1.0 - t))
			st.add_vertex(rows[v[0]][v[1]])


static func _birch(skin: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 0.0105, 1.0, 0.03)
	for i in 34:
		var t := lerpf(0.24, 0.97, pow(i / 33.0, 0.85))
		var a := i * 2.4 + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0, sin(a))
		var way := (out * rng.randf_range(0.55, 0.9) + Vector3.UP).normalized()
		var side := way.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.4), rng.randf_range(-1, 1))).normalized()
		var long := (0.30 * (1.08 - t) + 0.075) * rng.randf_range(0.8, 1.2)
		_card(st, Vector3(0.03 * t * t, t, 0), way, side, long, long, long * 0.10, 0.55)
	st.set_material(skin)
	return st.commit()


static func _spruce(skin: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 0.0115, 0.99, 0.0)
	for i in 74:
		var t := lerpf(0.07, 0.965, pow(i / 73.0, 0.9))
		var a := i * 2.39996 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var long := (0.205 * pow(1.0 - t, 0.8) + 0.028) * rng.randf_range(0.7, 1.12)
		var way := (out + Vector3.UP * lerpf(-0.10, 0.55, t)).normalized()
		_card(st, Vector3(0, t, 0) + out * 0.004, way, out.cross(Vector3.UP).normalized().rotated(way, rng.randf_range(-0.35, 0.35)), long, long * 0.72, long * lerpf(0.42, 0.1, t), 0.30, true)
	st.set_material(skin)
	return st.commit()


static func _snag(skin: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 0.019, 1.0, 0.07, 7, 6)
	for i in 5:
		var a := i * 2.1
		var way := Vector3(cos(a), 0.45, sin(a)).normalized()
		_card(st, Vector3(0.02, 0.45 + i * 0.1, 0), way, way.cross(Vector3.UP).normalized(), 0.20, 0.12, 0.03, 0.4)
	st.set_material(skin)
	return st.commit()


static func _sapling(skin: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 0.0075, 0.8, 0.05, 5, 4)
	for i in 7:
		var a := i * 2.3
		var out := Vector3(cos(a), 0, sin(a))
		var way := (out * 0.5 + Vector3.UP).normalized()
		_card(st, Vector3(0.02, 0.10 + i * 0.09, 0), way, out.cross(Vector3.UP).normalized(), 0.46 - i * 0.02, 0.40, 0.03, 0.5)
	st.set_material(skin)
	return st.commit()


static func _crossed(half: float, skin: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 2:
		var side := Vector3(cos(i * PI * 0.5), 0, sin(i * PI * 0.5))
		var n := side.cross(Vector3.UP)
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_normal(n)
			st.set_color(Color(1.0, 0.45 + 0.4 * v[1], 0.0))
			st.set_uv(Vector2(0.5 + 0.5 * v[0], 1.0 - v[1]))
			st.add_vertex(side * v[0] * half + Vector3.UP * v[1])
	st.set_material(skin)
	return st.commit()


# --- dead grass ----------------------------------------------------------------------

func _straw(_grain: Texture2D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var side := Vector3(cos(i * PI / 3.0), 0, sin(i * PI / 3.0))
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(1, v[1], 0))
			st.set_uv(Vector2(0.5 + 0.5 * v[0], 1.0 - v[1]))
			st.add_vertex(side * v[0] * 0.5 + Vector3.UP * v[1])
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/crawler/straw.gdshader")
	m.set_shader_parameter("card", load("res://assets/textures/straw.png"))
	st.set_material(m)
	return st.commit()


## The grass lies where the tracks went: it reads the same picture of the ruts as the ground.
func share_ruts(ground: ShaderMaterial) -> void:
	var m := _tuft.surface_get_material(0) as ShaderMaterial
	m.set_shader_parameter("t_rut", ground.get_shader_parameter("t_rut"))


func _grow(eye: Vector3) -> void:
	for k in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[k][0]):
			WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
			var data: PackedFloat32Array = _jobs[k][1][0]
			_jobs.erase(k)
			_patches[k] = null
			if data.size() > 0:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = _tuft
				mm.instance_count = data.size() / 12
				mm.buffer = data
				var node := MultiMeshInstance3D.new()
				node.multimesh = mm
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				_patches[k] = node
			break
	var c := Vector2i(floori(eye.x / PATCH), floori(eye.z / PATCH))
	var r := int(GRASS / PATCH) + 1
	for k: Vector2i in _patches.keys():
		if absi(k.x - c.x) > r + 1 or absi(k.y - c.y) > r + 1:
			if _patches[k]:
				_patches[k].queue_free()
			_patches.erase(k)
	if _jobs.size() >= 2:
		return
	for ring in r + 1:
		for j in range(-ring, ring + 1):
			for i in range(-ring, ring + 1):
				if maxi(absi(i), absi(j)) != ring:
					continue
				var k := c + Vector2i(i, j)
				if _patches.has(k) or _jobs.has(k):
					continue
				var out := []
				_jobs[k] = [WorkerThreadPool.add_task(_seed.bind(k, out)), out]
				if _jobs.size() >= 2:
					return


func _seed(k: Vector2i, out: Array) -> void:
	var data := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	for i in 380:
		var x := (k.x + rng.randf()) * PATCH
		var z := (k.y + rng.randf()) * PATCH
		var s := rng.randf_range(0.22, 0.62)
		var a := rng.randf() * TAU
		var luck := rng.randf()
		if x < 1.0 or z < 1.0 or x > BogMap.SIZE - 1.0 or z > BogMap.SIZE - 1.0:
			continue
		var h := map.virgin(x, z)
		var worn := map._mix(map.worn, x, z)
		var mud := map.deep(x, z)
		if h < 0.10 or (mud > 0.36 and map.liquid(x, z) > 0.55 and luck > 0.30) or map.rock(x, z) > 0.4 or worn > 0.35:
			continue
		var many := 0.45 + 1.1 * map._mid.get_noise_2d(x * 1.7 + 50.0, z * 1.7) + 0.5 * smoothstep(1.6, 0.3, h)
		if luck > many:
			continue
		if h < 1.0 or mud > 0.36:
			s *= 1.7                  # sedge along the water
		var c := cos(a) * s
		var d := sin(a) * s
		data.append_array([c, 0.0, d, x, 0.0, s * 0.85, 0.0, h - 0.03, -d, 0.0, c, z])
	out.append(data)


func _exit_tree() -> void:
	for k in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
	_jobs.clear()
