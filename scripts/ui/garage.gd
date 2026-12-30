class_name Garage
extends Window
## Setup of the buggy in a window of its own. Every change works at once, so it
## can stay open next to the game while driving.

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
const DIFFS := {"open": "Открытый (нет)", "lsd": "LSD (фрикционный)", "torsen": "Торсен", "viscous": "Вискомуфта", "locked": "Жёсткая"}
const DRIVES := {"RWD": "Задний", "AWD": "Полный", "FWD": "Передний"}
const MORE := ["drivetrain", "front_diff", "center_diff", "rear_diff", "gears", "real_steering"]

var sim: BuggySim
var store: SetupStore
var _refresh: Array[Callable] = []
var _gear_rows: Array = []
var _gear_title: Label
var _setups: OptionButton
var _graph: Control
var _speeds: Control
var _note: Label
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
	title = "Dune Hunter: настройка багги"
	size = Vector2i(620, 760)
	min_size = Vector2i(520, 420)
	visible = false
	close_requested.connect(hide)


func _ready() -> void:
	var back := Panel.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	_top(column)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_focus_mode = Control.FOCUS_NONE
	column.add_child(tabs)
	_table(_page(tabs, "Подвеска"), SUSPENSION)
	var engine := _page(tabs, "Двигатель")
	_graph = _canvas(engine, 190, _draw_engine)
	_table(engine, ENGINE)
	_transmission(_page(tabs, "Трансмиссия"))
	var wheel := _page(tabs, "Руль и шины")
	_choice(wheel, "Руль", {true: "Реализм", false: "С помощником"}, func(): return sim.p.real_steering, func(v): sim.p.real_steering = v,
			"Реализм: руль крутится как угодно на любой скорости и сам контррулит в заносе. С помощником: игра не даёт повернуть сильнее, чем держат шины.")
	_table(wheel, STEERING)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.modulate = Color(1, 1, 1, 0.65)
	_note.text = "Всё меняется сразу, можно ехать с открытым окном. Настройки сохраняются сами."
	column.add_child(_note)
	refresh()


# --- layout -------------------------------------------------------------------

func _top(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var l := Label.new()
	l.text = "Настройка"
	row.add_child(l)
	_setups = OptionButton.new()
	_setups.focus_mode = Control.FOCUS_NONE
	_setups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n in store.presets:
		_setups.add_item(n)
	for n in SetupStore.SLOTS:
		_setups.add_item(n)
	row.add_child(_setups)
	_button(row, "Применить", _load_setup)
	_button(row, "Сохранить", _save_setup)


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _load_setup() -> void:
	var name := _setups.get_item_text(_setups.selected)
	var setup = store.find(name)
	if setup == null:
		_note.text = "«%s» пока пустая. Настрой багги и нажми «Сохранить»." % name
		return
	store.apply(sim.p, setup)
	_note.text = "Применено: %s." % name
	_changed()
	refresh()


func _save_setup() -> void:
	var name := _setups.get_item_text(_setups.selected)
	if store.presets.has(name):
		_note.text = "Готовые настройки не меняются. Выбери «Моя 1», «Моя 2» или «Моя 3» и сохрани туда."
		return
	store.save_slot(name, sim.p)
	_note.text = "Сохранено: %s." % name


func _page(tabs: TabContainer, title_text: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title_text
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	return box


func _heading(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("ffd24a"))
	parent.add_child(l)
	return l


func _canvas(parent: Control, height: int, painter: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.draw.connect(painter)
	parent.add_child(c)
	return c


func _table(parent: Control, rows: Array) -> void:
	for r in rows:
		if r.size() == 1:
			_heading(parent, r[0])
			continue
		var key: String = r[0]
		_slider(parent, r[1], r[2], r[3], r[4], r[5], r[6], r[7], func(): return sim.p.get(key), func(v): sim.p.set(key, v))


func _slider(parent: Control, text: String, lo: float, hi: float, step: float, unit: String, factor: float, hint: String, read: Callable, write: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.tooltip_text = hint
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 210
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.focus_mode = Control.FOCUS_NONE      # arrow keys belong to the buggy
	s.scrollable = false                   # the mouse wheel scrolls the page
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.tooltip_text = hint
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size.x = 110
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	var decimals := clampi(ceili(-log(step * factor) / log(10.0) - 0.01), 0, 2)
	var show := func(x: float): v.text = String.num(x * factor, decimals).pad_decimals(decimals) + " " + unit
	s.value_changed.connect(func(x: float):
		show.call(x)
		if not _busy:
			write.call(x)
			_changed())
	_refresh.append(func():
		s.value = read.call()
		show.call(s.value))
	return row


func _choice(parent: Control, text: String, options: Dictionary, read: Callable, write: Callable, hint := "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 210
	row.add_child(l)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.tooltip_text = hint
	for k in options:
		o.add_item(options[k])
	o.item_selected.connect(func(i: int):
		write.call(options.keys()[i])
		_changed()
		refresh())
	row.add_child(o)
	_refresh.append(func(): o.select(options.keys().find(read.call())))


func _transmission(page: Control) -> void:
	_heading(page, "Привод и дифференциалы")
	_choice(page, "Привод", DRIVES, func(): return sim.p.drivetrain, func(v): sim.p.drivetrain = v)
	var names := {"front_diff": "Передний (1)", "center_diff": "Межосевой (2)", "rear_diff": "Задний (3)"}
	for key in names:
		_choice(page, names[key], DIFFS, func(): return sim.p.get(key), func(v): sim.p.set(key, v),
				"На ходу включается и выключается клавишей с цифрой.")
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.65)
	page.add_child(l)
	_refresh.append(func(): l.text = {"RWD": "При заднем приводе работает только задняя блокировка. Для всех трёх выбери полный привод.",
			"FWD": "При переднем приводе работает только передняя блокировка. Для всех трёх выбери полный привод.",
			"AWD": "Работают все три. На ходу их включают и выключают клавиши 1, 2, 3."}[sim.p.drivetrain])
	_gear_title = _heading(page, "Коробка")
	_speeds = _canvas(page, 120, _draw_speeds)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	_button(row, "Убрать передачу", _gear_count.bind(-1))
	_button(row, "Добавить передачу", _gear_count.bind(1))
	_slider(page, "Главная пара", 2.5, 8.0, 0.05, "", 1.0, "Больше: резче разгон, ниже скорость на всех передачах.", func(): return sim.p.final_drive, func(v): sim.p.final_drive = v)
	for i in 6:
		_gear_rows.append(_slider(page, "%d передача" % (i + 1), 0.5, 5.0, 0.01, "", 1.0, "Передаточное число. Больше: тянет сильнее, но быстрее упирается в отсечку.",
				func(): return sim.p.gears[i] if i < sim.p.gears.size() else 1.0,
				func(v): sim.p.gears[i] = v))
	_slider(page, "Задняя передача", 1.5, 5.0, 0.05, "", 1.0, "", func(): return sim.p.reverse_ratio, func(v): sim.p.reverse_ratio = v)
	_table(page, DRIVE)


func _gear_count(by: int) -> void:
	var g: Array = sim.p.gears
	if by > 0 and g.size() < 6:
		g.append(snappedf(maxf(float(g[-1]) * 0.8, 0.5), 0.01))
	elif by < 0 and g.size() > 3:
		g.pop_back()
	_changed()
	refresh()


# --- changes ------------------------------------------------------------------

func _changed() -> void:
	sim.rebuild()
	_dirty = 0.6
	_redraw()
	edited.emit()


func _redraw() -> void:
	_graph.queue_redraw()
	_speeds.queue_redraw()
	_gear_title.text = "Коробка: %d передач%s" % [sim.p.gears.size(), "и" if sim.p.gears.size() < 5 else ""]
	for i in _gear_rows.size():
		_gear_rows[i].visible = i < sim.p.gears.size()


## Show the values the buggy has now (after a setup or a key in the game).
func refresh() -> void:
	if not is_node_ready():
		return
	_busy = true
	for f in _refresh:
		f.call()
	_busy = false
	_redraw()


## Something changed from the game side.
func touch() -> void:
	_dirty = 0.6
	refresh()


func _process(dt: float) -> void:
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0:
			store.keep_current(sim.p)


func _exit_tree() -> void:
	if _dirty > 0.0:
		store.keep_current(sim.p)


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
	c.draw_string(font, Vector2(8, 20), "Мощность %d л.с. при %d" % [roundi(peak[2]), roundi(peak[3])], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("ff7a4a"))
	c.draw_string(font, Vector2(c.size.x * 0.5, 20), "Момент %d Н·м при %d" % [roundi(peak[0]), roundi(peak[1])], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("6ab8ff"))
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
