class_name BigMap
extends Control
## The paper map: spread out over the whole screen while the game waits. Drag to move it, the
## wheel zooms, a click sets the goal that the navigator and the light in the distance show.

signal carried(at: Vector2)       # the player wants to be there

var sheet := Sheet.new()
var trip: MapView.Trip
var _drag := false
var _moved := 0.0
var _drawn := []              # what the last picture was made of
var _carry: Button
var _clear: Button


class Sheet extends MapView:
	var _names := {}

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("cdb88c"))
		land()
		_grid()
		net()
		track(Color(0.72, 0.10, 0.06, 0.85), 3.0)
		_labels()
		if trip.has_goal():
			var g := at_screen(trip.goal)
			draw_dashed_line(at_screen(here()), g, Color(0.10, 0.15, 0.42, 0.8), 2.0, 9.0)
			for a in [PI / 4, -PI / 4]:
				draw_line(g - Vector2.from_angle(a) * 13, g + Vector2.from_angle(a) * 13, Color(0.10, 0.15, 0.42), 5.0, true)
			var font := get_theme_default_font()
			var text := "%.1f км" % (here().distance_to(trip.goal) / 1000.0)
			draw_string_outline(font, g + Vector2(16, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 6, Color("efe3c4"))
			draw_string(font, g + Vector2(16, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.10, 0.15, 0.42))
		arrow(15.0, Color("c81e10"))

	## Squares of one or more kilometres.
	func _grid() -> void:
		var step := 1000.0
		while step / metres < 70.0:
			step *= 2.0
		var a := at_world(Vector2.ZERO)
		var b := at_world(size)
		var x := ceilf(a.x / step) * step
		while x < b.x:
			var p := at_screen(Vector2(x, 0)).x
			draw_line(Vector2(p, 0), Vector2(p, size.y), Color(0.25, 0.17, 0.10, 0.20), 1.0)
			x += step
		var y := ceilf(a.y / step) * step
		while y < b.y:
			var p := at_screen(Vector2(0, y)).y
			draw_line(Vector2(0, p), Vector2(size.x, p), Color(0.25, 0.17, 0.10, 0.20), 1.0)
			y += step

	func _region(i: int, j: int) -> int:
		var k := Vector2i(i, j)
		if not _names.has(k):
			var at := Vector2(i, j) * 1600.0
			var kind := relief.field.region_at(at.x, at.y)
			for d in [Vector2(600, 0), Vector2(-600, 0), Vector2(0, 600), Vector2(0, -600)]:
				if relief.field.region_at(at.x + d.x, at.y + d.y) != kind:
					kind = -1
					break
			_names[k] = kind
		return _names[k]

	## The name of a country once, in its first place that is wide enough.
	func _labels() -> void:
		var font := get_theme_default_font()
		var a := (at_world(Vector2.ZERO) / 1600.0).ceil()
		var b := (at_world(size) / 1600.0).floor()
		if (b.x - a.x) * (b.y - a.y) > 2500:
			return
		var put := []
		for j in range(int(a.y), int(b.y) + 1):
			for i in range(int(a.x), int(b.x) + 1):
				var kind := _region(i, j)
				if kind < 0:
					continue
				var p := at_screen(Vector2(i, j) * 1600.0)
				var close := false
				for q in put:
					close = close or (q[1] == kind and p.distance_to(q[0]) < maxf(4200.0 / metres, 330.0)) or absf(p.y - q[0].y) < 30.0 and absf(p.x - q[0].x) < 290.0
				if close:
					continue
				put.append([p, kind])
				var text: String = WorldField.NAMES[kind].to_upper()
				draw_string_outline(font, p - Vector2(150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300, 17, 7, Color(0.95, 0.88, 0.72, 0.65))
				draw_string(font, p - Vector2(150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300, 17, Color(0.25, 0.14, 0.07, 0.95))


func _init(relief: Relief, track: MapView.Trip, car: BuggySim) -> void:
	trip = track
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()
	var dark := ColorRect.new()
	dark.color = Color(0.03, 0.02, 0.015, 0.86)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	sheet.relief = relief
	sheet.trip = track
	sheet.sim = car
	sheet.metres = 14.0
	sheet.clip_contents = true
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.offset_left = 44
	sheet.offset_right = -44
	sheet.offset_top = 34
	sheet.offset_bottom = -34
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sheet)
	# the paper itself lies over the print: fibres, folds, worn edges
	var paper := ColorRect.new()
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/paper.gdshader")
	paper.material = m
	paper.resized.connect(func(): m.set_shader_parameter("size", paper.size))
	sheet.add_child(paper)
	var over := Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_legend.bind(over))
	sheet.add_child(over)
	set_meta("over", over)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	row.position = Vector2(66, -96)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(row)
	_button(row, "Где я", look_here)
	_clear = _button(row, "Убрать цель", func(): trip.goal = Vector2.INF)
	_carry = _button(row, "Перенестись к цели", func(): carried.emit(trip.goal))


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = {"normal": Color("efe2c0"), "hover": Color("fff6dc"), "pressed": Color("d8c596")}[state]
		s.border_color = Color("5a3a20")
		s.set_border_width_all(2)
		s.set_corner_radius_all(4)
		s.set_content_margin_all(9)
		s.content_margin_left = 16
		s.content_margin_right = 16
		b.add_theme_stylebox_override(state, s)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("3a2212"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func look_here() -> void:
	sheet.middle = sheet.here()


func toggle() -> void:
	visible = not visible
	_drag = false
	_drawn = []
	if visible:
		look_here()


func update(dt: float) -> void:
	if not visible:
		return
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() > 0.2:
		sheet.middle += stick * sheet.metres * 600.0 * dt
	_clear.visible = trip.has_goal()
	_carry.visible = trip.has_goal()
	var now := [sheet.middle, sheet.metres, sheet.size, trip.goal, sheet.relief.painted, sheet.relief.roads.size()]
	if now == _drawn and not sheet.relief.waiting:
		return
	_drawn = now
	sheet.queue_redraw()
	(get_meta("over") as Control).queue_redraw()


## Scale, compass and what to do.
func _legend(c: Control) -> void:
	var font := get_theme_default_font()
	var ink := Color("3a2212")
	var km := 1000.0
	while km / sheet.metres < 70.0:
		km *= 2.0
	var w := km / sheet.metres
	var at := Vector2(c.size.x - 30 - w, c.size.y - 26)
	c.draw_rect(Rect2(at - Vector2(14, 30), Vector2(w + 28, 44)), Color(0.94, 0.88, 0.74, 0.85))
	for i in 4:
		c.draw_rect(Rect2(at + Vector2(w * i / 4.0, 0), Vector2(w / 4.0, 6)), ink if i % 2 == 0 else Color("efe2c0"))
	c.draw_rect(Rect2(at, Vector2(w, 6)), ink, false, 1.0)
	c.draw_string(font, at - Vector2(0, 8), "%d км" % roundi(km / 1000.0), HORIZONTAL_ALIGNMENT_CENTER, w, 15, ink)
	var o := Vector2(c.size.x - 62, 66)
	c.draw_circle(o, 40, Color(0.94, 0.88, 0.74, 0.85))
	c.draw_arc(o, 40, 0, TAU, 48, ink, 1.5, true)
	for i in 8:
		var a := i * TAU / 8 - PI / 2
		var long := 32.0 if i % 2 == 0 else 18.0
		var d := Vector2.from_angle(a)
		var s := Vector2(-d.y, d.x) * 5.0
		c.draw_colored_polygon(PackedVector2Array([o + d * long, o + s, o - s]), Color("a8261a") if i == 0 else ink)
	c.draw_string(font, o + Vector2(-20, -44), "С", HORIZONTAL_ALIGNMENT_CENTER, 40, 17, ink)
	var text := "Щелчок — поставить цель   Тащить — двигать   Колесо — масштаб   L — убрать карту"
	c.draw_rect(Rect2(c.size.x * 0.5 - 345, 10, 690, 30), Color(0.94, 0.88, 0.74, 0.85))
	c.draw_string(font, Vector2(c.size.x * 0.5 - 345, 31), text, HORIZONTAL_ALIGNMENT_CENTER, 690, 15, ink)


func zoom(by: float, at: Vector2) -> void:
	var held := sheet.at_world(at)
	sheet.metres = clampf(sheet.metres * by, 4.0, 60.0)
	sheet.middle += held - sheet.at_world(at)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var at: Vector2 = e.position - sheet.position
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom(0.87, at)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom(1.15, at)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = true
				_moved = 0.0
			elif _drag:
				_drag = false
				if _moved < 5.0:
					trip.goal = sheet.at_world(at)
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			trip.goal = Vector2.INF
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative.length()
		sheet.middle -= e.relative * sheet.metres
		accept_event()
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / e.factor, e.position - sheet.position)
		accept_event()
	elif e is InputEventPanGesture:
		sheet.middle += e.delta * 12.0 * sheet.metres
		accept_event()
