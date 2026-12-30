extends SceneTree
## Works out the noises of the carrier and writes them into assets/audio. Loops close on
## themselves: everything in them is made of whole periods or folded over the seam.
##   godot --headless --path . --script res://tools/bake_crawler_sounds.gd

const RATE := 22050
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 12
	_save("track", _track(), true)
	_save("squelch", _squelch(), true)
	_save("water", _water(), true)
	_save("winch", _winch(), true)
	_save("crack", _crack(), false)
	_save("plunge", _plunge(), false)
	_save("wood", _wood(), false)
	quit()


func _save(name_: String, d: PackedFloat32Array, loop: bool) -> void:
	var top := 0.0
	for v in d:
		top = maxf(top, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(d.size() * 2)
	for i in d.size():
		bytes.encode_s16(i * 2, int(d[i] / top * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = d.size()
	w.save_to_wav("res://assets/audio/%s.wav" % name_)


func _empty(seconds: float) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(int(seconds * RATE))
	return d


## A ring of struck iron, folded over the end of the loop.
func _strike(d: PackedFloat32Array, at: float, tones: Array, fall: float, loud: float, noise := 0.4) -> void:
	var from := int(at * RATE)
	var n := int(fall * 7.0 * RATE)
	for i in n:
		var t := float(i) / RATE
		var v := rng.randf_range(-1, 1) * noise * exp(-t / (fall * 0.18))
		for k in tones.size():
			v += sin(TAU * tones[k] * t) * exp(-t / (fall / (1.0 + k * 0.4))) / (1.0 + k * 0.5)
		d[(from + i) % d.size()] += v * loud


## Links falling on the sprocket and the wheels: 16 a turn, never quite alike.
func _track() -> PackedFloat32Array:
	var d := _empty(1.92)
	for i in 32:
		var f := rng.randf_range(0.92, 1.08)
		_strike(d, i * 0.06 + rng.randf() * 0.006, [410.0 * f, 1130.0 * f, 1870.0 * f, 2930.0 * f], rng.randf_range(0.012, 0.028), rng.randf_range(0.35, 1.0), 0.9)
		if rng.randf() < 0.5:
			_strike(d, i * 0.06 + 0.03, [190.0 * f, 640.0 * f], 0.03, rng.randf_range(0.2, 0.5), 0.5)
	return d


## Filtered noise that closes on itself: passed over the loop twice.
func _hiss(d: PackedFloat32Array, low: float, high: float, shape: Callable) -> void:
	var raw := PackedFloat32Array()
	raw.resize(d.size())
	for i in raw.size():
		raw[i] = rng.randf_range(-1, 1)
	var a := 0.0
	var b := 0.0
	var ka := 1.0 - exp(-TAU * high / RATE)
	var kb := 1.0 - exp(-TAU * low / RATE)
	for turn in 2:
		for i in raw.size():
			a += (raw[i] - a) * ka
			b += (a - b) * kb
			if turn == 1:
				d[i] += (a - b) * shape.call(float(i) / RATE)


## Mud being pulled and pressed: sucking bubbles that rise in pitch, and a wet hiss.
func _squelch() -> PackedFloat32Array:
	var d := _empty(3.0)
	for k in 46:
		var from := int(rng.randf() * d.size())
		var long := rng.randf_range(0.05, 0.22)
		var f0 := rng.randf_range(70.0, 260.0)
		var f1 := f0 * rng.randf_range(1.3, 2.8)
		var loud := rng.randf_range(0.2, 1.0)
		var turn := 0.0
		for i in int(long * RATE):
			var u := float(i) / (long * RATE)
			turn += TAU * lerpf(f0, f1, u * u) / RATE
			d[(from + i) % d.size()] += (sin(turn) + 0.4 * sin(turn * 2.1) * rng.randf_range(0.6, 1.0)) * pow(sin(PI * u), 1.5) * loud * 0.6
	_hiss(d, 150.0, 1400.0, func(t: float) -> float: return 1.3 * (0.55 + 0.45 * sin(TAU * t * 2.0 / 3.0 * 4.0) * sin(TAU * t / 3.0 * 5.0)))
	return d


func _water() -> PackedFloat32Array:
	var d := _empty(3.0)
	_hiss(d, 250.0, 2600.0, func(t: float) -> float: return 0.7 + 0.3 * sin(TAU * t / 3.0 * 4.0) * sin(TAU * t / 3.0 * 3.0))
	for k in 90:
		var from := int(rng.randf() * d.size())
		var f := rng.randf_range(350.0, 1500.0)
		var long := rng.randf_range(0.012, 0.05)
		var loud := rng.randf_range(0.05, 0.30)
		for i in int(long * RATE):
			var t := float(i) / RATE
			d[(from + i) % d.size()] += sin(TAU * f * t * (1.0 + t * 6.0)) * exp(-t * 4.0 / long) * loud
	return d


func _winch() -> PackedFloat32Array:
	var d := _empty(1.0)
	for i in d.size():
		var t := float(i) / RATE
		d[i] = (0.5 * sin(TAU * 96.0 * t) + 0.35 * sin(TAU * 384.0 * t + 0.6 * sin(TAU * 12.0 * t)) + 0.22 * sin(TAU * 770.0 * t)) * (0.85 + 0.15 * sin(TAU * 12.0 * t))
	for i in 12:
		_strike(d, i / 12.0, [900.0, 2100.0], 0.006, 0.35, 0.8)
	return d


func _crack() -> PackedFloat32Array:
	var d := _empty(1.6)
	var at := 0.0
	for i in 26:
		var loud := 1.0 if i == 0 else rng.randf_range(0.1, 0.7) * exp(-at * 2.0)
		var from := int(at * RATE)
		var f := rng.randf_range(300.0, 1500.0)
		for k in int(0.05 * RATE):
			if from + k < d.size():
				var t := float(k) / RATE
				d[from + k] += (rng.randf_range(-1, 1) * exp(-t * 160.0) + 0.5 * sin(TAU * f * t) * exp(-t * 90.0)) * loud
		at += rng.randf_range(0.008, 0.06) * (1.0 + at * 2.0)
	for i in d.size():                       # and it falls into the branches
		var t := float(i) / RATE
		d[i] += rng.randf_range(-1, 1) * 0.12 * smoothstep(0.35, 0.9, t) * smoothstep(1.6, 1.0, t)
	return d


## A heavy thing set down on a wet trunk: a dull knock, and the bark gives way.
func _wood() -> PackedFloat32Array:
	var d := _empty(0.45)
	var a := 0.0
	for i in d.size():
		var t := float(i) / RATE
		a += (rng.randf_range(-1, 1) - a) * 0.22
		d[i] = sin(TAU * 88.0 * t) * exp(-t * 17.0) + 0.55 * sin(TAU * 197.0 * t) * exp(-t * 34.0) + 0.25 * sin(TAU * 410.0 * t) * exp(-t * 60.0) + a * 0.7 * exp(-t * 40.0)
	for n in 7:
		var from := int(rng.randf_range(0.02, 0.22) * RATE)
		for k in int(0.02 * RATE):
			d[from + k] += rng.randf_range(-1, 1) * exp(-float(k) / RATE * 260.0) * rng.randf_range(0.05, 0.22)
	return d


func _plunge() -> PackedFloat32Array:
	var d := _empty(1.3)
	var a := 0.0
	var b := 0.0
	for i in d.size():
		var t := float(i) / RATE
		var k := lerpf(0.35, 0.06, minf(t * 1.6, 1.0))
		a += (rng.randf_range(-1, 1) - a) * k
		b += (a - b) * 0.02
		d[i] = (a - b) * smoothstep(0.0, 0.04, t) * exp(-t * 3.4) + 0.35 * sin(TAU * 62.0 * t * (1.0 - 0.25 * t)) * exp(-t * 9.0)
	return d
