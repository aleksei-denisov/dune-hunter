class_name Glove
extends Skeleton3D
## A gloved hand. It is built closed around a bar and opens at every joint of its fingers:
## bend(0) holds the rim, bend(1) is a flat hand. Origin in the bar, x out over the back of
## the hand, y to the wrist, thumb up along the bar (which is -z .. +z by side).

const SLANT := 0.75                                # rad, the bar runs aslant through the palm, from the first finger to the heel
const STRAIGHT := 0.62                             # rad, and the fingers of a flat hand go on in the line of the arm

var opened := -1.0
var _side := 1.0                                   # sign of "up" along z
var _pieces := []                                  # [mesh so far, line through the finger], the palm first
var _first := []                                   # number of the bone behind joint 1 of every finger


func _init(parent: Node3D, material: Material, s: float) -> void:
	_side = -s
	_build(s)
	_bind(material)
	parent.add_child(self)
	bend(0.0)


## Where on the line a point belongs, in points.
static func _place(path: Array, p: Vector3) -> float:
	var best := 1e9
	var at := 0.0
	for i in path.size() - 1:
		var way: Vector3 = path[i + 1] - path[i]
		var f := clampf((p - path[i]).dot(way) / way.length_squared(), 0.0, 1.0)
		var d := p.distance_squared_to(path[i] + way * f)
		if d < best:
			best = d
			at = i + f
	return at


static func _along(path: Array, u: float) -> Vector3:
	var j := mini(int(u), path.size() - 2)
	var a: Vector3 = path[j]
	var b: Vector3 = path[j + 1]
	return a.cubic_interpolate(b, path[j - 1] if j > 0 else a * 2.0 - b, path[j + 2] if j + 2 < path.size() else b * 2.0 - a, u - j)


## All pieces become one mesh. Every point of a finger's line but its ends is a joint; the
## leather around it goes half with the bone before and half with the one behind.
func _bind(material: Material) -> void:
	add_bone("palm")
	var skin_ := Skin.new()
	skin_.add_bind(0, Transform3D.IDENTITY)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var flat := PackedFloat32Array()          # the place in the closed hand and the side it is painted from
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	a[Mesh.ARRAY_COLOR] = PackedColorArray()
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	for piece in _pieces:
		var k: Parts = piece[0]
		var path: Array = piece[1]
		var from := get_bone_count()
		_first.append(from)
		for i in range(1, path.size() - 1):
			add_bone("joint%d" % (from + i))
			skin_.add_bind(from + i - 1, Transform3D.IDENTITY)
		var known := {}
		for i in k._v.size():
			var p := k._v[i]
			if path.is_empty():
				bones.append_array([0, 0, 0, 0])
				weights.append_array([1.0, 0.0, 0.0, 0.0])
			else:
				if not known.has(p):
					known[p] = _place(path, p)
				var u: float = known[p]
				var j := clampi(roundi(u), 1, path.size() - 2)
				var w := smoothstep(j - 0.5, j + 0.5, u)
				bones.append_array([0 if j == 1 else from + j - 2, from + j - 1, 0, 0])
				weights.append_array([1.0 - w, w, 0.0, 0.0])
			var n := (k._n[i - i % 3] + k._n[i - i % 3 + 1] + k._n[i - i % 3 + 2]).abs()
			flat.append_array([p.x, p.y, p.z, 2.0 if n.x > n.y and n.x > n.z else (3.0 if n.y > n.z else 4.0)])
		a[Mesh.ARRAY_VERTEX].append_array(k._v)
		a[Mesh.ARRAY_NORMAL].append_array(k._n)
		a[Mesh.ARRAY_COLOR].append_array(k._c)
		a[Mesh.ARRAY_TEX_UV].append_array(k._uv)
		a[Mesh.ARRAY_TEX_UV2].append_array(k._uv2)
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	a[Mesh.ARRAY_CUSTOM0] = flat
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	made.surface_set_material(0, material)
	var m := MeshInstance3D.new()
	m.mesh = made
	m.skin = skin_
	m.extra_cull_margin = 0.2
	add_child(m)
	m.skeleton = NodePath("..")


## 0 = closed around the rim .. 1 = flat.
func bend(open: float) -> void:
	if absf(open - opened) < 0.002:
		return
	opened = open
	for f in range(1, _pieces.size()):
		var path: Array = _pieces[f][1]
		var thumb := f == _pieces.size() - 1
		var so_far := Transform3D.IDENTITY
		for i in range(1, path.size() - 1):
			var a: Vector3 = (path[i] - path[i - 1]).normalized()
			var b: Vector3 = (path[i + 1] - path[i]).normalized()
			var axis := b.cross(a)
			var turn := Basis.IDENTITY
			if axis.length() > 1e-4:
				turn = Basis(axis.normalized(), b.angle_to(a) * open * (0.45 if thumb else 0.93))
			if i == 1:
				# in the line of the arm, a little spread; the thumb comes alongside
				if thumb:
					turn = Basis(Vector3.RIGHT, -0.75 * open * _side) * turn
				else:
					turn = Basis(Vector3.RIGHT, (-STRAIGHT + [0.05, 0.015, -0.025, -0.075][f - 1]) * open * _side) * turn
			so_far = so_far * Transform3D(turn, path[i] - turn * path[i])
			set_bone_pose(_first[f] + i - 1, so_far)


## Pads of the flat fingers, near their tips.
func pads() -> Vector3:
	return Vector3(0.029, -0.076 * cos(STRAIGHT), 0.076 * sin(STRAIGHT) * _side)


## Which way a flat hand points.
func points() -> Vector3:
	return Vector3(0.0, -cos(STRAIGHT), sin(STRAIGHT) * _side)


## Darker and thicker leather on the inside of a finger.
static func _two_sides(k: Parts, _i: int, q: int) -> void:
	if q < 14:
		k.use(Driver.LEATHER_DARK, 0.60)
	else:
		k.use(Driver.LEATHER, 0.62)


## One outline across the hand: u from the knuckles to the wrist, `half` its width and
## thickness. `from`..`to` are the parts of the circle to draw, `off` lies over the skin.
static func _hand_row(t: float, u: float, from := 0.0, to := TAU, off := 0.0, n := 28) -> Array:
	const SHAPE := [[0.000, 0.0330, 0.0120, 0.0400], [0.012, 0.0365, 0.0165, 0.0425], [0.030, 0.0385, 0.0185, 0.0430], [0.050, 0.0390, 0.0200, 0.0415], [0.070, 0.0385, 0.0215, 0.0375], [0.088, 0.0375, 0.0215, 0.0315], [0.106, 0.0370, 0.0205, 0.0275], [0.122, 0.0370, 0.0200, 0.0260]]
	var at := Vector2(-0.016, 0.0)      # y, z down the bar
	var way := Vector2.RIGHT
	var steps := 16
	for i in steps:
		var slant := lerpf(0.30, SLANT, smoothstep(0.0, 0.050, u * (i + 0.5) / steps))
		at += Vector2(cos(slant), sin(slant)) * u / steps
	var here := lerpf(0.30, SLANT, smoothstep(0.0, 0.050, u))
	way = Vector2(cos(here), sin(here))
	var j := 0
	while j < SHAPE.size() - 2 and u > SHAPE[j + 1][0]:
		j += 1
	var f := clampf((u - SHAPE[j][0]) / (SHAPE[j + 1][0] - SHAPE[j][0]), 0.0, 1.0)
	var x := lerpf(SHAPE[j][1], SHAPE[j + 1][1], f)
	var thick := lerpf(SHAPE[j][2], SHAPE[j + 1][2], f)
	var half := lerpf(SHAPE[j][3], SHAPE[j + 1][3], f)
	var row := []
	for i in n + 1:
		var a := lerpf(from, to, float(i) / n)
		var c := cos(a)
		var w := signf(sin(a)) * pow(absf(sin(a)), 0.75)
		# the back arches over the middle finger and falls off to the little one
		var high := signf(c) * pow(absf(c), 0.85) * (thick + off) - 0.0035 * maxf(-w, 0.0) * maxf(c, 0.0)
		# the leather gathers before the wrist and pulls towards the thumb
		high += 0.0011 * sin(u * 560.0 + 1.6 * w + 0.8 * sin(w * 4.0)) * smoothstep(0.074, 0.092, u) * maxf(c, -0.3)
		var side := w * (half + off)
		row.append(Vector3(x + high, at.x + way.y * side, (-at.y + way.x * side) * t))
	return row


## A gloved hand closed around a bar. Origin in the bar, x out over the back of the hand,
## y to the wrist, thumb up along the bar (which is -z .. +z by side).
func _build(s: float) -> void:
	var t := -s                   # sign of "up" along z
	var k := Parts.new()          # what stays with the palm
	_pieces.append([k, []])
	var rows := []
	for i in 41:
		rows.append(_hand_row(t, 0.122 * (40 - i) / 40.0, 0.0, TAU, 0.0, 40))
	# leather over the back, darker and thicker on the inside of the hand
	k.skin(rows, func(_i: int, q: int) -> void:
		if q > 11 and q < 30:
			k.use(Driver.LEATHER_DARK, 0.60)
		else:
			k.use(Driver.LEATHER, 0.62))
	var on := func(u: float, a: float, off: float) -> Vector3: return _hand_row(t, u, a, a, off, 1)[0]
	# four fingers: from the knuckles over the outer side, around the far side of the bar, tips in the palm
	for i in 4:
		k = Parts.new()
		var z: float = [0.0300, 0.0102, -0.0096, -0.0280][i] * t
		var r: float = [0.0104, 0.0108, 0.0104, 0.0092][i]
		var g: float = [0.98, 1.03, 0.99, 0.90][i]
		var shift := 0.31 * z * t        # the row of knuckles runs across the hand, not across the bar
		var path := []
		for q in [[0.0400, 0.020, 1.0], [0.0405, 0.000, 1.0], [0.0335, -0.0175, 0.75], [0.0170, -0.0270, 0.35], [-0.0030, -0.0270, 0.0], [-0.0165, -0.0205, 0.0], [-0.0230, -0.0105, 0.0]]:
			path.append(Vector3(q[0] * g, q[1] * g + shift * q[2], z))
		_pieces.append([k, path])
		k.use(Driver.LEATHER, 0.62)
		_tube(k, path, [r * 1.05, r * 1.14, r * 1.06, r * 1.08, r, r * 0.96, r * 0.88], [1.55, 1.80, 2.85, 3.10, 4.4], Vector3.BACK, func(a: int, b: int) -> void: _two_sides(k, a, b))
		# the seams along both sides of the finger, where the back meets the grip
		for e: float in [-1.0, 1.0]:
			var seam := []
			for j in 40:
				var u := lerpf(1.3, 5.9, j / 39.0)
				seam.append(_along(path, u) + Vector3(0, 0, e * (r * lerpf(1.13, 0.90, clampf((u - 1.0) / 5.0, 0.0, 1.0)) + 0.0004)))
			Driver._stitch(k, seam, 0.0026, 0.0017, 0.00042)
		# a padded cap sewn over the knuckle, and ribs of rubber on the finger behind it
		var cap := Vector3(0.0440 * g, 0.0010 + shift, z)
		k.use(Driver.LEATHER_DARK, 0.58)
		k.ball(Transform3D(Basis(Vector3.BACK, 0.35).scaled(Vector3(0.0118, 0.0150, r * 0.98)), cap), 22, 14)
		k.use(Driver.BLACK, 0.45)
		for j in 3:
			var a: Vector3 = path[1].lerp(path[2], 0.50 + 0.26 * j)
			var out := Vector3(0.93 - 0.22 * j, -0.36 - 0.22 * j, 0.0).normalized()
			k.box(Vector3(0.0030, 0.0026, r * 1.05), a + out * (r * 1.09), 0.0010, Basis(Vector3.BACK, atan2(out.y, out.x)))
	# thumb: over the near side of the bar, bent at the joint, its tip hooked on the inner side
	var thumb := [Vector3(0.0360, 0.0660, -0.036 * t), Vector3(0.0330, 0.0560, -0.012 * t), Vector3(0.0270, 0.0450, 0.012 * t), Vector3(0.0130, 0.0370, 0.029 * t), Vector3(-0.0040, 0.0305, 0.037 * t), Vector3(-0.0170, 0.0215, 0.040 * t)]
	k = Parts.new()
	_pieces.append([k, thumb])
	k.use(Driver.LEATHER, 0.62)
	_tube(k, thumb, [0.0165, 0.0165, 0.0143, 0.0126, 0.0118, 0.0102], [1.55, 1.75, 2.85, 3.05, 3.25])
	# a second layer where it rubs on the rim, sewn on
	var over := Vector3(0.10, 0.88, 0.46 * t).normalized()
	var patch := []
	var hem := [[], []]
	for i in 15:
		var u := lerpf(3.35, 4.75, i / 14.0)
		var j := int(u)
		var c: Vector3 = thumb[j].lerp(thumb[j + 1], u - j)
		var way: Vector3 = (thumb[j + 1] - thumb[j]).normalized()
		var rr := lerpf([0.0165, 0.0165, 0.0143, 0.0126, 0.0118, 0.0102][j], [0.0165, 0.0143, 0.0126, 0.0118, 0.0102, 0.0102][j], u - j)
		var top := (over - way * over.dot(way)).normalized()
		var across := way.cross(top)
		var row := []
		var wide := 1.05 * sqrt(maxf(1.0 - pow(absf(i / 7.0 - 1.0), 4.0), 0.03))
		for q in 11:
			var a := lerpf(-wide, wide, q / 10.0)
			row.append(c + (top * cos(a) + across * sin(a)) * (rr + 0.0011 - 0.0012 * pow(absf(q / 5.0 - 1.0), 6.0)))
		patch.append(row)
		for e in 2:
			var a := wide * (0.80 if e == 0 else -0.80)
			hem[e].append(c + (top * cos(a) + across * sin(a)) * (rr + 0.0012))
	k.use(Driver.LEATHER_DARK, 0.58)
	k.skin(patch)
	Driver._stitch(k, hem[0], 0.0028, 0.0018, 0.0005)
	Driver._stitch(k, hem[1], 0.0028, 0.0018, 0.0005)
	# the skin between it and the first finger
	k = _pieces[0][0]
	k.use(Driver.LEATHER, 0.62)
	_tube(k, [Vector3(0.0340, 0.044, 0.000), Vector3(0.0340, 0.032, 0.016 * t), Vector3(0.0370, 0.014, 0.028 * t)], [0.0180, 0.0155, 0.0115])
	# the cushion under the roots of the fingers rounds off the palm
	k.use(Driver.LEATHER_DARK, 0.60)
	var pad := []
	for a: float in [-1.45, -0.9, -0.3, 0.3, 0.9, 1.45]:
		var l: Vector3 = on.call(0.004, a, 0.0)
		var m: Vector3 = on.call(0.004, PI - a, 0.0)
		pad.append((l + m) * 0.5)
	pad.push_front(pad[0] * 1.03 - pad[1] * 0.03)
	_tube(k, pad, [0.0060, 0.0105, 0.0128, 0.0132, 0.0130, 0.0122, 0.0095])
	# airy knit over the back, edged with piping, with three moulded bars that taper to the wrist
	k.use(Driver.KNIT, 0.92)
	rows = []
	for i in 13:
		rows.append(_hand_row(t, lerpf(0.076, 0.026, i / 12.0), -0.98, 0.80, 0.0010, 18))
	k.skin(rows)
	var edge := []
	for i in 41:
		var v := i / 10.0
		var side := int(v)
		var f := v - side
		var u: float = [lerpf(0.026, 0.076, f), 0.076, lerpf(0.076, 0.026, f), 0.026, 0.026][side]
		var a: float = [-0.98, lerpf(-0.98, 0.80, f), 0.80, lerpf(0.80, -0.98, f), -0.98][side]
		edge.append(on.call(u, a, 0.0010))
	k.use(Color(0.50, 0.070, 0.050, 0.9), 0.60)
	k.pipe(edge, 0.0011, 0.0, 7)
	for i in 3:
		var mid: float = [-0.56, -0.08, 0.40][i]
		var bar := []
		for j in 11:
			var v := j / 10.0
			var wide := 0.125 * pow(maxf(1.0 - pow(absf(2.0 * v - 1.0), 4.0), 0.0), 0.5) * lerpf(1.0, 0.72, v)
			var row := []
			for q in 9:
				var w := q / 4.0 - 1.0
				row.append(on.call(lerpf(0.032, 0.070, v), mid * lerpf(1.0, 0.80, v) + wide * w, 0.0008 + 0.0030 * sqrt(maxf(1.0 - w * w, 0.0)) * sin(PI * lerpf(0.06, 0.94, v))))
			bar.append(row)
		k.use(Driver.BLACK, 0.42)
		k.skin(bar)
	# seams of the leather beside the knit
	for a: float in [-1.12, 0.94]:
		var line := []
		for i in 24:
			line.append(on.call(lerpf(0.020, 0.090, i / 23.0), a, 0.0004))
		Driver._stitch(k, line, 0.0030, 0.0019, 0.0005)


## A soft tube through the points with its own radius at each, round at the far end.
## `creases` = places (point number and part of the way to the next) where a finger bends.
static func _tube(k: Parts, points: Array, radii: Array, creases := [], across := Vector3.ZERO, paint := Callable()) -> void:
	const FINE := 9
	var rows := []
	var shades := []
	var steps := (points.size() - 1) * FINE
	var side := Vector3.ZERO
	for i in steps + 6:
		var u := minf(float(i) / FINE, points.size() - 1.0)
		var j := mini(int(u), points.size() - 2)
		var f := u - j
		var a: Vector3 = points[j]
		var b: Vector3 = points[j + 1]
		var before: Vector3 = points[j - 1] if j > 0 else a * 2.0 - b
		var after: Vector3 = points[j + 2] if j + 2 < points.size() else b * 2.0 - a
		var c := a.cubic_interpolate(b, before, after, f)
		var way := (a.cubic_interpolate(b, before, after, minf(f + 0.05, 1.0)) - a.cubic_interpolate(b, before, after, f - 0.05)).normalized()
		var r := lerpf(radii[j], radii[j + 1], f)
		var dent := 0.0
		for at: float in creases:
			dent += exp(-pow((u - at) / 0.085, 2.0))
		r *= 1.0 - 0.075 * dent
		if i > steps:                   # the tip
			var w := (i - steps) / 5.0 * PI / 2.0
			c += way * r * sin(w)
			r = maxf(r * cos(w), 0.0002)
		side = (side - way * side.dot(way)) if i > 0 else (way.cross(Vector3(0.31, 0.52, 0.79)) if across == Vector3.ZERO else across - way * across.dot(way))
		side = side.normalized()
		var up := way.cross(side)
		var row := []
		var shade := []
		for q in 29:
			var v := TAU * (q % 28) / 28
			row.append(c + (side * cos(v) + up * sin(v)) * r)
			shade.append(1.0 - 0.38 * minf(dent, 1.0))
		rows.append(row)
		shades.append(shade)
	k.skin(rows, paint, shades)
