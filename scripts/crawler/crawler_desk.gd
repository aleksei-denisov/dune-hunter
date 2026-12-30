class_name CrawlerDesk
extends Control
## The enamel board behind Tab: time of day, weather, lamps, picture, and the way back to the
## buggy. Built of the same parts as the setup of the buggy.

signal sky(hour: float, kind: int, lamps: int)
signal pictured(kind: int)
signal asked(what: String)

const WIDE := 640.0
const HIGH := 640.0
var look: Look
var _board := Control.new()
var _dial := SkyDial.new()
var _kind: Shop.Selector
var _lamps: Shop.Selector
var _fine: Shop.Selector
var _clicks := Shop.Clicks.new()


func _init(light: Look) -> void:
	look = light
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Shop.theme()
	hide()
	add_child(_clicks)
	add_child(_board)
	_board.size = Vector2(WIDE, HIGH)
	_board.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_board.draw.connect(_paint)
	_put(_dial, 92, 180)
	_dial.moved.connect(func(at: float):
		_clicks.hit(0)
		sky.emit(at, look.weather, Look.lamps))
	_kind = _pick(Look.WEATHER, 316, func(i: int): sky.emit(look.hour, i, Look.lamps))
	_lamps = _pick(Look.LAMPS, 398, func(i: int): sky.emit(look.hour, look.weather, i))
	_fine = _pick(Look.NAMES, 480, func(i: int): pictured.emit(i))
	var x := 40.0
	for b in [["Заровнять колеи", "clear", "Button", 178.0], ["Начать заново", "again", "Button", 160.0], ["Пересесть в багги", "buggy", "RedKey", 212.0]]:
		var key := Button.new()
		key.text = b[0]
		key.theme_type_variation = b[2] if b[2] != "Button" else ""
		key.focus_mode = Control.FOCUS_NONE
		key.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		key.position = Vector2(x, 566)
		key.size = Vector2(b[3], 40)
		key.pressed.connect(func():
			_clicks.hit(1)
			asked.emit(b[1]))
		_board.add_child(key)
		x += b[3] + 10.0


func _put(c: Control, y: float, tall: float) -> void:
	c.position = Vector2(40, y)
	c.size = Vector2(WIDE - 80, tall)
	_board.add_child(c)


func _pick(names: Array, y: float, chosen: Callable) -> Shop.Selector:
	var s := Shop.Selector.new(names)
	_put(s, y, 46)
	s.chosen.connect(func(i: int):
		_clicks.hit(1)
		chosen.call(i)
		refresh())
	return s


func refresh() -> void:
	_dial.show_it(look.hour, look.weather)
	_kind.pick(look.weather)
	_lamps.pick(Look.lamps)
	_fine.pick(look.mode)
	_board.queue_redraw()


func _process(_dt: float) -> void:
	if visible:
		var k := size.y / 760.0
		_board.scale = Vector2.ONE * k
		_board.position = (size - Vector2(WIDE, HIGH) * k) * 0.5


func glove() -> String:
	return "point"


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.03, 0.42))


func _paint() -> void:
	var b := _board
	b.draw_rect(Rect2(8, 12, WIDE, HIGH), Color(0, 0, 0, 0.35))
	b.draw_texture_rect(Shop.pic("enamel"), Rect2(0, 0, WIDE, HIGH), true)
	b.draw_rect(Rect2(10, 10, WIDE - 20, HIGH - 20), Color(Shop.BONE, 0.55), false, 1.6)
	for c in [Vector2(20, 20), Vector2(WIDE - 36, 20), Vector2(20, HIGH - 36), Vector2(WIDE - 36, HIGH - 36)]:
		b.draw_texture_rect(Shop.pic("screw"), Rect2(c, Vector2(16, 16)), false)
	Shop.cut(b, Shop.bold(), Vector2(48, 54), "Зимник", 30)
	Shop.cut(b, Shop.plain(), Vector2(160, 54), "погода, время и машина", 18, Shop.FADED)
	Shop.cut(b, Shop.plain(), Vector2(48, 84), "Время суток: " + Look.clock(look.hour), 17)
	Shop.cut(b, Shop.plain(), Vector2(48, 306), "Погода", 17)
	Shop.cut(b, Shop.plain(), Vector2(48, 388), "Фары и прожектор", 17)
	Shop.cut(b, Shop.plain(), Vector2(48, 470), "Картинка", 17)
