class_name BogMap
extends Ground
## The taiga the crawler drives in: 768 x 768 m, laid out by hand, always the same. A winter
## road runs in a loop over a pass, through a river, across a lake and through mud baths.
## Nobody has to stay on it: the low ground is one swamp with dry islands, side tracks cross
## the forest, there are glades between the trees, and the ground is soft everywhere.
##
## Every half metre the map knows the firm ground, the mud on top of it and how liquid that
## is. What the tracks do to it is kept apart, in Mudwork, and never goes away.
## It is worked out once on all processor cores and then kept in a file.
## x runs east, z south, both 0 .. SIZE. The river and the lake stand at height 0.

const SIZE := 768.0
const CELL := 0.5
const N := 1537                  # nodes per side
const VERSION := 21              # change it when the map changes, or the old file is used
const TRACK := 1.09              # m from the middle to an old rut
const DRY := -1000.0

## The winter road: x, z, height, the mud on it in m, how liquid 0 .. 1
const ROAD := [
	[96, 664, 5.6, 0.10, 0.20], [138, 652, 5.2, 0.12, 0.25], [176, 634, 4.9, 0.28, 0.45], [214, 622, 4.6, 0.32, 0.55],
	[250, 606, 3.6, 0.35, 0.65], [296, 594, 3.4, 0.35, 0.65], [336, 596, 4.0, 0.22, 0.45], [380, 602, 3.7, 0.30, 0.6],
	[424, 592, 4.2, 0.20, 0.45], [452, 566, 4.6, 0.20, 0.4], [464, 532, 3.4, 0.25, 0.5], [470, 508, 1.6, 0.30, 0.6],
	[470, 482, -0.95, 0.08, 0.3], [466, 456, 1.3, 0.28, 0.6], [450, 426, 4.4, 0.22, 0.5], [428, 392, 7.0, 0.20, 0.45],
	[410, 356, 13.0, 0.14, 0.4], [414, 322, 24.5, 0.07, 0.3], [424, 294, 31.0, 0.06, 0.3], [412, 262, 43.0, 0.05, 0.3],
	[418, 236, 47.0, 0.06, 0.3], [446, 212, 47.5, 0.10, 0.35], [482, 204, 43.0, 0.16, 0.5], [524, 214, 34.0, 0.20, 0.55],
	[566, 210, 25.0, 0.22, 0.6], [604, 226, 15.0, 0.22, 0.6], [634, 254, 7.5, 0.26, 0.6], [656, 286, 3.6, 0.35, 0.7],
	[660, 322, 2.6, 0.45, 0.75], [650, 358, 1.8, 0.45, 0.8], [640, 388, 0.7, 0.35, 0.7], [630, 412, -1.6, 0.2, 0.6],
	[614, 448, -2.9, 0.2, 0.6], [598, 482, -1.6, 0.2, 0.6], [590, 504, 1.5, 0.40, 0.75], [572, 532, 4.0, 0.28, 0.5],
	[546, 560, 4.6, 0.22, 0.45], [530, 594, 4.4, 0.25, 0.5], [506, 634, 3.9, 0.35, 0.6], [462, 664, 3.7, 0.40, 0.65],
	[410, 678, 4.2, 0.30, 0.55], [350, 676, 4.8, 0.22, 0.45], [290, 682, 5.0, 0.28, 0.5], [230, 690, 5.2, 0.24, 0.45],
	[170, 686, 5.5, 0.18, 0.35], [118, 684, 5.7, 0.12, 0.25], [92, 674, 5.7, 0.10, 0.2],
]

## Mud baths: name, x, z, half length, half width, turned by (rad), depth, how liquid
const BATHS := [
	["Лужа", 196, 628, 12, 5.0, -0.35, 0.42, 0.75],
	["Чёрная ванна", 380, 601, 25, 11, -0.05, 0.85, 0.80],
	["Корыто", 458, 548, 10, 6, 1.25, 0.60, 0.70],
	["Глинка", 440, 411, 13, 6.5, 0.95, 0.65, 0.65],
	["Топь", 658, 304, 17, 12, 1.45, 0.90, 0.85],
	["Чаруса", 654, 342, 15, 11, 1.8, 1.05, 0.92],
	["Квашня", 538, 577, 11, 6.5, 1.85, 0.70, 0.75],
	["Прорва", 484, 651, 32, 15, -0.55, 1.15, 0.88],
	["Кисель", 288, 682, 14, 7, 0.05, 0.75, 0.85],
	["Жижа", 212, 689, 9, 6, 0.0, 0.50, 0.90],
	# away from the road
	["Барсучья топь", 205, 402, 25, 15, 0.2, 0.80, 0.78], ["Гнилая поляна", 320, 640, 20, 13, 1.4, 0.75, 0.72],
	["Лосиная грязь", 162, 553, 22, 14, -0.5, 0.90, 0.80], ["Медвежий угол", 640, 600, 25, 17, 0.4, 0.85, 0.75],
	["Дальний угол", 706, 345, 18, 10, 1.5, 0.70, 0.70], ["Сырой лог", 240, 332, 18, 9, 0.1, 0.60, 0.66],
]

## Side tracks through the forest, x and z. Nobody has levelled them, they are only wet.
const TRAILS := [
	[[450, 426], [400, 408], [340, 414], [280, 396], [214, 402], [150, 430], [118, 468], [112, 520], [128, 590], [118, 648]],
	[[300, 594], [322, 626], [318, 655], [350, 676]],
	[[424, 592], [432, 632], [410, 678]],
	[[470, 508], [510, 530], [546, 560]],
	[[250, 606], [232, 560], [190, 540], [150, 560], [128, 590]],
	[[280, 396], [300, 440], [336, 466], [340, 500], [328, 560], [336, 596]],
	[[656, 286], [700, 310], [712, 370], [690, 420]],
	[[214, 402], [190, 350], [240, 330], [300, 350], [340, 414]],
	[[530, 594], [580, 620], [640, 600], [682, 550], [660, 505]],
	[[640, 600], [604, 668], [540, 690], [462, 664]],
]
const SWAMP := 5.2               # m, height of the low ground

const RIVER := [[-40, 470], [60, 492], [150, 470], [240, 500], [330, 470], [410, 486], [470, 482], [540, 464], [592, 452]]

## What lies on the way: name, x, z, radius. Passing it counts.
const PLACES := [
	["Старая просека", 176, 634, 16], ["Гать", 290, 595, 24], ["Чёрная ванна", 380, 601, 22], ["Бурелом", 456, 560, 16],
	["Каменный брод", 470, 482, 15], ["Подъём", 414, 322, 16], ["Перевал", 418, 236, 16], ["Глиняный овраг", 566, 210, 18],
	["Топь", 656, 320, 24], ["Озеро, вплавь", 614, 448, 20], ["Скользкий берег", 590, 504, 12], ["Завал", 546, 560, 14],
	["Прорва", 484, 651, 28], ["Кисель", 288, 682, 16], ["Двор", 104, 668, 16],
	["Барсучья топь", 205, 402, 18], ["Гнилая поляна", 320, 640, 15], ["Лосиная грязь", 162, 553, 17], ["Медвежий угол", 640, 600, 19],
	["Дальний угол", 706, 345, 14], ["Сырой лог", 240, 332, 14],
]

const START := Vector3(112, 660, 1.35)        # x, z, heading

var bed := PackedFloat32Array()        # firm ground
var mud := PackedFloat32Array()        # m of mud on it
var soup := PackedFloat32Array()       # 0 a firm crust .. 1 liquid
var pool := PackedFloat32Array()       # height of the water that stands in the mud, DRY = none
var stony := PackedFloat32Array()      # bare rock
var worn := PackedFloat32Array()       # the road
var slope_x := PackedFloat32Array()    # of the surface, for the picture
var slope_z := PackedFloat32Array()
var road := PackedVector3Array()       # x, height, z every 2 m
var road_mud := PackedVector2Array()
var work: Mudwork                      # what the tracks have done
var took := 0.0                        # s it took to work out or to load
var from_file := false

var _wide := FastNoiseLite.new()
var _mid := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _spots := FastNoiseLite.new()
var _near := {}                        # Vector2i of 16 m -> numbers of road pieces close to it
var _river := PackedVector2Array()
var _trails: Array[PackedVector2Array] = []
var _trail_near := {}                  # Vector2i of 16 m -> [trail, piece] close to it
var _levels := PackedFloat32Array()    # height of every bath
var _glades := FastNoiseLite.new()
var _done := 0


func _init(kept := true) -> void:
	for k in [[_wide, 3, 0.0075, 4], [_mid, 4, 0.045, 3], [_fine, 5, 0.23, 3], [_spots, 6, 0.09, 2], [_glades, 7, 0.013, 2]]:
		k[0].seed = k[1]
		k[0].frequency = k[2]
		k[0].fractal_octaves = k[3]
	_lay_road()
	_lay_trails()
	for b: Array in BATHS:
		_levels.append(bath_level(b))
	work = Mudwork.new(self)
	var t := Time.get_ticks_msec()
	if not (kept and _load()):
		_work_out()
		if kept:
			_save()
	took = (Time.get_ticks_msec() - t) * 0.001


# --- laying it out ------------------------------------------------------------------

static func _spline(p: Array, q: Array, r: Array, s: Array, t: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in p.size():
		out.append(0.5 * (2.0 * q[i] + (r[i] - p[i]) * t + (2.0 * p[i] - 5.0 * q[i] + 4.0 * r[i] - s[i]) * t * t + (3.0 * q[i] - p[i] - 3.0 * r[i] + s[i]) * t * t * t))
	return out


func _lay_road() -> void:
	var n := ROAD.size()
	for i in n:
		var a: Array = ROAD[i]
		var b: Array = ROAD[(i + 1) % n]
		var far := Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1]))
		var steps := maxi(int(far / 2.0), 1)
		for k in steps:
			var v := _spline(ROAD[(i + n - 1) % n], a, b, ROAD[(i + 2) % n], float(k) / steps)
			road.append(Vector3(v[0], v[2], v[1]))
			road_mud.append(Vector2(maxf(v[3], 0.04), clampf(v[4], 0.0, 1.0)))
	for i in road.size():
		var c := Vector2i(floori(road[i].x / 16.0), floori(road[i].z / 16.0))
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var k := c + Vector2i(dx, dz)
				if not _near.has(k):
					_near[k] = PackedInt32Array()
				_near[k].append(i)
	for i in RIVER.size() - 1:
		for k in 12:
			var v := _spline(RIVER[maxi(i - 1, 0)], RIVER[i], RIVER[i + 1], RIVER[mini(i + 2, RIVER.size() - 1)], k / 12.0)
			_river.append(Vector2(v[0], v[1]))
	_river.append(Vector2(RIVER[-1][0], RIVER[-1][1]))


func _lay_trails() -> void:
	for t: Array in TRAILS:
		var line := PackedVector2Array()
		for i in t.size() - 1:
			for k in 6:
				var v := _spline(t[maxi(i - 1, 0)], t[i], t[i + 1], t[mini(i + 2, t.size() - 1)], k / 6.0)
				line.append(Vector2(v[0], v[1]))
		line.append(Vector2(t[-1][0], t[-1][1]))
		for i in line.size() - 1:
			var lo := line[i].min(line[i + 1]) - Vector2.ONE * 8.0
			var hi := line[i].max(line[i + 1]) + Vector2.ONE * 8.0
			for cz in range(floori(lo.y / 16.0), floori(hi.y / 16.0) + 1):
				for cx in range(floori(lo.x / 16.0), floori(hi.x / 16.0) + 1):
					var c := Vector2i(cx, cz)
					if not _trail_near.has(c):
						_trail_near[c] = []
					_trail_near[c].append(Vector2i(_trails.size(), i))
		_trails.append(line)


## Metres to the middle of the nearest side track, 100 when there is none within 8 m.
func trail_at(x: float, z: float) -> float:
	var list = _trail_near.get(Vector2i(floori(x / 16.0), floori(z / 16.0)))
	if list == null:
		return 100.0
	var best := 100.0 * 100.0
	var p := Vector2(x, z)
	for k: Vector2i in list:
		var line := _trails[k.x]
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, line[k.y], line[k.y + 1]).distance_squared_to(p))
	return sqrt(best)


## How open the forest is: 0 a thicket .. 1 a glade.
func glade(x: float, z: float) -> float:
	return smoothstep(-0.16, 0.20, _glades.get_noise_2d(x, z))


## The land without road and baths: height, rock, swamp 0 .. 1.
func _land(x: float, z: float, wide: float, mid: float, fine: float) -> Vector3:
	# a ridge from west to east, hills all around the edge
	var over := (z - 232.0 + 26.0 * sin(x * 0.011)) / 74.0
	var ridge := 62.0 * exp(-over * over) * (1.0 - 0.24 * exp(-pow((x - 418.0) / 34.0, 2.0)))
	var edge := maxf(maxf(60.0 - x, x - 716.0), maxf(60.0 - z, z - 716.0))
	var h := 6.0 + 9.0 * wide + 1.4 * mid + ridge * (1.0 + 0.35 * wide) + 0.30 * maxf(edge, 0.0)
	var rocky := smoothstep(16.0, 40.0, h) * smoothstep(-0.25, 0.25, mid + 0.4 * wide)
	h += rocky * (1.1 * fine + 1.6 * absf(mid))
	# everything low is one flat swamp
	if h < SWAMP + 6.0:
		h = SWAMP + 1.2 * log(1.0 + exp((h - SWAMP) / 1.2))
	return Vector3(h, rocky, smoothstep(7.3, 6.1, h))


## [metres to the middle of the road (right is positive), index with a fraction], INF when far away.
func road_at(x: float, z: float) -> Vector2:
	var list = _near.get(Vector2i(floori(x / 16.0), floori(z / 16.0)))
	if list == null:
		return Vector2(INF, 0.0)
	var best := INF
	var at := 0.0
	var side := 1.0
	var n := road.size()
	for i: int in list:
		var a := road[i]
		var dx := x - a.x
		var dz := z - a.z
		if absf(dx) > 34.0 or absf(dz) > 34.0:
			continue
		var b := road[(i + 1) % n]
		var ex := b.x - a.x
		var ez := b.z - a.z
		var t := clampf((dx * ex + dz * ez) / (ex * ex + ez * ez), 0.0, 1.0)
		var px := dx - ex * t
		var pz := dz - ez * t
		var d := px * px + pz * pz
		if d < best:
			best = d
			at = i + t
			side = 1.0 if ex * dz - ez * dx > 0.0 else -1.0
	return Vector2(sqrt(best) * side, at) if best < INF else Vector2(INF, 0.0)


func _river_distance(x: float, z: float) -> float:
	if z < 400.0 or z > 560.0 or x > 640.0:
		return 1000.0
	var best := 1e9
	var p := Vector2(x, z)
	for i in _river.size() - 1:
		if absf(_river[i].x - x) > 90.0:
			continue
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, _river[i], _river[i + 1]).distance_squared_to(p))
	return sqrt(best)


## One node. Out: [firm ground, mud, liquid, pool, rock, road]
func _node(x: float, z: float) -> PackedFloat32Array:
	var wide := _wide.get_noise_2d(x, z)
	var mid := _mid.get_noise_2d(x, z)
	var fine := _fine.get_noise_2d(x, z)
	var land := _land(x, z, wide, mid, fine)
	var h := land.x
	var rocky := land.y
	var swamp := land.z
	# river and lake
	var lake := Vector2((x - 622.0) / 72.0, (z - 446.0) / 43.0).length() + 0.10 * mid + 0.08 * wide
	h = lerpf(h, 1.0, smoothstep(1.5, 1.08, lake) * 0.9)
	var r := _river_distance(x, z) + 3.0 * mid
	h = lerpf(h, 0.9, smoothstep(34.0, 13.0, r) * 0.85)
	h = lerpf(h, -1.5 - 0.5 * mid, smoothstep(14.5, 6.0, r))
	h = lerpf(h, -3.0 + 0.4 * mid, smoothstep(1.03, 0.72, lake))
	h += 0.10 * fine
	swamp *= smoothstep(15.0, 36.0, r) * smoothstep(1.05, 1.5, lake)
	# rotten leaves and roots over wet clay
	var spot := clampf(0.5 + 1.3 * _spots.get_noise_2d(x + 200.0, z), 0.0, 1.0)
	var valley := smoothstep(22.0, 9.0, h)
	var soft := lerpf(0.035, 0.10 + 0.20 * spot, valley)
	var liquid := lerpf(0.25, 0.47, valley)
	var water := DRY
	if swamp > 0.0:
		var island := smoothstep(0.10, 0.28, _mid.get_noise_2d(x * 1.3 + 300.0, z * 1.3))
		h += swamp * (0.12 * fine + 0.26 * _spots.get_noise_2d(x * 1.4, z * 1.4 + 90.0) + 0.45 * island)
		var mire := swamp * (1.0 - 0.9 * island)
		soft = lerpf(soft, 0.45 + 0.55 * spot, mire)
		liquid = lerpf(liquid, 0.64 + 0.18 * clampf(0.5 + mid, 0.0, 1.0), mire)
	if h < 0.3:                     # silt under the water and a wet shore
		soft = 0.12
		liquid = 0.55
	# the road
	var at := road_at(x, z)
	var d := absf(at.x)
	var tread := 0.0
	var steep_rock := 0.0
	var side := trail_at(x, z)
	if side < 5.0 and h > 0.3:
		var on := smoothstep(2.9, 1.5, side + 0.7 * fine) * (1.0 - 0.8 * rocky)
		var patch := clampf(0.8 + 1.2 * _spots.get_noise_2d(x, z), 0.3, 1.5)
		soft = maxf(soft, lerpf(soft, 0.62 * patch * lerpf(0.4, 1.0, valley), on))
		liquid = maxf(liquid, lerpf(liquid, 0.64, on))
		h -= 0.24 * on * exp(-pow((side - TRACK) / 0.32, 2.0)) * clampf(0.7 + 1.5 * _spots.get_noise_2d(z * 1.3, x * 1.3), 0.0, 1.3)
		tread = on * 0.9
	if d < 34.0:
		var i := int(at.y) % road.size()
		var j := (i + 1) % road.size()
		var t := at.y - floorf(at.y)
		var high := lerpf(road[i].y, road[j].y, t)
		var in_water := smoothstep(0.6, -0.4, high)
		var on := smoothstep(26.0 - 10.0 * in_water, 4.5, d + 2.0 * mid)
		h = lerpf(h, high + 0.16 * fine * (1.0 - in_water) + 0.25 * mid, on)
		var main_ := smoothstep(3.6, 1.9, d + 0.9 * fine)
		var other := tread
		tread = main_
		var m := road_mud[i].lerp(road_mud[j], t)
		var patch := clampf(0.75 + 1.3 * _spots.get_noise_2d(x, z), 0.25, 1.6)
		# down in the taiga the road has been churned knee-deep, on the rock there is little
		soft = lerpf(soft, m.x * patch * lerpf(1.0, 2.0, smoothstep(0.30, 0.55, m.y)), tread)
		liquid = lerpf(liquid, m.y, tread)
		# water gathers in what is pressed deep, where the road is level
		if tread > 0.0 and m.y > 0.42 and absf(road[j].y - road[i].y) < 0.10 and high > 0.5:
			water = high + 0.25 * mid - lerpf(0.27, 0.16, m.y) + 0.10 * _spots.get_noise_2d(x * 0.5, z * 0.5 + 70.0)
		# others have been here before
		var rut := exp(-pow((d - TRACK) / 0.32, 2.0)) * clampf(0.7 + 1.5 * _spots.get_noise_2d(at.y * 2.0, 40.0 + signf(at.x) * 9.0), 0.0, 1.3)
		h -= rut * minf(0.10 + m.x * 0.6, 0.32) * (1.0 - in_water)
		tread = maxf(main_, other)
		steep_rock = smoothstep(12.0, 22.0, high)
		if steep_rock > 0.0:
			# the climb is stone: steps, slabs, washed-out gutters
			var step_ := _spots.get_noise_2d(at.y * 5.0, 7.0)
			var up_side := float(at.y > 88.0 and at.y < 200.0)
			h += steep_rock * (0.34 * smoothstep(-0.05, 0.12, step_) * up_side + 0.16 * fine)
			var gutter := exp(-pow((at.x - 1.6 * _spots.get_noise_2d(at.y * 0.8, 90.0) * 2.0) / 0.55, 2.0))
			h -= steep_rock * gutter * 0.38
			rocky = maxf(rocky, steep_rock * up_side * 0.9)
			rocky = lerpf(rocky, rocky * 0.25, tread * (1.0 - up_side))
	# boulders
	var cx := floorf(x / 5.0)
	var cz := floorf(z / 5.0)
	var roll := absi(hash(Vector2i(int(cx), int(cz))))
	var chance := 0.04 + 0.5 * rocky + 0.35 * float(d < 9.0 and at.y > 78.0 and at.y < 92.0)
	if (roll % 1000) * 0.001 < chance:
		var br := 0.5 + (roll / 1000 % 100) * 0.011
		var bx := (cx + 0.3 + (roll / 7 % 100) * 0.004) * 5.0
		var bz := (cz + 0.3 + (roll / 13 % 100) * 0.004) * 5.0
		var q := Vector2(x - bx, z - bz).length() / br
		if q < 1.0:
			var tall := br * (0.28 if d < 3.5 else 0.55)
			h += tall * sqrt(1.0 - q * q)
			rocky = 1.0
			soft = 0.0
	if swamp > 0.0:              # one water level under all of it, not where the road or a bank goes lower
		water = maxf(water, SWAMP + 0.06 - 4.0 * maxf(SWAMP - 0.25 - h, 0.0))
	# mud baths
	for n in BATHS.size():
		var b: Array = BATHS[n]
		var bx: float = x - b[1]
		var bz: float = z - b[2]
		if absf(bx) > 60.0 or absf(bz) > 60.0:
			continue
		var c := cos(b[5])
		var s := sin(b[5])
		var e := Vector2((bx * c + bz * s) / b[3], (-bx * s + bz * c) / b[4]).length() + 0.22 * mid + 0.05 * fine
		if e > 2.4:
			continue
		var level := _levels[n]
		h = lerpf(h, level + 0.35 * smoothstep(1.0, 1.5, e) + 0.10 * mid, smoothstep(2.3, 1.05, e))
		var inside := smoothstep(1.03, 0.62, e)
		if inside > 0.0:
			var deep: float = b[6] * inside * clampf(0.86 + 0.75 * _spots.get_noise_2d(x * 0.8, z * 0.8), 0.35, 1.3)
			h = level + 0.07 * mid + 0.09 * fine + 0.13 * _spots.get_noise_2d(x * 1.7, z * 1.7 + 30.0) + 0.05 * (1.0 - inside)
			soft = maxf(soft, deep + 0.05)
			liquid = lerpf(liquid, b[7], inside)
			rocky *= 1.0 - inside
			# the crust hides it: it stands lower and shows in the hollows and in every rut
			water = level - lerpf(0.26, 0.12, smoothstep(0.65, 0.95, b[7])) + 0.17 * smoothstep(0.05, 0.40, _spots.get_noise_2d(x * 0.7 + 50.0, z * 0.7))
	if h < 0.0:
		water = DRY
	soft *= 1.0 - 0.85 * rocky
	return PackedFloat32Array([h - soft, soft, liquid, water, rocky, tread])


## Height at which the mud of a bath stands: a little below the road that leads through it, or
## below the forest around it.
func bath_level(b: Array) -> float:
	var at := road_at(b[1], b[2])
	if absf(at.x) > 20.0:
		return _land(b[1], b[2], _wide.get_noise_2d(b[1], b[2]), 0.0, 0.0).x - 0.15
	return lerpf(road[int(at.y) % road.size()].y, road[(int(at.y) + 1) % road.size()].y, at.y - floorf(at.y)) - 0.22


func _work_out() -> void:
	for a in [bed, mud, soup, pool, stony, worn, slope_x, slope_z]:
		a.resize(N * N)
	var bands := 48
	var parts := []
	parts.resize(bands)
	var id := WorkerThreadPool.add_group_task(func(b: int) -> void:
		var from := b * N / bands
		var to := (b + 1) * N / bands
		var out := []
		for q in 6:
			var a := PackedFloat32Array()
			a.resize((to - from) * N)
			out.append(a)
		var o0: PackedFloat32Array = out[0]
		var o1: PackedFloat32Array = out[1]
		var o2: PackedFloat32Array = out[2]
		var o3: PackedFloat32Array = out[3]
		var o4: PackedFloat32Array = out[4]
		var o5: PackedFloat32Array = out[5]
		var k := 0
		for j in range(from, to):
			for i in N:
				var v := _node(i * CELL, j * CELL)
				o0[k] = v[0]
				o1[k] = v[1]
				o2[k] = v[2]
				o3[k] = v[3]
				o4[k] = v[4]
				o5[k] = v[5]
				k += 1
		parts[b] = [o0, o1, o2, o3, o4, o5], bands, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(id)
	var all := []
	for q in 6:
		var a := PackedFloat32Array()
		for b in bands:
			a.append_array(parts[b][q])
		all.append(a)
	bed = all[0]
	mud = all[1]
	soup = all[2]
	pool = all[3]
	stony = all[4]
	worn = all[5]
	_slopes()


func _slopes() -> void:
	var bands := 32
	var parts := []
	parts.resize(bands)
	var id := WorkerThreadPool.add_group_task(func(b: int) -> void:
		var from := b * N / bands
		var to := (b + 1) * N / bands
		var sx := PackedFloat32Array()
		var sz := PackedFloat32Array()
		sx.resize((to - from) * N)
		sz.resize((to - from) * N)
		var k := 0
		for j in range(from, to):
			var up := maxi(j - 1, 0) * N
			var down := mini(j + 1, N - 1) * N
			var row := j * N
			for i in N:
				var l := row + maxi(i - 1, 0)
				var r := row + mini(i + 1, N - 1)
				sx[k] = (bed[r] + mud[r] - bed[l] - mud[l]) / (2.0 * CELL)
				sz[k] = (bed[down + i] + mud[down + i] - bed[up + i] - mud[up + i]) / (2.0 * CELL)
				k += 1
		parts[b] = [sx, sz], bands, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(id)
	slope_x = PackedFloat32Array()
	slope_z = PackedFloat32Array()
	for p in parts:
		slope_x.append_array(p[0])
		slope_z.append_array(p[1])


# --- keeping it -----------------------------------------------------------------------

func _file() -> String:
	return "user://bog_%d.map" % VERSION


func _save() -> void:
	var f := FileAccess.open_compressed(_file(), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	for a in [bed, mud, soup, pool, stony, worn, slope_x, slope_z]:
		f.store_buffer(a.to_byte_array())
	f.store_32(VERSION)
	f.close()
	for old in range(1, VERSION):
		if FileAccess.file_exists("user://bog_%d.map" % old):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://bog_%d.map" % old))


func _load() -> bool:
	if not FileAccess.file_exists(_file()):
		return false
	var f := FileAccess.open_compressed(_file(), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null or f.get_length() != N * N * 4 * 8 + 4:
		return false
	var all := []
	for q in 8:
		all.append(f.get_buffer(N * N * 4).to_float32_array())
	if f.get_32() != VERSION:
		return false
	bed = all[0]
	mud = all[1]
	soup = all[2]
	pool = all[3]
	stony = all[4]
	worn = all[5]
	slope_x = all[6]
	slope_z = all[7]
	from_file = true
	return true


# --- reading it -----------------------------------------------------------------------

func _mix(a: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf(x / CELL, 0.0, N - 1.001)
	var v := clampf(z / CELL, 0.0, N - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var c := j * N + i
	return (a[c] * (1.0 - u) + a[c + 1] * u) * (1.0 - v) + (a[c + N] * (1.0 - u) + a[c + N + 1] * u) * v


## The surface as nobody has touched it.
func virgin(x: float, z: float) -> float:
	return _mix(bed, x, z) + _mix(mud, x, z)


## The surface as it is now.
func height(x: float, z: float) -> float:
	return _mix(bed, x, z) + _mix(mud, x, z) - work.rut(x, z)


func firm(x: float, z: float) -> float:
	return _mix(bed, x, z)


func deep(x: float, z: float) -> float:
	return _mix(mud, x, z)


func liquid(x: float, z: float) -> float:
	return _mix(soup, x, z)


func rock(x: float, z: float) -> float:
	return _mix(stony, x, z)


## How much harder (+) or softer (-) the mud is here than all around, -1 .. 1.
func stiff(x: float, z: float) -> float:
	return clampf(_fine.get_noise_2d(x * 1.6, z * 1.6) * 2.2, -1.0, 1.0)


## Metres of open water over the ground: river and lake.
func water(x: float, z: float) -> float:
	return maxf(-height(x, z), 0.0)


## Speed of the river here, m/s.
func current(x: float, z: float) -> Vector3:
	if x > 560.0 or z < 420.0 or z > 540.0:
		return Vector3.ZERO
	var best := INF
	var way := Vector2.ZERO
	var p := Vector2(x, z)
	for i in _river.size() - 1:
		var d := _river[i].distance_squared_to(p)
		if d < best:
			best = d
			way = (_river[i + 1] - _river[i]).normalized()
	return Vector3(way.x, 0, way.y) * 0.7 * smoothstep(16.0, 4.0, sqrt(best))


## The road's own direction at the nearest point, in radians like CrawlerSim.heading().
func road_heading(at: float) -> float:
	var a := road[int(at) % road.size()]
	var b := road[(int(at) + 2) % road.size()]
	return atan2(b.x - a.x, -(b.z - a.z))
