class_name CrawlerHud
extends Control
## The little that lies on the glass: a strip of tape with a word, the route sheet when it is
## taken from its clip, and an enamel plate with the keys. All from the parts of the workshop.

const KEYS := [["W  S", "газ, тормоз и задний ход"], ["A  D", "рычаги: левый, правый борт"], ["Shift", "полгаза"], ["Пробел", "оба тормоза"], ["G", "лебёдка: зацепить, отпустить"],
	["F", "стеклоочистители"], ["C", "камера: сзади, у гусеницы, кабина"], ["Мышь", "зажать и осмотреться, колесо ближе"], ["L", "путевой лист"], ["M", "коробка: сама или E и Q"],
	["O", "фары"], ["R", "выставить на твёрдое рядом"], ["V", "звук"], ["P", "картинка: качество, скорость"], ["Tab", "погода, время, пересесть в багги"], ["J", "сразу пересесть в багги"]]

var sheet: Texture2D
var help := false
var shown := 0.0              # 0 .. 1, the sheet comes up from below
var want_sheet := false
var _word := ""
var _left := 0.0
var _hint := 9.0 if OS.get_environment("DH_SHOT") == "" else 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func say(text: String, seconds := 2.4) -> void:
	_word = text
	_left = seconds
	_hint = 0.0


func update(dt: float) -> void:
	_left = maxf(_left - dt, 0.0)
	_hint = maxf(_hint - dt, 0.0)
	shown = move_toward(shown, 1.0 if want_sheet else 0.0, dt * 3.5)
	queue_redraw()


func _draw() -> void:
	var k := size.y / 800.0
	if shown > 0.0:
		var ease_ := smoothstep(0.0, 1.0, shown)
		var s := Vector2(560, 780) * 0.94 * k
		draw_set_transform(Vector2(size.x * 0.5, size.y * lerpf(1.6, 0.5, ease_)), lerpf(0.12, -0.018, ease_))
		draw_rect(Rect2(-s * 0.5 + Vector2(7, 11) * k, s), Color(0, 0, 0, 0.35))
		draw_texture_rect(sheet, Rect2(-s * 0.5, s), false)
		draw_set_transform(Vector2.ZERO)
	if help:
		_plate(k)
	var text := _word if _left > 0.0 else ("F1  клавиши          Tab  погода и время          L  путевой лист" if _hint > 0.0 and not help else "")
	if text != "":
		_tape(text, k, clampf((_left if _left > 0.0 else _hint) * 3.0, 0.0, 1.0))


func _tape(text: String, k: float, there: float) -> void:
	var font := Shop.bold()
	var px := int(23 * k)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var box := Rect2(size.x * 0.5 - wide * 0.5 - 26 * k, size.y - 74 * k, wide + 52 * k, 42 * k)
	draw_set_transform(Vector2(0, 0), -0.006)
	draw_rect(Rect2(box.position + Vector2(2, 4) * k, box.size), Color(0, 0, 0, 0.28 * there))
	Shop.lay(self, "tape_sand", box, 14.0 * k, Color(0.93, 0.88, 0.74, there))
	draw_string(font, Vector2(box.position.x + 26 * k, box.position.y + 29 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(Shop.INK, there))
	draw_set_transform(Vector2.ZERO)


func _plate(k: float) -> void:
	var line := 31.0 * k
	var s := Vector2(560 * k, line * KEYS.size() + 92 * k)
	var at := Vector2(34 * k, (size.y - s.y) * 0.5)
	draw_rect(Rect2(at + Vector2(5, 8) * k, s), Color(0, 0, 0, 0.35))
	draw_texture_rect(Shop.pic("enamel"), Rect2(at, s), true)
	draw_rect(Rect2(at + Vector2.ONE * 9 * k, s - Vector2.ONE * 18 * k), Color(Shop.BONE, 0.55), false, 1.6 * k)
	for c in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		draw_texture_rect(Shop.pic("screw"), Rect2(at + Vector2(18, 18) * k + (s - Vector2(52, 52) * k) * c, Vector2(16, 16) * k), false)
	Shop.cut(self, Shop.bold(), at + Vector2(48, 50) * k, "Гусеничный вездеход", int(27 * k))
	for i in KEYS.size():
		var y := at.y + 88 * k + i * line
		Shop.cut(self, Shop.bold(), Vector2(at.x + 48 * k, y), KEYS[i][0], int(19 * k), Color("ffcf6b"))
		Shop.cut(self, Shop.plain(), Vector2(at.x + 160 * k, y), KEYS[i][1], int(19 * k))
