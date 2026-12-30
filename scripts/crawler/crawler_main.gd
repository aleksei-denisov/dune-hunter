extends Node3D
## The carrier and its own map: loading, input, fixed-step physics, cameras, the route.

const CAMERAS := ["сзади", "у гусеницы", "из кабины"]

var map: BogMap
var sim: CrawlerSim
var view: CrawlerView
var ground: BogGround
var trees: Forest
var forest: ForestView
var logs: LogView
var effects: CrawlerEffects
var sound: CrawlerSound
var picture: Murk
var weather := Weather.new()
var camera := Camera3D.new()
var hud := CrawlerHud.new()
var desk: CrawlerDesk
var pointer := Shop.Pointer.new()
var cam_mode := 0
var ready_ := false
var next := 0                       # place of the route
var ride := 0.0                     # s
var picture_file := "user://picture.cfg"
var _kept := ConfigFile.new()
var _loading := Control.new()
var _work: Thread
var _gas := 0.0
var _stop := 0.0
var _steer := 0.0
var _look := Vector2.ZERO
var _orbit := Vector2(0.0, 0.20)      # rad around the carrier, up
var _far := 8.4
var _dragging := false
var _pointer_away := false
var _yaw := 0.0
var _mid := Vector3.ZERO
var _was_inside := false
var _seen_from := Vector3.ZERO
var _level := Quaternion.IDENTITY
var _cable := MeshInstance3D.new()
var _loop: MeshInstance3D
var _peg: MeshInstance3D
var _rag := MeshInstance3D.new()
var _trunk := 0.0                      # m, radius of the tree the cable is on, 0 = the anchor
var _aside := 0.0                      # -1 .. 1, the camera steps aside to show the cable
var _side := 1.0                       # to which side: 1 left, -1 right
var _step := 0
var _time := 0.0
var _frames := 0
var _worst := 0.0
var _late := 0
var _spent := 0.0                      # s of physics
# self-check: DH_SHOT=file.png DH_TIME=8 drives by itself and saves a picture. DH_AT = point of the road,
# DH_CAM 0 .. 2, DH_ORBIT=right,up,far, DH_LOOK=right,up, DH_MUD, DH_HOUR, DH_WEATHER, DH_OPEN=desk|sheet|help|wipe
var _shot := OS.get_environment("DH_SHOT")
var _auto := OS.get_environment("DH_SHOT") != "" or OS.get_environment("DH_AUTO") != ""
var _pilot: CrawlerDriver
var _straight := false                 # DH_FROM=x,z,heading: straight ahead from there


func _ready() -> void:
	set_physics_process(false)
	var layer := CanvasLayer.new()
	add_child(layer)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.draw.connect(_paint_loading)
	layer.add_child(hud)
	hud.hide()
	layer.add_child(_loading)
	layer.add_child(pointer)
	if not _auto:
		_kept.load(picture_file)
		if _kept.get_value("window", "full", false):
			_fill_screen(true)
	Look.lamps = int(_kept.get_value("bog", "lamps", 0))
	_work = Thread.new()
	_work.start(func() -> Array:
		var m := BogMap.new()
		return [m, Forest.new(m), LogPile.new(m)])


func _paint_loading() -> void:
	var s := _loading.size
	var k := s.y / 800.0
	_loading.draw_texture_rect(Shop.pic("enamel"), Rect2(Vector2.ZERO, s), true, Color(0.62, 0.62, 0.62))
	var font := Shop.bold()
	Shop.cut(_loading, font, Vector2(0, s.y * 0.46), "Зимник", int(72 * k), Shop.BONE, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	Shop.cut(_loading, Shop.plain(), Vector2(0, s.y * 0.53), "Тайга, болота, перевал и озеро. Ехать можно куда угодно", int(23 * k), Shop.FADED, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	# a track that rolls while the map is made
	var t := Time.get_ticks_msec() * 0.001
	for i in 25:
		var x := s.x * 0.5 + (i - 12 + fposmod(t * 2.2, 1.0)) * 19.0 * k
		var a := 1.0 - absf(x - s.x * 0.5) / (245.0 * k)
		if a > 0.0:
			_loading.draw_rect(Rect2(x, s.y * 0.60, 13 * k, 20 * k), Color(Shop.BONE, 0.75 * a))
			_loading.draw_rect(Rect2(x + 4 * k, s.y * 0.60 - 4 * k, 5 * k, 28 * k), Color(Shop.RED, 0.9 * a))
	var hint := "Первый раз карта считается около десяти секунд, потом открывается сразу"
	Shop.cut(_loading, Shop.plain(), Vector2(0, s.y * 0.70), hint, int(18 * k), Color(Shop.BONE, 0.5), HORIZONTAL_ALIGNMENT_CENTER, s.x)


func _build(made: Array) -> void:
	map = made[0]
	trees = made[1]
	sim = CrawlerSim.new(map, made[2], trees)
	ground = BogGround.new(map)
	add_child(ground)
	picture = Murk.new()
	picture.mode = int(OS.get_environment("DH_PIC")) if _auto else int(_kept.get_value("picture", "mode", 0))
	picture.fixed = _auto and OS.get_environment("DH_PACE") == ""
	picture.hour = float(OS.get_environment("DH_HOUR")) if OS.get_environment("DH_HOUR") != "" else float(_kept.get_value("bog", "hour", 14.0))
	picture.weather = int(OS.get_environment("DH_WEATHER")) if OS.get_environment("DH_WEATHER") != "" else int(_kept.get_value("bog", "weather", 1))
	add_child(picture)
	add_child(weather)
	forest = ForestView.new(trees, ground.grain)
	forest.share_ruts(ground.skin)
	add_child(forest)
	logs = LogView.new(made[2], ground.grain)
	add_child(logs)
	view = CrawlerView.new(sim, ground.grain)
	add_child(view)
	effects = CrawlerEffects.new(sim, ground.grain, ground.water)
	add_child(effects)
	sound = CrawlerSound.new()
	add_child(sound)
	_signs()
	_rope()
	camera.near = 0.1
	camera.far = 1600.0
	add_child(camera)
	desk = CrawlerDesk.new(picture)
	desk.sky.connect(_use_sky)
	desk.pictured.connect(_use_picture)
	desk.asked.connect(_asked)
	_loading.get_parent().add_child(desk)
	pointer.move_to_front()
	hud.sheet = view.dash.sheet.get_texture()
	var at := float(OS.get_environment("DH_AT"))
	if at > 0.0:
		_on_road(at)
		for i in BogMap.PLACES.size():
			if _place_on_road(i) < at:
				view.dash.done[i] = "--:--"
				next = i + 1
	else:
		_place(BogMap.START.x, BogMap.START.y, BogMap.START.z)
	view.dash.note(next)
	if _auto:
		_pilot = CrawlerDriver.new(sim, map, maxf(at, map.road_at(sim.pos.x, sim.pos.z).y))
		cam_mode = int(OS.get_environment("DH_CAM"))
		var from := OS.get_environment("DH_FROM").split_floats(",")
		if from.size() == 3:
			_place(from[0], from[1], from[2])
			_straight = true
		var o := OS.get_environment("DH_ORBIT").split_floats(",")
		if o.size() == 3:
			_orbit = Vector2(o[0], o[1])
			_far = o[2]
		match OS.get_environment("DH_OPEN"):
			"desk": _toggle_desk()
			"sheet": hud.want_sheet = true
			"help": hud.help = true
			"wipe": view.glass.running = true
	if OS.get_environment("DH_NOSHADE") != "":
		picture._sun.shadow_enabled = false
	for n in OS.get_environment("DH_HIDE").split(",", false):       # what does it cost?
		{"forest": forest, "ground": ground, "view": view, "logs": logs, "effects": effects}[n].hide()
	view.live(0.001, 0.0, 0.0, 0.0)
	_loading.hide()
	hud.show()
	ready_ = true
	set_physics_process(true)


## Where on the road the place with this number lies.
func _place_on_road(i: int) -> float:
	var p: Array = BogMap.PLACES[i]
	var best := 0
	var d := INF
	for k in map.road.size():
		var far := Vector2(map.road[k].x - p[1], map.road[k].z - p[2]).length_squared()
		if far < d:
			d = far
			best = k
	return best


func _on_road(at: float) -> void:
	var p := map.road[int(at) % map.road.size()]
	_place(p.x, p.z, map.road_heading(at))


func _place(x: float, z: float, heading: float) -> void:
	sim.place(x, z, heading)
	view.snap()
	_gas = 0.0
	_stop = 0.0
	_yaw = heading
	_mid = sim.pos
	view.draw(1.0)
	_camera(1.0)


## Wooden boards with the names of the places, where the road comes to them.
func _signs() -> void:
	var wood := ShaderMaterial.new()
	wood.shader = load("res://scripts/crawler/trunk.gdshader")
	wood.set_shader_parameter("grain", ground.grain)
	for i in BogMap.PLACES.size():
		var name_: String = BogMap.PLACES[i][0]
		var at := maxf(_place_on_road(i) - 9.0, 1.0)
		var p := map.road[int(at)]
		var way := map.road_heading(at)
		var right := Vector3(cos(way), 0, sin(way))
		var spot := Vector3.INF
		var place := Vector3(BogMap.PLACES[i][1], 0, BogMap.PLACES[i][2])
		if Vector2(p.x - place.x, p.z - place.z).length() > 45.0:       # far from the road: at its own edge
			for n in 60:
				var q: Vector3 = place + Vector3(sin(n * 2.4), 0, -cos(n * 2.4)) * (BogMap.PLACES[i][3] * 0.6 + n * 0.35)
				if spot == Vector3.INF and map.virgin(q.x, q.z) > 0.25 and map.deep(q.x, q.z) < 0.32 and trees.near(q, 1.5).is_empty():
					spot = Vector3(q.x, map.virgin(q.x, q.z), q.z)
					way = atan2(place.x - q.x, -(place.z - q.z))
			p = place
			right = Vector3.ZERO
		for off: float in [3.6, 4.6, 5.8, 7.5]:          # on dry ground beside the road
			for s: float in [1.0, -1.0]:
				var q := p + right * off * s
				if spot == Vector3.INF and map.virgin(q.x, q.z) > 0.25 and map.deep(q.x, q.z) < 0.25:
					spot = Vector3(q.x, map.virgin(q.x, q.z), q.z)
		if spot == Vector3.INF:
			continue
		var node := Node3D.new()
		node.position = spot
		node.rotation = Vector3(0.03 * sin(i * 3.1), -way + 0.12 * sin(i * 1.7), 0.05 * sin(i * 2.3))
		add_child(node)
		var post := Parts.new()
		post.use(Color.WHITE, 0.9)
		post.rod(Vector3(0, -0.4, 0), Vector3(0, 1.75, 0), 0.055, 9)
		post.node(node, wood)
		var wide := 0.34 + Shop.bold().get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x * 0.0052
		var board := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(wide, 0.32, 0.035)
		board.mesh = box
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.30, 0.25, 0.19)
		m.albedo_texture = ground.grain
		m.uv1_scale = Vector3(0.6, 0.05, 1)
		m.roughness = 0.95
		board.material_override = m
		board.position = Vector3(0, 1.45, 0.07)
		node.add_child(board)
		var text := TextMesh.new()
		text.text = name_
		text.font = Shop.bold()
		text.font_size = 40
		text.pixel_size = 0.0052
		text.depth = 0.004
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.72, 0.68, 0.58)
		paint.roughness = 0.85
		text.material = paint
		var t := MeshInstance3D.new()
		t.mesh = text
		t.position = Vector3(0, 1.45, 0.092)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(t)


func _rope() -> void:
	var steel := ShaderMaterial.new()
	steel.shader = load("res://scripts/crawler/rope.gdshader")
	_cable.mesh = ImmediateMesh.new()
	_cable.material_override = steel
	_cable.extra_cull_margin = 4.0
	add_child(_cable)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.30, 0.28, 0.25)
	iron.metallic = 0.5
	iron.roughness = 0.45
	var ring := Parts.new()                          # the sling round the trunk
	ring.use(Color.WHITE)
	ring.ring(Transform3D.IDENTITY, 1.0, 0.11, 24, 7)
	ring.ring(Transform3D(Basis.IDENTITY, Vector3(0, 0.26, 0)), 1.0, 0.11, 24, 7)
	_loop = ring.node(self, iron)
	var peg := Parts.new()                           # two crowbars driven in crosswise
	peg.use(Color.WHITE)
	peg.rod(Vector3(-0.28, 0.55, 0.10), Vector3(0.16, -0.5, -0.05), 0.026, 8)
	peg.rod(Vector3(0.28, 0.55, 0.10), Vector3(-0.16, -0.5, -0.05), 0.026, 8)
	peg.rod(Vector3(-0.34, 0.06, 0.0), Vector3(0.34, 0.06, 0.0), 0.034, 8)
	_peg = peg.node(self, iron)
	# a rag over the middle: one sees the cable, and it does not whip when it breaks
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.62, 0.13, 0.05)
	cloth.roughness = 0.95
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, j: int) -> Vector3:       # i along the cable, j over it from side to side
		var v := (j - 4) / 4.0
		var u := (i - 4) / 4.0
		return Vector3(signf(v) * (0.018 + 0.05 * v * v + 0.018 * sin(u * 7.0 + v * 2.0) * absf(v)), 0.018 - absf(v) * (0.36 + 0.05 * sin(u * 4.0 + signf(v))), u * 0.21 * (1.0 - 0.18 * absf(v)))
	for i in 8:
		for j in 8:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.add_vertex(at.call(i + k.x, j + k.y))
	st.generate_normals()
	_rag.mesh = st.commit()
	_rag.material_override = cloth
	add_child(_rag)


func _draw_rope() -> void:
	var on := sim.tied()
	_cable.visible = on
	_rag.visible = on
	_loop.visible = on and _trunk > 0.0
	_peg.visible = on and _trunk <= 0.0
	if not on:
		return
	const STEPS := 40
	const SIDES := 7
	var a := view.transform * Vector3(0, -0.10, -2.60)
	var b := sim.hook
	var far := a.distance_to(b)
	if _trunk > 0.0:                                 # it ends at the bark, not inside the tree
		b = b.move_toward(a, minf(_trunk, far * 0.5))
	var slack := clampf(sim.rope - far, 0.0, 3.0)
	var sag := 0.014 * far * (1.0 - 0.85 * clampf(sim.pull / 9000.0, 0.0, 1.0)) + sqrt(slack * far * 0.3)
	var line := PackedVector3Array()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		p.y = maxf(p.y, map.height(p.x, p.z) + 0.03)
		line.append(p)
	var im := _cable.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := camera.global_position
	var rows: Array[PackedVector3Array] = []
	var out: Array[PackedVector3Array] = []
	for i in STEPS + 1:
		var way := (line[mini(i + 1, STEPS)] - line[maxi(i - 1, 0)]).normalized()
		var x := way.cross(Vector3.UP).normalized()
		var y := x.cross(way)
		var thick := maxf(0.013, eye.distance_to(line[i]) * 0.0016)       # never thinner than the picture can show
		var row := PackedVector3Array()
		var n := PackedVector3Array()
		for k in SIDES + 1:
			var d := x * cos(TAU * k / SIDES) + y * sin(TAU * k / SIDES)
			n.append(d)
			row.append(line[i] + d * thick)
		rows.append(row)
		out.append(n)
	for i in STEPS:
		for k in SIDES:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				im.surface_set_normal(out[i + q.x][k + q.y])
				im.surface_set_uv(Vector2(float(k + q.y) / SIDES, far * (i + q.x) / STEPS))
				im.surface_add_vertex(rows[i + q.x][k + q.y])
	im.surface_end()
	var way := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	_loop.transform = Transform3D(Basis.from_scale(Vector3(_trunk + 0.02, 0.17, _trunk + 0.02)), sim.hook - Vector3(0, 0.03, 0))
	_peg.transform = Transform3D(Basis(way.cross(Vector3.UP), Vector3.UP, -way), sim.hook - Vector3(0, 0.08, 0))
	# not in the middle of a long cable, there nobody would see it
	var m := clampi(int(STEPS * minf(0.45, 6.0 / far)), 1, STEPS - 1)
	var along := (line[m + 1] - line[m - 1]).normalized()
	var right := along.cross(Vector3.UP).normalized()
	_rag.transform = Transform3D(Basis(right, right.cross(along), -along) * Basis(Vector3.BACK, 0.10 * sin(_time * 1.7)), line[m])


# --- physics ----------------------------------------------------------------------------------

func waiting() -> bool:
	return desk.visible


func _physics_process(dt: float) -> void:
	if waiting():
		return
	var began := Time.get_ticks_usec()
	view.remember()
	if _pilot and _straight:
		sim.step(dt, 1.0, 0.0, 0.0, 0.0)
	elif _pilot:
		_pilot.drive(dt)
	else:
		_by_hand(dt)
	ride += dt
	sound.tick(sim)
	if sim.crack > 0.0:
		for t in sim._trees:
			if t.down and t.fell == 0.0:
				forest.fell(t)
				_shake(0.02 + t.r * 0.2)
	if sim.felt > 6.0:                 # nearly five tonnes come down
		_shake(minf((sim.felt - 6.0) * 0.0016, 0.045))
	if sim.knock > 1.0:
		_shake(minf(sim.knock * 0.012, 0.05))
	_step += 1
	if _step % 24 == 0:
		_route()
	_spent = lerpf(_spent, (Time.get_ticks_usec() - began) * 1e-6, 0.02)


var _jolt := 0.0

func _shake(by: float) -> void:
	_jolt = maxf(_jolt, by)


func _by_hand(dt: float) -> void:
	var full := 0.5 if _key(KEY_SHIFT) else 1.0
	var want := full if _key(KEY_W) or _key(KEY_UP) else 0.0
	_gas = move_toward(_gas, want, dt * (2.0 if want > _gas else 5.0))
	want = full if _key(KEY_S) or _key(KEY_DOWN) else 0.0
	_stop = move_toward(_stop, want, dt * (3.5 if want > _stop else 8.0))
	var gas := maxf(_gas, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
	var stop := maxf(_stop, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	var turn := (1.0 if _key(KEY_D) or _key(KEY_RIGHT) else 0.0) - (1.0 if _key(KEY_A) or _key(KEY_LEFT) else 0.0)
	_steer = move_toward(_steer, turn, dt * (6.0 if turn == 0.0 or turn * _steer < 0.0 else 2.6))
	var steer := _steer
	var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(stick) > 0.12:
		steer = signf(stick) * pow((absf(stick) - 0.12) / 0.88, 1.3)
	if not sim.manual:
		if sim.gear > 0 and stop > 0.1 and gas < 0.1 and sim.vx < 0.4:
			sim.set_gear(-1)
		elif sim.gear < 0 and gas > 0.1 and sim.vx > -0.6:
			sim.set_gear(1)
		if sim.gear < 0:
			var g := gas
			gas = stop
			stop = g
	if _key(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_A):
		stop = 1.0
	# backwards the nose has to go the way of the lever too
	if sim.gear < 0:
		steer = -steer
	sim.step(dt, gas, stop, maxf(-steer, 0.0), maxf(steer, 0.0))


func _route() -> void:
	var here := Vector2(sim.pos.x, sim.pos.z)
	for i in BogMap.PLACES.size():
		var p: Array = BogMap.PLACES[i]
		if view.dash.done.has(i) or here.distance_to(Vector2(p[1], p[2])) > p[3]:
			continue
		view.dash.done[i] = _clock(ride)
		hud.say("%s, %s" % [p[0], _clock(ride)], 4.0)
		while view.dash.done.has(next):          # the first one still missing
			next += 1
		if view.dash.done.size() == BogMap.PLACES.size():
			hud.say("Объехал всю тайгу за %s" % _clock(ride), 9.0)
		view.dash.note(next)


## Back on its tracks, on the firmest free spot close by.
func _set_free() -> void:
	var best := Vector3(sim.pos.x, sim.pos.z, INF)
	for n in 160:
		var far := 1.0 + n * 0.16
		var x := clampf(sim.pos.x + cos(n * 2.4) * far, 5.0, BogMap.SIZE - 5.0)
		var z := clampf(sim.pos.z + sin(n * 2.4) * far, 5.0, BogMap.SIZE - 5.0)
		var bad := far * 0.03 + map.deep(x, z) * map.liquid(x, z) * 2.0 + maxf(map.work.rut(x, z), 0.0) * 2.0 + 3.0 * map.water(x, z)
		bad += 4.0 * (1.0 - map.normal(x, z, 2.0).y)
		for t: Forest.Stem in trees.near(Vector3(x, 0, z), 3.4):
			bad += 5.0 if not t.down else 0.0
		if bad < best.z:
			best = Vector3(x, z, bad)
	_place(best.x, best.y, sim.heading())


static func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


# --- every frame ----------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not ready_:
		_loading.queue_redraw()
		if _work and not _work.is_alive():
			var made: Array = _work.wait_to_finish()
			_work = null
			_build(made)
		return
	_time += dt
	_mouse()
	_keep_window()
	view.draw(Engine.get_physics_interpolation_fraction())
	if not waiting():
		map.work.settle(dt)
	effects.update(dt, view.transform)
	var wet := clampf(Look.rain * 0.55 + (smoothstep(3.0, 6.0, sim.splash) if sim.wade > 0.1 else 0.0), 0.0, 1.0)
	view.look = _look if cam_mode == 2 else Vector2.ZERO
	view.live(dt, effects.on_hull * dt * 60.0 * 0.02, effects.on_glass, wet)
	logs.live()
	forest.live(dt, view.position)
	sound.inside = cam_mode == 2
	sound.update(sim, dt)
	_camera(dt)
	ground.update(dt, view.position)
	_draw_rope()
	var went := (camera.position - _seen_from) / maxf(dt, 0.001)
	_seen_from = camera.position
	weather.live(dt, camera.position, went if went.length() < 60.0 else sim.vel, view.beam())
	_roof_over(cam_mode == 2)
	hud.update(dt)
	picture.pace(dt)
	await _picture(dt)


## No rain in the cab: the drops begin beyond the glass.
func _roof_over(on: bool) -> void:
	var m := weather._drops.material_override as ShaderMaterial
	if on == m.get_meta("roof", false):
		return
	m.set_meta("roof", on)
	if on:
		var dry := Shader.new()
		dry.code = m.shader.code.replace("smoothstep(0.35, 1.6, d)", "smoothstep(1.9, 2.6, d)")
		m.set_meta("open", m.shader)
		m.shader = dry
	else:
		m.shader = m.get_meta("open")


func _camera(dt: float) -> void:
	var inside := cam_mode == 2
	if inside != _was_inside:
		_was_inside = inside
		camera.near = 0.03 if inside else 0.1
		_level = view.eyes().basis.get_rotation_quaternion()
	_jolt = move_toward(_jolt, 0.0, dt * 0.12)
	var jolt := Vector3(sin(_time * 53.0), cos(_time * 61.0), 0) * _jolt
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)) if not _auto else Vector2.ZERO
	if inside:
		var rest := OS.get_environment("DH_LOOK").split_floats(",") if _auto else PackedFloat64Array()
		if stick.length() > 0.15:
			_look = _look.lerp(stick * Vector2(2.2, 0.8), 1.0 - exp(-dt * 8.0))
		elif not _dragging:
			_look = _look.lerp(Vector2(rest[0], rest[1]) if rest.size() == 2 else Vector2.ZERO, 1.0 - exp(-dt * 5.0))
		var e := view.eyes()
		var q := e.basis.get_rotation_quaternion()
		_level = _level.slerp(q, 1.0 - exp(-dt * 9.0))
		if _level.angle_to(q) > 0.12:
			_level = q.slerp(_level, 0.12 / _level.angle_to(q))
		camera.transform = Transform3D(Basis(_level) * Basis(Vector3.UP, -_look.x) * Basis(Vector3.RIGHT, _look.y - 0.09), e.origin + jolt * 0.4)
		camera.fov = 72.0
		return
	if stick.length() > 0.15:
		_orbit += Vector2(stick.x, -stick.y) * dt * 2.0
	_orbit.y = clampf(_orbit.y, -0.05, 1.35)
	var b := view.basis
	_yaw = lerp_angle(_yaw, atan2(-b.z.x, b.z.z), 1.0 - exp(-dt * 2.6))
	if _mid.distance_to(view.position) < 5.0:
		# the camera does not go up and down with the hull, so one sees how it works on its springs
		var y := lerpf(_mid.y, view.position.y, 1.0 - exp(-dt * 3.2))
		_mid = _mid.lerp(view.position, 1.0 - exp(-dt * 9.0))
		_mid.y = y
	else:
		_mid = view.position
	_aside = lerpf(_aside, _side if sim.tied() and cam_mode == 0 else 0.0, 1.0 - exp(-dt * 1.8))
	var side := _orbit.x + 0.50 * _aside
	var up := _orbit.y + 0.14 * absf(_aside)
	var far := _far
	var aim := _mid + Vector3(0, 0.35, 0)
	if cam_mode == 1:                       # low beside the right track, where the mud is kneaded
		side += -0.80
		up = up - 0.10
		far *= 0.48
		aim = _mid + b.x * 1.0 + Vector3(0, -0.25, 0)
	var way := _yaw + side
	var eye := aim + Vector3(-sin(way) * cos(up), sin(up), cos(way) * cos(up)) * far
	eye.y = maxf(eye.y, maxf(map.height(eye.x, eye.z), 0.0) + 0.35)
	camera.position = eye + jolt
	camera.look_at(aim + jolt * 0.5)
	camera.fov = 58.0


# --- settings and input -----------------------------------------------------------------------------

func _keep(part: String, key: String, value: Variant) -> void:
	if not _auto:
		_kept.set_value(part, key, value)
		_kept.save(picture_file)


func _use_sky(hour: float, kind: int, lamps: int) -> void:
	Look.lamps = lamps
	if hour != picture.hour or kind != picture.weather:
		picture.set_sky(hour, kind)
	_keep("bog", "hour", hour)
	_keep("bog", "weather", kind)
	_keep("bog", "lamps", lamps)
	desk.refresh()


func _use_picture(kind: int) -> void:
	picture.use(kind)
	_keep("picture", "mode", kind)
	desk.refresh()


func _asked(what: String) -> void:
	match what:
		"clear":
			map.work.clear()
			ground.forget()
			hud.say("Колеи затянуло")
		"again":
			next = 0
			ride = 0.0
			view.dash.done.clear()
			view.dash.note(0)
			_place(BogMap.START.x, BogMap.START.y, BogMap.START.z)
			hud.say("Начато заново")
		"buggy":
			_change_vehicle()
			return
	_toggle_desk()


func _change_vehicle() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _toggle_desk() -> void:
	_dragging = false
	desk.visible = not desk.visible
	desk.refresh()


func _winch() -> void:
	if sim.tied():
		sim.loose()
		hud.say("Трос отпущен")
		return
	var ahead := -sim.basis.z
	if cam_mode != 2:                      # where the player looks, as long as it is ahead
		var c := -camera.global_basis.z
		if Vector3(c.x, 0, c.z).normalized().dot(Vector3(ahead.x, 0, ahead.z).normalized()) > 0.3:
			ahead = c
	var tree := trees.anchor(sim.bow(), ahead, CrawlerSim.WINCH_LONG)
	if tree == null:
		# out in the open the anchor is dug in
		var way := Vector3(ahead.x, 0, ahead.z).normalized()
		for far: float in [30.0, 24.0, 18.0, 36.0]:
			var q := sim.bow() + way * far
			if q.x > 4.0 and q.z > 4.0 and q.x < BogMap.SIZE - 4.0 and q.z < BogMap.SIZE - 4.0 and map.height(q.x, q.z) > 0.2:
				_trunk = 0.0
				sim.tie(Vector3(q.x, map.height(q.x, q.z) + 0.15, q.z))
				_step_aside()
				sim.reeling = true
				sound.shot("shift", 0.4, 0.5)
				hud.say("Деревьев нет, трос на якоре, %d м" % roundi(sim.rope))
				return
		hud.say("Впереди не за что зацепиться")
		return
	_trunk = tree.r
	sim.tie(Vector3(tree.x, tree.y + 0.7, tree.z))
	_step_aside()
	sim.reeling = true
	sound.shot("shift", 0.4, 0.5)
	hud.say("Трос на дереве, %d м" % roundi(sim.rope))


## Which side to look from: where the cable leaves the hull, and with no branches before the eye.
func _step_aside() -> void:
	var off := (sim.hook - sim.pos).normalized().dot(sim.basis.x)
	var best := INF
	for one: float in [1.0, -1.0]:
		var way := _yaw + _orbit.x + 0.50 * one
		var eye := sim.pos + Vector3(-sin(way), 0, cos(way)) * _far
		var cost := trees.near(eye, 3.2).size() + 2.5 * clampf(off * one / 0.2, 0.0, 1.0)
		if cost < best:
			best = cost
			_side = one


func _mouse() -> void:
	var want := Input.MOUSE_MODE_CAPTURED if _dragging else Input.MOUSE_MODE_VISIBLE if _pointer_away else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want
	pointer.live(desk.glove() if desk.visible else "")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer_away = true
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_pointer_away = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_dragging = false


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _fills_screen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _fill_screen(on: bool) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED


func _keep_window() -> void:
	if not _auto and _kept.get_value("window", "full", false) != _fills_screen():
		_keep("window", "full", _fills_screen())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		_fill_screen(not _fills_screen())
		return
	if not ready_:
		return
	if event is InputEventMouseButton and not waiting():
		match event.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT: _dragging = event.pressed
			MOUSE_BUTTON_WHEEL_UP: _far = maxf(_far * 0.92, 5.0)
			MOUSE_BUTTON_WHEEL_DOWN: _far = minf(_far * 1.08, 24.0)
	elif event is InputEventMouseMotion and _dragging:
		var by: Vector2 = event.relative * 0.0035
		if cam_mode == 2:
			_look = (_look + Vector2(by.x, -by.y)).clamp(Vector2(-2.6, -0.95), Vector2(2.6, 0.6))
		else:
			_orbit += by
	elif event is InputEventKey and event.pressed and not event.echo:
		_pressed(event.physical_keycode)
	elif event is InputEventJoypadButton and event.pressed:
		var same := {JOY_BUTTON_Y: KEY_C, JOY_BUTTON_B: KEY_R, JOY_BUTTON_BACK: KEY_TAB, JOY_BUTTON_X: KEY_G, JOY_BUTTON_DPAD_DOWN: KEY_L, JOY_BUTTON_DPAD_UP: KEY_O,
			JOY_BUTTON_RIGHT_STICK: KEY_F, JOY_BUTTON_RIGHT_SHOULDER: KEY_E, JOY_BUTTON_LEFT_SHOULDER: KEY_Q, JOY_BUTTON_DPAD_LEFT: KEY_M}
		if same.has(event.button_index):
			_pressed(same[event.button_index])


func _pressed(k: Key) -> void:
	if waiting():
		if k in [KEY_TAB, KEY_ESCAPE]:
			_toggle_desk()
		return
	match k:
		KEY_TAB: _toggle_desk()
		KEY_C:
			cam_mode = (cam_mode + 1) % CAMERAS.size()
			_orbit = Vector2(0.0, 0.20)
			_far = 8.4
			hud.say("Камера " + CAMERAS[cam_mode])
		KEY_G: _winch()
		KEY_F:
			view.glass.running = not view.glass.running
		KEY_L: hud.want_sheet = not hud.want_sheet
		KEY_R: _set_free()
		KEY_M:
			sim.manual = not sim.manual
			hud.say("Коробка: ручная, E и Q" if sim.manual else "Коробка: автомат")
		KEY_E:
			if sim.manual: sim.set_gear(1 if sim.gear < 0 else mini(sim.gear + 1, 4))
		KEY_Q:
			if sim.manual: sim.set_gear(-1 if sim.gear <= 1 else sim.gear - 1)
		KEY_O:
			_use_sky(picture.hour, picture.weather, 2 if Look.lamps_on() else 1)
			hud.say("Фары включены" if Look.lamps_on() else "Фары выключены")
		KEY_P:
			_use_picture(1 - picture.mode)
			hud.say("Картинка: " + Look.NAMES[picture.mode].to_lower())
		KEY_V: sound.muted = not sound.muted
		KEY_J: _change_vehicle()
		KEY_F1: hud.help = not hud.help
		KEY_ESCAPE:
			if hud.want_sheet or hud.help:
				hud.want_sheet = false
				hud.help = false
			elif _fills_screen():
				_fill_screen(false)


## For the self-check: counts frames and saves the picture.
func _picture(dt: float) -> void:
	if _time > 3.0:
		_frames += 1
		_worst = maxf(_worst, dt)
		_late += int(dt > 0.025)
	if _shot != "" and _time > maxf(float(OS.get_environment("DH_TIME")), 1.0):
		var path := _shot
		_shot = ""
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT %s at %.0f, %.1f km/h, gear %s, sunk %.2f, fps %.0f, worst %.0f ms, late %d, graphics %.1f ms at %.2f, physics %.2f ms" % [path.get_file(), _pilot.at if _pilot else 0.0, sim.vx * 3.6, sim.gear_label(), sim.sunk,
				_frames / maxf(_time - 3.0, 0.01), _worst * 1000.0, _late, picture.gpu * 1000.0, get_viewport().scaling_3d_scale, _spent * 1000.0])
		get_tree().quit()


func _exit_tree() -> void:
	if _work:
		_work.wait_to_finish()
