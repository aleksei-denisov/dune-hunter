class_name SkyDial
extends Control
## A window in the panel with the sky of the chosen day behind it: the sun or the moon stands
## where it will stand, and is pushed along its arc. The weather shows in it too.

signal moved(hour: float)
const STEP := 1.0 / 6.0       # h

var hour := 16.0
var weather := 0
var _held := false
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	custom_minimum_size.y = 178
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func show_it(at: float, kind: int) -> void:
	if at != hour or kind != weather:
		hour = at
		weather = kind
		queue_redraw()


func push(way: float) -> void:
	_choose(hour + way * 0.5)


func _choose(at: float) -> void:
	at = fposmod(snappedf(at, STEP), 24.0)
	if absf(at - hour) > 0.001:
		hour = at
		queue_redraw()
		moved.emit(hour)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
		if e.pressed:
			_choose(clampf((e.position.x - 14.0) / (size.x - 28.0), 0.0, 0.9999) * 24.0)
		accept_event()
	elif e is InputEventMouseMotion and _held:
		_choose(clampf((e.position.x - 14.0) / (size.x - 28.0), 0.0, 0.9999) * 24.0)


## Colours of the sky: high up, at the horizon.
static func _tint(at: float) -> Array:
	var high := sin((at - 6.0) / 12.0 * PI)
	var up := Color("05070f").lerp(Color("1d2f55"), smoothstep(-0.35, 0.0, high)).lerp(Color("2f6aa8"), smoothstep(0.0, 0.5, high))
	var low := Color("0b1020").lerp(Color("d9703a"), smoothstep(-0.30, 0.02, high)).lerp(Color("e3b98a"), smoothstep(0.05, 0.35, high)).lerp(Color("c5d3da"), smoothstep(0.4, 0.95, high))
	return [up, low]


func _draw() -> void:
	var box := Rect2(8, 6, size.x - 16, size.y - 38)
	var from := Vector2(14, 12)
	var wide := size.x - 28.0
	var tall := box.size.y - 12.0
	var tint := _tint(hour)
	var light := clampf(0.5 + sin((hour - 6.0) / 12.0 * PI) * 1.6, 0.0, 1.0)
	var tone: Color = Look.SKIES[weather].tone * (0.12 + 0.88 * light)
	tone.a = 1.0
	var grey: float = Look.SKIES[weather].veil
	draw_rect(Rect2(from, Vector2(wide, tall)), Color.BLACK)
	for i in 24:
		var c: Color = tint[0].lerp(tint[1], pow(i / 23.0, 1.6)).lerp(tone.lightened(0.2 * i / 23.0), grey * 0.9)
		draw_rect(Rect2(from.x, from.y + tall * i / 24.0, wide, tall / 24.0 + 1.0), c)
	_dice.seed = 3
	var dark := (1.0 - light) * (1.0 - grey)
	for i in 70:
		var p := from + Vector2(_dice.randf() * wide, pow(_dice.randf(), 1.4) * tall * 0.75)
		var r := _dice.randf()
		if dark > 0.02:
			draw_circle(p, 0.6 + r * 0.9, Color(0.85, 0.9, 1.0, dark * (0.35 + 0.6 * r)), true, -1.0, true)
	# the way of the sun, and the sun or the moon on it
	var foot := from.y + tall * 0.80
	var last := Vector2.INF
	for i in 49:
		var p := _on_arc(i * 0.5, from, wide, foot, tall)
		if last != Vector2.INF and i % 2:
			draw_line(last, p, Color(1, 1, 0.92, 0.20), 1.5, true)
		last = p
	var at := _on_arc(hour, from, wide, foot, tall)
	var by_day := hour > 5.7 and hour < 18.3
	if by_day:
		var c := Color("ff9a45").lerp(Color("ffe9a8"), clampf(sin((hour - 6.0) / 12.0 * PI) * 2.0, 0.0, 1.0))
		for i in 6:
			draw_circle(at, 13.0 + i * 6.0, Color(c, 0.09 * (1.0 - 0.7 * grey)), true, -1.0, true)
		draw_circle(at, 12.0, c.lerp(tone.lightened(0.5), grey * 0.6), true, -1.0, true)
	else:
		for i in 4:
			draw_circle(at, 11.0 + i * 5.0, Color(0.7, 0.8, 1.0, 0.05), true, -1.0, true)
		draw_circle(at, 10.0, Color("dfe4e6").lerp(tone, grey * 0.6), true, -1.0, true)
		for q in [[Vector2(-3, -2), 2.4], [Vector2(3, 1), 1.8], [Vector2(-1, 4), 1.5]]:
			draw_circle(at + q[0], q[1], Color("aeb6bd").lerp(tone, grey * 0.6), true, -1.0, true)
	_weather(from, wide, tall, light, tone)
	# two rows of dunes
	for row in 2:
		var pts := PackedVector2Array([from + Vector2(0, tall)])
		for i in 41:
			var x := i / 40.0
			var y := 0.80 + row * 0.09 - 0.075 * absf(sin(x * (5.0 + row * 2.3) + row * 1.7)) - 0.02 * sin(x * 17.0 + row)
			pts.append(from + Vector2(x * wide, y * tall))
		pts.append(from + Vector2(wide, tall))
		var sand := (Color("a9683a") if row == 0 else Color("6f3f24")) * (0.10 + 0.90 * light)
		sand.a = 1.0
		draw_colored_polygon(pts, sand.lerp(tone, grey * (0.75 if row == 0 else 0.35)))
	# the frame over it: an opening with a rubber lip, and hours cut into the enamel
	for i in 5:
		draw_rect(Rect2(from - Vector2.ONE * (i - 1.0), Vector2(wide, tall) + Vector2.ONE * (i - 1.0) * 2.0), Color(0.03, 0.05, 0.05, [0.35, 0.7, 1.0, 1.0, 0.6][i]), false, 1.6)
	draw_line(Vector2(from.x - 4, from.y + tall + 4.5), Vector2(from.x + wide + 4, from.y + tall + 4.5), Color(1, 1, 0.92, 0.25), 1.0)
	for h in 25:
		var x := from.x + wide * h / 24.0
		var main := h % 6 == 0
		draw_line(Vector2(x, from.y + tall + 8), Vector2(x, from.y + tall + (15 if main else 12)), Color(0.03, 0.09, 0.08, 0.8), 2.0 if main else 1.2)
		if main:
			Shop.cut(self, Shop.bold(), Vector2(clampf(x - 20.0, 0.0, size.x - 40.0), size.y - 4.0), str(h), 17, Shop.BONE, HORIZONTAL_ALIGNMENT_CENTER, 40.0)
	# the time on a tag at the corner of the glass
	var word := Look.clock(hour)
	draw_string_outline(Shop.bold(), from + Vector2(12, 32), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, 6, Color(0, 0, 0, 0.45))
	draw_string(Shop.bold(), from + Vector2(12, 32), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Shop.BONE)


func _on_arc(at: float, from: Vector2, wide: float, foot: float, tall: float) -> Vector2:
	var h := absf(sin((at - 6.0) / 12.0 * PI))
	return Vector2(from.x + wide * at / 24.0, foot - tall * 0.62 * h)


func _weather(from: Vector2, wide: float, tall: float, light: float, tone: Color) -> void:
	var sky: Dictionary = Look.SKIES[weather]
	_dice.seed = 8
	if sky.cover > 0.5:
		var white := Color(0.93, 0.92, 0.9).lerp(tone.lightened(0.15), sky.veil) * (0.16 + 0.84 * light)
		for i in 9:
			var p := from + Vector2((i + 0.2 + 0.6 * _dice.randf()) / 9.0 * wide, tall * _dice.randf_range(0.10, 0.36))
			for k in 6:
				var r := _dice.randf_range(8, 19)
				var q := p + Vector2((k - 2.5) * 10.0, _dice.randf_range(-6, 6))
				q.x = clampf(q.x, from.x + r, from.x + wide - r)
				q.y = maxf(q.y, from.y + r)
				draw_circle(q, r, Color(white, 0.55), true, -1.0, true)
	if sky.rain > 0.0:
		for i in 90:
			var p := from + Vector2(_dice.randf_range(0.03, 1.0) * wide, _dice.randf() * tall * 0.86)
			draw_line(p, p + Vector2(-4, 15), Color(0.8, 0.88, 0.95, 0.34), 1.1, true)
	if sky.storm > 0.0 or weather == 3:
		for i in 26:
			var y := _dice.randf_range(0.2, 0.95)
			var x := _dice.randf() * 0.7
			draw_line(from + Vector2(x * wide, y * tall), from + Vector2(minf(x + _dice.randf_range(0.15, 0.5), 1.0) * wide, (y - 0.02) * tall), Color(tone.lightened(0.25), 0.22), _dice.randf_range(2.0, 9.0), true)
