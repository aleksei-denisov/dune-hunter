class_name WorldHud
extends Node3D
## What the player has to know, standing in the world: speed, revs and gear float beside the
## buggy, a column of light marks the goal. Only for the outside cameras: in the cabin the
## real instruments do it.

const PIX := Vector2i(720, 400)
const WIDE := 2.45            # m

var sim: BuggySim
var trip: MapView.Trip
var _view := SubViewport.new()
var _face: Face
var flat := Control.new()     # over the 3D picture: figures must not smear, nor change with the light
var _quad := Polygon2D.new()
var _beam := MeshInstance3D.new()
var _far := Label.new()
var _yaw := 0.0
var _at := Vector3.ZERO
var _fresh := true


class Face extends Control:
	var sim: BuggySim
	var rev := 0.0
	var speed := 0.0
	var air := 0.0
	var air_show := 0.0

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var white := Color(1, 1, 1, 0.96)
		var dim := Color(1, 1, 1, 0.82)
		var amber := Color("ffb43c")
		# revs: a scale that rises to the right
		var n := 34
		for i in n:
			var t := (i + 0.5) / n
			var h := lerpf(16.0, 62.0, t * t)
			var x := 24.0 + t * 660.0
			var lit := t <= rev
			var c := Color("ff4a2a") if t > 0.90 else (amber if t > 0.72 else white)
			c.a = 0.95 if lit else 0.26
			draw_line(Vector2(x + h * 0.06, 84), Vector2(x + h * 0.06, 80 - h), Color(0.05, 0.03, 0.02, 0.30), 17.0)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 6, 82), Vector2(x + 6, 82), Vector2(x + 6 + h * 0.12, 82 - h), Vector2(x - 6 + h * 0.12, 82 - h)]), c)
		_out(font, Vector2(10, 260), "%d" % roundi(speed), 210, white, HORIZONTAL_ALIGNMENT_RIGHT, 400)
		_out(font, Vector2(428, 258), "км/ч", 44, dim, HORIZONTAL_ALIGNMENT_LEFT, 200)
		_out(font, Vector2(560, 250), sim.gear_label(), 150, amber, HORIZONTAL_ALIGNMENT_CENTER, 140)
		# only what is at work right now
		var words := []
		if sim.handbrake > 0.1:
			words.append(["РУЧНИК", Color("ff5a3a")])
		if sim.tc and sim.tc_factor < 0.95:
			words.append(["TC", amber])
		if sim.abs_active:
			words.append(["ABS", amber])
		if sim.boost > 0.15:
			words.append(["%.1f бар" % sim.boost, Color("9fe0ff")])
		var names := ["перед", "центр", "зад"]
		var kinds := [sim.p.front_diff, sim.p.center_diff, sim.p.rear_diff]
		var df := sim.p.drive_front_share()
		var used := [df > 0.0, df > 0.0 and df < 1.0, df < 1.0]
		var x := 24.0
		for i in 3:
			if not used[i] or kinds[i] == "open":
				continue
			var on: bool = sim.diff_on[i]
			draw_circle(Vector2(x + 12, 312), 10, amber if on else Color(1, 1, 1, 0.22))
			_out(font, Vector2(x + 30, 328), names[i], 46, white if on else dim, HORIZONTAL_ALIGNMENT_LEFT, 150)
			x += 176.0
		# how hot the engine is: a little thermometer that fills up
		if sim.harm:
			var hot: float = sim.harm.heat
			var c := white if hot < Damage.HOT - 15.0 else (amber if hot < Damage.HOT else Color("ff4a2a"))
			var full := clampf((hot - Gauges.COLD) / 120.0, 0.05, 1.0)
			draw_line(Vector2(580, 284), Vector2(580, 318), Color(0.05, 0.03, 0.02, 0.62), 16.0)
			draw_circle(Vector2(580, 322), 14.0, Color(0.05, 0.03, 0.02, 0.62))
			draw_line(Vector2(580, 318 - 36.0 * full), Vector2(580, 318), c, 8.0)
			draw_circle(Vector2(580, 322), 9.5, c)
			_out(font, Vector2(602, 328), "%d°" % roundi(hot), 46, c, HORIZONTAL_ALIGNMENT_LEFT, 130)
		if air_show > 0.0:
			_out(font, Vector2(24, 388), "в воздухе %.1f с" % air, 48, Color(1, 0.86, 0.45, minf(air_show, 1.0)), HORIZONTAL_ALIGNMENT_LEFT, 420)
		x = 696.0
		for w in words:
			var wide := font.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
			x -= wide
			_out(font, Vector2(x, 386), w[0], 40, w[1], HORIZONTAL_ALIGNMENT_LEFT, -1)
			x -= 26.0

	func _out(font: Font, at: Vector2, s: String, px: int, c: Color, align: HorizontalAlignment, w: float) -> void:
		draw_string_outline(font, at, s, align, w, px, 16, Color(0.05, 0.03, 0.02, 0.62 * c.a))
		draw_string(font, at, s, align, w, px, c)


func _init(car: BuggySim, track: MapView.Trip) -> void:
	sim = car
	trip = track
	_view.size = PIX
	_view.transparent_bg = true
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_face = Face.new()
	_face.sim = car
	_face.size = Vector2(PIX)
	_view.add_child(_face)
	add_child(_view)
	flat.set_anchors_preset(Control.PRESET_FULL_RECT)
	flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# a flat sheet seen at an angle: `to_sheet` finds the place on it behind each point of the screen
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type canvas_item;\nuniform sampler2D face : filter_linear_mipmap;\nuniform mat3 to_sheet;\nvarying vec2 at;\nvoid vertex() { at = VERTEX; }\nvoid fragment() { vec3 q = to_sheet * vec3(at, 1.0); vec2 uv = q.xy / q.z; if (q.z <= 0.0 || uv != clamp(uv, 0.0, 1.0)) { discard; } vec4 c = texture(face, uv); COLOR = vec4(c.rgb / max(c.a, 0.02), c.a); }"
	m.set_shader_parameter("face", _view.get_texture())
	_quad.material = m
	flat.add_child(_quad)
	var tube := CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 20
	_beam.mesh = tube
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.extra_cull_margin = 1000.0
	var g := ShaderMaterial.new()
	g.shader = Shader.new()
	g.shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_back, fog_disabled, shadows_disabled;\nvoid fragment() { float up = pow(clamp(UV.y * 2.0, 0.0, 1.0), 1.4); float core = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0); ALBEDO = vec3(0.35, 0.75, 1.0) * core * up * 0.9; }"
	_beam.material_override = g
	add_child(_beam)
	_far.add_theme_font_size_override("font_size", 17)
	_far.add_theme_constant_override("outline_size", 5)
	_far.add_theme_color_override("font_color", Color(0.75, 0.93, 1.0))
	_far.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	flat.add_child(_far)


## shown = the floating panel. The goal is marked in the cabin as well.
func live(dt: float, camera: Camera3D, buggy: Vector3, shown: bool, scale_: float, ground: Ground) -> void:
	_mark(camera, ground)
	_quad.visible = shown
	if not shown:
		_fresh = true
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_face.rev = lerpf(_face.rev, clampf(sim.rpm / sim.p.redline, 0.0, 1.0), 1.0 - exp(-dt * 25.0))
	_face.speed = lerpf(_face.speed, absf(sim.vx) * 3.6, 1.0 - exp(-dt * 15.0))
	if sim.air_time > 0.25:
		_face.air = sim.air_time
		_face.air_show = 2.0
	else:
		_face.air_show = maxf(_face.air_show - dt, 0.0)
	_face.queue_redraw()
	# beside the buggy, turned in towards the player; it follows a moment later
	var b := camera.global_basis
	var yaw := atan2(b.z.x, b.z.z)
	_yaw = yaw if _fresh else lerp_angle(_yaw, yaw, 1.0 - exp(-dt * 10.0))
	var side := Basis(Vector3.UP, _yaw)
	var want := side * Vector3(2.45, 0.25, 0.2) * scale_
	_at = want if _fresh else _at.lerp(want, 1.0 - exp(-dt * 8.0))
	_fresh = false
	_lay(camera, Transform3D((side * Basis(Vector3.UP, -0.42) * Basis(Vector3.RIGHT, -0.10)).scaled(Vector3.ONE * scale_), buggy + _at))


## Draw the sheet where it would stand in the world.
func _lay(camera: Camera3D, to: Transform3D) -> void:
	var size := flat.size
	var own := camera.global_transform.affine_inverse() * to
	var half := Vector2(WIDE, WIDE * PIX.y / PIX.x) * 0.5
	var corners := PackedVector2Array()
	for c in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var p: Vector3 = own * Vector3(c.x * half.x, c.y * half.y, 0)
		if p.z > -0.1:
			_quad.visible = false
			return
		corners.append(_on_screen(p, camera.fov, size))
	_quad.polygon = corners
	# columns: one sheet's width, one sheet's height downwards, its upper left corner
	var sheet := Basis(own.basis.x * half.x * 2.0, -own.basis.y * half.y * 2.0, own * Vector3(-half.x, half.y, 0))
	var f := size.y * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	var ray := Basis(Vector3(1.0 / f, 0, 0), Vector3(0, -1.0 / f, 0), Vector3(-size.x * 0.5 / f, size.y * 0.5 / f, -1.0))
	(_quad.material as ShaderMaterial).set_shader_parameter("to_sheet", sheet.inverse() * ray)


static func _on_screen(p: Vector3, fov: float, size: Vector2) -> Vector2:
	var f := size.y * 0.5 / tan(deg_to_rad(fov) * 0.5)
	return Vector2(size.x * 0.5 - p.x / p.z * f, size.y * 0.5 + p.y / p.z * f)


func _mark(camera: Camera3D, ground: Ground) -> void:
	var on := trip.has_goal()
	_beam.visible = on
	_far.visible = on
	if not on:
		return
	var here := Vector2(sim.world_x(), sim.world_z())
	var away := here.distance_to(trip.goal)
	if away < 25.0:
		trip.goal = Vector2.INF
		return
	var at := Vector3(trip.goal.x - sim.origin_x, ground.height(trip.goal.x, trip.goal.y), trip.goal.y - sim.origin_z)
	var d := maxf(camera.global_position.distance_to(at), 1.0)
	var high := 90.0 + d * 0.35
	_beam.global_transform = Transform3D(Basis.from_scale(Vector3(clampf(d * 0.006, 1.2, 40.0), high, clampf(d * 0.006, 1.2, 40.0))), at + Vector3(0, high * 0.5 - 2.0, 0))
	# the figure stands on the horizon at most, never behind a mountain out of sight
	var p := camera.global_transform.affine_inverse() * (at + Vector3(0, 4.0 + d * 0.05, 0))
	_far.visible = p.z < -0.5
	if _far.visible:
		_far.text = "%.1f км" % (away / 1000.0) if away > 950.0 else "%d м" % (roundi(away / 10.0) * 10)
		_far.position = _on_screen(p, camera.fov, flat.size) - _far.get_minimum_size() * 0.5
