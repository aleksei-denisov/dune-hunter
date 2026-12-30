class_name BigMap
extends Control
## The paper map, spread out on the workbench while the game waits. There are no buttons: things
## lie on it and beside it, and they are used as things are.
##   paper    drag it, the wheel brings it closer
##   pin      out of the tin into the paper (or a click on the paper): the goal, a thread leads to
##            it. Pulled out and dropped beside the map it is gone
##   buggy    a little one of tin. Pick it up and put it down: there the ride goes on
##   pencil   draws on the paper, its other end (right mouse button) rubs out. The navigator
##            shows the drawing too
##   glass    lies on the map and shows more of what is under it
##   compass  a tap brings the map back to the buggy

signal carried(at: Vector2)       # the player wants to be there

const TRAY := 142.0           # width of the bench beside the map
const LENS := 81.0            # radius of the glass
const CLOSER := 2.6           # how much it magnifies
const INK := Color("3a2212")
const TOLD := {
	"compass": "Компас: щёлкни, и карта вернётся к багги",
	"tin": "Булавка: воткни в карту, и туда поведёт навигатор",
	"pencil": "Карандаш: рисуй на карте, навигатор это покажет",
	"loupe": "Лупа: положи туда, где нужны подробности",
	"buggy": "Багги: возьми и поставь туда, где хочешь ехать",
	"pin": "Вытащи булавку и брось мимо карты, цели не будет",
	"fold": "Сложить карту и ехать дальше",
}

var sheet := Sheet.new()
var trip: MapView.Trip
var _drag := false
var _moved := 0.0
var _drawn := []              # what the last picture was made of
var _things := Control.new()
var _close := SubViewport.new()
var _glass := Sheet.new()     # the map under the magnifying glass
var _under := Control.new()   # what stands on that map
var _lens := Control.new()
var _paper_look: ShaderMaterial
var _sounds := Sounds.new()

var _hand := ""               # what the player holds: pin, buggy, loupe, pencil
var _at := Vector2.ZERO       # the mouse
var _grip := Vector2.ZERO     # from the mouse to the middle of the thing
var _over := ""               # what the mouse is over
var _lift := 0.0              # 0 on the paper .. 1 in the air
var _pressed := ""            # drawing or rubbing
var _stroke := PackedVector2Array()
var _loupe_at := Vector2.ZERO
var _open := 1.0              # the paper unfolds
var _glide := Vector2.INF     # the map moves there by itself
var _needle := 0.0            # rad, the compass needle swings
var _needle_v := 0.0
var _note := 0.0              # s the first words stay
var _busy := true             # something moves, draw again


## Rustle, needle, pencil, tin.
class Sounds extends AudioStreamPlayer:
	var _all := {}

	func _init() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for k in ["unfold", "slide", "stick", "tin", "draw"]:
			var long: float = {"unfold": 0.55, "slide": 0.22, "stick": 0.07, "tin": 0.16, "draw": 0.10}[k]
			var n := int(long * 22050)
			var d := PackedByteArray()
			d.resize(n * 2)
			var low := 0.0
			var crackle := 0.0
			for i in n:
				var t := i / 22050.0
				var u := float(i) / n
				var noise := rng.randf_range(-1, 1)
				var v := 0.0
				match k:
					"unfold":
						if rng.randf() < 0.006:
							crackle = rng.randf_range(0.3, 1.0)
						crackle *= 0.985
						low += (noise - low) * 0.5
						v = low * (0.10 + crackle) * sin(PI * pow(u, 0.7)) * 0.8
					"slide":
						low += (noise - low) * 0.25
						v = low * sin(PI * u) * 0.35
					"stick":
						low += (noise - low) * 0.2
						v = (sin(TAU * 210.0 * t) * 0.7 + low) * exp(-t * 90.0) * 0.8
					"tin":
						v = (sin(TAU * 2650.0 * t) + 0.6 * sin(TAU * 4130.0 * t) + 0.4 * sin(TAU * 6900.0 * t)) * exp(-t * 34.0) * 0.22
					"draw":
						low += (noise - low) * 0.35
						v = low * sin(PI * u) * 0.22
				d.encode_s16(i * 2, int(clampf(v, -1, 1) * 30000))
			var w := AudioStreamWAV.new()
			w.format = AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate = 22050
			w.data = d
			_all[k] = w
		volume_db = -10.0
		max_polyphony = 4

	func hit(k: String) -> void:
		if is_inside_tree():
			stream = _all[k]
			play()


class Sheet extends MapView:
	var under_glass := false
	var _names := {}

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("cdb88c"))
		land()
		_grid()
		net()
		track(Color(0.72, 0.10, 0.06, 0.85), 3.0 * ink)
		marks(Color(0.12, 0.33, 0.58, 0.88), 3.6 * ink)
		if not under_glass:
			_labels()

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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	hide()
	for s: Sheet in [sheet, _glass]:
		s.relief = relief
		s.trip = track
		s.sim = car
		s.metres = 14.0
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	sheet.clip_contents = true
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.offset_left = 24
	sheet.offset_right = -TRAY
	sheet.offset_top = 22
	sheet.offset_bottom = -24
	add_child(sheet)
	# the paper itself lies over the print: fibres, folds, worn edges
	var paper := ColorRect.new()
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_look = ShaderMaterial.new()
	_paper_look.shader = load("res://scripts/game/paper.gdshader")
	paper.material = _paper_look
	paper.resized.connect(func(): _paper_look.set_shader_parameter("size", paper.size))
	sheet.add_child(paper)
	# the glass has a picture of its own, twice as fine as it is shown
	_close.size = Vector2i(324, 324)
	_close.disable_3d = true
	_close.render_target_update_mode = SubViewport.UPDATE_ONCE
	_glass.size = Vector2(324, 324)
	_glass.under_glass = true
	_glass.ink = 2.6
	_under.set_anchors_preset(Control.PRESET_FULL_RECT)
	_under.draw.connect(_draw_under)
	_glass.add_child(_under)
	_close.add_child(_glass)
	add_child(_close)
	_things.set_anchors_preset(Control.PRESET_FULL_RECT)
	_things.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_things.draw.connect(_draw_things)
	add_child(_things)
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.size = Vector2(LENS, LENS) * 2.0
	_lens.draw.connect(func(): _lens.draw_texture_rect(_close.get_texture(), Rect2(Vector2.ZERO, _lens.size), false))
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	# straight in the middle, bent towards the rim, a window mirrored in it
	m.shader.code = "shader_type canvas_item;\nvoid fragment() { vec2 p = UV * 2.0 - 1.0; float r = length(p); vec2 q = p * (0.80 + 0.20 * r * r * r); vec3 c = texture(TEXTURE, q * 0.5 + 0.5).rgb; c *= vec3(1.0, 0.975, 0.92) * (1.04 - 0.42 * smoothstep(0.72, 1.0, r)); vec2 w = p - vec2(-0.42, -0.50); w = mat2(vec2(0.76, 0.65), vec2(-0.65, 0.76)) * w; float shine = smoothstep(0.40, 0.30, abs(w.x)) * smoothstep(0.17, 0.10, abs(w.y + 0.35 * w.x * w.x)); c += shine * 0.13; COLOR = vec4(c, 1.0 - smoothstep(0.985, 1.0, r)); }"
	_lens.material = m
	add_child(_lens)
	var top := Control.new()          # what lies above the glass
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.draw.connect(_draw_top.bind(top))
	add_child(top)
	set_meta("top", top)
	add_child(_sounds)
	visibility_changed.connect(_let_go)


# --- opening and closing --------------------------------------------------------

func look_here() -> void:
	sheet.middle = sheet.here()
	_glide = Vector2.INF


func toggle() -> void:
	visible = not visible
	_drag = false
	_drawn = []
	if visible:
		look_here()
		_open = 0.0
		_note = 7.0
		_loupe_at = Vector2(size.x - TRAY - 128.0, size.y - 236.0)
		_needle_v = 3.0
	_sounds.hit("unfold" if visible else "slide")


func _let_go() -> void:
	_hand = ""
	_over = ""
	_pressed = ""
	_stroke = PackedVector2Array()
	_lift = 0.0
	_busy = true


func update(dt: float) -> void:
	if not visible:
		return
	dt = minf(dt, 0.05)
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() > 0.2:
		sheet.middle += stick * sheet.metres * 600.0 * dt
		_needle_v += stick.x * dt * 9.0
	var closer := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(closer) > 0.2:
		zoom(exp(closer * dt * 1.6), sheet.size * 0.5)
	if _glide != Vector2.INF:
		sheet.middle = sheet.middle.lerp(_glide, 1.0 - exp(-dt * 9.0))
		if sheet.middle.distance_to(_glide) < sheet.metres:
			sheet.middle = _glide
			_glide = Vector2.INF
	if _open < 1.0:
		# the paper opens like an accordion: seen from above its panels only get wider
		_open = minf(_open + dt / 0.42, 1.0)
		var o := 1.0 - pow(1.0 - _open, 3.0)
		sheet.pivot_offset = sheet.size * 0.5
		sheet.scale = Vector2(lerpf(0.22, 1.0, o), lerpf(0.97, 1.0, o))
		_paper_look.set_shader_parameter("open", o)
		_busy = true
	var held := _hand in ["pin", "buggy", "loupe"]
	if absf(_lift - float(held)) > 0.001:
		_lift = move_toward(_lift, float(held), dt * 8.0)
		_busy = true
	_needle_v += (-26.0 * _needle - 2.2 * _needle_v) * dt
	_needle += _needle_v * dt
	if absf(_needle) + absf(_needle_v) > 0.004:
		_busy = true
	if _note > 0.0:
		_note -= dt
		_busy = _busy or _note < 1.0
	if _busy:
		_busy = false
		_things.queue_redraw()
		(get_meta("top") as Control).queue_redraw()
		_lens.position = _loupe_place() - _lens.size * 0.5
		_lens.visible = _open >= 1.0
	var now := [sheet.middle, sheet.metres, sheet.size, trip.goal, sheet.relief.painted, sheet.relief.roads.size(), trip.marks.size(), _loupe_at, _hand in ["buggy", "pin"], sheet.sim.heading(), size]
	if now == _drawn and not sheet.relief.waiting:
		return
	if _drawn.is_empty() or now.back() != _drawn.back():
		queue_redraw()
	_drawn = now
	_busy = true
	sheet.queue_redraw()
	_glass.metres = sheet.metres / CLOSER * 0.5
	_glass.middle = sheet.at_world(_loupe_at - sheet.position)
	_glass.queue_redraw()
	_under.queue_redraw()
	_close.render_target_update_mode = SubViewport.UPDATE_ONCE
	_lens.queue_redraw()


## How the glove looks now: see Shop.Pointer.
func glove() -> String:
	if _hand == "pencil":
		return ""
	if _hand != "" or _drag:
		return "grab"
	return "point" if _over != "" or not _on_paper(_at) else "open"


func zoom(by: float, at: Vector2) -> void:
	var held := sheet.at_world(at)
	sheet.metres = clampf(sheet.metres * by, 4.0, 60.0)
	sheet.middle += held - sheet.at_world(at)
	_glide = Vector2.INF


# --- where things are ------------------------------------------------------------

func _tray(y: float) -> Vector2:
	return Vector2(size.x - TRAY * 0.5, y)


func _home(what: String) -> Vector2:
	match what:
		"compass": return _tray(88.0)
		"tin": return _tray(222.0)
		"pencil": return _tray(size.y * 0.5 + 52.0)
		"fold": return _tray(size.y - 46.0)
	return Vector2.ZERO


func _on_paper(at: Vector2) -> bool:
	return Rect2(sheet.position, sheet.size).has_point(at)


func _goal_place() -> Vector2:
	return sheet.at_screen(trip.goal) + sheet.position


func _buggy_place() -> Vector2:
	return sheet.at_screen(sheet.here()) + sheet.position


func _loupe_place() -> Vector2:
	return _loupe_at - Vector2(0, 10.0) * (_lift if _hand == "loupe" else 0.0)


## The grip of the magnifying glass points to the lower right.
const TURN := -0.62


func _what(at: Vector2) -> String:
	var l := (at - _loupe_at).rotated(-TURN)
	var r := l.length()
	if absf(r - 88.0) < 9.0 or (absf(l.x) < 19.0 and l.y > 84.0 and l.y < 244.0):
		return "loupe"
	if at.distance_to(_home("compass")) < 52.0:
		return "compass"
	if at.distance_to(_home("tin")) < 44.0:
		return "tin"
	if absf(at.x - _home("pencil").x) < 20.0 and absf(at.y - _home("pencil").y) < 100.0:
		return "pencil"
	if absf(at.y - _home("fold").y) < 22.0 and at.x > size.x - TRAY:
		return "fold"
	if r < LENS:
		return "loupe"
	if trip.has_goal() and _on_paper(_goal_place()) and at.distance_to(_goal_place() + Vector2(8, -22)) < 15.0:
		return "pin"
	if _on_paper(at) and at.distance_to(_buggy_place()) < 25.0:
		return "buggy"
	return ""


# --- the hand --------------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_at = e.position
	if e is InputEventMouseButton:
		var at: Vector2 = e.position - sheet.position
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom(0.87, at)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom(1.15, at)
		elif _hand == "pencil" and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_with_pencil(e)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_take(_what(_at))
			else:
				_put()
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = e.pressed
			_moved = 99.0
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed and trip.has_goal():
			trip.goal = Vector2.INF
			_sounds.hit("stick")
		_busy = true
		accept_event()
	elif e is InputEventMouseMotion:
		if _drag:
			_moved += e.relative.length()
			sheet.middle -= e.relative * sheet.metres
			_glide = Vector2.INF
			_needle_v -= e.relative.x * 0.012
		elif _hand == "loupe":
			_loupe_at = (_at + _grip).clamp(sheet.position, sheet.position + sheet.size)
			_busy = true
		elif _hand == "pencil":
			_move_pencil()
			_busy = true
		elif _hand != "":
			_busy = true
		var over := _what(_at) if _hand == "" and not _drag else ""
		if over != _over:
			_over = over
			_busy = true
		accept_event()
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / e.factor, e.position - sheet.position)
		accept_event()
	elif e is InputEventPanGesture:
		sheet.middle += e.delta * 12.0 * sheet.metres
		_glide = Vector2.INF
		accept_event()


func _take(what: String) -> void:
	_note = 0.0
	_over = ""
	_moved = 0.0
	match what:
		"compass":
			_glide = sheet.here()
			_needle_v += 7.0
			_sounds.hit("slide")
		"tin":
			_hand = "pin"
			_grip = Vector2.ZERO
			_sounds.hit("tin")
		"pin":
			_hand = "pin"
			_grip = _goal_place() - _at
			_sounds.hit("stick")
		"buggy":
			_hand = "buggy"
			_grip = _buggy_place() - _at
			_sounds.hit("tin")
		"loupe":
			_hand = "loupe"
			_grip = _loupe_at - _at
		"pencil":
			_hand = "pencil"
			_sounds.hit("stick")
		"fold": toggle()
		_: _drag = _on_paper(_at)


func _put() -> void:
	if _drag:
		_drag = false
		if _moved < 5.0:                    # a tap on the paper sticks the pin in at once
			_stick(_at)
		return
	var what := _hand
	_hand = ""
	var at := _at + _grip
	match what:
		"pin":
			if _on_paper(at):
				_stick(at)
			else:
				trip.goal = Vector2.INF
				_sounds.hit("tin")
		"buggy":
			_sounds.hit("stick")
			if _on_paper(at) and at.distance_to(_buggy_place()) > 26.0:
				carried.emit(sheet.at_world(at - sheet.position))
		"loupe":
			_sounds.hit("stick")


func _stick(at: Vector2) -> void:
	trip.goal = sheet.at_world(at - sheet.position)
	_sounds.hit("stick")


## Left draws, right rubs out. A tap beside the map lays the pencil back.
func _with_pencil(e: InputEventMouseButton) -> void:
	if e.pressed and not _on_paper(_at):
		_hand = ""
		_sounds.hit("stick")
		var there := _what(_at)
		if there != "" and there != "pencil":
			_take(there)
	elif e.pressed:
		_pressed = "draw" if e.button_index == MOUSE_BUTTON_LEFT else "rub"
		_stroke = PackedVector2Array([sheet.at_world(_at - sheet.position)])
		_move_pencil()
	else:
		if _pressed == "draw" and _stroke.size() > 1:
			trip.marks.append(_stroke)
		_pressed = ""
		_stroke = PackedVector2Array()
		_drawn = []


func _move_pencil() -> void:
	var w := sheet.at_world(_at - sheet.position)
	if _pressed == "draw" and _on_paper(_at) and _stroke[-1].distance_to(w) > sheet.metres * 3.0:
		_stroke.append(w)
		if not _sounds.playing:
			_sounds.hit("draw")
	elif _pressed == "rub" and trip.rub(w, sheet.metres * 11.0):
		_drawn = []
		if not _sounds.playing:
			_sounds.hit("slide")


# --- drawing ----------------------------------------------------------------------

## The bench.
func _draw() -> void:
	var t := Shop.pic("enamel")
	draw_texture_rect_region(t, Rect2(Vector2.ZERO, size), Rect2(Vector2.ZERO, size * 2.0))
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([Color(0, 0.03, 0.03, 0.10), Color(0, 0.03, 0.03, 0.22), Color(0, 0.03, 0.03, 0.46), Color(0, 0.03, 0.03, 0.30)]))
	for q in [Vector2(12, 12), Vector2(12, size.y - 12), Vector2(size.x - 12, 12), Vector2(size.x - 12, size.y - 12)]:
		draw_circle(q + Vector2(0.5, 1.5), 8.5, Color(0, 0.03, 0.02, 0.4))
		draw_texture_rect(Shop.pic("screw"), Rect2(q - Vector2(9, 9), Vector2(18, 18)), false)


static func _thing(c: Control, name_: String, at: Vector2, turn := 0.0, lift := 0.0, middle := Vector2(-1, -1), big := 1.0) -> void:
	var t := Shop.pic(name_)
	var s := t.get_size() / Shop.FINE
	var m := s * 0.5 if middle.x < 0.0 else middle
	c.draw_set_transform(at + Vector2(3, 4) + Vector2(9, 13) * lift, turn, Vector2.ONE * big)
	c.draw_texture_rect(t, Rect2(-m, s), false, Color(0.02, 0.015, 0.01, 0.42 - 0.16 * lift))
	c.draw_set_transform(at - Vector2(0, 10) * lift, turn, Vector2.ONE * big * (1.0 + 0.06 * lift))
	c.draw_texture_rect(t, Rect2(-m, s), false)
	c.draw_set_transform(Vector2.ZERO)


## A pin stands aslant: its point is the place, the head throws a shadow.
static func _pin(c: Control, at: Vector2, lift := 0.0) -> void:
	var up := Vector2(0, -16) * lift
	c.draw_line(at, at + Vector2(20, 9) + Vector2(6, 9) * lift, Color(0, 0, 0, 0.30), 2.0, true)
	c.draw_circle(at + Vector2(21, 9) + Vector2(6, 9) * lift, 7.0, Color(0, 0, 0, 0.28))
	c.draw_line(at + up, at + up + Vector2(8, -22), Color("d9dcd8"), 2.0, true)
	c.draw_line(at + up + Vector2(0.8, 0), at + up + Vector2(8.8, -22), Color("5a5d5b"), 0.8, true)
	c.draw_texture_rect(Shop.pic("pin"), Rect2(at + up + Vector2(-2, -32), Vector2(20, 20)), false)


func _label(c: Control, y: float, text: String, on := false) -> void:
	Shop.cut(c, Shop.bold() if on else Shop.plain(), Vector2(size.x - TRAY, y), text, 17, Shop.BONE if on else Shop.FADED, HORIZONTAL_ALIGNMENT_CENTER, TRAY)


func _draw_things() -> void:
	var c := _things
	_draw_edge(c)
	# compass
	var o := _home("compass")
	_thing(c, "compass", o)
	for i in 24:
		var a := i * TAU / 24.0
		var d := Vector2.from_angle(a)
		c.draw_line(o + d * 40.0, o + d * (37.0 if i % 6 == 0 else 38.0), INK, 1.6 if i % 6 == 0 else 1.0, true)
	for i in 4:
		c.draw_string(Shop.bold(), o + Vector2.from_angle(i * TAU / 4.0 - TAU / 4.0) * 29.0 + Vector2(-12, 5.5), "СВЮЗ"[i], HORIZONTAL_ALIGNMENT_CENTER, 24, 15, Shop.RED if i == 0 else INK)
	var n := Vector2(0, -1).rotated(_needle)
	var s := n.orthogonal() * 4.6
	c.draw_colored_polygon(PackedVector2Array([o + n * 21 + Vector2(2, 3), o + s + Vector2(2, 3), o - n * 21 + Vector2(2, 3), o - s + Vector2(2, 3)]), Color(0, 0, 0, 0.22))
	c.draw_colored_polygon(PackedVector2Array([o + n * 21, o + s, o - s]), Shop.RED)
	c.draw_colored_polygon(PackedVector2Array([o - n * 21, o - s, o + s]), Color("33414a"))
	c.draw_circle(o, 3.4, Color("c9a85c"))
	_label(c, 158.0, "где я", _over == "compass")
	# a tin of pins
	o = _home("tin")
	_thing(c, "tin", o)
	for q in [Vector2(-13, 7), Vector2(9, 14), Vector2(-3, -11), Vector2(13, -7)]:
		c.draw_line(o + q, o + q + Vector2(q.y, -q.x) * 0.9, Color("aeb2ae"), 1.4, true)
		c.draw_texture_rect(Shop.pic("pin"), Rect2(o + q - Vector2(8, 8), Vector2(16, 16)), false)
	_label(c, 282.0, "цель", _over == "tin")
	# pencil in its groove
	o = _home("pencil")
	Shop.lay(c, "slot", Rect2(o - Vector2(11, 101), Vector2(22, 202)), 5.9)
	if _hand != "pencil":
		_thing(c, "pencil", o)
	_label(c, o.y + 124.0, "карандаш", _over == "pencil")
	_label(c, size.y - 40.0, "сложить  L", _over == "fold")
	if _open < 1.0:
		return
	_draw_rule(c)
	# the stroke being drawn, thread and pin, the buggy
	if _stroke.size() > 1 and _pressed == "draw":
		var line := PackedVector2Array()
		for w in _stroke:
			line.append(sheet.at_screen(w) + sheet.position)
		c.draw_polyline(line, Color(0.12, 0.33, 0.58, 0.88), 3.6, true)
	var from := _buggy_place()
	var paper := Rect2(sheet.position, sheet.size)
	if trip.has_goal() and _hand != "pin":
		_draw_thread(c, from, _goal_place(), paper)
	elif _hand == "pin" and _on_paper(_at + _grip):
		_draw_thread(c, from, _at + _grip, paper)
	if _hand != "buggy" and paper.grow(-12.0).has_point(from):
		_thing(c, "buggy_top", from, sheet.sim.heading(), 0.25 if _over == "buggy" else 0.0)
	if trip.has_goal() and _hand != "pin" and paper.has_point(_goal_place()):
		_pin(c, _goal_place(), 0.2 if _over == "pin" else 0.0)


## What stands on the paper stands under the glass too: thread, buggy and pin, only bigger.
func _draw_under() -> void:
	var from := _glass.at_screen(_glass.here())
	var goal := _glass.at_screen(trip.goal) if trip.has_goal() else Vector2.INF
	if trip.has_goal() and _hand != "pin":
		_under.draw_line(from + Vector2(4, 6), goal + Vector2(4, 6), Color(0, 0, 0, 0.30), 5.0, true)
		_under.draw_line(from, goal, Color("9c2114"), 6.0, true)
	if _hand != "buggy":
		_thing(_under, "buggy_top", from, sheet.sim.heading(), 0.0, Vector2(-1, -1), 3.4)
	if trip.has_goal() and _hand != "pin":
		_under.draw_set_transform(goal, 0.0, Vector2.ONE * 3.4)
		_pin(_under, Vector2.ZERO)
		_under.draw_set_transform(Vector2.ZERO)


## The shadow of the paper on the bench.
func _draw_edge(c: Control) -> void:
	var w := sheet.size.x * sheet.scale.x
	var x := sheet.position.x + (sheet.size.x - w) * 0.5
	for i in 9:
		var a := 0.34 * pow(1.0 - i / 9.0, 2.0)
		c.draw_rect(Rect2(x + w + i, sheet.position.y + 4, 1, sheet.size.y + i - 4), Color(0, 0.02, 0.02, a))
		c.draw_rect(Rect2(x + 4, sheet.position.y + sheet.size.y + i, w + i - 4, 1), Color(0, 0.02, 0.02, a))


## Red thread, tied to the buggy and to the pin, with a paper tag that says how far.
func _draw_thread(c: Control, a: Vector2, b: Vector2, paper: Rect2) -> void:
	var far := sheet.at_world(b - sheet.position).distance_to(sheet.here())
	# only what lies on the paper
	var line := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), PackedVector2Array([paper.position, Vector2(paper.end.x, paper.position.y), paper.end, Vector2(paper.position.x, paper.end.y)]))
	if line.is_empty() or a.distance_to(b) < 12.0:
		return
	var p: Vector2 = line[0][0]
	var q: Vector2 = line[0][-1]
	c.draw_line(p + Vector2(2, 3), q + Vector2(2, 3), Color(0, 0, 0, 0.30), 2.0, true)
	c.draw_line(p, q, Color("9c2114"), 2.4, true)
	var twist := (q - p).normalized()
	var i := 0.0
	while i < p.distance_to(q):
		c.draw_line(p + twist * i - twist.orthogonal() * 1.0, p + twist * (i + 2.4) + twist.orthogonal() * 1.0, Color("e0705c"), 0.9, true)
		i += 5.0
	var m := (p + q) * 0.5
	if p.distance_to(q) < 110.0:
		m = q + Vector2(20, 30)
		if m.x + 90.0 > paper.end.x:
			m.x = q.x - 104.0
		m.y = minf(m.y, paper.end.y - 20.0)
		m.x += 42.0
	var text := "%.1f км" % (far / 1000.0)
	var wide := Shop.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 34.0
	var r := Rect2(m - Vector2(wide * 0.5, 14), Vector2(wide, 28))
	c.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.28))
	Shop.lay_on(c.get_canvas_item(), "tag", r, Vector4(16, 6, 6, 6), Color(1.12, 1.06, 0.94))
	c.draw_string(Shop.bold(), r.position + Vector2(21, 20), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)


## A steel rule lies on the paper, its figures are kilometres.
func _draw_rule(c: Control) -> void:
	var km := 1000.0 / sheet.metres
	var every := 1
	while km * every < 34.0:
		every *= 2
	var long := 330.0
	var o := sheet.position + Vector2(26, sheet.size.y - 52)
	c.draw_rect(Rect2(o + Vector2(3, 4), Vector2(long, 30)), Color(0, 0, 0, 0.34))
	Shop.lay(c, "rule", Rect2(o, Vector2(long, 30)), 3.0)
	var ink := Color(0.10, 0.10, 0.09, 0.92)
	var parts := 10 if km * every >= 60.0 else 5
	var i := 0
	while 12.0 + i * km * every / parts <= long - 10.0:
		var x := o.x + 12.0 + i * km * every / parts
		var tall := 11.0 if i % parts == 0 else (8.0 if parts == 10 and i % 5 == 0 else 5.0)
		c.draw_line(Vector2(x, o.y + 1), Vector2(x, o.y + 1 + tall), ink, 1.4 if i % parts == 0 else 1.0, true)
		if i % parts == 0 and x < o.x + long - 34.0:
			c.draw_string(Shop.plain(), Vector2(x - 20 if i > 0 else x - 4, o.y + 26), str(i / parts * every), HORIZONTAL_ALIGNMENT_CENTER if i > 0 else HORIZONTAL_ALIGNMENT_LEFT, 40, 14, ink)
		i += 1
	c.draw_string(Shop.plain(), o + Vector2(long - 30, 26), "км", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)


## The frame of the glass, what is in the hand, and a word about it.
func _draw_top(c: Control) -> void:
	if _open >= 1.0:
		# a frame has a shadow of its own, but none on the lens
		_thing(c, "loupe", _loupe_place(), TURN, 0.0, Vector2(96, 96))
	match _hand:
		"pin": _pin(c, _at + _grip, _lift)
		"buggy": _thing(c, "buggy_top", _at + _grip, sheet.sim.heading(), _lift)
		"pencil":
			var tip := Vector2(8, 2) if _pressed != "rub" else Vector2(8, 187)
			_thing(c, "pencil", _at, 0.55 if _pressed != "rub" else 0.55 + PI, 0.0 if _pressed != "" else 0.5, tip)
	var text := ""
	match _hand:
		"pin": text = "Отпусти над картой, булавка воткнётся" if _on_paper(_at + _grip) else "Отпусти здесь, и цели не будет"
		"buggy": text = "Отпусти, и дальше поедешь отсюда" if _on_paper(_at + _grip) else "Отпусти здесь, багги останется на месте"
		"pencil": text = "Правая кнопка стирает. Щёлкни мимо карты, чтобы положить карандаш"
		"": text = TOLD.get(_over, "")
	var a := 1.0
	if text == "" and _note > 0.0 and _open >= 1.0:
		text = "Двигай бумагу, колесо приближает. Всё, что лежит вокруг, можно взять"
		a = minf(_note, 1.0)
	if text == "":
		return
	# written on a strip of tape at the upper edge
	var wide := Shop.plain().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 44.0
	var r := Rect2(sheet.position.x + (sheet.size.x - wide) * 0.5, 12, wide, 32)
	c.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.22 * a))
	Shop.lay(c, "tape_sand", r, 4.0, Color(1, 1, 1, a))
	c.draw_string(Shop.plain(), r.position + Vector2(0, 22), text, HORIZONTAL_ALIGNMENT_CENTER, wide, 18, Color(INK, a))
