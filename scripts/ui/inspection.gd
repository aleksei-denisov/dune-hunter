class_name Inspection
extends Control
## The sheet on which the mechanic writes down what is broken: the buggy from above in ink, red
## pencil round every damaged wheel, notes beside it.

const K := 0.88               # of the size the plan was drawn in
var harm: Damage
var _seen := -1


func _init() -> void:
	custom_minimum_size.y = 298
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Air and oil go on leaking, so it is looked at again now and then.
func look(at: Damage) -> void:
	harm = at
	var now := at.report().hash()
	if now != _seen:
		_seen = now
		queue_redraw()


func _draw() -> void:
	var r := Rect2(0, 4, size.x - 4, size.y - 10)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0.03, 0.02, 0.35))
	draw_texture_rect_region(Shop.pic("paper"), r, Rect2(300, 80, r.size.x * 2, r.size.y * 2))
	Shop.lay(self, "tape_sand", Rect2(r.get_center().x - 34, -4, 68, 17), 4.0, Color(1, 1, 1, 0.93))
	var middle := Vector2(r.get_center().x, 122)
	draw_set_transform(middle, 0.0, Vector2.ONE * K)
	_plan(Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)
	if harm == null:
		return
	var at := [Vector2(-44, -72), Vector2(44, -72), Vector2(-46, 62), Vector2(46, 62)].map(func(q): return middle + q * K)
	var lines := [0, 0, 0, 0]
	var below: Array[String] = []
	var worst := [0.0, 0.0, 0.0, 0.0]
	var all := harm.report()
	all.sort_custom(func(a, b): return a[1] > b[1])      # the worst first
	for q in all:
		if q[2] < 0:
			below.append(q[0])
			continue
		var i: int = q[2]
		worst[i] = maxf(worst[i], q[1])
		var left := i % 2 == 0
		var y: float = at[i].y - 14 + lines[i] * 18
		if lines[i] < 5:
			draw_string(Shop.plain(), Vector2(14 if left else at[i].x + 34, y), q[0], HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT, (at[i].x - 48) if left else (r.end.x - at[i].x - 48), 15, Shop.RED.darkened(0.12) if q[1] > 0.6 else Shop.INK)
		lines[i] += 1
	for i in 4:
		if worst[i] > 0.0:
			_ring(at[i], Vector2(21, 34) * K, 1.0 + worst[i] * 1.6, i)
	if harm.engine < 0.95 or harm.oil < 0.95 or harm.fan < 0.95 or harm.lining < 0.95 or harm.belt < 0.5 or harm.filter < 0.7 or harm.turbine < 0.9 or harm.fires_dry() < 0.98 or harm.cogs.count(1.0) < 8:
		_ring(middle + Vector2(0, 88) * K, Vector2(26, 22) * K, 2.0, 5)
	if not harm.dents.is_empty():
		for d in harm.dents:
			var spot := middle + Vector2(d.at.x, d.at.z) * 52.0 * K
			for k in 3:
				draw_line(spot + Vector2(-6, -4 + k * 4), spot + Vector2(6, -7 + k * 4), Shop.RED, 1.5, true)
	var fits := 0
	var long := 0
	while fits < below.size() and long + below[fits].length() < 112:
		long += below[fits].length() + 2
		fits += 1
	if fits < below.size():
		var rest := below.size() - fits
		below.resize(fits)
		below.append("ещё %d" % rest)
	var text := ", ".join(below) if not below.is_empty() else ("" if worst.max() > 0.0 else "Всё цело, можно ехать")
	draw_line(Vector2(14, 226), Vector2(r.end.x - 14, 226), Color(Shop.INK, 0.25), 1.0)
	draw_multiline_string(Shop.plain(), Vector2(14, 243), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, 15, 3, Shop.INK)


## A ring drawn by hand: it does not quite meet its beginning.
func _ring(c: Vector2, r: Vector2, wide: float, turn: int) -> void:
	var p := PackedVector2Array()
	for k in 42:
		var a := -1.2 + turn * 0.7 + k * (TAU + 0.5) / 41.0
		p.append(c + Vector2(cos(a), sin(a)) * r * (1.0 + 0.05 * sin(a * 2.0 + turn) + 0.10 * k / 41.0))
	draw_polyline(p, Shop.RED, wide, true)


## The buggy from above, 52 px to the metre.
func _plan(c: Vector2) -> void:
	var ink := Color(Shop.INK, 0.75)
	for s: float in [-1.0, 1.0]:
		draw_polyline(PackedVector2Array([c + Vector2(0, -108), c + Vector2(10 * s, -106), c + Vector2(19 * s, -48), c + Vector2(22 * s, -10), c + Vector2(22 * s, 34), c + Vector2(18 * s, 90), c + Vector2(0, 108)]), ink, 1.7, true)
		draw_line(c + Vector2(20 * s, -6), c + Vector2(21 * s, 26), ink, 3.0, true)
		draw_rect(Rect2(c.x + 10 * s - 8, c.y - 2, 16, 24), ink, false, 1.2, true)
		draw_circle(c + Vector2(13 * s, -86), 4.5, ink, false, 1.3, true)
		for y in [-72, 62]:
			var w := 10.0 if y < 0 else 16.0
			var x := 44.0 if y < 0 else 46.0
			for e in [-12, 8]:
				draw_line(c + Vector2(17 * s, y + e), c + Vector2((x - w * 0.5) * s, y), ink, 1.2, true)
			draw_rect(Rect2(c.x + x * s - w * 0.5, c.y + y - 19, w, 38), ink, false, 1.7, true)
			for k in 5:
				draw_line(c + Vector2(x * s - w * 0.5, y - 13 + k * 7), c + Vector2(x * s + w * 0.5, y - 16 + k * 7), Color(ink, 0.45), 1.0, true)
	draw_line(c + Vector2(-20, -8), c + Vector2(20, -8), ink, 2.2, true)
	draw_line(c + Vector2(-21, 28), c + Vector2(21, 28), ink, 2.2, true)
	draw_circle(c + Vector2(-10, -14), 6.0, ink, false, 1.5, true)
	draw_rect(Rect2(c.x - 11, c.y + 76, 22, 24), ink, false, 1.5, true)
	for s: float in [-1.0, 1.0]:
		draw_rect(Rect2(c.x + 16 * s - 5, c.y + 78, 10, 20), ink, false, 1.2, true)
