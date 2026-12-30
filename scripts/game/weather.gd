class_name Weather
extends Node3D
## What the air carries: rain, blown sand, banks of fog. Which weather it is says Look.

const WIND := Vector3(5.2, 0.0, 2.6)          # m/s, a storm has three times as much

var _drops := MeshInstance3D.new()
var _banks := MeshInstance3D.new()
var _went := Vector3.ZERO
var _went_banks := Vector3.ZERO


func _init() -> void:
	_cloud(_drops, 4200, "res://scripts/game/falling.gdshader")
	_cloud(_banks, 110, "res://scripts/game/drift.gdshader")
	(_banks.material_override as ShaderMaterial).set_shader_parameter("puff", SandEffects._puff())
	(_banks.material_override as ShaderMaterial).render_priority = 1


func _cloud(node: MeshInstance3D, many: int, shader: String) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = many
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	for i in many:
		var at := Vector3(dice.randf(), dice.randf(), dice.randf())
		var roll := Color(dice.randf(), dice.randf(), i / float(many))
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(at)
			uv.append(corner)
			c.append(roll)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	node.mesh = mesh
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	node.material_override = m
	node.hide()
	add_child(node)


func rebase(dx: float, dz: float) -> void:
	_went -= Vector3(dx, 0, dz)
	_went_banks -= Vector3(dx, 0, dz)


## Every frame. at = the camera, vel = how it moves, m/s. lamps: see BuggyView.beam().
func live(dt: float, at: Vector3, vel: Vector3, lamps: Array) -> void:
	_drops.visible = Look.rain + Look.storm > 0.01
	_banks.visible = Look.storm + Look.fog > 0.01
	if not _drops.visible and not _banks.visible:
		return
	var rainy := Look.rain > Look.storm
	var fall := WIND + Vector3(0, -9.5, 0) if rainy else WIND * 3.4 + Vector3(0, -0.8, 0)
	_went += fall * dt
	_went_banks += WIND * (2.6 if Look.storm > 0.5 else 0.35) * dt
	var day := Look.day
	if _drops.visible:
		var m := _drops.material_override as ShaderMaterial
		m.set_shader_parameter("eye", at)
		m.set_shader_parameter("went", _went)
		m.set_shader_parameter("speed", fall - vel)
		m.set_shader_parameter("share", Look.rain if rainy else 0.55 * Look.storm)
		m.set_shader_parameter("thick", 0.0042 if rainy else 0.0030)
		m.set_shader_parameter("strength", 0.60 if rainy else 0.5)
		m.set_shader_parameter("color", (Vector3(0.85, 0.92, 1.0) if rainy else Vector3(0.80, 0.52, 0.30)) * (day.get_luminance() * 1.3 + 0.004))
		_lamps(m, lamps)
	if _banks.visible:
		var m := _banks.material_override as ShaderMaterial
		var storm := Look.storm > Look.fog
		m.set_shader_parameter("eye", at)
		m.set_shader_parameter("went", _went_banks)
		m.set_shader_parameter("strength", 0.30 * Look.storm if storm else 0.20 * Look.fog)
		m.set_shader_parameter("color", (Vector3(0.66, 0.42, 0.23) if storm else Vector3(0.74, 0.78, 0.82)) * (day.get_luminance() * 1.15 + 0.003))
		_lamps(m, lamps)


func _lamps(m: ShaderMaterial, lamps: Array) -> void:
	m.set_shader_parameter("lamp", lamps[0])
	m.set_shader_parameter("ahead", lamps[1])
	m.set_shader_parameter("lamp_light", lamps[2])
