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
var still := 0.0              # 1 while it is repaired
var _burst_tyres := 0
var _beat := 0.0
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
	for k in [["leak", _made(_leak)], ["flap", _made(_flap)], ["scrape", _made(_scrape)], ["rattle", _made(_knocking)], ["hum", _made(_hum)], ["starter", _made(_starter)]]:
		_loops[k[0]] = _own(k[1], true)
	for k in [["crunch", _made(_crunch, 0.9)], ["bang", _made(_burst, 0.7)], ["nuts", _made(_nuts, 0.55)], ["hammer", _made(_hammer, 0.5)]]:
		_shots[k[0]] = _own(k[1], false)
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


func _own(what: AudioStreamWAV, loops: bool) -> AudioStreamPlayer:
	var s := AudioStreamPlayer.new()
	if loops:
		what.loop_mode = AudioStreamWAV.LOOP_FORWARD
		what.loop_end = what.data.size() / 2
	s.stream = what
	s.volume_db = -80.0
	add_child(s)
	return s


## Sounds of breaking are made here. how(t, noise, low noise) -> -1 .. 1, for `long` seconds.
static func _made(how: Callable, long := 1.0) -> AudioStreamWAV:
	var rate := 22050
	var dice := RandomNumberGenerator.new()
	dice.seed = 21
	var n := int(rate * long)
	var data := PackedByteArray()
	data.resize(n * 2)
	var low := 0.0
	for i in n:
		var x := dice.randf_range(-1.0, 1.0)
		low += (x - low) * 0.12
		data.encode_s16(i * 2, int(clampf(how.call(float(i) / rate, x, low), -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	return s


## Air out of a tyre.
static func _leak(_t: float, x: float, low: float) -> float:
	return (x - low * 1.6) * 0.45


## A flat tyre: once round for every second, the speed of the loop follows the wheel.
static func _flap(t: float, x: float, low: float) -> float:
	var a := exp(-t * 16.0)
	var b := exp(-fposmod(t - 0.46, 1.0) * 22.0) * 0.5
	return (sin(t * TAU * 58.0) * 0.55 + low * 1.5 + x * 0.10) * (a + b)


static func _scrape(t: float, x: float, low: float) -> float:
	var ring := sin(t * TAU * 1130.0) * 0.12 + sin(t * TAU * 1690.0 + 2.0 * sin(t * TAU * 11.0)) * 0.10 + sin(t * TAU * 2740.0) * 0.06
	return (x - low) * 0.32 * (0.7 + 0.3 * sin(t * TAU * 19.0)) + ring * (0.6 + 0.4 * sin(t * TAU * 7.0)) + low * 0.6


## Worn bearings: ten knocks in the loop.
static func _knocking(t: float, x: float, low: float) -> float:
	var u := fmod(t, 0.1)
	return (sin(u * TAU * 310.0) * 0.6 + sin(u * TAU * 870.0) * 0.25 + x * 0.12 + low * 0.4) * exp(-u * 70.0)


## The starter: a whine that drags over four compressions, four times a second.
static func _starter(t: float, x: float, low: float) -> float:
	var push := 0.5 + 0.5 * sin(t * TAU * 8.0)
	var whine := sin(t * TAU * 420.0 + 9.0 * sin(t * TAU * 8.0)) * 0.22 + sin(t * TAU * 840.0 + 18.0 * sin(t * TAU * 8.0)) * 0.10
	return whine * (1.0 - 0.45 * push) + (low * 1.5 + sin(t * TAU * 64.0) * 0.22) * push + (x - low) * 0.06


## A wheel bearing without grease.
static func _hum(t: float, x: float, low: float) -> float:
	return (sin(t * TAU * 92.0) * 0.4 + sin(t * TAU * 184.0 + sin(t * TAU * 8.0)) * 0.25 + low * 1.1 + (x - low) * 0.10) * (0.7 + 0.3 * sin(t * TAU * 16.0))


## Pipes and brackets giving way.
static func _crunch(t: float, x: float, low: float) -> float:
	var v := 0.0
	for k in [[0.0, 1.0, 187.0], [0.055, 0.7, 246.0], [0.13, 0.5, 163.0], [0.24, 0.35, 311.0]]:
		if t >= k[0]:
			var u: float = t - k[0]
			v += k[1] * exp(-u * 13.0) * (sin(u * TAU * k[2]) * 0.40 + sin(u * TAU * k[2] * 2.71) * 0.24 + sin(u * TAU * k[2] * 5.18) * 0.13 + x * 0.30 * exp(-u * 20.0) + low)
	return v * 0.75


static func _burst(t: float, x: float, low: float) -> float:
	return x * exp(-t * 38.0) * 0.8 + low * 2.4 * exp(-t * 10.0) + sin(t * TAU * 62.0) * 0.5 * exp(-t * 12.0)


## An air driven nut runner.
static func _nuts(t: float, x: float, low: float) -> float:
	var u := fmod(t, 0.034)
	var on := smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.42, 0.52, t))
	return ((sin(u * TAU * 1450.0) * 0.5 + sin(u * TAU * 3120.0) * 0.25) * exp(-u * 130.0) + (x - low) * 0.14 + sin(t * TAU * 236.0) * 0.10) * on


static func _hammer(t: float, x: float, _low: float) -> float:
	return (sin(t * TAU * 712.0) * 0.4 + sin(t * TAU * 1933.0) * 0.28 + sin(t * TAU * 3121.0) * 0.14) * exp(-t * 13.0) + x * 0.5 * exp(-t * 160.0)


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
	_rpm = lerpf(_rpm, clampf(sim.rpm, 0.55 * p.idle_rpm, p.redline + 100.0), 1.0 - exp(-dt * 30.0))
	var rev := clampf((_rpm - p.idle_rpm) / (p.redline - p.idle_rpm), 0.0, 1.0)
	var demand := sim.throttle * sim.tc_factor * (0.1 if sim.shifting() else 1.0)
	var alive := (1.0 - hose) * (1.0 - still) * (0.0 if sim.harm and sim.harm.is_dead() else 1.0)      # off while it is washed
	var drive := demand * (0.22 + 0.26 * sqrt(rev)) * alive
	var coast := (0.14 + 0.11 * rev) * (1.0 - 0.7 * demand) * alive
	if sim.harm and alive > 0.0:
		# every cylinder that does not fire leaves its own hole in the beat: one in four limps, two stagger
		_beat = fmod(_beat + dt * clampf(_rpm / 120.0, 4.0, 12.0), 1.0)
		var now: float = sim.harm.fires_in([0, 3, 2, 1][int(_beat * 4.0) % 4])
		var beat := lerpf(sim.harm.fires(), now, lerpf(0.9, 0.5, rev)) * 0.85 + 0.15
		var roar := 1.7 if sim.harm.lost.has("pipe") else 1.0
		drive *= beat * roar
		coast *= beat * roar
	_loop("starter", 0.34 * float(sim.harm != null and sim.harm.stalled and sim.harm.crank > 0.0) * (1.0 - still) * (1.0 - hose), 0.95 + 0.05 * sin(_beat * TAU))
	_wear(sim, rev, alive)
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


## Everything that is broken can be heard.
func _wear(sim: BuggySim, rev: float, alive: float) -> void:
	var h := sim.harm
	if h == null or h.level == Damage.OFF:
		for n in ["leak", "flap", "scrape", "rattle", "hum"]:
			_loop(n, 0.0, 1.0)
		return
	var air := 0.0
	var flap := 0.0
	var turns := 0.0
	for i in 4:
		if h.foot[i] == Damage.WHOLE:
			air = maxf(air, clampf(h.hole[i] * 4.0, 0.0, 1.0) * h.air[i])
			var much := maxf(1.0 - h.air[i] * 1.4, 0.5 * h.rim[i]) if sim.grounded(i) else 0.0
			if much > flap:
				flap = much
				turns = absf(sim.omega[i]) / TAU
	_loop("leak", 0.22 * air * (1.0 - still), 0.9 + 0.2 * air)
	_loop("flap", 0.55 * flap * smoothstep(0.3, 2.0, turns), turns)
	_loop("scrape", 0.40 * h.scraped, 0.75 + sim.speed() / 60.0)
	var sick := maxf(1.0 - h.pressure(), smoothstep(0.9, 0.3, h.engine))
	_loop("rattle", 0.34 * sick * alive, (400.0 + 6000.0 * rev) / 60.0 / 20.0)
	var hums := 0.0
	for i in 4:
		if h.foot[i] != Damage.NONE:
			hums = maxf(hums, smoothstep(0.8, 0.1, h.bearing[i]) * smoothstep(1.0, 15.0, absf(sim.omega[i]) * sim.radius[i]))
	_loop("hum", 0.40 * hums, 0.6 + sim.speed() / 30.0)
	if h.bang > 0.06:
		shot("crunch", clampf(0.18 + 0.8 * h.bang, 0.0, 0.9), 1.15 - 0.4 * clampf(h.bang, 0.0, 1.0))
	h.bang = 0.0
	var burst := 0
	for i in 4:
		burst += int(h.hole[i] > 0.3) + int(h.foot[i] != Damage.WHOLE)
	if burst > _burst_tyres:
		shot("bang", 0.8, 1.0)
	_burst_tyres = burst


func _exit_tree() -> void:
	for s in _loops.values() + _shots.values():
		s.stop()
