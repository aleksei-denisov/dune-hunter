class_name MiniMap
extends Control
## Map of the country around, drawn live from WorldField on a worker thread.

const PIXELS := 144
const SPANS := [0.0, 5000.0, 14000.0]      # m across: off, near, far
const SIZES := [0.0, 190.0, 460.0]         # on screen

var field: WorldField
var sim: BuggySim
var mode := 1
var _tex: ImageTexture
var _center := Vector2.ZERO
var _span := 0.0
var _job := -1
var _out := []


func _init(world: WorldField, car: BuggySim) -> void:
	field = world
	sim = car
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func next_mode() -> void:
	mode = (mode + 1) % 3


func update() -> void:
	queue_redraw()
	var at := Vector2(sim.world_x(), sim.world_z())
	if _job >= 0:
		if WorkerThreadPool.is_task_completed(_job):
			WorkerThreadPool.wait_for_task_completion(_job)
			_job = -1
			_tex = ImageTexture.create_from_image(_out[0])
			_center = _out[1]
			_span = _out[2]
	elif mode > 0 and (_span != SPANS[mode] or at.distance_to(_center) > SPANS[mode] * 0.05):
		_out = []
		_job = WorkerThreadPool.add_task(_paint.bind(at, SPANS[mode], _out))


func _paint(at: Vector2, span: float, out: Array) -> void:
	var img := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGB8)
	var m := span / PIXELS
	for y in PIXELS:
		for x in PIXELS:
			img.set_pixel(x, y, field.map_color(at.x + (x + 0.5 - PIXELS * 0.5) * m, at.y + (y + 0.5 - PIXELS * 0.5) * m, m))
	out.append(img)
	out.append(at)
	out.append(span)


func _draw() -> void:
	if mode == 0 or _tex == null:
		return
	var s: float = SIZES[mode]
	var box := Rect2(size.x - s - 20.0, 20.0, s, s)
	draw_rect(box.grow(3), Color(0, 0, 0, 0.5))
	var scale_ := s / _span
	# the picture is as old as its centre: draw it shifted, cut to the frame
	var shift := (Vector2(sim.world_x(), sim.world_z()) - _center) / _span * PIXELS
	var from := Rect2(shift, Vector2(PIXELS, PIXELS)).intersection(Rect2(0, 0, PIXELS, PIXELS))
	if from.has_area():
		draw_texture_rect_region(_tex, Rect2(box.position + (from.position - shift) * s / PIXELS, from.size * s / PIXELS), from)
	var c := box.get_center()
	var f := Vector2(-sim.basis.z.x, -sim.basis.z.z).normalized() * 9.0
	var r := Vector2(-f.y, f.x) * 0.6
	draw_colored_polygon(PackedVector2Array([c + f * 1.2, c - f + r, c - f * 0.5, c - f - r]), Color("ff2f1c"))
	var font := ThemeDB.fallback_font
	draw_string_outline(font, box.position + Vector2(6, 17), "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
	draw_string(font, box.position + Vector2(6, 17), "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var bar := 1000.0 * scale_
	draw_line(box.end - Vector2(bar + 8, 8), box.end - Vector2(8, 8), Color.WHITE, 2.0)
	draw_string(font, box.end - Vector2(bar + 8, 13), "1 км", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)


func _exit_tree() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
