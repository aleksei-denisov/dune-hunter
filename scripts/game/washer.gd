class_name Washer
extends Node3D
## A pressure washer: somebody beside the picture sweeps the fan of water over the buggy, row by
## row from the roof to the tyres. The rays of the fan are followed to what they hit: there the
## water bursts into drops and mist, takes the mud with it and runs down brown.

const ROWS := [1.30, 0.92, 0.54, 0.16, -0.20]     # m above the belly, middle of each sweep
const HALF := 0.23            # m, half the height of a sweep
const ENDS := 2.05            # m from the middle, where the hand turns round
const LEAD := 0.06            # share of the time until the first sweep, and after the last
const FAN := 0.105            # rad, half its angle
const LONG := 5.0             # m of jet that is drawn
const SPEED := 21.0           # m/s

var grain: Texture2D
var belly := 0.0              # y of the belly in the frame of the buggy
var floor_y := 0.0            # y of the ground there
var dirt := 1.0               # 0 .. 1 at the start
var mud := Color.BROWN        # linear
var hit := false              # it strikes the buggy, not the ground behind
var _on := false
var _lance := Node3D.new()
var _fan := MeshInstance3D.new()
var _fan_mat := ShaderMaterial.new()
var _drops: GPUParticles3D
var _mist: GPUParticles3D
var _lumps: GPUParticles3D
var _pool := Decal.new()
var _wet := 0.0               # of the ground
var _shapes := []             # [TriangleMesh, box, from here to there, back]
var _struck: Array[Vector3] = []      # places hit of late, water still runs off them
var _dice := RandomNumberGenerator.new()
var _t := 0.0
var _eye := Vector3(5, 1, 0)


func _init(noise: Texture2D) -> void:
	grain = noise
	_fan_mat.shader = load("res://scripts/game/jet.gdshader")
	_fan_mat.set_shader_parameter("grain", grain)
	_fan.mesh = _sheet()
	_fan.material_override = _fan_mat
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lance)
	_lance.add_child(_fan)
	_lance.add_child(_tube())
	_drops = _bits(6000, 0.9, _streak(), false, 9.8, 0.7)
	_mist = _bits(700, 1.3, SandEffects._puff(), true, 0.7, 2.6)
	_lumps = _bits(260, 1.2, null, false, 9.8, 0.3)
	_pool.texture_albedo = _stain()
	_pool.texture_orm = _flat(Color(1.0, 0.10, 0.0))
	_pool.texture_normal = _flat(Color(0.5, 0.5, 1.0))
	_pool.cull_mask = 1 << 19             # only the ground takes it
	_pool.top_level = true
	_pool.hide()
	add_child(_pool)
	_lance.hide()


# --- how it goes ---------------------------------------------------------------

## Where the sweep is at the time t (0 .. 1): row, m along the buggy, which way it goes.
static func sweep(t: float) -> Vector3:
	var s := clampf((t - LEAD) / (1.0 - 2.0 * LEAD), 0.0, 0.99999) * ROWS.size()
	var row := int(s)
	var f := s - row
	f = lerpf(f, smoothstep(0.0, 1.0, f), 0.6)      # the hand slows down where it turns
	var way := 1.0 if row % 2 == 0 else -1.0
	return Vector3(row, lerpf(-ENDS, ENDS, f) * way, way)


## For the paint: middle and half height of the row, how far along, which way.
static func mask(t: float) -> Vector4:
	var s := sweep(t)
	return Vector4(ROWS[int(s.x)], HALF, s.y, s.z)


## The parts of the buggy as they stand now. car = the frame this node sits in.
func start(car: Node3D) -> void:
	_shapes.clear()
	_struck.clear()
	var back := car.global_transform.affine_inverse()
	for n: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if n.mesh == null or not n.is_visible_in_tree() or is_ancestor_of(n):
			continue
		var solid := n.mesh.generate_triangle_mesh()
		if solid:
			var at := back * n.global_transform
			_shapes.append([solid, n.mesh.get_aabb(), at.affine_inverse(), at])
	var here := car.global_transform * Vector3(0, floor_y, 0)
	_pool.global_transform = Transform3D(Basis(Vector3.UP, car.global_rotation.y), here)
	for e in [_drops, _mist, _lumps]:
		(e.process_material as ShaderMaterial).set_shader_parameter("ground", here.y - 0.02)


## Every frame of the wash. t = 0 .. 1, eye = the camera in the world.
func spray(t: float, dt: float, eye: Transform3D) -> void:
	_t += dt
	var back := global_transform.affine_inverse()
	_eye = back * eye.origin
	var right := (back.basis * eye.basis.x).normalized()
	var near := Vector3(_eye.x, 0, _eye.z).normalized()
	var s := sweep(t)
	# a hand, not a machine
	var aim := Vector3(0, belly + ROWS[int(s.x)] + 0.035 * sin(_t * 5.3) + 0.02 * sin(_t * 11.0), s.y)
	aim += near * 0.4
	var tip := near * 2.7 + right * (0.95 + 0.10 * sin(_t * 1.7)) + Vector3(0, belly + 0.75 + 0.25 * (ROWS[int(s.x)] - 0.5) + 0.04 * sin(_t * 2.3), aim.z * 0.35)
	var dir := (aim - tip).normalized()
	_lance.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), tip)
	_on = t > LEAD * 0.5 and t < 1.0 - LEAD * 0.5
	_lance.visible = true
	_fan.visible = _on
	_light()
	if not _on:
		hit = false
		return
	_wet = minf(_wet + dt * 0.16, 1.0)
	var up := _lance.basis.y
	var brown := dirt * (0.75 if s.x < ROWS.size() else 0.0)
	var on := 0
	var many := maxi(int(round(dt * 60.0 * 9.0)), 1)
	for i in mini(many, 24):
		var way := (dir + up * tan(FAN * _dice.randf_range(-1.0, 1.0)) + right * _dice.randf_range(-0.012, 0.012)).normalized()
		var got := _strike(tip, way)
		if got.is_empty():
			continue
		on += 1 if got[2] else 0
		_burst(got[0], got[1], way, brown if got[2] else brown * 0.5)
		if got[2] and _dice.randf() < 0.35:
			_struck.append(got[0])
	hit = on > many / 3
	while _struck.size() > 160:
		_struck.pop_front()
	_run_off(dt, 60.0, brown)


## After the wash: it still drips, and the ground dries.
func rest(dt: float, shown: bool) -> void:
	_lance.hide()
	hit = false
	_light()
	if not _struck.is_empty() and shown:
		_run_off(dt, 26.0 * _struck.size() / 160.0, dirt * 0.15)
		if _dice.randf() < dt * 22.0:
			_struck.pop_front()
	_wet = maxf(_wet - dt / 60.0, 0.0) if shown else 0.0


func _light() -> void:
	var c := clampf(Look.day.get_luminance() * 1.5, 0.04, 1.25)
	var tint := Look.day / maxf(Look.day.get_luminance(), 0.001)      # blue in the moonlight
	var l := Vector3(lerpf(0.97, tint.r, 0.6), lerpf(1.0, tint.g, 0.6), lerpf(1.02, tint.b, 0.6)) * c
	_fan_mat.set_shader_parameter("light", l)
	for e in [_drops, _mist]:
		((e.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("light", l)
	_pool.visible = _wet > 0.01
	var wide := 0.45 + 0.55 * sqrt(_wet)
	_pool.size = Vector3(4.6 * wide, 0.5, 6.4 * wide)
	_pool.modulate = Color(1, 1, 1, smoothstep(0.0, 0.35, _wet) * 0.92)


## First thing a ray meets: [place, normal, is it the buggy].
func _strike(from: Vector3, way: Vector3) -> Array:
	var best := 99.0
	var got := []
	for s in _shapes:
		var a: Vector3 = s[2] * from
		var d: Vector3 = (s[2].basis * way).normalized()
		if (s[1] as AABB).intersects_ray(a, d) == null:
			continue
		var r: Dictionary = (s[0] as TriangleMesh).intersect_ray(a, d)
		if r.is_empty():
			continue
		var at: Vector3 = s[3] * r.position
		var far := at.distance_to(from)
		if far < best:
			best = far
			var n: Vector3 = (s[3].basis * r.normal).normalized()
			got = [at, n if n.dot(way) < 0.0 else -n, true]
	if got.is_empty() and way.y < -0.01:
		var far := (floor_y - from.y) / way.y
		if far < 9.0:
			got = [from + way * far, Vector3.UP, false]
	return got


func _send(e: GPUParticles3D, at: Vector3, speed: Vector3, color: Color, size: float, lives: float) -> void:
	var g := global_transform
	e.emit_particle(Transform3D(Basis.IDENTITY, g * at), g.basis * speed, color, Color(size, 0.0, _dice.randf(), lives),
			GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM)


## The jet flattens on what it hits and shoots away along it, with a little bouncing back.
func _burst(at: Vector3, n: Vector3, way: Vector3, brown: float) -> void:
	var along := (way - n * way.dot(n))
	var water := Color(0.93, 0.95, 0.96)
	var murky := water.lerp(Color(mud.r * 2.2, mud.g * 2.2, mud.b * 2.2), brown)
	for k in 9:
		var side := (n.cross(Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1), _dice.randf_range(-1, 1)))).normalized()
		var v := along * _dice.randf_range(0.5, 4.5) + side * _dice.randf_range(0.6, 4.2) + n * _dice.randf_range(0.2, 2.2)
		var c := water.lerp(murky, _dice.randf())
		c.a = _dice.randf_range(0.20, 0.60)
		_send(_drops, at + n * 0.01, v, c, 0.0022 + 0.0060 * pow(_dice.randf(), 3.0), _dice.randf_range(0.35, 0.9))
	if _dice.randf() < 0.9:
		var c := water.lerp(murky, 0.35)
		c.a = _dice.randf_range(0.10, 0.24)
		_send(_mist, at + n * 0.05, n * _dice.randf_range(0.6, 1.9) + along * 1.2 + Vector3(_dice.randf_range(-0.6, 0.6), _dice.randf_range(0.0, 0.7), _dice.randf_range(-0.6, 0.6)), c, _dice.randf_range(0.16, 0.42), _dice.randf_range(0.5, 1.0))
	if _dice.randf() < 0.22 * brown:
		var c := mud.darkened(_dice.randf_range(0.0, 0.3))
		_send(_lumps, at + n * 0.02, along * _dice.randf_range(0.5, 3.0) + n * _dice.randf_range(0.5, 2.0) + Vector3(0, _dice.randf_range(-0.5, 1.5), 0), c, _dice.randf_range(0.005, 0.018), 1.0)


## Water that has run down falls from the lowest edges.
func _run_off(dt: float, rate: float, brown: float) -> void:
	var many := rate * dt * 3.0
	while _dice.randf() < many and not _struck.is_empty():
		many -= 1.0
		var at := _struck[_dice.randi() % _struck.size()]
		var c := Color(0.85, 0.88, 0.90).lerp(Color(mud.r * 1.9, mud.g * 1.9, mud.b * 1.9), minf(brown * 1.2, 0.9))
		c.a = 0.75
		_send(_drops, at - Vector3(0, 0.03, 0), Vector3(_dice.randf_range(-0.1, 0.1), -0.4, _dice.randf_range(-0.1, 0.1)), c, _dice.randf_range(0.003, 0.0065), 1.0)


# --- what it is made of ----------------------------------------------------------

func _bits(many: int, lasts: float, picture: Texture2D, mist: bool, weight: float, drag: float) -> GPUParticles3D:
	var e := GPUParticles3D.new()
	e.amount = many
	e.lifetime = lasts
	e.emitting = false
	e.fixed_fps = 60
	var pm := ShaderMaterial.new()
	pm.shader = load("res://scripts/game/water_bits.gdshader")
	pm.set_shader_parameter("weight", weight)
	pm.set_shader_parameter("drag", drag)
	e.process_material = pm
	if picture:
		var q := QuadMesh.new()
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/game/water_bit.gdshader")
		m.set_shader_parameter("shape", picture)
		m.set_shader_parameter("mist", mist)
		m.render_priority = 2 if mist else 1
		q.material = m
		e.draw_pass_1 = q
	else:
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = "shader_type spatial;\nvoid vertex() { VERTEX *= INSTANCE_CUSTOM.x; }\nvoid fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.45; }"
		var lump := Clods.lump()
		lump.surface_set_material(0, m)
		e.draw_pass_1 = lump
	e.top_level = true
	e.visibility_aabb = AABB(Vector3(-1e4, -1e3, -1e4), Vector3(2e4, 2e3, 2e4))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(e)
	return e


## The flat fan, along -z from the nozzle.
static func _sheet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 12
	for lay in 3:
		var tilt := (lay - 1) * 0.011
		for i in rows:
			var pair := [LONG * pow(float(i) / rows, 1.5), LONG * pow(float(i + 1) / rows, 1.5)]
			var q := []
			for far: float in pair:
				for side in [-1.0, 1.0]:
					q.append([Vector3((lay - 1) * 0.006 + tilt * far * (1.0 + 0.4 * side), side * (0.012 + far * tan(FAN)), -far), Vector2(side * 0.5 + 0.5, far)])
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_color(Color(lay * 0.37, 0, 0))
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	var out := st.commit()
	return out


## The lance: a steel tube with a brass nozzle, a grip further back.
func _tube() -> Node3D:
	var k := Parts.new()
	k.use(Color("b08a3e"), 0.30, 0.9)
	k.rod(Vector3(0, 0, 0.0), Vector3(0, 0, 0.045), 0.011, 12)
	k.use(Color("22252a"), 0.5)
	k.rod(Vector3(0, 0, 0.045), Vector3(0, 0, 0.10), 0.018, 12)
	k.use(Color("b9bcc0"), 0.28, 0.9)
	k.rod(Vector3(0, 0, 0.10), Vector3(0, 0, 1.00), 0.0095, 12)
	k.use(Color("1a1b1d"), 0.75)
	k.rod(Vector3(0, 0, 1.00), Vector3(0, 0, 1.38), 0.020, 12)
	k.use(Color("c4301c"), 0.5)
	k.rod(Vector3(0, 0, 1.38), Vector3(0, 0, 1.50), 0.028, 12)
	k.use(Color("151617"), 0.8)
	k.rod(Vector3(0, 0, 1.50), Vector3(0, -0.45, 2.4), 0.013, 10)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.4
	m.metallic = 0.35
	var n := MeshInstance3D.new()
	n.mesh = k.mesh(m)
	return n


static func _streak() -> ImageTexture:
	var img := Image.create(16, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 16:
			var d := Vector2((x - 7.5) / 7.5, (y - 31.5) / 31.5).length()
			img.set_pixel(x, y, Color(1, 1, 1, smoothstep(1.0, 0.35, d)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _flat(c: Color) -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


## Wet sand: dark, ragged at the rim, with water standing in the middle.
static func _stain() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 12
	n.frequency = 0.018
	n.fractal_octaves = 5
	var img := Image.create(256, 256, true, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var d := Vector2(x - 127.5, y - 127.5).length() / 128.0
			var h := 1.0 - d + 0.42 * n.get_noise_2d(x, y)
			var a := smoothstep(0.22, 0.42, h) * smoothstep(1.0, 0.92, d)
			var deep := smoothstep(0.55, 0.75, h)
			var c := Color(0.36, 0.26, 0.17).lerp(Color(0.22, 0.155, 0.10), deep)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a * lerpf(0.72, 0.95, deep)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
