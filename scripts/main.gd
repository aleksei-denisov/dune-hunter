extends Node3D
## Game flow: input, fixed-step physics, camera, moving origin.

const REBASE := 1024.0        # m from the local origin before it moves along
const CAMERAS := ["сзади", "дальняя", "из кабины"]

var field: WorldField
var sim: BuggySim
var view: BuggyView
var terrain: Terrain
var effects: SandEffects
var trample: Trample
var prints: Prints
var sound: BuggySound
var hud: Hud
var relief: Relief
var trip := MapView.Trip.new()
var navigator: Navigator
var paper: BigMap
var pointer := Shop.Pointer.new()
var signs: WorldHud
var weather := Weather.new()
var proving: Proving
var goggles := ColorRect.new()
var cracks := Cracks.new()
var glass: Lens                    # what sticks to them
var _dry_glass: Shader
var _wet_glass := Shader.new()     # the same with drops, needs a copy of the screen
var picture: Look
var _pointer_away := false         # over the title bar or another window
var _kept := ConfigFile.new()       # what the player chose about the picture
var _eye := CameraAttributesPractical.new()
var camera: Camera3D
var garage: Garage
var setups_file := "user://setups.json"
var picture_file := "user://picture.cfg"
var wheel := SteeringWheel.new()
var _road: RoadDriver
var cam_mode := 0
var _steer := 0.0
var _gas := 0.0               # how deep the keys hold the pedals: a foot takes a moment
var _stop := 0.0
var _cam_dir := Vector3.FORWARD
var _cam_y := 0.0
var _shake := 0.0
var _cam_rate := 9.0          # how closely the camera follows up and down
var _bob := 0.0               # m, the camera dips when the buggy lands
var _bob_v := 0.0
var _pull := 0.0              # m, it falls back under acceleration
var _look := Vector2.ZERO     # rad, the player looks around in the cabin: right, up
var _dragging := false
var _level := Quaternion.IDENTITY   # the head keeps level a moment longer than the car
var _was_inside := false
var _seen_from := Vector3.ZERO      # the camera one frame ago
# self-check: DH_SHOT=file.png DH_TIME=8 DH_CAM=0 DH_AT=x,z drives by itself and saves a picture
var _shot := OS.get_environment("DH_SHOT")
# DH_REGION=0..5 starts in that country, DH_ROAD=kind,region on the nearest road there (1 dirt, 2 asphalt; region -1 = any; a third
# number starts that many metres before the end of the road), DH_MAP=1 unfolds the paper map, DH_GOAL=x,z sets a goal (m from the start)
# DH_LOOK=right,up (rad) turns the head in the cabin, DH_DUST=0..1 starts dirty, DH_MUD=0..1 muddy
# DH_HOUR=0..24, DH_WEATHER=0..4 (see Look.WEATHER)
# DH_GARAGE=tab,test opens the setup screen, DH_SET=key:value,... changes something there
var _auto := OS.get_environment("DH_SHOT") != "" or OS.get_environment("DH_AUTO") != ""
var _time := 0.0
var _frames := 0
var _worst := 0.0
var _coarse := 0           # frames without the finest ground under the buggy


func _ready() -> void:
	field = WorldField.new()
	WorldField.stains()        # now, so the first rain does not stutter
	sim = BuggySim.new(BuggyParams.load_json("res://data/vehicles/buggy.json"), field)
	var store := SetupStore.new(sim.p, Garage.keys(), setups_file if not _auto else "user://setups_auto.json", Garage.limits())
	store.load_current(sim.p)
	sim.rebuild()
	sim.harm = Damage.new(Damage.OFF)
	garage = Garage.new(sim, store)
	garage.done.connect(_toggle_garage)
	garage.look_wanted.connect(_use_picture)
	garage.choice_wanted.connect(_use_choice)
	garage.sky_wanted.connect(_use_sky)
	garage.living_wanted.connect(_let_live)
	garage.wash_wanted.connect(_wash)
	garage.mend_wanted.connect(_mend)
	garage.harm_wanted.connect(_use_harm)
	garage.strength_wanted.connect(_strengthen)
	picture = Look.new()
	if not _auto:
		_kept.load(picture_file)
		if _kept.get_value("window", "full", false):
			_fill_screen(true)
	sim.harm.level = int(OS.get_environment("DH_HARM")) if _auto else clampi(int(_kept.get_value("damage", "level", Damage.REAL)), 0, 2)
	if not _auto:
		for part in sim.harm.strength:
			var times = _kept.get_value("strength", part, 1.0)
			if _kept.has_section_key("strength", part) and not _kept.has_section_key("strength", "made") and (times is float or times is int):
				times /= Damage.MADE[part]            # written when 100 % was weaker
			sim.harm.strengthen(part, times)
			_kept.set_value("strength", part, sim.harm.strength[part])
		_kept.set_value("strength", "made", 2)
	var broken = _kept.get_value("damage", "state", {})
	if not _auto and sim.harm.level != Damage.OFF and broken is Dictionary:
		sim.harm.unpack(broken)
		sim.rebuild()
	picture.wants = Look.SETS[clampi(int(OS.get_environment("DH_PIC")) if _auto else int(_kept.get_value("picture", "mode", 0)), 0, 1)].duplicate()
	if not _auto:
		for what in picture.wants:
			picture.wants[what] = clampi(int(_kept.get_value("picture", what, picture.wants[what])), 0, Look.CHOICES[what].size() - 1)
		picture.step = clampi(int(_kept.get_value("picture", "step", 2)), 0, Look.STEPS.size() - 1)     # where the last ride ended
	picture.fixed = _auto and OS.get_environment("DH_PACE") == ""
	picture.hour = float(OS.get_environment("DH_HOUR")) if OS.get_environment("DH_HOUR") != "" else float(_kept.get_value("sky", "hour", Look.AFTERNOON))
	picture.weather = int(OS.get_environment("DH_WEATHER")) if _auto else int(_kept.get_value("sky", "weather", 0))
	Look.lamps = int(_kept.get_value("sky", "lamps", 0))
	picture.roams = bool(_kept.get_value("sky", "roams", false))
	picture.pace_of_day = clampi(int(_kept.get_value("sky", "pace", 0)), 0, Look.PACE.size() - 1)
	add_child(picture)
	garage.picture = picture
	garage.window_is = func(what: String) -> int: return int(hud.counting if what == "counter" else _fills_screen())
	add_child(weather)
	terrain = Terrain.new(field)
	add_child(terrain)
	picture.changed.connect(func(): terrain.thin(picture.wants.grass == 0))
	terrain.thin(picture.wants.grass == 0)
	relief = Relief.new(field)
	proving = Proving.new(terrain._material)
	add_child(proving)
	garage.proving = proving
	view = BuggyView.new(sim)
	view.harm = sim.harm
	view.mended.connect(_repaired)
	add_child(view)
	trample = Trample.new(sim)
	add_child(trample)
	terrain.plants.set_shader_parameter("trample", trample.get_texture())
	prints = Prints.new(sim, view.grain)
	add_child(prints)
	terrain._material.set_shader_parameter("prints_near", prints.near.get_texture())
	terrain._material.set_shader_parameter("prints_far", prints.far.get_texture())
	effects = SandEffects.new(sim, view.grain)
	add_child(effects)
	sound = BuggySound.new()
	add_child(sound)
	camera = Camera3D.new()
	camera.near = 0.1
	_eye.dof_blur_near_distance = 0.16
	_eye.dof_blur_near_transition = 0.12
	camera.far = 7000.0
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	goggles.set_anchors_preset(Control.PRESET_FULL_RECT)
	goggles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lens := ShaderMaterial.new()
	_dry_glass = load("res://scripts/game/goggles.gdshader")
	_wet_glass.code = _dry_glass.code.replace("shader_type canvas_item;", "shader_type canvas_item;\n#define RAIN")
	lens.shader = _dry_glass
	glass = Lens.new(view.grain)
	add_child(glass)
	view.washed.connect(glass.clean)
	view.struck.connect(func(kind: int): sound.shot(["nuts", "hammer"][kind], 0.5, 1.0))
	goggles.material = lens
	goggles.hide()
	layer.add_child(cracks)       # under the dirt
	layer.add_child(goggles)
	navigator = Navigator.new(relief, trip, sim)
	add_child(navigator)
	view.gauges.mount(navigator.get_texture())
	signs = WorldHud.new(sim, trip)
	add_child(signs)
	layer.add_child(signs.flat)
	hud = Hud.new(sim)
	hud.counting = bool(_kept.get_value("picture", "counter", true)) and not _auto
	layer.add_child(hud)
	paper = BigMap.new(relief, trip, sim)
	paper.carried.connect(_carry)
	layer.add_child(paper)
	layer.add_child(garage)
	layer.add_child(pointer)
	cam_mode = int(OS.get_environment("DH_CAM"))
	var at := OS.get_environment("DH_AT").split_floats(",")
	if at.size() == 2:
		_spawn(at[0], at[1])
	elif OS.get_environment("DH_ROAD") != "":
		var r := OS.get_environment("DH_ROAD").split_floats(",")
		_start_on_road(int(r[0]), int(r[1]), r[2] if r.size() > 2 else 0.0)
	elif OS.get_environment("DH_REGION") != "":
		var kind := int(OS.get_environment("DH_REGION"))
		var heart := field.find_region(kind, 0, 0)
		_spawn(heart.x, heart.y)
	else:
		_start_on_road()
	if OS.get_environment("DH_MAP") != "":
		paper.toggle()
	if OS.get_environment("DH_GOAL") != "":
		var g := OS.get_environment("DH_GOAL").split_floats(",")
		trip.goal = Vector2(sim.world_x() + g[0], sim.world_z() + g[1])
	if OS.get_environment("DH_GARAGE") != "":
		var want := OS.get_environment("DH_GARAGE").split(",")
		_toggle_garage()
		garage._tabs.current_tab = int(want[0])
		for c in OS.get_environment("DH_SET").split(",", false):
			sim.p.set(c.get_slice(":", 0), float(c.get_slice(":", 1)))
			garage._changed(c.get_slice(":", 0))
		garage.refresh()
		if want.size() > 1:
			garage._run_test(want[1])


## The nearest road to the middle of the world.
func _start_on_road(kind := RoadNet.ASPHALT, region := -1, before_end := 0.0) -> void:
	var found := field.find_road(0, 0, kind, region)
	if found.is_empty():
		_spawn(0, 0)
		return
	_road = RoadDriver.new(field, found[0], found[0].length - before_end if before_end > 0.0 else found[1])
	var at := _road.point()
	_place(at.x, at.y, _road.heading())


## To the goal set on the map.
func _carry(at: Vector2) -> void:
	if at == Vector2.INF:
		return
	paper.toggle()
	if trip.has_goal() and trip.goal.distance_to(at) < 300.0:
		trip.goal = Vector2.INF
	_spawn(at.x, at.y)


## The setup screen or the paper map is open: the game waits.
func waiting() -> bool:
	return garage.visible or paper.visible


func _next_region() -> void:
	var here := field.region_at(sim.world_x(), sim.world_z())
	var at := field.find_region((here + 1) % 6, sim.world_x(), sim.world_z())
	_spawn(at.x, at.y)


## Put the buggy on firm, fairly level sand near the given point.
func _spawn(x: float, z: float) -> void:
	var at := field.level_spot(x, z)
	_place(at.x, at.y, 1.2)


func _place(x: float, z: float, heading: float) -> void:
	sim.place(x, z, heading, 0.15)
	terrain.origin_x = sim.origin_x
	terrain.origin_z = sim.origin_z
	terrain.rebase(0, 0)
	effects._rut_node.position = Vector3(-sim.origin_x, 0, -sim.origin_z)
	effects._last = [null, null, null, null]
	wheel.reset()
	_steer = 0.0
	view.snap()
	_cam_dir = -sim.basis.z
	_cam_y = sim.pos.y
	_camera(1.0)


func _physics_process(dt: float) -> void:
	if garage.visible:
		proving.step(dt)
		return
	if terrain.ready_ratio() == 0.0 or paper.visible:
		return
	var gas := 0.0
	var stop := 0.0
	var hand := 0.0
	var turn := 0.0
	if _auto:
		gas = 1.0 if sim.vx < 20.0 else 0.0
		if _road:
			gas = 1.0 if sim.vx < minf(26.0, _road.safe_speed(sim)) else 0.0
			turn = _road.steer(sim)
		else:
			turn = clampf(wrapf(1.2 + 0.35 * sin(_time * 0.5) - sim.heading(), -PI, PI) * 2.0, -1, 1)
	else:
		var full := 0.5 if _key(KEY_SHIFT) else 1.0
		var want := full if _key(KEY_W) or _key(KEY_UP) else 0.0
		_gas = move_toward(_gas, want, dt * (2.8 if want > _gas else 6.0))
		want = full if _key(KEY_S) or _key(KEY_DOWN) else 0.0
		_stop = move_toward(_stop, want, dt * (4.5 if want > _stop else 9.0))
		gas = maxf(_gas, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
		stop = maxf(_stop, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
		hand = 1.0 if _key(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_A) else 0.0
		turn = (1.0 if _key(KEY_D) or _key(KEY_RIGHT) else 0.0) - (1.0 if _key(KEY_A) or _key(KEY_LEFT) else 0.0)
	# keys are on / off, hands are not
	_steer = move_toward(_steer, turn, dt * (5.0 if turn == 0.0 or turn * _steer < 0.0 else 2.8))
	var steer_in := _steer
	var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(stick) > 0.12:
		steer_in = signf(stick) * pow((absf(stick) - 0.12) / 0.88, 1.4)
	# automatic gearbox: holding the brake at a standstill goes into reverse
	if not sim.manual_gears:
		if sim.gear > 0 and stop > 0.1 and gas < 0.1 and sim.vx < 0.5:
			sim.set_reverse(true)
		elif sim.gear < 0 and gas > 0.1:
			sim.set_reverse(false)
		if sim.gear < 0:
			var g := gas
			gas = stop
			stop = g
	sim.handbrake = hand
	view.remember()
	var before := sim.pos
	var angle := 0.0
	if sim.p.real_steering and not _auto:
		# hands on the wheel only while a key or the stick is used
		var stick_used := steer_in != _steer
		angle = wheel.update(sim, steer_in if stick_used else turn, not stick_used, dt)
	else:
		angle = HandSteer.angle(sim, steer_in)
	field.wet = Look.wet
	sim.step(dt, gas, stop, angle)
	hud.distance += (sim.pos - before).length()
	if sim.landing > 2.0:
		_shake = minf(sim.landing * 0.007, 0.07)
		_bob_v -= minf(sim.landing, 12.0) * 0.45
		effects.burst(sim.landing)
	elif sim.bottomed > 1.5:      # the driver feels the bump stops too
		_shake = maxf(_shake, minf(sim.bottomed * 0.006, 0.045))
	if absf(sim.pos.x) > REBASE or absf(sim.pos.z) > REBASE:
		_rebase(roundf(sim.pos.x), roundf(sim.pos.z))


func _rebase(dx: float, dz: float) -> void:
	sim.rebase(dx, dz)
	view.rebase(dx, dz)
	terrain.rebase(dx, dz)
	effects.rebase(dx, dz)
	camera.position -= Vector3(dx, 0, dz)
	picture.film.shift += Vector3(dx, 0, dz)
	_seen_from -= Vector3(dx, 0, dz)
	weather.rebase(dx, dz)


func _process(dt: float) -> void:
	_time += dt
	_mouse()
	_keep_window()
	if garage.visible:
		var wet := view.washing >= 0.0
		var mending := view.mending >= 0.0
		garage.spanner.busy = mending
		sound.still = move_toward(sound.still, float(mending), dt * 4.0)
		if proving.hold and not wet and not mending and view.dripped():
			proving.hold = false
			proving.restart()
		garage.hose.busy = wet
		sound.hose = move_toward(sound.hose, float(wet), dt * (4.0 if wet else 1.5))
		sound.struck = move_toward(sound.struck, float(wet and view.washer.hit), dt * 9.0)
		proving.frame(dt, camera, Vector2(Garage.PANEL / garage.size.x, (Garage.LOW - Garage.HEAD) / garage.size.y))
		sound.update(proving.now.sim, dt)
		_air(dt, proving.now.sim.vel)
		terrain.update(sim.world_x(), sim.world_z())
		picture.develop(-1)
		await _picture(dt)
		return
	sound.hose = 0.0
	sound.still = 0.0
	hud.report(sim.harm.news)
	sim.harm.outside = 22.0 + 10.0 * cos((picture.hour - 15.0) / 24.0 * TAU) - 7.0 * Look.rain
	if not paper.visible:
		picture.go_on(dt)
	view.draw(Engine.get_physics_interpolation_fraction())
	view.live(dt)
	terrain.update(sim.world_x(), sim.world_z())
	effects.update()
	_bend_grass(dt)
	sound.update(sim, dt)
	_camera(dt)
	_air(dt, sim.vel)
	hud.clean = cam_mode == 2
	hud.busy = paper.visible
	get_viewport().disable_3d = paper.visible        # nothing to draw behind the map
	hud.dirty = cam_mode == 2 and view.driver.wiping < 0.0 and maxf(view.driver.goggles, view.driver.clods) > 0.5
	hud.enter(WorldField.NAMES[field.region_at(sim.world_x(), sim.world_z())])
	hud.update(dt)
	var here := Vector2(sim.world_x(), sim.world_z())
	trip.note(here)
	signs.live(dt, camera, view.position, cam_mode != 2 and not paper.visible, 1.0 if cam_mode == 0 else 1.75, field)
	navigator.face.country = hud.region
	navigator.live(dt)
	paper.update(dt)
	if paper.visible:
		relief.update(paper.sheet.middle, paper.sheet.size.length() * 0.5 * paper.sheet.metres, 5)
	else:
		relief.update(here, 4000.0, 1)
	picture.develop(int(cam_mode != 2))
	if not paper.visible:
		picture.pace(dt, sim.speed() < 0.5)
	await _picture(dt)


## Rain, dust and fog around the camera. vel = of the buggy, for a frame in which the camera jumped.
func _air(dt: float, vel: Vector3) -> void:
	var went := (camera.position - _seen_from) / maxf(dt, 0.001)
	_seen_from = camera.position
	weather.live(dt, camera.position, went if went.length() < 90.0 else vel, view.beam())


## The hose in the setup: the buggy stands still under it.
func _wash() -> void:
	if view.mending >= 0.0:
		return
	if view.washing >= 0.0:
		view.wash()                # hurry up
		return
	proving.restart()
	proving.hold = true
	view.wash()


var _marked := []             # on the sheet, when the spanner was taken


## The spanner in the setup: up on the jack, and what is ticked on the sheet is replaced, or everything.
func _mend() -> void:
	if view.washing >= 0.0:
		return
	if view.mending < 0.0:
		if sim.harm.is_whole():
			garage._say("Чинить нечего: всё цело.")
			return
		proving.restart()
		proving.hold = true
		_marked = garage.sheet.take()
	view.mend(_marked)


func _repaired() -> void:
	sim.harm.news.clear()
	sim.rebuild()
	proving.fit()
	var left := sim.harm.faults().size()
	garage._say("Готово: багги как новый." if left == 0 else "Готово, отмеченное починено. Осталось неисправностей: %d." % left)


func _use_harm(level: int) -> void:
	sim.harm.level = level
	if level == Damage.OFF:
		sim.harm.mend_all()
		sim.rebuild()
		view.wreck.clear()
		proving.fit()
	if not _auto:
		_kept.set_value("damage", "level", level)
		_kept.save(picture_file)


func _strengthen(part: String, times: float) -> void:
	sim.harm.strengthen(part, times)
	if not _auto:             # written to the file with the rest when the game ends
		_kept.set_value("strength", part, sim.harm.strength[part])


## Whether the weather and the hours go on by themselves.
func _let_live(roams: bool, pace: int) -> void:
	picture.roams = roams
	picture.pace_of_day = pace
	if not _auto:
		_kept.set_value("sky", "roams", roams)
		_kept.set_value("sky", "pace", pace)
		_kept.save(picture_file)


## The time of day, the weather, the lamps: see Look.
func _use_sky(hour: float, kind: int, lamps: int) -> void:
	Look.lamps = lamps
	if hour != picture.hour or kind != picture.weather or not picture.settled():
		picture.set_sky(hour, kind)
	if not _auto:
		_kept.set_value("sky", "hour", hour)
		_kept.set_value("sky", "weather", kind)
		_kept.set_value("sky", "lamps", lamps)
		_kept.save(picture_file)


func _next_lamps() -> void:
	# the key means the light, not the setting: what burns goes out, what is dark goes on
	_use_sky(picture.hour, picture.weather, 2 if Look.lamps_on() else 1)
	garage.refresh()
	hud.say("Фары включены" if Look.lamps_on() else "Фары выключены")


func _use_picture(kind: int) -> void:
	picture.use(kind)
	garage.refresh()
	hud.say("Картинка: " + Look.NAMES[kind].to_lower())
	_keep_picture()


## One choice of the graphics page: see Look.CHOICES, and "counter" and "full" for the window.
func _use_choice(what: String, i: int) -> void:
	match what:
		"counter": hud.counting = i == 1
		"full": _fill_screen(i == 1)
		_: picture.want(what, i)
	_keep_picture()


func _keep_picture() -> void:
	if _auto:
		return
	_kept.set_value("picture", "mode", maxi(picture.mode, 0))
	for what in picture.wants:
		_kept.set_value("picture", what, picture.wants[what])
	_kept.set_value("picture", "step", picture.step)
	_kept.set_value("picture", "counter", hud.counting)
	_kept.save(picture_file)


## For the self-check: counts frames and saves the picture.
func _picture(dt: float) -> void:
	if _time > 4.0:
		_frames += 1
		_worst = maxf(_worst, dt)
		_coarse += int(not terrain.is_fine(sim.world_x(), sim.world_z()))
	if _shot != "" and _time > maxf(float(OS.get_environment("DH_TIME")), 1.0):
		var path := _shot
		_shot = ""
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT %s  %.0f m, %.0f km/h, fps %.0f, worst frame %.0f ms, graphics %.1f ms at %.2f, tiles %d (%.0f%% ready), coarse ground under the wheels in %d frames of %d" % [path, hud.distance, sim.vx * 3.6,
				_frames / maxf(_time - 4.0, 0.01), _worst * 1000.0, picture.gpu * 1000.0, get_viewport().scaling_3d_scale, terrain._tiles.size(), terrain.ready_ratio() * 100.0, _coarse, _frames])
		get_tree().quit()


## The grass shader has to know where the buggy is and what it has run over.
func _bend_grass(dt: float) -> void:
	trample.update(dt)
	prints.update(dt, terrain._material)
	effects.fade_ruts(terrain._material.get_shader_parameter("prints_middle"))
	var way := Vector2(sim.vel.x, sim.vel.z)
	var nose := Vector2(-sim.basis.z.x, -sim.basis.z.z)
	terrain.plants.set_shader_parameter("heading", way.normalized() if way.length() > 0.5 else nose.normalized())
	terrain.plants.set_shader_parameter("origin", Vector2(fposmod(sim.origin_x, Trample.SPAN), fposmod(sim.origin_z, Trample.SPAN)))
	terrain.plants.set_shader_parameter("to_car", view.to_car)


func _camera(dt: float) -> void:
	var at := view.position
	var inside := cam_mode == 2
	if inside != _was_inside:
		_was_inside = inside
		view.driver.from_inside(inside)
		goggles.visible = inside
		cracks.visible = inside
		camera.near = 0.03 if inside else 0.1
		camera.attributes = _eye if inside else null
		_level = view.driver.eyes().basis.get_rotation_quaternion()
		_let_go()
	if inside:
		_from_inside(dt)
		return
	# look where it moves more than where it points, so slides can be seen
	var flat := Vector3(sim.vel.x, 0, sim.vel.z)
	var nose := Vector3(-sim.basis.z.x, 0, -sim.basis.z.z)
	var want := nose.normalized() if nose.length() > 0.2 else _cam_dir
	if flat.length() > 4.0 and sim.vx > 0.0:
		want = (want + flat.normalized() * 0.9).normalized()
	if want.length() > 0.1:
		_cam_dir = _cam_dir.lerp(want, 1.0 - exp(-dt * 4.0)).normalized() if _cam_dir.dot(want) > -0.99 else want
	# in a jump the camera stays behind, so the climb and the fall can be seen
	_cam_rate = 1.8 if sim.air_time > 0.12 else move_toward(_cam_rate, 9.0, dt * 9.0)
	_cam_y = clampf(lerpf(_cam_y, at.y, 1.0 - exp(-dt * _cam_rate)), at.y - 2.2, at.y + 2.2)
	var step := minf(dt, 0.03)
	_bob_v += (-190.0 * _bob - 10.0 * _bob_v) * step
	_bob += _bob_v * step
	_pull = lerpf(_pull, clampf(-sim.accel.z * 0.06, -0.5, 0.7), 1.0 - exp(-dt * 3.0))
	var far := (6.0 if cam_mode == 0 else 11.0) + _pull
	var eye := Vector3(at.x, _cam_y, at.z) - _cam_dir * far + Vector3.UP * (1.0 if cam_mode == 0 else 3.4)
	eye.y = maxf(eye.y, field.height(sim.origin_x + eye.x, sim.origin_z + eye.z) + 0.8)
	_shake = move_toward(_shake, 0.0, dt * 0.5)
	eye += Vector3(sin(_time * 47.0) * _shake, cos(_time * 59.0) * _shake + _bob, 0)
	camera.position = eye
	camera.look_at(Vector3(at.x, lerpf(_cam_y, at.y, 0.45) + 0.55 + _bob * 0.5, at.z) + _cam_dir * 2.0)
	camera.fov = lerpf(58.0, 72.0, smoothstep(5.0, 38.0, sim.speed()))


## Through the driver's eyes. The head rides with the body, the gaze stays steadier than the car.
func _from_inside(dt: float) -> void:
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.15:
		_look = _look.lerp(stick * Vector2(2.4, 0.8), 1.0 - exp(-dt * 8.0))
	elif not _dragging:
		var rest := OS.get_environment("DH_LOOK").split_floats(",") if _auto else PackedFloat64Array()
		if _auto and OS.get_environment("DH_WIPE") != "" and _time > float(OS.get_environment("DH_TIME")) - float(OS.get_environment("DH_WIPE")) and _shot != "":
			view.driver.wipe()
		_look = _look.lerp(Vector2(rest[0], rest[1]) if rest.size() == 2 else Vector2.ZERO, 1.0 - exp(-dt * 7.0))
	var d := view.driver
	d.look = _look
	var e := d.eyes()
	var q := e.basis.get_rotation_quaternion()
	_level = _level.slerp(q, 1.0 - exp(-dt * 13.0))
	if _level.angle_to(q) > 0.20:           # not in a roll over
		_level = q.slerp(_level, 0.20 / _level.angle_to(q))
	camera.transform = Transform3D(Basis(_level) * Basis(Vector3.UP, -_look.x) * Basis(Vector3.RIGHT, _look.y), e.origin)
	_shake = move_toward(_shake, 0.0, dt * 0.5)
	camera.fov = lerpf(69.0, 76.0, smoothstep(5.0, 38.0, sim.speed()))
	var lens := goggles.material as ShaderMaterial
	lens.shader = _wet_glass if Look.rain > 0.0 or d.water > 0.01 else _dry_glass
	lens.set_shader_parameter("film", d.goggles)
	lens.set_shader_parameter("slip", d.slip())
	cracks.much = sim.harm.visor
	cracks.slip = d.slip()
	cracks.light = Look.day
	# what touches the goggles is too near for the eye to be sharp
	d.muted = sound.muted
	var near := d.near()
	_eye.dof_blur_near_enabled = near > 0.01
	_eye.dof_blur_amount = 0.10 * near
	# the glass behind the finger tips is clean, from the right edge on
	var front := 2.0
	if d.wiping > 0.40 and d.wiping < 0.74:
		var half := Driver.LENS * tan(deg_to_rad(camera.fov) * 0.5) * goggles.size.x / maxf(goggles.size.y, 1.0)
		front = 0.5 + 0.5 * (d.rub().x + 0.022) / half
	lens.set_shader_parameter("aspect", goggles.size.x / maxf(goggles.size.y, 1.0))
	lens.set_shader_parameter("rain", minf(Look.rain * (0.75 + 0.35 * d.quick) + 0.6 * d.water, 1.3))
	lens.set_shader_parameter("water", d.water)
	lens.set_shader_parameter("seconds", fmod(_time, 600.0))
	lens.set_shader_parameter("light", Vector3(Look.day.r, Look.day.g, Look.day.b))
	var c := view.dust_color()
	lens.set_shader_parameter("dust_color", Vector3(c.r, c.g, c.b))
	glass.update(dt, d.goggles, d.clods, front, d.quick, c, Look.rain, d.water, d.caked, view.crust_color)
	lens.set_shader_parameter("dirt", glass.picture())
	var to_sun := Look.to_sun
	var facing := -camera.basis.z.dot(to_sun)
	lens.set_shader_parameter("glare", smoothstep(0.3, 0.95, facing) * Look.glare)
	if facing > 0.1:
		lens.set_shader_parameter("sun", camera.unproject_position(camera.position + to_sun * 100.0) / goggles.size)


## The mouse looks around in the cabin while a button is held.
func _drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.pressed and cam_mode == 2:
			_dragging = true
		elif not event.pressed:
			_let_go()
	elif event is InputEventMouseMotion and _dragging:
		_look += Vector2(event.relative.x, -event.relative.y) * 0.0035
		_look = _look.clamp(Vector2(-2.5, -0.95), Vector2(2.5, 0.8))


func _let_go() -> void:
	_dragging = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer_away = true
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_pointer_away = false
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_let_go()


## No pointer while driving, a glove on the map and in the setup.
func _mouse() -> void:
	var want := Input.MOUSE_MODE_CAPTURED if _dragging else Input.MOUSE_MODE_VISIBLE if _pointer_away else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want
	var kind := ""
	if paper.visible:
		kind = paper.glove()
	elif garage.visible:
		kind = garage.glove()
	pointer.live(kind)


## Physical keys, so it works the same with a Russian layout.
func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


## Before the menus see it: F11 fills the screen, everywhere in the game, and Esc leaves it.
## Alt + Enter does the same, Godot itself listens to that.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_F11:
		_fill_screen(not _fills_screen())
	elif event.physical_keycode == KEY_ESCAPE and not waiting() and _fills_screen():
		_fill_screen(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _fills_screen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _fill_screen(on: bool) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED


## However it was switched, the next start looks the same.
func _keep_window() -> void:
	var full := _fills_screen()
	if not _auto and _kept.get_value("window", "full", false) != full:
		_kept.set_value("window", "full", full)
		_kept.save(picture_file)


func _unhandled_input(event: InputEvent) -> void:
	if not waiting():
		_drag(event)
	_keys(event)


func _toggle_garage() -> void:
	if garage.visible:
		view.finish()
		garage.shut(camera)
		for n in [terrain, effects, signs, signs.flat, hud]:
			n.visible = true
		view.snap()
		camera.set_perspective(58.0, 0.1, 7000.0)
		_camera(1.0)
		return
	_let_go()
	paper.hide()
	view.driver.from_inside(false)
	_was_inside = false
	goggles.hide()
	cracks.hide()
	for n in [terrain, effects, signs, signs.flat, hud]:
		n.visible = false
	get_viewport().disable_3d = false
	garage.open(view)


func _toggle_diff(i: int) -> void:
	sim.diff_on[i] = not sim.diff_on[i]
	if garage.visible:
		garage._changed()
	hud.say("%s дифференциал: %s" % [["Передний", "Межосевой", "Задний"][i], "блокировка включена" if sim.diff_on[i] else "открыт"])


func _keys(event: InputEvent) -> void:
	if garage.visible and garage.keys_pressed(event):
		return
	if waiting() and not _still_works(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_R: _place(sim.world_x(), sim.world_z(), sim.heading())
			KEY_C: _next_camera()
			KEY_M: _toggle_gearbox()
			KEY_E: sim.shift_up()
			KEY_Q: sim.shift_down()
			KEY_TAB: _toggle_garage()
			KEY_1: _toggle_diff(0)
			KEY_2: _toggle_diff(1)
			KEY_3: _toggle_diff(2)
			KEY_4:
				sim.p.drivetrain = "AWD" if sim.p.drivetrain == "RWD" else "RWD"
				garage.touch()
				hud.say("Привод: " + Garage.DRIVES[sim.p.drivetrain].to_lower())
			KEY_G:
				sim.p.real_steering = not sim.p.real_steering
				garage.touch()
				hud.say("Руль: реализм" if sim.p.real_steering else "Руль: с помощником")
			KEY_T:
				sim.tc = not sim.tc
				hud.say("Антипробуксовка включена" if sim.tc else "Антипробуксовка выключена")
			KEY_B:
				sim.abs_on = not sim.abs_on
				hud.say("ABS включена" if sim.abs_on else "ABS выключена")
			KEY_H: hud.telemetry = not hud.telemetry
			KEY_V: sound.muted = not sound.muted
			KEY_N: _next_region()
			KEY_L: _toggle_map()
			KEY_P: _use_picture(1 if picture.mode == 0 else 0)
			KEY_J:
				hud.counting = not hud.counting
				_keep_picture()
				garage.refresh()
			KEY_O: _next_lamps()
			KEY_ESCAPE:
				if garage.visible:
					_toggle_garage()
				elif paper.visible:
					_toggle_map()
			KEY_F: view.driver.wipe()
			KEY_F1: hud.help = 0.0 if hud.help > 0.0 else 3600.0
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_Y: _next_camera()
			JOY_BUTTON_RIGHT_STICK: view.driver.wipe()
			JOY_BUTTON_B: _place(sim.world_x(), sim.world_z(), sim.heading())
			JOY_BUTTON_BACK: _toggle_garage()
			JOY_BUTTON_DPAD_DOWN: _toggle_map()
			JOY_BUTTON_DPAD_LEFT: _toggle_diff(0)
			JOY_BUTTON_DPAD_UP: _toggle_diff(1)
			JOY_BUTTON_DPAD_RIGHT: _toggle_diff(2)
			JOY_BUTTON_X: _toggle_gearbox()
			JOY_BUTTON_RIGHT_SHOULDER: sim.shift_up()
			JOY_BUTTON_LEFT_SHOULDER: sim.shift_down()


## Keys that also work while the game waits.
func _still_works(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.physical_keycode in ([KEY_TAB, KEY_ESCAPE, KEY_1, KEY_2, KEY_3, KEY_V] if garage.visible else [KEY_TAB, KEY_ESCAPE, KEY_L, KEY_V])
	if event is InputEventJoypadButton:
		return event.button_index == JOY_BUTTON_BACK or (paper.visible and event.button_index == JOY_BUTTON_DPAD_DOWN)
	return false


func _next_camera() -> void:
	cam_mode = (cam_mode + 1) % CAMERAS.size()
	hud.say("Камера " + CAMERAS[cam_mode])


func _toggle_map() -> void:
	_let_go()
	paper.toggle()


func _toggle_gearbox() -> void:
	sim.manual_gears = not sim.manual_gears
	if not sim.manual_gears and sim.gear == 0:
		sim.gear = 1
	hud.say("Коробка: ручная, E и Q" if sim.manual_gears else "Коробка: автомат")


func _exit_tree() -> void:
	# the next ride goes on at the hour and in the weather in which this one ended
	if not _auto and (picture.roams or picture.pace_of_day > 0):
		_kept.set_value("sky", "hour", picture.hour)
		_kept.set_value("sky", "weather", picture.weather)
		_kept.save(picture_file)
	if not _auto:
		_kept.set_value("picture", "step", picture.step)
		_kept.set_value("damage", "state", sim.harm.pack())
		_kept.save(picture_file)
	relief.finish()
