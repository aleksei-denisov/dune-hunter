class_name Hud
extends Control
## The little that lies on the glass: a round map in the corner, a word when something
## changes, and for those who want it (H) what every wheel is doing. Speed, revs and gear
## stand in the world, see world_hud.gd, and on the dash, see gauges.gd.

const MAP := 176.0            # px, the round map

var sim: BuggySim
var telemetry := false
var small_map := true
var busy := false             # the paper map covers everything
var help := 0.0               # s the key list stays on screen
var distance := 0.0
var region := ""
var _region_show := 0.0
var _font := ThemeDB.fallback_font
var _hint := 10.0             # s the line for beginners stays
var _word := ""
var _word_show := 0.0
var _round := TextureRect.new()


func _init(car: BuggySim, map: Texture2D) -> void:
	sim = car
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_round.texture = map
	_round.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_round.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_round.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_round.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_round.offset_left = 26
	_round.offset_right = 26 + MAP
	_round.offset_top = -26 - MAP
	_round.offset_bottom = -26
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type canvas_item;\nvoid fragment() { vec2 p = vec2((UV.x - 0.5) * 0.655 + 0.5, UV.y * 0.873); vec4 c = texture(TEXTURE, p); float r = length(UV - 0.5) * 2.0; float w = fwidth(r); float a = 1.0 - smoothstep(1.0 - w * 1.5, 1.0, r); c.rgb = mix(c.rgb, vec3(0.93, 0.88, 0.78), smoothstep(0.965 - w, 0.965, r)); COLOR = vec4(c.rgb * (1.0 - 0.35 * smoothstep(0.6, 0.96, r)), a * mix(0.88, 0.95, smoothstep(0.9, 1.0, r))); }"
	_round.material = m
	_round.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_round)


var clean := false            # in the cabin the real gauges do the work
var dirty := false            # the visor needs a wipe


func enter(name_: String) -> void:
	if name_ != region:
		region = name_
		_region_show = 4.0


## A word about something that was switched.
func say(text: String) -> void:
	_word = text
	_word_show = 2.2


func update(dt: float) -> void:
	_region_show = maxf(_region_show - dt, 0.0)
	_hint = maxf(_hint - dt, 0.0)
	_word_show = maxf(_word_show - dt, 0.0)
	_round.visible = small_map and not clean and not busy
	help = maxf(help - dt, 0.0)
	queue_redraw()


func _text(at: Vector2, s: String, size_px := 16, c := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(_font, at, s, align, w, size_px, 5, Color(0, 0, 0, 0.55))
	draw_string(_font, at, s, align, w, size_px, c)


func _draw() -> void:
	if busy:
		return
	var w := size.x
	var h := size.y
	if _region_show > 0.0:
		var a := minf(_region_show, 1.0) * (1.0 - smoothstep(3.4, 4.0, _region_show))
		_text(Vector2(0, 92), region.to_upper(), 26, Color(1, 0.96, 0.88, a), HORIZONTAL_ALIGNMENT_CENTER, w)
	if sim.basis.y.y < 0.3 and sim.speed() < 2.0:
		_text(Vector2(0, h * 0.4), "R — поставить на колёса", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)
	if dirty:
		_text(Vector2(0, h - 60), "F — протереть визор", 20, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
	if _word_show > 0.0:
		_text(Vector2(0, h - 30), _word, 19, Color(1, 1, 1, minf(_word_show * 1.5, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, w)
	elif _hint > 0.0 and help <= 0.0:
		_text(Vector2(0, h - 30), "F1 — все клавиши     Tab — настройка багги     L — карта     C — камера", 17, Color(1, 1, 1, 0.9 * minf(_hint, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, w)
	if telemetry:
		_wheels(Vector2(w - 260, 24))
	if help > 0.0:
		_help(minf(help, 1.0))


## Four wheels from above: bar = suspension travel used, circle = load,
## arrow = tyre force. Colour goes from green (grip) to red (spinning, sliding).
func _wheels(at: Vector2) -> void:
	draw_rect(Rect2(at, Vector2(236, 216)), Color(0, 0, 0, 0.38))
	for i in 4:
		var c := at + Vector2(66 if i % 2 == 0 else 170, 58 if i < 2 else 154)
		var use := Vector2(sim.kappa[i] / sim.p.tire_kappa_peak, sim.alpha[i] / sim.p.tire_alpha_peak_front).length() / sim.peak[i]
		var col := Color("4bd06a").lerp(Color("ffcf3a"), smoothstep(0.5, 1.0, use)).lerp(Color("ff3b28"), smoothstep(1.0, 2.6, use))
		if not sim.grounded(i):
			col = Color(0.6, 0.75, 1.0, 0.7)
		draw_arc(c, clampf(sqrt(sim.fz[i]) * 0.38, 4.0, 40.0), 0, TAU, 28, col, 3.0)
		var turn := sim.steer if i < 2 else 0.0
		draw_line(c + Vector2(0, -13).rotated(turn), c + Vector2(0, 13).rotated(turn), Color.WHITE, 5.0)
		draw_line(c, c + Vector2(sim.fy_w[i], -sim.fx_w[i]).rotated(turn) * 0.012, col, 2.0)
		var bar := Rect2(c.x + (-54 if i % 2 == 0 else 46), c.y - 32, 8, 64)
		var comp := sim.compression(i)
		draw_rect(bar, Color(1, 1, 1, 0.18))
		draw_rect(Rect2(bar.position.x, bar.end.y - 64 * comp, 8, 64 * comp), Color("ff3b28") if comp > 0.9 else Color("6ab8ff"))
	# where the weight rests between the wheels now; the ring is its place at a standstill
	var sum := sim.fz[0] + sim.fz[1] + sim.fz[2] + sim.fz[3]
	var home := at + Vector2(118, 58 + 96 * (1.0 - sim.p.front_weight))
	draw_arc(home, 6, 0, TAU, 20, Color(1, 1, 1, 0.5), 1.5)
	if sum > 200.0:
		var side := (sim.fz[1] + sim.fz[3] - sim.fz[0] - sim.fz[2]) / sum
		draw_circle(at + Vector2(118 + 52 * side, 58 + 96 * (sim.fz[2] + sim.fz[3]) / sum), 5, Color("ffd24a"))
	var soft := (sim.soft[0] + sim.soft[1] + sim.soft[2] + sim.soft[3]) * 0.25
	var dug := maxf(sim.dig[2], sim.dig[3]) * 100.0
	_text(at + Vector2(10, 18), "зарылся %d см   %.1f g" % [roundi(dug), sim.accel.length() / 9.81], 13)
	_text(at + Vector2(10, 208), "%s, рыхлость %d%%" % [sim.surfaces[2].name, roundi(soft * 100)], 13)


func _help(a: float) -> void:
	var lines := ["W / S — газ / тормоз и задний ход", "A / D — руль", "Shift — полгаза", "Пробел — ручник", "R — поставить на колёса", "C — камера", "В кабине: зажать мышь — осмотреться,", "      F — протереть визор",
			"M — ручная коробка, E / Q — передачи", "Tab — настройка багги", "1 / 2 / 3 — блокировки: перед, центр, зад", "4 — полный привод, G — руль: реализм / помощник", "T — антипробуксовка, B — ABS", "H — датчики колёс, V — звук", "L — бумажная карта, щелчок ставит цель", "K — круглая карта в углу", "N — следующая местность", "Геймпад: RT / LT, левый стик, A — ручник,", "      Back — настройка, крестовина вниз — карта"]
	draw_rect(Rect2(20, 28, 440, lines.size() * 22 + 14), Color(0, 0, 0, 0.45 * a))
	for i in lines.size():
		_text(Vector2(32, 50 + i * 22), lines[i], 15, Color(1, 1, 1, a))
