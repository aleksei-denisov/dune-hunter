class_name Look
extends Node3D
## Sun, sky, haze and the way the picture is finished. There are two kinds of picture,
## quality and speed, and in both the resolution gives way by itself when the graphics chip
## cannot keep up, so the ride stays smooth.

const NAMES := ["Качество", "Скорость"]
const PIXELS := [1.25e6, 0.80e6]                   # the 3D picture is drawn with about this many and scaled up to the window
const STEPS := [1.0, 0.82, 0.67, 0.55, 0.45]       # share of them, best first
const BUDGET := 0.0158                             # s, all that a frame may take at 60 a second

var mode := 0
var step := 0
var fixed := false            # the resolution stays where it is
var gpu := 0.0                # s, what a frame costs the graphics chip, smoothed
var _env: Environment
var _sun: DirectionalLight3D
var _calm := 0.0              # s that a finer picture would have fitted
var _late := 0.0              # s that this one has been too much
var _wait := 0.0              # s until the new resolution has settled
var _patience := 3.0          # s before a finer picture is tried
var _tried := false           # this one is a try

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
	_env = env
	_sun = sun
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
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	use(mode)


## 0 quality, 1 speed.
func use(kind: int) -> void:
	mode = clampi(kind, 0, 1)
	var fine := mode == 0
	step = 0
	_patience = 3.0
	_settle()
	if _env == null:
		return
	_env.ssao_enabled = fine
	_env.volumetric_fog_enabled = fine
	_env.fog_density = 0.00012 if fine else 0.00020          # the haze that the volume gave
	_sun.directional_shadow_max_distance = 180.0 if fine else 110.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if fine else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.07 if fine else 0.14
	RenderingServer.directional_shadow_atlas_set_size(4096 if fine else 2048, true)
	_fit()


func _settle() -> void:
	_calm = 0.0
	_late = 0.0
	_wait = 1.0


## Every frame, dt in s. Down quickly, up slowly, and after a try that was too much it takes
## longer until the next one, so the picture does not swing to and fro.
func pace(dt: float) -> void:
	var rid := get_viewport().get_viewport_rid()
	var now := RenderingServer.viewport_get_measured_render_time_gpu(rid) * 0.001
	watch(dt, now)


func watch(dt: float, now: float) -> void:
	if now > 0.0 and now < 1.0:
		gpu = lerpf(gpu, now, 1.0 - exp(-minf(dt, 0.1) * 5.0)) if gpu > 0.0 else now
	if fixed or gpu <= 0.0:
		return
	if _wait > 0.0:
		_wait -= dt
		return
	if gpu > BUDGET:
		_late += dt
		_calm = 0.0
	else:
		_late = maxf(_late - dt, 0.0)
		# what the next finer step would cost, with something to spare
		var next: float = gpu * STEPS[step - 1] / STEPS[step] if step > 0 else 1.0
		_calm = _calm + dt if next < BUDGET * 0.86 else 0.0
	if _late > 0.6 and step < STEPS.size() - 1:
		if _tried:
			_patience = minf(_patience * 2.0, 60.0)
			_tried = false
		step += 1 if gpu < BUDGET * 1.35 or step == STEPS.size() - 2 else 2
		_settle()
		_fit()
	elif _calm > _patience and step > 0:
		step -= 1
		_tried = true
		_settle()
		_fit()


## The same load at any window size: a big or retina window is drawn smaller and scaled up.
func _fit() -> void:
	var size := get_window().size
	get_viewport().scaling_3d_scale = clampf(sqrt(PIXELS[mode] * STEPS[step] / maxf(size.x * size.y, 1.0)), 0.4, 1.0)
