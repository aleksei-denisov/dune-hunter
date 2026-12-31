class_name Look
extends Node3D
## Sun, moon, sky, weather and the way the picture is finished. The time of day and the weather
## are set in one place, `set_sky`, and everything that is lit by hand reads `day`. There are two kinds of picture,
## quality and speed, and in both the resolution gives way by itself when the graphics chip
## cannot keep up, so the ride stays smooth. With MetalFX every change of it costs a jolt of a
## tenth of a second, so there it goes down at most once in a while and up only at a standstill.

const NAMES := ["Качество", "Скорость"]
const PIXELS := [1.25e6, 0.80e6]                   # the 3D picture is drawn with about this many and scaled up to the window
const STEPS := [1.0, 0.82, 0.67, 0.55, 0.45, 0.37] # share of them, best first
const BUDGET := 0.0158                             # s, all that a frame may take at 60 a second

# what can be chosen in the setup, and the names of the choices
const CHOICES := {
	"smooth": ["Обычное", "MetalFX"],
	"sharp": ["Сама", "Ниже", "Средняя", "Полная"],
	"shadows": ["Простые", "Полные"],
	"nooks": ["Нет", "Есть"],
	"haze": ["Простой", "Объёмный"],
	"grass": ["Редкая", "Густая"],
	"smear": ["Нет", "Слабое", "Сильное"],
	"eye": ["Нет", "Есть"],
	"flare": ["Нет", "Есть"],
	"glow": ["Нет", "Есть"],
}
const SETS := [{"smooth": 1, "sharp": 0, "shadows": 1, "nooks": 1, "haze": 1, "grass": 1, "smear": 2, "eye": 1, "flare": 1, "glow": 1},
		{"smooth": 0, "sharp": 0, "shadows": 0, "nooks": 0, "haze": 0, "grass": 0, "smear": 0, "eye": 0, "flare": 0, "glow": 1}]
const SHARP := [-1, 4, 2, 0]                       # step that belongs to a choice of sharpness, -1 = it finds its own

signal changed

var wants: Dictionary = SETS[0].duplicate()
var mode := 0                 # number in SETS, -1 = the player's own mixture
var step := 0
var fixed := false            # the resolution stays where it is
var gpu := 0.0                # s, what a frame costs the graphics chip, smoothed
var _env: Environment
var _sun: DirectionalLight3D
var _calm := 0.0              # s that a finer picture would have fitted
var _late := 0.0              # s that this one has been too much
var _wait := 0.0              # s until the new resolution has settled
var film: Film                # what the camera does to the picture, only while driving
var _patience := 3.0          # s before a finer picture is tried
var _tried := false           # this one is a try

const TO_SUN := Vector3(0.8066, 0.4067, 0.4289)     # 24 degrees high, ten past four
const AFTERNOON := 16.0 + 1.0 / 6.0                # h
const NOON := Vector3(0.3124, 0.8829, -0.3505)     # where the sun stands at twelve
const WEST := Vector3(0.7466, 0.0, 0.6652)         # and at six in the evening
const WEATHER := ["Ясно", "Облака", "Дождь", "Туман", "Буря"]
const PACE := [0.0, 24.0 / 2880.0, 24.0 / 720.0]   # hours that pass in a second
const PACES := ["Стоит", "Сутки за 48 мин", "Сутки за 12 мин"]
const OFTEN := [0.36, 0.28, 0.16, 0.10, 0.10]      # how often each weather comes by itself
const LAMPS := ["Сами", "Горят", "Выключены"]
# clouds, grey veil over the sky, its colour, share of the sun that comes through, haze, haze close by, rain, storm, wet ground
const SKIES := [
	{"cover": 0.0, "veil": 0.0, "tone": Color(0.55, 0.60, 0.68), "sun": 1.0, "haze": 0.00012, "near": 0.0006, "rain": 0.0, "storm": 0.0, "wet": 0.0},
	{"cover": 0.75, "veil": 0.25, "tone": Color(0.50, 0.55, 0.62), "sun": 0.62, "haze": 0.00016, "near": 0.0006, "rain": 0.0, "storm": 0.0, "wet": 0.0},
	{"cover": 1.0, "veil": 0.93, "tone": Color(0.50, 0.56, 0.63), "sun": 0.10, "haze": 0.0011, "near": 0.0016, "rain": 1.0, "storm": 0.0, "wet": 1.0},
	{"cover": 0.4, "veil": 0.97, "tone": Color(0.86, 0.90, 0.94), "sun": 0.10, "haze": 0.0130, "near": 0.0060, "rain": 0.0, "storm": 0.0, "wet": 0.35, "fog": 1.0},
	{"cover": 0.3, "veil": 0.97, "tone": Color(0.82, 0.54, 0.30), "sun": 0.16, "haze": 0.0105, "near": 0.0060, "rain": 0.0, "storm": 1.0, "wet": 0.0},
]
# height of the sun in degrees, its colour, its strength
const SUNLIGHT := [[-3.0, Color(1.0, 0.30, 0.10), 0.0], [0.5, Color(1.0, 0.42, 0.18), 0.55], [6.0, Color(1.0, 0.67, 0.43), 1.9], [14.0, Color(1.0, 0.75, 0.53), 3.3],
	[24.0, Color(1.0, 0.84, 0.66), 4.2], [62.0, Color(1.0, 0.94, 0.84), 2.9]]

var hour := AFTERNOON
var weather := 0
var roams := false            # the weather changes by itself
var pace_of_day := 0          # number in PACE
var _was: Dictionary = SKIES[0]
var _turned := 1.0            # 0 .. 1, from the last weather to this one
var _long := 40.0             # s that takes
var _stays := 120.0           # s until the next one
var _since := 0.0
var _damp := 0.0              # the ground gets wet and dries more slowly than the sky changes
var _dice := RandomNumberGenerator.new()
static var lamps := 0              # 0 they light up by themselves, 1 on, 2 off
# for everything that works out its own light
static var to_sun := TO_SUN        # towards the sun, at night towards the moon
static var day := Color.WHITE      # light on a thing outside, white on a clear afternoon
static var beam := Color.WHITE     # colour and strength of the sun or the moon
static var dome := Color.WHITE     # the same of the whole sky
static var level := 1.0            # 0 night .. 1 day
static var glare := 1.0            # how much the sun blinds
static var rain := 0.0
static var storm := 0.0
static var wet := 0.0
static var fog := 0.0
var _sky_mat: ShaderMaterial
var _mood: Dictionary = SKIES[0]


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
	_sky_mat = sky_mat
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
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
	film = Film.new()
	var all := Compositor.new()
	all.compositor_effects = [film]
	we.compositor = all
	view.size_changed.connect(_fit)
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	_apply()
	_dice.randomize()
	set_sky(hour, weather)


## 0 quality, 1 speed.
func use(kind: int) -> void:
	wants = SETS[clampi(kind, 0, 1)].duplicate()
	_apply()


## One thing of CHOICES.
func want(what: String, i: int) -> void:
	if wants.has(what):
		wants[what] = clampi(i, 0, CHOICES[what].size() - 1)
		_apply()


func _apply() -> void:
	mode = SETS.find(wants)
	_patience = 3.0
	_settle()
	if SHARP[wants.sharp] >= 0:
		step = SHARP[wants.sharp]
	if _env == null:
		return
	var view := get_viewport()
	var mac := OS.get_name() == "macOS"
	var way := (Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if mac else Viewport.SCALING_3D_MODE_FSR2) if wants.smooth == 1 \
			else (Viewport.SCALING_3D_MODE_METALFX_SPATIAL if mac else Viewport.SCALING_3D_MODE_FSR)
	if view.scaling_3d_mode != way:
		# the new way of scaling smooths the edges by itself
		view.msaa_3d = Viewport.MSAA_DISABLED if wants.smooth == 1 else Viewport.MSAA_2X
		view.scaling_3d_mode = way
	var fine: bool = wants.shadows == 1
	_env.ssao_enabled = wants.nooks == 1
	_env.volumetric_fog_enabled = wants.haze == 1
	_haze()
	_sun.directional_shadow_max_distance = 180.0 if fine else 110.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if fine else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.07 if fine else 0.14
	RenderingServer.directional_shadow_atlas_set_size(4096 if fine else 2048, true)
	_fit()
	changed.emit()


## Every frame. shot = 1 from outside, 0 through the driver's eyes, -1 not driving.
func develop(shot: int) -> void:
	if film == null:
		return
	# on a big screen the glow alone costs 3 ms, and by day the flare does its work
	var size := get_window().size
	var glows: bool = wants.glow == 1 and (size.x * size.y < 3.0e6 or level < 0.5)
	if _env.glow_enabled != glows:
		_env.glow_enabled = glows
	film.enabled = shot >= 0 and wants.smear + wants.eye + wants.flare > 0
	film.smear = [0.0, 0.5, 1.0][wants.smear] * (1.0 if shot > 0 else 0.6)
	film.eye = 0.75 * wants.eye
	film.flare = float(shot > 0) * wants.flare * minf(_sun.light_energy / 4.2, 1.0) * (1.0 - _mood.veil) * float(to_sun.y > -0.03 and level > 0.05)
	film.to_sun = to_sun
	film.tint = _sun.light_color


## The hour of the day (0 .. 24) and one of WEATHER.
func set_sky(at: float, kind: int) -> void:
	hour = fposmod(at, 24.0)
	weather = clampi(kind, 0, SKIES.size() - 1)
	_mood = SKIES[weather]
	_turned = 1.0
	_damp = _mood.wet
	if film:
		film.forget = true
	_stays = _dice.randf_range(90.0, 260.0)
	_show_sky()


## While driving, dt in s: the day goes on and the weather turns, both only if that is wanted.
func go_on(dt: float) -> void:
	var busy := pace_of_day > 0
	hour = fposmod(hour + PACE[pace_of_day] * dt, 24.0)
	if roams:
		_stays -= dt
		if _stays <= 0.0:
			_turn_to(_another())
	if _turned < 1.0:
		_turned = minf(_turned + dt / _long, 1.0)
		_mood = _between(_was, SKIES[weather], smoothstep(0.0, 1.0, _turned))
		busy = true
	if _damp != _mood.wet:
		_damp = move_toward(_damp, _mood.wet, dt / (45.0 if _damp < _mood.wet else 150.0))
		busy = true
	_since += dt
	if busy and _since > 0.2:
		_since = 0.0
		_show_sky()


func settled() -> bool:
	return _turned >= 1.0 and _damp == _mood.wet


func _turn_to(kind: int) -> void:
	_was = _mood
	weather = kind
	_turned = 0.0
	_long = _dice.randf_range(30.0, 50.0)
	_stays = _long + _dice.randf_range(90.0, 260.0)


## Any but this one, the fair ones more often.
func _another() -> int:
	var luck: float = _dice.randf() * (1.0 - OFTEN[weather])
	for i in OFTEN.size():
		if i == weather:
			continue
		luck -= OFTEN[i]
		if luck <= 0.0:
			return i
	return 0 if weather != 0 else 1


static func _between(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in SKIES[3]:                    # the one that has them all
		out[k] = lerp(a.get(k, 0.0), b.get(k, 0.0), t)
	return out


func _show_sky() -> void:
	var turn := (hour - 12.0) / 24.0 * TAU
	var sun := (NOON * cos(turn) + WEST * sin(turn)).normalized()
	var moon := (NOON * cos(turn + PI + 0.45) + WEST * sin(turn + PI + 0.45)).normalized()
	var high := rad_to_deg(asin(sun.y))
	var ray := _sunlight(high)
	var strength: float = ray[1] * _mood.sun
	level = smoothstep(-9.0, 16.0, high)
	var moonlight: float = 0.24 * smoothstep(-0.02, 0.30, moon.y) * (1.0 - smoothstep(-6.0, -3.0, high))
	var by_moon := high < -3.0
	to_sun = moon if by_moon else sun
	rain = _mood.rain
	storm = _mood.storm
	wet = _damp
	fog = _mood.get("fog", 0.0)
	glare = clampf(strength / 4.2, 0.0, 1.0)
	# what is lit by hand: the share of the sky and the share of the sun
	var open := Color(1, 1, 1).lerp(_mood.tone, _mood.veil) * level * 0.42
	var direct: Color = ray[0] / Color(1.0, 0.84, 0.66) * strength / 4.2 * 0.58
	day = open + direct + Color(0.55, 0.70, 1.0) * (0.045 + moonlight * sqrt(_mood.sun) * 0.55)
	var dusk := exp(-pow((high + 1.0) / 7.0, 2.0))          # the sky glows while the sun sets
	day += Color(0.30, 0.23, 0.24) * dusk * (1.0 - 0.5 * _mood.veil)
	day.a = 1.0
	beam = Color(0.66, 0.79, 1.0) * moonlight * sqrt(_mood.sun) if by_moon else ray[0] * strength
	dome = Color(0.42, 0.52, 0.68).lerp(_mood.tone, _mood.veil) * level * 0.9 + Color(0.012, 0.016, 0.026) + Color(0.25, 0.17, 0.17) * dusk * (1.0 - 0.5 * _mood.veil)
	RenderingServer.global_shader_parameter_set("wetness", wet)
	if _env == null:
		return
	# a sky on the move is worked out over several frames, one that stands at once and finer
	var way := Sky.PROCESS_MODE_INCREMENTAL if pace_of_day > 0 or not settled() else Sky.PROCESS_MODE_QUALITY
	if _env.sky.process_mode != way:
		_env.sky.process_mode = way
	_sun.basis = Basis.looking_at(-to_sun, Vector3.UP if absf(to_sun.y) < 0.99 else Vector3.RIGHT)
	_sun.light_color = Color(0.66, 0.79, 1.0) if by_moon else ray[0]
	_sun.light_energy = moonlight * sqrt(_mood.sun) if by_moon else strength
	_sun.visible = _sun.light_energy > 0.002
	_sun.light_angular_distance = 0.53
	var warm := smoothstep(-6.0, 24.0, high)
	var cloud: Color = ray[0].lerp(Color(1.0, 0.72, 0.46), smoothstep(4.0, 24.0, high) * (1.0 - smoothstep(24.0, 50.0, high))) * 1.15 * (0.25 + 0.75 * warm) * level
	cloud += Color(0.5, 0.65, 1.0) * 0.10 * moonlight / 0.24
	_sky_mat.set_shader_parameter("sun", sun)
	_sky_mat.set_shader_parameter("moon", moon)
	_sky_mat.set_shader_parameter("lit", Vector3(cloud.r, cloud.g, cloud.b))
	_sky_mat.set_shader_parameter("level", level)
	_sky_mat.set_shader_parameter("night", 1.0 - smoothstep(-13.0, -2.0, high))
	_sky_mat.set_shader_parameter("dusk", dusk)
	_sky_mat.set_shader_parameter("cover", _mood.cover)
	_sky_mat.set_shader_parameter("veil", _mood.veil)
	var tone: Color = _mood.tone.lerp(_mood.tone * ray[0], 0.6 * (1.0 - smoothstep(0.0, 20.0, high)) * smoothstep(-9.0, 0.0, high)) * level + Color(0.55, 0.70, 1.0) * 0.022 * _mood.tone
	_sky_mat.set_shader_parameter("tone", Vector3(tone.r, tone.g, tone.b))
	var far: Color = Color(0.60, 0.60, 0.64).lerp(_mood.tone, _mood.veil) * level + Color(0.55, 0.70, 1.0) * 0.020 * _mood.tone
	far.a = 1.0
	_env.fog_light_color = far
	_env.fog_sun_scatter = 0.12 * minf(_sun.light_energy / 4.2, 1.0)
	_env.volumetric_fog_albedo = Color(0.95, 0.85, 0.72).lerp(Color(0.85, 0.58, 0.34), storm)
	_env.volumetric_fog_ambient_inject = 0.6 * clampf(rain + storm + fog, 0.0, 1.0)
	_haze()


## Strength and colour of the sun at this height in degrees.
static func _sunlight(high: float) -> Array:
	if high <= SUNLIGHT[0][0]:
		return [SUNLIGHT[0][1], 0.0]
	for i in range(1, SUNLIGHT.size()):
		if high <= SUNLIGHT[i][0]:
			var t: float = (high - SUNLIGHT[i - 1][0]) / (SUNLIGHT[i][0] - SUNLIGHT[i - 1][0])
			return [SUNLIGHT[i - 1][1].lerp(SUNLIGHT[i][1], t), lerpf(SUNLIGHT[i - 1][2], SUNLIGHT[i][2], t)]
	return [SUNLIGHT[-1][1], SUNLIGHT[-1][2]]


func _haze() -> void:
	if _env == null:
		return
	_env.fog_density = _mood.haze if wants.haze == 1 else _mood.haze * 1.05 + 0.00008       # the haze that the volume gave
	_env.volumetric_fog_density = _mood.near


## Is it too dark to drive without lamps?
static func lamps_on() -> bool:
	return lamps == 1 or (lamps == 0 and (level < 0.62 or rain + storm + fog > 0.5))


## "16:10"
static func clock(at: float) -> String:
	var m := roundi(at * 60.0) % 1440
	return "%d:%02d" % [m / 60, m % 60]


func _settle() -> void:
	_calm = 0.0
	_late = 0.0
	_wait = 1.0


## Every frame, dt in s. Down quickly, up slowly, and after a try that was too much it takes
## longer until the next one, so the picture does not swing to and fro. still = a jolt now would
## not be noticed.
func pace(dt: float, still: bool) -> void:
	var rid := get_viewport().get_viewport_rid()
	var now := RenderingServer.viewport_get_measured_render_time_gpu(rid) * 0.001
	watch(dt, now, still or wants.smooth == 0)


func watch(dt: float, now: float, still := true) -> void:
	if now > 0.0 and now < 1.0:
		gpu = lerpf(gpu, now, 1.0 - exp(-minf(dt, 0.1) * 5.0)) if gpu > 0.0 else now
	if fixed or gpu <= 0.0 or wants.sharp > 0:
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
		# at once to the one that fits: about half of the cost goes with the number of points
		var from: float = STEPS[step]
		step += 1
		while step < STEPS.size() - 1 and gpu * (0.45 + 0.55 * STEPS[step] / from) > BUDGET * 0.98:
			step += 1
		_settle()
		_fit()
	elif still and _calm > _patience and step > 0:
		step -= 1
		_tried = true
		_settle()
		_fit()


## The same load at any window size: a big or retina window is drawn smaller and scaled up.
func _fit() -> void:
	var size := get_window().size
	get_viewport().scaling_3d_scale = clampf(sqrt(PIXELS[maxi(mode, 0)] * STEPS[step] / maxf(size.x * size.y, 1.0)), 0.35 if wants.smooth == 1 else 0.4, 1.0)
