class_name CrawlerEffects
extends Node3D
## Mud and water that the tracks throw: lumps off the rear of a slipping track, slop that is
## pressed out sideways, the bow wave, rings on the water, exhaust.

var sim: CrawlerSim
var water: ShaderMaterial
var on_glass := 0.0            # share of the front windows that is hit, per second
var on_hull := 0.0
var _lumps: Array[GPUParticles3D] = []
var _slop: Array[GPUParticles3D] = []
var _spray: Array[GPUParticles3D] = []
var _bow: Array[GPUParticles3D] = []      # mud, water
var _smoke: GPUParticles3D
var _marks: Array[Vector4] = []
var _next := 0
var _gone := 0.0
var _earth := ShaderMaterial.new()
var _wave := 0.0
const MUD := Color(0.062, 0.044, 0.029)


func _init(car: CrawlerSim, grain: Texture2D, sheet: ShaderMaterial) -> void:
	sim = car
	water = sheet
	_earth.shader = load("res://scripts/crawler/lump.gdshader")
	_earth.set_shader_parameter("grain", grain)
	for side in 2:
		_lumps.append(_lump_cloud(420, 1.3, Vector3(0.14, 0.05, 0.10)))
		_slop.append(_lump_cloud(260, 0.7, Vector3(0.05, 0.03, 1.7)))
		_spray.append(_mist(110, 0.8, Vector3(0.14, 0.05, 1.6)))
	_bow.append(_lump_cloud(420, 1.0, Vector3(1.1, 0.10, 0.1)))
	_bow.append(_mist(200, 1.0, Vector3(1.15, 0.08, 0.15)))
	_smoke = _mist(46, 2.6, Vector3(0.01, 0.01, 0.01))
	var pm := _smoke.process_material as ParticleProcessMaterial
	pm.gravity = Vector3(0.35, 0.7, 0.1)
	pm.scale_min = 0.18
	pm.scale_max = 0.34
	pm.spread = 14.0
	(_smoke.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_texture = SandEffects._puff()
	for i in 24:
		_marks.append(Vector4.ZERO)


func _lump_cloud(many: int, life: float, room: Vector3) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.8, 1)
	pm.spread = 22.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.3
	pm.damping_max = 1.2
	pm.scale_min = 0.006
	pm.scale_max = 0.046
	var c := Curve.new()                       # many small, few big ones
	c.add_point(Vector2(0, 0.15))
	c.add_point(Vector2(0.8, 0.35))
	c.add_point(Vector2(1, 1))
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -300.0
	pm.angular_velocity_max = 300.0
	pm.particle_flag_rotate_y = true
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = room
	pm.color = Color(MUD.r * 1.25, MUD.g * 1.25, MUD.b * 1.25)
	var mesh := Clods.lump()
	mesh.surface_set_material(0, _earth)
	return _emitter(many, life, pm, mesh)


func _mist(many: int, life: float, room: Vector3) -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = SandEffects._drops()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.3
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.6
	mat.distance_fade_max_distance = 3.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.8)
	quad.material = mat
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.9, 0.6)
	pm.spread = 28.0
	pm.gravity = Vector3(0, -8.0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = room
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 2.4))
	var ct := CurveTexture.new()
	ct.curve = grow
	pm.scale_curve = ct
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.7))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	return _emitter(many, life, pm, quad)


func _emitter(many: int, life: float, pm: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var e := GPUParticles3D.new()
	e.amount = many
	e.lifetime = life
	e.randomness = 0.6
	e.process_material = pm
	e.draw_pass_1 = mesh
	e.amount_ratio = 0.0
	e.emitting = false
	e.visibility_aabb = AABB(Vector3(-14, -6, -14), Vector3(28, 14, 28))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(e)
	return e


static func _run(e: GPUParticles3D, share: float, from: Transform3D, slow: float, fast: float) -> void:
	e.emitting = share > 0.03
	e.amount_ratio = clampf(share, 0.0, 1.0)
	e.global_transform = from
	var pm := e.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = slow
	pm.initial_velocity_max = fast


## Every frame. at = the drawn carrier (its middle).
func update(dt: float, at: Transform3D) -> void:
	var day := Look.day
	var bright := clampf(day.get_luminance() * 1.3, 0.04, 0.9)
	var b := at.basis
	on_glass = 0.0
	on_hull = 0.0
	for side in 2:
		var s := 1.0 if side else -1.0
		var x := CrawlerSim.HALF_TRACK * s
		var v: float = sim.turn[side] * CrawlerSim.SPROCKET
		var spin := absf(v - sim.vx)
		var stir: float = sim.stir[side]
		# off the rear when it pulls forward, off the front when it pulls back
		var back := v >= 0.0
		var from := Transform3D(b if back else b * Basis(Vector3.UP, PI), at * Vector3(x, 0.42 - CrawlerSim.HIGH, 2.0 if back else -2.3))
		_run(_lumps[side], stir * smoothstep(0.8, 5.0, absf(v)) * (1.0 - 0.7 * sim.wade), from, 0.5 + absf(v) * 0.25, 1.0 + minf(absf(v), 9.0) * 0.85)
		# pressed out beside the track where it sinks
		from = Transform3D(b * Basis(Vector3.UP, PI * 0.5 * s), at * Vector3(x + 0.20 * s, 0.10 + sim.sunk - CrawlerSim.HIGH, 0.0))
		_run(_slop[side], stir * clampf(sim.sunk * 3.0, 0.0, 1.0) * smoothstep(0.3, 3.0, absf(v)), from, 0.4, 0.9 + 0.35 * minf(absf(v), 6.0))
		var wet := clampf(sim.wade * 2.0, 0.0, 1.0) * smoothstep(0.8, 5.0, absf(v))
		from = Transform3D(b if back else b * Basis(Vector3.UP, PI), Vector3(0, 0.05, 0) + _on_water(at * Vector3(x, 0, 0.3)))
		_run(_spray[side], wet, from, 0.5, 0.8 + 0.3 * minf(absf(v), 6.0))
		_tint(_spray[side], Color(bright, bright * 0.97, bright * 0.90, 0.5))
		on_hull += stir * smoothstep(0.5, 4.0, absf(v)) * 0.5
		on_glass += stir * smoothstep(1.0, 4.5, absf(v)) * 0.10         # the upper run throws it forward
		if not back:
			on_glass += stir * minf(absf(v) * 0.10, 0.4)
	# the bow ploughs
	var mud := map_wet(at * Vector3(0, 0, -2.6)) if sim.wade < 0.1 else 0.0
	var hit := maxf(sim.splash, 0.0)
	_wave = maxf(_wave - dt * 2.2, 0.0)
	if hit > 1.3:
		_wave = maxf(_wave, clampf((hit - 1.0) / 5.0, 0.0, 1.0))
	var way := signf(sim.vx) if absf(sim.vx) > 0.1 else 1.0
	var bow := Transform3D(b * Basis(Vector3.UP, PI), at * Vector3(0, 0.55 - CrawlerSim.HIGH, -2.65 * way))
	_run(_bow[0], _wave * mud, bow, 0.8, 1.5 + hit * 0.9 + 3.0 * _wave)
	var in_water := clampf(sim.wade * 3.0, 0.0, 1.0)
	bow.origin = _on_water(bow.origin)
	_run(_bow[1], maxf(_wave, 0.0) * in_water, bow, 0.6, 1.2 + 3.6 * _wave)
	_tint(_bow[1], Color(bright, bright * 0.97, bright * 0.90, 0.6))
	on_glass += _wave * mud * smoothstep(1.5, 5.0, absf(sim.vx)) * 0.9
	on_hull += _wave * mud
	# exhaust: more and darker under load
	var pipe := Transform3D(b * Basis(Vector3.UP, 0.9), at * Vector3(1.10, 1.48 - CrawlerSim.HIGH, 0.40))
	_run(_smoke, 0.25 + 0.75 * sim.effort, pipe, 0.6, 0.9 + 1.4 * sim.effort)
	var grey := bright * lerpf(0.62, 0.22, sim.effort)
	_tint(_smoke, Color(grey, grey, grey * 1.03, lerpf(0.10, 0.34, sim.effort)))
	_ripples(dt, at)


static func _tint(e: GPUParticles3D, c: Color) -> void:
	(e.process_material as ParticleProcessMaterial).color = c


func map_wet(p: Vector3) -> float:
	return smoothstep(0.3, 0.6, sim.map.liquid(p.x, p.z)) * smoothstep(0.05, 0.3, sim.map.deep(p.x, p.z))


func _on_water(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(0.02, 0.0), p.z)


## The wake: rings that start at the bow and the tracks.
func _ripples(dt: float, at: Transform3D) -> void:
	for i in 24:
		if _marks[i].w > 0.0:
			_marks[i].z += dt
			if _marks[i].z > 7.0:
				_marks[i].w = 0.0
	_gone += dt * (0.7 + absf(sim.vx) * 1.6)
	if sim.wade > 0.03 and _gone > 0.55:
		_gone = 0.0
		var p := at * Vector3([-1.1, 1.1, 0.0][_next % 3], 0, [-2.4, -2.4, 2.4][_next % 3])
		_marks[_next] = Vector4(p.x, p.z, 0.15, clampf(0.25 + 0.45 * absf(sim.vx) + _wave, 0.0, 1.6))
		_next = (_next + 1) % 24
	water.set_shader_parameter("marks", _marks)
	water.set_shader_parameter("rain", Look.rain)
