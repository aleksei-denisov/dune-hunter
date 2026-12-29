extends Node3D
## Game flow: input, fixed-step physics, camera, moving origin.

const REBASE := 1024.0        # m from the local origin before it moves along
const CAMERAS := ["сзади", "дальняя", "из кабины"]

var field: WorldField
var sim: BuggySim
var view: BuggyView
var terrain: Terrain
var effects: SandEffects
var sound: BuggySound
var hud: Hud
var map: MiniMap
var camera: Camera3D
var garage: Garage
var setups_file := "user://setups.json"
var wheel := SteeringWheel.new()
var _road: RoadDriver
var cam_mode := 0
var _steer := 0.0
var _cam_dir := Vector3.FORWARD
var _cam_y := 0.0
var _shake := 0.0
var _cam_rate := 9.0          # how closely the camera follows up and down
var _bob := 0.0               # m, the camera dips when the buggy lands
var _bob_v := 0.0
var _pull := 0.0              # m, it falls back under acceleration
# self-check: DH_SHOT=file.png DH_TIME=8 DH_CAM=0 DH_AT=x,z drives by itself and saves a picture
var _shot := OS.get_environment("DH_SHOT")
# DH_REGION=0..5 starts in that country, DH_ROAD=kind,region on the nearest road there (1 dirt, 2 asphalt; region -1 = any; a third
# number starts that many metres before the end of the road), DH_MAP=0..2 sets the map
# DH_GARAGE=tab opens the setup window and saves it as file.png.garage.png
var _auto := OS.get_environment("DH_SHOT") != "" or OS.get_environment("DH_AUTO") != ""
var _time := 0.0
var _frames := 0
var _worst := 0.0
var _coarse := 0           # frames without the finest ground under the buggy


func _ready() -> void:
	field = WorldField.new()
	sim = BuggySim.new(BuggyParams.load_json("res://data/vehicles/buggy.json"), field)
	var store := SetupStore.new(sim.p, Garage.keys(), setups_file if not _auto else "user://setups_auto.json", Garage.limits())
	store.load_current(sim.p)
	sim.rebuild()
	garage = Garage.new(sim, store)
	garage.window_input.connect(_keys)
	add_child(garage)
	_light()
	terrain = Terrain.new(field)
	add_child(terrain)
	view = BuggyView.new(sim)
	add_child(view)
	effects = SandEffects.new(sim)
	add_child(effects)
	sound = BuggySound.new()
	add_child(sound)
	camera = Camera3D.new()
	camera.far = 7000.0
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new(sim)
	layer.add_child(hud)
	map = MiniMap.new(field, sim)
	layer.add_child(map)
	if OS.get_environment("DH_GARAGE") != "":
		garage.show()
		garage.find_children("*", "TabContainer", true, false)[0].current_tab = int(OS.get_environment("DH_GARAGE"))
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
		map.mode = int(OS.get_environment("DH_MAP"))


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 62, 0)     # low, so the dunes show their shape
	sun.light_color = Color("ffe2b8")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("3f78b8")
	sky_mat.sky_horizon_color = Color("e2c9a4")
	sky_mat.ground_horizon_color = Color("e2c9a4")
	sky_mat.ground_bottom_color = Color("b08a5c")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color("e2c9a4")
	env.fog_density = 0.00042
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


## The nearest road to the middle of the world.
func _start_on_road(kind := RoadNet.ASPHALT, region := -1, before_end := 0.0) -> void:
	var found := field.find_road(0, 0, kind, region)
	if found.is_empty():
		_spawn(0, 0)
		return
	_road = RoadDriver.new(field, found[0], found[0].length - before_end if before_end > 0.0 else found[1])
	var at := _road.point()
	_place(at.x, at.y, _road.heading())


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
	if terrain.ready_ratio() == 0.0:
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
		gas = maxf(1.0 if _key(KEY_W) or _key(KEY_UP) else 0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
		if _key(KEY_SHIFT):
			gas *= 0.5
		stop = maxf(1.0 if _key(KEY_S) or _key(KEY_DOWN) else 0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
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
	sim.step(dt, gas, stop, angle)
	hud.distance += (sim.pos - before).length()
	if sim.landing > 2.0:
		_shake = minf(sim.landing * 0.007, 0.07)
		_bob_v -= minf(sim.landing, 12.0) * 0.45
		effects.burst(sim.landing)
	if absf(sim.pos.x) > REBASE or absf(sim.pos.z) > REBASE:
		_rebase(roundf(sim.pos.x), roundf(sim.pos.z))


func _rebase(dx: float, dz: float) -> void:
	sim.rebase(dx, dz)
	view.rebase(dx, dz)
	terrain.rebase(dx, dz)
	effects.rebase(dx, dz)
	camera.position -= Vector3(dx, 0, dz)


func _process(dt: float) -> void:
	_time += dt
	view.draw(Engine.get_physics_interpolation_fraction())
	terrain.update(sim.world_x(), sim.world_z())
	effects.update()
	sound.update(sim, dt)
	_camera(dt)
	hud.camera_name = CAMERAS[cam_mode]
	hud.enter(WorldField.NAMES[field.region_at(sim.world_x(), sim.world_z())])
	hud.update(dt)
	map.update()
	if _time > 4.0:
		_frames += 1
		_worst = maxf(_worst, dt)
		_coarse += int(not terrain.is_fine(sim.world_x(), sim.world_z()))
	if _shot != "" and _time > maxf(float(OS.get_environment("DH_TIME")), 1.0):
		var path := _shot
		_shot = ""
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		if garage.visible:
			garage.get_texture().get_image().save_png(path + ".garage.png")
		print("SHOT %s  %.0f m, %.0f km/h, fps %.0f, worst frame %.0f ms, tiles %d (%.0f%% ready), coarse ground under the wheels in %d frames of %d" % [path, hud.distance, sim.vx * 3.6,
				_frames / maxf(_time - 4.0, 0.01), _worst * 1000.0, terrain._tiles.size(), terrain.ready_ratio() * 100.0, _coarse, _frames])
		get_tree().quit()


func _camera(dt: float) -> void:
	var at := view.position
	if cam_mode == 2:
		camera.fov = 80.0
		# the driver's head: it nods and sways with the loads
		var l := sim.loose
		camera.transform = view.transform * Transform3D(Basis.from_euler(Vector3(-0.05 + l.z * 0.5, 0, -l.x * 0.5)), Vector3(-0.2 + l.x * 0.6, 0.68 + l.y * 0.6, 0.12 + l.z * 0.6))
		return
	# look where it moves more than where it points, so slides can be seen
	var flat := Vector3(sim.vel.x, 0, sim.vel.z)
	var nose := Vector3(-sim.basis.z.x, 0, -sim.basis.z.z)
	var want := nose.normalized() if nose.length() > 0.2 else _cam_dir
	if flat.length() > 4.0 and sim.vx > 0.0:
		want = (want + flat.normalized() * 0.9).normalized()
	if want.length() > 0.1:
		_cam_dir = _cam_dir.slerp(want, 1.0 - exp(-dt * 4.0)).normalized() if _cam_dir.dot(want) > -0.99 else want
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


## Physical keys, so it works the same with a Russian layout.
func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _unhandled_input(event: InputEvent) -> void:
	_keys(event)


func _toggle_garage() -> void:
	if garage.visible:
		garage.hide()
		return
	garage.refresh()
	# beside the game if the screen has room, so both can be seen
	var main_window := get_window()
	var screen := DisplayServer.screen_get_usable_rect(main_window.current_screen)
	garage.size.y = mini(760, screen.size.y - 60)
	var x := main_window.position.x + main_window.size.x + 8
	garage.position = Vector2i(clampi(x, screen.position.x, maxi(screen.end.x - garage.size.x, screen.position.x)),
			clampi(main_window.position.y, screen.position.y + 30, maxi(screen.end.y - garage.size.y, screen.position.y + 30)))
	garage.show()


func _toggle_diff(i: int) -> void:
	sim.diff_on[i] = not sim.diff_on[i]


## Also gets the keys pressed while the setup window is in front.
func _keys(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_R: _place(sim.world_x(), sim.world_z(), sim.heading())
			KEY_C: cam_mode = (cam_mode + 1) % CAMERAS.size()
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
			KEY_G:
				sim.p.real_steering = not sim.p.real_steering
				garage.touch()
			KEY_T: sim.tc = not sim.tc
			KEY_B: sim.abs_on = not sim.abs_on
			KEY_H: hud.telemetry = not hud.telemetry
			KEY_V: sound.muted = not sound.muted
			KEY_N: _next_region()
			KEY_L: map.next_mode()
			KEY_F1: hud.help = 0.0 if hud.help > 0.0 else 3600.0
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_Y: cam_mode = (cam_mode + 1) % CAMERAS.size()
			JOY_BUTTON_B: _place(sim.world_x(), sim.world_z(), sim.heading())
			JOY_BUTTON_BACK: _toggle_garage()
			JOY_BUTTON_DPAD_LEFT: _toggle_diff(0)
			JOY_BUTTON_DPAD_UP: _toggle_diff(1)
			JOY_BUTTON_DPAD_RIGHT: _toggle_diff(2)
			JOY_BUTTON_X: _toggle_gearbox()
			JOY_BUTTON_RIGHT_SHOULDER: sim.shift_up()
			JOY_BUTTON_LEFT_SHOULDER: sim.shift_down()


func _toggle_gearbox() -> void:
	sim.manual_gears = not sim.manual_gears
	if not sim.manual_gears and sim.gear == 0:
		sim.gear = 1
