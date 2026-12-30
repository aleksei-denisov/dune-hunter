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
	_env.fog_density = maxf(_env.fog_density, 0.0010 if kind == 0 else 0.0022)
	_env.volumetric_fog_albedo = Color(0.90, 0.93, 0.95)
