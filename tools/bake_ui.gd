extends SceneTree
## Paints the materials of the setup screen into assets/ui: hammered enamel, brushed steel,
## the red slider, keys, tags, painter's tape and paper. Everything is a height field with a
## colour, lit by one lamp from the upper left.
##   godot --headless --path . --script res://tools/bake_ui.gd

const FINE := 3               # pixels of the picture per pixel of the design
const LAMP := Vector3(-0.42, -0.62, 0.66)

const ENAMEL := Color("3f625d")
const RED := Color("bf2f1b")
const STEEL := Color("b9bdb8")
const BONE := Color("efe6d0")

var _grit := FastNoiseLite.new()


func _init() -> void:
	_grit.frequency = 0.9
	_grit.seed = 4
	_enamel()
	_paper()
	# a steel rule: brushed along its length, edges broken with a file
	var streak := FastNoiseLite.new()
	streak.frequency = 0.5
	_bake("rule", 120, 30, func(x: float, y: float) -> Array:
		var d := _box(x, y, 120, 30, 2.0)
		var n := streak.get_noise_2d(x * 0.05, y * 5.0) * 0.6 + streak.get_noise_2d(x * 0.4 + 90.0, y * 9.0) * 0.4
		return [minf(-d, 1.4) * 0.9 + n * 0.16, STEEL * (1.0 + 0.10 * n - 0.10 * y / 30.0), 0.5, _in(d)])
	# the slider: red anodised jaw with a window line and a knurled thumb wheel
	_bake("jaw", 30, 42, func(x: float, y: float) -> Array:
		var cx := absf(x - 15.0)
		var body := _box(x - 3.0, y, 24, 40, 3.5)
		var hole := _box(x - 12.0, y - 2.5, 6, 13.5, 2.0)         # the pointer shows in it
		var knurl := _box(x - 5.5, y - 20.5, 19, 15, 2.0)
		var h := minf(-body, 2.2) * 1.0
		var c := RED
		var shine := 0.75
		if knurl < 0.0:
			h += 1.4 + minf(-knurl, 1.0) * 0.8 + 0.8 * absf(sin((x - 5.5) * PI / 2.4)) + 0.05 * (6.0 - cx)
			c = RED.darkened(0.12)
		if hole < 0.0:
			c = Color("201512") if cx > 0.75 else Color("fff3df")
			h -= minf(-hole, 1.2)
			shine = 0.1
		return [h, c, shine, _in(body)])
	# keys of bakelite, flat with a soft edge
	for k in [["key", Color("26201d"), 1.0], ["key_over", Color("3a302b"), 1.0], ["key_down", Color("191412"), -0.6], ["key_off", Color("35504c"), 0.12], ["red", RED, 1.0], ["red_over", RED.lightened(0.14), 1.0], ["red_down", RED.darkened(0.2), -0.6]]:
		_bake(k[0], 40, 40, func(x: float, y: float) -> Array:
			var d := _box(x - 1.0, y - 1.0, 38, 37, 7.0)
			var h := (1.0 - pow(1.0 - clampf(-d / 5.0, 0.0, 1.0), 2.0)) * 3.6 * float(k[2])
			return [h, k[1], 0.45, _in(d)])
	# stamped tags of sheet metal, one hole
	for k in [["tag", STEEL.lerp(Color("c9b98f"), 0.35), 1.0], ["tag_over", STEEL.lerp(Color("e6d6a8"), 0.5).lightened(0.12), 1.0], ["tag_on", RED, 1.0], ["tag_off", Color("35524e"), 0.2]]:
		_bake(k[0], 60, 34, func(x: float, y: float) -> Array:
			var d := maxf(_box(x - 1.0, y - 1.0, 58, 31, 5.0), 3.0 - Vector2(x - 8.5, y - 16.5).length())
			var n := streak.get_noise_2d(x * 1.2, y * 1.2)
			# a line is rolled in along the edge
			var h := minf(-d, 1.0) * 1.1 - 0.7 * exp(-pow((-d - 3.2) / 0.7, 2.0)) * float(k[2])
			return [h + n * 0.22, k[1] * (1.0 + 0.10 * n), 0.35, _in(d)])
	# blue painter's tape, torn off by hand
	for k in [["tape", Color("4b9ad6")], ["tape_sand", Color("d9c48f")]]:
		_bake(k[0], 60, 22, func(x: float, y: float) -> Array:
			var torn := 1.6 + 1.5 * _grit.get_noise_1d(y * 0.9) + 0.8 * _grit.get_noise_1d(y * 3.1 + 40.0)
			var torn2 := 1.6 + 1.5 * _grit.get_noise_1d(y * 0.9 + 90.0) + 0.8 * _grit.get_noise_1d(y * 3.1 + 140.0)
			var d := maxf(maxf(torn - x, x - 60.0 + torn2), maxf(1.0 - y, y - 21.0))
			var crepe := 0.5 * sin(x * 2.6 + 1.4 * _grit.get_noise_2d(x * 0.2, y * 0.35)) + _grit.get_noise_2d(x * 1.4, y * 0.5)
			return [minf(-d, 0.5) + crepe * 0.10, k[1] * (1.0 + 0.05 * crepe), 0.08, _in(d) * 0.96])
	# the ball of a selector and the slot it runs in
	_bake("ball", 24, 24, func(x: float, y: float) -> Array:
		var r := Vector2(x - 12.0, y - 12.0).length()
		return [sqrt(maxf(106.0 - r * r, 0.0)) * 0.72, RED, 0.9, _in(r - 10.0)])
	_bake("slot", 30, 12, func(x: float, y: float) -> Array:
		var d := _box(x, y, 30, 12, 6.0)
		return [-minf(-d, 3.0) * 1.3, Color("1f3431"), 0.1, _in(d)])
	_things()
	_hands()
	_bake("screw", 18, 18, func(x: float, y: float) -> Array:
		var p := Vector2(x - 9.0, y - 9.0)
		var cut := absf(p.rotated(0.5).x)
		var h := sqrt(maxf(100.0 - p.length_squared(), 0.0)) * 0.6 - (1.6 if cut < 1.0 else 0.0)
		return [h, STEEL.darkened(0.12) if cut > 1.0 else Color("38342f"), 0.7, _in(p.length() - 7.6)])
	quit()


## A mechanic's glove of pale leather with a red cuff: it is the pointer. Fingers as [from, to, r].
func _hand(name_: String, fingers: Array) -> void:
	_bake(name_, 44, 60, func(x: float, y: float) -> Array:
		var h := -9.0
		var d := 9.0
		var c := Color("d9bd88")
		var at := Vector2(x, y)
		for f in fingers:
			var a: Vector2 = f[0]
			var b: Vector2 = f[1]
			var r: float = f[2]
			var t := clampf((at - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
			var far := at.distance_to(a.lerp(b, t))
			d = minf(d, far - r)
			if far < r:
				var up := sqrt(r * r - far * far) * 1.15 + float(f[3])
				if a.distance_to(b) > 9.0:          # creases over the joints
					for joint: float in [0.34, 0.68]:
						up -= 0.55 * exp(-pow((t - joint) * a.distance_to(b) / 0.8, 2.0))
				h = maxf(h, up)
		var palm := _box(x - 13.5, y - 24.0, 23.5, 21.0, 7.5)
		d = minf(d, palm)
		if palm < 0.0:
			h = maxf(h, 5.2 * (1.0 - pow(1.0 - clampf(-palm / 7.0, 0.0, 1.0), 2.0)))
		var pad := _box(x - 15.5, y - 26.0, 19.5, 6.5, 2.8)       # guard over the knuckles
		if pad < 0.0:
			h = maxf(h, 5.6) + minf(-pad, 1.4) * 0.9
			c = Color("3a2f28")
		var seam := absf(absf(x - 25.0) - 4.0)
		if palm < -2.0 and y > 34.0 and y < 43.0 and seam < 0.6:
			h -= 0.7
		var cuff := _box(x - 13.0, y - 43.5, 24.0, 14.5, 2.5)
		d = minf(d, cuff)
		if cuff < 0.0:
			h = 5.4 * sqrt(maxf(1.0 - pow((x - 25.0) / 13.0, 2.0), 0.05)) + minf(-cuff, 1.2)
			c = RED if y > 47.0 else Color("3a2f28")
		var grain := _grit.get_noise_2d(x * 1.1, y * 1.1)
		return [h + 0.16 * grain, c * (1.0 + 0.10 * grain), 0.18, _in(d)])


func _hands() -> void:
	var thumb := [Vector2(17, 39), Vector2(7.5, 29), 3.7, 0.0]
	var middle := [Vector2(23.0, 28), Vector2(23.0, 22.5), 3.7, 1.6]
	var ring := [Vector2(29.0, 28), Vector2(29.2, 23.5), 3.6, 1.3]
	var small := [Vector2(34.0, 30), Vector2(34.6, 27.0), 3.1, 0.8]
	_hand("hand_point", [thumb, [Vector2(17.5, 28), Vector2(15.5, 5.5), 3.6, 0.6], middle, ring, small])
	_hand("hand_open", [[Vector2(17, 39), Vector2(4.8, 27), 3.7, 0.0], [Vector2(17.5, 28), Vector2(13.8, 8.0), 3.6, 0.6], [Vector2(23.2, 27), Vector2(23.0, 4.8), 3.7, 0.7],
			[Vector2(29.0, 28), Vector2(31.4, 7.5), 3.6, 0.6], [Vector2(34.0, 30), Vector2(39.0, 14.0), 3.1, 0.4]])
	_hand("hand_grab", [[Vector2(17.5, 28), Vector2(17.0, 22.5), 3.7, 1.5], middle, ring, small, [Vector2(15, 38), Vector2(13.0, 26), 3.7, 2.6]])


## What lies on the map and beside it.
func _things() -> void:
	var streak := FastNoiseLite.new()
	streak.frequency = 0.5
	# the head of a map pin, glass
	_bake("pin", 20, 20, func(x: float, y: float) -> Array:
		var r := Vector2(x - 10.0, y - 10.0).length()
		return [sqrt(maxf(82.0 - r * r, 0.0)) * 0.8, RED, 1.3, _in(r - 8.4)])
	# a round tin with a raised rim, dark felt inside
	_bake("tin", 84, 84, func(x: float, y: float) -> Array:
		var r := Vector2(x - 42.0, y - 42.0).length()
		if r > 32.0:
			return [2.6 * sqrt(maxf(1.0 - pow((r - 36.5) / 4.6, 2.0), 0.0)), Color("c2a25a") * (1.0 + 0.05 * streak.get_noise_2d(r * 4.0, atan2(y - 42.0, x - 42.0) * 3.0)), 0.8, _in(r - 41.0)]
		return [-4.0 + 0.35 * _grit.get_noise_2d(x * 1.6, y * 1.6), Color("241d1a"), 0.05, 1.0])
	# the case of a compass: brass ring, bone dial under it
	_bake("compass", 104, 104, func(x: float, y: float) -> Array:
		var r := Vector2(x - 52.0, y - 52.0).length()
		if r > 41.0:
			var knurl := 0.5 * absf(sin(atan2(y - 52.0, x - 52.0) * 60.0)) if r > 47.0 else 0.0
			return [3.0 * sqrt(maxf(1.0 - pow((r - 45.8) / 5.2, 2.0), 0.0)) + knurl, Color("b8944c"), 0.8, _in(r - 50.5)]
		return [0.03 * _grit.get_noise_2d(x, y), BONE.darkened(0.30 * exp(-(41.0 - r) / 3.0)), 0.05, 1.0])
	# a magnifying glass, the lens itself stays open
	_bake("loupe", 192, 340, func(x: float, y: float) -> Array:
		var r := Vector2(x - 96.0, y - 96.0).length()
		var ring := absf(r - 88.0) - 6.0
		var neck := _box(x - 89.0, y - 182.0, 14, 34, 3.0)
		var grip := _box(x - 82.0 - 2.5 * sin((y - 214.0) / 120.0 * PI), y - 212.0, 28.0 + 5.0 * sin((y - 214.0) / 120.0 * PI), 124, 9.0)
		if grip < 0.0:
			var across := (x - 96.0) / 17.0
			return [9.0 * sqrt(maxf(1.0 - across * across, 0.02)) + minf(-grip, 3.0) * 0.8, Color("2a1c15") * (1.0 + 0.35 * streak.get_noise_2d(x * 1.4, y * 0.10)), 0.9, _in(grip)]
		if neck < 0.0:
			return [5.0 * sqrt(maxf(1.0 - pow((x - 96.0) / 7.2, 2.0), 0.0)) + (0.7 * absf(sin(y * 0.8)) if y > 200.0 else 0.0), STEEL, 0.8, _in(neck)]
		return [4.0 * sqrt(maxf(1.0 - pow((r - 88.0) / 6.2, 2.0), 0.0)), STEEL * (1.0 + 0.05 * streak.get_noise_2d(r * 5.0, 0.0)), 0.9, _in(ring)])
	# a red and blue pencil, six sides, sharpened at the top, a rubber at the end
	_bake("pencil", 16, 190, func(x: float, y: float) -> Array:
		var u := (x - 8.0) / 5.6
		var half := 1.0 if y > 27.0 else maxf((y - 1.0) / 26.0, 0.0)
		var flat := 2.8 if absf(u) < 0.5 else 2.8 - (absf(u) - 0.5) * 4.6
		var edge := 27.0 + 2.2 * cos(u * PI * 2.0)
		var d := absf(u) * 5.6 - 5.6 * half
		if y < 9.0:
			return [2.0 * half, Color("2468a8"), 0.3, _in(d)]
		if y < edge:
			return [flat * half, Color("d9b383") * (1.0 + 0.12 * streak.get_noise_2d(x * 3.0, y * 0.3)), 0.1, _in(d)]
		if y > 176.0:
			return [4.0 * sqrt(maxf(1.0 - u * u, 0.0)), Color("c98a80"), 0.02, _in(maxf(d, y - 188.0))]
		if y > 164.0:
			return [3.6 * sqrt(maxf(1.0 - u * u, 0.0)) + 0.5 * absf(sin(y * 1.1)), Color("b8944c"), 0.8, _in(d)]
		return [flat, Color("2b5f93"), 0.7, _in(d)])
	# a little buggy of painted tin, seen from above, nose up
	_bake("buggy_top", 38, 52, func(x: float, y: float) -> Array:
		var cx := absf(x - 19.0)
		var h := -1.0
		var c := Color("1b1816")
		var d := 9.0
		for w: Rect2 in [Rect2(11.2, 5, 6.0, 11), Rect2(10.6, 33, 7.4, 13)]:       # tyres
			var q := _box(cx - w.position.x, y - w.position.y, w.size.x, w.size.y, 1.8)
			if q < 0.0:
				h = minf(-q, 1.8) + 0.35 * absf(sin(y * 1.9))
			d = minf(d, q)
		for axle: float in [10.5, 39.5]:
			var q := maxf(absf(y - axle) - 0.8, cx - 12.0)
			if q < 0.0 and h < 0.5:
				h = 1.0
				c = STEEL
			d = minf(d, q)
		var wide := lerpf(3.0, 7.6, smoothstep(2.0, 20.0, y)) if y < 34.0 else 6.4
		var body := maxf(cx - wide, maxf(2.0 - y, y - 48.0))
		if body < 0.0:
			h = 2.0 + minf(-body, 1.6)
			c = RED.lightened(0.05)
			if y > 38.0:                                       # engine
				c = Color("8d8f8c")
				h += 0.8 * absf(sin(y * 1.3))
			if cx < 5.0 and y > 20.0 and y < 35.0:
				c = Color("2a2320")
				h = 1.4
				if Vector2(x - 16.6, y - 28.5).length() < 2.6:       # the driver's helmet
					c = BONE
					h = 3.0 + sqrt(maxf(6.8 - Vector2(x - 16.6, y - 28.5).length_squared(), 0.0))
			if absf(y - 20.0) < 0.9 or absf(y - 35.5) < 0.9 or (cx > 5.2 and cx < 6.8 and y > 19.0 and y < 36.0):
				c = RED.lightened(0.18)
				h = 5.0
		d = minf(d, body)
		return [h, c, 0.6, _in(d)])


static func _in(d: float) -> float:
	return clampf(0.5 - d * FINE * 0.7, 0.0, 1.0)


## Distance to a box with round corners, inside below zero.
static func _box(x: float, y: float, w: float, h: float, r: float) -> float:
	var q := Vector2(absf(x - w * 0.5) - w * 0.5 + r, absf(y - h * 0.5) - h * 0.5 + r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


## what(x, y) -> [height, colour, shine, alpha]
func _bake(name_: String, w: int, h: int, what: Callable) -> void:
	var wide := w * FINE
	var high := h * FINE
	var all := []
	for y in high + 1:
		for x in wide + 1:
			all.append(what.call((x + 0.5) / FINE, (y + 0.5) / FINE))
	var img := Image.create(wide, high, true, Image.FORMAT_RGBA8)
	var half := (LAMP.normalized() + Vector3(0, 0, 1)).normalized()
	for y in high:
		for x in wide:
			var i := y * (wide + 1) + x
			var p: Array = all[i]
			var n := Vector3((p[0] - all[i + 1][0]) * FINE, (p[0] - all[i + wide + 1][0]) * FINE, 1.6).normalized()
			var c := _lit(p[1], n, p[2], half)
			c.a = p[3]
			img.set_pixel(x, y, c)
	img.fix_alpha_edges()
	img.save_png("res://assets/ui/%s.png" % name_)
	print(name_)


static func _lit(c: Color, n: Vector3, shine: float, half: Vector3) -> Color:
	var flat := LAMP.normalized().z
	var light := 0.45 + 0.55 * maxf(n.dot(LAMP.normalized()), 0.0) / flat
	var spec := pow(maxf(n.dot(half), 0.0), 28.0) - pow(half.z, 28.0)
	var o := c * light + Color(1, 0.97, 0.9) * maxf(spec, 0.0) * shine
	return Color(clampf(o.r, 0, 1), clampf(o.g, 0, 1), clampf(o.b, 0, 1))


## Hammer enamel, as on old machine tools: drops that ran together, bright rims, dark wells.
func _enamel() -> void:
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	cells.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	cells.frequency = 0.040
	cells.cellular_jitter = 1.0
	var soft := FastNoiseLite.new()
	soft.frequency = 0.012
	var a := cells.get_seamless_image(512, 512, false, false, 0.15, false)
	var b := soft.get_seamless_image(512, 512, false, false, 0.15, true)
	var img := Image.create(512, 512, true, Image.FORMAT_RGB8)
	var half := (LAMP.normalized() + Vector3(0, 0, 1)).normalized()
	var high := func(x: int, y: int) -> float: return 1.0 - pow(a.get_pixel(x & 511, y & 511).r, 1.6)
	for y in 512:
		for x in 512:
			var h: float = high.call(x, y)
			var n := Vector3((high.call(x - 1, y) - high.call(x + 1, y)) * 3.2, (high.call(x, y - 1) - high.call(x, y + 1)) * 3.2, 1.0).normalized()
			var c := ENAMEL * (0.93 + 0.14 * b.get_pixel(x, y).r) * (0.94 + 0.08 * h)
			img.set_pixel(x, y, _lit(c, n, 0.16, half))
	img.save_png("res://assets/ui/enamel.png")
	print("enamel")


## Thick paper with fibres.
func _paper() -> void:
	var fine := FastNoiseLite.new()
	fine.frequency = 0.09
	fine.fractal_octaves = 4
	var wide := FastNoiseLite.new()
	wide.frequency = 0.008
	var a := fine.get_seamless_image(512, 512)
	var b := wide.get_seamless_image(512, 512)
	var img := Image.create(512, 512, true, Image.FORMAT_RGB8)
	for y in 512:
		for x in 512:
			var v := 0.955 + 0.045 * a.get_pixel(x, y).r + 0.035 * (b.get_pixel(x, y).r - 0.5)
			img.set_pixel(x, y, Color(BONE.r * v, BONE.g * v, BONE.b * v))
	img.save_png("res://assets/ui/paper.png")
	print("paper")
