extends Node3D
func _ready() -> void:
	var map := BogMap.new()
	var ground := BogGround.new(map)
	add_child(ground)
	var look := Murk.new()
	look.hour = 13.0
	look.weather = 1
	add_child(look)
	var forest := Forest.new(map)
	var fv := ForestView.new(forest, ground.grain)
	fv.share_ruts(ground.skin)
	add_child(fv)
	var pile := LogPile.new(map)
	var lv := LogView.new(pile, ground.grain)
	add_child(lv)
	for t in forest.all: pass
	print('ready ', Time.get_ticks_msec(), ' trees ', forest.all.size(), ' logs ', pile.all.size())
	var cam := Camera3D.new()
	cam.far = 1500
	add_child(cam)
	var s := CrawlerSim.new(map, pile, forest)
	var v := OS.get_environment("DH_AT").split_floats(",")
	var at := v[0] if v.size() else 150.0
	s.place(map.road[int(at)].x, map.road[int(at)].z, map.road_heading(at))
	var d := CrawlerDriver.new(s, map, at)
	for i in 120 * 6:
		d.drive(1.0 / 120)
	var b := s.basis
	cam.position = s.pos + b.z * 7.0 + Vector3(0, 3.2, 0)
	cam.look_at(s.pos + b.z * 2.0)
	lv.live(true)
	for i in 90:
		ground.update(1, s.pos)
		fv.live(0.016, s.pos)
		await get_tree().process_frame
	print(Engine.get_frames_per_second(), ' fps gpu ', RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	get_viewport().get_texture().get_image().save_png("/private/tmp/claude-501/s/773035116099/scratchpad/%s.png" % OS.get_environment("SHOT"))
	get_tree().quit()
