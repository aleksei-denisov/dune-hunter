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
	check(garage.visible, "Tab opens the setup window")
	var sliders := garage.find_children("*", "HSlider", true, false)
	sliders[0].value = 0.5
	check(absf(sim.p.clearance - 0.5) < 0.001, "clearance slider reaches the buggy")
	check(sliders.size() == Garage.keys().size() - 6 + 6, "%d sliders" % sliders.size())
	garage._gear_count(1)
	check(sim.p.gears.size() == 5, "a gear is added")
	garage._setups.select(1)
	garage._load_setup()
	check(sim.p.rear_diff == "locked" and sim.p.gears.size() == 4 and absf(sliders[0].value - 0.32) < 0.001, "a ready-made setup is applied and shown")
	await wait(60)
	check(FileAccess.file_exists("user://test_game_setups.json"), "and kept for the next start")
	garage._setups.select(0)
	garage._load_setup()
	await tap(KEY_TAB)
	check(not garage.visible, "Tab closes it")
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
	check(man.goggles < 0.3, "F wipes the goggles")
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
	await tap(KEY_L)
	guard = 0
	while main.map._span != MiniMap.SPANS[2] and guard < 3000:
		guard += 1
		await process_frame
	check(main.map.mode == 2 and main.map._span == MiniMap.SPANS[2], "L shows the far map")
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
