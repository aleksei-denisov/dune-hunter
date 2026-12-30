class_name CrawlerSound
extends Node
## Engine, tracks, mud, water, winch, wood. The engine is a V8: it fires twice as often per
## turn as the recorded boxer, so the recordings of twice the revs are the right ones.

const ANCHORS := [1200.0, 2400.0, 4200.0, 7200.0]

var muted := false
var inside := false
var _loops := {}
var _shots := {}
var _rpm := 620.0
var _gear := 1
var _wait := {}


func _init() -> void:
	var names := ["wind", "rain", "track", "squelch", "water", "winch", "grass"]
	for a in ANCHORS:
		names.append("flat4_%d_drive" % a)
		names.append("flat4_%d_coast" % a)
	for n in names:
		_loops[n] = _player(n)
	for n in ["impact", "shift", "crack", "plunge", "wood"]:
		_shots[n] = _player(n)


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


func shot(n: String, gain: float, rate: float, pause := 0.15) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if muted or now < _wait.get(n, 0.0):
		return
	_wait[n] = now + pause
	var s: AudioStreamPlayer = _shots[n]
	s.volume_db = linear_to_db(clampf(gain, 0.001, 1.0))
	s.pitch_scale = rate
	s.play()


func update(sim: CrawlerSim, dt: float) -> void:
	_rpm = lerpf(_rpm, sim.rpm, 1.0 - exp(-dt * 18.0))
	var heard := _rpm * 2.0
	var near := 1.0 if inside else 0.85
	var rev := clampf((_rpm - 600.0) / 2800.0, 0.0, 1.0)
	var demand := sim.throttle * (0.15 if sim.shifting() else 1.0)
	var drive := demand * (0.34 + 0.26 * sqrt(rev)) * near
	var coast := (0.20 + 0.10 * rev) * (1.0 - 0.6 * demand) * near
	for i in 4:
		var a: float = ANCHORS[i]
		var w := 1.0
		if i > 0 and heard < a:
			w = smoothstep(ANCHORS[i - 1], a, heard)
		elif i < 3 and heard > a:
			w = 1.0 - smoothstep(a, ANCHORS[i + 1], heard)
		_loop("flat4_%d_drive" % a, drive * sqrt(w), heard / a * 0.96)
		_loop("flat4_%d_coast" % a, coast * sqrt(w), heard / a * 0.96)
	var fast := (absf(sim.turn[0]) + absf(sim.turn[1])) * 0.5 * CrawlerSim.SPROCKET
	var stir: float = maxf(sim.stir[0], sim.stir[1])
	var muffled := 1.0 - 0.65 * clampf(stir * 1.5 + sim.wade, 0.0, 1.0)
	# 32 links in 1.92 s of the recording: 0.103 m each
	_loop("track", 0.30 * smoothstep(0.05, 3.0, fast) * muffled * (0.8 if inside else 1.0), clampf(fast / 1.72, 0.25, 3.2))
	_loop("squelch", 0.55 * smoothstep(0.02, 0.45, stir + 0.6 * clampf(sim.sunk * 2.0, 0.0, 1.0) * smoothstep(0.1, 1.0, fast)), 0.75 + 0.10 * minf(fast, 5.0))
	_loop("water", 0.42 * clampf(sim.wade * (0.15 + 0.30 * absf(sim.vx) + 0.08 * fast), 0.0, 1.0), 0.85 + 0.05 * absf(sim.vx))
	_loop("winch", 0.30 if sim.tied() and sim.reeling else 0.0, 1.0 - 0.25 * sim.pull / CrawlerSim.WINCH_PULL)
	_loop("grass", 0.10 * smoothstep(0.3, 8.0, absf(sim.vx)) * (1.0 - sim.wade), 0.6)
	_loop("wind", 0.045 + 0.12 * Look.storm, 0.55)
	_loop("rain", (0.26 if inside else 0.18) * Look.rain, 0.9 if inside else 1.0)
	if sim.gear != _gear:
		_gear = sim.gear
		shot("shift", 0.30, 0.72)


## Blows are over in one tick, so they are told tick by tick.
func tick(sim: CrawlerSim) -> void:
	if sim.knock > 0.7:
		shot("impact", 0.10 + 0.22 * minf(sim.knock, 3.0), 0.62, 0.25)
	if sim.felt > 7.0:                          # the whole weight comes down
		shot("impact", clampf(0.05 + 0.018 * sim.felt, 0.0, 0.5), clampf(0.62 - 0.006 * sim.felt, 0.40, 0.62), 0.3)
	if sim.clap > 0.15:
		shot("wood", clampf(0.10 + 0.22 * sim.clap, 0.0, 0.5), 0.80 + 0.35 * fposmod(sim.pos.z * 7.31, 1.0), 0.09)
	if sim.crack > 0.0:
		shot("crack", 0.35 + 3.5 * sim.crack, 1.5 - 4.0 * minf(sim.crack, 0.15), 0.1)
	if sim.splash > 1.6:
		shot("plunge", 0.10 + 0.14 * minf(sim.splash, 5.0), 1.0, 1.6)


func _exit_tree() -> void:
	for s in _loops.values() + _shots.values():
		s.stop()
