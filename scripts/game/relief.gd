class_name Relief
extends RefCounted
## The land seen from above as pictures of 64 x 64 pixels: colour, light from the north-west
## and contour lines. Painted on worker threads when something asks for them; coarser ones
## stand in until the fine ones are there. Shared by the navigator and the big map.

const PX := 64
const METRES: Array[float] = [6.0, 12.0, 24.0, 48.0, 96.0]     # a pixel, by level
const LINES: Array[float] = [10.0, 10.0, 20.0, 40.0, 80.0]     # m between contour lines
const KEEP := 900

var field: WorldField
var roads := []               # [kind, points in world metres]
var _pics := {}               # Vector3i(level, x, z) -> ImageTexture
var _used := {}               # when it was last drawn
var _jobs := {}
var _wish := {}               # what this frame would like to have -> distance
var _frame := 0
var painted := 0              # tiles so far
var waiting := false          # something asked for is not there yet
var _road_job := -1
var _road_out := []
var _road_at := Vector2(INF, INF)
var _road_far := 0


func _init(world: WorldField) -> void:
	field = world


## A tile, or null while it is painted. near = how much it is wanted, small first.
func tile(k: Vector3i, near: float) -> ImageTexture:
	_used[k] = _frame
	if _pics.has(k):
		return _pics[k]
	if not _jobs.has(k):
		_wish[k] = near
	return null


## Once a frame. at = middle of what is shown, reach = m around it that need roads.
func update(at: Vector2, reach: float, many := 2) -> void:
	_frame += 1
	for k in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[k][0]):
			WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
			_pics[k] = ImageTexture.create_from_image(_jobs[k][1][0])
			_jobs.erase(k)
			painted += 1
	waiting = not _wish.is_empty() or not _jobs.is_empty()
	if not _wish.is_empty() and _jobs.size() < many:
		var order := _wish.keys()
		order.sort_custom(func(a, b): return _wish[a] < _wish[b])
		for k in order:
			if _jobs.size() >= many:
				break
			var out := []
			_jobs[k] = [WorkerThreadPool.add_task(_paint.bind(k, out)), out]
	_wish.clear()
	if _pics.size() > KEEP:
		for k in _pics.keys():
			if _frame - _used.get(k, 0) > 120:
				_pics.erase(k)
				_used.erase(k)
	var cells := clampi(ceili(reach / RoadNet.CELL) + 1, 2, 14)
	if _road_job >= 0:
		if WorkerThreadPool.is_task_completed(_road_job):
			WorkerThreadPool.wait_for_task_completion(_road_job)
			_road_job = -1
			roads = _road_out[0]
	elif at.distance_to(_road_at) > RoadNet.CELL * 0.8 or cells > _road_far:
		_road_at = at
		_road_far = cells
		_road_out = []
		_road_job = WorkerThreadPool.add_task(_find_roads.bind(at, cells, _road_out))


func busy() -> bool:
	return not _jobs.is_empty() or _road_job >= 0


func _find_roads(at: Vector2, cells: int, out: Array) -> void:
	var found := []
	for e in field.net.around(at.x, at.y, cells):
		var line := PackedVector2Array()
		for i in range(0, e.pts.size(), 4):
			line.append(Vector2(e.ox + e.pts[i].x, e.oz + e.pts[i].y))
		line.append(Vector2(e.ox + e.pts[-1].x, e.oz + e.pts[-1].y))
		found.append([e.kind, line])
	out.append(found)


func _paint(k: Vector3i, out: Array) -> void:
	var m := METRES[k.x]
	var gap := LINES[k.x]
	var wide := PX + 2
	var h := PackedFloat32Array()
	h.resize(wide * wide)
	var c := PackedColorArray()
	c.resize(wide * wide)
	var x0 := (float(k.y) * PX - 0.5) * m
	var z0 := (float(k.z) * PX - 0.5) * m
	for j in wide:
		for i in wide:
			var x := x0 + i * m
			var z := z0 + j * m
			var w := field.regions(x, z)
			h[j * wide + i] = field._land(x, z, w, RoadNet.NOTHING)
			c[j * wide + i] = field.map_ground(x, z, w)
	var img := Image.create(PX, PX, false, Image.FORMAT_RGB8)
	for j in PX:
		for i in PX:
			var n := (j + 1) * wide + i + 1
			var dx := (h[n + 1] - h[n - 1]) / (2.0 * m)
			var dz := (h[n + wide] - h[n - wide]) / (2.0 * m)
			var up := 1.0 / sqrt(1.0 + (dx * dx + dz * dz) * 6.0)       # steeper than it is, or the dunes would not show
			var light := (dx * 1.35 + dz * 1.05 + 1.10) * up
			var grey := c[n].get_luminance()          # printed colours, not paint
			var col := c[n].lerp(Color(grey, grey, grey), 0.14) * lerpf(0.42, 1.0, clampf(light, 0.0, 1.45))
			# a contour line runs where the height passes a multiple of the gap; every fifth is thick
			var steep := maxf(sqrt(dx * dx + dz * dz) * m, 0.02)
			var off := absf(fposmod(h[n] / gap + 0.5, 1.0) - 0.5) * gap / steep
			var main := absf(fposmod(h[n] / gap / 5.0 + 0.5, 1.0) - 0.5) * gap * 5.0 / steep
			var line := maxf((1.0 - smoothstep(0.3, 0.9, off)) * 0.30, (1.0 - smoothstep(0.4, 1.2, main)) * 0.50) * smoothstep(0.10, 0.5, steep / gap * 8.0)
			col = col.lerp(Color(0.30, 0.18, 0.09), line)
			img.set_pixel(i, j, Color(clampf(col.r, 0, 1), clampf(col.g, 0, 1), clampf(col.b, 0, 1)))
	out.append(img)


func finish() -> void:
	for k in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
	_jobs.clear()
	if _road_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_road_job)
		_road_job = -1
