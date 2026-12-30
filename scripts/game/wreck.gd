class_name Wreck
extends Node3D
## What breaking looks like around the buggy: parts that have come off and tumble over the
## ground, wheels that roll on alone, smoke from the engine, sparks where metal scrapes.

const G := 9.81
const MANY := 14              # pieces lying about
const FAR := 350.0            # m, then they are forgotten

class Piece extends RefCounted:
	var node: Node3D
	var speed := Vector3.ZERO
	var spin := Vector3.ZERO
	var size := 0.1           # m, how far its middle stays above the ground
	var wheel := false
	var lies := false

var sim: BuggySim
var pieces: Array[Piece] = []
var _smoke: GPUParticles3D
var _sparks: GPUParticles3D
var _dice := RandomNumberGenerator.new()


func _init(car: BuggySim) -> void:
	sim = car
	top_level = true
	_dice.seed = 11
	_smoke = _fumes()
	add_child(_smoke)
	_sparks = _glowing()
	add_child(_sparks)


## A part comes off. shapes = the nodes it is made of, they are copied as they stand.
func throw_off(shapes: Array, size: float, wheel := false, push := Vector3.ZERO) -> void:
	if shapes.is_empty() or not is_inside_tree():
		return
	while pieces.size() >= MANY:
		pieces.pop_front().node.queue_free()
	var p := Piece.new()
	p.node = Node3D.new()
	add_child(p.node)
	var middle := Vector3.ZERO
	for s: MeshInstance3D in shapes:
		middle += s.global_transform * s.get_aabb().get_center() / shapes.size()
	p.node.global_transform = Transform3D(shapes[0].global_basis.orthonormalized(), middle)
	for s: MeshInstance3D in shapes:
		var m := MeshInstance3D.new()
		m.mesh = s.mesh
		m.material_override = s.material_override
		p.node.add_child(m)
		m.global_transform = s.global_transform
	var arm := middle - sim.pos
	p.speed = sim.vel + (sim.basis * sim.ang).cross(arm) + push + Vector3(_dice.randf_range(-1, 1), _dice.randf_range(0.5, 2.0), _dice.randf_range(-1, 1))
	p.spin = Vector3(_dice.randf_range(-6, 6), _dice.randf_range(-6, 6), _dice.randf_range(-6, 6)) if not wheel else Vector3.ZERO
	p.size = size
	p.wheel = wheel
	pieces.append(p)


func clear() -> void:
	for p in pieces:
		p.node.queue_free()
	pieces.clear()


func rebase(dx: float, dz: float) -> void:
	for p in pieces:
		p.node.position -= Vector3(dx, 0, dz)


## shown: not on the proving ground, there nothing lies about.
func live(dt: float, shown := true) -> void:
	for p in pieces:
		p.node.visible = shown
	if not shown:
		return
	for p in pieces.duplicate():
		if p.node.position.distance_to(sim.pos) > FAR:
			p.node.queue_free()
			pieces.erase(p)
		elif not p.lies:
			_fly(p, minf(dt, 0.04))


func _fly(p: Piece, dt: float) -> void:
	var at := p.node.position
	p.speed.y -= G * dt
	at += p.speed * dt
	var x := sim.origin_x + at.x
	var z := sim.origin_z + at.z
	var floor_y := sim.ground.height(x, z)
	var b := p.node.basis.orthonormalized()
	var upright := p.wheel and absf(b.x.y) < 0.75
	var tall := lerpf(0.13, p.size, sqrt(maxf(1.0 - b.x.y * b.x.y, 0.0))) if p.wheel else p.size
	if at.y < floor_y + tall:
		var n := sim.ground.normal(x, z)
		at.y = floor_y + tall
		var into := p.speed.dot(n)
		if into < 0.0:
			p.speed -= n * into * (1.35 if into < -1.5 else 1.0)
		if upright and Vector2(p.speed.x, p.speed.z).length() > 1.2:
			# it rolls on and leans over more and more as it slows down
			var axle := b.x
			axle = (axle - n * axle.dot(n) * dt * 3.0).normalized()
			var way := n.cross(axle).normalized()
			p.speed -= axle * p.speed.dot(axle) * minf(dt * 6.0, 1.0)
			p.speed *= 1.0 - minf(dt * 0.35, 1.0)
			var v := p.speed.dot(way)
			p.spin = axle * -v / p.size + n * 0.35 * signf(axle.y + 0.01)
			b = Basis(Quaternion(b.x, axle)) * b if b.x.dot(axle) > -0.99 else b
		else:
			p.speed *= 1.0 - minf(dt * 4.5, 1.0)
			p.spin *= 1.0 - minf(dt * 5.0, 1.0)
			if p.wheel:      # over it goes, flat on its side
				var flat := n * signf(b.x.dot(n) + 0.001)
				var tip := b.x.cross(flat)
				p.spin += tip * dt * 60.0
				p.lies = p.speed.length() < 0.2 and b.x.dot(flat) > 0.985
			else:
				p.lies = p.speed.length() < 0.15 and p.spin.length() < 0.4
	if p.spin.length() > 0.001:
		b = Basis(p.spin.normalized(), p.spin.length() * dt) * b
	p.node.transform = Transform3D(b.orthonormalized(), at)


## thick 0 .. 1, dark: 0 = pale oil smoke, 1 = black.
func smoke(from: Vector3, thick: float, dark: float) -> void:
	_smoke.global_position = from
	_smoke.emitting = thick > 0.02
	_smoke.amount_ratio = clampf(thick, 0.05, 1.0)
	var c := Color(0.72, 0.74, 0.78).lerp(Color(0.10, 0.10, 0.11), dark) * Color(Look.day.r, Look.day.g, Look.day.b).clamp(Color(0.05, 0.05, 0.05), Color(1.1, 1.1, 1.1))
	c.a = lerpf(0.4, 1.0, thick)
	(_smoke.process_material as ParticleProcessMaterial).color = c


func sparks(from: Vector3, much: float) -> void:
	_sparks.emitting = much > 0.05
	_sparks.amount_ratio = clampf(much, 0.05, 1.0)
	_sparks.global_transform = Transform3D(sim.basis, from)


static func _curve(points: Array, top: float) -> CurveTexture:
	var c := Curve.new()
	c.max_value = top
	for p in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _fade(colors: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(range(colors.size()).map(func(i): return i / float(colors.size() - 1)))
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _fumes() -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = SandEffects._puff()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.3
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	quad.material = mat
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 22.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.9, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.6
	pm.inherit_velocity_ratio = 0.6
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.25, 0.08, 0.18)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -30.0
	pm.angular_velocity_max = 30.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.scale_curve = _curve([Vector2(0, 0.35), Vector2(1, 3.6)], 4.0)
	pm.color_ramp = _fade([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
	var e := GPUParticles3D.new()
	e.amount = 150
	e.lifetime = 2.6
	e.process_material = pm
	e.draw_pass_1 = quad
	e.emitting = false
	e.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 25, 50))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


func _glowing() -> GPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(4.0, 4.0, 4.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var line := QuadMesh.new()
	line.size = Vector2(0.006, 0.09)
	line.material = mat
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.55, 1)
	pm.spread = 24.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 7.0
	pm.inherit_velocity_ratio = 0.8
	pm.gravity = Vector3(0, -9.8, 0)
	pm.particle_flag_align_y = true
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.08, 0.02, 0.10)
	pm.color_ramp = _fade([Color(1.0, 0.85, 0.55, 1.0), Color(1.0, 0.45, 0.12, 0.9), Color(0.6, 0.10, 0.02, 0.0)])
	var e := GPUParticles3D.new()
	e.amount = 110
	e.lifetime = 0.55
	e.randomness = 0.6
	e.process_material = pm
	e.draw_pass_1 = line
	e.emitting = false
	e.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 25, 50))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e
