class_name Cracks
extends Control
## Cracks in the visor. They start where it was hit and grow with every blow; the glass in
## between catches a little light. Nothing is random: the same damage draws the same cracks.

var much := 0.0: set = _set_much
var slip := Vector2.ZERO: set = _set_slip
var light := Color.WHITE: set = _set_light
var _lines := []              # [points as shares of the height, when it appears 0 .. 1, width]
var _hits := []               # [place, when]
var _chips := []              # [three points, when, how bright]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	# two places where it was hit, both off the middle of the view
	for hit in [[Vector2(0.60, -0.27), 0.0, 13, 1.0], [Vector2(-0.68, 0.24), 0.45, 11, 0.75]]:
		_hits.append([hit[0], hit[1]])
		var ends := []
		for k in hit[2]:
			var a: float = (k + dice.randf_range(-0.28, 0.28)) * TAU / hit[2]
			var line := PackedVector2Array([hit[0]])
			var at: Vector2 = hit[0]
			var long: float = dice.randf_range(0.10, 0.55) * hit[3]
			var gone := 0.0
			while gone < long:
				var by := dice.randf_range(0.012, 0.045)
				a += dice.randf_range(-0.22, 0.22)
				at += Vector2.from_angle(a) * by
				gone += by
				line.append(at)
				if dice.randf() < 0.22 and gone > 0.06:
					_branch(dice, at, a + (0.6 if dice.randf() < 0.5 else -0.6), long - gone, hit[1] + 0.45)
			_lines.append([line, hit[1], 1.0])
			ends.append(line)
		for k in ends.size():        # rings between the rays, close to the blow
			var p: PackedVector2Array = ends[k]
			var q: PackedVector2Array = ends[(k + 1) % ends.size()]
			if dice.randf() < 0.75:
				_lines.append([PackedVector2Array([p[1], (p[1] + q[1]) * 0.5 + (hit[0] - p[1]) * 0.08, q[1]]), hit[1] + 0.08, 0.7])
			if dice.randf() < 0.5:
				_chips.append([PackedVector2Array([hit[0], p[1], q[1]]), hit[1], dice.randf_range(0.04, 0.16)])


func _branch(dice: RandomNumberGenerator, from: Vector2, a: float, long: float, when: float) -> void:
	var line := PackedVector2Array([from])
	var gone := 0.0
	while gone < long * 0.6:
		var by := dice.randf_range(0.02, 0.05)
		a += dice.randf_range(-0.35, 0.35)
		from += Vector2.from_angle(a) * by
		gone += by
		line.append(from)
	if line.size() > 1:
		_lines.append([line, when, 0.6])


func _set_much(v: float) -> void:
	if absf(v - much) > 0.004:
		much = v
		queue_redraw()


func _set_slip(v: Vector2) -> void:
	if v.distance_to(slip) > 0.0004:
		slip = v
		queue_redraw()


func _set_light(c: Color) -> void:
	if absf(c.get_luminance() - light.get_luminance()) > 0.02:
		light = c
		queue_redraw()


func _draw() -> void:
	if much <= 0.02:
		return
	var h := size.y
	var middle := size * 0.5 + slip * size * 0.5
	var l := light.clamp(Color(0.05, 0.05, 0.06), Color(1.0, 1.0, 1.0))
	for c in _chips:
		if much > c[1] + 0.12:
			var p := PackedVector2Array()
			for q in c[0]:
				p.append(middle + q * h)
			draw_colored_polygon(p, Color(l.r, l.g, l.b, c[2]))
	for c in _lines:
		var grown := clampf((much - c[1]) / 0.45, 0.0, 1.0)
		var all: PackedVector2Array = c[0]
		var n := ceili(all.size() * grown)
		if n < 2:
			continue
		var p := PackedVector2Array()
		for i in n:
			p.append(middle + all[i] * h)
		var wide: float = c[2] * h / 900.0
		# a fine bright edge with a hair of shadow beside it
		draw_polyline(p, Color(0.02, 0.02, 0.03, 0.34), 1.5 * wide, true)
		for i in n:
			p[i] += Vector2(1.0, 0.9) * wide
		draw_polyline(p, Color(l.r, l.g, l.b, 0.62), 0.9 * wide, true)
	for hit in _hits:
		if much > hit[1] + 0.03:      # crushed to white where it was hit
			var at: Vector2 = middle + hit[0] * h
			for k in 26:
				var d := Vector2.from_angle(k * 2.4) * h * 0.0032 * sqrt(k + 0.5) * (1.0 + 0.35 * sin(k * 5.1))
				var e := Vector2.from_angle(k * 4.1) * h * 0.0045
				draw_line(at + d - e, at + d + e, Color(l.r, l.g, l.b, 0.30), h / 1100.0, true)
