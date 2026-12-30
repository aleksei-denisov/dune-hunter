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
var _quad := MeshInstance3D.new()
var _beam := MeshInstance3D.new()
var _far := Label3D.new()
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
	var q := QuadMesh.new()
	q.size = Vector2(WIDE, WIDE * PIX.y / PIX.x)
	_quad.mesh = q
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_test_disabled, fog_disabled, shadows_disabled;\nuniform sampler2D face : source_color, filter_linear_mipmap;\nvoid fragment() { vec4 c = texture(face, UV); ALBEDO = c.rgb / max(c.a, 0.02) * 2.4; ALPHA = c.a; }"
	m.set_shader_parameter("face", _view.get_texture())
	_quad.material_override = m
	add_child(_quad)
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
	_far.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_far.fixed_size = true
	_far.no_depth_test = true
	_far.pixel_size = 0.0011
	_far.font_size = 34
	_far.outline_size = 9
	_far.modulate = Color(0.75, 0.93, 1.0)
	add_child(_far)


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
	_quad.global_transform = Transform3D((side * Basis(Vector3.UP, -0.42) * Basis(Vector3.RIGHT, -0.10)).scaled(Vector3.ONE * scale_), buggy + _at)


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
	_far.global_position = camera.global_position + (at + Vector3(0, 4.0 + d * 0.05, 0) - camera.global_position).normalized() * minf(d, 60.0)
	_far.text = "%.1f км" % (away / 1000.0) if away > 950.0 else "%d м" % (roundi(away / 10.0) * 10)
