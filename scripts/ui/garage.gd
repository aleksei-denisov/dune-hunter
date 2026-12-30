class_name Garage
extends Control
## The setup screen. The game waits; on the right the buggy drives a test over and over, so
## every change can be seen at once, next to a blue shadow with the setup from before. Below
## the same is said in figures, worked out in the background.
## Mouse, arrow keys or gamepad.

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
	["damper_bump_front", "Сжатие, перед", 200, 4000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вверх."],
	["damper_bump_rear", "Сжатие, зад", 200, 4000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вверх."],
	["damper_rebound_front", "Отбой, перед", 300, 5000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вниз. Мало: багги подпрыгивает после удара."],
	["damper_rebound_rear", "Отбой, зад", 300, 5000, 50, "Н·с/м", 1.0, "Сопротивление, когда колесо идёт вниз. Мало: багги подпрыгивает после удара."],
	["bypass_gain", "Жёстче в конце хода", 1.0, 5.0, 0.1, "раз", 1.0, "Во сколько раз сжатие жёстче у самого пробоя, как в байпасных амортизаторах."],
	["bump_stop_stiffness", "Отбойник", 20000, 200000, 5000, "Н/мм", 0.001, "Последняя защита от пробоя подвески."],
	["Вес"],
	["mass", "Масса", 450, 1500, 10, "кг", 1.0, "С водителем и топливом. Тяжелее: ленивее разгон, повороты и вращение в прыжке, сильнее удары."],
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
const PANEL := 486.0          # width of the left side
const LOW := 262.0            # height of the figures
const ACCENT := Color("ffb347")
const GOOD := Color("7fdc8a")
const BAD := Color("ff7a5c")
const WAS := Color("6fb6ff")
const DIM := Color(1, 1, 1, 0.55)

var sim: BuggySim
var store: SetupStore
var proving: Proving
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
var _tabs: TabContainer
var _lines := []              # per tab: rows that can be picked, {node, step, hint, key}
var _picked: Dictionary = {}
var _slots: Array[Button] = []
var _tests := {}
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
	theme = _look()
	hide()


func _ready() -> void:
	var left := PanelContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = PANEL
	add_child(left)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	left.add_child(column)
	_top(column)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = Control.FOCUS_NONE
	column.add_child(_tabs)
	_table(_page("Подвеска"), SUSPENSION)
	var engine := _page("Двигатель")
	_graph = _canvas(engine, 180, _draw_engine)
	_table(engine, ENGINE)
	_transmission(_page("Трансмиссия"))
	var wheel := _page("Руль и шины")
	_choice(wheel, "Руль", {true: "Реализм", false: "С помощником"}, func(): return sim.p.real_steering, func(v): sim.p.real_steering = v,
			"Реализм: руль крутится как угодно на любой скорости и сам контррулит в заносе. С помощником: игра не даёт повернуть сильнее, чем держат шины.")
	_table(wheel, STEERING)
	_tabs.tab_changed.connect(func(_i): _pick({}))
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 66
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	_hint.add_theme_font_size_override("font_size", 14)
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

static func _box(c: Color, round_ := 6, pad := 8, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(round_)
	s.set_content_margin_all(pad)
	if edge.a > 0.0:
		s.border_color = edge
		s.set_border_width_all(1)
	return s


static func _knob(c: Color) -> ImageTexture:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	for y in 22:
		for x in 22:
			var d := Vector2(x - 10.5, y - 10.5).length()
			var col := Color("1a1613") if d > 7.6 else c
			col.a = 1.0 - smoothstep(9.4, 10.4, d)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _look() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.055, 0.048, 0.042, 0.90), 0, 14))
	for b in ["Button"]:
		t.set_stylebox("normal", b, _box(Color(1, 1, 1, 0.08)))
		t.set_stylebox("hover", b, _box(Color(1, 1, 1, 0.17)))
		t.set_stylebox("pressed", b, _box(ACCENT))
		t.set_stylebox("hover_pressed", b, _box(ACCENT.lightened(0.15)))
		t.set_stylebox("disabled", b, _box(Color(1, 1, 1, 0.03)))
		t.set_color("font_pressed_color", b, Color("1d1306"))
		t.set_color("font_hover_pressed_color", b, Color("1d1306"))
		t.set_color("font_disabled_color", b, Color(1, 1, 1, 0.28))
	t.set_stylebox("panel", "TabContainer", _box(Color(1, 1, 1, 0.035), 6, 6))
	t.set_stylebox("tab_selected", "TabContainer", _box(ACCENT, 6, 9))
	t.set_stylebox("tab_unselected", "TabContainer", _box(Color(1, 1, 1, 0.05), 6, 9))
	t.set_stylebox("tab_hovered", "TabContainer", _box(Color(1, 1, 1, 0.15), 6, 9))
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", Color("1d1306"))
	t.set_color("font_unselected_color", "TabContainer", Color(1, 1, 1, 0.8))
	t.set_constant("side_margin", "TabContainer", 0)
	t.set_constant("tab_separation", "TabContainer", 5)
	var rail := _box(Color(1, 1, 1, 0.14), 3, 3)
	t.set_stylebox("slider", "HSlider", rail)
	t.set_stylebox("grabber_area", "HSlider", _box(ACCENT.darkened(0.25), 3, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT, 3, 3))
	t.set_icon("grabber", "HSlider", _knob(Color("f3e6cf")))
	t.set_icon("grabber_highlight", "HSlider", _knob(Color.WHITE))
	return t


func _top(parent: Control) -> void:
	var title := Label.new()
	title.text = "Настройка багги"
	title.add_theme_font_size_override("font_size", 24)
	parent.add_child(title)
	var row := HBoxContainer.new()
	parent.add_child(row)
	for n in store.presets:
		var b := _button(row, n, load_setup.bind(n))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
	row = HBoxContainer.new()
	parent.add_child(row)
	for n in SetupStore.SLOTS:
		var b := _button(row, n, load_setup.bind(n))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		_slots.append(b)
	var l := Label.new()
	l.text = "  Сохранить в"
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", DIM)
	row.add_child(l)
	for i in SetupStore.SLOTS.size():
		_button(row, " %d " % (i + 1), save_setup.bind(SetupStore.SLOTS[i])).add_theme_font_size_override("font_size", 14)


func _right() -> void:
	# above the picture: which test
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = PANEL + 16
	row.offset_right = -16
	row.offset_top = 14
	row.offset_bottom = 50
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_test_button(row, "", "Авто")
	for k in TESTS:
		_test_button(row, k, TESTS[k])
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	var slow := _button(row, "Замедлить", func(): pass)
	slow.toggle_mode = true
	slow.toggled.connect(func(on: bool): proving.pace = 0.25 if on else 1.0)
	_button(row, "Готово", func(): done.emit())
	for b in row.get_children():
		if b is Button:
			b.add_theme_stylebox_override("normal", _box(Color(0.055, 0.048, 0.042, 0.72)))
	# below: figures and the chart
	var low := PanelContainer.new()
	low.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	low.offset_left = PANEL
	low.offset_top = -LOW
	add_child(low)
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 22)
	low.add_child(both)
	_table_view = _canvas(both, 10, _draw_figures)
	_table_view.custom_minimum_size.x = 400
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(side)
	_chart = _canvas(side, 120, _draw_chart)
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var acts := HBoxContainer.new()
	side.add_child(acts)
	_back = _button(acts, "Вернуть как было", back)
	var keep := _button(acts, "Сравнивать с этой", remember)
	for b in [_back, keep]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)


signal done


func _test_button(parent: Control, kind: String, text: String) -> void:
	var b := _button(parent, text, func():
		_pinned = kind
		_run_test(kind if kind != "" else _test_for(_picked.get("key", ""))))
	b.toggle_mode = true
	_tests[kind] = b


func _run_test(kind: String) -> void:
	if proving.kind != kind:
		proving.drive(kind)
	for k in _tests:
		_tests[k].set_pressed_no_signal(k == (_pinned if _pinned != "" else ""))
		_tests[k].add_theme_color_override("font_color", ACCENT if k == kind else Color(1, 1, 1, 0.85))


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
	box.add_theme_constant_override("separation", 2)
	margin.add_child(box)
	_lines.append([])
	return box


func _heading(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", ACCENT)
	l.add_theme_font_size_override("font_size", 17)
	l.custom_minimum_size.y = 32
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	parent.add_child(l)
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
	node.add_theme_stylebox_override("panel", _box(Color.TRANSPARENT, 6, 6))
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
	var s := HSlider.new()
	var box := _line(parent, key, hint, func(way: float): s.value += way * maxf(step, snappedf((hi - lo) / 50.0, step)))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(row)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var old := Button.new()        # the value from before; a click brings it back
	old.flat = true
	old.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed"]:
		old.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	old.add_theme_color_override("font_color", WAS)
	old.add_theme_color_override("font_hover_color", WAS.lightened(0.4))
	old.add_theme_font_size_override("font_size", 14)
	row.add_child(old)
	var v := Label.new()
	v.custom_minimum_size.x = 96
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false                   # the mouse wheel scrolls the page
	s.custom_minimum_size.y = 24
	s.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(s)
	var decimals := clampi(ceili(-log(step * factor) / log(10.0) - 0.01), 0, 2)
	var say := func(x: float) -> String: return String.num(x * factor, decimals).pad_decimals(decimals)
	var show_it := func(x: float):
		v.text = say.call(x) + " " + unit
		var w = read_was.call() if before else null
		old.visible = w != null and absf(float(w) - x) > step * 0.4
		if old.visible:
			old.text = "было " + say.call(w)
		s.queue_redraw()
	# a blue mark on the rail where it stood
	s.draw.connect(func():
		var w = read_was.call() if before else null
		if w != null and absf(float(w) - s.value) > step * 0.4:
			var x := 11.0 + (s.size.x - 22.0) * clampf((float(w) - lo) / (hi - lo), 0.0, 1.0)
			s.draw_rect(Rect2(x - 1.5, s.size.y * 0.5 - 9, 3, 18), WAS))
	old.pressed.connect(func(): s.value = read_was.call())
	s.value_changed.connect(func(x: float):
		show_it.call(x)
		if not _busy:
			write.call(x)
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	var all := []
	for i in options.size():
		var b := _button(row, options.values()[i], set_to.bind(i))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		all.append(b)
	_refresh.append(func():
		var n := options.keys().find(read.call())
		for i in all.size():
			all[i].set_pressed_no_signal(i == n))


func _transmission(page: Control) -> void:
	_heading(page, "Привод и дифференциалы")
	_choice(page, "Привод", DRIVES, func(): return sim.p.drivetrain, func(v): sim.p.drivetrain = v,
			"При заднем приводе работает только задняя блокировка, при переднем только передняя. Для всех трёх нужен полный привод.")
	var names := {"front_diff": "Передний дифференциал (клавиша 1)", "center_diff": "Межосевой (клавиша 2)", "rear_diff": "Задний (клавиша 3)"}
	for key in names:
		_choice(page, names[key], DIFFS, func(): return sim.p.get(key), func(v): sim.p.set(key, v),
				"Открытый не блокирует. LSD держит фрикционами, торсен шестернями, виско густой жидкостью, жёсткая намертво. На ходу включается и выключается клавишей с цифрой.")
	_gear_title = _heading(page, "Коробка")
	_speeds = _canvas(page, 120, _draw_speeds)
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

func _pick(line: Dictionary) -> void:
	if not _picked.is_empty():
		_picked.node.add_theme_stylebox_override("panel", _box(Color.TRANSPARENT, 6, 6))
	_picked = line
	if not line.is_empty():
		line.node.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.07), 6, 6))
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


func _exit_tree() -> void:
	if _dirty > 0.0:
		store.keep_current(sim.p)
	for j in _jobs:
		WorkerThreadPool.wait_for_task_completion(j.task)
	_jobs.clear()


# --- figures --------------------------------------------------------------------

func _draw_figures() -> void:
	var c := _table_view
	var font := c.get_theme_default_font()
	var h := c.size.y / (Bench.ROWS.size() + 1.0)
	var y := h * 0.72
	for r in Bench.ROWS:
		c.draw_string(font, Vector2(0, y), r[1], HORIZONTAL_ALIGNMENT_LEFT, 214, 15, Color(1, 1, 1, 0.85))
		if figures.has(r[0]):
			var f := "%." + str(r[3]) + "f"
			var a: float = snappedf(figures[r[0]], pow(0.1, r[3]))
			var b: float = snappedf(figures_was.get(r[0], a), pow(0.1, r[3]))
			var same := is_equal_approx(a, b)
			var col := Color.WHITE if same else (GOOD if (a - b) * r[4] > 0.0 else BAD)
			if not same:
				c.draw_string(font, Vector2(206, y), f % b, HORIZONTAL_ALIGNMENT_RIGHT, 62, 15, WAS)
				# an arrow between the two
				var m := Vector2(284, y - 5)
				c.draw_line(m - Vector2(7, 0), m + Vector2(6, 0), DIM, 1.5, true)
				c.draw_line(m + Vector2(6, 0), m + Vector2(2, -4), DIM, 1.5, true)
				c.draw_line(m + Vector2(6, 0), m + Vector2(2, 4), DIM, 1.5, true)
			c.draw_string(font, Vector2(294, y), (f % a), HORIZONTAL_ALIGNMENT_RIGHT, 56, 16, col)
			c.draw_string(font, Vector2(356, y), r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DIM)
		y += h
	if figures.has("balance"):
		var now := Bench.balance_word(figures.balance)
		c.draw_string(font, Vector2(0, y), "В повороте: " + now, HORIZONTAL_ALIGNMENT_LEFT, 400, 15, Color(1, 1, 1, 0.85))


func _draw_chart() -> void:
	var c := _chart
	if proving == null or proving.trace.is_empty():
		return
	var font := c.get_theme_default_font()
	c.draw_string(font, Vector2(0, 14), CHART[proving.kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.85))
	c.draw_string(font, Vector2(c.size.x - 150, 14), "сейчас", HORIZONTAL_ALIGNMENT_RIGHT, 150, 14, ACCENT)
	if proving.was:
		c.draw_string(font, Vector2(c.size.x - 150, 14), "было", HORIZONTAL_ALIGNMENT_RIGHT, 90, 14, WAS)
	var box := Rect2(0, 22, c.size.x, c.size.y - 28)
	c.draw_rect(box, Color(0, 0, 0, 0.35))
	var t := proving.trace
	var top := {"bumps": 100.0, "jump": 100.0, "turn": 6.0, "start": 60.0, "stop": 80.0}[proving.kind] as float
	for k in t:
		for v in t[k]:
			top = maxf(top, v * 1.05)
	for i in range(1, 4):
		c.draw_line(Vector2(0, box.end.y - box.size.y * i / 4.0), Vector2(box.size.x, box.end.y - box.size.y * i / 4.0), Color(1, 1, 1, 0.07))
	c.draw_string(font, Vector2(4, box.position.y + 13), "%d" % roundi(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
	var n: float = Bench.LENGTH[proving.kind] / Bench.DT
	for k in ["was_old", "now_old", "was", "now"]:
		if k.begins_with("was") and proving.was == null:
			continue
		var line := PackedVector2Array()
		var from: int = t[k.trim_suffix("_old")].size() if k.ends_with("_old") else 0
		for i in range(from, t[k].size(), 3):
			line.append(Vector2(box.size.x * i / n, box.end.y - box.size.y * t[k][i] / top))
		if line.size() > 1:
			var col := WAS if k.begins_with("was") else ACCENT
			c.draw_polyline(line, Color(col, 0.35) if k.ends_with("_old") else col, 2.0, true)


# --- graphs -------------------------------------------------------------------

func _draw_engine() -> void:
	var c := _graph
	var p := sim.p
	var font := c.get_theme_default_font()
	var peak := p.peaks()
	var box := Rect2(8, 30, c.size.x - 16, c.size.y - 52)
	c.draw_rect(box, Color(0, 0, 0, 0.3))
	var top := maxf(peak[0], peak[2]) * 1.1
	var torque := PackedVector2Array()
	var power := PackedVector2Array()
	for i in 81:
		var rpm := 1000.0 + (p.redline - 1000.0) * i / 80.0
		var t := p.engine_torque(rpm) * p.boost_factor(p.boost_target(rpm, 1.0))
		var x := box.position.x + box.size.x * i / 80.0
		torque.append(Vector2(x, box.end.y - box.size.y * t / top))
		power.append(Vector2(x, box.end.y - box.size.y * t * rpm / 9549.0 / 0.7355 / top))
	c.draw_polyline(torque, Color("6ab8ff"), 2.0, true)
	c.draw_polyline(power, Color("ff7a4a"), 2.0, true)
	c.draw_string(font, Vector2(8, 20), "%d л.с. при %d об/мин" % [roundi(peak[2]), roundi(peak[3])], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("ff7a4a"))
	c.draw_string(font, Vector2(8, 20), "%d Н·м при %d об/мин" % [roundi(peak[0]), roundi(peak[1])], HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 16, 15, Color("6ab8ff"))
	c.draw_string(font, Vector2(8, c.size.y - 5), "1000 об/мин", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	c.draw_string(font, Vector2(8, c.size.y - 5), "%d" % p.redline, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 16, 13, Color(1, 1, 1, 0.6))


func _draw_speeds() -> void:
	var c := _speeds
	var p := sim.p
	var font := c.get_theme_default_font()
	var n := p.gears.size()
	var top := 1.0
	for i in n:
		top = maxf(top, p.gear_speed(i))
	var h := (c.size.y - 6.0) / n
	for i in n:
		var v := p.gear_speed(i)
		var w := (c.size.x - 130.0) * v / top
		c.draw_rect(Rect2(24, i * h + 3, w, h - 5), Color("ffd24a").darkened(0.35))
		c.draw_string(font, Vector2(4, i * h + h * 0.5 + 6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		c.draw_string(font, Vector2(30 + w, i * h + h * 0.5 + 6), "до %d км/ч" % roundi(v), HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
