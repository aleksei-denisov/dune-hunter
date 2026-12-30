class_name Hud
extends Control
## Speed, gear and revs, plus a live view of what every wheel is doing.

const LOCKS := {"open": "открытый", "lsd": "LSD", "torsen": "торсен", "viscous": "вязкостная", "locked": "жёсткая"}

var sim: BuggySim
var telemetry := true
var help := 12.0              # s the key list stays on screen
var distance := 0.0
var best_air := 0.0
var camera_name := ""
var region := ""
var _region_show := 0.0
var _font := ThemeDB.fallback_font
var _air := 0.0
var _air_show := 0.0


func _init(car: BuggySim) -> void:
	sim = car
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


var clean := false            # in the cabin the real gauges do the work
var dirty := false            # the visor needs a wipe


func enter(name_: String) -> void:
	if name_ != region:
		region = name_
		_region_show = 4.0


func update(dt: float) -> void:
	_region_show = maxf(_region_show - dt, 0.0)
	help = maxf(help - dt, 0.0)
	if sim.air_time > 0.25:
		_air = sim.air_time
		_air_show = 2.0
		best_air = maxf(best_air, _air)
	else:
		_air_show = maxf(_air_show - dt, 0.0)
	queue_redraw()


func _text(at: Vector2, s: String, size_px := 16, c := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(_font, at, s, align, w, size_px, 5, Color(0, 0, 0, 0.55))
	draw_string(_font, at, s, align, w, size_px, c)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if not clean:
		_instruments(w, h)
	_messages(w, h)


func _instruments(w: float, h: float) -> void:
	# speed, gear, revs
	_text(Vector2(w - 250, h - 62), "%d" % roundi(absf(sim.vx) * 3.6), 64, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 130)
	_text(Vector2(w - 112, h - 62), "км/ч", 18)
	_text(Vector2(w - 60, h - 62), sim.gear_label(), 44, Color("ffd24a"))
	var rev := clampf(sim.rpm / sim.p.redline, 0.0, 1.0)
	draw_rect(Rect2(w - 250, h - 46, 222, 14), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(w - 250, h - 46, 222 * rev, 14), Color("ff4a30") if rev > 0.92 else Color("ffd24a"))
	if sim.p.boost_bar > 0.0:
		_text(Vector2(w - 330, h - 52), "%.1f бар" % sim.boost, 14, Color("8fd0ff"), HORIZONTAL_ALIGNMENT_LEFT)
	_diffs(Vector2(w - 330, h - 172))
	_steering(Vector2(w * 0.5, h - 30))
	var flags := "%s   TC %s   ABS %s   %s" % [sim.p.drivetrain, "вкл" if sim.tc else "выкл", "вкл" if sim.abs_on else "выкл", "РУЧНАЯ" if sim.manual_gears else "АВТОМАТ"]
	_text(Vector2(w - 330, h - 14), flags, 14, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_RIGHT, 302)


func _messages(w: float, h: float) -> void:
	if _region_show > 0.0:
		_text(Vector2(0, 160), region, 30, Color(1, 1, 1, minf(_region_show, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, w)
	if _air_show > 0.0:
		_text(Vector2(0, 110), "ПРЫЖОК %.1f с" % _air, 34, Color(1, 0.9, 0.5, minf(_air_show, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, w)
	if sim.basis.y.y < 0.3 and sim.speed() < 2.0:
		_text(Vector2(0, h * 0.4), "R — поставить на колёса", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)
	if dirty:
		_text(Vector2(0, h - 60), "F — протереть визор", 20, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
	_text(Vector2(20, 30), "Проехали %.2f км   Лучший прыжок %.1f с   Камера: %s   F1 — управление" % [distance / 1000.0, best_air, camera_name], 15)
	if telemetry and not clean:
		_wheels(Vector2(24, h - 236))
	if help > 0.0:
		_help(minf(help, 1.0))


## Lock state of the three differentials: lit = working, hollow = switched off.
func _diffs(at: Vector2) -> void:
	var p := sim.p
	var df := p.drive_front_share()
	var rows := [["1 перед", p.front_diff, df > 0.0], ["2 центр", p.center_diff, df > 0.0 and df < 1.0], ["3 зад", p.rear_diff, df < 1.0]]
	for i in 3:
		var kind: String = rows[i][1]
		var used: bool = rows[i][2]
		var on: bool = sim.diff_on[i] and used and kind != "open"
		var c := at + Vector2(12 + i * 104, 0)
		var col := Color("ff9a2a") if on else Color(1, 1, 1, 0.45)
		if on:
			draw_circle(c, 7, col)
		else:
			draw_arc(c, 6, 0, TAU, 20, col, 2.0)
		_text(c + Vector2(13, 5), rows[i][0], 14, Color(1, 1, 1, 0.95 if used else 0.45))
		var word: String = "нет привода" if not used else (LOCKS[kind] if sim.diff_on[i] or kind == "open" else "выкл")
		_text(c + Vector2(-6, 25), word, 13, col)


## Where the front wheels point; the mark shows full lock.
func _steering(c: Vector2) -> void:
	var a := sim.steer / sim.p.max_steer
	draw_rect(Rect2(c.x - 100, c.y - 4, 200, 8), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(c.x + minf(a, 0) * 100, c.y - 4, absf(a) * 100, 8), Color("ffd24a"))
	draw_rect(Rect2(c.x - 1, c.y - 8, 2, 16), Color.WHITE)
	_text(c + Vector2(-100, -14), "руль %d°  %s" % [roundi(rad_to_deg(sim.steer)), "реализм" if sim.p.real_steering else "помощник"], 13, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 200)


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
	var lines := ["W / S — газ / тормоз и задний ход", "A / D — руль", "Shift — полгаза", "Пробел — ручник", "R — поставить на колёса", "C — камера", "В кабине: зажать мышь — осмотреться,", "      F — протереть визор, H — все датчики",
			"M — ручная коробка, E / Q — передачи", "Tab — настройка багги", "1 / 2 / 3 — блокировки: перед, центр, зад", "4 — полный привод, G — руль: реализм / помощник", "T — антипробуксовка, B — ABS", "H — датчики колёс, V — звук", "L — карта: ближняя, дальняя, выкл", "N — следующая местность", "Геймпад: RT / LT, левый стик, A — ручник"]
	draw_rect(Rect2(20, 48, 440, lines.size() * 22 + 14), Color(0, 0, 0, 0.45 * a))
	for i in lines.size():
		_text(Vector2(32, 70 + i * 22), lines[i], 15, Color(1, 1, 1, a))
