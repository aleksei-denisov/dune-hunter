class_name Proving
extends Node3D
## The proving ground behind the setup screen: the player's own buggy drives a short test over
## and over, and a blue shadow of it drives the same with the setup it had before.

const SHADOW := Color(0.25, 0.62, 1.0)

var kind := "bumps"
var pace := 1.0               # slow motion below 1
var now: Bench.Run
var was: Bench.Run            # null while nothing has changed
var trace := {}               # what the chart shows: "now", "was", "now_old", "was_old"
var orbit := Vector2(0.62, 0.10)      # rad, where the camera stands: round, up
var far := 6.4
var _view: BuggyView
var _shadow := Node3D.new()
var _shell := Node3D.new()
var _hubs: Array[Node3D] = []
var _spins: Array[Node3D] = []
var _grounds := {}
var _sand: ShaderMaterial
var _beat := 0.0
var _again := 0.0
var _at := Vector3.ZERO
var _from := {"pos": Vector3.ZERO, "rot": Quaternion.IDENTITY}
var _game: BuggySim
var hold := false             # it stands still, to be washed
var _close := 0.0             # 0 .. 1, the camera steps up to the washing
var _light := CameraAttributesPractical.new()


func _init(sand: ShaderMaterial) -> void:
	_sand = sand
	_light.exposure_multiplier = 0.66        # the buggy stands in the full sun here
	add_child(_poles())
	hide()


## Borrow the model from the game. p = the live setup, before = the one to compare with.
func open(view: BuggyView, before: BuggyParams) -> void:
	_view = view
	_game = view.sim
	view.on_show = true
	if _hubs.is_empty():
		_copy_shape()
	show()
	compare(before)
	now = _run(_game.p)
	_wire(now.sim)
	drive(kind)


func close(camera: Camera3D) -> void:
	camera.attributes = null
	hide()
	_wire(_game)
	_view.on_show = false
	now = null
	was = null


func _wire(car: BuggySim) -> void:
	_view.sim = car
	_view.driver.sim = car
	_view.gauges.sim = car
	_view.snap()


## It drives here as broken as it is, but nothing gets worse.
func _run(p: BuggyParams) -> Bench.Run:
	var run := Bench.Run.new(kind, p, _game)
	if _game.harm and not _game.harm.is_whole():
		run.sim.harm = _game.harm.copy()
		run.sim.rebuild()
		run.restart()
	return run


## The damage of the player's buggy has changed.
func fit() -> void:
	if now == null:
		return
	now = _run(_game.p)
	_wire(now.sim)
	if was:
		was = _run(was.sim.p)
	restart()


func compare(before: BuggyParams) -> void:
	was = _run(before) if before else null
	_shadow.visible = was != null
	if now:
		restart()


func drive(what: String) -> void:
	kind = what
	trace = {"now": PackedFloat32Array(), "was": PackedFloat32Array(), "now_old": PackedFloat32Array(), "was_old": PackedFloat32Array()}
	for k in _grounds:
		_grounds[k].visible = k == what
	if not _grounds.has(what):
		_grounds[what] = _lay(Bench.Track.new(what))
		add_child(_grounds[what])
	now = _run(_game.p)
	_wire(now.sim)
	if was:
		was = _run(was.sim.p)
	restart()


func restart() -> void:
	_again = 0.0
	for k in ["now", "was"]:
		if trace.has(k):
			if trace[k].size() > 60:
				trace[k + "_old"] = trace[k]
			trace[k] = PackedFloat32Array()
	now.sim.diff_on = _game.diff_on.duplicate()
	now.restart()
	_view.snap()
	if was:
		was.sim.diff_on = _game.diff_on.duplicate()
		was.restart()
		_from = {"pos": was.sim.pos, "rot": was.sim.rot}


## A setting has moved: it works at once, and shortly after both start afresh together.
func changed() -> void:
	now.sim.rebuild()
	_again = 0.35


## Every physics tick.
func step(dt: float) -> void:
	if hold:
		return
	if _again > 0.0:
		_again -= dt
		if _again <= 0.0:
			restart()
	_beat += pace
	if _beat < 1.0:
		return
	_beat -= 1.0
	_view.remember()
	now.step()
	trace["now"].append(_reading(now))
	if was:
		_from = {"pos": was.sim.pos, "rot": was.sim.rot}
		was.step()
		trace["was"].append(_reading(was))
	if now.done():
		restart()


## What tells most about this test.
static func _reading(run: Bench.Run) -> float:
	var s := run.sim
	match run.kind:
		"start", "stop":
			return maxf(s.vx * 3.6, 0.0)
		"turn":
			return absf(rad_to_deg(asin(clampf(s.basis.x.y, -1.0, 1.0))))
	return (s.compression(2) + s.compression(3)) * 50.0


## Every frame. shift = how far the picture moves, in screen halves, so the panels do not cover it.
func frame(dt: float, camera: Camera3D, shift: Vector2) -> void:
	var f := clampf(_beat + Engine.get_physics_interpolation_fraction() * pace, 0.0, 1.0) if pace < 1.0 else Engine.get_physics_interpolation_fraction()
	_view.draw(f)
	_view.live(dt * pace)
	if was:
		_pose(f)
	var at := _view.position
	_at = at if at.distance_to(_at) > 6.0 else Vector3(at.x, lerpf(_at.y, at.y, 1.0 - exp(-dt * 5.0)), at.z)
	var way := _view.sim.vel
	var turn := atan2(way.x, -way.z) if kind == "turn" and Vector2(way.x, way.z).length() > 3.0 else 0.0
	var b := Basis(Vector3.UP, PI - orbit.x * PI - turn) * Basis(Vector3.RIGHT, -orbit.y)
	_close = move_toward(_close, float(hold), dt / 1.1)
	var eye := _at + b.z * lerpf(far, minf(far, 5.0), smoothstep(0.0, 1.0, _close)) * 1.35
	eye.y = maxf(eye.y, now.sim.ground.height(eye.x, eye.z) + 0.25)
	camera.transform = Transform3D(b, eye)
	# the buggy stands in the middle of the free part of the screen, without a slanted view
	var near := 0.1
	var high := 2.0 * near * tan(deg_to_rad(19.0))
	var size := get_viewport().get_visible_rect().size
	_light.exposure_multiplier = lerpf(1.7, 0.66, clampf(Look.day.get_luminance() * 1.6, 0.0, 1.0))      # it stands in the full sun here
	camera.attributes = _light
	camera.set_frustum(high, Vector2(-shift.x * 0.5 * high * size.x / size.y, -shift.y * 0.5 * high), near, 7000.0)


func _pose(f: float) -> void:
	var s := was.sim
	_shadow.transform = Transform3D(Basis(_from.rot.slerp(s.rot, f)), _from.pos.lerp(s.pos, f))
	_shell.position = Vector3(0, _view._floor0 - s.p.cg_above_floor, _view._a0 - s.p.a())
	for i in 4:
		_hubs[i].position = s.hub_local(i)
		_hubs[i].rotation.y = -s.steer if i < 2 else 0.0
		_spins[i].rotation.x = -s.spin_angle[i]


# --- the shadow ---------------------------------------------------------------

func _copy_shape() -> void:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;\nuniform vec3 tint;\nvoid fragment() { float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))); ALBEDO = tint * (0.03 + 0.97 * pow(rim, 3.0)) * 0.9; }"
	m.set_shader_parameter("tint", Vector3(SHADOW.r, SHADOW.g, SHADOW.b))
	add_child(_shadow)
	_shadow.add_child(_shell)
	_trace_out(_view._shell, _view._shell, _shell, m, [_view.driver, _view.gauges])
	for i in 4:
		var hub := Node3D.new()
		_shadow.add_child(hub)
		_hubs.append(hub)
		_trace_out(_view._hubs[i], _view._hubs[i], hub, m, [_view._spinners[i]])
		var spin := Node3D.new()
		spin.position = _view._spinners[i].position
		hub.add_child(spin)
		_spins.append(spin)
		_trace_out(_view._spinners[i], _view._spinners[i], spin, m, [])


func _trace_out(node: Node, base: Node3D, into: Node3D, m: Material, leave: Array) -> void:
	if node in leave:
		return
	if node is MeshInstance3D and node.mesh:
		var n := MeshInstance3D.new()
		n.mesh = node.mesh
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.transform = base.global_transform.affine_inverse() * node.global_transform
		into.add_child(n)
	for c in node.get_children():
		_trace_out(c, base, into, m, leave)


# --- the ground ---------------------------------------------------------------

## Red and white poles every ten metres, to see how far and how fast it goes.
static func _poles() -> MultiMeshInstance3D:
	var k := Parts.new()
	for i in 4:
		k.use(Color("c4301c") if i % 2 == 1 else Color("e8e4da"), 0.6)
		k.rod(Vector3(0, i * 0.35, 0), Vector3(0, i * 0.35 + 0.35, 0), 0.03, 10)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = k.mesh(m)
	many.instance_count = 28
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(-4.6 if i % 2 == 0 else 6.5, 0, 10.0 - (i >> 1) * 10.0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	return node


## A dry plain up to the horizon with the obstacles of the track in the middle.
func _lay(track: Ground) -> MeshInstance3D:
	var xs: Array[float] = [-4000.0, -1500.0, -500.0, -150.0, -50.0, -20.0, -10.0]
	var x := -5.0
	while x < 5.01:
		xs.append(x)
		x += 0.25
	xs.append_array([10.0, 20.0, 50.0, 150.0, 500.0, 1500.0, 4000.0])
	var zs: Array[float] = [-4000.0, -1500.0, -500.0, -200.0]
	var z := -110.0
	while z < 12.0:
		zs.append(z)
		z += 0.2
	zs.append_array([30.0, 80.0, 250.0, 800.0, 4000.0])
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for j in zs.size():
		for i in xs.size():
			var px := xs[i]
			var pz := zs[j]
			var side := 1.0 - smoothstep(3.0, 4.0, absf(px))
			var h := track.height(px, pz) * side
			verts.append(Vector3(px, h, pz))
			var e := 0.12
			var s := func(ax: float, az: float) -> float: return track.height(ax, az) * (1.0 - smoothstep(3.0, 4.0, absf(ax)))
			normals.append(Vector3(s.call(px - e, pz) - s.call(px + e, pz), 2.0 * e, s.call(px, pz - e) - s.call(px, pz + e)).normalized())
			var lane := (1.0 - smoothstep(3.0, 5.0, absf(px))) * 0.6
			colors.append(Color(lerpf(0.80, 0.66, lane), lerpf(0.60, 0.46, lane), lerpf(0.40, 0.30, lane), 0.0))
			uv.append(Vector2(1.0 - lane, 0.0))
			uv2.append(Vector2.ZERO)
	var wide := xs.size()
	for j in zs.size() - 1:
		for i in wide - 1:
			var a := j * wide + i
			index.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _sand)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.layers = 1 | 1 << 19         # takes the wet stain of the washer
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node
