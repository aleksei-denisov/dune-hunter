class_name Trample
extends SubViewport
## What the buggy has driven over: a picture of the 64 m around it, seen from above.
## Red and green say which way the grass lies and how flat. World and picture repeat
## every 64 m, so nothing is moved when the buggy drives on: the strip that comes
## into range is wiped, tracks further back than 32 m stand up again.

const SPAN := 64.0            # m, also the size of the finest ground tile
const SIZE := 1024
const NONE := Color(0.5, 0.5, 0.0)

var sim: BuggySim
var _brush: GradientTexture2D
var _paper := Node2D.new()
var _wipes: Array[Rect2] = []      # px
var _marks := []                   # [middle in m, angle, size in m, colour]
var _last := [null, null, null, null, null]
var _cx := INF
var _cz := INF
var _rest := 0.0


func _init(car: BuggySim) -> void:
	sim = car
	size = Vector2i(SIZE, SIZE)
	disable_3d = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_paper)
	_paper.draw.connect(_draw_marks)
	# full in the middle, soft at the sides
	_brush = GradientTexture2D.new()
	_brush.width = 32
	_brush.height = 4
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.82, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	_brush.gradient = g


## Every frame.
func update(dt: float) -> void:
	var x := sim.world_x()
	var z := sim.world_z()
	_wipe(floorf(x), floorf(z))
	var flat := Vector2(sim.vel.x, sim.vel.z)
	for i in 5:
		var at := sim.pos if i == 4 else sim.pos + sim.basis * sim.hub_local(i)
		var here := Vector2(sim.origin_x + at.x, sim.origin_z + at.z)
		if (i < 4 and not sim.grounded(i)) or (i == 4 and sim.air_time > 0.1):
			_last[i] = null
			continue
		if _last[i] == null or here.distance_to(_last[i]) > 4.0:
			_last[i] = here
		var way: Vector2 = here - _last[i]
		if way.length() < 0.12:
			continue
		# wheels press it flat, the belly only strokes it down
		var d := flat.normalized() if flat.length() > 0.5 else way.normalized()
		var hard := 0.68 if i == 4 else 1.0
		var wide := 0.95 if i == 4 else (0.42 if i < 2 else 0.62)
		_marks.append([(here + _last[i]) * 0.5, way.angle() + PI / 2, Vector2(wide, way.length() + 0.10), Color(0.5 + 0.5 * d.x * hard, 0.5 + 0.5 * d.y * hard, 1.0)])
		_last[i] = here
	# belly first, wheels on top
	_marks.reverse()
	_rest += dt
	if not _marks.is_empty() or not _wipes.is_empty() or _rest > 1.5:
		_paper.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_ONCE


func _wipe(cx: float, cz: float) -> void:
	if cx == _cx and cz == _cz:
		return
	var px := SIZE / SPAN
	if absf(cx - _cx) >= SPAN * 0.5 or absf(cz - _cz) >= SPAN * 0.5 or _cx == INF:
		_wipes.append(Rect2(0, 0, SIZE, SIZE))
		_last = [null, null, null, null, null]
	else:
		var half := SPAN * 0.5
		for k in int(absf(cx - _cx)):
			var line := _cx + half + k if cx > _cx else _cx - half - 1.0 - k
			_wipes.append(Rect2(fposmod(line, SPAN) * px, 0, px, SIZE))
		for k in int(absf(cz - _cz)):
			var line := _cz + half + k if cz > _cz else _cz - half - 1.0 - k
			_wipes.append(Rect2(0, fposmod(line, SPAN) * px, SIZE, px))
	_cx = cx
	_cz = cz


func _draw_marks() -> void:
	if _rest > 1.5:        # slowly it rises again
		_rest = 0.0
		_paper.draw_rect(Rect2(0, 0, SIZE, SIZE), Color(NONE, 0.02))
	for r in _wipes:
		_paper.draw_rect(r, NONE)
	_wipes.clear()
	var px := SIZE / SPAN
	for m in _marks:
		var p := Vector2(fposmod(m[0].x, SPAN), fposmod(m[0].y, SPAN)) * px
		var s: Vector2 = m[2] * px
		for ox in [-SIZE, 0, SIZE]:
			for oz in [-SIZE, 0, SIZE]:
				var q := p + Vector2(ox, oz)
				if q.x < -40 or q.y < -40 or q.x > SIZE + 40 or q.y > SIZE + 40:
					continue
				_paper.draw_set_transform(q, m[1])
				_paper.draw_texture_rect(_brush, Rect2(-s * 0.5, s), false, m[3])
	_paper.draw_set_transform(Vector2.ZERO)
	_marks.clear()
