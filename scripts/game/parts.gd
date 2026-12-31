class_name Parts
extends RefCounted
## Builds one mesh out of pipes, turned parts and rounded boxes. Colour, roughness and
## metal are stored in the vertices, so a whole assembly is one mesh with one material.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()       # roughness, metal
var _uv2 := PackedVector2Array()      # how much dust sticks (-1 .. 1), lamp (1 = shines when lit)
var _color := Color.WHITE
var _finish := Vector2(0.5, 0.0)
var _extra := Vector2.ZERO


func use(color: Color, rough := 0.5, metal := 0.0, dusty := 0.0, lamp := 0.0) -> Parts:
	_color = color.srgb_to_linear()
	_finish = Vector2(rough, metal)
	_extra = Vector2(dusty, lamp)
	return self


## shade = brightness at the three corners
func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, shade := Vector3.ONE) -> void:
	var flat := (b - a).cross(c - a)
	if flat.length_squared() < 1e-16:
		return
	# clockwise seen from outside
	if flat.dot(na + nb + nc) > 0.0:
		shade = Vector3(shade.x, shade.z, shade.y)
		_v.append_array([a, c, b])
		_n.append_array([na, nc, nb])
	else:
		_v.append_array([a, b, c])
		_n.append_array([na, nb, nc])
	for i in 3:
		_c.append(Color(_color.r * shade[i], _color.g * shade[i], _color.b * shade[i], _color.a))
		_uv.append(_finish)
		_uv2.append(_extra)


func quad(p: Array, n: Array) -> void:
	tri(p[0], p[1], p[2], n[0], n[1], n[2])
	tri(p[0], p[2], p[3], n[0], n[2], n[3])


## Frame with y from a to b.
static func along(a: Vector3, b: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), a)


## A bent pipe through the points; corners get a radius of about `bend`.
func pipe(points: Array, r := 0.022, bend := 0.08, sides := 10) -> void:
	var path: Array[Vector3] = [points[0]]
	for i in range(1, points.size() - 1):
		var at: Vector3 = points[i]
		var before: Vector3 = points[i - 1] - at
		var after: Vector3 = points[i + 1] - at
		var d := minf(bend, minf(before.length(), after.length()) * 0.45)
		if d < 0.004:
			path.append(at)
			continue
		var p := at + before.normalized() * d
		var q := at + after.normalized() * d
		for k in 6:
			var t := k / 5.0
			path.append(p.lerp(at, t).lerp(at.lerp(q, t), t))
	path.append(points[-1])
	var rings := []
	var normals := []
	var side := along(path[0], path[1]).basis.x
	for i in path.size():
		var dir := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - dir * side.dot(dir)).normalized()
		var up := dir.cross(side)
		var ring := []
		var ns := []
		for k in sides + 1:
			var a := k * TAU / sides
			var n := side * cos(a) + up * sin(a)
			ns.append(n)
			ring.append(path[i] + n * r)
		rings.append(ring)
		normals.append(ns)
	for i in path.size() - 1:
		for k in sides:
			quad([rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]],
					[normals[i][k], normals[i][k + 1], normals[i + 1][k + 1], normals[i + 1][k]])
	for e in [[0, 1], [path.size() - 1, path.size() - 2]]:
		var out: Vector3 = (path[e[0]] - path[e[1]]).normalized()
		for k in sides:
			tri(path[e[0]], rings[e[0]][k], rings[e[0]][k + 1], out, out, out)


## A turned part: profile of (height along y, radius) pairs.
func lathe(profile: Array, xf := Transform3D.IDENTITY, seg := 18, smooth_all := false) -> void:
	var slopes := []
	for i in profile.size() - 1:
		var d: Vector2 = profile[i + 1] - profile[i]
		slopes.append(Vector2(-d.y, d.x).normalized())       # (along y, outwards)
	for i in profile.size() - 1:
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[i + 1]
		if p.is_equal_approx(q):
			continue
		var np: Vector2 = slopes[i]
		var nq: Vector2 = slopes[i]
		if i > 0 and (smooth_all or slopes[i - 1].dot(slopes[i]) > 0.75):
			np = (slopes[i - 1] + slopes[i]).normalized()
		if i < slopes.size() - 1 and (smooth_all or slopes[i + 1].dot(slopes[i]) > 0.75):
			nq = (slopes[i + 1] + slopes[i]).normalized()
		for k in seg:
			var a := Vector3(cos(k * TAU / seg), 0, sin(k * TAU / seg))
			var b := Vector3(cos((k + 1) * TAU / seg), 0, sin((k + 1) * TAU / seg))
			quad([xf * (a * p.y + Vector3.UP * p.x), xf * (b * p.y + Vector3.UP * p.x), xf * (b * q.y + Vector3.UP * q.x), xf * (a * q.y + Vector3.UP * q.x)],
					[_turn(xf, a, np), _turn(xf, b, np), _turn(xf, b, nq), _turn(xf, a, nq)])


static func _turn(xf: Transform3D, out: Vector3, n: Vector2) -> Vector3:
	return (xf.basis * (out * n.y + Vector3.UP * n.x)).normalized()


## A plain cylinder from a to b with softened edges.
func rod(a: Vector3, b: Vector3, r: float, seg := 14, r2 := -1.0) -> void:
	var l := a.distance_to(b)
	var e := minf(r * 0.12, l * 0.2)
	var s := r if r2 < 0.0 else r2
	lathe([Vector2(0, 0), Vector2(0, r - e), Vector2(e, r), Vector2(l - e, s), Vector2(l, s - e), Vector2(l, 0)], along(a, b), seg)


func box(size: Vector3, at: Vector3, bevel := 0.012, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.95)
	var xf := Transform3D(turn, at)
	# every corner has three points, one on each face
	var p := func(s: Vector3, axis: int) -> Vector3:
		var q := Vector3(h.x - b, h.y - b, h.z - b)
		q[axis] = h[axis]
		return xf * (q * s)
	var nrm := func(s: Vector3, axis: int) -> Vector3:
		var q := Vector3.ZERO
		q[axis] = s[axis]
		return turn * q
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for e: float in [-1.0, 1.0]:
			var pts := []
			for c in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var s := Vector3.ONE
				s[axis] = e
				s[u] = c[0]
				s[w] = c[1]
				pts.append(p.call(s, axis))
			var n: Vector3 = nrm.call(Vector3.ONE * e, axis)
			quad(pts, [n, n, n, n])
			for f: float in [-1.0, 1.0]:        # the edge between the faces `axis` and `u`, running along w
				var s0 := Vector3.ONE
				s0[axis] = e
				s0[u] = f
				s0[w] = -1.0
				var s1 := s0
				s1[w] = 1.0
				var na: Vector3 = nrm.call(s0, axis)
				var nu: Vector3 = nrm.call(s0, u)
				quad([p.call(s0, axis), p.call(s1, axis), p.call(s1, u), p.call(s0, u)], [na, na, nu, nu])
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var s := Vector3(sx, sy, sz)
				tri(p.call(s, 0), p.call(s, 1), p.call(s, 2), nrm.call(s, 0), nrm.call(s, 1), nrm.call(s, 2))


## An egg. xf scales and places a ball of radius 1; from .. to cut it along y (-1 .. 1).
func ball(xf: Transform3D, seg := 16, rings := 10, from := -1.0, to := 1.0) -> void:
	var nb := xf.basis.inverse().transposed()
	for i in rings:
		var a0 := lerpf(asin(from), asin(to), i / float(rings))
		var a1 := lerpf(asin(from), asin(to), (i + 1) / float(rings))
		for k in seg:
			var q := []
			for c in [[a0, k], [a0, k + 1], [a1, k + 1], [a1, k]]:
				var t: float = c[1] * TAU / seg
				q.append(Vector3(cos(c[0]) * cos(t), sin(c[0]), cos(c[0]) * sin(t)))
			quad(q.map(func(x): return xf * x), q.map(func(x): return (nb * x).normalized()))


## A skin over a row of outlines with the same number of points. Outlines that end where they
## began are closed without a seam. `paint` (row, column) may change use() for each patch,
## `shades` holds a brightness for every point.
func skin(rows: Array, paint := Callable(), shades := []) -> void:
	var ns := []
	var middle := Vector3.ZERO
	var many: int = rows[0].size()
	var closed := true
	for r in rows:
		closed = closed and r[0].distance_to(r[-1]) < 1e-5
		for q in r:
			middle += q / (rows.size() * many)
	var outward := 0.0
	for i in rows.size():
		var line := []
		var before: Array = rows[maxi(i - 1, 0)]
		var after: Array = rows[mini(i + 1, rows.size() - 1)]
		var here: Array = rows[i]
		if closed:
			middle = Vector3.ZERO
			for k in many - 1:
				middle += here[k] / (many - 1)
		for k in many:
			var du: Vector3 = after[k] - before[k]
			var dv: Vector3
			if closed:
				dv = here[1 if k == many - 1 else k + 1] - here[many - 2 if k == 0 else k - 1]
			else:
				dv = here[mini(k + 1, many - 1)] - here[maxi(k - 1, 0)]
			var n := du.cross(dv).normalized()
			if closed:
				outward += n.dot(here[k] - middle)
				line.append(n)
			else:
				line.append(n if n.dot(here[k] - middle) >= 0.0 else -n)
		ns.append(line)
	if closed and outward < 0.0:
		for line in ns:
			for k in many:
				line[k] = -line[k]
	for i in rows.size() - 1:
		for k in many - 1:
			if paint.is_valid():
				paint.call(i, k)
			var a := Vector3.ONE
			var b := Vector3.ONE
			if not shades.is_empty():
				a = Vector3(shades[i][k], shades[i][k + 1], shades[i + 1][k + 1])
				b = Vector3(shades[i][k], shades[i + 1][k + 1], shades[i + 1][k])
			tri(rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], ns[i][k], ns[i][k + 1], ns[i + 1][k + 1], a)
			tri(rows[i][k], rows[i + 1][k + 1], rows[i + 1][k], ns[i][k], ns[i + 1][k + 1], ns[i + 1][k], b)


## A ring of radius R around the y axis of xf.
func ring(xf: Transform3D, radius: float, r: float, seg := 28, sides := 8) -> void:
	for i in seg:
		for k in sides:
			var q := []
			var n := []
			for c in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
				var out := Vector3(cos(c[0] * TAU / seg), 0, sin(c[0] * TAU / seg))
				var m := out * cos(c[1] * TAU / sides) + Vector3.UP * sin(c[1] * TAU / sides)
				q.append(xf * (out * radius + m * r))
				n.append((xf.basis * m).normalized())
			quad(q, n)


## A spring of height 1 along y, made to be drawn `drawn` metres long.
func coil(radius: float, wire: float, turns: float, drawn: float) -> void:
	var steps := int(turns * 14)
	var sides := 6
	var at := func(i: int, k: int) -> Array:
		var a := i * TAU / 14.0
		var out := Vector3(cos(a), 0, sin(a))
		var m := out * cos(k * TAU / sides) + Vector3.UP * sin(k * TAU / sides)
		return [out * radius + Vector3(m.x * wire, float(i) / steps + m.y * wire / drawn, m.z * wire), m]
	for i in steps:
		for k in sides:
			var q := [at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1), at.call(i, k + 1)]
			quad(q.map(func(x): return x[0]), q.map(func(x): return x[1]))


## Cut long triangles until no edge is longer than `most`: what is to be bent needs points between
## its ends. Neighbours cut their common edge in the same place, so no gaps open.
func split(most: float) -> Parts:
	var todo := range(_v.size() / 3)
	while not todo.is_empty():
		var t: int = todo.pop_back() * 3
		var k := 0
		var long := 0.0
		for e in 3:
			var l := _v[t + e].distance_squared_to(_v[t + (e + 1) % 3])
			if l > long:
				long = l
				k = e
		if long <= most * most:
			continue
		var a := t + k
		var b := t + (k + 1) % 3
		var c := t + (k + 2) % 3
		var v := (_v[a] + _v[b]) * 0.5
		var n := (_n[a] + _n[b]).normalized()
		var col := _c[a].lerp(_c[b], 0.5)
		# the new one takes middle, b, c; the old one keeps a, middle, c
		_v.append_array([v, _v[b], _v[c]])
		_n.append_array([n, _n[b], _n[c]])
		_c.append_array([col, _c[b], _c[c]])
		for i in 3:
			_uv.append(_uv[t])
			_uv2.append(_uv2[t])
		_v[b] = v
		_n[b] = n
		_c[b] = col
		todo.append(t / 3)
		todo.append(_v.size() / 3 - 1)
	return self


func triangles() -> int:
	return _v.size() / 3


func mesh(material: Material) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.index()
	return _graded(st.commit_to_arrays(), material, 0, [])


## Corners that faces share are worked out once, and from further away, where it would not be
## seen, the engine draws the same shape with fewer triangles.
static func shared(a: Array, format: int, material: Material) -> ArrayMesh:
	var loose := ArrayMesh.new()
	loose.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, format)
	var st := SurfaceTool.new()
	st.create_from(loose, 0)
	st.index()
	return _graded(st.commit_to_arrays(), material, format, [])


static func _graded(arrays: Array, material: Material, format: int, bones: Array) -> ArrayMesh:
	var m := ImporterMesh.new()
	m.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, "", format)
	if arrays[Mesh.ARRAY_INDEX] != null and arrays[Mesh.ARRAY_INDEX].size() > 600:
		m.generate_lods(25.0, 60.0, bones)
	return m.get_mesh()


## An arm or a leg in one piece: built straight along y from 0, it bends at y = joint.
## Two bones without parents; their poses are the frames of the two halves.
func limb(parent: Node3D, material: Material, joint: float, soft := 0.06) -> Skeleton3D:
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var straight := PackedFloat32Array()      # where the cloth was before it was bent
	for p in _v:
		var w := smoothstep(joint - soft, joint + soft, p.y)
		bones.append_array([0, 1, 0, 0])
		weights.append_array([1.0 - w, w, 0.0, 0.0])
		straight.append_array([p.x, p.y, p.z, 1.0])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	a[Mesh.ARRAY_CUSTOM0] = straight
	var format := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var made := shared(a, format, material)
	var bent := Skeleton3D.new()
	parent.add_child(bent)
	var skin_ := Skin.new()
	for i in 2:
		bent.add_bone("half%d" % i)
		skin_.add_bind(i, Transform3D(Basis.IDENTITY, Vector3(0, -joint * i, 0)))
	var m := MeshInstance3D.new()
	m.mesh = made
	m.skin = skin_
	m.extra_cull_margin = 1.0
	bent.add_child(m)
	m.skeleton = NodePath("..")
	return bent


func node(parent: Node3D, material: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh(material)
	parent.add_child(m)
	return m
