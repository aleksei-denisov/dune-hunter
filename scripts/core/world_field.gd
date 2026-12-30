class_name WorldField
extends Ground
## The endless world as a function of position. Nothing is stored in advance:
## any point can be asked at any time and the same seed always gives the same
## world, so the map is made live, wherever the buggy goes.
##
##   regions   two slow noises place six kinds of country, blended at their borders
##   relief    every region has a height function of its own
##   details   dry river beds, craters, boulders
##   roads     a random net (RoadNet), asphalt or dirt. Their height is the land's,
##             smoothed along the road, and the land is cut
##             or filled to meet them. Mountains open into valleys around roads.
##
## Worker threads call this too. The only state is the cache of road profiles,
## guarded by a mutex; what is in it depends on the seed alone.

enum {ROCKY, DUNES, LAKE, CANYON, MOUNTAINS, STEPPE}
const NAMES := ["Каменистая пустыня", "Песчаные дюны", "Высохшее озеро", "Каньоны", "Горы", "Степь"]
const MAP_COLORS := [Color("a08a6a"), Color("e2b56c"), Color("e9e2cf"), Color("b5633c"), Color("7d7a78"), Color("9a9a55")]

const REGION := 4800.0        # m, size of the regions
const SHARP := 55.0           # border sharpness
const NEAR := RoadNet.NEAR
const STEP := 8.0
const BLUR := 15              # samples on each side
const LYING := 0.36          # how far a boulder of one metre looks out of the ground, m
const BOULDER := 11.0         # m, one boulder at most per cell
const NO_ROAD := RoadNet.NO_ROAD
const DIRT := RoadNet.DIRT
const ASPHALT := RoadNet.ASPHALT
const HALF_WIDTH := [0.0, 3.0, 4.2]

# Where the regions lie in the plane of the two noises: rocky desert in the middle, the others around it
const ANCHORS := [Vector2(0, 0), Vector2(0, 0.42), Vector2(0.3994, 0.1298), Vector2(0.2469, -0.3398), Vector2(-0.2469, -0.3398), Vector2(-0.3994, 0.1298)]

var dunes: DuneField
var _seed := 7
var _ra: FastNoiseLite
var _rb: FastNoiseLite
var _hills: FastNoiseLite
var _mid: FastNoiseLite
var _small: FastNoiseLite
var _rough: FastNoiseLite
var _ridge: FastNoiseLite
var _mesa: FastNoiseLite
var _river: FastNoiseLite
var net: RoadNet
var _lock := Mutex.new()
static var _stains: Image

# name, grip, soft, peak, roll, dust, colour, after rain (see Surface.rained), water film
# Wet against dry after measured tyres: asphalt 0.6 / 0.85, earth road 0.55 / 0.68, gravel hardly changes.
# Wet sand packs and carries, clay turns into grease.
static var SAND_FIRM := _kind("плотный песок", 1.0, 0.0, 1.0, 1.0, 1.0, "dcb47a", Vector4(1.05, 0.35, 0.0, 0.9), 0.0)
static var GRAVEL := _kind("гравий", 0.92, 0.08, 0.75, 0.75, 0.7, "9c8768", Vector4(0.90, 1.0, 0.0, 1.05), 0.1)
static var CLAY := _kind("сухая глина", 1.05, 0.0, 0.5, 0.42, 0.55, "d9c8a6", Vector4(0.48, 1.0, 0.16, 1.6), 0.7)
static var SALT := _kind("соль", 0.88, 0.0, 0.5, 0.45, 0.4, "f1ede4", Vector4(0.60, 1.0, 0.05, 1.3), 0.7)
static var REDROCK := _kind("красный камень", 1.08, 0.0, 0.5, 0.40, 0.35, "b0603a", Vector4(0.76, 1.0, 0.0, 1.0), 0.3)
static var REDSOIL := _kind("красный грунт", 0.95, 0.10, 0.75, 0.72, 0.9, "c07a4c", Vector4(0.70, 1.0, 0.10, 1.25), 0.3)
static var ROCK := _kind("скала", 1.05, 0.0, 0.5, 0.40, 0.2, "635e5b", Vector4(0.74, 1.0, 0.0, 1.0), 0.3)
static var SCREE := _kind("осыпь", 0.80, 0.28, 0.95, 1.0, 0.5, "7d746a", Vector4(0.92, 1.0, 0.0, 1.0), 0.0)
static var GRASS := _kind("степь", 0.90, 0.05, 0.8, 0.85, 0.35, "9d9550", Vector4(0.66, 1.0, 0.08, 1.15), 0.3)
static var SNOW := _kind("снег", 0.66, 0.15, 1.0, 0.70, 0.8, "f3f6fa", Vector4(0.88, 1.0, 0.10, 1.2), 0.1)
static var PEBBLES := _kind("сухое русло", 0.88, 0.22, 0.85, 0.95, 0.6, "b3a58c", Vector4(0.88, 1.0, 0.0, 1.05), 0.0)
static var DIRT_ROAD := _kind("грунтовка", 1.0, 0.0, 0.62, 0.50, 0.8, "a37a50", Vector4(0.76, 1.0, 0.05, 1.3), 0.4)
static var TARMAC := _kind("асфальт", 1.18, 0.0, 0.42, 0.33, 0.0, "4a4a4d", Vector4(0.72, 1.0, 0.0, 1.0), 1.0)


static func _kind(n: String, grip: float, soft_: float, peak: float, roll: float, dust: float, c: String, rained: Vector4, film: float) -> Surface:
	var s := Surface.new()
	s.name = n
	s.grip = grip
	s.soft = soft_
	s.peak = peak
	s.roll = roll
	s.dust = dust
	s.color = Color(c).srgb_to_linear()
	s.rained = rained
	s.film = film
	s.rock = 1.0 if n in ["скала", "красный камень"] else 0.0
	s.snow = 1.0 if n == "снег" else 0.0
	return s


func _init(world_seed := 7) -> void:
	_seed = world_seed
	dunes = DuneField.new(world_seed)
	_ra = DuneField._noise(world_seed + 20, REGION)
	_rb = DuneField._noise(world_seed + 21, REGION)
	_hills = DuneField._noise(world_seed + 22, 1500.0)
	_mid = DuneField._noise(world_seed + 23, 400.0)
	_small = DuneField._noise(world_seed + 24, 75.0)
	_rough = DuneField._noise(world_seed + 25, 9.0)
	_ridge = DuneField._noise(world_seed + 26, 1450.0)
	_mesa = DuneField._noise(world_seed + 27, 640.0)
	_river = DuneField._noise(world_seed + 28, 1500.0)
	net = RoadNet.new(world_seed)


# --- regions ------------------------------------------------------------------

## Share of every region at a point, sums to 1. Most are exactly 0.
func regions(x: float, z: float) -> PackedFloat64Array:
	var at := Vector2(_ra.get_noise_2d(x, z), _rb.get_noise_2d(x, z))
	var w := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	var best := INF
	for i in 6:
		w[i] = at.distance_squared_to(ANCHORS[i])
		best = minf(best, w[i])
	var sum := 0.0
	for i in 6:
		var e := (w[i] - best) * SHARP
		w[i] = 0.0 if e > 3.5 else exp(-e) - 0.0302   # reaches 0 smoothly
		sum += w[i]
	for i in 6:
		w[i] /= sum
	return w


func region_at(x: float, z: float) -> int:
	var w := regions(x, z)
	var best := 0
	for i in 6:
		if w[i] > w[best]:
			best = i
	return best


## The closest place well inside a region of this kind, in a widening spiral.
func find_region(kind: int, x: float, z: float) -> Vector2:
	var good := Vector2(x, z)
	var most := -1.0
	for i in 5000:
		var a := i * 2.4
		var r := 90.0 * sqrt(float(i)) + 200.0
		var at := Vector2(x + cos(a) * r, z + sin(a) * r)
		var share := regions(at.x, at.y)[kind]
		if share < 0.9:
			continue
		for k in 6:
			var side := at + Vector2.from_angle(k * TAU / 6.0) * 500.0
			share += regions(side.x, side.y)[kind]
		if share > most:
			most = share
			good = at
			if share > 6.0:
				break
	return good


## The most level and firm place within 90 m.
func level_spot(x: float, z: float) -> Vector2:
	var best := INF
	var good := Vector2(x, z)
	for i in 80:
		var at := Vector2(x, z) + Vector2.from_angle(i * 2.4) * 10.0 * sqrt(float(i))
		var n := normal(at.x, at.y, 2.0)
		var cost := (1.0 - n.y) * 30.0 + softness(at.x, at.y) + i * 0.0005
		if cost < best:
			best = cost
			good = at
	return good


# --- roads --------------------------------------------------------------------

func roads(x: float, z: float) -> RoadNet.Hit:
	return net.near(x, z)


## Height of the road surface, `t` metres from the start of the road.
func road_height(e: RoadNet.Edge, t: float) -> float:
	_lock.lock()
	var have := e.heights
	_lock.unlock()
	if have.is_empty():
		have = _profile(e)
		_lock.lock()
		e.heights = have
		_lock.unlock()
	# cubic B-spline: smooth in slope too
	var last := e.pts.size() - 1
	var u := clampf(t / e.step, 0.0, last - 0.0001)
	var i := int(u)
	var f := u - i
	var g := 1.0 - f
	return (g * g * g * have[i] + (3.0 * f * f * f - 6.0 * f * f + 4.0) * have[i + 1]
			+ (3.0 * g * g * g - 6.0 * g * g + 4.0) * have[i + 2] + f * f * f * have[i + 3]) / 6.0


static func _blur_weight(j: int) -> float:
	return exp(-0.5 * pow(j * STEP / 48.0, 2.0))


## The land along the road, smoothed; at its ends all roads of a junction meet at one height.
## Values are 1 step apart and start 1 step before the road.
func _profile(e: RoadNet.Edge) -> PackedFloat64Array:
	var count := e.pts.size() + 2
	var land := PackedFloat64Array()
	for i in count + 2 * BLUR:
		var at := e.point((i - BLUR - 1) * e.step)
		land.append(natural(at.x, at.y))
	var weights := PackedFloat64Array()
	var sum := 0.0
	for j in range(-BLUR, BLUR + 1):
		weights.append(_blur_weight(j))
		sum += weights[-1]
	var out := PackedFloat64Array()
	for i in count:
		var h := 0.0
		for j in weights.size():
			h += weights[j] * land[i + j]
		out.append(h / sum)
	for end in 2:
		var lift: float = _junction(e.point(0.0 if end == 0 else e.length)) - out[1 if end == 0 else count - 2]
		for i in count:
			var far: float = ((i - 1) if end == 0 else (count - 2 - i)) * e.step
			if far < 200.0:
				# level right at the junction, back to its own height further on
				var own := out[1 if end == 0 else count - 2] if far < 0.0 else out[i]
				out[i] = own + lift * (1.0 - smoothstep(14.0, 190.0, far))
	for end in 2:
		var top := _junction(e.point(0.0 if end == 0 else e.length))
		for i in count:
			var far: float = ((i - 1) if end == 0 else (count - 2 - i)) * e.step
			if far < 60.0:
				out[i] = lerpf(top, out[i], smoothstep(8.0, 60.0, far))
	return out


func _junction(at: Vector2) -> float:
	var h := natural(at.x, at.y)
	var sum := 1.0
	for ring in [30.0, 65.0]:
		for k in 8:
			var q: Vector2 = at + Vector2.from_angle(k * TAU / 8.0) * ring
			var w := exp(-0.5 * pow(ring / 48.0, 2.0))
			h += w * natural(q.x, q.y)
			sum += w
	return h / sum


## The nearest road to a point: [edge, metres along it]. kind 0 = any, region -1 = anywhere.
func find_road(x: float, z: float, kind := 0, region := -1) -> Array:
	for cells in [1, 3, 6]:
		var best := INF
		var out := []
		for e in net.around(x, z, cells):
			if kind != 0 and e.kind != kind:
				continue
			var t := 100.0
			while t < e.length - 100.0:
				var p := e.point(t)
				var d := p.distance_to(Vector2(x, z))
				if d < best and (region < 0 or regions(p.x, p.y)[region] > 0.9):
					best = d
					out = [e, t]
				t += 60.0
		if not out.is_empty():
			return out
	return []


# --- relief -------------------------------------------------------------------

## The land without roads and boulders.
func natural(x: float, z: float) -> float:
	return _land(x, z, regions(x, z), roads(x, z))


func _land(x: float, z: float, w: PackedFloat64Array, r: RoadNet.Hit) -> float:
	var road := r.near
	var hills := _hills.get_noise_2d(x, z)
	var mid := _mid.get_noise_2d(x, z)
	var small := _small.get_noise_2d(x, z)
	var rough := _rough.get_noise_2d(x, z)
	var h := 0.0
	if w[ROCKY] > 0.0:
		h += w[ROCKY] * (hills * 20.0 + mid * 5.0 + small * 1.5 + rough * 0.16)
	if w[DUNES] > 0.0:
		h += w[DUNES] * (hills * 24.0 + dunes.shape(x, z))
	if w[LAKE] > 0.0:
		h += w[LAKE] * (-13.0 + small * 0.10 + rough * 0.012)
	if w[CANYON] > 0.0:
		# flat steps with steep walls between them
		var u := (_mesa.get_noise_2d(x, z) + 0.25 * mid + 1.0) * 2.4
		var level := floorf(u)
		h += w[CANYON] * ((level + smoothstep(0.74, 0.96, u - level)) * 15.0 - 26.0 + hills * 10.0 + small * 0.9 + rough * 0.12)
	if w[MOUNTAINS] > 0.0:
		var ridge := _crest(x, z)
		var open := lerpf(0.10, 1.0, smoothstep(15.0, NEAR, road))    # valleys for the roads
		h += w[MOUNTAINS] * (12.0 + hills * 18.0 + open * (260.0 * ridge * ridge + mid * 9.0 + small * 3.0 - gullies(x, z, ridge, open)) + rough * 0.18)
	if w[STEPPE] > 0.0:
		h += w[STEPPE] * (hills * 26.0 + mid * 11.0 + small * 1.4 + rough * 0.07)
	h -= _river_depth(w) * river(x, z)
	return h + _crater(x, z) * (1.0 - w[LAKE] * 0.7) * smoothstep(60.0, 180.0, road)


## 0 in the valleys .. 1 on the crests of the mountains. Crests are rounded, so
## a buggy can drive along them to the summits; the faces between are steep.
func _crest(x: float, z: float) -> float:
	var a := _ridge.get_noise_2d(x, z)
	var b := _ridge.get_noise_2d(x * 2.0 + 700.0, z * 2.0 - 300.0)
	var c := _ridge.get_noise_2d(x * 4.0 - 500.0, z * 4.0 + 900.0)
	return clampf(0.72 * (1.0 - sqrt(a * a + 0.0036)) + 0.20 * (1.0 - sqrt(b * b + 0.01)) + 0.08 * (1.0 - sqrt(c * c + 0.02)), 0.0, 1.0)


## Depth in m of the gullies that water has cut into the slopes of the mountains: they run
## straight down, wide ones a truck could hide in and rills between them that shake the
## wheels. None on the crests and in the valleys, so there is still a smooth way up.
func gullies(x: float, z: float, ridge: float, open: float) -> float:
	const E := 5.0
	var down := Vector2(_crest(x + E, z) - ridge, _crest(x, z + E) - ridge) / E
	var steep := 520.0 * ridge * open * down.length()
	var much := smoothstep(0.16, 0.50, steep)
	if much <= 0.0:
		return 0.0
	var side := down.orthogonal().normalized()
	var wide := _furrows(x, z, side, 24.0, 40.0, 5)
	var rills := _furrows(x, z, side, 6.5, 13.0, 6)
	# cut like a V with a rounded bed; the rills lie on the ribs, a big gully is swept clean
	return much * (3.1 * maxf(0.0, 1.06 - sqrt(1.012 - wide)) + 0.55 * maxf(0.0, 1.06 - sqrt(1.02 - rills)) * (1.0 - 0.7 * wide))


## 0 .. 1: furrows `width` m apart across `side`. Every corner of a grid has furrows of its
## own through it; in between they run into each other and fork.
func _furrows(x: float, z: float, side: Vector2, width: float, cell: float, salt: int) -> float:
	var u := x / cell
	var v := z / cell
	var i := floori(u)
	var j := floori(v)
	var fu := u - i
	var fv := v - j
	var k := TAU / width
	var sum := 0.0
	for c in 4:
		var du := c & 1
		var dv := c >> 1
		var a := fu - du
		var b := fv - dv
		var phase := float(hash(Vector3i(i + du, j + dv, _seed + salt)) & 1023) * 0.00614
		var wa := 1.0 - absf(a)
		var wb := 1.0 - absf(b)
		sum += wa * wa * (3.0 - 2.0 * wa) * wb * wb * (3.0 - 2.0 * wb) * cos((a * side.x + b * side.y) * cell * k + phase)
	return clampf(0.5 + 0.62 * sum, 0.0, 1.0)


## 1 in the bed of a dry river, 0 outside.
func river(x: float, z: float) -> float:
	return 1.0 - smoothstep(0.015, 0.062, absf(_river.get_noise_2d(x, z)))


func _river_depth(w: PackedFloat64Array) -> float:
	return w[ROCKY] * 3.5 + w[STEPPE] * 4.5 + w[CANYON] * 17.0 + w[MOUNTAINS] * 5.0


func _crater(x: float, z: float) -> float:
	var cell := Vector2i(floori(x / 900.0), floori(z / 900.0))
	var h := hash(Vector3i(cell.x, cell.y, _seed + 91))
	if (h & 255) > 90:
		return 0.0
	var radius := 35.0 + float((h >> 8) & 255) * 0.35
	var room := 900.0 - 4.4 * radius
	var cx := cell.x * 900.0 + 2.2 * radius + room * float((h >> 16) & 255) / 255.0
	var cz := cell.y * 900.0 + 2.2 * radius + room * float((h >> 4) & 255) / 255.0
	var d := Vector2(x - cx, z - cz).length() / radius
	if d > 2.2:
		return 0.0
	var bowl := -0.17 * radius * (1.0 - smoothstep(0.0, 1.0, d))
	var rim := 0.075 * radius * exp(-pow((d - 1.0) / 0.32, 2.0)) * (1.0 - smoothstep(1.6, 2.2, d))
	return bowl + rim


## Where boulders lie: more in river beds and rocky country, none on roads.
func boulder_density(w: PackedFloat64Array, r: RoadNet.Hit, bed: float) -> float:
	var d := w[ROCKY] * 0.30 + w[CANYON] * 0.22 + w[MOUNTAINS] * 0.34 + w[STEPPE] * 0.05
	d += bed * 0.25 * (1.0 - w[DUNES] - w[LAKE])
	return d * smoothstep(8.0, 22.0, r.near)


## The boulder of a cell: (x, z, radius, how rare it is).
func boulder(cx: int, cz: int) -> Vector4:
	var h := hash(Vector3i(cx, cz, _seed + 17))
	var u := float((h >> 8) & 255) / 255.0
	var radius := 0.45 + 1.35 * u * u
	var room := BOULDER - 2.0 * radius
	return Vector4(cx * BOULDER + radius + room * float((h >> 16) & 255) / 255.0,
			cz * BOULDER + radius + room * float((h >> 24) & 127) / 127.0, radius, float(h & 255) / 255.0)


## Boulders are part of the ground, so wheels climb them and the belly hits them.
func boulder_height(radius: float, rare: float, density: float) -> float:
	return radius * LYING * smoothstep(rare, rare + 0.06, density)


func height(x: float, z: float) -> float:
	return _height(x, z, regions(x, z))


## The regions change over kilometres: one look is enough for all five points.
func normal(x: float, z: float, e := 0.3) -> Vector3:
	var w := regions(x, z)
	return Vector3(_height(x - e, z, w) - _height(x + e, z, w), 2.0 * e, _height(x, z - e, w) - _height(x, z + e, w)).normalized()


func _height(x: float, z: float, w: PackedFloat64Array) -> float:
	var r := roads(x, z)
	var h := _with_roads(x, z, _land(x, z, w, r), r)
	if w[DUNES] + w[LAKE] < 0.95 and r.near > 8.0:
		var b := boulder(floori(x / BOULDER), floori(z / BOULDER))
		var d := ((x - b.x) * (x - b.x) + (z - b.y) * (z - b.y)) / (b.z * b.z)
		if d < 1.0:
			h += (1.0 - d) * boulder_height(b.z, b.w, boulder_density(w, r, river(x, z)))
	return h


## For the terrain mesh: no boulders, they are drawn as stones.
func bare_height(x: float, z: float) -> float:
	var r := roads(x, z)
	return _with_roads(x, z, _land(x, z, regions(x, z), r), r)


func normal_bare(x: float, z: float, e := 0.8) -> Vector3:
	return Vector3(bare_height(x - e, z) - bare_height(x + e, z), 2.0 * e, bare_height(x, z - e) - bare_height(x, z + e)).normalized()


## Cut and fill: the land meets the road over a distance that grows with the
## difference in height, so the banks stay drivable.
func _with_roads(x: float, z: float, h: float, r: RoadNet.Hit) -> float:
	if r.near > 82.0:
		return h
	var sum := 0.0
	var mixed := 0.0
	var keep := 1.0
	for i in r.edges.size():
		if r.dist[i] > 82.0:
			continue
		var e := r.edges[i]
		var top := road_height(e, r.along[i])
		var edge: float = HALF_WIDTH[e.kind] + 1.8
		var w := 1.0 - smoothstep(edge, edge + minf(6.0 + 2.6 * absf(h - top), 74.0), r.dist[i])
		sum += w * w
		mixed += w * w * top
		keep *= 1.0 - w
	return h if sum < 1e-9 else lerpf(mixed / sum, h, keep)


# --- what it is made of -------------------------------------------------------

static func _mix(out: Surface, s: Surface, w: float) -> void:
	if w <= 0.0:
		return
	out.grip = lerpf(out.grip, s.grip, w)
	out.soft = lerpf(out.soft, s.soft, w)
	out.peak = lerpf(out.peak, s.peak, w)
	out.roll = lerpf(out.roll, s.roll, w)
	out.dust = lerpf(out.dust, s.dust, w)
	out.rained = out.rained.lerp(s.rained, w)
	out.film = lerpf(out.film, s.film, w)
	out.color = out.color.lerp(s.color, w)
	out.ripple *= 1.0 - w
	out.crack *= 1.0 - w
	out.rock = lerpf(out.rock, s.rock, w)
	out.snow = lerpf(out.snow, s.snow, w)
	if w > 0.5:
		out.name = s.name


func softness(x: float, z: float) -> float:
	var s := Surface.new()
	var n := normal(x, z)
	surface(x, z, height(x, z), n.y, s)
	return s.soft


func surface(x: float, z: float, h: float, up: float, out: Surface) -> void:
	surface_of(x, z, h, up, regions(x, z), roads(x, z), out, true)
	if wet > 0.0:
		out.pool = puddle(x, z, up, out)
		out.soak(wet)


## Standing water: exactly where sand.gdshader draws it, from the same noise.
func puddle(x: float, z: float, up: float, s: Surface) -> float:
	var hard := clampf(1.0 - s.ripple * 1.2, 0.0, 1.0) * smoothstep(0.03, 0.008, 1.0 - up) * wet
	if hard <= 0.0:
		return 0.0
	var wide := 0.55 * _stain(x * 7.0 / 64.0, z * 7.0 / 64.0) + 0.45 * _stain(x / 64.0, z / 64.0)
	return 0.0 if wide < 0.55 else hard * smoothstep(0.60, 0.66, wide + 0.10 * (_stain(x / 8.0, z / 8.0) - 0.5))


## The large stains on the ground. The shader and the wheels read the same picture, 512 x 512, seamless.
static func stains() -> Image:
	if _stains == null:
		_stains = stain_noise().get_seamless_image(512, 512)
	return _stains


static func stain_noise() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	return n


static func _stain(u: float, v: float) -> float:
	var img := stains()
	var x := fposmod(u, 1.0) * 512.0 - 0.5
	var y := fposmod(v, 1.0) * 512.0 - 0.5
	var i := floori(x)
	var j := floori(y)
	return lerpf(lerpf(img.get_pixel(i & 511, j & 511).r, img.get_pixel((i + 1) & 511, j & 511).r, x - i),
			lerpf(img.get_pixel(i & 511, (j + 1) & 511).r, img.get_pixel((i + 1) & 511, (j + 1) & 511).r, x - i), y - j)


## with_roads = false leaves the road itself to the shader, which draws it sharper.
func surface_of(x: float, z: float, h: float, up: float, w: PackedFloat64Array, r: RoadNet.Hit, out: Surface, with_roads: bool) -> void:
	var small := _small.get_noise_2d(x, z)
	var steep := 1.0 - smoothstep(0.80, 0.90, up)
	# start with the first region present, blend the others over it
	var total := 0.0
	for i in 6:
		if w[i] <= 0.0:
			continue
		total += w[i]
		var f := w[i] / total
		match i:
			ROCKY:
				_become(out, GRAVEL)
				_mix(out, ROCK, maxf(steep, 0.45 * smoothstep(0.1, 0.5, small)))
			DUNES:
				var s := dunes.softness(x, z)
				var sand := Surface.new()
				_become(sand, SAND_FIRM)
				sand.soft = s
				sand.ripple = 1.0
				sand.color = sand.color.lerp(LOOSE, smoothstep(0.15, 0.85, s))
				sand.name = "рыхлый песок" if s > 0.5 else SAND_FIRM.name
				_over(out, sand, f)
			LAKE:
				var bed := Surface.new()
				_become(bed, CLAY)
				bed.crack = 1.0
				_mix(bed, SALT, smoothstep(0.80, 1.0, w[LAKE]) * smoothstep(-0.25, 0.2, small + _mid.get_noise_2d(x, z)))
				_over(out, bed, f)
			CANYON:
				var red := Surface.new()
				_become(red, REDSOIL)
				_mix(red, REDROCK, maxf(steep, 0.55 * smoothstep(0.0, 0.4, small)))
				# layers in the walls
				red.color = red.color * (1.0 - 0.22 * steep * (0.5 + 0.5 * sin(h * 1.9)))
				_over(out, red, f)
			MOUNTAINS:
				var stone := Surface.new()
				_become(stone, SCREE)
				# scree and snow slide into the gullies, the ribs between are bare rock
				var cut := gullies(x, z, _crest(x, z), lerpf(0.10, 1.0, smoothstep(15.0, NEAR, r.near)))
				_mix(stone, ROCK, maxf(steep * (1.0 - 0.5 * smoothstep(0.5, 1.6, cut)), smoothstep(-0.1, 0.3, small + 0.16 - 0.45 * minf(cut, 1.5))))
				_mix(stone, SNOW, smoothstep(88.0, 122.0, h + 18.0 * small + 20.0 * minf(cut, 2.0) - 6.0) * smoothstep(0.62, 0.78, up + 0.05 * minf(cut, 1.5)))
				_over(out, stone, f)
			STEPPE:
				var grass := Surface.new()
				_become(grass, GRASS)
				_mix(grass, REDSOIL, 0.5 * smoothstep(0.1, 0.5, small) + 0.5 * steep)
				_over(out, grass, f)
	_mix(out, PEBBLES, river(x, z) * (1.0 - w[DUNES]) * (1.0 - w[LAKE]) * 0.85)
	# sand blows over the roads in the dunes
	out.cover = w[DUNES] * smoothstep(0.12, 0.42, small)
	if with_roads and r.near < 4.6:
		for kind in [DIRT, ASPHALT]:
			for i in r.edges.size():
				if r.edges[i].kind == kind:
					var half: float = HALF_WIDTH[kind]
					_mix(out, TARMAC if kind == ASPHALT else DIRT_ROAD, (1.0 - smoothstep(half - 0.1, half + 0.4, r.dist[i])) * (1.0 - out.cover))


static var LOOSE := Color("c27840").srgb_to_linear()


static func _become(out: Surface, s: Surface) -> void:
	out.grip = s.grip
	out.soft = s.soft
	out.peak = s.peak
	out.roll = s.roll
	out.dust = s.dust
	out.rained = s.rained
	out.film = s.film
	out.pool = 0.0
	out.color = s.color
	out.ripple = s.ripple
	out.crack = s.crack
	out.rock = s.rock
	out.snow = s.snow
	out.name = s.name


static func _over(out: Surface, s: Surface, w: float) -> void:
	var ripple := lerpf(out.ripple, s.ripple, w)
	var crack := lerpf(out.crack, s.crack, w)
	_mix(out, s, w)
	out.ripple = ripple
	out.crack = crack


## The country alone, without roads. w = regions(x, z).
func map_ground(x: float, z: float, w: PackedFloat64Array) -> Color:
	var c := Color(0, 0, 0)
	for i in 6:
		c += MAP_COLORS[i] * w[i]
	c = c.lerp(Color("cfc4a8"), river(x, z) * 0.45 * (1.0 - w[DUNES]) * (1.0 - w[LAKE]))
	c.a = 1.0
	return c


## Colour on the map. `pixel` = metres per pixel, so roads stay visible.
func map_color(x: float, z: float, pixel: float) -> Color:
	var c := map_ground(x, z, regions(x, z))
	var r := roads(x, z)
	var kind := NO_ROAD
	for i in r.edges.size():
		if r.dist[i] < maxf(pixel * 0.6, 5.0):
			kind = maxi(kind, r.edges[i].kind)
	if kind != NO_ROAD:
		c = Color("2c2c30") if kind == ASPHALT else Color("6b4526")
	c.a = 1.0
	return c
