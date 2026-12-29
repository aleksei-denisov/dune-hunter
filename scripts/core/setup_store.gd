class_name SetupStore
extends RefCounted
## The player's setups: the current one is kept between runs, three more can be
## saved. Only values that differ from the factory ones are stored.

const SLOTS := ["Моя 1", "Моя 2", "Моя 3"]

var path := "user://setups.json"
var limits := {}              # key -> [min, max]
var factory := {}             # key -> value, everything that can be tuned
var presets := {}
var data := {"current": {}, "slots": {}}


func _init(p: BuggyParams, keys: Array, file := "user://setups.json", ranges := {}) -> void:
	limits = ranges
	path = file
	for k in keys:
		factory[k] = _copy(p.get(k))
	presets = JSON.parse_string(FileAccess.get_file_as_string("res://data/presets.json"))
	if FileAccess.file_exists(path):
		var read = JSON.parse_string(FileAccess.get_file_as_string(path))
		if read is Dictionary and read.get("current") is Dictionary and read.get("slots") is Dictionary:
			data = read


static func _copy(v):
	return v.duplicate() if v is Array else v


## Factory values, then the given ones. Unknown keys and wrong types are skipped,
## numbers are kept within the limits.
func apply(p: BuggyParams, setup: Dictionary) -> void:
	for k in factory:
		p.set(k, _copy(factory[k]))
	for k in setup:
		if not factory.has(k):
			continue
		var want = factory[k]
		var v = setup[k]
		if want is Array:
			if v is Array and v.size() >= 3 and v.size() <= 6 and v.all(func(x): return (x is float or x is int) and x > 0.1):
				p.set(k, v.duplicate())
		elif want is bool or want is String:
			if typeof(v) == typeof(want):
				p.set(k, v)
		elif v is float or v is int:
			p.set(k, clampf(v, limits[k][0], limits[k][1]) if limits.has(k) else float(v))


func changed(p: BuggyParams) -> Dictionary:
	var out := {}
	for k in factory:
		if p.get(k) != factory[k]:
			out[k] = _copy(p.get(k))
	return out


func load_current(p: BuggyParams) -> void:
	apply(p, data["current"])


func keep_current(p: BuggyParams) -> void:
	data["current"] = changed(p)
	_write()


func save_slot(slot: String, p: BuggyParams) -> void:
	data["slots"][slot] = changed(p)
	_write()


## A ready-made or own setup by name; null if the slot is empty.
func find(name: String):
	if presets.has(name):
		return presets[name]
	var s = data["slots"].get(name)
	return s if s is Dictionary else null


func _write() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "  "))
