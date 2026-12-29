class_name WorldField
extends Ground
## The endless world as a function of position. Nothing is stored in advance:
## any point can be asked at any time and the same seed always gives the same
## world, so the map is made live, wherever the buggy goes.
##
##   regions   two slow noises place six kinds of country, blended at their borders
##   relief    every region has a height function of its own
##   details   dry river beds, craters, boulders
##   roads     lines along both axes that wander sideways; asphalt or dirt. Their
##             height is the land's, smoothed along the road, and the land is cut
##             or filled to meet them. Mountains open into valleys around roads.
##
## Worker threads call this too. The only state is the cache of road profiles,
## guarded by a mutex; what is in it depends on the seed alone.

enum {ROCKY, DUNES, LAKE, CANYON, MOUNTAINS, STEPPE}
const NAMES := ["Каменистая пустыня", "Песчаные дюны", "Высохшее озеро", "Каньоны", "Горы", "Степь"]
const MAP_COLORS := [Color("a08a6a"), Color("e2b56c"), Color("e9e2cf"), Color("b5633c"), Color("7d7a78"), Color("9a9a55")]

const REGION := 4800.0        # m, size of the regions
const SHARP := 55.0           # border sharpness
const ROAD := 1400.0          # m between road lines
const WANDER := 330.0         # m a road strays from its line
const NEAR := 300.0           # m, farther than this from a road nothing depends on it
const CHUNK := 512.0          # m of road profile per cache entry
const STEP := 8.0
const BLUR := 15              # samples on each side
const BOULDER := 11.0         # m, one boulder at most per cell
enum {NO_ROAD, DIRT, ASPHALT}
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
var _wander: FastNoiseLite
var _bend: FastNoiseLite
var _profiles := {}
var _lock := Mutex.new()

# name, grip, soft, peak, roll, dust, colour
static var SAND_FIRM := _kind("плотный песок", 1.0, 0.0, 1.0, 1.0, 1.0, "dcb47a")
static var GRAVEL := _kind("гравий", 0.92, 0.08, 0.75, 0.75, 0.7, "9c8768")
static var CLAY := _kind("сухая глина", 1.05, 0.0, 0.5, 0.42, 0.55, "d9c8a6")
static var SALT := _kind("соль", 0.88, 0.0, 0.5, 0.45, 0.4, "f1ede4")
static var REDROCK := _kind("красный камень", 1.08, 0.0, 0.5, 0.40, 0.35, "b0603a")
static var REDSOIL := _kind("красный грунт", 0.95, 0.10, 0.75, 0.72, 0.9, "c07a4c")
static var ROCK := _kind("скала", 1.05, 0.0, 0.5, 0.40, 0.2, "635e5b")
static var SCREE := _kind("осыпь", 0.80, 0.28, 0.95, 1.0, 0.5, "7d746a")
static var GRASS := _kind("степь", 0.90, 0.05, 0.8, 0.85, 0.35, "9d9550")
static var SNOW := _kind("снег", 0.48, 0.30, 0.8, 0.85, 0.8, "f3f6fa")
static var PEBBLES := _kind("сухое русло", 0.88, 0.22, 0.85, 0.95, 0.6, "b3a58c")
static var DIRT_ROAD := _kind("грунтовка", 1.0, 0.0, 0.62, 0.50, 0.8, "a37a50")
static var TARMAC := _kind("асфальт", 1.18, 0.0, 0.42, 0.33, 0.0, "4a4a4d")


static func _kind(n: String, grip: float, soft_: float, peak: float, roll: float, dust: float, c: String) -> Surface:
	var s := Surface.new()
	s.name = n
	s.grip = grip
	s.soft = soft_
	s.peak = peak
	s.roll = roll
	s.dust = dust
	s.color = Color(c).srgb_to_linear()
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
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 4
	_ridge.fractal_gain = 0.42
	_mesa = DuneField._noise(world_seed + 27, 640.0)
	_river = DuneField._noise(world_seed + 28, 1500.0)
	_wander = DuneField._noise(world_seed + 29, 2300.0)
	_bend = DuneField._noise(world_seed + 30, 620.0)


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

## axis 0: road along x near z = line * ROAD. axis 1: along z near x = line * ROAD.
func road_kind(axis: int, line: int) -> int:
	var h := absi(hash(Vector3i(axis, line, _seed))) % 100
	return ASPHALT if h < 42 else (DIRT if h < 84 else NO_ROAD)


func road_center(axis: int, line: int, t: float) -> float:
	# small numbers: noise works in single precision, a big offset would make the road jagged
	var lane := float(absi(hash(Vector3i(line, axis, _seed + 5))) % 4096) * 3.0
	return line * ROAD + WANDER * _wander.get_noise_2d(t, lane) + 55.0 * _bend.get_noise_2d(t, lane)


## Signed distance to the nearest road of each axis and its kind: (d0, d1, kind0, kind1).
func roads(x: float, z: float) -> Vector4:
	var out := Vector4(NEAR, NEAR, 0, 0)
	for axis in 2:
		var t := x if axis == 0 else z
		var s := z if axis == 0 else x
		var line := roundi(s / ROAD)
		var kind := road_kind(axis, line)
		if kind == NO_ROAD:
			continue
		out[axis + 2] = kind
		var off := s - road_center(axis, line, t)
		if absf(off) < NEAR * 1.6:
			var lean := (road_center(axis, line, t + 2.0) - road_center(axis, line, t - 2.0)) * 0.25
			out[axis] = clampf(off / sqrt(1.0 + lean * lean), -NEAR, NEAR)
		else:
			out[axis] = signf(off) * NEAR
	return out


## Height of the road surface along a road.
func road_height(axis: int, line: int, t: float) -> float:
	var n := floori(t / CHUNK)
	var key := Vector3i(axis, line, n)
	_lock.lock()
	var have = _profiles.get(key)
	_lock.unlock()
	if have == null:
		have = _profile(axis, line, n)
		_lock.lock()
		if _profiles.size() > 3000:
			_profiles.clear()
		_profiles[key] = have
		_lock.unlock()
	# cubic B-spline: smooth in slope too
	var u := (t - n * CHUNK) / STEP
	var i := mini(int(u), int(CHUNK / STEP) - 1)
	var f := u - i
	var g := 1.0 - f
	return (g * g * g * have[i] + (3.0 * f * f * f - 6.0 * f * f + 4.0) * have[i + 1]
			+ (3.0 * g * g * g - 6.0 * g * g + 4.0) * have[i + 2] + f * f * f * have[i + 3]) / 6.0


func _land_on_road(axis: int, line: int, t: float) -> float:
	var s := road_center(axis, line, t)
	return natural(t, s) if axis == 0 else natural(s, t)


static func _blur_weight(j: int) -> float:
	return exp(-0.5 * pow(j * STEP / 48.0, 2.0))


func _smooth_land(axis: int, line: int, t: float) -> float:
	var h := 0.0
	var sum := 0.0
	for j in range(-BLUR, BLUR + 1):
		var w := _blur_weight(j)
		h += w * _land_on_road(axis, line, t + j * STEP)
		sum += w
	return h / sum


func _profile(axis: int, line: int, n: int) -> PackedFloat64Array:
	var count := int(CHUNK / STEP) + 3
	var t0 := n * CHUNK - STEP
	var land := PackedFloat64Array()
	for i in count + 2 * BLUR:
		land.append(_land_on_road(axis, line, t0 + (i - BLUR) * STEP))
	var out := PackedFloat64Array()
	for i in count:
		var h := 0.0
		var sum := 0.0
		for j in range(-BLUR, BLUR + 1):
			var w := _blur_weight(j)
			h += w * land[i + BLUR + j]
			sum += w
		out.append(h / sum)
	# crossings: both roads come to the same height there
	var other := 1 - axis
	for c in range(roundi(t0 / ROAD) - 1, roundi((t0 + CHUNK) / ROAD) + 2):
		if road_kind(other, c) == NO_ROAD:
			continue
		var t := c * ROAD
		var s := 0.0
		for k in 40:
			s = road_center(axis, line, t)
			t = lerpf(t, road_center(other, c, s), 0.8)
		if t < t0 - 180.0 or t > t0 + CHUNK + 180.0:
			continue
		var own := _smooth_land(axis, line, t)
		var lift := (_smooth_land(other, c, s) - own) * 0.5
		for i in count:
			out[i] += lift * (1.0 - smoothstep(14.0, 170.0, absf(t0 + i * STEP - t)))
	return out


# --- relief -------------------------------------------------------------------

## The land without roads and boulders.
func natural(x: float, z: float) -> float:
	return _land(x, z, regions(x, z), roads(x, z))


func _land(x: float, z: float, w: PackedFloat64Array, r: Vector4) -> float:
	var road := minf(absf(r.x), absf(r.y))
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
		var ridge := clampf(_ridge.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)
		var open := lerpf(0.10, 1.0, smoothstep(15.0, NEAR, road))    # valleys for the roads
		h += w[MOUNTAINS] * (12.0 + hills * 18.0 + open * (245.0 * ridge * ridge + mid * 9.0 + small * 3.0) + rough * 0.18)
	if w[STEPPE] > 0.0:
		h += w[STEPPE] * (hills * 26.0 + mid * 11.0 + small * 1.4 + rough * 0.07)
	h -= _river_depth(w) * river(x, z)
	return h + _crater(x, z) * (1.0 - w[LAKE] * 0.7) * smoothstep(60.0, 180.0, road)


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
func boulder_density(w: PackedFloat64Array, r: Vector4, bed: float) -> float:
	var d := w[ROCKY] * 0.30 + w[CANYON] * 0.22 + w[MOUNTAINS] * 0.34 + w[STEPPE] * 0.05
	d += bed * 0.25 * (1.0 - w[DUNES] - w[LAKE])
	return d * smoothstep(8.0, 22.0, minf(absf(r.x), absf(r.y)))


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
	return radius * 0.48 * smoothstep(rare, rare + 0.06, density)


func height(x: float, z: float) -> float:
	var w := regions(x, z)
	var r := roads(x, z)
	var h := _with_roads(x, z, _land(x, z, w, r), r)
	if w[DUNES] + w[LAKE] < 0.95 and minf(absf(r.x), absf(r.y)) > 8.0:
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
func _with_roads(x: float, z: float, h: float, r: Vector4) -> float:
	var sum := 0.0
	var mixed := 0.0
	var keep := 1.0
	for axis in 2:
		var d := absf(r[axis])
		if d > 82.0 or r[axis + 2] == 0.0:
			continue
		var t := x if axis == 0 else z
		var line := roundi((z if axis == 0 else x) / ROAD)
		var top := road_height(axis, line, t)
		var edge: float = HALF_WIDTH[int(r[axis + 2])] + 1.8
		var w := 1.0 - smoothstep(edge, edge + minf(6.0 + 2.6 * absf(h - top), 74.0), d)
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
	out.color = out.color.lerp(s.color, w)
	out.ripple *= 1.0 - w
	out.crack *= 1.0 - w
	if w > 0.5:
		out.name = s.name


func softness(x: float, z: float) -> float:
	var s := Surface.new()
	var n := normal(x, z)
	surface(x, z, height(x, z), n.y, s)
	return s.soft


func surface(x: float, z: float, h: float, up: float, out: Surface) -> void:
	surface_of(x, z, h, up, regions(x, z), roads(x, z), out, true)


## with_roads = false leaves the road itself to the shader, which draws it sharper.
func surface_of(x: float, z: float, h: float, up: float, w: PackedFloat64Array, r: Vector4, out: Surface, with_roads: bool) -> void:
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
				_mix(stone, ROCK, maxf(steep, smoothstep(-0.1, 0.3, small)))
				_mix(stone, SNOW, smoothstep(88.0, 122.0, h + 26.0 * small) * smoothstep(0.62, 0.78, up))
				_over(out, stone, f)
			STEPPE:
				var grass := Surface.new()
				_become(grass, GRASS)
				_mix(grass, REDSOIL, 0.5 * smoothstep(0.1, 0.5, small) + 0.5 * steep)
				_over(out, grass, f)
	_mix(out, PEBBLES, river(x, z) * (1.0 - w[DUNES]) * (1.0 - w[LAKE]) * 0.85)
	# sand blows over the roads in the dunes
	out.cover = w[DUNES] * smoothstep(0.12, 0.42, small)
	if with_roads:
		for axis in [0, 1]:
			var kind := int(r[axis + 2])
			if kind == DIRT:
				_mix(out, DIRT_ROAD, (1.0 - smoothstep(3.0, 4.0, absf(r[axis]))) * (1.0 - out.cover))
		for axis in [0, 1]:
			if int(r[axis + 2]) == ASPHALT:
				_mix(out, TARMAC, (1.0 - smoothstep(4.1, 4.5, absf(r[axis]))) * (1.0 - out.cover))


static var LOOSE := Color("c27840").srgb_to_linear()


static func _become(out: Surface, s: Surface) -> void:
	out.grip = s.grip
	out.soft = s.soft
	out.peak = s.peak
	out.roll = s.roll
	out.dust = s.dust
	out.color = s.color
	out.ripple = s.ripple
	out.crack = s.crack
	out.name = s.name


static func _over(out: Surface, s: Surface, w: float) -> void:
	var ripple := lerpf(out.ripple, s.ripple, w)
	var crack := lerpf(out.crack, s.crack, w)
	_mix(out, s, w)
	out.ripple = ripple
	out.crack = crack


## Colour on the map. `pixel` = metres per pixel, so roads stay visible.
func map_color(x: float, z: float, pixel: float) -> Color:
	var w := regions(x, z)
	var c := Color(0, 0, 0)
	for i in 6:
		c += MAP_COLORS[i] * w[i]
	c = c.lerp(Color("cfc4a8"), river(x, z) * 0.45 * (1.0 - w[DUNES]) * (1.0 - w[LAKE]))
	var r := roads(x, z)
	for axis in 2:
		if r[axis + 2] > 0.0 and absf(r[axis]) < maxf(pixel * 0.6, 5.0):
			c = Color("2c2c30") if int(r[axis + 2]) == ASPHALT else Color("6b4526")
	c.a = 1.0
	return c
