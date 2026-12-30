extends SceneTree
## Plays the real scene of the carrier with key presses. Run:
##   godot --headless --fixed-fps 60 --path . --script res://tests/crawler_check.gd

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
	await wait(6)
	key(k, false)
	await wait(6)


func wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _open(path: String, file: String) -> Node:
	var n: Node = load(path).instantiate()
	n.picture_file = file
	root.add_child(n)
	current_scene = n
	return n


func _run() -> void:
	print("Carrier with keys")
	var file := "user://test_crawler_picture.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	main = _open("res://scenes/crawler.tscn", file)
	var began := Time.get_ticks_msec()
	while not main.ready_ and Time.get_ticks_msec() - began < 60000:
		await process_frame
	check(main.ready_, "the map is loaded")
	await wait(30)
	var sim: CrawlerSim = main.sim
	key(KEY_W, true)
	await wait(240)
	check(sim.vx > 2.0, "W drives forward, %.0f km/h" % (sim.vx * 3.6))
	var h0 := sim.heading()
	key(KEY_D, true)
	await wait(60)
	key(KEY_D, false)
	var turned := wrapf(sim.heading() - h0, -PI, PI)
	check(turned > 0.1, "D turns right, %.0f degrees" % rad_to_deg(turned))
	key(KEY_W, false)
	key(KEY_S, true)
	await wait(420)
	check(sim.gear < 0 and sim.vx < -0.5, "S brakes, then reverses, %.0f km/h" % (sim.vx * 3.6))
	key(KEY_S, false)
	key(KEY_SPACE, true)
	await wait(180)
	check(absf(sim.vx) < 0.1, "space holds it")
	key(KEY_SPACE, false)
	for i in 3:
		await tap(KEY_C)
		await wait(20)
		check(main.camera.position.distance_to(sim.pos) < 12.0 and main.camera.position.is_finite(), "camera " + main.CAMERAS[main.cam_mode])
	await tap(KEY_TAB)
	var at := sim.pos
	key(KEY_W, true)
	await wait(60)
	key(KEY_W, false)
	check(main.desk.visible and at == sim.pos, "Tab opens the board and the world waits")
	main.desk.sky.emit(21.0, 2, 0)
	await wait(5)
	check(Look.rain > 0.0 and Look.lamps_on(), "rain at night, the lamps come on")
	main.desk.asked.emit("clear")
	await wait(5)
	check(not main.desk.visible, "the ruts are levelled and the board is closed")
	var tied := false
	for p in range(4, 890, 12):                 # somewhere there is a tree to pull on
		main._on_road(p)
		await wait(2)
		await tap(KEY_G)
		if sim.tied():
			tied = true
			break
	check(tied, "G ties the winch to a tree, %.0f m" % sim.rope)
	at = sim.pos
	await wait(240)
	check(sim.pos.distance_to(at) > 0.5, "and it pulls the carrier %.1f m" % sim.pos.distance_to(at))
	await tap(KEY_G)
	check(not sim.tied(), "G lets go")
	var open := false
	var felled := []
	for n in 400:                                # and out in the open the anchor holds
		var x := 60.0 + (n * 37) % 640
		var z := 520.0 + (n * 53) % 190
		if main.map.virgin(x, z) > 1.0 and main.map.deep(x, z) > 0.6:
			felled = sim.trees.near(Vector3(x, 0, z), 50.0).filter(func(t): return not t.down)
			for t in felled:
				t.down = true
			main._place(x, z, 0.0)
			await wait(2)
			await tap(KEY_G)
			open = sim.tied()
			break
	at = sim.pos
	await wait(240)
	for t in felled:
		t.down = false
	check(open and sim.pos.distance_to(at) > 0.4, "without trees G digs in an anchor, it pulls %.1f m with %.0f N" % [sim.pos.distance_to(at), sim.pull])
	await tap(KEY_R)
	check(not sim.tied() and sim.pos.distance_to(at) < 35.0 and sim.basis.y.y > 0.8 and main.map.deep(sim.pos.x, sim.pos.z) < 0.5, "R puts it on firmer ground %.0f m away" % sim.pos.distance_to(at))
	var place: Array = BogMap.PLACES[main.next]
	var was: int = main.next
	sim.place(place[1], place[2], 0.0)
	await wait(30)
	check(main.next == was + 1 and main.view.dash.done.has(was), "a place reached is written on the sheet: " + place[0])
	for k: Key in [KEY_F, KEY_L, KEY_M, KEY_E, KEY_Q, KEY_M, KEY_O, KEY_P, KEY_V, KEY_V, KEY_F1, KEY_ESCAPE, KEY_R]:
		await tap(k)
	check(sim.pos.is_finite() and not main.hud.help and not main.hud.want_sheet, "every other key works")
	await tap(KEY_J)
	await wait(30)
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn", "J goes over to the buggy")
	await wait(60)
	await tap(KEY_J)
	await wait(30)
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/crawler.tscn", "and J comes back")
	began = Time.get_ticks_msec()
	while not current_scene.ready_ and Time.get_ticks_msec() - began < 60000:
		await process_frame
	check(current_scene.ready_, "with its map again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	current_scene.free()
	await wait(3)
	print("FAILURES: %d" % failures)
	quit(mini(failures, 1))
