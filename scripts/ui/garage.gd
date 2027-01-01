class_name Garage
extends Control
## The setup screen. The game waits; on the right the buggy drives a test over and over, so
## every change can be seen at once, next to a blue shadow with the setup from before. Below
## the same is said in figures, worked out in the background.
## Mouse, arrow keys or gamepad.
## It looks like a machine tool: hammered enamel, steel rules, counters that roll, a recorder
## that writes on paper. The parts are in shop.gd.

signal edited

# key, label, min, max, step, unit, factor for display, hint
const SUSPENSION := [
	["Высота и ход"],
	["clearance", "Клиренс", 0.20, 0.65, 0.01, "см", 100.0, "Высота днища над песком. Выше: легче через гребни, но сильнее крены и проще перевернуться."],
	["travel_front", "Ход подвески, перед", 0.20, 0.90, 0.01, "см", 100.0, "Больше ход: мягче приземления."],
	["travel_rear", "Ход подвески, зад", 0.20, 0.90, 0.01, "см", 100.0, "Больше ход: мягче приземления."],
	["Пружины"],
	["spring_front", "Жёсткость, перед", 4000, 35000, 200, "Н/мм", 0.001, "Мягче: лучше держит неровности. Жёстче: меньше кренов и клевков."],
	["spring_rear", "Жёсткость, зад", 4000, 35000, 200, "Н/мм", 0.001, "Мягче: лучше держит неровности. Жёстче: меньше кренов и клевков."],
	["Амортизаторы"],
	["damper_bump_front", "Сжатие, перед", 200, 6000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вверх."],
	["damper_bump_rear", "Сжатие, зад", 200, 6000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вверх."],
	["damper_rebound_front", "Отбой, перед", 300, 9000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вниз. Мало: багги подпрыгивает после удара."],
	["damper_rebound_rear", "Отбой, зад", 300, 9000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вниз. Мало: багги подпрыгивает после удара."],
	["bypass_gain", "Жёстче в конце хода", 1.0, 5.0, 0.1, "раз", 1.0, "Во сколько раз сжатие жёстче у самого пробоя, как в байпасных амортизаторах."],
	["bump_stop_stiffness", "Отбойник", 20000, 200000, 5000, "Н/мм", 0.001, "Последняя защита от пробоя подвески."],
	["Вес"],
	["mass", "Масса", 450, 2200, 10, "кг", 1.0, "С водителем и топливом. Тяжелее: ленивее разгон, повороты и вращение в прыжке, сильнее удары."],
	["front_weight", "Вес на перед", 0.30, 0.60, 0.01, "%", 100.0, "Меньше: лучше тяга сзади, но в прыжке легче задирает нос."],
	["cg_above_floor", "Центр тяжести", 0.08, 0.50, 0.01, "см", 100.0, "Высота над днищем. Выше: сильнее крены и клевки, проще перевернуться."],
	["loose_mass", "Подвижный груз", 0, 300, 10, "кг", 1.0, "Водитель, топливо, мотор на подушках: смещаются в поворотах и прыжках и уводят центр тяжести за собой."],
	["Стабилизаторы"],
	["anti_roll_front", "Передний", 0, 20000, 250, "Н/мм", 0.001, "Жёстче перед: меньше крен, больше снос."],
	["anti_roll_rear", "Задний", 0, 20000, 250, "Н/мм", 0.001, "Жёстче зад: меньше крен, легче сорвать корму."],
]
const ENGINE := [
	["Мотор"],
	["max_power_hp", "Мощность", 60, 700, 2, "л.с.", 1.0, "Без турбины. Больше, чем позволяет момент на высоких оборотах, мотор не выдаст: смотри график."],
	["max_torque", "Крутящий момент", 80, 800, 5, "Н·м", 1.0, "Без турбины."],
	["torque_rpm", "Обороты момента", 2000, 7500, 100, "об/мин", 1.0, "Где момент наибольший. Ниже: тянет с низов, выше: любит крутиться."],
	["redline", "Отсечка", 4500, 10000, 100, "об/мин", 1.0, "Выше этих оборотов зажигание отключается."],
	["engine_brake", "Торможение двигателем", 0, 150, 5, "Н·м", 1.0, "На отсечке с отпущенным газом."],
	["engine_inertia", "Маховик", 0.04, 0.40, 0.01, "кг·м²", 1.0, "Легче: мотор быстрее набирает и теряет обороты."],
	["Турбина"],
	["boost_bar", "Наддув", 0.0, 2.0, 0.05, "бар", 1.0, "0: атмосферный мотор без турбины."],
	["boost_spool", "Начинает дуть с", 1500, 6000, 100, "об/мин", 1.0, "Полный наддув на 1500 об/мин выше. Большая турбина раскручивается позже."],
	["boost_lag", "Турбояма", 0.05, 1.5, 0.05, "с", 1.0, "Задержка наддува после нажатия на газ."],
]
const DRIVE := [
	["shift_time", "Время переключения", 0.03, 0.60, 0.01, "с", 1.0, ""],
	["awd_front_split", "Момент на перед", 0.10, 0.70, 0.05, "%", 100.0, "Как делит межосевой дифференциал при полном приводе."],
	["Настройка блокировок"],
	["lsd_preload", "LSD: преднатяг", 0, 400, 10, "Н·м", 1.0, "Блокирует всегда, даже без газа и с колесом в воздухе."],
	["lsd_power", "LSD: под газом", 0.0, 1.0, 0.05, "%", 100.0, "Доля момента, которая идёт на блокировку при разгоне."],
	["lsd_coast", "LSD: при сбросе", 0.0, 1.0, 0.05, "%", 100.0, "То же при сбросе газа. Больше: устойчивее, но хуже заходит в поворот."],
	["torsen_bias", "Торсен: перераспределение", 1.5, 6.0, 0.1, "раз", 1.0, "Во сколько раз больше момента получит колесо с лучшим сцеплением. С колесом в воздухе почти не помогает."],
	["viscous_rate", "Вискомуфта: жёсткость", 5, 200, 5, "Н·м·с", 1.0, "Чем больше разница скоростей, тем сильнее блокирует."],
]
const STEERING := [
	["max_steer", "Выворот колёс", 0.35, 0.96, 0.017453, "°", 57.29578, "Больше выворот: глубже угол в дрифте."],
	["hand_speed", "Скорость рук", 0.6, 4.0, 0.1, "рад/с", 1.0, "Как быстро клавиши выкручивают руль."],
	["caster_trail", "Кастор: возврат руля", 0.0, 0.12, 0.005, "мм", 1000.0, "Больше: руль сильнее возвращается и быстрее контррулит в заносе."],
	["Шины"],
	["tire_mu_front", "Сцепление, перед", 0.4, 1.3, 0.02, "", 1.0, "Больше сзади: багги устойчивее. Больше спереди: охотнее уходит в занос. Выше 0.85 прибавка идёт в основном в тягу, а не вбок."],
	["tire_mu_rear", "Сцепление, зад", 0.4, 1.3, 0.02, "", 1.0, "Больше сзади: багги устойчивее. Больше спереди: охотнее уходит в занос. Выше 0.85 прибавка идёт в основном в тягу, а не вбок."],
	["Тормоза"],
	["brake_force", "Усилие", 3000, 16000, 250, "кН", 0.001, ""],
	["brake_bias_front", "Доля на перед", 0.30, 0.80, 0.01, "%", 100.0, ""],
]
const DIFFS := {"open": "Открытый", "lsd": "LSD", "torsen": "Торсен", "viscous": "Виско", "locked": "Жёсткая"}
const DRIVES := {"RWD": "Задний", "AWD": "Полный", "FWD": "Передний"}
const MORE := ["drivetrain", "front_diff", "center_diff", "rear_diff", "gears", "real_steering"]
const TESTS := {"bumps": "Кочки", "jump": "Прыжок", "turn": "Поворот", "start": "Разгон", "stop": "Торможение"}
const CHART := {"bumps": "Ход задней подвески, %", "jump": "Ход задней подвески, %", "turn": "Крен, °", "start": "Скорость, км/ч", "stop": "Скорость, км/ч"}
# the test that shows a setting best; what is missing here: see _test_for
const SHOWS := {"clearance": "jump", "travel_front": "jump", "travel_rear": "jump", "bypass_gain": "jump", "bump_stop_stiffness": "jump",
	"front_weight": "turn", "cg_above_floor": "turn", "loose_mass": "turn", "anti_roll_front": "turn", "anti_roll_rear": "turn", "mass": "start",
	"engine_brake": "stop", "brake_force": "stop", "brake_bias_front": "stop", "lsd_coast": "turn"}
const STRENGTH := [            # of what can break, 100 % = Damage.MADE
	["shafts", "Полуоси", "100% держат 10 000 Нм на колесо. Блокировки, цепкие шины и турбина нагружают их сильнее всего."],
	["box", "Сцепление и коробка", "Как долго терпят пробуксовку и приземления под газом."],
	["arms", "Рычаги, тяги и ступицы", "Какой удар в колесо они выдержат и не погнутся."],
	["springs", "Пружины и амортизаторы", "Какой пробой подвески они переживут."],
	["tyres", "Шины", "Насколько труднее пробить их камнем."],
	["engine", "Мотор", "Как долго терпит перегрев, пыль и работу без масла. Ремень и турбина тоже."],
	["frame", "Рама и навеска", "Вмятины, фары, бампер, картер и визор."],
]
const PANEL := 500.0          # width of the left side
const LOW := 292.0            # height of the paper with the figures and of the keys below it
const HEAD := 66.0            # height of the strip above the picture

var sim: BuggySim
var store: SetupStore
var proving: Proving
var picture: Look
var window_is := func(_what: String) -> int: return 0      # "counter" or "full": 0 or 1
var before: BuggyParams       # what is compared with
var figures := {}             # of the setup now
var figures_was := {}
var _refresh: Array[Callable] = []
var _gear_rows: Array = []
var _gear_title: Label
var _graph: Control
var _speeds: Control
var _table_view: Control
var _chart: Control
var _hint: Label
var _paper: Control
var _verdict: Label
var _tabs: TabContainer
var _lines := []              # per tab: rows that can be picked, {node, step, hint, key}
var _picked: Dictionary = {}
var _slots: Array[Button] = []
var _tests: Shop.Selector
var _pages: Shop.Selector
var _clicks := Shop.Clicks.new()
var _tags := {}               # name of a ready-made setup -> its tag
var _back: Button
var _pinned := ""             # the player's choice of a test, "" = the one that fits
var _jobs := []               # runs being worked out now
var _todo := []               # [kind, params, "now" / "was" / "both"]
var _serial := 0              # changes with every setting
var _era := 0                 # changes with every new comparison
var _known := {}              # runs of the setup before that are done
var _ask := 0.0               # s until the figures are worked out again
var _drag := false
var _busy := false
var _dirty := 0.0
var hose: Hose
var spanner: Spanner
var sheet: Inspection
var _hour := -1.0             # the time chosen on the sky dial, not shown yet
var _hour_wait := 0.0


## Range of every slider: key -> [min, max].
static func limits() -> Dictionary:
	var out := {}
	for table in [SUSPENSION, ENGINE, DRIVE, STEERING]:
		for row in table:
			if row.size() > 1:
				out[row[0]] = [float(row[2]), float(row[3])]
	return out


static func keys() -> Array:
	var out := MORE.duplicate()
	out.append_array(["final_drive", "reverse_ratio"])
	for table in [SUSPENSION, ENGINE, DRIVE, STEERING]:
		for row in table:
			if row.size() > 1:
				out.append(row[0])
	return out


func _init(car: BuggySim, setups: SetupStore) -> void:
	sim = car
	store = setups
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Shop.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	hide()


func _ready() -> void:
	add_child(_clicks)
	resized.connect(queue_redraw)
	var left := MarginContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = PANEL
	for side in [["left", 26], ["right", 20], ["top", 18], ["bottom", 14]]:
		left.add_theme_constant_override("margin_" + side[0], side[1])
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(left)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	left.add_child(column)
	_top(column)
	_pages = Shop.Selector.new(["Подвеска", "Мотор", "Привод", "Руль", "Погода", "Ремонт", "Графика"], 48.0)
	_pages.above = true
	_pages.letters = 16
	_pages.chosen.connect(func(i: int): _tabs.current_tab = i)
	column.add_child(_pages)
	_tabs = TabContainer.new()
	_tabs.tabs_visible = false
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	_table(_page("Подвеска"), SUSPENSION)
	var engine := _page("Двигатель")
	_graph = _canvas(engine, 196, _draw_engine)
	_table(engine, ENGINE)
	_transmission(_page("Трансмиссия"))
	var wheel := _page("Руль и шины")
	_choice(wheel, "Руль", {true: "Реализм", false: "С помощником"}, func(): return sim.p.real_steering, func(v): sim.p.real_steering = v,
			"Реализм: руль крутится как угодно на любой скорости и сам контррулит в заносе. С помощником: игра не даёт повернуть сильнее, чем держат шины.")
	_table(wheel, STEERING)
	_outside(_page("Погода"))
	_repairs(_page("Ремонт"))
	_graphics(_page("Графика"))
	_tabs.tab_changed.connect(func(i: int):
		_pages.pick(i)
		_clicks.hit(1)
		_pick({}))
	_pages.pick(0)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 64
	_hint.add_theme_color_override("font_color", Shop.FADED)
	_hint.add_theme_font_size_override("font_size", 16)
	column.add_child(_hint)
	_say("")
	_right()
	refresh()


# --- opening and closing --------------------------------------------------------

func open(view: BuggyView) -> void:
	before = Bench.copy(sim.p)
	_forget()
	show()
	proving.open(view, null)
	_measure()
	refresh()


func shut(camera: Camera3D) -> void:
	hide()
	proving.close(camera)
	_todo.clear()
	_picked = {}


func is_changed() -> bool:
	for k in store.factory:
		if sim.p.get(k) != before.get(k):
			return true
	return false


# --- layout -------------------------------------------------------------------

## The enamel frame around the picture, with a shadow on what lies behind it.
func _draw() -> void:
	var t := Shop.pic("enamel")
	var w := size.x
	var h := size.y
	for b in [Rect2(0, 0, PANEL, h), Rect2(PANEL, 0, w - PANEL, HEAD), Rect2(PANEL, h - LOW, w - PANEL, LOW)]:
		draw_texture_rect_region(t, b, Rect2(b.position * 2.0, b.size * 2.0))
	# light falls from the upper left
	for b in [Rect2(0, 0, PANEL, HEAD), Rect2(0, HEAD, PANEL, h - LOW - HEAD), Rect2(0, h - LOW, PANEL, LOW), Rect2(PANEL, 0, w - PANEL, HEAD), Rect2(PANEL, h - LOW, w - PANEL, LOW)]:
		var corners := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)])
		var shade := PackedColorArray()
		for q in corners:
			shade.append(Color(0, 0.035, 0.035, 0.02 + 0.16 * q.x / w + 0.24 * q.y / h))
		draw_polygon(corners, shade)
	var hole := Rect2(PANEL, HEAD, w - PANEL - 14, h - LOW - HEAD)
	draw_texture_rect_region(t, Rect2(w - 14, HEAD, 14, hole.size.y), Rect2((w - 14) * 2, HEAD * 2, 28, hole.size.y * 2))
	for i in 14:
		var a := 0.40 * pow(1.0 - i / 14.0, 2.0)
		draw_rect(Rect2(hole.position.x, hole.position.y + i, hole.size.x, 1), Color(0, 0, 0, a))
		draw_rect(Rect2(hole.position.x + i, hole.position.y, 1, hole.size.y), Color(0, 0, 0, a * 0.8))
	# the edge of the sheet catches the light below and on the right
	draw_rect(hole.grow(1.0), Color("20332f"), false, 2.0)
	draw_line(Vector2(hole.position.x, hole.end.y + 2), Vector2(hole.end.x, hole.end.y + 2), Color(1, 1, 0.92, 0.38), 1.5)
	draw_line(Vector2(hole.end.x + 2, hole.position.y), Vector2(hole.end.x + 2, hole.end.y), Color(1, 1, 0.92, 0.30), 1.5)
	for q in [Vector2(12, 12), Vector2(12, h - 12), Vector2(w - 12, 12), Vector2(w - 12, h - 12)]:
		draw_circle(q + Vector2(0.5, 1.5), 8.5, Color(0, 0.03, 0.02, 0.4))
		draw_texture_rect(Shop.pic("screw"), Rect2(q - Vector2(9, 9), Vector2(18, 18)), false)


func _top(parent: Control) -> void:
	var title := Label.new()
	title.text = "Настройка багги"
	title.add_theme_font_override("font", Shop.bold())
	title.add_theme_font_size_override("font_size", 34)
	parent.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	for n in store.presets:
		_tags[n] = _tag(row, n)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	for n in SetupStore.SLOTS:
		var b := _tag(row, n)
		_tags[n] = b
		_slots.append(b)
	var l := Label.new()
	l.text = " Записать в"
	l.add_theme_color_override("font_color", Shop.FADED)
	row.add_child(l)
	for i in SetupStore.SLOTS.size():
		_button(row, str(i + 1), save_setup.bind(SetupStore.SLOTS[i])).custom_minimum_size.x = 38


func _tag(parent: Control, name_: String) -> Button:
	var b := _button(parent, name_, load_setup.bind(name_))
	b.theme_type_variation = "Tag"
	b.toggle_mode = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _right() -> void:
	# above the picture: which test
	_tests = Shop.Selector.new(["Авто"] + TESTS.values(), 48.0)
	_tests.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tests.offset_left = PANEL
	_tests.offset_right = -262
	_tests.offset_top = 11
	_tests.offset_bottom = 59
	_tests.letters = 17
	_tests.chosen.connect(func(i: int):
		_pinned = "" if i == 0 else TESTS.keys()[i - 1]
		_clicks.hit(1)
		_run_test(_pinned if _pinned != "" else _test_for(_picked.get("key", ""))))
	add_child(_tests)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.offset_left = -254
	row.offset_right = -30
	row.offset_top = 14
	row.offset_bottom = 52
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var slow := _button(row, "Замедлить", func(): pass)
	slow.toggle_mode = true
	slow.toggled.connect(func(on: bool): proving.pace = 0.25 if on else 1.0)
	var end := _button(row, "Готово", func(): done.emit())
	end.theme_type_variation = "RedKey"
	for b in [slow, end]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# below: the recorder writes on paper
	var sheet := _canvas(self, 10, _draw_sheet)
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sheet.offset_left = PANEL
	sheet.offset_right = -14
	sheet.offset_top = -LOW + 12
	sheet.offset_bottom = -58
	_paper = sheet
	_table_view = _canvas(sheet, 10, _draw_figures)
	_table_view.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_table_view.offset_left = 20
	_table_view.offset_right = 396
	_table_view.offset_top = 12
	_table_view.offset_bottom = -4
	_chart = _canvas(sheet, 10, _draw_chart)
	_chart.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chart.offset_left = 412
	_chart.offset_right = -16
	_chart.offset_top = 12
	_chart.offset_bottom = -10
	hose = Hose.new()
	hose.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hose.offset_left = -152
	hose.offset_right = -24
	hose.offset_top = HEAD + 14
	hose.offset_bottom = HEAD + 176
	hose.taken.connect(func():
		_clicks.hit(1)
		wash_wanted.emit())
	add_child(hose)
	spanner = Spanner.new()
	spanner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	spanner.offset_left = -152
	spanner.offset_right = -24
	spanner.offset_top = HEAD + 186
	spanner.offset_bottom = HEAD + 370
	spanner.taken.connect(func():
		_clicks.hit(1)
		mend_wanted.emit())
	add_child(spanner)
	var acts := HBoxContainer.new()
	acts.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	acts.offset_left = PANEL + 6
	acts.offset_right = -30
	acts.offset_top = -48
	acts.offset_bottom = -10
	acts.add_theme_constant_override("separation", 8)
	add_child(acts)
	_back = _button(acts, "Вернуть как было", back)
	_button(acts, "Сравнивать с этой", remember)
	_verdict = Label.new()
	_verdict.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	acts.add_child(_verdict)


signal done
signal look_wanted(kind: int)
signal choice_wanted(what: String, i: int)
signal sky_wanted(hour: float, weather: int, lamps: int)
signal living_wanted(roams: bool, pace: int)
signal wash_wanted
signal mend_wanted
signal harm_wanted(level: int)
signal strength_wanted(part: String, times: float)


func _run_test(kind: String) -> void:
	if proving.kind != kind:
		proving.drive(kind)
	var i := TESTS.keys().find(kind) + 1
	_tests.pick(i if _pinned != "" else 0)
	_tests.lit = i
	_tests.queue_redraw()


func _test_for(key: String) -> String:
	if key == "":
		return proving.kind
	if SHOWS.has(key):
		return SHOWS[key]
	for r in ENGINE:
		if r[0] == key:
			return "start"
	for r in STEERING:
		if r[0] == key:
			return "turn"
	if key.begins_with("spring") or key.begins_with("damper"):
		return "bumps"
	return "start"


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): _clicks.hit(1))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func load_setup(name_: String) -> void:
	var setup = store.find(name_)
	if setup == null:
		return
	store.apply(sim.p, setup)
	_say("Стоит настройка «%s»." % name_)
	_changed()
	refresh()


func save_setup(name_: String) -> void:
	store.save_slot(name_, sim.p)
	_say("Сохранено в «%s»." % name_)
	refresh()


## Everything as it was when the screen was opened or the last comparison was set.
func back() -> void:
	for k in store.factory:
		sim.p.set(k, SetupStore._copy(before.get(k)))
	_changed()
	refresh()


func remember() -> void:
	before = Bench.copy(sim.p)
	proving.compare(null)
	_forget()
	_measure()
	refresh()


func _page(title_text: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title_text
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 10)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	margin.add_child(box)
	_lines.append([])
	return box


func _heading(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Shop.bold())
	l.add_theme_font_size_override("font_size", 22)
	l.custom_minimum_size.y = 40
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	parent.add_child(l)
	# a groove runs on from the word
	l.draw.connect(func():
		var x := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 12.0
		l.draw_line(Vector2(x, l.size.y - 11), Vector2(l.size.x, l.size.y - 11), Color(0.03, 0.09, 0.08, 0.55), 1.5)
		l.draw_line(Vector2(x, l.size.y - 9.5), Vector2(l.size.x, l.size.y - 9.5), Color(1, 1, 0.92, 0.20), 1.0))
	return l


func _canvas(parent: Control, height: int, painter: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(painter)
	parent.add_child(c)
	return c


func _table(parent: Control, rows: Array) -> void:
	for r in rows:
		if r.size() == 1:
			_heading(parent, r[0])
			continue
		var key: String = r[0]
		_slider(parent, key, r[1], r[2], r[3], r[4], r[5], r[6], r[7], func(): return sim.p.get(key), func(v): sim.p.set(key, v), func(): return before.get(key))


## One line that can be picked with the mouse or the arrow keys.
func _line(parent: Control, key: String, hint: String, change: Callable) -> VBoxContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", _mark(false))
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(node)
	var line := {"node": node, "hint": hint, "key": key, "change": change}
	_lines[-1].append(line)
	node.mouse_entered.connect(func(): _pick(line))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	node.add_child(box)
	return box


func _slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float, unit: String, factor: float, hint: String, read: Callable, write: Callable, read_was: Callable) -> Control:
	var s := Shop.Rule.new()
	var box := _line(parent, key, hint, func(way: float): s.value += way * maxf(step, snappedf((hi - lo) / 50.0, step)))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 7)
	box.add_child(row)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var old := Button.new()        # the value from before on a piece of tape; a click brings it back
	old.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed"]:
		var face := Shop.Plate.new("tape", Vector4(4, 2, 4, 2), Vector4(9, 1, 9, 2), Color.WHITE if state == "normal" else Color(1.15, 1.15, 1.15))
		old.add_theme_stylebox_override(state, face)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		old.add_theme_color_override(c, Color("0e2a42"))
	old.add_theme_font_size_override("font_size", 16)
	old.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(old)
	var drums := Shop.Counter.new()
	drums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(drums)
	if unit != "":
		var u := Label.new()
		u.text = unit
		u.custom_minimum_size.x = 50
		u.add_theme_color_override("font_color", Shop.FADED)
		row.add_child(u)
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.factor = factor
	box.add_child(s)
	var decimals := clampi(ceili(-log(step * factor) / log(10.0) - 0.01), 0, 2)
	var say := func(x: float) -> String: return String.num(x * factor, decimals).pad_decimals(decimals)
	var show_it := func(x: float):
		drums.say(say.call(x), _busy and not visible)
		var w = read_was.call() if before else null
		old.visible = w != null and absf(float(w) - x) > step * 0.4
		s.was = w if old.visible else null
		if old.visible:
			old.text = say.call(w)
		s.queue_redraw()
	old.pressed.connect(func(): s.value = read_was.call())
	s.value_changed.connect(func(x: float):
		show_it.call(x)
		if not _busy:
			_clicks.hit(0)
			write.call(x)
			if not key.begins_with("strength_"):       # that does not change how it drives
				_changed(key))
	_refresh.append(func():
		s.value = read.call()
		show_it.call(s.value))
	return box.get_parent()


func _choice(parent: Control, text: String, options: Dictionary, read: Callable, write: Callable, hint := "", key := "drivetrain") -> void:
	var set_to := func(i: int):
		write.call(options.keys()[i])
		_changed(key)
		refresh()
	var box := _line(parent, key, hint, func(way: float): set_to.call(posmod(options.keys().find(read.call()) + int(signf(way)), options.size())))
	var l := Label.new()
	l.text = text
	box.add_child(l)
	var ball := Shop.Selector.new(options.values())
	ball.chosen.connect(func(i: int):
		_clicks.hit(1)
		set_to.call(i))
	box.add_child(ball)
	_refresh.append(func(): ball.pick(options.keys().find(read.call())))


## A choice that has nothing to do with the buggy: no run is started for it.
func _switch(parent: Control, text: String, names: Array, read: Callable, write: Callable, hint: String) -> void:
	var box := _line(parent, "", hint, func(way: float): write.call(posmod(int(read.call()) + int(signf(way)), names.size())))
	var l := Label.new()
	l.text = text
	box.add_child(l)
	var ball := Shop.Selector.new(names)
	ball.chosen.connect(func(i: int):
		_clicks.hit(1)
		write.call(i))
	box.add_child(ball)
	_refresh.append(func(): ball.pick(int(read.call())))


## Time of day, weather, lamps. The proving ground on the right stands in the same weather.
func _outside(page: Control) -> void:
	var tell := func(hour: float, kind: int, lamps: int):
		sky_wanted.emit(hour, kind, lamps)
		refresh()
	_heading(page, "Время суток")
	var dial := SkyDial.new()
	var box := _line(page, "", "Тяни солнце по небу. Стрелки двигают его на полчаса.", func(way: float): dial.push(way))
	box.add_child(dial)
	dial.moved.connect(func(at: float):
		_clicks.hit(0)
		_hour = at
		if _hour_wait <= 0.0:
			_hour_wait = 0.12)
	_refresh.append(func():
		if picture and _hour < 0.0:
			dial.show_it(picture.hour, picture.weather))
	_switch(page, "Время идёт", Look.PACES, func(): return picture.pace_of_day if picture else 0, func(i):
			living_wanted.emit(picture.roams, i)
			refresh(),
			"Солнце само встаёт и садится, пока ты едешь. В настройке и на карте время стоит.")
	_heading(page, "Погода")
	_switch(page, "Небо и ветер", Look.WEATHER, func(): return picture.weather if picture else 0, func(i): tell.call(picture.hour, i, Look.lamps),
			"Дождь мочит землю: пыли меньше, грязь липнет сильнее. В тумане и в бурю видно недалеко. Мокрая глина скользит, мокрый песок держит лучше.")
	_switch(page, "Погода меняется", ["Нет", "Сама, как повезёт"], func(): return int(picture.roams) if picture else 0, func(i):
			living_wanted.emit(i == 1, picture.pace_of_day)
			refresh(),
			"На ходу раз в несколько минут приходит другая погода. Меняется она постепенно, а земля сохнет ещё пару минут после дождя.")
	_switch(page, "Фары", Look.LAMPS, func(): return Look.lamps, func(i): tell.call(picture.hour, picture.weather, i),
			"Сами: загораются в темноте, в дождь, туман и бурю. На ходу их переключает клавиша O.")


## How the picture is made. The proving ground on the right shows most of it at once.
func _graphics(page: Control) -> void:
	var one := func(what: String, title: String, hint: String):
		_switch(page, title, Look.CHOICES[what], func(): return picture.wants[what] if picture else 0, func(i):
				choice_wanted.emit(what, i)
				refresh(), hint)
	_heading(page, "Всё сразу")
	_switch(page, "Набор", Look.NAMES, func(): return picture.mode if picture else 0, func(i):
			look_wanted.emit(i)
			refresh(),
			"Качество: всё включено. Скорость: проще и быстрее. Если менять строки ниже, получится свой набор. На ходу наборы переключает клавиша P.")
	_heading(page, "Чёткость")
	one.call("smooth", "Сглаживание", "MetalFX собирает детали из нескольких кадров: чище края и трава. Обычное легче, на полном экране прибавит кадров.")
	one.call("sharp", "Чёткость", "Сама: снижается, если кадры проседают, и возвращается на стоянке. Остальные держатся всегда, даже если кадров не хватает.")
	_heading(page, "Мир")
	one.call("shadows", "Тени", "Простые видны ближе и грубее.")
	one.call("nooks", "Тень в углах", "Мягкое затемнение в щелях, под машиной и у камней.")
	one.call("haze", "Воздух", "Объёмный: в пыли и тумане видны лучи солнца и фар.")
	one.call("grass", "Трава", "Редкая заметно облегчает степь, самое тяжёлое место.")
	_heading(page, "Камера")
	one.call("smear", "Смазывание на скорости", "Размывает то, что проносится мимо. Сам багги остаётся чётким.")
	one.call("eye", "Привыкание глаза", "В тени картинка понемногу светлеет, на солнце темнеет.")
	one.call("flare", "Блики от солнца", "Лучи и пятна в объективе, только на виде снаружи.")
	one.call("glow", "Свечение", "Яркое слегка светится: фары, солнце, блики на краске. На полном экране днём выключается само, чтобы хватало кадров.")
	_heading(page, "Экран")
	for r in [["counter", "Счётчик кадров", "В углу: кадры в секунду и самый долгий кадр. На ходу его включает клавиша J."], ["full", "На весь экран", "То же делает F11 или Option + Enter."]]:
		var what: String = r[0]
		_switch(page, r[1], ["Нет", "Есть"], func(): return window_is.call(what), func(i):
				choice_wanted.emit(what, i)
				refresh(), r[2])


## What is broken, and how much may break.
func _repairs(page: Control) -> void:
	_heading(page, "Осмотр")
	sheet = Inspection.new()
	page.add_child(sheet)
	sheet.ticked.connect(func(): spanner.only = sheet.marks.size())
	_lines[-1].append({"node": sheet, "hint": "Стрелки влево и вправо выбирают поломку, Enter отмечает её. R чинит отмеченное, а без отметок всё.", "key": "sheet", "change": func(way: float): sheet.step(int(signf(way)))})
	_switch(page, "Что может сломаться", Damage.LEVELS, func(): return sim.harm.level if sim.harm else 0, func(i):
			harm_wanted.emit(i)
			refresh(),
			"Щадящие: всё крепче, колёса не отрываются, мотор не заклинит. Реалистичные: по-настоящему. Нет: багги сразу цел и ничего не ломается.")
	_heading(page, "Прочность")
	for r in STRENGTH:
		var part: String = r[0]
		_slider(page, "strength_" + part, r[1], 0.5, 4.0, 0.1, "%", 100.0, r[2],
				func(): return sim.harm.strength[part] if sim.harm else 1.0, func(v): strength_wanted.emit(part, v), func(): return null)


func _transmission(page: Control) -> void:
	_heading(page, "Привод и дифференциалы")
	_choice(page, "Привод", DRIVES, func(): return sim.p.drivetrain, func(v): sim.p.drivetrain = v,
			"При заднем приводе работает только задняя блокировка, при переднем только передняя. Для всех трёх нужен полный привод.")
	var names := {"front_diff": "Передний дифференциал (клавиша 1)", "center_diff": "Межосевой (клавиша 2)", "rear_diff": "Задний (клавиша 3)"}
	for key in names:
		_choice(page, names[key], DIFFS, func(): return sim.p.get(key), func(v): sim.p.set(key, v),
				"Открытый не блокирует. LSD держит фрикционами, торсен шестернями, виско густой жидкостью, жёсткая намертво. На ходу включается и выключается клавишей с цифрой.")
	_gear_title = _heading(page, "Коробка")
	_speeds = _canvas(page, 150, _draw_speeds)
	var row := HBoxContainer.new()
	page.add_child(row)
	_button(row, "Убрать передачу", _gear_count.bind(-1)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(row, "Добавить передачу", _gear_count.bind(1)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider(page, "final_drive", "Главная пара", 2.5, 8.0, 0.05, "", 1.0, "Больше: резче разгон, ниже скорость на всех передачах.", func(): return sim.p.final_drive, func(v): sim.p.final_drive = v, func(): return before.final_drive)
	for i in 6:
		_gear_rows.append(_slider(page, "gears", "%d передача" % (i + 1), 0.5, 5.0, 0.01, "", 1.0, "Передаточное число. Больше: тянет сильнее, но быстрее упирается в отсечку.",
				func(): return sim.p.gears[i] if i < sim.p.gears.size() else 1.0,
				func(v): sim.p.gears[i] = v,
				func(): return before.gears[i] if i < before.gears.size() else null))
	_slider(page, "reverse_ratio", "Задняя передача", 1.5, 5.0, 0.05, "", 1.0, "Передаточное число заднего хода.", func(): return sim.p.reverse_ratio, func(v): sim.p.reverse_ratio = v, func(): return before.reverse_ratio)
	_table(page, DRIVE)


func _gear_count(by: int) -> void:
	var g: Array = sim.p.gears
	if by > 0 and g.size() < 6:
		g.append(snappedf(maxf(float(g[-1]) * 0.8, 0.5), 0.01))
	elif by < 0 and g.size() > 3:
		g.pop_back()
	_changed("gears")
	refresh()


# --- picking and keys -----------------------------------------------------------

## A red mark at the edge shows the line that the keys change.
static func _mark(on: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.02, 0.07, 0.06, 0.20 if on else 0.0)
	s.border_color = Shop.RED if on else Color.TRANSPARENT
	s.border_width_left = 4
	s.content_margin_left = 12
	s.content_margin_right = 4
	s.content_margin_top = 4
	s.content_margin_bottom = 3
	return s


func _pick(line: Dictionary) -> void:
	sheet.picked = not line.is_empty() and line.node == sheet
	if not _picked.is_empty():
		_picked.node.add_theme_stylebox_override("panel", _mark(false))
	_picked = line
	if not line.is_empty():
		line.node.add_theme_stylebox_override("panel", _mark(true))
		_say(line.hint)


func _say(text: String) -> void:
	_hint.text = text if text != "" else "Меняй что угодно: справа сразу видно, как едет. Стрелки выбирают и двигают, Tab возвращает в игру."


## Up, down: another line. Left, right: change it. Q, E: another page.
func move(way: int) -> void:
	var here: Array = _lines[_tabs.current_tab].filter(func(l): return l.node.visible)
	var i: int = here.find(_picked)
	i = clampi(i + way, 0, here.size() - 1) if i >= 0 else 0
	_pick(here[i])
	(_tabs.get_current_tab_control() as ScrollContainer).ensure_control_visible(here[i].node)


func push(way: float) -> void:
	if _picked.is_empty():
		move(0)
	_picked.change.call(way)


func turn_page(way: int) -> void:
	_tabs.current_tab = posmod(_tabs.current_tab + way, _tabs.get_tab_count())


## True if the key belongs to the screen.
func keys_pressed(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_UP, KEY_W: move(-1)
			KEY_DOWN, KEY_S: move(1)
			KEY_LEFT, KEY_A: push(-1.0)
			KEY_RIGHT, KEY_D: push(1.0)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE when sheet.picked and not event.echo: sheet.tick()
			KEY_F when not event.echo: wash_wanted.emit()
			KEY_R when not event.echo: mend_wanted.emit()
			KEY_Q when not event.echo: turn_page(-1)
			KEY_E when not event.echo: turn_page(1)
			_: return false
		return true
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP: move(-1)
			JOY_BUTTON_DPAD_DOWN: move(1)
			JOY_BUTTON_DPAD_LEFT: push(-1.0)
			JOY_BUTTON_DPAD_RIGHT: push(1.0)
			JOY_BUTTON_A when sheet.picked: sheet.tick()
			JOY_BUTTON_X: wash_wanted.emit()
			JOY_BUTTON_Y: mend_wanted.emit()
			JOY_BUTTON_LEFT_SHOULDER: turn_page(-1)
			JOY_BUTTON_RIGHT_SHOULDER: turn_page(1)
			_: return false
		return true
	return false


## The free part of the screen turns the camera.
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			proving.far = maxf(proving.far * 0.94, 3.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			proving.far = minf(proving.far * 1.06, 14.0)
	elif e is InputEventMouseMotion and _drag:
		proving.orbit += Vector2(e.relative.x * 0.0016, e.relative.y * 0.004)
		proving.orbit.y = clampf(proving.orbit.y, 0.02, 1.3)
	elif e is InputEventMagnifyGesture:
		proving.far = clampf(proving.far / e.factor, 3.0, 14.0)


## How the glove looks now: see Shop.Pointer.
func glove() -> String:
	var on := get_viewport().gui_get_hovered_control()
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _drag or (held and on is Range):
		return "grab"
	return "open" if on == self else "point"


# --- changes ------------------------------------------------------------------

func _changed(key := "") -> void:
	sim.rebuild()
	_dirty = 0.6
	if visible:
		if key != "" and _pinned == "":
			_run_test(_test_for(key))
		var other := is_changed()
		if other != (proving.was != null):
			proving.compare(before if other else null)
		proving.changed()
		_ask = 0.3
	_redraw()
	edited.emit()


## Is this the setup the buggy has now?
func _stands(setup) -> bool:
	if setup == null:
		return false
	for k in store.factory:
		var want = setup.get(k, store.factory[k])
		var have = sim.p.get(k)
		if want is float or want is int:
			if absf(float(want) - float(have)) > 0.0001:
				return false
		elif want != have:
			return false
	return true


func _redraw() -> void:
	_graph.queue_redraw()
	_speeds.queue_redraw()
	_table_view.queue_redraw()
	_gear_title.text = "Коробка: %d передач%s" % [sim.p.gears.size(), "и" if sim.p.gears.size() < 5 else ""]
	for i in _gear_rows.size():
		_gear_rows[i].visible = i < sim.p.gears.size()
	_back.disabled = before == null or not is_changed()
	for i in _slots.size():
		_slots[i].disabled = store.find(SetupStore.SLOTS[i]) == null
	for n in _tags:
		_tags[n].set_pressed_no_signal(_stands(store.find(n)))
	_paper.queue_redraw()


## Show the values the buggy has now (after a setup or a key in the game).
func refresh() -> void:
	if not is_node_ready():
		return
	if before == null:
		before = Bench.copy(sim.p)
	_busy = true
	for f in _refresh:
		f.call()
	_busy = false
	if visible:
		_run_test(proving.kind)
	_redraw()


## Something changed from the game side.
func touch() -> void:
	_dirty = 0.6
	refresh()


## Work out the figures of both setups, a run at a time, away from the game's thread.
func _measure() -> void:
	_serial += 1
	_todo.clear()
	var mine := Bench.copy(sim.p)
	var other := is_changed()
	for k in Bench.KINDS:
		_todo.append([k, mine, "now" if other else "both"])
	if other:
		var old := Bench.copy(before)
		for k in Bench.KINDS:
			if not _known.has(k):
				_todo.append([k, old, "was"])


func _figures() -> void:
	for j in _jobs.duplicate():
		if WorkerThreadPool.is_task_completed(j.task):
			WorkerThreadPool.wait_for_task_completion(j.task)
			_jobs.erase(j)
			if j.who != "now" and j.era == _era:
				figures_was.merge(j.out, true)
				_known[j.kind] = true
			if j.who != "was" and j.serial == _serial:
				figures.merge(j.out, true)
			_table_view.queue_redraw()
	while _jobs.size() < 2 and not _todo.is_empty():
		var t: Array = _todo.pop_front()
		var out := {}
		var like := sim
		var own := Bench.copy(t[1])        # each run has its own: they remember things while they work
		_jobs.append({"task": WorkerThreadPool.add_task(func(): out.merge(Bench.measure(t[0], own, like))), "out": out, "kind": t[0], "who": t[2], "serial": _serial, "era": _era})


## A new setup to compare with.
func _forget() -> void:
	_era += 1
	_known = {}
	figures = {}
	figures_was = {}


func measuring() -> bool:
	return _ask > 0.0 or not _jobs.is_empty() or not _todo.is_empty()


func _process(dt: float) -> void:
	# a new sky is some work for the graphics chip: while the sun is dragged, a few times a second
	if _hour_wait > 0.0:
		_hour_wait -= dt
		if _hour_wait <= 0.0 and _hour >= 0.0:
			var at := _hour
			_hour = -1.0
			sky_wanted.emit(at, picture.weather, Look.lamps)
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0:
			store.keep_current(sim.p)
	if _ask > 0.0:
		_ask -= dt
		if _ask <= 0.0:
			_measure()
	if not _jobs.is_empty() or not _todo.is_empty():
		_figures()
	if visible:
		_chart.queue_redraw()
		if sim.harm:
			sheet.look(sim.harm)
			spanner.needed = not sim.harm.is_whole()


func _exit_tree() -> void:
	if _dirty > 0.0:
		store.keep_current(sim.p)
	for j in _jobs:
		WorkerThreadPool.wait_for_task_completion(j.task)
	_jobs.clear()


# --- figures --------------------------------------------------------------------

## The paper comes out from under the frame, with holes for the feed along its edges.
func _draw_sheet() -> void:
	var c := _paper
	var w := c.size.x
	var h := c.size.y
	c.draw_rect(Rect2(3, 4, w, h), Color(0, 0.03, 0.02, 0.35))
	c.draw_texture_rect_region(Shop.pic("paper"), Rect2(0, 0, w, h), Rect2(0, 0, w * 2, h * 2))
	for x: float in [7.0, w - 7.0]:
		var y := 11.0
		while y < h:
			c.draw_circle(Vector2(x, y), 3.0, Color("2c4642"))
			y += 15.0
	for i in 9:
		c.draw_rect(Rect2(0, i, w, 1), Color(0.10, 0.08, 0.05, 0.22 * pow(1.0 - i / 9.0, 2.0)))
	c.draw_line(Vector2(404, 10), Vector2(404, h - 8), Color(Shop.INK, 0.18), 1.0)


func _draw_figures() -> void:
	var c := _table_view
	var font := Shop.plain()
	var bold := Shop.bold()
	var h := c.size.y / Bench.ROWS.size()
	var y := h * 0.74
	for r in Bench.ROWS:
		c.draw_string(font, Vector2(0, y), r[1], HORIZONTAL_ALIGNMENT_LEFT, 214, 17, Shop.INK)
		c.draw_line(Vector2(0, y + 5.5), Vector2(c.size.x, y + 5.5), Color(Shop.INK, 0.10), 1.0)
		if figures.has(r[0]):
			var f := "%." + str(r[3]) + "f"
			var a: float = snappedf(figures[r[0]], pow(0.1, r[3]))
			var b: float = snappedf(figures_was.get(r[0], a), pow(0.1, r[3]))
			if not is_equal_approx(a, b):
				# the old figure in blue pencil, crossed out; a tick if it got better, a cross if worse
				var wide := font.get_string_size(f % b, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
				c.draw_string(font, Vector2(202, y), f % b, HORIZONTAL_ALIGNMENT_RIGHT, 62, 17, Shop.PEN)
				c.draw_line(Vector2(262 - wide, y - 4), Vector2(266, y - 7), Shop.PEN, 1.6, true)
				if (a - b) * r[4] > 0.0:
					c.draw_polyline(PackedVector2Array([Vector2(362, y - 6), Vector2(366, y - 1), Vector2(375, y - 13)]), Color("2f7a45"), 2.4, true)
				else:
					c.draw_line(Vector2(364, y - 11), Vector2(373, y - 1), Shop.RED, 2.4, true)
					c.draw_line(Vector2(373, y - 11), Vector2(364, y - 1), Shop.RED, 2.4, true)
			c.draw_string(bold, Vector2(268, y), f % a, HORIZONTAL_ALIGNMENT_RIGHT, 56, 18, Shop.INK)
			c.draw_string(font, Vector2(328, y), r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(Shop.INK, 0.65))
		y += h
	_verdict.text = "В повороте " + Bench.balance_word(figures.balance) if figures.has("balance") else ""


## Fine red squares, every fifth line stronger, as on recorder paper.
static func _squares(c: Control, box: Rect2, step: float) -> void:
	var n := 0
	var x := box.position.x
	while x <= box.end.x + 0.1:
		c.draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), Color(0.80, 0.36, 0.24, 0.42 if n % 5 == 0 else 0.17), 1.3)
		x += step
		n += 1
	n = 0
	var y := box.end.y
	while y >= box.position.y - 0.1:
		c.draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(0.80, 0.36, 0.24, 0.42 if n % 5 == 0 else 0.17), 1.3)
		y -= step
		n += 1


func _draw_chart() -> void:
	var c := _chart
	if proving == null or proving.trace.is_empty():
		return
	var font := Shop.plain()
	c.draw_string(font, Vector2(0, 13), CHART[proving.kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Shop.INK)
	var step := (c.size.x - 0.5) / 40.0
	var rows := floorf((c.size.y - 22) / step)
	var box := Rect2(0, c.size.y - rows * step, step * 40.0, rows * step)
	_squares(c, box, step)
	var t := proving.trace
	var top := {"bumps": 100.0, "jump": 100.0, "turn": 6.0, "start": 60.0, "stop": 80.0}[proving.kind] as float
	for k in t:
		for v in t[k]:
			top = maxf(top, v * 1.05)
	c.draw_string(font, Vector2(3, box.position.y + 13), "%d" % roundi(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Shop.INK, 0.6))
	var n: float = Bench.LENGTH[proving.kind] / Bench.DT
	for k in ["was_old", "now_old", "was", "now"]:
		if k.begins_with("was") and proving.was == null:
			continue
		var line := PackedVector2Array()
		var from: int = t[k.trim_suffix("_old")].size() if k.ends_with("_old") else 0
		for i in range(from, t[k].size(), 3):
			line.append(Vector2(box.size.x * i / n, box.end.y - box.size.y * t[k][i] / top))
		if line.size() > 1:
			var col := Shop.PEN if k.begins_with("was") else Shop.RED
			c.draw_polyline(line, Color(col, 0.30) if k.ends_with("_old") else col, 1.9, true)
			if not k.ends_with("_old"):
				# the pen on its arm
				var at := line[-1]
				c.draw_line(at + Vector2(1.5, 2), Vector2(at.x + 15.5, box.position.y - 6), Color(0, 0, 0, 0.18), 3.0, true)
				c.draw_line(at, Vector2(at.x + 14, box.position.y - 8), Color("8b8f8c"), 2.2, true)
				c.draw_circle(at, 3.4, col)


# --- graphs -------------------------------------------------------------------

## A slip of recorder paper lying on the enamel.
static func _slip(c: Control) -> void:
	var r := Rect2(0, 4, c.size.x - 4, c.size.y - 10)
	c.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0.03, 0.02, 0.35))
	c.draw_texture_rect_region(Shop.pic("paper"), r, Rect2(300, 80, r.size.x * 2, r.size.y * 2))
	Shop.lay(c, "tape_sand", Rect2(r.get_center().x - 34, -4, 68, 17), 4.0, Color(1, 1, 1, 0.93))


func _draw_engine() -> void:
	var c := _graph
	var p := sim.p
	var font := Shop.bold()
	var peak := p.peaks()
	_slip(c)
	var step := (c.size.x - 28.0) / 40.0
	var rows := floorf((c.size.y - 66) / step)
	var box := Rect2(12, 40, step * 40, rows * step)
	_squares(c, box, step)
	var top := maxf(peak[0], peak[2]) * 1.1
	var torque := PackedVector2Array()
	var power := PackedVector2Array()
	for i in 81:
		var rpm := 1000.0 + (p.redline - 1000.0) * i / 80.0
		var t := p.engine_torque(rpm) * p.boost_factor(p.boost_target(rpm, 1.0))
		var x := box.position.x + box.size.x * i / 80.0
		torque.append(Vector2(x, box.end.y - box.size.y * t / top))
		power.append(Vector2(x, box.end.y - box.size.y * t * rpm / 9549.0 / 0.7355 / top))
	c.draw_polyline(torque, Shop.PEN, 2.2, true)
	c.draw_polyline(power, Shop.RED, 2.2, true)
	c.draw_string(font, Vector2(12, 32), "%d л.с. при %d" % [roundi(peak[2]), roundi(peak[3])], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Shop.RED)
	c.draw_string(font, Vector2(12, 32), "%d Н·м при %d" % [roundi(peak[0]), roundi(peak[1])], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x, 17, Shop.PEN)
	c.draw_string(Shop.plain(), Vector2(12, box.end.y + 15), "1000 об/мин", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Shop.INK, 0.75))
	c.draw_string(Shop.plain(), Vector2(12, box.end.y + 15), "%d" % p.redline, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x, 14, Color(Shop.INK, 0.75))


## How far every gear reaches, on one scale of speed.
func _draw_speeds() -> void:
	var c := _speeds
	var p := sim.p
	_slip(c)
	var step := (c.size.x - 28.0) / 40.0
	var rows := floorf((c.size.y - 34) / step)
	var box := Rect2(12, 18, step * 40, rows * step)
	_squares(c, box, step)
	var n := p.gears.size()
	var top := 1.0
	for i in n:
		top = maxf(top, p.gear_speed(i))
	var h := box.size.y / n
	for i in n:
		var v := p.gear_speed(i)
		var x := box.position.x + (box.size.x - 100.0) * v / top
		var y := box.position.y + h * (i + 0.5)
		var from := box.position.x + ((box.size.x - 100.0) * p.gear_speed(i - 1) / top * 0.72 if i > 0 else 0.0)
		c.draw_line(Vector2(from + 22, y), Vector2(x, y), Shop.RED, 3.0, true)
		c.draw_line(Vector2(x, y - 5), Vector2(x, y + 5), Shop.RED, 3.0, true)
		c.draw_string(Shop.bold(), Vector2(from + 4, y + 6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Shop.INK)
		c.draw_string(Shop.plain(), Vector2(x + 8, y + 5), "%d км/ч" % roundi(v), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Shop.INK)
