class_name Shop
extends RefCounted
## What the setup screen is built of: hammered enamel, steel rules with a red slider, rolling
## counters, ball selectors, bakelite keys, stamped tags, painter's tape. The materials are
## painted by tools/bake_ui.gd, the lettering by tools/make_font.gd.

const BONE := Color("f1e9d6")
const INK := Color("2b2420")
const RED := Color("bf2f1b")
const TAPE := Color("4b9ad6")
const PEN := Color("2468a8")        # the same blue as ink
const FADED := Color("f1e9d6b0")
const FINE := 3.0

static var _pics := {}
static var _fonts := {}


static func pic(name_: String) -> Texture2D:
	if not _pics.has(name_):
		_pics[name_] = load("res://assets/ui/%s.png" % name_)
	return _pics[name_]


## Kept for good: a font that is let go after drawing takes its letters with it before they
## are on the screen, and boxes are left. That was the loading screen.
static func _font(name_: String) -> Font:
	if not _fonts.has(name_):
		_fonts[name_] = load("res://assets/ui/%s.ttf" % name_)
	return _fonts[name_]


static func plain() -> Font:
	return _font("pantograph")


static func bold() -> Font:
	return _font("pantograph_bold")


## A picture stretched over a rectangle, but not its edge: left, top, right, bottom in design
## pixels. The pictures are FINE times as fine as the design.
static func lay_on(to: RID, name_: String, at: Rect2, rim: Vector4, tint := Color.WHITE) -> void:
	var t := pic(name_)
	var s := t.get_size()
	var xs := [at.position.x, at.position.x + rim.x, at.end.x - rim.z, at.end.x]
	var ys := [at.position.y, at.position.y + rim.y, at.end.y - rim.w, at.end.y]
	var us := [0.0, rim.x * FINE, s.x - rim.z * FINE, s.x]
	var vs := [0.0, rim.y * FINE, s.y - rim.w * FINE, s.y]
	for j in 3:
		for i in 3:
			t.draw_rect_region(to, Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]), Rect2(us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j]), tint)


static func lay(c: CanvasItem, name_: String, at: Rect2, rim: float, tint := Color.WHITE) -> void:
	lay_on(c.get_canvas_item(), name_, at, Vector4(rim, rim, rim, rim), tint)


## The same for buttons and boxes.
class Plate extends StyleBox:
	var face := ""
	var rim := Vector4.ZERO
	var tint := Color.WHITE

	func _init(name_: String, edge: Vector4, pad: Vector4, color := Color.WHITE) -> void:
		face = name_
		rim = edge
		tint = color
		for i in 4:
			set_content_margin(i, pad[i])

	func _draw(to: RID, rect: Rect2) -> void:
		Shop.lay_on(to, face, rect, rim, tint)


## Letters cut into the enamel and filled with paint.
static func cut(c: CanvasItem, font: Font, at: Vector2, text: String, size: int, color := BONE, align := HORIZONTAL_ALIGNMENT_LEFT, wide := -1.0) -> void:
	c.draw_string(font, at + Vector2(0, -1), text, align, wide, size, Color(0.03, 0.09, 0.08, 0.7 * color.a))
	c.draw_string(font, at, text, align, wide, size, color)


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = plain()
	t.default_font_size = 17
	t.set_color("font_color", "Label", BONE)
	t.set_color("font_shadow_color", "Label", Color(0.03, 0.09, 0.08, 0.7))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", -1)
	for k in [["Button", "key", "key_over", "key_down", "key_off"], ["RedKey", "red", "red_over", "red_down", "key_off"]]:
		if k[0] != "Button":
			t.set_type_variation(k[0], "Button")
		_faces(t, k[0], k.slice(1), BONE, 13.0)
	t.set_type_variation("Tag", "Button")
	_faces(t, "Tag", ["tag", "tag_over", "tag_on", "tag_off"], INK, 6.0, Vector4(16, 5, 7, 5))
	t.set_color("font_disabled_color", "Tag", Color(BONE, 0.38))
	for s in ["Button", "RedKey", "Tag"]:
		t.set_font("font", s, bold())
		t.set_font_size("font_size", s, 16)
	# nothing of the built-in slider shows, see Rule
	var air := ImageTexture.create_from_image(Image.create(24, 38, false, Image.FORMAT_RGBA8))
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", air)
	for n in ["slider", "grabber_area", "grabber_area_highlight"]:
		t.set_stylebox(n, "HSlider", StyleBoxEmpty.new())
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	var track := StyleBoxFlat.new()
	track.bg_color = Color("1f3431")
	track.set_corner_radius_all(3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", track)
	for n in [["grabber", 0.55], ["grabber_highlight", 0.8], ["grabber_pressed", 1.0]]:
		var g := StyleBoxFlat.new()
		g.bg_color = Color(BONE, n[1])
		g.set_corner_radius_all(3)
		t.set_stylebox(n[0], "VScrollBar", g)
	return t


static func _faces(t: Theme, kind: String, pics: Array, ink: Color, rim: float, pad := Vector4(13, 7, 13, 7)) -> void:
	var states := ["normal", "hover", "pressed", "disabled"]
	for i in 4:
		var sink := Vector4(0, 1, 0, -1) if i == 2 else Vector4.ZERO      # a key goes in
		var left := 16.0 if kind == "Tag" else rim                        # the hole keeps its shape
		t.set_stylebox(states[i], kind, Plate.new(pics[i], Vector4(left, rim, rim, rim), pad + sink))
	t.set_stylebox("hover_pressed", kind, t.get_stylebox("pressed", kind))
	t.set_color("font_color", kind, ink)
	t.set_color("font_hover_color", kind, ink)
	t.set_color("font_pressed_color", kind, BONE)
	t.set_color("font_hover_pressed_color", kind, BONE)
	t.set_color("font_disabled_color", kind, Color(BONE, 0.38))


# --- sounds ---------------------------------------------------------------------

## Small mechanical noises: 0 a detent, 1 a key.
class Clicks extends AudioStreamPlayer:
	var _last := 0
	var _all: Array[AudioStreamWAV] = []

	func _init() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for k in [[0.012, 3400.0, 0.30], [0.045, 900.0, 0.55]]:
			var w := AudioStreamWAV.new()
			w.format = AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate = 44100
			var d := PackedByteArray()
			var n := int(k[0] * 44100.0 * 2.0)
			d.resize(n * 2)
			for i in n:
				var t := i / 44100.0
				var v: float = (sin(TAU * k[1] * t) * 0.55 + sin(TAU * k[1] * 2.76 * t) * 0.25 + rng.randf_range(-1, 1) * 0.35) * exp(-t * 5.0 / k[0]) * k[2]
				d.encode_s16(i * 2, int(clampf(v, -1, 1) * 32000))
			w.data = d
			_all.append(w)
		volume_db = -14.0
		max_polyphony = 4

	func hit(kind := 0) -> void:
		var now := Time.get_ticks_msec()
		if not is_inside_tree() or (kind == 0 and now - _last < 28):
			return
		_last = now
		stream = _all[kind]
		play()


# --- a steel rule with a red slider ----------------------------------------------

class Rule extends HSlider:
	var factor := 1.0
	var was = null                # the value before, null = the same
	var _step := 0.0              # between two long marks, in the units shown

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		scrollable = false                   # the mouse wheel scrolls the page
		custom_minimum_size.y = 44
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_HSIZE
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		resized.connect(queue_redraw)

	## Where a value lies on the rule.
	func spot(v: float) -> float:
		return 12.0 + (size.x - 24.0) * clampf((v - min_value) / (max_value - min_value), 0.0, 1.0)

	func _draw() -> void:
		var steel := Rect2(0, 5, size.x, 30)
		draw_rect(Rect2(1, 8, size.x - 1, 30), Color(0.02, 0.06, 0.05, 0.42))
		Shop.lay(self, "rule", steel, 3.0)
		var lo := min_value * factor
		var hi := max_value * factor
		if _step == 0.0:
			var want := (hi - lo) / 6.0
			var base := pow(10.0, floorf(log(want) / log(10.0)))
			_step = base
			for k in [2.0, 5.0, 10.0]:
				if base * k <= want * 1.35:
					_step = base * k
		var font := Shop.plain()
		var ink := Color(0.10, 0.10, 0.09, 0.92)
		var small := _step / 10.0
		var i := ceili(lo / small - 0.001)
		var digits := clampi(ceili(-log(_step) / log(10.0) - 0.01), 0, 2)
		while i * small <= hi + small * 0.01:
			var x := spot(i * small / factor)
			var long := 11.0 if i % 10 == 0 else (8.0 if i % 5 == 0 else 5.0)
			draw_line(Vector2(x, 6), Vector2(x, 6 + long), ink, 1.0 if i % 10 != 0 else 1.4, true)
			if i % 10 == 0 and x > 14 and x < size.x - 16:
				draw_string(font, Vector2(x - 30, 31), String.num(i * small, digits), HORIZONTAL_ALIGNMENT_CENTER, 60, 14, ink)
			i += 1
		var x := spot(value)
		if was != null:
			# tape where it stood, a blue line to where it is
			var w := spot(was)
			draw_line(Vector2(w, 7), Vector2(x, 7), Shop.TAPE.darkened(0.15), 3.0)
			Shop.lay(self, "tape", Rect2(w - 5, 1, 10, 36), 3.0)
		var over := Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
		draw_texture_rect(Shop.pic("jaw"), Rect2(x - 14, 3, 32, 44), false, Color(0, 0, 0, 0.38))
		draw_texture_rect(Shop.pic("jaw"), Rect2(x - 15, 0, 30, 42), false, Color(1.14, 1.14, 1.14) if over else Color.WHITE)


# --- a counter whose figures roll ------------------------------------------------

class Counter extends Control:
	const CELL := 17.0
	var _want := ""
	var _at: Array[float] = []        # what each drum shows, 0 .. 10
	var _still := true

	func _init() -> void:
		clip_contents = true
		custom_minimum_size = Vector2(CELL * 4, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func say(text: String, at_once := false) -> void:
		if text == _want:
			return
		# drums keep their places from the right
		while _at.size() < text.length():
			_at.push_front(0.0)
		while _at.size() > text.length():
			_at.pop_front()
		_want = text
		_still = false
		if at_once or not is_visible_in_tree():
			for i in text.length():
				_at[i] = float(text[i]) if text[i].is_valid_int() else 0.0
			_still = true
		custom_minimum_size.x = _wide()
		queue_redraw()

	func _wide() -> float:
		var w := 2.0
		for ch in _want:
			w += CELL if ch.is_valid_int() else 7.0
		return w

	func _process(dt: float) -> void:
		if _still:
			return
		_still = true
		for i in _want.length():
			if not _want[i].is_valid_int():
				continue
			var gap := wrapf(float(_want[i]) - _at[i], -5.0, 5.0)
			if absf(gap) > 0.01:
				_at[i] = fposmod(_at[i] + gap * (1.0 - exp(-dt * 16.0)), 10.0)
				_still = false
			else:
				_at[i] = float(_want[i])
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("14110f"))
		var font := Shop.bold()
		var x := 1.0
		var tail := _want.contains(".")
		var past := false
		for i in _want.length():
			if not _want[i].is_valid_int():
				past = true
				draw_circle(Vector2(x + 3.5, 20), 1.8, Shop.BONE)
				x += 7.0
				continue
			var face := Shop.RED.darkened(0.12) if tail and past else Color("2c2623")
			draw_rect(Rect2(x + 0.5, 0, CELL - 1.0, 26), face)
			var low := floorf(_at[i])
			for k in 2:
				var y := 20.5 + (k - (_at[i] - low)) * 24.0
				draw_string(font, Vector2(x - 4, y), str(int(low + k) % 10), HORIZONTAL_ALIGNMENT_CENTER, CELL + 8, 21, Shop.BONE)
			x += CELL
		# the drums are round: dark above and below, a gleam above the middle
		for j in 26:
			var u := (j + 0.5) / 13.0 - 1.0
			draw_rect(Rect2(0, j, size.x, 1), Color(0, 0, 0, 0.78 * pow(absf(u), 2.6)))
		draw_rect(Rect2(0, 7, size.x, 2), Color(1, 1, 1, 0.07))


# --- a ball in a slot with a stop for every choice ---------------------------------

class Selector extends Control:
	signal chosen(i: int)
	var names: Array = []
	var picked := -1
	var lit := -1                 # a second mark, for what runs by itself
	var above := false            # the names stand over the slot
	var letters := 16
	var _x := -1.0
	var _over := -1
	var _from: Array[float] = []

	func _init(what: Array, tall := 46.0) -> void:
		names = what
		custom_minimum_size.y = tall
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		resized.connect(_measure)
		mouse_exited.connect(func():
			_over = -1
			queue_redraw())

	func pick(i: int) -> void:
		if i != picked:
			picked = i
			if not is_visible_in_tree() or _x < 0.0:
				_x = float(i)
			queue_redraw()

	## Long names get more room. from = where the room of a name begins.
	func _measure() -> void:
		_from = [0.0]
		var sum := 0.0
		for n in names:
			sum += Shop.bold().get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
		var spare := (size.x - sum) / names.size()
		for n in names:
			_from.append(_from[-1] + spare + Shop.bold().get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x)

	func _spot(i: float) -> float:
		var k := clampi(int(i), 0, names.size() - 1)
		var a := (_from[k] + _from[k + 1]) * 0.5
		return a if k + 1 >= names.size() else lerpf(a, (_from[k + 1] + _from[k + 2]) * 0.5, i - k)

	func _process(dt: float) -> void:
		if picked >= 0 and absf(_x - picked) > 0.002:
			_x = lerpf(_x, picked, 1.0 - exp(-dt * 20.0))
			if absf(_x - picked) < 0.01:
				_x = picked
			queue_redraw()

	func _draw() -> void:
		_measure()
		var slot := size.y - 13.0 if above else 13.0
		var words := size.y - 27.0 if above else size.y - 5.0
		var from := _spot(0)
		var to := _spot(names.size() - 1)
		Shop.lay(self, "slot", Rect2(from - 9, slot - 6, to - from + 18, 12), 5.9)
		for i in names.size():
			var x := _spot(i)
			draw_circle(Vector2(x, slot), 3.4, Color("152522"))
			var c := Shop.BONE
			c.a = 1.0 if i == picked or i == _over or i == lit else 0.66
			Shop.cut(self, Shop.bold() if i == picked or i == lit else Shop.plain(), Vector2(_from[i], words), names[i], letters, c, HORIZONTAL_ALIGNMENT_CENTER, _from[i + 1] - _from[i] + 1.0)
		if picked >= 0:
			var x := _spot(_x)
			draw_circle(Vector2(x + 1.5, slot + 3), 10, Color(0, 0.03, 0.02, 0.35))
			draw_texture_rect(Shop.pic("ball"), Rect2(x - 12, slot - 12, 24, 24), false)
		if lit >= 0 and lit != picked:
			draw_circle(Vector2(_spot(lit), slot), 4.2, Color("ffcf6b"))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouse:
			var i := 0
			while i < names.size() - 1 and e.position.x > _from[i + 1]:
				i += 1
			if i != _over:
				_over = i
				queue_redraw()
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
				chosen.emit(i)
				accept_event()


## The pointer: a mechanic's glove. It points at what can be used, lies open on paper and
## closes when it takes hold. Drawn here, not by the system, so it is as sharp as the rest.
class Pointer extends Control:
	const TIP := {"hand_point": Vector2(15.5, 2.0), "hand_open": Vector2(22.0, 26.0), "hand_grab": Vector2(17.0, 21.0)}
	var _kind := ""
	var _at := Vector2.INF

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		hide()

	## kind: point, open, grab, or nothing.
	func live(kind: String) -> void:
		visible = kind != ""
		var at := get_global_mouse_position()
		if visible and (at != _at or kind != _kind):
			_at = at
			_kind = kind
			queue_redraw()

	func _draw() -> void:
		var name_ := "hand_" + _kind
		var t := Shop.pic(name_)
		var s := t.get_size() / FINE * 0.92
		var lift := 0.35 if _kind == "grab" else 1.0
		for k in [[Vector2(3, 5) * lift, Color(0.03, 0.02, 0.01, 0.34)], [Vector2.ZERO, Color.WHITE]]:
			draw_set_transform(_at + k[0], -0.30, Vector2.ONE)
			draw_texture_rect(t, Rect2(-TIP[name_] * 0.92, s), false, k[1])
