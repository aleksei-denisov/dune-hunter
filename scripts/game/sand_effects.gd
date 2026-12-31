class_name SandEffects
extends Node3D
## Sand thrown by the wheels and the ruts they leave.

const RUTS := 2400            # segments kept, all wheels together
const STEP := 0.4             # m between segments

var sim: BuggySim
var _dust: Array[GPUParticles3D] = []
var _burst: GPUParticles3D
var _water: Array[GPUParticles3D] = []
var _mud: Array[GPUParticles3D] = []
var splash := PackedFloat64Array([0, 0, 0, 0])     # water flying off each wheel, 0 .. 1
var _ruts: MultiMesh
var _rut_node: MultiMeshInstance3D
var _next := 0
var _earth := ShaderMaterial.new()
static var _puff_tex: ImageTexture
static var _drop_tex: ImageTexture
var _last: Array = [null, null, null, null]


func _init(car: BuggySim, grain: Texture2D = null) -> void:
	sim = car
	_earth.shader = load("res://scripts/game/clod.gdshader")
	_earth.set_shader_parameter("grain", grain)
	for i in 4:
		_dust.append(_emitter(i >= 2))
		add_child(_dust[i])
		_water.append(_spray())
		add_child(_water[i])
		_mud.append(_lumps(i >= 2))
		add_child(_mud[i])
	_burst = _emitter(true)
	_burst.one_shot = true
	_burst.explosiveness = 0.95
	_burst.emitting = false
	_burst.amount_ratio = 1.0
	_burst.lifetime = 1.6
	var pm := _burst.process_material as ParticleProcessMaterial
	pm.direction = Vector3.UP
	pm.spread = 82.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.0, 0.05, 1.5)
	pm.gravity = Vector3(0, -3.0, 0)
	add_child(_burst)
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/game/rut.gdshader")
	m.render_priority = -1        # dust is drawn over the tracks
	quad.material = m
	_ruts = MultiMesh.new()
	_ruts.transform_format = MultiMesh.TRANSFORM_3D
	_ruts.use_colors = true
	_ruts.mesh = quad
	_ruts.instance_count = RUTS
	for i in RUTS:
		_ruts.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -1000, 0)))
	_rut_node = MultiMeshInstance3D.new()
	_rut_node.multimesh = _ruts
	_rut_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rut_node.custom_aabb = AABB(Vector3(-1e6, -500, -1e6), Vector3(2e6, 1000, 2e6))
	add_child(_rut_node)


func _emitter(rear: bool) -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _puff()
	mat.albedo_color = Color(1.25, 1.18, 1.08)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.proximity_fade_enabled = true       # no hard line where a puff meets the ground
	mat.proximity_fade_distance = 0.4
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 0.7)
	quad.material = mat
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.6, 1)
	pm.spread = 16.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0, -2.2, 0)
	pm.damping_min = 0.8
	pm.damping_max = 1.6
	pm.scale_min = 0.6
	pm.scale_max = 1.7
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -25.0
	pm.angular_velocity_max = 25.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.max_value = 4.0
	grow.add_point(Vector2(1, 3.4))
	var ct := CurveTexture.new()
	ct.curve = grow
	pm.scale_curve = ct
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	var e := GPUParticles3D.new()
	e.amount = 130 if rear else 45
	e.lifetime = 1.9 if rear else 1.1
	e.process_material = pm
	e.draw_pass_1 = quad
	e.amount_ratio = 0.0
	e.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 25, 50))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


## Water off a wheel: heavier and quicker than dust, thrown up and to the sides, soon gone.
func _spray() -> GPUParticles3D:
	var e := _emitter(true)
	e.amount = 190
	e.lifetime = 0.75
	var pm := e.process_material as ParticleProcessMaterial
	pm.direction = Vector3(0, 0.75, 1)
	pm.spread = 30.0
	pm.gravity = Vector3(0, -8.0, 0)
	pm.inherit_velocity_ratio = 0.55       # the tread carries it along
	pm.scale_min = 0.35
	pm.scale_max = 1.2
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.16, 0.04, 0.10)
	e.emitting = false
	var mat := e.draw_pass_1.surface_get_material(0) as StandardMaterial3D
	mat.albedo_texture = _drops()
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA       # no blots in front of the eye
	mat.distance_fade_min_distance = 1.0
	mat.distance_fade_max_distance = 5.0
	return e


## Lumps of wet earth off the tread.
func _lumps(rear: bool) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.8, 1)
	pm.spread = 24.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.3
	pm.damping_max = 1.5
	pm.inherit_velocity_ratio = 0.5
	pm.scale_min = 0.004
	pm.scale_max = 0.021
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -500.0
	pm.angular_velocity_max = 500.0
	pm.particle_flag_rotate_y = true
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.15, 0.05, 0.12)
	var mesh := Clods.lump()
	mesh.surface_set_material(0, _earth)
	var e := GPUParticles3D.new()
	e.amount = 900 if rear else 420
	e.lifetime = 1.1
	e.randomness = 0.6
	e.process_material = pm
	e.draw_pass_1 = mesh
	e.amount_ratio = 0.0
	e.emitting = false
	e.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 25, 50))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


## A handful of drops in a thin mist.
static func _drops() -> ImageTexture:
	if _drop_tex:
		return _drop_tex
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var d := Vector2(x - 63.5, y - 63.5).length() / 64.0
			img.set_pixel(x, y, Color(1, 1, 1, 0.27 * smoothstep(1.0, 0.1, d)))
	for k in 260:
		var at := Vector2.from_angle(dice.randf() * TAU) * 58.0 * sqrt(dice.randf()) + Vector2(64, 64)
		var r := 0.25 + 0.9 * pow(dice.randf(), 4.0)
		for y in range(maxi(int(at.y - r - 1), 0), mini(int(at.y + r + 2), 128)):
			for x in range(maxi(int(at.x - r - 1), 0), mini(int(at.x + r + 2), 128)):
				var a := clampf(r + 0.5 - Vector2(x, y).distance_to(at), 0.0, 1.0) * 0.55
				if a > img.get_pixel(x, y).a:
					img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_drop_tex = ImageTexture.create_from_image(img)
	return _drop_tex


## A ragged ball of dust.
static func _puff() -> ImageTexture:
	if _puff_tex:
		return _puff_tex
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.035
	n.fractal_octaves = 4
	var img := Image.create(96, 96, true, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var d := Vector2(x - 47.5, y - 47.5).length() / 48.0
			var a := smoothstep(1.0, 0.15, d + 0.55 * n.get_noise_2d(x, y)) * smoothstep(1.0, 0.8, d)
			var shade := 0.88 + 0.12 * smoothstep(80.0, 15.0, y) + 0.12 * n.get_noise_2d(x + 200, y)
			img.set_pixel(x, y, Color(shade, shade, shade, a * 0.8))
	img.generate_mipmaps()
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex


func rebase(dx: float, dz: float) -> void:
	_rut_node.position -= Vector3(dx, 0, dz)


func fade_ruts(middle: Vector2) -> void:
	((_ruts.mesh as PlaneMesh).material as ShaderMaterial).set_shader_parameter("middle", middle)


## Dust knocked out from under a landing buggy. speed: m/s into the ground.
func burst(speed: float) -> void:
	var s := sim.surfaces[2]
	if s.dust * (1.0 - 0.85 * Look.wet) < 0.1:
		return
	var pm := _burst.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.5 + speed * 0.7
	var c := s.color.linear_to_srgb().lightened(0.18)
	c.a = clampf(speed / 7.0, 0.2, 1.0) * minf(s.dust, 1.0)
	pm.color = c
	_burst.global_transform = Transform3D(sim.basis, sim.pos - sim.basis.y * (sim.p.cg_height - 0.1))
	_burst.restart()


func update() -> void:
	var lit := Color(1.25, 1.18, 1.08) * Look.day
	for e: GPUParticles3D in _dust + [_burst]:
		(e.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(lit.r, lit.g, lit.b)
	for e in _water:      # drops scatter the light of the whole sky, they are brighter than the wet ground
		var c := clampf(Look.day.get_luminance() * 2.3, 0.05, 1.1)
		(e.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(c, c, c)
	var dry := 1.0 - 0.85 * Look.wet
	for i in 4:
		var hub := sim.pos + sim.basis * sim.hub_local(i)
		var on := sim.grounded(i)
		var slip := absf(sim.slip_speed[i])
		var spray := clampf(slip / 9.0 + sim.speed() / 55.0 + absf(sin(sim.alpha[i])) * sim.speed() / 25.0, 0.0, 1.0) * (0.45 + sim.soft[i]) * sim.surfaces[i].dust * dry
		var e := _dust[i]
		e.emitting = on and spray > 0.05
		e.amount_ratio = clampf(spray, 0.0, 1.0)
		var contact := hub - sim.basis.y * (sim.radius[i] * 0.85)
		# the wheel throws sand against the direction its tread moves
		var back := sim.basis if sim.slip_speed[i] >= 0.0 else sim.basis.rotated(sim.basis.y, PI)
		e.global_transform = Transform3D(back, contact)
		var pm := e.process_material as ParticleProcessMaterial
		pm.initial_velocity_max = 2.5 + minf(slip, 14.0) * 0.75
		pm.color = sim.surfaces[i].color.linear_to_srgb().lightened(0.18)
		_splash(i, on, slip, e.global_transform)
		_rut(i, on, hub)


## A wheel is through a puddle in a few hundredths of a second, the water flies on for longer.
func _splash(i: int, on: bool, slip: float, from: Transform3D) -> void:
	var s := sim.surfaces[i]
	var v := sim.speed()
	var now := 0.0
	if on and (sim.ground.wet > 0.0 or s.snow > 0.1):
		now = maxf(s.pool * clampf(v / 11.0 + slip / 12.0, 0.0, 1.0), s.film * (0.40 * smoothstep(9.0, 28.0, v) + 0.25 * clampf(slip / 10.0, 0.0, 1.0)))
		now = maxf(now, 0.80 * s.sticky(sim.ground.wet) * clampf(slip / 8.0 + v / 26.0, 0.0, 1.0))      # thin mud
	splash[i] = maxf(now, splash[i] - get_process_delta_time() / 0.22)
	var e := _water[i]
	e.emitting = splash[i] > 0.04
	e.amount_ratio = clampf(splash[i], 0.0, 1.0)
	e.global_transform = from
	var pm := e.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 1.5 + v * 0.06
	pm.initial_velocity_max = 3.0 + v * 0.22 + minf(slip, 12.0) * 0.3
	var brown := s.mud(1.0) * 0.8            # over earth the water is not clear
	var tint := Color(0.90, 0.91, 0.90).lerp(s.color.linear_to_srgb(), brown)
	pm.color = Color(tint, 0.45 + 0.55 * splash[i])
	# wet earth sticks to the tread and flies off it, the more the wheel spins
	var mud := s.sticky(sim.ground.wet) * clampf(slip / 7.0 + v / 20.0, 0.0, 1.0) if on else 0.0
	e = _mud[i]
	e.emitting = mud > 0.03
	e.amount_ratio = sqrt(clampf(mud, 0.0, 1.0))
	e.global_transform = from
	pm = e.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 1.5 + v * 0.05
	pm.initial_velocity_max = 3.5 + v * 0.26 + minf(slip, 14.0) * 0.55
	pm.color = s.color.lerp(Color(1, 1, 1) * s.color.get_luminance(), 0.25) * (0.80 if s.snow < 0.5 else 1.0)
	pm.color.a = 1.0


func _rut(i: int, on: bool, hub: Vector3) -> void:
	if not on:
		_last[i] = null
		return
	var x := sim.origin_x + hub.x
	var z := sim.origin_z + hub.z
	var here := hub - _rut_node.position
	here.y = sim.ground.height(x, z) + 0.045
	if _last[i] == null:
		_last[i] = here
		return
	var d: Vector3 = here - _last[i]
	var length := d.length()
	if length < STEP:
		return
	# loose ground is pressed into ruts, hard ground takes rubber from a sliding tyre
	var s := sim.surfaces[i]
	var loose := clampf((s.roll - 0.4) / 0.5, 0.0, 1.0)
	var slide := clampf(absf(sim.slip_speed[i]) / 5.0 + absf(sin(sim.alpha[i])) * sim.speed() / 9.0 - 0.25, 0.0, 1.0)
	var mark := Color(s.color.lerp(Color(0.30, 0.21, 0.13), 0.45) * 0.62, 0.75 * loose) if loose > 0.15 else Color(0.03, 0.03, 0.03, 0.55 * slide)
	if length < 4.0 and mark.a > 0.03:
		var n := sim.ground.normal(x, z)
		var side := d.normalized().cross(n).normalized()
		var width := 0.30 if i < 2 else 0.48
		_ruts.set_instance_transform(_next, Transform3D(Basis(side * width, n, -d), (here + _last[i]) * 0.5))
		_ruts.set_instance_color(_next, mark)
		_next = (_next + 1) % RUTS
	_last[i] = here
