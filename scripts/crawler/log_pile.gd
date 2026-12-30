class_name LogPile
extends RefCounted
## Felled trunks. Each is two heavy ends held apart, with a spin about its own length: it
## can be pushed, run over, rolled aside, pressed into the mud, and it floats.

const G := 9.81
const WOOD := 720.0               # kg/m3, wet

class Trunk extends RefCounted:
	var a := Vector3.ZERO         # ends of the axis
	var b := Vector3.ZERO
	var va := Vector3.ZERO
	var vb := Vector3.ZERO
	var r := 0.15
	var long := 5.0
	var mass := 200.0
	var spin := 0.0               # rad/s about a -> b
	var turned := 0.0
	var fixed := false            # part of the log road: it only sinks and comes up again
	var home_a := Vector3.ZERO
	var home_b := Vector3.ZERO
	var fa := Vector3.ZERO        # what the crawler does to it in this step
	var fb := Vector3.ZERO
	var twist := 0.0
	var awake := 0.0              # s
	var birch := true
	var bite: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]       # m, how far the grousers of each track have bent on it
	var bitten: Array[int] = [-99, -99]                           # tick of the last touch

	func axis() -> Vector3:
		return (b - a) / long

	func at(t: float) -> Vector3:
		return a.lerp(b, t)

	func speed_at(t: float) -> Vector3:
		return va.lerp(vb, t)

	func push(t: float, f: Vector3) -> void:
		fa += f * (1.0 - t)
		fb += f * t
		awake = 1.5


var map: BogMap
var all: Array[Trunk] = []
var knock := 0.0                  # m/s of the hardest blow in this tick, for the sound


func _init(on: BogMap) -> void:
	map = on
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	# the log road over the bog
	var at := 86.0
	while at < 113.0:
		var i := int(at)
		var p := map.road[i].lerp(map.road[i + 1], at - i)
		var way := map.road_heading(at)
		var r := dice.randf_range(0.10, 0.15)
		if dice.randf() > 0.07:       # some are missing
			_lay(p.x + dice.randf_range(-0.25, 0.25), p.z, way + PI * 0.5 + dice.randf_range(-0.09, 0.09), dice.randf_range(3.9, 4.8), r, true, dice.randf() < 0.3, 0.55)
		at += dice.randf_range(0.26, 0.36)
	# windfall: thick trunks across the road, some on top of others
	for k in [[182.5, 0.15, 6.5, 0.17], [185.0, -0.4, 7.0, 0.14], [187.5, 0.3, 6.0, 0.20], [191.0, -0.1, 7.5, 0.16], [198.0, 0.5, 5.5, 0.13], [199.5, -0.6, 5.0, 0.12],
			[283.0, 0.2, 5.0, 0.15], [306.0, 0.1, 6.0, 0.16], [318.0, -0.3, 6.0, 0.18], [340.0, 0.2, 5.5, 0.15], [428.0, 0.0, 6.0, 0.17],
			[628.0, 0.3, 5.0, 0.14], [34.0, 0.1, 5.5, 0.13], [40.0, -0.5, 5.0, 0.11], [764.0, 0.2, 6.0, 0.16], [822.0, -0.3, 5.5, 0.14]]:
		_across(k[0], k[1], k[2], k[3], dice)
	# the jam before the last bath
	for n in 17:
		_across(630.0 + n * 0.62 + dice.randf_range(-0.3, 0.3), dice.randf_range(-0.75, 0.75), dice.randf_range(4.5, 7.5), dice.randf_range(0.11, 0.21), dice)
	# and some that somebody left lying near the baths
	for k in [[366, 588, 0.4], [368, 589, 0.5], [478, 632, 1.9], [480, 631, 2.1], [664, 288, 0.2]]:
		_lay(k[0], k[1], k[2], 4.0, 0.13, false, true, 0.0)
	# fallen across the side tracks
	for t in map._trails:
		for n in t.size() / 9:
			var i := dice.randi_range(2, t.size() - 3)
			var d := t[i + 1] - t[i]
			if map.virgin(t[i].x, t[i].y) > 0.6:
				_lay(t[i].x + dice.randf_range(-1.0, 1.0), t[i].y + dice.randf_range(-1.0, 1.0), atan2(d.x, -d.y) + PI * 0.5 + dice.randf_range(-0.6, 0.6), dice.randf_range(4.5, 7.0), dice.randf_range(0.11, 0.19), false, dice.randf() < 0.5, 0.0)
	var loose := all.filter(func(t): return not t.fixed)
	for n in 200:                     # let them fall into place
		for t in all:
			t.awake = 1.0
		sort_out(loose, 1.0 / 120.0)
		step(1.0 / 120.0, all)
	for t in all:
		t.awake = 0.0
		t.va = Vector3.ZERO
		t.vb = Vector3.ZERO
		t.spin = 0.0


func _across(at: float, turn: float, long: float, r: float, dice: RandomNumberGenerator) -> void:
	var i := int(at)
	var p := map.road[i % map.road.size()]
	var way := map.road_heading(at)
	var off := dice.randf_range(-1.2, 1.2)
	_lay(p.x + cos(way) * off, p.z + sin(way) * off, way + PI * 0.5 + turn, long, r, false, dice.randf() < 0.55, 0.0)


func _lay(x: float, z: float, heading: float, long: float, r: float, fixed: bool, birch: bool, sunk: float) -> void:
	var t := Trunk.new()
	var d := Vector3(sin(heading), 0, -cos(heading)) * long * 0.5
	t.a = Vector3(x - d.x, 0, z - d.z)
	t.b = Vector3(x + d.x, 0, z + d.z)
	t.a.y = map.virgin(t.a.x, t.a.z) + r * (1.0 - 2.0 * sunk) + (0.0 if fixed else 0.05 + 0.02 * (all.size() % 9))
	t.b.y = map.virgin(t.b.x, t.b.z) + r * (1.0 - 2.0 * sunk) + (0.0 if fixed else 0.05)
	t.r = r
	t.long = t.a.distance_to(t.b)
	t.mass = PI * r * r * long * WOOD
	t.fixed = fixed
	t.birch = birch
	t.home_a = t.a
	t.home_b = t.b
	all.append(t)


## Those close to a place.
func near(at: Vector3, reach: float) -> Array[Trunk]:
	var out: Array[Trunk] = []
	for t in all:
		var m := (t.a + t.b) * 0.5
		if absf(m.x - at.x) < reach + t.long * 0.5 and absf(m.z - at.z) < reach + t.long * 0.5:
			out.append(t)
	return out


## Bodies under their own weight, on the ground and in the water, plus what was pushed.
func step(h: float, some: Array[Trunk]) -> void:
	for t in some:
		if t.awake <= 0.0:
			t.fa = Vector3.ZERO
			t.fb = Vector3.ZERO
			t.twist = 0.0
			continue
		t.awake -= h
		var half := t.mass * 0.5
		if t.fixed:
			# the ends rest on others deep in the bog: springs
			t.va.y += (t.fa.y + (t.home_a.y - t.a.y) * 90000.0 - t.va.y * 9000.0) / (half + 60.0) * h
			t.vb.y += (t.fb.y + (t.home_b.y - t.b.y) * 90000.0 - t.vb.y * 9000.0) / (half + 60.0) * h
			t.a.y += t.va.y * h
			t.b.y += t.vb.y * h
			t.fa = Vector3.ZERO
			t.fb = Vector3.ZERO
			t.twist = 0.0
			continue
		var along := t.axis()
		var out := along.cross(Vector3.UP).normalized()       # the way it rolls
		for e in 2:
			var p := t.a if e == 0 else t.b
			var v := t.va if e == 0 else t.vb
			var f := (t.fa if e == 0 else t.fb) + Vector3(0, -half * G, 0)
			var x := lerpf(p.x, (t.a.x + t.b.x) * 0.5, 0.25)     # the ends are not the only places it lies on
			var z := lerpf(p.z, (t.a.z + t.b.z) * 0.5, 0.25)
			var y := lerpf(p.y, (t.a.y + t.b.y) * 0.5, 0.25)
			var bottom := y - t.r
			var press := 0.0
			var into := map.height(x, z) - bottom
			var grip := 0.55
			if into > 0.0:
				var wet := map.liquid(x, z)
				var face := t.long * t.r * minf(1.0, 0.3 + into / t.r)
				press = face * (lerpf(60000.0, 5000.0, wet) * smoothstep(0.0, 0.05, into) + lerpf(300000.0, 26000.0, wet) * into)
				var hard := map.firm(x, z) - bottom
				if hard > 0.0:
					press += 160000.0 * hard
				press -= v.y * minf(half * 40.0, 6000.0)
				press = maxf(press, 0.0)
				grip = lerpf(0.55, 0.30, wet)
				f.y += press
				# along it drags, across it rolls
				var cap := grip * press
				var stiff := 0.22 * half / h
				f -= along * clampf(v.dot(along) * stiff, -cap, cap)
				var slip := v.dot(out) - t.spin * t.r
				var rub := clampf(slip * stiff * 0.5, -cap, cap)
				f -= out * rub
				t.twist += rub * t.r
				f -= out * clampf(v.dot(out) * stiff, -1.0, 1.0) * press * lerpf(0.05, 0.35, clampf(into / t.r, 0.0, 1.0))
			if bottom < 0.0:                                   # floats
				var under := clampf(-bottom / (2.0 * t.r), 0.0, 1.0)
				f.y += under * half / WOOD * 1000.0 * G - v.y * under * half * 5.0
				var flow := map.current(p.x, p.z)
				f -= (Vector3(v.x, 0, v.z) - flow) * under * half * 1.2
			v += f / half * h
			v = v.limit_length(9.0)
			if e == 0:
				t.va = v
			else:
				t.vb = v
		var spin_mass := 0.5 * t.mass * t.r * t.r
		t.spin += t.twist / spin_mass * h
		t.spin = clampf(t.spin * (1.0 - 1.5 * h), -30.0, 30.0)
		t.turned += t.spin * h
		# the ends keep their distance
		var d := t.b - t.a
		var n := d.normalized()
		var apart := (t.vb - t.va).dot(n) + (d.length() - t.long) * 20.0
		t.va += n * apart * 0.5
		t.vb -= n * apart * 0.5
		t.a += t.va * h
		t.b += t.vb * h
		t.fa = Vector3.ZERO
		t.fb = Vector3.ZERO
		t.twist = 0.0
		if t.va.length() + t.vb.length() > 0.06:
			t.awake = maxf(t.awake, 0.5)


## Trunks against each other, once a tick.
func sort_out(some: Array, h: float) -> void:
	for i in some.size():
		var p: Trunk = some[i]
		for j in range(i + 1, some.size()):
			var q: Trunk = some[j]
			if (p.awake <= 0.0 and q.awake <= 0.0) or (p.fixed and q.fixed):
				continue
			var c := Geometry3D.get_closest_points_between_segments(p.a, p.b, q.a, q.b)
			var d := c[1] - c[0]
			var gap := d.length() - p.r - q.r
			if gap >= 0.0:
				continue
			var n := d.normalized() if d.length() > 0.001 else Vector3.UP
			var s := clampf((c[0] - p.a).length() / p.long, 0.0, 1.0)
			var t := clampf((c[1] - q.a).length() / q.long, 0.0, 1.0)
			var m := p.mass * q.mass / (p.mass + q.mass)
			var close := (p.speed_at(s) - q.speed_at(t)).dot(n)
			var f := n * maxf((-gap * 260.0 + close * 14.0) * m, 0.0)
			f = f.limit_length(m * 160.0)
			p.push(s, -f * (1.0 / 120.0 / h))
			q.push(t, f * (1.0 / 120.0 / h))
