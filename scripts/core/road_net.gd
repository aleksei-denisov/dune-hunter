class_name RoadNet
extends RefCounted
## Endless random road network, made on the fly.
##
## Every cell of a coarse grid may hold one junction, somewhere inside it. Two
## junctions are joined if no third one is closer to both of them, which gives a
## natural looking net of three-way junctions and long bends; some of the links
## are dropped, so there are dead ends and wide empty country. A road
## winds from one junction to the next; opposite roads run through a junction
## without a corner. Junctions that are both "paved" are joined by asphalt.
##
## Nothing here depends on the order of asking. Worker threads call it too, the
## caches are guarded by a mutex.

const CELL := 1500.0          # m
const STEP := 8.0             # m between points of a road
const COARSE := 8             # points between two coarse ones
const BLOCK := 128.0          # m, the size of the squares that know their roads
const NEAR := 300.0           # m, farther away a road does not matter
enum {NO_ROAD, DIRT, ASPHALT}


## One road between two junctions.
class Edge extends RefCounted:
	var from: Vector2i         # cells of its junctions
	var to: Vector2i
	var kind := DIRT
	var ox := 0.0              # double precision origin, points are relative to it
	var oz := 0.0
	var pts := PackedVector2Array()
	var dirs := PackedVector2Array()
	var step := STEP
	var length := 0.0
	var ways := [0, 0]         # how many roads meet at its ends
	var box := Rect2()
	var heights := PackedFloat64Array()   # filled in by WorldField

	func point(t: float) -> Vector2:
		var u := clampf(t / step, 0.0, pts.size() - 1.001)
		var i := int(u)
		var c := pts[i].lerp(pts[i + 1], u - i)
		# straight on past the ends
		if t < 0.0:
			c += dirs[0] * t
		elif t > length:
			c += dirs[-1] * (t - length)
		return Vector2(ox + c.x, oz + c.y)


## The roads near one point.
class Hit extends RefCounted:
	var near := NEAR                    # m to the closest one
	var edges: Array[Edge] = []
	var lat := PackedFloat64Array()     # m to the right of its middle line
	var along := PackedFloat64Array()   # m from its start, outside 0 .. length past the ends
	var dist := PackedFloat64Array()


static var NOTHING := Hit.new()
var _seed := 0
var _links := {}
var _edges := {}
var _blocks := {}
var _lock := Mutex.new()


func _init(world_seed: int) -> void:
	_seed = world_seed


func _dice(a: int, b: int, c: int, d: int, salt: int) -> float:
	return float(absi(hash([a, b, c, d, _seed + salt])) % 100003) / 100003.0


## The junction of a cell, relative to `base` cells; INF if it has none.
func _node(c: Vector2i, base: Vector2i) -> Vector2:
	if _dice(c.x, c.y, 0, 0, 40) < 0.13:
		return Vector2.INF
	return Vector2(c.x - base.x + 0.08 + 0.84 * _dice(c.x, c.y, 0, 0, 41), c.y - base.y + 0.08 + 0.84 * _dice(c.x, c.y, 0, 0, 42)) * CELL


static func _before(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)


## Cells whose junctions are joined to this one.
func links(c: Vector2i) -> Array:
	_lock.lock()
	var have = _links.get(c)
	_lock.unlock()
	if have != null:
		return have
	var out := []
	var here := _node(c, c)
	if here != Vector2.INF:
		var around := {}
		for y in range(-4, 5):
			for x in range(-4, 5):
				var n := _node(c + Vector2i(x, y), c)
				if n != Vector2.INF and (x != 0 or y != 0):
					around[c + Vector2i(x, y)] = n
		for k in around:
			var d: Vector2i = k - c
			if maxi(absi(d.x), absi(d.y)) > 2:
				continue
			var there: Vector2 = around[k]
			var r2 := here.distance_squared_to(there)
			var free := true
			for m in around:
				if m != k and maxf(here.distance_squared_to(around[m]), there.distance_squared_to(around[m])) < r2:
					free = false
					break
			if not free:
				continue
			var a: Vector2i = c if _before(c, k) else k
			var b: Vector2i = k if a == c else c
			if _dice(a.x, a.y, b.x, b.y, 43) > 0.07:
				out.append(k)
	_lock.lock()
	_links[c] = out
	_lock.unlock()
	return out


## Direction in which the road to `to` leaves the junction of `c`. The two roads
## that are the most opposite run into each other without a corner.
func _leaves(c: Vector2i, to: Vector2i) -> Vector2:
	var here := _node(c, c)
	var way := (_node(to, c) - here).normalized()
	var other := _opposite(c, to)
	if other == c or _opposite(c, other) != to:
		return way
	return (way - (_node(other, c) - here).normalized()).normalized()


## The road that goes on where the one from `to` arrives at `c`; c itself if none.
func _opposite(c: Vector2i, to: Vector2i) -> Vector2i:
	var here := _node(c, c)
	var way := (_node(to, c) - here).normalized()
	var best := c
	var most := 0.25 if links(c).size() > 2 else 0.8
	for k in links(c):
		if k != to:
			var d := way.dot((_node(k, c) - here).normalized())
			if d < most:
				most = d
				best = k
	return best


func paved(c: Vector2i) -> bool:
	return _dice(c.x, c.y, 0, 0, 44) < 0.66


## The road between two joined junctions, the same object for both directions.
func edge(p: Vector2i, q: Vector2i) -> Edge:
	var a := p if _before(p, q) else q
	var b := q if a == p else p
	var key := Vector4i(a.x, a.y, b.x, b.y)
	_lock.lock()
	var have = _edges.get(key)
	_lock.unlock()
	if have != null:
		return have
	var e := Edge.new()
	e.from = a
	e.to = b
	e.kind = ASPHALT if paved(a) and paved(b) else DIRT
	e.ox = a.x * CELL
	e.oz = a.y * CELL
	e.ways = [links(a).size(), links(b).size()]
	var A := _node(a, a)
	var B := _node(b, a)
	var far := A.distance_to(B)
	var ta := _leaves(a, b) * far
	var tb := -_leaves(b, a) * far
	var side := (B - A).normalized().orthogonal()
	var dice := func(i: int) -> float: return _dice(a.x, a.y, b.x, b.y, 50 + i)
	var wide: float = far * 0.10 * dice.call(0)
	var waves := [0.6 + dice.call(1), far / lerpf(520.0, 900.0, dice.call(2)), far / lerpf(240.0, 380.0, dice.call(3))]
	var phases := [dice.call(4) * TAU, dice.call(5) * TAU, dice.call(6) * TAU]
	var rough: float = dice.call(7)      # some roads are nearly straight, some twist
	var raw := PackedVector2Array()
	var run := PackedFloat64Array()
	var n := int(far / 4.0)
	for i in n + 1:
		var s := float(i) / n
		var s2 := s * s
		var s3 := s2 * s
		var c := A * (2 * s3 - 3 * s2 + 1) + ta * (s3 - 2 * s2 + s) + B * (3 * s2 - 2 * s3) + tb * (s3 - s2)
		var room := smoothstep(0.0, 0.25, s) * smoothstep(0.0, 0.25, 1.0 - s)
		c += side * room * (wide * sin(waves[0] * s * TAU + phases[0]) + rough * (42.0 * sin(waves[1] * s * TAU + phases[1]) + 13.0 * sin(waves[2] * s * TAU + phases[2])))
		run.append(0.0 if i == 0 else run[-1] + c.distance_to(raw[-1]))
		raw.append(c)
	# the same step all along
	e.length = run[-1]
	var count := maxi(roundi(e.length / STEP), 4)
	e.step = e.length / count
	var j := 0
	for i in count + 1:
		var want := minf(i * e.step, e.length)
		while j < n - 1 and run[j + 1] < want:
			j += 1
		e.pts.append(raw[j].lerp(raw[j + 1], clampf((want - run[j]) / maxf(run[j + 1] - run[j], 1e-6), 0.0, 1.0)))
	e.box = Rect2(e.pts[0], Vector2.ZERO)
	for i in count + 1:
		e.box = e.box.expand(e.pts[i])
		e.dirs.append((e.pts[mini(i + 1, count)] - e.pts[maxi(i - 1, 0)]).normalized())
	e.dirs[0] = ta.normalized()
	e.dirs[count] = tb.normalized()
	_lock.lock()
	if _edges.has(key):
		e = _edges[key]
	else:
		_edges[key] = e
	_lock.unlock()
	return e


## Roads that matter in a square of BLOCK metres: [edge, indices of coarse points].
func _block(k: Vector2i) -> Array:
	var x0 := (k.x + 0.5) * BLOCK
	var z0 := (k.y + 0.5) * BLOCK
	var half := BLOCK * 0.7072
	var out := []
	var cx := floori(x0 / CELL)
	var cz := floori(z0 / CELL)
	for y in range(cz - 3, cz + 4):
		for x in range(cx - 3, cx + 4):
			var c := Vector2i(x, y)
			for to in links(c):
				if not _before(c, to):
					continue
				# cheap test on the straight line first: a road bulges out by a part of its length
				var a := _node(c, c) + Vector2(c.x * CELL - x0, c.y * CELL - z0)
				var b := _node(to, c) + Vector2(c.x * CELL - x0, c.y * CELL - z0)
				if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() > NEAR + half + 0.45 * a.distance_to(b):
					continue
				var e := edge(c, to)
				var at := Vector2(x0 - e.ox, z0 - e.oz)
				if not e.box.grow(NEAR + half).has_point(at):
					continue
				var close := INF
				var count := e.pts.size()
				var all := []
				for i in range(0, count + COARSE - 1, COARSE):
					var d := at.distance_to(e.pts[mini(i, count - 1)])
					all.append(d)
					close = minf(close, d)
				if close > NEAR + half + COARSE * STEP * 0.6:
					continue
				var idx := PackedInt32Array()
				for i in all.size():
					if all[i] <= close + 2.0 * half + 1.0:
						idx.append(mini(i * COARSE, count - 1))
				out.append([e, idx])
	return out


func near(x: float, z: float) -> Hit:
	var k := Vector2i(floori(x / BLOCK), floori(z / BLOCK))
	_lock.lock()
	var list = _blocks.get(k)
	_lock.unlock()
	if list == null:
		list = _block(k)
		_lock.lock()
		if _blocks.size() > 60000:
			_blocks.clear()
		_blocks[k] = list
		_lock.unlock()
	if list.is_empty():
		return NOTHING
	var hit: Hit = null
	for item in list:
		var e: Edge = item[0]
		var pts := e.pts
		var q := Vector2(x - e.ox, z - e.oz)
		var best := INF
		var i := 0
		for j in item[1]:
			var d := q.distance_squared_to(pts[j])
			if d < best:
				best = d
				i = j
		if best > (NEAR + 40.0) * (NEAR + 40.0):
			continue
		# closer: along the road by as much as q lies ahead, a few times
		var dirs := e.dirs
		var step := e.step
		var last := pts.size() - 1
		var f := 0.0
		var found := false
		for attempt in 4:
			f = (q - pts[i]).dot(dirs[i])
			var to := clampi(i + roundi(f / step), 0, last)
			if to == i:
				found = true
				break
			i = to
		if not found:      # q is near the middle of a bend: look at every point around
			best = INF
			for j in range(maxi(i - COARSE, 0), mini(i + COARSE, last) + 1):
				var d := q.distance_squared_to(pts[j])
				if d < best:
					best = d
					i = j
			f = (q - pts[i]).dot(dirs[i])
		# between the two points whose cross lines enclose q: no jumps at the joints
		var g := 0.0
		if f < 0.0:
			if i > 0:
				i -= 1
				g = f
				f = (q - pts[i]).dot(dirs[i])
		elif i < last:
			g = (q - pts[i + 1]).dot(dirs[i + 1])
		var lat := 0.0
		var along := 0.0
		var dist := 0.0
		if g >= 0.0:                     # past an end
			var d := q - pts[i]
			lat = dirs[i].cross(d)
			along = i * step + f
			dist = d.length()
		else:
			var u := clampf(f / (f - g), 0.0, 1.0)
			lat = dirs[i].lerp(dirs[i + 1], u).normalized().cross(q - pts[i].lerp(pts[i + 1], u))
			along = (i + u) * step
			dist = absf(lat)
		if dist >= NEAR:
			continue
		if hit == null:
			hit = Hit.new()
		hit.near = minf(hit.near, dist)
		hit.edges.append(e)
		hit.lat.append(lat)
		hit.along.append(along)
		hit.dist.append(dist)
	return NOTHING if hit == null else hit


## Where to go on after the end of a road: the next one straight ahead, else any other,
## null at a dead end.
func onward(e: Edge, forward: bool) -> Edge:
	var c := e.to if forward else e.from
	var back := e.from if forward else e.to
	var go := _opposite(c, back)
	if go == c:
		for k in links(c):
			if k != back:
				go = k
	return null if go == c else edge(c, go)


## All roads that start in the cells within `cells` of a point.
func around(x: float, z: float, cells: int) -> Array[Edge]:
	var out: Array[Edge] = []
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	for y in range(-cells, cells + 1):
		for i in range(-cells, cells + 1):
			var a := c + Vector2i(i, y)
			for b in links(a):
				if _before(a, b):
					out.append(edge(a, b))
	return out
