class_name Murk
extends Look
## The light over the taiga: late autumn, a low grey sky, mist between the trees. The same Look
## as in the desert, only the clear and the cloudy sky are duller.

func set_sky(at: float, kind: int) -> void:
	super(at, kind)
	if _env == null:
		return
	if kind < 2:
		var veil := 0.55 if kind == 0 else 0.93
		var tone := Color(0.62, 0.66, 0.71) if kind == 0 else Color(0.70, 0.735, 0.77)
		_sky_mat.set_shader_parameter("cover", 0.7)
		_sky_mat.set_shader_parameter("veil", veil)
		_sky_mat.set_shader_parameter("tone", Vector3(tone.r, tone.g, tone.b) * level)
		_sun.light_energy *= 0.75 if kind == 0 else 0.30
		_env.fog_light_color = tone * 0.92 * level
		wet = 0.25 if kind == 0 else 0.45
		RenderingServer.global_shader_parameter_set("wetness", wet)
	# a night in the forest is dark, but the eye gets used to it
	_env.ambient_light_color = Color(0.40, 0.52, 0.70)
	_env.ambient_light_energy = 1.0
	_env.ambient_light_sky_contribution = lerpf(0.62, 1.0, level)
	_env.fog_density = maxf(_env.fog_density, 0.0010 if kind == 0 else 0.0022)
	_env.volumetric_fog_albedo = Color(0.90, 0.93, 0.95)


## In the forest nobody sees far: shorter shadows are finer and cost less.
func use(kind: int) -> void:
	super(kind)
	if _sun == null:
		return
	_sun.directional_shadow_max_distance = 100.0 if mode == 0 else 60.0
	_sun.directional_shadow_split_1 = 0.12
	_sun.directional_shadow_split_2 = 0.28
	_sun.light_specular = 0.25        # a sun behind clouds has no sharp glint
	_sun.shadow_bias = 0.09
	_sun.shadow_normal_bias = 2.6
