class_name CrawlerDash
extends Node3D
## What the driver reads in the cab: speed, revs, cooling water, how far the hull leans to the
## side and to the front, and the route sheet clipped to the board: every place that has been
## reached is crossed off by hand.

const PIX := 384
const FROM := -2.36
const TO := 2.36

var sim: CrawlerSim
var heat := 45.0                  # degrees, cooling water
var done := {}                    # number of the place -> "minutes:seconds"
var sheet: SubViewport
var _view: SubViewport
var _dials: Array[ShaderMaterial] = []
var _shown := [0.0, 0.0, 0.0, 0.0, 0.0]
var _page: Page


class Faces extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0d0e0f"))
		_scale(0, "км/ч", 0, 60, 10, 5, 50)
		_scale(1, "x100", 0, 40, 10, 5, 33)
		_scale(2, "вода", 40, 120, 40, 10, 105)
		_level(3, "крен")
		_level(4, "уклон")

	func _at(i: int) -> Vector2:
		return Vector2(PIX * (i + 0.5), PIX * 0.5)

	func _scale(i: int, name_: String, lo: float, hi: float, big: float, small: float, red: float) -> void:
		var c := _at(i)
		var r := PIX * 0.5
		draw_arc(c, r * 0.89, lerpf(FROM, TO, (red - lo) / (hi - lo)) - PI / 2, TO - PI / 2, 40, Color("b23322"), r * 0.10)
		var v := lo
		while v <= hi + 0.01:
			var a := lerpf(FROM, TO, (v - lo) / (hi - lo)) - PI / 2
			var d := Vector2(cos(a), sin(a))
			var main := absf(v / big - roundf(v / big)) < 0.01
			draw_line(c + d * r * 0.95, c + d * r * (0.76 if main else 0.85), Color("e9e4c9"), r * (0.045 if main else 0.022), true)
			if main:
				var px := int(r * 0.26)
				draw_string(Shop.bold(), c + d * r * 0.54 + Vector2(-r * 0.4, px * 0.36), "%d" % v, HORIZONTAL_ALIGNMENT_CENTER, r * 0.8, px, Color("e9e4c9"))
			v += small
		draw_string(Shop.bold(), c + Vector2(-r * 0.7, r * 0.78), name_, HORIZONTAL_ALIGNMENT_CENTER, r * 1.4, int(r * 0.20), Color("b9b49b"))

	func _level(i: int, name_: String) -> void:
		var c := _at(i)
		var r := PIX * 0.5
		for e: float in [-1.0, 1.0]:
			draw_arc(c, r * 0.89, deg_to_rad(35.0) * 2.0 * e - PI / 2, deg_to_rad(50.0) * 2.0 * e - PI / 2, 24, Color("b23322"), r * 0.10)
		for deg in range(-50, 51, 10):
			var a := deg_to_rad(deg) * 2.0 - PI / 2
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * r * 0.95, c + d * r * (0.76 if deg % 20 == 0 else 0.85), Color("e9e4c9"), r * (0.045 if deg % 20 == 0 else 0.022), true)
			if deg % 20 == 0:
				draw_string(Shop.bold(), c + d * r * 0.56 + Vector2(-r * 0.4, r * 0.09), str(absi(deg)), HORIZONTAL_ALIGNMENT_CENTER, r * 0.8, int(r * 0.25), Color("e9e4c9"))
		draw_string(Shop.bold(), c + Vector2(-r * 0.7, r * 0.78), name_, HORIZONTAL_ALIGNMENT_CENTER, r * 1.4, int(r * 0.20), Color("b9b49b"))


## The route sheet.
class Page extends Control:
	var dash: CrawlerDash
	var next := 0

	func _draw() -> void:
		draw_texture_rect(Shop.pic("paper"), Rect2(Vector2.ZERO, size), true, Color(0.93, 0.90, 0.80))
		var ink := Shop.INK
		var pen := Shop.PEN
		draw_string(Shop.bold(), Vector2(40, 62), "ПУТЕВОЙ ЛИСТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, ink)
		draw_string(Shop.plain(), Vector2(40, 92), "Зимник, круг через перевал и озеро", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, ink)
		draw_line(Vector2(36, 106), Vector2(size.x - 36, 106), ink, 2.0)
		for i in BogMap.PLACES.size():
			var y := 146.0 + i * 41.0
			var got: bool = dash.done.has(i)
			draw_line(Vector2(36, y + 11), Vector2(size.x - 36, y + 11), Color(ink, 0.22), 1.0)
			draw_string(Shop.plain(), Vector2(40, y), "%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(ink, 0.7))
			draw_string(Shop.bold() if i == next else Shop.plain(), Vector2(84, y), BogMap.PLACES[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
			if got:
				var wide := Shop.plain().get_string_size(BogMap.PLACES[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
				var line := PackedVector2Array()
				for k in 12:
					line.append(Vector2(78 + (wide + 14) * k / 11.0, y - 8 + 2.5 * sin(k * 1.3 + i)))
				draw_polyline(line, pen, 3.4, true)
				draw_string(Shop.plain(), Vector2(size.x - 150, y), dash.done[i], HORIZONTAL_ALIGNMENT_RIGHT, 110, 25, pen)
			elif i == next:
				draw_arc(Vector2(48, y - 8), 21, 0.3, TAU + 0.1, 28, pen, 3.0, true)


func _init(car: CrawlerSim) -> void:
	sim = car
	_view = SubViewport.new()
	_view.size = Vector2i(PIX * 5, PIX)
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var f := Faces.new()
	f.size = Vector2(PIX * 5, PIX)
	_view.add_child(f)
	add_child(_view)
	RenderingServer.frame_post_draw.connect(_keep)
	sheet = SubViewport.new()
	sheet.size = Vector2i(560, 780)
	sheet.disable_3d = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	_page = Page.new()
	_page.dash = self
	_page.size = Vector2(560, 780)
	sheet.add_child(_page)
	add_child(sheet)
	var face := Basis(Vector3.RIGHT, -0.329)
	for i in 5:
		var r: float = [0.060, 0.060, 0.043, 0.043, 0.043][i]
		_dial(i, r, Transform3D(face, Vector3([-0.655, -0.515, -0.400, -0.300, -0.200][i], 1.035, -1.626)))
	# the sheet, held by a clip in front of the passenger side, turned to the driver
	var paper := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.142, 0.198)
	paper.mesh = q
	paper.transform = Transform3D(Basis(Vector3.RIGHT, -0.329) * Basis(Vector3.BACK, 0.03), Vector3(0.16, 1.045, -1.629))
	var m := StandardMaterial3D.new()
	m.albedo_texture = sheet.get_texture()
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.material_override = m
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paper)


func _dial(i: int, r: float, at: Transform3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 40:
		for c in [Vector2.ZERO, Vector2.from_angle(-TAU * k / 40), Vector2.from_angle(-TAU * (k + 1) / 40)]:
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(0.5 + c.x * 0.5, 0.5 - c.y * 0.5))
			st.add_vertex(Vector3(c.x, c.y, 0) * r)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/dial.gdshader")
	m.set_shader_parameter("faces", _view.get_texture())
	m.set_shader_parameter("part", Vector4(i / 5.0, 0.0, 0.2, 1.0))
	m.set_shader_parameter("light", 0.22)
	_dials.append(m)
	st.set_material(m)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var ring := Parts.new()
	ring.use(Color("2b2b2a"), 0.35, 0.6)
	ring.ring(Transform3D(at.basis * Basis(Vector3.RIGHT, PI / 2), at.origin), r * 1.03, 0.006, 32, 8)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("23231f")
	paint.roughness = 0.4
	ring.node(self, paint)


## The faces once drawn, with smaller copies: without them thin strokes break up from afar.
func _keep() -> void:
	if not is_inside_tree():
		return
	var pic := _view.get_texture().get_image()
	if pic == null or pic.is_empty() or pic.get_pixel(PIX / 2, 20).get_luminance() < 0.02:
		return
	RenderingServer.frame_post_draw.disconnect(_keep)
	pic.generate_mipmaps()
	var tex := ImageTexture.create_from_image(pic)
	for m in _dials:
		m.set_shader_parameter("faces", tex)


func live(dt: float) -> void:
	heat += (72.0 + 38.0 * sim.effort - 5.0 * clampf(absf(sim.vx) * 0.15, 0.0, 1.0) - 14.0 * sim.wade - heat) * dt * 0.02
	var lean := sim.lean()
	var want := [absf(sim.vx) * 3.6 / 60.0, sim.rpm / 4000.0, (heat - 40.0) / 80.0]
	for i in 3:
		_shown[i] = lerpf(_shown[i], clampf(want[i], 0.0, 1.02), 1.0 - exp(-dt * [7.0, 14.0, 2.0][i]))
		_dials[i].set_shader_parameter("turn", lerpf(FROM, TO, _shown[i]))
	for i in 2:
		_shown[3 + i] = lerpf(_shown[3 + i], clampf([-lean.y, lean.x][i], -0.87, 0.87), 1.0 - exp(-dt * 5.0))
		_dials[3 + i].set_shader_parameter("turn", _shown[3 + i] * 2.0)


## A place has been reached, or the next one is another.
func note(next: int) -> void:
	_page.next = next
	_page.queue_redraw()
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
