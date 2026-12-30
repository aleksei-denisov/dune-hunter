class_name Windscreen
extends Node
## The mud on the two front windows, kept as a picture, and the wipers that smear it about.
## The left half of the picture is the driver's window. Two pictures take turns: one is read
## while the other is drawn.

const SIZE := Vector2i(1280, 400)
const SWEEP := 1.02            # rad to each side
const PERIOD := 1.35           # s there and back

var running := false
var angle := -SWEEP            # of the blades
var film := 0.0                # thin dirt, 0 .. 1
var _phase := 0.0
var _views: Array[SubViewport] = []
var _wipers: Array[ColorRect] = []
var _papers: Array[Node2D] = []
var _now := 0
var _new := []
var _rest := 0.0
var _wash := 0.0
var _dice := RandomNumberGenerator.new()


func _init(grain: Texture2D) -> void:
	_dice.seed = 21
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
		m.shader = load("res://scripts/crawler/pane_wipe.gdshader")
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


## Mud that arrives now: how much of a full screen, and how wet.
func hit(share: float, color: Color) -> void:
	_rest += share * 260.0
	film = minf(film + share * 0.8, 1.0)
	while _rest >= 1.0 and _new.size() < 200:
		_rest -= 1.0
		var big := _dice.randf()
		var c := color * _dice.randf_range(1.0, 1.7)
		c.a = _dice.randf_range(0.80, 1.0)
		var roll := _dice.randf()
		if roll < 0.40:
			_add(5, lerpf(16.0, 95.0, big * big), c)
		elif roll < 0.70:
			_add(2, lerpf(14.0, 70.0, big * big), c)
		elif roll < 0.85:
			_add(4, lerpf(20.0, 70.0, big), c)
		else:
			_add(0, lerpf(2.0, 7.0, big), c)


## Every frame. wet = rain or water on the glass, 0 .. 1.
func update(dt: float, wet: float) -> void:
	var before := angle
	if running or _phase > 0.0:
		_phase += dt / PERIOD
		if _phase >= 1.0:
			_phase = fmod(_phase, 1.0) if running else 0.0
		angle = -cos(_phase * TAU) * SWEEP
		film = maxf(film - dt * (0.10 + 0.5 * wet), 0.0)
	_wash += dt * wet
	var keep := 1.0
	if _wash > 0.12:
		keep = 1.0 - _wash * 0.10
		_wash = 0.0
		film *= keep
	if absf(angle - before) > 0.0005 or keep < 1.0:
		_now = 1 - _now
		var m := _wipers[_now].material as ShaderMaterial
		m.set_shader_parameter("from", before)
		m.set_shader_parameter("to", angle)
		m.set_shader_parameter("keep", keep)
		m.set_shader_parameter("wet", wet)
		_wipers[_now].show()
		_draw(SubViewport.CLEAR_MODE_ONCE)
	elif not _new.is_empty():
		_wipers[_now].hide()
		_draw(SubViewport.CLEAR_MODE_NEVER)


func _draw(clear: SubViewport.ClearMode) -> void:
	_papers[_now].queue_redraw()
	_views[_now].render_target_clear_mode = clear
	_views[_now].render_target_update_mode = SubViewport.UPDATE_ONCE


func _add(kind: int, r: float, c: Color) -> void:
	_new.append([kind, Vector2(_dice.randf(), pow(_dice.randf(), 0.7)) * Vector2(SIZE), r, _dice.randf() * TAU, c.linear_to_srgb()])


func _paint(paper: Node2D, which: int) -> void:
	if which != _now:
		return
	for s in _new:
		var a: Vector2 = Vector2.from_angle(s[3]) * float(s[2])
		var b: Vector2 = a.orthogonal()
		var at: Vector2 = s[1]
		var u := float(_dice.randi() % 64)
		var v := float(s[0])
		paper.draw_polygon(PackedVector2Array([at - a - b, at + a - b, at + a + b, at - a + b]), PackedColorArray([s[4]]),
				PackedVector2Array([Vector2(u + 0.002, v + 0.002), Vector2(u + 0.998, v + 0.002), Vector2(u + 0.998, v + 0.998), Vector2(u + 0.002, v + 0.998)]))
	_new.clear()
