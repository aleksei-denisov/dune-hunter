class_name DuneField
extends Ground
## An endless sea of dunes as a function of position. WorldField uses it for its
## dune regions. No mutable state, so worker threads may call it.
##
## Layers: broad hills, long wind-blown dunes (gentle windward side, crest,
## steep slip face), smaller cross dunes, patches of whoops, fine unevenness.

const WAVELENGTH := 135.0   # m from crest to crest
const CREST := 0.64         # where the crest lies in one wave
const WARP := 60.0          # m, bends the ridges
const HILLS := 24.0
const DUNE_MIN := 2.0
const DUNE_MAX := 19.0
const WIND := Vector2(0.94, 0.34)
const CROSS := Vector2(-0.42, 0.91)

var _hills: FastNoiseLite
var _warp: FastNoiseLite
var _amp: FastNoiseLite
var _cross: FastNoiseLite
var _whoops: FastNoiseLite
var _fine: FastNoiseLite
var _soft: FastNoiseLite


func _init(world_seed := 7) -> void:
	_hills = _noise(world_seed, 1500.0)
	_warp = _noise(world_seed + 1, 520.0)
	_amp = _noise(world_seed + 2, 850.0)
	_cross = _noise(world_seed + 3, 330.0)
	_whoops = _noise(world_seed + 4, 260.0)
	_fine = _noise(world_seed + 5, 13.0)
	_soft = _noise(world_seed + 6, 90.0)


static func _noise(s: int, size: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.seed = s
	n.frequency = 1.0 / size
	return n


## Position inside the dune wave, 0..1: windward side up to CREST, then the slip face.
func _wave(x: float, z: float) -> float:
	var u := (x * WIND.x + z * WIND.y + _warp.get_noise_2d(x, z) * WARP) / WAVELENGTH
	return u - floorf(u)


func _dune_height(x: float, z: float) -> float:
	return lerpf(DUNE_MIN, DUNE_MAX, smoothstep(-0.45, 0.6, _amp.get_noise_2d(x, z)))


func height(x: float, z: float) -> float:
	return _hills.get_noise_2d(x, z) * HILLS + shape(x, z)


## The dunes alone, without the broad hills they lie on.
func shape(x: float, z: float) -> float:
	var h := 0.0
	# main dunes: two flanks, joined by a smooth minimum that rounds the crest
	var f := _wave(x, z)
	var wind_side := pow(f / CREST, 1.5)
	var slip_side := pow((1.0 - f) / (1.0 - CREST), 1.4)
	var k := 0.10
	var m := maxf(k - absf(wind_side - slip_side), 0.0) / k
	h += _dune_height(x, z) * (minf(wind_side, slip_side) - m * m * k * 0.25)
	# smaller dunes running across
	var c := (x * CROSS.x + z * CROSS.y) / 43.0 + 0.8 * _cross.get_noise_2d(z, x)
	h += 1.3 * smoothstep(-0.1, 0.6, _cross.get_noise_2d(x, z)) * (0.5 + 0.5 * sin(c * TAU))
	# whoops: rows of bumps that work the suspension
	var w := smoothstep(0.25, 0.6, _whoops.get_noise_2d(x, z))
	if w > 0.0:
		h += 0.24 * w * sin((x * CROSS.x + z * CROSS.y) * TAU / 8.5)
	return h + 0.09 * _fine.get_noise_2d(x, z)


func softness(x: float, z: float) -> float:
	var f := _wave(x, z)
	var slip_face := smoothstep(CREST - 0.02, CREST + 0.06, f) * (1.0 - smoothstep(0.86, 1.0, f))
	var patches := smoothstep(-0.1, 0.7, _soft.get_noise_2d(x, z))
	return clampf(0.12 + 0.55 * patches + 0.5 * slip_face, 0.0, 1.0)
