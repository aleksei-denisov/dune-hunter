class_name BuggySound
extends Node
## Engine, sand, wind and landings. Samples and the engine mix (four RPM anchors,
## drive and coast layers) come from pixel-racing's VehicleSound.

const ANCHORS := [1200.0, 2400.0, 4200.0, 7200.0]

var muted := false
var _loops := {}
var _shots := {}
var _rpm := 950.0
var _gear := 1
var _pressure := 0.0
var _loaded := false


var _stop_wait := 0.0


var hose := 0.0               # 1 while the buggy is washed
var struck := 0.0             # 1 while the jet beats on it, 0 past it


func _init() -> void:
	var names := ["grass", "wind", "turbo", "road", "skid", "rain"]
	for a in ANCHORS:
		names.append("flat4_%d_drive" % a)
		names.append("flat4_%d_coast" % a)
	for n in names:
		_loops[n] = _player(n)
	_loops["jet"] = AudioStreamPlayer.new()
	_loops["jet"].stream = _hiss()
	add_child(_loops["jet"])
	for n in ["impact", "shift", "vent"]:
		_shots[n] = _player(n)
	_shots["thud"] = _player("impact")


## The washer: the hiss of a narrow jet over the hum of its pump. One second, made here.
static func _hiss() -> AudioStreamWAV:
	var rate := 32000
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	var data := PackedByteArray()
	data.resize(rate * 2)
	var low := 0.0
	var mid := 0.0
	for i in rate:
		var x := dice.randf_range(-1.0, 1.0)
		low += (x - low) * 0.18
		mid += (x - mid) * 0.62
		var t := float(i) / rate
		var pump := sin(t * TAU * 98.0) * 0.10 + sin(t * TAU * 196.0) * 0.06 + sin(t * TAU * 49.0) * 0.07 + sin(t * TAU * 392.0) * 0.02
		var flutter := 1.0 + 0.10 * sin(t * TAU * 7.0) + 0.06 * sin(t * TAU * 23.0)
		data.encode_s16(i * 2, int(clampf(((mid - low) * 0.75 + low * 0.25) * flutter * 0.7 + pump, -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = rate
	return s


func _player(n: String) -> AudioStreamPlayer:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://assets/audio/%s.wav" % n)
	s.volume_db = -80.0
	add_child(s)
	return s


func _loop(n: String, gain: float, rate: float) -> void:
	var s: AudioStreamPlayer = _loops[n]
	if gain < 0.002 or muted:
		s.stop()
		return
	s.volume_db = linear_to_db(gain)
	s.pitch_scale = clampf(rate, 0.05, 4.0)
	if not s.playing:
		s.play()


func shot(n: String, gain: float, rate: float) -> void:
	if muted:
		return
	var s: AudioStreamPlayer = _shots[n]
	s.volume_db = linear_to_db(gain)
	s.pitch_scale = rate
	s.play()


func update(sim: BuggySim, dt: float) -> void:
	var p := sim.p
	_rpm = lerpf(_rpm, clampf(sim.rpm, p.idle_rpm, p.redline + 100.0), 1.0 - exp(-dt * 30.0))
	var rev := clampf((_rpm - p.idle_rpm) / (p.redline - p.idle_rpm), 0.0, 1.0)
	var demand := sim.throttle * sim.tc_factor * (0.1 if sim.shifting() else 1.0)
	var drive := demand * (0.22 + 0.26 * sqrt(rev)) * (1.0 - hose)
	var coast := (0.14 + 0.11 * rev) * (1.0 - 0.7 * demand) * (1.0 - hose)      # off while it is washed
	for i in 4:
		var a: float = ANCHORS[i]
		var w := 1.0
		if i > 0 and _rpm < a:
			w = smoothstep(ANCHORS[i - 1], a, _rpm)
		elif i < 3 and _rpm > a:
			w = 1.0 - smoothstep(a, ANCHORS[i + 1], _rpm)
		_loop("flat4_%d_drive" % a, drive * sqrt(w), _rpm / a)
		_loop("flat4_%d_coast" % a, coast * sqrt(w), _rpm / a)
	var contact := 0.0
	var slip := 0.0
	for i in 4:
		if sim.grounded(i):
			contact += 0.25
			slip = maxf(slip, absf(sim.slip_speed[i]))
	var v := sim.speed()
	var paved := 0.0
	var scrub := 0.0
	for i in 4:
		var firm := 1.0 - clampf((sim.surfaces[i].roll - 0.4) / 0.5, 0.0, 1.0)
		paved += 0.25 * firm
		if sim.grounded(i):
			var use := maxf(absf(sim.alpha[i]) / 0.10, absf(sim.kappa[i]) / 0.14)
			scrub = maxf(scrub, firm * smoothstep(0.9, 2.2, use) * smoothstep(1.0, 7.0, sim.speed() + slip))
	_loop("road", contact * paved * 0.26 * smoothstep(0.5, 25.0, v), 0.6 + v / 60.0)
	_loop("skid", 0.22 * scrub, 0.8 + v / 120.0)
	_loop("grass", contact * (1.0 - 0.85 * paved) * (0.24 * smoothstep(0.3, 16.0, v) + 0.16 * smoothstep(1.0, 10.0, slip)), 0.6 + v / 60.0 + slip / 60.0)
	_loop("wind", 0.24 * smoothstep(6.0, 45.0, v) + 0.22 * Look.storm, 0.7 + v / 70.0)
	_loop("rain", maxf(0.20 * Look.rain, 0.62 * hose * struck), 1.0 + 0.7 * hose)
	_loop("jet", 0.30 * hose * (1.0 - 0.25 * struck), 1.0)
	_loop("turbo", 0.09 * minf(sim.boost, 2.0) * (0.3 + 0.7 * rev), 0.5 + 0.4 * sim.boost + 0.4 * rev)
	# lifting off with the turbo spun up opens the vent
	_pressure = maxf(sim.boost, _pressure - dt * 2.5)
	if _pressure > 0.25 and sim.throttle < 0.3 and _loaded:
		shot("vent", minf(0.38, 0.25 * _pressure), 0.9 + 0.2 * rev)
		_loaded = false
	elif sim.throttle > 0.7:
		_loaded = true
	if sim.gear != _gear:
		_gear = sim.gear
		shot("shift", 0.22, 1.0)
	if sim.landing > 1.5:
		var hard := smoothstep(1.0, 11.0, sim.landing)
		shot("impact", 0.12 + 0.5 * hard, 0.95 - 0.3 * hard)
		shot("thud", 0.2 + 0.7 * hard, 0.5 - 0.12 * hard)      # more than a ton coming down
		_stop_wait = 0.25
	# a wheel runs into its bump stop: a dull knock through the frame
	_stop_wait -= dt
	if sim.bottomed > 1.2 and _stop_wait <= 0.0:
		var blow := smoothstep(1.0, 7.0, sim.bottomed)
		shot("thud", 0.16 + 0.5 * blow, 0.62 - 0.14 * blow)
		_stop_wait = 0.18


func _exit_tree() -> void:
	for s in _loops.values() + _shots.values():
		s.stop()
