class_name Spanner
extends Control
## A big combination spanner on its hook beside the picture. Taken off, it repairs the buggy.

signal taken

var busy := false: set = _set_busy
var needed := false: set = _set_needed     # something is broken
var only := 0: set = _set_only             # so many things are ticked on the sheet
var _over := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_look.bind(true))
	mouse_exited.connect(_look.bind(false))


func _look(on: bool) -> void:
	_over = on
	queue_redraw()


func _set_busy(on: bool) -> void:
	if on != busy:
		busy = on
		queue_redraw()


func _set_needed(on: bool) -> void:
	if on != needed:
		needed = on
		queue_redraw()


func _set_only(n: int) -> void:
	if n != only:
		only = n
		queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		taken.emit()
		accept_event()


## The outline: a ring above, the open jaw below.
static func _shape() -> PackedVector2Array:
	var p := PackedVector2Array()
	for k in 25:                       # round the ring, from its lower right to its lower left
		var a := deg_to_rad(62.0 - 304.0 * k / 24.0)
		p.append(Vector2(cos(a) * 20.0, sin(a) * 20.0))
	p.append_array([Vector2(-7.0, 74.0), Vector2(-13.0, 80.0)])
	for k in 9:                        # the back of the jaw
		var a := deg_to_rad(205.0 - 62.0 * k / 8.0)
		p.append(Vector2(0, 92) + Vector2(cos(a), sin(a)) * 21.0)
	p.append_array([Vector2(-9.0, 100.0), Vector2(-7.0, 92.0), Vector2(0.0, 88.0), Vector2(7.0, 92.0), Vector2(9.0, 100.0)])
	for k in 9:
		var a := deg_to_rad(37.0 - 62.0 * k / 8.0)
		p.append(Vector2(0, 92) + Vector2(cos(a), sin(a)) * 21.0)
	p.append_array([Vector2(13.0, 80.0), Vector2(7.0, 74.0)])
	return p


func _draw() -> void:
	var c := Vector2(size.x * 0.5, 34.0)
	draw_circle(c + Vector2(2, 0), 12.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	if not busy:
		var turn := Transform2D(0.10, c + Vector2(0, 8))
		var p := turn * _shape()
		draw_colored_polygon(Transform2D(0.0, Vector2(4, 6)) * p, Color(0, 0, 0, 0.30))
		draw_colored_polygon(p, Color("a9aeb0") if not _over else Color("c2c7c9"))
		# light along the left edge, shade along the right one, the forged groove in the shank
		var rim := p.duplicate()
		rim.append(p[0])
		draw_polyline(rim, Color("5b6062"), 1.6, true)
		draw_line(turn * Vector2(-5.5, 24), turn * Vector2(-5.0, 72), Color(1, 1, 1, 0.65), 1.8, true)
		draw_line(turn * Vector2(0, 28), turn * Vector2(0, 70), Color("7d8385"), 5.0, true)
		draw_line(turn * Vector2(1.4, 28), turn * Vector2(1.4, 70), Color("c9cdce"), 1.2, true)
		draw_arc(turn * Vector2.ZERO, 16.5, -2.8, -0.9, 14, Color(1, 1, 1, 0.6), 1.8, true)
		draw_circle(turn * Vector2.ZERO, 11.5, Color("1a2826"), true, -1.0, true)
		draw_arc(turn * Vector2.ZERO, 11.5, 0, TAU, 28, Color("5b6062"), 1.6, true)
	draw_circle(c, 9.0, Color("8f2417"), true, -1.0, true)
	draw_circle(c + Vector2(-2, -3), 5.0, Color(1, 0.75, 0.6, 0.18), true, -1.0, true)
	draw_texture_rect(Shop.pic("screw"), Rect2(c - Vector2(6, 6), Vector2(12, 12)), false)
	var word := "быстрее  R" if busy else "починить %d  R" % only if only > 0 and needed else "починить всё  R" if needed else "всё цело"
	var box := Rect2(size.x * 0.5 - 64.0, size.y - 27.0, 128.0, 25.0)
	Shop.lay(self, "tape_sand", box, 4.0)
	draw_string(Shop.bold() if _over else Shop.plain(), box.position + Vector2(0, 18), word, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 16, Color("3a2212"))
