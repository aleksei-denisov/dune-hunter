extends SceneTree
## Plays the real scene with key presses. Run:
##   godot --headless --fixed-fps 60 --path . --script res://tests/game_check.gd

## Runs after everything else in a frame and sees what is about to be drawn.
class Probe extends Node:
	var game: Node
	var gap := 0.0
	var cam := 0.0
	func _process(_dt: float) -> void:
		gap = maxf(gap, game.view.position.distance_to(game.sim.pos))
		cam = maxf(cam, game.camera.position.distance_to(game.sim.pos))


var failures := 0
var main: Node


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", msg])
	if not ok:
		failures += 1


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func tap(k: Key) -> void:
	key(k, true)
	await wait(20)
	key(k, false)
	await wait(20)


func wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _run() -> void:
	print("Game with keys")
	main = load("res://scenes/main.tscn").instantiate()
	var file := ProjectSettings.globalize_path("user://test_game_setups.json")
	DirAccess.remove_absolute(file)
	main.setups_file = "user://test_game_setups.json"     # leave the player's own setup alone
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_picture.cfg"))
	main.picture_file = "user://test_picture.cfg"
	root.add_child(main)
	var guard := 0
	while main.terrain.ready_ratio() < 1.0 and guard < 60000:
		await process_frame
		guard += 1
	check(main.terrain.ready_ratio() == 1.0, "world around the buggy is built (%d tiles)" % main.terrain._tiles.size())
	await wait(60)
	var sim: BuggySim = main.sim
	key(KEY_W, true)
	await wait(180)
	check(sim.vx > 5.0, "W drives forward, %.0f km/h" % (sim.vx * 3.6))
	var tracks: Prints = main.prints
	var car_at := Vector2(sim.world_x(), sim.world_z())
	var marked := 0
	for t in tracks._last:
		marked += int(t != null and t.run > 3.0 and car_at.distance_to(t.at) < 4.0)
	check(marked >= 2, "wheels leave tracks (%d)" % marked)
	check(absf(tracks.near.cx - car_at.x) < 3.0 and absf(tracks.far.cz - car_at.y) < 3.0, "the pictures of the tracks follow the buggy")
	key(KEY_D, true)
	var h0 := sim.heading()
	await wait(45)
	check(wrapf(sim.heading() - h0, -PI, PI) > 0.1, "D turns right")
	key(KEY_D, false)
	key(KEY_W, false)
	key(KEY_S, true)
	await wait(420)
	check(sim.gear == -1 and sim.vx < -1.0, "S brakes, then reverses, %.0f km/h" % (sim.vx * 3.6))
	key(KEY_S, false)
	key(KEY_W, true)
	await wait(240)
	check(sim.gear > 0 and sim.vx > 1.0, "W goes forward again")
	key(KEY_W, false)
	await tap(KEY_4)
	check(sim.p.drivetrain == "AWD", "4 switches to AWD")
	await tap(KEY_2)
	check(not sim.diff_on[1] and sim.diff_on[0], "2 switches the centre lock off")
	await tap(KEY_2)
	await tap(KEY_G)
	check(not sim.p.real_steering, "G switches the steering helper on")
	await tap(KEY_G)
	await tap(KEY_TAB)
	var garage: Garage = main.garage
	check(garage.visible and main.waiting() and main.view.sim == garage.proving.now.sim, "Tab opens the setup screen, the buggy is on the test track")
	var stood := Vector2(sim.world_x(), sim.world_z())
	guard = 0
	while garage.measuring() and guard < 6000:
		await process_frame
		guard += 1
	check(garage.figures.size() == Bench.ROWS.size() + 1 and garage.figures == garage.figures_was, "figures of the setup are worked out")
	var sliders := garage.find_children("*", "HSlider", true, false)
	sliders[0].value = 0.5
	check(absf(sim.p.clearance - 0.5) < 0.001, "clearance slider reaches the buggy")
	check(garage.proving.kind == "jump" and garage.proving.was != null, "the test that shows it starts, next to the setup before")
	await wait(10)
	guard = 0
	while garage.measuring() and guard < 6000:
		await process_frame
		guard += 1
	check(garage.figures.tip < garage.figures_was.tip - 1.0, "the figures tell: tips over at %.0f degrees instead of %.0f" % [garage.figures.tip, garage.figures_was.tip])
	for k in Bench.KINDS:
		garage._pinned = k
		garage._run_test(k)
		await wait(100)
		check(garage.proving.trace["now"].size() > 60 and garage.proving.trace["was"].size() > 60 and main.view.position.is_finite(), "test on the screen: %s" % k)
	garage._pinned = ""
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	var had: float = sim.p.travel_front
	await tap(KEY_RIGHT)
	check(sim.p.travel_front > had, "arrow keys pick and change a setting")
	garage.back()
	check(not garage.is_changed() and garage.proving.was == null and absf(sliders[0].value - garage.before.clearance) < 0.001, "everything can be taken back")
	check(Vector2(sim.world_x(), sim.world_z()).distance_to(stood) < 0.001, "the game waits meanwhile")
	check(sliders.size() == Garage.keys().size() - 6 + 6 + Garage.STRENGTH.size(), "%d sliders" % sliders.size())
	garage._gear_count(1)
	check(sim.p.gears.size() == 5, "a gear is added")
	garage.load_setup("Дрифт")
	check(sim.p.rear_diff == "locked" and sim.p.gears.size() == 4 and absf(sliders[0].value - 0.32) < 0.001, "a ready-made setup is applied and shown")
	await wait(60)
	check(FileAccess.file_exists("user://test_game_setups.json"), "and kept for the next start")
	garage.load_setup("Заводская")
	await tap(KEY_TAB)
	check(not garage.visible and main.view.sim == sim and main.terrain.visible, "Tab closes it, the buggy is back in the game")
	check(main.signs._quad.visible and not main.hud.clean, "speed and gear stand beside the buggy")
	check(main.signs.flat.visible and main.signs._quad.polygon.size() == 4, "and are drawn over the picture, so they stay sharp")
	check(main.picture.film.enabled and main.picture.film.smear > 0.0, "the camera effects are on while driving")
	main._use_picture(1)
	await wait(2)
	check(main.picture.film.smear == 0.0, "the quick picture is not smeared")
	main._use_picture(0)
	main.garage.choice_wanted.emit("grass", 0)
	check(main.terrain._thin and main.picture.mode == -1, "the graphics page thins out the grass")
	main._use_picture(0)
	check(not main.terrain._thin, "and brings it back")
	await tap(KEY_J)
	var counted: bool = main.hud.counting
	await tap(KEY_J)
	check(counted != main.hud.counting, "J shows and hides the frame counter")
	await tap(KEY_T)
	check(sim.tc, "T switches traction control")
	await tap(KEY_M)
	await tap(KEY_E)
	check(sim.manual_gears, "M switches to manual gears")
	await tap(KEY_M)
	await tap(KEY_C)
	check(main.cam_mode == 1, "C changes the camera")
	await tap(KEY_C)
	await create_timer(0.5).timeout
	var man: Driver = main.view.driver
	check(main.goggles.visible and main.hud.clean, "in the cabin: goggles on, real gauges instead of drawn ones")
	check(main.camera.position.distance_to(man.eyes().origin) < 0.05, "the camera sits in the driver's eyes")
	var off := 0.0
	for a in 2:
		var fist: Vector3 = main.view._wheel_node.transform.affine_inverse() * man._arms[a][1].position
		off = maxf(off, absf(Vector2(fist.x, fist.z).length() - 0.155) + absf(fist.y))
	check(off < 0.01, "both hands hold the rim (%.1f mm off)" % (off * 1000.0))
	var elbow: Vector3 = man._arms[0][0].get_bone_pose(1).origin
	check(elbow.x > -0.42 + 0.022 + 0.040, "the left elbow stays inside the side rail (%.0f mm)" % (elbow.x * 1000.0))
	man.goggles = 0.8
	await tap(KEY_F)
	await create_timer(1.2).timeout
	check(man.goggles < 0.6, "F wipes the goggles, the first time it mostly smears")
	# time of day, weather and lamps, chosen in the setup
	check(not Look.lamps_on(), "no lamps in the afternoon")
	await tap(KEY_TAB)
	main.garage._pages.chosen.emit(4)
	main.garage.sky_wanted.emit(0.0, 0, 0)
	await wait(10)
	check(Look.lamps_on() and Look.level < 0.05 and Look.to_sun.y > 0.0, "at midnight the moon shines and the lamps burn by themselves")
	main.garage.sky_wanted.emit(12.0, 2, 0)
	await wait(10)
	check(Look.rain > 0.5 and Look.wet > 0.5 and main.weather._drops.visible, "it rains")
	await tap(KEY_TAB)
	await wait(5)
	check(main.field.wet > 0.5, "and the wheels feel it")
	var kept: Vector3 = main.sim.vel
	main.sim.surfaces[0].pool = 1.0
	main.sim.vel = -main.sim.basis.z * 20.0
	main.effects._splash(0, true, 0.0, Transform3D.IDENTITY)
	check(main.effects.splash[0] > 0.9 and main.effects._water[0].emitting, "a puddle splashes")
	main.sim.vel = kept
	await tap(KEY_TAB)
	main.garage.sky_wanted.emit(Look.AFTERNOON, 0, 0)
	await tap(KEY_TAB)
	check(not main.garage.visible and not main.weather._drops.visible and absf(Look.day.r - 1.0) < 0.1 and main.field.wet == 0.0, "and the afternoon is as it was")
	# the hose, and a sky that goes on by itself
	await tap(KEY_TAB)
	main.view.dust = 0.9
	main.view.crust = 0.9
	main.view.driver.caked = 0.8
	main.view.clods.throw_on(0.5, Color.BROWN)
	main.garage.wash_wanted.emit()
	await wait(60)
	check(main.proving.hold and main.view.washing > 0.0 and main.garage.hose.busy, "under the hose the buggy stands still")
	check(not main.view.driver.visible and main.view.washer._shapes.size() > 10, "nobody sits in it, and the jet knows its parts")
	main.garage.wash_wanted.emit()
	await wait(420)
	check(main.view.driver.visible and main.view.crust == 0.0 and main.view.dust == 0.0 and main.view.driver.caked == 0.0 and main.view.clods.held == 0 and not main.proving.hold, "washed: paint, wheels and visor are clean")
	# broken, and repaired with the spanner
	var harm: Damage = main.sim.harm
	main.garage.harm_wanted.emit(Damage.REAL)
	harm.strain(main.sim, 1, 1.2)
	harm._shake_off(main.sim, 0, 1.0)
	harm.visor = 0.5
	harm.serial += 1
	main.proving.fit()
	await wait(5)
	check(not main.view._rims[1].visible and main.proving.now.sim.harm.foot[1] == Damage.NONE, "a lost wheel is missing on the test track too")
	# only what is ticked
	harm.cyl[2] = 0.0
	harm.belt = 0.0
	harm.lost["belt"] = true
	await wait(3)
	main.garage.sheet.marks = {"valves": true}
	main.garage.mend_wanted.emit()
	await wait(190)
	check(harm.cyl[2] == 1.0 and harm.belt == 0.0 and harm.foot[1] == Damage.NONE and main.garage.sheet.marks.is_empty() and main.view.mending < 0.0, "ticked on the sheet: only the valves are repaired")
	await tap(KEY_R)
	await wait(90)
	check(main.view.mending > 0.0 and main.proving.hold and not main.view.driver.visible and main.garage.spanner.busy, "R in the setup: up on the jack")
	await tap(KEY_R)
	await wait(300)
	check(harm.is_whole() and main.view.mending < 0.0 and main.view._rims[1].visible and main.view._off.is_empty() and main.view.driver.visible and not main.proving.hold, "repaired: every wheel and part is back")
	check(main.sim.radius[1] > 0.3 and main.proving.now.sim.harm == null or main.proving.now.sim.harm.is_whole(), "and it drives on whole wheels")
	main.garage.strength_wanted.emit("shafts", 2.5)
	check(harm.strength.shafts == 2.5 and main._kept.get_value("strength", "shafts", 0.0) == 2.5 or main._auto, "stronger half shafts are fitted and kept")
	harm.strain(main.sim, 0, 0.5)
	main.garage.harm_wanted.emit(Damage.OFF)
	await wait(3)
	check(harm.is_whole() and harm.level == Damage.OFF, "damage switched off: whole at once")
	main.garage.living_wanted.emit(true, 2)
	await tap(KEY_TAB)
	var sky: Look = main.picture
	var hour := sky.hour
	await wait(120)
	check(absf(sky.hour - hour - 2.0 / 30.0) < 0.02, "the hours pass while driving")
	sky._stays = 0.0
	var before_ := 0.0
	var leap := 0.0
	var seen := {}
	for i in 4 * 60 * 30:                  # half an hour of weather
		sky.go_on(0.25)
		leap = maxf(leap, absf(Look.rain + Look.storm + Look.fog - before_))
		before_ = Look.rain + Look.storm + Look.fog
		seen[sky.weather] = true
	check(seen.size() >= 3 and leap < 0.05, "the weather changes by itself (%d kinds in half an hour) and slowly (%.3f at a time)" % [seen.size(), leap])
	main.garage.living_wanted.emit(false, 0)
	main._use_sky(Look.AFTERNOON, 0, 0)
	check(sky.settled() and Look.rain == 0.0 and Look.wet == 0.0, "and stops when it is told to")
	await tap(KEY_O)
	check(Look.lamps_on(), "O switches the lamps on")
	await tap(KEY_O)
	check(not Look.lamps_on(), "and off")
	Look.lamps = 0
	await tap(KEY_C)
	check(main.cam_mode == 0, "and C leads outside again")
	# far drive: the origin has to move along, nothing may jump
	main._auto = true
	main.sim.p.drivetrain = "RWD"
	var moved := false
	var jump := 0.0
	var probe := Probe.new()
	probe.game = main
	probe.process_priority = 1000
	main.add_child(probe)
	var hole := 0
	var most := 0
	var ox := sim.origin_x
	var oz := sim.origin_z
	var last := Vector2(sim.world_x(), sim.world_z())
	for i in 4800:
		if sim.basis.y.y < 0.2 and sim.speed() < 0.5:
			await tap(KEY_R)
			last = Vector2(sim.world_x(), sim.world_z())
		await process_frame
		var at := Vector2(sim.world_x(), sim.world_z())
		jump = maxf(jump, at.distance_to(last))
		last = at
		moved = moved or sim.origin_x != ox or sim.origin_z != oz
		most = maxi(most, main.terrain._tiles.size())
		var k := Vector3i(0, floori(at.x / 64.0), floori(at.y / 64.0))
		var covered := false
		for level in Terrain.LEVELS:
			covered = covered or main.terrain._tiles.has(Vector3i(level, k.y >> level, k.z >> level))
		if not covered:
			hole += 1
	check(moved, "origin moved along after %.0f m" % main.hud.distance)
	check(jump < 1.5 and probe.gap < 1.0 and probe.cam < 25.0, "no jumps (%.2f m a frame, model %.2f m behind, camera within %.1f m)" % [jump, probe.gap, probe.cam])
	check(hole == 0, "ground always there")
	check(most < 220, "old ground is freed, %d tiles at most" % most)
	var country: int = main.field.region_at(sim.world_x(), sim.world_z())
	await tap(KEY_N)
	await wait(30)
	check(main.field.region_at(sim.world_x(), sim.world_z()) == (country + 1) % 6, "N goes to the next kind of country: %s" % main.hud.region)
	check(main.trip.way.size() > 50 and main.trip.metres > 500.0, "the way driven is kept, %.1f km" % (main.trip.metres / 1000.0))
	await tap(KEY_L)
	check(main.paper.visible and main.waiting(), "L unfolds the map")
	check(main.pointer.visible, "a glove points on the map")
	guard = 0
	while main.relief.busy() and guard < 6000:
		guard += 1
		await process_frame
	check(main.relief._pics.size() > 40 and main.relief.roads.size() > 5, "the map is painted: %d sheets, %d roads" % [main.relief._pics.size(), main.relief.roads.size()])
	var spot: Vector2 = main.paper.sheet.size * Vector2(0.7, 0.3)
	var there: Vector2 = main.paper.sheet.at_world(spot)
	check(main.paper.sheet.at_screen(there).distance_to(spot) < 0.1, "map and world agree")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = spot + main.paper.sheet.position
		main.paper._gui_input(click)
	check(main.trip.goal.distance_to(there) < 1.0, "a click sets the goal")
	await _things(main)
	main.trip.goal = there
	await tap(KEY_L)
	check(not main.paper.visible and main.signs._beam.visible, "a light marks it in the world")
	check(not main.pointer.visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE or DisplayServer.get_name() == "headless" and not main.pointer.visible, "no pointer while driving")
	await tap(KEY_L)
	main.paper.carried.emit(main.trip.goal)
	await wait(5)
	check(not main.paper.visible and Vector2(sim.world_x(), sim.world_z()).distance_to(there) < 400.0 and not main.trip.has_goal(), "and the buggy can be put there")
	check(Vector2(sim.world_x(), sim.world_z()).distance_to(last) > 100, "N jumps to another place")
	main.queue_free()
	# --fixed-fps runs faster than the clock, the audio thread does not:
	# give it real time to let go of the stopped sounds
	for i in 10:
		await process_frame
		OS.delay_msec(50)
	DirAccess.remove_absolute(file)
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)


func _mouse(paper: BigMap, at: Vector2, button := 0, down := false) -> void:
	var e: InputEventMouse
	if button == 0:
		e = InputEventMouseMotion.new()
		e.relative = at - paper._at
	else:
		e = InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
	e.position = at
	paper._gui_input(e)


## Takes a thing at a and lets it go at b.
func _bring(paper: BigMap, a: Vector2, b: Vector2) -> void:
	_mouse(paper, a, MOUSE_BUTTON_LEFT, true)
	_mouse(paper, a.lerp(b, 0.5))
	_mouse(paper, b)
	_mouse(paper, b, MOUSE_BUTTON_LEFT, false)


## The things lying on the paper map and beside it.
func _things(main: Node) -> void:
	var paper: BigMap = main.paper
	var trip: MapView.Trip = main.trip
	await wait(40)
	var s: Vector2 = paper.sheet.size
	var spot := paper.sheet.position + s * Vector2(0.3, 0.3)
	var beside := Vector2(paper.size.x - 20.0, paper.size.y * 0.5 - 70.0)
	_bring(paper, paper._home("tin"), spot)
	check(trip.goal.distance_to(paper.sheet.at_world(spot - paper.sheet.position)) < 1.0, "a pin from the tin sets the goal")
	_bring(paper, paper._goal_place() + Vector2(8, -22), beside)
	check(not trip.has_goal(), "pulled out and dropped beside the map the goal is gone")
	_bring(paper, spot, spot + Vector2(120, 60))
	check(paper.sheet.middle.distance_to(paper.sheet.here()) > 500.0 and not trip.has_goal(), "dragging moves the paper and sets no goal")
	_bring(paper, paper._home("compass"), paper._home("compass"))
	await wait(120)
	check(paper.sheet.middle.distance_to(paper.sheet.here()) < 1.0, "the compass brings the map back")
	var was := paper._loupe_at
	_bring(paper, was, spot)
	await wait(3)
	check(paper._loupe_at.distance_to(spot) < 1.0 and paper._glass.middle.distance_to(paper.sheet.at_world(spot - paper.sheet.position)) < 1.0, "the glass shows what lies under it")
	_bring(paper, spot, was)
	_mouse(paper, paper._home("pencil"), MOUSE_BUTTON_LEFT, true)
	_mouse(paper, paper._home("pencil"), MOUSE_BUTTON_LEFT, false)
	_mouse(paper, spot, MOUSE_BUTTON_LEFT, true)
	for i in 30:
		_mouse(paper, spot + Vector2(i * 6, 0))
	_mouse(paper, spot + Vector2(174, 0), MOUSE_BUTTON_LEFT, false)
	check(trip.marks.size() == 1 and trip.marks[0].size() > 20 and not trip.has_goal(), "the pencil draws")
	_mouse(paper, spot + Vector2(90, 0), MOUSE_BUTTON_RIGHT, true)
	_mouse(paper, spot + Vector2(90, 0), MOUSE_BUTTON_RIGHT, false)
	check(trip.marks.size() == 2, "its other end rubs out a gap")
	_mouse(paper, beside, MOUSE_BUTTON_LEFT, true)
	_mouse(paper, beside, MOUSE_BUTTON_LEFT, false)
	check(paper._hand == "" and paper.visible, "and it is laid back")
	trip.marks.clear()
	var stood: Vector2 = paper.sheet.here()
	_bring(paper, paper._buggy_place(), beside)
	check(paper.visible and paper.sheet.here() == stood, "the buggy dropped beside the map stays where it was")
	var goes := paper.sheet.at_world(spot - paper.sheet.position)
	_bring(paper, paper._buggy_place(), spot)
	await wait(5)
	check(not paper.visible and paper.sheet.here().distance_to(goes) < 400.0, "put down on the map it drives on from there")
	await tap(KEY_L)
	await wait(5)
