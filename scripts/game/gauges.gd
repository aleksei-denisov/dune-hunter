class_name Gauges
extends Node3D
## Working instruments: speed, revs, boost, oil pressure and its heat, the gear and the lamps of the
## three differential locks. The faces are drawn into a picture, the needles are moved.
## The scales belong to this very buggy: the revs end a little above its limiter, the speed a
## little above what it can reach, and without a turbo there is no boost gauge at all.

const AT: Array[Vector3] = [Vector3(-0.275, 0.515, -0.690), Vector3(-0.135, 0.515, -0.690), Vector3(0.000, 0.525, -0.692), Vector3(0.082, 0.525, -0.692), Vector3(0.164, 0.525, -0.692)]
const R: Array[float] = [0.062, 0.062, 0.036, 0.036, 0.036]
const FROM := -2.36               # rad, angle of the lowest mark, clockwise from the top
const TO := 2.36
const PIX := 512
const CELLS := 9                 # five faces and eight gears of half the width
const COLD := 60.0               # °C at the lowest mark of the heat
const GEARS := "RN123456"

var sim: BuggySim
var black_paint: Material      # the paint shader of the buggy
var turbo_case: Node3D         # the ring around the boost gauge
var _dials: Array[ShaderMaterial] = []      # five and the gear
var _nodes: Array[MeshInstance3D] = []
var _shown: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _face: Faces
var _screen: ShaderMaterial    # of the navigator
var _view: SubViewport
var _lamps: Array[StandardMaterial3D] = []
var _alarm: StandardMaterial3D # red: no oil pressure (steady) or too hot (blinks)
var _clock := 0.0
var _gear := -9
var _drawn := false            # the picture of the faces is up to date
var _look_again := 0.0         # s until the setup is compared with the scales
var _setup := 0                # what the scales were made for


## The picture with all faces: four dials next to each other, then the gears.
class Faces extends Control:
	var scales := []          # per dial [last mark, step with a figure, step of the small marks, red from]

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0c0d0f"))
		for i in scales.size():
			_dial(i, ["км/ч", "x1000", "турбо", "масло", "мотор °C"][i], scales[i][0], scales[i][1], scales[i][2], scales[i][3])
		for i in GEARS.length():
			draw_string(Shop.bold(), Vector2(PIX * 5 + i * PIX * 0.5, PIX * 0.70), GEARS[i], HORIZONTAL_ALIGNMENT_CENTER, PIX * 0.5, 280, Color("ffb020"))

	## Few figures and big ones: on the screen a dial is hardly larger than a coin.
	func _dial(i: int, name_: String, top: float, big: float, small: float, red: float) -> void:
		var font := Shop.bold()
		var c := Vector2(PIX * (i + 0.5), PIX * 0.5)
		var r := PIX * 0.5
		var tiny := i > 1
		if red < top:
			draw_arc(c, r * 0.89, lerpf(FROM, TO, red / top) - PI / 2, TO - PI / 2, 40, Color("e02a18"), r * 0.13)
		var long := int(top) >= 100
		var figure := "%.1f" if big < 1.0 else "%.0f"
		var v := 0.0
		while v <= top + 0.001:
			var a := lerpf(FROM, TO, v / top) - PI / 2
			var d := Vector2(cos(a), sin(a))
			var main := absf(v / big - roundf(v / big)) < 0.01
			var half := absf(v / big * 2.0 - roundf(v / big * 2.0)) < 0.01
			if main or half or not tiny:
				draw_line(c + d * r * 0.96, c + d * r * (0.76 if main else 0.84), Color("fbf7ea"), r * (0.050 if main else 0.026), true)
			if main:
				var px := int(r * (0.40 if tiny else (0.32 if not long else (0.30 if top / big < 4.5 else 0.25))) * (0.8 if big < 1.0 else 1.0))
				draw_string(font, c + d * r * (0.53 if i == 0 else 0.56) + Vector2(-r * 0.4, px * 0.36), figure % (v + (COLD if i == 4 else 0.0)), HORIZONTAL_ALIGNMENT_CENTER, r * 0.8, px, Color("fbf7ea"))
			v += small
		draw_string(font, c + Vector2(-r * 0.7, r * (0.82 if tiny else 0.74)), name_, HORIZONTAL_ALIGNMENT_CENTER, r * 1.4, int(r * (0.27 if tiny else 0.20)), Color("cfc9b6"))


func _init(car: BuggySim) -> void:
	sim = car
	_view = SubViewport.new()
	_view.size = Vector2i(PIX * CELLS, PIX)
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_face = Faces.new()
	_face.scales = scales(sim.p)
	_face.size = Vector2(PIX * CELLS, PIX)
	_view.add_child(_face)
	add_child(_view)
	RenderingServer.frame_post_draw.connect(_keep)
	var tilt := Basis(Vector3.RIGHT, -0.25)           # a face that looks at the driver
	for i in 5:
		_plane(i, R[i] * 0.97, Transform3D(tilt, AT[i] + tilt * Vector3(0, 0, 0.007)), true)
	# gear display and three lamps over the switches
	_plane(5, 0.021, Transform3D(tilt, Vector3(0.229, 0.525, -0.6985)), false)
	for i in 4:
		var lamp := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.0075
		s.height = 0.010
		s.radial_segments = 16
		s.rings = 8
		lamp.mesh = s
		lamp.position = Vector3(0.264 + i * 0.024, 0.525, -0.698)
		var m := _glow(Color("ff9a10") if i < 3 else Color("ff1c08"), 0.0)
		lamp.material_override = m
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i < 3:
			_lamps.append(m)
		else:
			_alarm = m
		add_child(lamp)


## The navigator, clamped to the grab bar and turned to the driver. pic = what its screen shows.
func mount(pic: Texture2D) -> void:
	var node := Node3D.new()
	node.transform = Transform3D((Basis(Vector3.UP, -0.50) * Basis(Vector3.RIGHT, -0.12)).scaled(Vector3.ONE * 1.12), Vector3(0.175, 0.738, -0.548))
	add_child(node)
	var k := Parts.new()
	k.use(Color("17181a", 0.96), 0.6, 0.0)
	k.box(Vector3(0.164, 0.122, 0.018), Vector3.ZERO, 0.007)
	k.use(Color("232427", 0.96), 0.8, 0.0)
	for x: float in [-1.0, 1.0]:                # rubber corners
		for y: float in [-1.0, 1.0]:
			k.box(Vector3(0.026, 0.024, 0.023), Vector3(x * 0.072, y * 0.052, 0), 0.006)
	k.use(Color("2c2d30", 0.96), 0.5, 0.6)
	k.rod(Vector3(0, -0.02, -0.008), Vector3(0, -0.02, -0.030), 0.013, 16)
	k.rod(Vector3(0, -0.02, -0.026), Vector3(0.004, -0.062, -0.014), 0.008, 12)
	k.box(Vector3(0.030, 0.034, 0.034), Vector3(0.004, -0.071, -0.012), 0.006, Basis(Vector3.UP, 0.50))
	for i in 3:                                  # keys under the screen
		k.box(Vector3(0.016, 0.0045, 0.004), Vector3((i - 1) * 0.030, -0.0555, 0.009), 0.0015)
	k.node(node, black_paint)
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.140, 0.105)
	glass.mesh = q
	glass.position = Vector3(0, 0.003, 0.0095)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/screen.gdshader")
	m.set_shader_parameter("pic", pic)
	glass.material_override = m
	_screen = m
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(glass)


static func _glow(c: Color, light: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = light
	return m


func _plane(cell: int, r: float, at: Transform3D, is_round: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40 if is_round else 4
	for i in n:
		for c in [Vector2.ZERO, Vector2.from_angle(PI / 4 - TAU * i / n), Vector2.from_angle(PI / 4 - TAU * (i + 1) / n)]:
			var p: Vector2 = c * (1.0 if is_round else 1.2)
			var q: Vector2 = c if is_round else c * sqrt(2.0)
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(0.5 + q.x * 0.5, 0.5 - q.y * 0.5))
			st.add_vertex(Vector3(p.x, p.y, 0) * r)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/dial.gdshader")
	m.set_shader_parameter("faces", _view.get_texture())
	m.set_shader_parameter("needle", is_round)
	m.set_shader_parameter("light", 0.30 if is_round else 1.6)
	if is_round:
		m.set_shader_parameter("part", Vector4(float(cell) / CELLS, 0.0, 1.0 / CELLS, 1.0))
	_dials.append(m)
	st.set_material(m)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nodes.append(node)
	add_child(node)


## The faces as they were just drawn, kept as a picture with smaller copies of itself.
## Without those the thin strokes break up as soon as the dial is small on the screen.
func _keep() -> void:
	if _drawn or not is_inside_tree():
		return
	_drawn = true
	var pic := _view.get_texture().get_image()
	if pic == null or pic.is_empty():
		return
	pic.generate_mipmaps()
	var tex := ImageTexture.create_from_image(pic)
	for m in _dials:
		m.set_shader_parameter("faces", tex)


func live(dt: float) -> void:
	var oil := clampf(sim.rpm / 6800.0, 0.0, 1.0) * 4.6 + 1.0 if sim.rpm > 300.0 else 0.0
	_clock = fmod(_clock + dt, 10.0)
	var red := 0.0
	if sim.harm and sim.harm.level != Damage.OFF:
		var held := sim.harm.pressure()
		if held < 1.0:             # the pump draws air now and then
			oil *= held * (1.0 - 0.35 * (1.0 - held) * (0.5 + 0.5 * sin(_clock * 9.0) * sin(_clock * 5.3)))
		if held < 0.75 or sim.harm.is_dead() or sim.harm.belt <= 0.0:
			red = 1.0
		elif sim.harm.heat > Damage.HOT:
			red = float(fmod(_clock, 0.6) < 0.35)
	_alarm.emission_energy_multiplier = 4.0 * red
	_alarm.albedo_color = Color("ff1c08") if red > 0.0 else Color("431009")
	var want: Array[float] = [absf(sim.vx) * 3.6 / _face.scales[0][0], sim.rpm / 1000.0 / _face.scales[1][0], sim.boost / _face.scales[2][0], oil / 8.0,
			((sim.harm.heat if sim.harm else 80.0) - COLD) / _face.scales[4][0]]
	for i in 5:
		_shown[i] = lerpf(_shown[i], clampf(want[i], 0.0, 1.03), 1.0 - exp(-dt * [9.0, 22.0, 14.0, 3.0, 2.0][i]))
		_dials[i].set_shader_parameter("turn", lerpf(FROM, TO, _shown[i]))
	for i in 3:
		var there := i == 2 or sim.p.drivetrain != "RWD"
		_lamps[i].emission_energy_multiplier = 3.0 if sim.diff_on[i] and there else 0.0
		_lamps[i].albedo_color = Color("ff9a10") if sim.diff_on[i] and there else Color("4a3210")
	if sim.gear != _gear:
		_gear = sim.gear
		_dials[5].set_shader_parameter("part", Vector4((5.0 + 0.5 * maxi(GEARS.find(sim.gear_label()), 0) + 0.05) / CELLS, 0.21, 0.4 / CELLS, 0.58))
	if _screen:
		_screen.set_shader_parameter("bright", lerpf(0.30, 1.15, Look.level))
	for i in 6:
		_dials[i].set_shader_parameter("light", (0.30 if i < 5 else 1.6) * lerpf(0.42, 1.0, Look.level))
	_look_again -= dt
	if _look_again <= 0.0:
		_look_again = 0.25
		_fit()


## The setup has changed: other scales, and the boost gauge comes or goes.
func _fit() -> void:
	var p := sim.p
	var turbo := p.boost_bar > 0.0
	_nodes[2].visible = turbo
	if turbo_case:
		turbo_case.visible = turbo
	var now := [p.max_power_hp, p.max_torque, p.torque_rpm, p.redline, p.boost_bar, p.boost_spool, p.gears, p.final_drive, p.mass, p.drivetrain, p.radius_rear].hash()
	if now == _setup:
		return
	_setup = now
	var want := scales(p)
	if want != _face.scales:
		_face.scales = want
		_face.queue_redraw()
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		_drawn = false


## Per dial: last mark, step with a figure, step of the small marks, where the red begins.
static func scales(p: BuggyParams) -> Array:
	var fast := Bench.top_speed(p) * 1.04
	var step := 20.0 if fast <= 120.0 else (40.0 if fast <= 240.0 else 60.0)
	var red := p.redline / 1000.0
	var revs := ceilf(red + 0.6)
	var by := 1.0
	if revs > 9.0:
		revs = ceilf(revs * 0.5) * 2.0
		by = 2.0
	var full := maxf(p.boost_bar, 0.05)
	var bar := 0.5 if full <= 0.42 else (1.0 if full <= 0.85 else (2.0 if full <= 1.7 else 3.0))
	return [[maxf(ceilf(fast / step) * step, 80.0), step, step * 0.25, 9999.0], [revs, by, by * 0.5, red],
			[bar, 0.5 if bar <= 0.5 else 1.0, bar / 8.0, minf(full * 1.08, bar * 0.97)], [8.0, 4.0, 1.0, 999.0], [120.0, 60.0, 15.0, Damage.HOT - COLD]]
