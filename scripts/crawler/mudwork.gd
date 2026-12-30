class_name Mudwork
extends RefCounted
## What the tracks have done to the ground, in cells of 10 cm: how far it is pressed down (or
## heaped up, below zero) and how much it has been kneaded. Kept in squares of 6.4 m that are
## made when something first touches them, and stay for the whole ride.

const CELL := 0.1
const SIDE := 64                  # cells
const SPAN := 6.4                 # m
const AROUND := 16                # squares in the fine picture: 102 m
const FAR := 8                    # points per square in the coarse picture of the whole map

class Square extends RefCounted:
	var a := PackedFloat32Array()        # pressed, kneaded, pressed, kneaded ..
	var fresh := true                    # has to be drawn again
	var restless := 0.0                  # s of settling left

	func _init() -> void:
		a.resize(SIDE * SIDE * 2)


var map: BogMap
var squares := {}                 # Vector2i -> Square
var clods := PackedVector3Array() # turned out since the last look: x, z, size
var moved := 0.0                  # m3 of mud pushed around so far
var _last_key := Vector2i(1 << 30, 0)
var _last: Square
var _queue: Array[Vector2i] = []


func _init(on: BogMap) -> void:
	map = on


func _square(kx: int, kz: int) -> Square:
	if kx != _last_key.x or kz != _last_key.y:
		_last_key = Vector2i(kx, kz)
		_last = squares.get(_last_key)
	return _last


func _made(kx: int, kz: int) -> Square:
	var s := _square(kx, kz)
	if s == null:
		s = Square.new()
		squares[Vector2i(kx, kz)] = s
		_last = s
	return s


func _raw(ix: int, iz: int) -> float:
	var s := _square(ix >> 6, iz >> 6)
	return 0.0 if s == null else s.a[((iz & 63) * SIDE + (ix & 63)) * 2]


## Metres pressed down here. Below zero: a heap. Cell values sit in the middle of the cells.
func rut(x: float, z: float) -> float:
	var u := x / CELL - 0.5
	var v := z / CELL - 0.5
	var ix := floori(u)
	var iz := floori(v)
	u -= ix
	v -= iz
	var jx := ix & 63
	var jz := iz & 63
	if jx < 63 and jz < 63:
		var s := _square(ix >> 6, iz >> 6)
		if s == null:
			return 0.0
		var c := (jz * SIDE + jx) * 2
		return (s.a[c] * (1.0 - u) + s.a[c + 2] * u) * (1.0 - v) + (s.a[c + 128] * (1.0 - u) + s.a[c + 130] * u) * v
	return (_raw(ix, iz) * (1.0 - u) + _raw(ix + 1, iz) * u) * (1.0 - v) + (_raw(ix, iz + 1) * (1.0 - u) + _raw(ix + 1, iz + 1) * u) * v


func kneaded(x: float, z: float) -> float:
	var ix := floori(x / CELL)
	var iz := floori(z / CELL)
	var s := _square(ix >> 6, iz >> 6)
	return 0.0 if s == null else s.a[((iz & 63) * SIDE + (ix & 63)) * 2 + 1]


## Press one cell by `by` metres and knead it. floor_ = never deeper than this.
func press(ix: int, iz: int, by: float, knead: float, floor_: float) -> void:
	var s := _made(ix >> 6, iz >> 6)
	var c := ((iz & 63) * SIDE + (ix & 63)) * 2
	s.a[c] = clampf(s.a[c] + by, minf(-0.27, s.a[c]), maxf(floor_, s.a[c]))
	s.a[c + 1] = minf(s.a[c + 1] + knead, 1.0)
	s.fresh = true
	s.restless = 14.0


## A strip of ground under a track: from a to b, half as wide as `half`. `by` metres deeper,
## most of what is pushed out swells up on both sides.
func roll(a: Vector2, b: Vector2, half: float, by: float, knead: float, floor_: float, throw_back: Vector2) -> void:
	var way := b - a
	var long := way.length()
	if long < 0.01:
		return
	way /= long
	var side := Vector2(-way.y, way.x)
	var reach := half + 0.48
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * reach
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * reach
	var swell := by * half * 2.0 * 0.95 / (2.0 * 0.38) if by > 0.0 else 0.0
	moved += by * long * half * 2.0
	for iz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
		for ix in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			var p := Vector2((ix + 0.5) * CELL, (iz + 0.5) * CELL) - a
			var u := p.dot(way)
			if u < 0.0 or u >= long:
				continue
			var d := absf(p.dot(side))
			if d < half:
				press(ix, iz, by, knead, floor_)
			elif swell > 0.0 and d < half + 0.46:
				# uneven, like real mud
				var lump := 0.65 + 0.7 * fposmod(sin(ix * 12.9898 + iz * 78.233) * 43758.5453, 1.0)
				press(ix, iz, -swell * lump * (1.25 - (d - half) / 0.40), knead * 0.8, 0.0)
				if clods.size() < 400 and randf() < swell * 1.6:
					clods.append(Vector3((ix + randf()) * CELL, (iz + randf()) * CELL, 0.018 + 0.075 * pow(randf(), 2.6)))
	if throw_back != Vector2.ZERO:
		if clods.size() < 400 and randf() < 0.30:
			var far := a + throw_back * randf_range(0.6, 3.2) + side * randf_range(-0.7, 0.7)
			clods.append(Vector3(far.x, far.y, 0.015 + 0.05 * pow(randf(), 2.0)))
		for n in 3:
			var q := a + throw_back * (0.4 + 0.35 * n) + side * (0.12 * (n - 1))
			press(floori(q.x / CELL), floori(q.y / CELL), -by * 0.8, knead, 0.0)


## Liquid mud runs back into the ruts, stiff mud stays as it is. One square at a time.
func settle(dt: float) -> void:
	if _queue.is_empty():
		for k: Vector2i in squares:
			if squares[k].restless > 0.0:
				_queue.append(k)
		if _queue.is_empty():
			return
	var share := dt * _queue.size()            # roughly the time since this square's last turn
	var k: Vector2i = _queue.pop_back()
	var s: Square = squares[k]
	s.restless -= maxf(share, dt)
	var wet := map.liquid((k.x + 0.5) * SPAN, (k.y + 0.5) * SPAN)
	if wet < 0.15:
		s.restless = 0.0
		return
	var flow := minf(0.02 + 0.22 * wet * wet, 0.20)
	var hold := lerpf(0.30, 0.012, smoothstep(0.35, 1.0, wet))     # a step this high between two cells stays
	var old := s.a
	var now := old.duplicate()
	var most := 0.0
	for j in range(0, SIDE):
		for i in range(0, SIDE):
			var c := (j * SIDE + i) * 2
			var here := old[c]
			if i < SIDE - 1:
				var d := here - old[c + 2]
				if absf(d) > hold:
					var m := (d - signf(d) * hold) * flow
					now[c] -= m
					now[c + 2] += m
					most = maxf(most, absf(m))
			if j < SIDE - 1:
				var d := here - old[c + SIDE * 2]
				if absf(d) > hold:
					var m := (d - signf(d) * hold) * flow
					now[c] -= m
					now[c + SIDE * 2] += m
					most = maxf(most, absf(m))
	# across the edges to the neighbours that are there
	s.a = now
	for i in SIDE:
		for e in [[(k.x + 1) * SIDE - 1, k.y * SIDE + i, 1, 0], [k.x * SIDE + i, (k.y + 1) * SIDE - 1, 0, 1]]:
			var d := _raw(e[0], e[1]) - _raw(e[0] + e[2], e[1] + e[3])
			if absf(d) > hold:
				var m := (d - signf(d) * hold) * flow
				if squares.has(Vector2i((e[0] + e[2]) >> 6, (e[1] + e[3]) >> 6)):
					_add(e[0], e[1], -m)
					_add(e[0] + e[2], e[1] + e[3], m)
	s.fresh = true
	if most < 0.0004:
		s.restless = 0.0


func _add(ix: int, iz: int, by: float) -> void:
	var s := _made(ix >> 6, iz >> 6)
	s.a[((iz & 63) * SIDE + (ix & 63)) * 2] += by
	s.fresh = true


func clear() -> void:
	squares.clear()
	_queue.clear()
	clods.clear()
	_last = null
	_last_key = Vector2i(1 << 30, 0)
	moved = 0.0
