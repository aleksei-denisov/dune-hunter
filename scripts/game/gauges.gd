class_name Gauges
extends Node3D
## Working instruments: speed, revs, boost, oil pressure, the gear and the lamps of the
## three differential locks. The faces are drawn once into a picture, the needles are moved.

const AT: Array[Vector3] = [Vector3(-0.275, 0.515, -0.690), Vector3(-0.135, 0.515, -0.690), Vector3(0.000, 0.525, -0.692), Vector3(0.082, 0.525, -0.692)]
const R: Array[float] = [0.062, 0.062, 0.036, 0.036]
const FROM := -2.36               # rad, angle of the lowest mark, clockwise from the top
const TO := 2.36
const PIX := 512

var sim: BuggySim
var black_paint: Material      # the paint shader of the buggy
var _needles: Array[Node3D] = []
var _shown: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _face: Faces
var _view: SubViewport
var _lamps: Array[StandardMaterial3D] = []
var _state := ""


## The picture with all faces: four dials and the gear next to each other.
class Faces extends Control:
	var redline := 6800.0
	var gear := "1"

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(0, 0, PIX * 5, PIX), Color("101113"))
		_dial(font, 0, "km/h", 160, 20, 10, 1.0, 999)
		_dial(font, 1, "RPM x1000", 8, 1, 0.5, 1.0, redline / 1000.0)
		_dial(font, 2, "BOOST bar", 2, 1, 0.25, 1.0, 1.5)
		_dial(font, 3, "OIL bar", 8, 2, 1, 1.0, 999)
		draw_string(font, Vector2(PIX * 4, PIX * 0.86), gear, HORIZONTAL_ALIGNMENT_CENTER, PIX, 440, Color("ffb020"))

	func _dial(font: Font, i: int, name_: String, top: float, big: float, small: float, _k: float, red: float) -> void:
		var c := Vector2(PIX * (i + 0.5), PIX * 0.5)
		var r := PIX * 0.5
		var tiny := i > 1
		if red < top:
			draw_arc(c, r * 0.90, lerpf(FROM, TO, red / top) - PI / 2, TO - PI / 2, 40, Color("d8281a"), r * 0.10)
		var v := 0.0
		while v <= top + 0.001:
			var a := lerpf(FROM, TO, v / top) - PI / 2
			var d := Vector2(cos(a), sin(a))
			var main := absf(v / big - roundf(v / big)) < 0.01
			draw_line(c + d * r * 0.95, c + d * r * (0.78 if main else 0.86), Color("f2efe4"), r * (0.030 if main else 0.016), true)
			if main:
				var px := int(r * (0.30 if tiny else (0.17 if i == 0 else 0.24)))
				draw_string(font, c + d * r * 0.61 + Vector2(-r * 0.3, px * 0.36), str(int(v)), HORIZONTAL_ALIGNMENT_CENTER, r * 0.6, px, Color("f2efe4"))
			v += small
		draw_string(font, c + Vector2(-r * 0.7, r * 0.44), name_, HORIZONTAL_ALIGNMENT_CENTER, r * 1.4, int(r * (0.19 if tiny else 0.13)), Color("b9b5a6"))


func _init(car: BuggySim) -> void:
	sim = car
	_view = SubViewport.new()
	_view.size = Vector2i(PIX * 5, PIX)
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_face = Faces.new()
	_face.size = Vector2(PIX * 5, PIX)
	_view.add_child(_face)
	add_child(_view)
	var tilt := Basis(Vector3.RIGHT, -0.25)           # a face that looks at the driver
	for i in 4:
		_plane(i, R[i] * 0.97, Transform3D(tilt, AT[i] + tilt * Vector3(0, 0, 0.007)), true)
		var needle := Node3D.new()
		needle.transform = Transform3D(tilt, AT[i] + tilt * Vector3(0, 0, 0.0095))
		add_child(needle)
		var n := Node3D.new()
		needle.add_child(n)
		var k := MeshInstance3D.new()
		var b := PrismMesh.new()
		b.size = Vector3(R[i] * 0.085, R[i] * 0.98, 0.0012)
		k.mesh = b
		k.position.y = R[i] * 0.32
		k.material_override = _glow(Color("ff4a18"), 0.35)
		n.add_child(k)
		var cap := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = R[i] * 0.12
		cy.bottom_radius = R[i] * 0.13
		cy.height = 0.004
		cap.mesh = cy
		cap.rotation.x = PI / 2
		cap.material_override = _glow(Color("151517"), 0.0)
		n.add_child(cap)
		for m in [k, cap]:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_needles.append(n)
	# gear display and three lamps over the switches
	_plane(4, 0.021, Transform3D(tilt, Vector3(0.165, 0.525, -0.6985)), false)
	for i in 3:
		var lamp := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.0075
		s.height = 0.010
		s.radial_segments = 16
		s.rings = 8
		lamp.mesh = s
		lamp.position = Vector3(0.220 + i * 0.034, 0.525, -0.698)
		var m := _glow(Color("ff9a10"), 0.0)
		lamp.material_override = m
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lamps.append(m)
		add_child(lamp)


## The navigator, clamped to the grab bar and turned to the driver. pic = what its screen shows.
func mount(pic: Texture2D) -> void:
	var node := Node3D.new()
	node.transform = Transform3D((Basis(Vector3.UP, -0.50) * Basis(Vector3.RIGHT, -0.12)).scaled(Vector3.ONE * 1.12), Vector3(0.175, 0.738, -0.548))
	add_child(node)
	var k := Parts.new()
	k.use(Color("17181a"), 0.6, 0.0)
	k.box(Vector3(0.164, 0.122, 0.018), Vector3.ZERO, 0.007)
	k.use(Color("232427"), 0.8, 0.0)
	for x: float in [-1.0, 1.0]:                # rubber corners
		for y: float in [-1.0, 1.0]:
			k.box(Vector3(0.026, 0.024, 0.023), Vector3(x * 0.072, y * 0.052, 0), 0.006)
	k.use(Color("2c2d30"), 0.5, 0.6)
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
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.02, 0.02)
	m.roughness = 0.18
	m.emission_enabled = true
	m.emission_texture = pic
	m.emission_energy_multiplier = 1.15
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	glass.material_override = m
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
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2((cell + 0.5 + p.x * (0.5 if is_round else 0.55)) / 5.0, 0.5 - p.y * (0.5 if is_round else 0.55)))
			st.add_vertex(Vector3(p.x, p.y, 0) * r)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _view.get_texture()
	m.roughness = 0.45
	m.emission_enabled = true
	m.emission_texture = _view.get_texture()
	m.emission_energy_multiplier = 0.25 if is_round else 1.6
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	st.set_material(m)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func live(dt: float) -> void:
	var oil := clampf(sim.rpm / 6800.0, 0.0, 1.0) * 4.6 + 1.0 if sim.rpm > 300.0 else 0.0
	var want: Array[float] = [absf(sim.vx) * 3.6 / 160.0, sim.rpm / 8000.0, sim.boost / 2.0, oil / 8.0]
	for i in 4:
		_shown[i] = lerpf(_shown[i], clampf(want[i], 0.0, 1.03), 1.0 - exp(-dt * [9.0, 22.0, 14.0, 3.0][i]))
		_needles[i].rotation.z = -lerpf(FROM, TO, _shown[i])
	for i in 3:
		var there := i == 2 or sim.p.drivetrain != "RWD"
		_lamps[i].emission_energy_multiplier = 3.0 if sim.diff_on[i] and there else 0.0
		_lamps[i].albedo_color = Color("ff9a10") if sim.diff_on[i] and there else Color("4a3210")
	var state := "%s %.0f" % [sim.gear_label(), sim.p.redline]
	if state != _state:
		_state = state
		_face.gear = sim.gear_label()
		_face.redline = sim.p.redline
		_face.queue_redraw()
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
