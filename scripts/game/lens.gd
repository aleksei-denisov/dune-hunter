class_name Lens
extends Node
## The glass of the goggles with everything that has landed on it, kept as a picture. Dirt is
## painted on as it arrives, and the glove does not take it off: it drags it along. So the
## first wipe smears, and only after a few of them the glass is clear.
##
## There are two pictures: a wipe reads the one and draws the other.
## How much there is of it says the driver (goggles, clods); this only shows it.

const SIZE := Vector2i(1280, 720)
const SPLATS := 260           # most at a time

enum {GRAIN, LUMP, SPLASH, SCRATCH, SPRAY, SLAP}

var _views: Array[SubViewport] = []
var _wipers: Array[ColorRect] = []
var _papers: Array[Node2D] = []
var _now := 0                 # the picture that is seen
var _new := []                # [kind, middle in px, half size in px, angle, colour]
var _film := 0.0              # what is on the picture already
var _lumps := 0.0
var _cake := 0.0
var _rest_cake := 0.0
var _rest := 0.0              # of a grain, for the next time
var _rest_lumps := 0.0
var _front := 2.0             # 0 .. 1, the glove has come from the right edge to here
var _strokes := 0
var _wash := 0.0
var _wet := 0.0               # how wet the glass is
var _dice := RandomNumberGenerator.new()


func _init(grain: Texture2D) -> void:
	_dice.seed = 11
	for i in 2:
		var view := SubViewport.new()
		view.size = SIZE
		view.disable_3d = true
		view.transparent_bg = true
		view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(view)
		_views.append(view)
		var wiper := ColorRect.new()
		wiper.size = SIZE
		wiper.visible = false
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/game/lens_wipe.gdshader")
		m.set_shader_parameter("grain", grain)
		wiper.material = m
		view.add_child(wiper)
		_wipers.append(wiper)
		var paper := Node2D.new()
		m = ShaderMaterial.new()
		m.shader = load("res://scripts/game/lens_dirt.gdshader")
		m.set_shader_parameter("grain", grain)
		paper.material = m
		paper.draw.connect(func(): _paint(paper, i))
		view.add_child(paper)
		_papers.append(paper)
	for i in 2:
		(_wipers[i].material as ShaderMaterial).set_shader_parameter("was", _views[1 - i].get_texture())


func picture() -> Texture2D:
	return _views[_now].get_texture()


## Every frame. front = how far the glove has cleaned (2 = it is not there), quick = 0 crawling
## and digging .. 1 at speed, rain and water = 0 .. 1.
func update(dt: float, film: float, lumps: float, front: float, quick: float, color: Color, rain: float, water := 0.0, cake := 0.0, mud := Color.BLACK) -> void:
	var more := clampf(film - _film, 0.0, 1.0)
	var more_lumps := clampf(lumps - _lumps, 0.0, 1.0)
	_film = film
	_lumps = lumps
	_rest += more * lerpf(900.0, 2600.0, quick)
	_rest_lumps += more_lumps * lerpf(120.0, 220.0, quick)
	_rest_cake += clampf(cake - _cake, 0.0, 1.0) * 430.0
	_cake = cake
	while _rest_cake >= 1.0 and _new.size() < SPLATS:
		_rest_cake -= 1.0
		var big := _dice.randf()
		_add(SLAP if big > 0.35 else SPLASH, lerpf(28.0, 150.0, big * big), _mud(mud))
	while _rest >= 1.0 and _new.size() < SPLATS:
		_rest -= 1.0
		_fine(quick, color)
	while _rest_lumps >= 1.0 and _new.size() < SPLATS:
		_rest_lumps -= 1.0
		_coarse(quick, color)
	_wet = clampf(maxf(rain * 0.75, water * 1.5), 0.0, 1.0)
	if front < 1.5:
		if _front > 1.5:
			_strokes += 1
			_front = 1.12
		if front < _front - 0.004:
			_turn_over(_front, front, 1.0)
			_front = front
			return
	else:
		_front = 2.0
		_wash += dt * (rain * 0.5 + water * 3.0)
		if _wash > 0.8:               # water takes some of it down
			_wash = 0.0
			_turn_over(-1.0, -1.0, 0.985)
			return
	if not _new.is_empty():
		_wipers[_now].hide()
		_draw(SubViewport.CLEAR_MODE_NEVER)


## Washed: nothing is left on the glass.
func clean() -> void:
	_new.clear()
	_rest = 0.0
	_rest_lumps = 0.0
	_rest_cake = 0.0
	_film = 0.0
	_lumps = 0.0
	_cake = 0.0
	for i in 2:
		_wipers[i].hide()
		_views[i].render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
		_views[i].render_target_update_mode = SubViewport.UPDATE_ONCE


## The other picture takes over what is on this one, wiped between `from` and `to`.
func _turn_over(from: float, to: float, keep: float) -> void:
	_now = 1 - _now
	var m := _wipers[_now].material as ShaderMaterial
	m.set_shader_parameter("from", from)
	m.set_shader_parameter("to", to)
	m.set_shader_parameter("stroke", float(_strokes % 17))
	m.set_shader_parameter("keep", keep)
	m.set_shader_parameter("wet", _wet)
	_wipers[_now].show()
	_draw(SubViewport.CLEAR_MODE_ONCE)


func _draw(clear: SubViewport.ClearMode) -> void:
	_papers[_now].queue_redraw()
	_views[_now].render_target_clear_mode = clear
	_views[_now].render_target_update_mode = SubViewport.UPDATE_ONCE


func _somewhere() -> Vector2:
	# more from below and towards the edges, where nothing shields the glass
	var p := Vector2(_dice.randf(), pow(_dice.randf(), 0.8))
	if _dice.randf() < 0.35:
		p.x = 0.5 + (p.x - 0.5) * 0.4 + signf(p.x - 0.5) * 0.3
	return p * Vector2(SIZE)


func _shade(color: Color, thick: float) -> Color:
	var c := color.lightened(_dice.randf() * 0.12) if _dice.randf() < 0.5 else color.darkened(_dice.randf() * 0.35)
	c.a = thick
	return c


## Mud keeps its colour, only lighter and darker: white in it would make it grey.
func _mud(color: Color) -> Color:
	var c := color * (_dice.randf_range(1.15, 1.65) if color.g < 0.45 else _dice.randf_range(0.62, 0.72))       # snow is bright already
	c.a = _dice.randf_range(0.92, 1.0)
	return c.clamp()


## Dust and grit: at speed as fine as powder, slowly thrown sand comes in grains.
func _fine(quick: float, color: Color) -> void:
	var roll := _dice.randf()
	if roll < 0.10:
		_add(SPRAY, _dice.randf_range(26, 80), _shade(color, _dice.randf_range(0.25, 0.6)))
	elif roll < 0.16:
		_add(SCRATCH, _dice.randf_range(8, 30), _shade(color, _dice.randf_range(0.2, 0.5)))
	else:
		_add(GRAIN, lerpf(_dice.randf_range(2.5, 9.0), _dice.randf_range(1.4, 4.2), quick), _shade(color, _dice.randf_range(0.35, 0.85)))


## Earth: slowly digging wheels throw lumps, at speed only crumbs of them arrive.
func _coarse(quick: float, color: Color) -> void:
	var big := pow(_dice.randf(), 2.2)
	var r := lerpf(lerpf(13.0, 74.0, big), lerpf(5.0, 20.0, big), quick)
	var c := _shade(color.darkened(0.25), _dice.randf_range(0.75, 0.97))
	_add(SPLASH if _dice.randf() < 0.45 else LUMP, r, c)
	if r > 24.0:                       # it bursts: crumbs around it
		var at: Vector2 = _new[-1][1]
		for i in _dice.randi_range(3, 7):
			_add(GRAIN, _dice.randf_range(2.0, r * 0.16), _shade(color.darkened(0.2), 0.85))
			_new[-1][1] = at + Vector2.from_angle(_dice.randf() * TAU) * r * _dice.randf_range(0.9, 2.2)


func _add(kind: int, r: float, c: Color) -> void:
	_new.append([kind, _somewhere(), r, _dice.randf() * TAU, c])


func _paint(paper: Node2D, which: int) -> void:
	if which != _now:
		return
	for s in _new:
		var r: float = s[2]
		var a := Vector2.from_angle(s[3]) * r
		var b := a.orthogonal() * (1.0 if s[0] != SCRATCH else 0.16)
		var at: Vector2 = s[1]
		var u := float(_dice.randi() % 64)
		var v := float(s[0])
		paper.draw_polygon(PackedVector2Array([at - a - b, at + a - b, at + a + b, at - a + b]), PackedColorArray([s[4]]),
				PackedVector2Array([Vector2(u + 0.002, v + 0.002), Vector2(u + 0.998, v + 0.002), Vector2(u + 0.998, v + 0.998), Vector2(u + 0.002, v + 0.998)]))
	_new.clear()
