class_name Hose
extends Control
## A garden hose, coiled up on its hook beside the picture. Taken off, it washes the buggy.

signal taken

var busy := false: set = _set_busy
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


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		if not busy:
			taken.emit()
		accept_event()


func _rubber(points: PackedVector2Array, wide: float) -> void:
	var low := PackedVector2Array()
	var high := PackedVector2Array()
	for p in points:
		low.append(p + Vector2(3, 5))
		high.append(p + Vector2(-0.9, -1.6))
	draw_polyline(low, Color(0, 0, 0, 0.30), wide, true)
	draw_polyline(points, Color("10231a"), wide, true)
	draw_polyline(points, Color("2f6a45") if not _over else Color("3b8055"), wide - 2.4, true)
	draw_polyline(high, Color(0.78, 0.95, 0.80, 0.38), 1.6, true)


func _draw() -> void:
	var c := Vector2(size.x * 0.5, 66.0)
	# the hook it hangs on
	draw_circle(c + Vector2(2, -30), 13.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	draw_circle(c + Vector2(0, -33), 13.0, Color("8f2417"), true, -1.0, true)
	draw_circle(c + Vector2(-2, -36), 8.0, Color(1, 0.75, 0.6, 0.18), true, -1.0, true)
	draw_texture_rect(Shop.pic("screw"), Rect2(c + Vector2(-7, -40), Vector2(14, 14)), false)
	# the loops hang from it, none quite like the other
	if not busy:
		for i in 4:
			var line := PackedVector2Array()
			var r := 28.0 + i * 5.6
			for k in 49:
				var a := k * TAU / 48.0
				line.append(c + Vector2(sin(a) * r * (1.06 + 0.02 * (i % 2)), -cos(a) * r + (r - 30.0) * 0.75 + 2.0 * sin(a * 2.0 + i)))
			_rubber(line, 8.0)
		_nozzle(c)
	var word := "моется" if busy else "помыть  F"
	var box := Rect2(size.x * 0.5 - 54.0, size.y - 27.0, 108.0, 25.0)
	Shop.lay(self, "tape_sand", box, 4.0)
	draw_string(Shop.bold() if _over else Shop.plain(), box.position + Vector2(0, 18), word, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 16, Color("3a2212"))


## The loose end with its brass nozzle.
func _nozzle(c: Vector2) -> void:
	var end := PackedVector2Array()
	for k in 17:
		var t := k / 16.0
		end.append(c + Vector2(24.0 + 22.0 * t + 6.0 * sin(t * 3.0), 6.0 + 48.0 * t))
	_rubber(end, 8.0)
	var tip := end[-1]
	var way := (end[-1] - end[-3]).normalized()
	var side := way.orthogonal()
	draw_colored_polygon(PackedVector2Array([tip - side * 6 + Vector2(3, 5), tip + side * 6 + Vector2(3, 5), tip + way * 24 + side * 3 + Vector2(3, 5), tip + way * 24 - side * 3 + Vector2(3, 5)]), Color(0, 0, 0, 0.3))
	draw_colored_polygon(PackedVector2Array([tip - side * 6, tip + side * 6, tip + way * 24 + side * 3, tip + way * 24 - side * 3]), Color("b98a3c"))
	draw_line(tip - side * 2.5 + way * 1.5, tip - side * 1.2 + way * 23, Color(1.0, 0.92, 0.65, 0.75), 2.0, true)
	draw_line(tip - side * 7 + way * 3, tip + side * 7 + way * 3, Color("7d5a22"), 4.0, true)
