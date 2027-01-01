class_name Inspection
extends Control
## The sheet on which the mechanic writes down what is broken: the buggy from above in ink, red
## pencil round every damaged wheel, notes beside it. A note can be ticked with the pencil: then the
## spanner repairs only what is ticked.

signal ticked

const K := 0.88               # of the size the plan was drawn in
const NOTES := 232.0          # where the notes below the drawing begin
const ROW := 23.0
const TEXT := 15
var harm: Damage
var marks := {}               # keys of Damage.faults()
var picked := false: set = _set_picked     # the keys of the keyboard are for this sheet
var _notes: Array[Dictionary] = []         # {key, text, bad, box}
var _rings := [0.0, 0.0, 0.0, 0.0, 0.0]    # how bad it is at the wheels and the engine
var _at := -1                 # the note under the mouse or chosen with the keys
var _seen := 0


func _init() -> void:
	custom_minimum_size.y = 298
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_exited.connect(_point.bind(-1))
	resized.connect(_lay_out)


func _set_picked(on: bool) -> void:
	picked = on
	_point(0 if on and _at < 0 and not _notes.is_empty() else _at if on else -1)


func _point(i: int) -> void:
	if i != _at:
		_at = i
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if i >= 0 else Control.CURSOR_ARROW
		queue_redraw()


## Air and oil go on leaking, so it is looked at again now and then.
func look(at: Damage) -> void:
	harm = at
	var now := at.faults().hash() + int(_wet())
	if now != _seen:
		_seen = now
		_lay_out()


func _wet() -> bool:
	return harm != null and maxf(harm.damp[0], harm.damp[1]) > 0.5


## What is ticked now, for the spanner. The ticks are gone afterwards.
func take() -> Array:
	var out := marks.keys()
	marks.clear()
	ticked.emit()
	queue_redraw()
	return out


func step(way: int) -> void:
	if not _notes.is_empty():
		_point(posmod(_at + way, _notes.size()) if _at >= 0 else 0)


func tick() -> void:
	if _at < 0 or _at >= _notes.size():
		return
	var key: String = _notes[_at].key
	if not marks.erase(key):
		marks[key] = true
	ticked.emit()
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		var over := -1
		for i in _notes.size():
			if _notes[i].box.has_point(e.position):
				over = i
		if e is InputEventMouseMotion:
			_point(over)
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and over >= 0:
			_point(over)
			tick()
			accept_event()


func _middle() -> Vector2:
	return Vector2((size.x - 4) * 0.5, 122)


func _wheels() -> Array:
	return [Vector2(-44, -72), Vector2(44, -72), Vector2(-46, 62), Vector2(46, 62)].map(func(q): return _middle() + q * K)


## Places for the notes: beside its wheel, the rest in lines below. The sheet grows with them.
func _lay_out() -> void:
	_notes.clear()
	_rings.fill(0.0)
	if harm == null:
		return
	var at := _wheels()
	var lines := [0, 0, 0, 0]
	var pen := Vector2(14, NOTES)
	var all := harm.faults()
	all.sort_custom(func(a, b): return a.bad > b.bad)      # the worst first
	var still := {}
	for f in all:
		still[f.key] = true
		var wide := Shop.plain().get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x + 22.0
		var i: int = f.wheel
		var place := Damage.place_of(f.key)
		if i >= 0:
			_rings[i] = maxf(_rings[i], f.bad)
		elif place == "engine":
			_rings[4] = maxf(_rings[4], f.bad)
		var box := Rect2()
		if i >= 0 and lines[i] < 5:
			box = Rect2(14.0 if i % 2 == 0 else size.x - 9.0 - wide, at[i].y - 38.0 + lines[i] * 20.0, wide, 20.0)
			lines[i] += 1
		else:
			var text: String = f.text if i < 0 else "%s: %s" % [Damage.WHEELS[i], f.text]
			f.text = text
			wide = Shop.plain().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x + 22.0
			if pen.x + wide > size.x - 18.0 and pen.x > 14.0:
				pen = Vector2(14, pen.y + ROW)
			box = Rect2(pen, Vector2(wide, ROW))
			pen.x += wide + 10.0
		_notes.append({"key": f.key, "text": f.text, "bad": f.bad, "box": box})
	for k in marks.keys():
		if not still.has(k):
			marks.erase(k)
			ticked.emit()
	_at = mini(_at, _notes.size() - 1)
	custom_minimum_size.y = maxf(298.0, pen.y + ROW + 36.0)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(0, 4, size.x - 4, size.y - 10)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0.03, 0.02, 0.35))
	draw_texture_rect_region(Shop.pic("paper"), r, Rect2(300, 80, r.size.x * 2, r.size.y * 2))
	Shop.lay(self, "tape_sand", Rect2(r.get_center().x - 34, -4, 68, 17), 4.0, Color(1, 1, 1, 0.93))
	var middle := _middle()
	draw_set_transform(middle, 0.0, Vector2.ONE * K)
	_plan(Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)
	if harm == null:
		return
	var at := _wheels()
	for i in 4:
		if _rings[i] > 0.0:
			_ring(at[i], Vector2(21, 34) * K, 1.0 + _rings[i] * 1.6, i)
	if _rings[4] > 0.0:
		_ring(middle + Vector2(0, 88) * K, Vector2(26, 22) * K, 1.0 + _rings[4] * 1.6, 5)
	for d in harm.dents:
		var spot := middle + Vector2(d.at.x, d.at.z) * 52.0 * K
		for k in 3:
			draw_line(spot + Vector2(-6, -4 + k * 4), spot + Vector2(6, -7 + k * 4), Shop.RED, 1.5, true)
	draw_line(Vector2(14, 226), Vector2(r.end.x - 14, 226), Color(Shop.INK, 0.25), 1.0)
	for i in _notes.size():
		_note(_notes[i], i == _at)
	var foot := "Отметь, что чинить. Без отметок ключ чинит всё."
	if _notes.is_empty():
		foot = "Всё цело, можно ехать"
		if _wet():
			foot = "Всё цело. Свечи мокрые, высохнут сами."
		draw_string(Shop.plain(), Vector2(14, 246), foot, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT, Shop.INK)
	else:
		draw_string(Shop.plain(), Vector2(14, r.end.y - 9), foot, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Shop.INK, 0.62))


## A little box in ink, the words, and the tick of the red pencil.
func _note(n: Dictionary, over: bool) -> void:
	var box: Rect2 = n.box
	var c := box.position + Vector2(6, box.size.y * 0.5)
	draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color(Shop.INK, 0.9 if over else 0.5), false, 1.2, true)
	draw_string(Shop.plain(), box.position + Vector2(17, box.size.y * 0.5 + 5), n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT, Shop.RED.darkened(0.12) if n.bad > 0.6 else Shop.INK)
	if over:
		draw_line(box.position + Vector2(17, box.size.y - 1), box.position + Vector2(box.size.x - 4, box.size.y - 2), Color(Shop.INK, 0.6), 1.2, true)
	if marks.has(n.key):
		draw_polyline(PackedVector2Array([c + Vector2(-5, -1), c + Vector2(-1, 5), c + Vector2(3, -3), c + Vector2(9, -10)]), Shop.RED, 2.6, true)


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
