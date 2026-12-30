class_name Look
extends Node3D
## Sun, sky, haze and the way the picture is finished.

const PIXELS := 1.25e6        # the 3D picture is drawn with about this many and scaled up to the window


const TO_SUN := Vector3(0.8066, 0.4067, 0.4289)     # 24 degrees high


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-TO_SUN)     # low, so the dunes show their shape
	sun.light_color = Color(1.0, 0.84, 0.66)
	sun.light_energy = 4.2
	sun.light_angular_distance = 0.53
	sun.shadow_enabled = true
	sun.shadow_blur = 0.0       # the soft filter leaves bright dots on sleeves and gloves
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.directional_shadow_max_distance = 180.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	add_child(sun)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://scripts/game/sky.gdshader")
	sky_mat.set_shader_parameter("sun", sun.basis.z)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY       # it does not change, so this is done once
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.60, 0.60, 0.64)
	env.fog_density = 0.00012
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.75       # far things take the colour of the sky behind them
	env.fog_sun_scatter = 0.12
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0006
	env.volumetric_fog_albedo = Color(0.95, 0.85, 0.72)
	env.volumetric_fog_anisotropy = 0.75
	env.volumetric_fog_length = 250.0
	env.volumetric_fog_sky_affect = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 1, 50, 300)
	RenderingServer.environment_set_volumetric_fog_volume_size(64, 48)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	var view := get_viewport()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL if OS.get_name() == "macOS" else Viewport.SCALING_3D_MODE_FSR
	view.size_changed.connect(_fit)
	_fit()


## The same load at any window size: a big or retina window is drawn smaller and scaled up.
func _fit() -> void:
	var size := get_window().size
	get_viewport().scaling_3d_scale = clampf(sqrt(PIXELS / maxf(size.x * size.y, 1.0)), 0.5, 1.0)
