extends SceneTree
## Paints the pictures the forest is made of into assets/textures. Needs a window:
##   godot --path . --script res://tools/bake_forest.gd

class Brush extends Node2D:
	var what := ""
	var rng := RandomNumberGenerator.new()

	func _draw() -> void:
		rng.seed = hash(what)
		match what:
			"twigs": _limb(Vector2(512, 1020), Vector2(0, -1), 760.0, 9.0, 0, Color("3a2c26"))
			"birch_far": _birch()
			"bough": _bough(Vector2(512, 20), Vector2(0, 1), 940.0, 1.0)
			"spruce_far": _spruce()
			"straw": _straw()

	func _limb(at: Vector2, way: Vector2, long: float, thick: float, depth: int, ink: Color) -> void:
		var p := at
		var parts := 9
		for i in parts:
			var t := float(i) / parts
			way = way.rotated(rng.randf_range(-0.13, 0.13))
			way = (way + Vector2(0, 0.035 * depth)).normalized()       # thin ends hang
			var q := p + way * long / parts
			draw_line(p, q, ink.lightened(rng.randf_range(0.0, 0.14)), maxf(thick * (1.0 - 0.6 * t), 1.7), true)
			p = q
			if depth < 4 and i > 0 and rng.randf() < (0.92 if depth < 3 else 0.6):
				var side := 1.0 if (i + depth) % 2 == 0 else -1.0
				_limb(p, way.rotated(side * rng.randf_range(0.35, 0.85)), long * rng.randf_range(0.36, 0.60) * (1.0 - 0.45 * t), thick * 0.5, depth + 1, ink)
			if depth >= 3 and rng.randf() < 0.006:                       # a leaf that has not fallen yet
				draw_circle(p, rng.randf_range(2.5, 4.5), Color("8a5a22"), true, -1.0, true)

	func _birch() -> void:
		var p := Vector2(512, 2040)
		var way := Vector2(0, -1)
		for i in 40:
			var t := i / 40.0
			way = (way.rotated(rng.randf_range(-0.035, 0.035)) + Vector2(0, -0.05)).normalized()
			var q := p + way * 49.0
			var w := lerpf(30.0, 3.0, pow(t, 0.9))
			var pale := Color("b9b2a4").lerp(Color("4a382f"), smoothstep(0.55, 0.95, t))
			draw_line(p, q, pale.darkened(0.25), w, true)
			draw_line(p - Vector2(w * 0.18, 0), q - Vector2(w * 0.18, 0), pale, w * 0.55, true)
			if t < 0.75 and rng.randf() < 0.7:
				var y := p.y - rng.randf() * 40.0
				draw_line(Vector2(p.x - w * 0.45, y), Vector2(p.x + w * rng.randf_range(-0.1, 0.4), y + 2), Color("2b2420"), rng.randf_range(3, 8), true)
			p = q
			if t > 0.22:
				for s: float in [-1.0, 1.0]:
					if rng.randf() < 0.75:
						_limb(p, way.rotated(s * rng.randf_range(0.45, 0.95)), 420.0 * (1.05 - t) * rng.randf_range(0.7, 1.1), 7.0 * (1.1 - t), 1, Color("3d2f29"))

	func _bough(at: Vector2, way: Vector2, long: float, size: float) -> void:
		var steps := int(long / (15.0 * size))
		var side := way.orthogonal()
		draw_line(at, at + way * long * 0.96, Color("2c2119"), 7.0 * size, true)
		for i in steps:
			var t := float(i) / steps
			var p := at + way * long * t
			var reach := long * 0.40 * sin(PI * pow(minf(t + 0.06, 1.0), 0.62)) * rng.randf_range(0.5, 1.1)
			for s: float in [-1.0, 1.0]:
				var d := (side * s + way * rng.randf_range(0.55, 0.95)).normalized()
				var tip := p + d * reach
				draw_line(p, tip, Color("2c2119"), 2.6 * size, true)
				var many := int(reach / (4.6 * size)) + 2
				for k in many:
					var u := float(k) / many
					var c := p.lerp(tip, u)
					var green := Color("16210f").lerp(Color("33421f"), rng.randf() * (0.35 + 0.65 * u))
					if rng.randf() < 0.04:
						green = Color("4b3a1d")
					for e: float in [-1.0, 1.0]:
						var n := (d + d.orthogonal() * e * rng.randf_range(0.5, 1.1)).normalized()
						draw_line(c, c + n * rng.randf_range(11.0, 20.0) * size, green, 2.5 * size, true)

	func _spruce() -> void:
		draw_line(Vector2(512, 2040), Vector2(512, 40), Color("3a2c22"), 16.0, true)
		for i in range(27, -1, -1):
			var t := i / 27.0
			var y := 60.0 + 1830.0 * pow(1.0 - t, 1.0)
			var reach := 24.0 + 400.0 * pow(1.0 - t, 0.85) * rng.randf_range(0.60, 1.08)
			for s: float in [-1.0, 1.0]:
				var way := Vector2(s, rng.randf_range(0.28, 0.55)).normalized()
				_bough(Vector2(512, y), way, reach, 0.62)
			_bough(Vector2(512 + rng.randf_range(-40, 40), y), Vector2(rng.randf_range(-0.5, 0.5), 1).normalized(), reach * 0.30, 0.62)

	func _straw() -> void:
		for i in 190:
			var a := rng.randfn(0.0, 0.42)
			var p := Vector2(512 + rng.randfn(0.0, 90.0), 1022)
			var way := Vector2(sin(a), -cos(a))
			var long := rng.randf_range(260, 860) * (1.0 - absf(a) * 0.35)
			var ink := Color("5d4a26").lerp(Color("b79a62"), rng.randf())
			if rng.randf() < 0.12:
				ink = Color("4c5a24")
			var bend := rng.randf_range(0.02, 0.11) * signf(a + rng.randf_range(-0.2, 0.2))
			for k in 12:
				var q := p + way * long / 12.0
				draw_line(p, q, ink.darkened(0.35 * (1.0 - k / 12.0)), lerpf(9.0, 2.0, k / 12.0), true)
				p = q
				way = way.rotated(bend * (k / 6.0))


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for k in [["twigs", 1024], ["birch_far", 2048], ["bough", 1024], ["spruce_far", 2048], ["straw", 1024]]:
		var v := SubViewport.new()
		v.size = Vector2i(1024, k[1])
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		var b := Brush.new()
		b.what = k[0]
		v.add_child(b)
		root.add_child(v)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := v.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.fix_alpha_edges()
		img.resize(512, k[1] / 2, Image.INTERPOLATE_LANCZOS)
		img.fix_alpha_edges()
		img.save_png("res://assets/textures/%s.png" % k[0])
		v.queue_free()
	var all := Image.create(1280, 512, false, Image.FORMAT_RGBA8)
	all.fill(Color(0.5, 0.53, 0.56))
	var i := 0
	for k in ["twigs", "birch_far", "bough", "spruce_far", "straw"]:
		var p := Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/%s.png" % k))
		p.resize(256, p.get_height() / 2)
		all.blend_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), Vector2i(i * 256, 0))
		i += 1
	if OS.get_environment("SHEET") != "":
		all.save_png(OS.get_environment("SHEET"))
	quit()
