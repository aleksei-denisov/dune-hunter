class_name Forest
extends RefCounted
## Where the trees stand, and which of them have been run over.

const CELL := 8.0
enum {BIRCH, SPRUCE, SNAG, SAPLING}

class Stem extends RefCounted:
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var r := 0.12          # m of the trunk
	var tall := 12.0
	var kind := BIRCH
	var turn := 0.0
	var holds := 1e9       # N, then it breaks
	var down := false
	var fell := 0.0        # 0 .. 1
	var way := Vector3.ZERO
	var tag := 0           # where it is drawn


var map: BogMap
var all: Array[Stem] = []
var _cells := {}


func _init(on: BogMap) -> void:
	map = on
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var groves := FastNoiseLite.new()
	groves.seed = 31
	groves.frequency = 0.012
	var kinds := FastNoiseLite.new()
	kinds.seed = 32
	kinds.frequency = 0.02
	var step_ := 4.4
	var many := int(BogMap.SIZE / step_)
	for j in many:
		for i in many:
			var x := (i + dice.randf()) * step_
			var z := (j + dice.randf()) * step_
			var luck := dice.randf()
			var size_ := dice.randf()
			var turn := dice.randf() * TAU
			var kind_luck := dice.randf()
			if x < 6.0 or z < 6.0 or x > BogMap.SIZE - 6.0 or z > BogMap.SIZE - 6.0:
				continue
			var h := map.virgin(x, z)
			if h < 0.35 or map.rock(x, z) > 0.55:
				continue
			# thickets and wide glades, one can drive between them
			var chance := (0.66 + 0.9 * groves.get_noise_2d(x, z)) * (1.0 - 0.88 * map.glade(x, z))
			var mire := map.deep(x, z) > 0.36 and map.liquid(x, z) > 0.55
			if mire:
				chance = 0.07              # dead trees stand in the swamp
			elif map.liquid(x, z) > 0.46:
				chance = maxf(chance, 0.22)
			chance *= 1.0 - 0.8 * smoothstep(34.0, 52.0, h)
			var d := absf(map.road_at(x, z).x)
			if d < 3.3:
				continue
			var side := map.trail_at(x, z)
			if side < 2.7:
				continue
			if d < 6.0 or side < 4.5:
				chance *= 0.35
			if Vector2(x - 112, z - 664).length() < 17.0:
				chance = 0.0
			if luck > chance:
				continue
			var t := Stem.new()
			t.x = x
			t.z = z
			t.y = h
			t.turn = turn
			var dark := kinds.get_noise_2d(x, z)
			if kind_luck < 0.26 or d < 5.0 or side < 3.6:
				t.kind = SAPLING
				t.r = 0.022 + 0.028 * size_
				t.tall = 2.6 + 3.0 * size_
				t.holds = 1500.0 + 9000.0 * size_
			elif kind_luck < 0.31 or mire:
				t.kind = SNAG
				t.r = 0.09 + 0.09 * size_
				t.tall = 4.0 + 7.0 * size_
				t.holds = 16000.0 + 22000.0 * size_
			elif dark + (kind_luck - 0.5) * 0.5 > 0.02:
				t.kind = SPRUCE
				t.tall = 9.0 + 11.0 * size_
				t.r = t.tall * 0.011
			else:
				t.kind = BIRCH
				t.tall = 9.0 + 8.0 * size_
				t.r = t.tall * 0.0095
			if t.kind in [BIRCH, SPRUCE]:
				t.holds = 26000.0 * pow(t.r / 0.10, 3.0)
			all.append(t)
			var c := Vector2i(floori(x / CELL), floori(z / CELL))
			if not _cells.has(c):
				_cells[c] = []
			_cells[c].append(t)


func near(at: Vector3, reach: float) -> Array:
	var out := []
	for j in range(floori((at.z - reach) / CELL), floori((at.z + reach) / CELL) + 1):
		for i in range(floori((at.x - reach) / CELL), floori((at.x + reach) / CELL) + 1):
			var list = _cells.get(Vector2i(i, j))
			if list == null:
				continue
			for t: Stem in list:
				if absf(t.x - at.x) < reach and absf(t.z - at.z) < reach:
					out.append(t)
	return out


## The best trunk ahead to tie the winch to, null if there is none.
func anchor(from: Vector3, ahead: Vector3, reach: float) -> Stem:
	var best: Stem = null
	var score := INF
	for t: Stem in near(from, reach):
		if t.down or t.r < 0.085:
			continue
		var d := Vector3(t.x, t.y + 0.7, t.z) - from
		var far := d.length()
		var off := Vector3(d.x, 0, d.z).normalized().dot(Vector3(ahead.x, 0, ahead.z).normalized())
		if far < 5.0 or far > reach or off < 0.5:
			continue
		var s := absf(far - reach * 0.6) * 0.03 + (1.0 - off) * 3.0
		if s < score:
			score = s
			best = t
	return best
