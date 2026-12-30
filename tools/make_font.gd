extends SceneTree
## Makes the lettering of the game, assets/ui/pantograph.ttf and its bold: an alphabet of single
## strokes with round ends, the way an engraving machine cuts names into instrument panels.
##   godot --headless --path . --script res://tools/make_font.gd
## A stroke is a list of points; corners are rounded, "!" after a point keeps it sharp,
## "z" closes the stroke. Capitals are 14 high, small letters 10.

const UNIT := 50.0
const SIDE := 1.35            # space beside a letter

const SHAPES := {
	"А": ["0,0 4.2,14! 8.4,0", "1.4,4.4 7,4.4"], "Б": ["7.4,14 0,14! 0,0! 8,0 8,8 0,8"], "В": ["0,7.6 0,14! 7.2,14 7.2,7.6 0,7.6", "0,7.6 8,7.6 8,0 0,0! 0,7.6"],
	"Г": ["0,0 0,14! 6.8,14"], "Д": ["1.4,0 2.3,14! 7.4,14! 7.4,0", "-0.3,-2.6 -0.3,0! 9,0! 9,-2.6"], "Е": ["7.2,14 0,14! 0,0! 7.4,0", "0,7.3 6.4,7.3"],
	"Ё": ["7.2,14 0,14! 0,0! 7.4,0", "0,7.3 6.4,7.3", "2.2,17", "5.4,17"], "Ж": ["5,0 5,14", "0,14 5,7! 0,0", "10,14 5,7! 10,0"],
	"З": ["0,11.6 0,14 7.4,14 7.4,7.6 2.6,7.6", "2.6,7.6 8,7.6 8,0 0,0 0,2.6"], "И": ["0,14 0,0! 8,14! 8,0"], "Й": ["0,14 0,0! 8,14! 8,0", "2.2,17.8 2.2,16.3 5.8,16.3 5.8,17.8"],
	"К": ["0,0 0,14", "7.4,14 0.1,6.6", "2.7,9.2 8,0"], "Л": ["-0.4,0 1.5,0 2.1,14! 7.6,14! 7.6,0"], "М": ["0,0 0,14! 4.9,5! 9.8,14! 9.8,0"], "Н": ["0,0 0,14", "8,0 8,14", "0,7.3 8,7.3"],
	"О": ["0,0 8,0 8,14 0,14 z"], "П": ["0,0 0,14! 8,14! 8,0"], "Р": ["0,0 0,14! 7.8,14 7.8,6.2 0,6.2"], "С": ["7.8,10.8 7.8,14 0,14 0,0 7.8,0 7.8,3.2"], "Т": ["0,14 8.4,14", "4.2,14 4.2,0"],
	"У": ["0,14 4.1,4.6", "8.2,14 2.9,0 0.4,0"], "Ф": ["5,0 5,14", "0,3 10,3 10,11.6 0,11.6 z"], "Х": ["0,0 8,14", "0,14 8,0"], "Ц": ["0,14 0,0! 8.8,0! 8.8,-2.6", "7.4,14 7.4,0"],
	"Ч": ["0,14 0,6.4 7.4,6.4", "7.4,14 7.4,0"], "Ш": ["0,14 0,0! 10,0! 10,14", "5,0 5,14"], "Щ": ["0,14 0,0! 11.4,0! 11.4,-2.6", "5,0 5,14", "10,0 10,14"],
	"Ъ": ["-1.4,14 1.8,14! 1.8,0! 9,0 9,8 1.8,8"], "Ы": ["0,14 0,0! 6.2,0 6.2,8 0,8", "9.4,0 9.4,14"], "Ь": ["0,14 0,0! 7.8,0 7.8,8 0,8"], "Э": ["0,10.8 0,14 7.8,14 7.8,0 0,0 0,3.2", "2.6,7.2 7.8,7.2"],
	"Ю": ["0,0 0,14", "3.4,0 10.8,0 10.8,14 3.4,14 z", "0,7.2 3.4,7.2"], "Я": ["7.8,0 7.8,14! 0,14 0,6.4 7.8,6.4", "3.8,6.4 0,0"],
	"а": ["6.8,0 6.8,10! 0,10 0,0 6.8,0!"], "б": ["6.6,14.6 0,13.6 0,0 6.8,0 6.8,9.2 0,9.2"], "в": ["0,5.3 0,10! 6.2,10 6.2,5.3 0,5.3", "0,5.3 6.8,5.3 6.8,0 0,0! 0,5.3"], "г": ["0,0 0,10! 5.4,10"],
	"д": ["1.1,0 1.9,10! 6.3,10! 6.3,0", "-0.4,-2.4 -0.4,0! 7.7,0! 7.7,-2.4"], "е": ["0,5.1 6.8,5.1! 6.8,10 0,10 0,0 6.4,0"], "ё": ["0,5.1 6.8,5.1! 6.8,10 0,10 0,0 6.4,0", "1.9,13", "4.9,13"],
	"ж": ["4.2,0 4.2,10", "0,10 4.2,5! 0,0", "8.4,10 4.2,5! 8.4,0"], "з": ["0,8.2 0,10 6,10 6,5.4 2.2,5.4", "2.2,5.4 6.6,5.4 6.6,0 0,0 0,1.8"], "и": ["0,10 0,0! 6.8,10! 6.8,0"],
	"й": ["0,10 0,0! 6.8,10! 6.8,0", "1.7,14 1.7,12.5 5.1,12.5 5.1,14"], "к": ["0,0 0,10", "6,10 0.1,4.6", "2.2,6.5 6.6,0"], "л": ["-0.4,0 1.1,0 1.7,10! 6.4,10! 6.4,0"], "м": ["0,0 0,10! 4.2,3.6! 8.4,10! 8.4,0"],
	"н": ["0,0 0,10", "6.6,0 6.6,10", "0,5.1 6.6,5.1"], "о": ["0,0 6.8,0 6.8,10 0,10 z"], "п": ["0,0 0,10! 6.6,10! 6.6,0"], "р": ["0,-4 0,10! 6.8,10 6.8,0 0,0!"], "с": ["6.4,7.6 6.4,10 0,10 0,0 6.4,0 6.4,2.4"],
	"т": ["0,10 6.8,10", "3.4,10 3.4,0"], "у": ["0,10 0,0 6.6,0!", "6.6,10 6.6,-4 0.6,-4"], "ф": ["4.7,-4 4.7,14", "0,0 9.4,0 9.4,10 0,10 z"], "х": ["0,0 6.6,10", "0,10 6.6,0"], "ц": ["0,10 0,0! 7.5,0! 7.5,-2.4", "6.3,10 6.3,0"],
	"ч": ["0,10 0,4.5 6.2,4.5", "6.2,10 6.2,0"], "ш": ["0,10 0,0! 9,0! 9,10", "4.5,0 4.5,10"], "щ": ["0,10 0,0! 10.2,0! 10.2,-2.4", "4.5,0 4.5,10", "9,0 9,10"], "ъ": ["-1.2,10 1.4,10! 1.4,0! 7.4,0 7.4,5.6 1.4,5.6"],
	"ы": ["0,10 0,0! 5.3,0 5.3,5.6 0,5.6", "8.2,0 8.2,10"], "ь": ["0,10 0,0! 6.2,0 6.2,5.6 0,5.6"], "э": ["0,7.6 0,10 6.4,10 6.4,0 0,0 0,2.4", "2,5.1 6.4,5.1"], "ю": ["0,0 0,10", "3,0 9.4,0 9.4,10 3,10 z", "0,5 3,5"],
	"я": ["6.2,0 6.2,10! 0,10 0,4.6 6.2,4.6", "2.9,4.6 0,0"],
	"D": ["0,0 0,14! 8,14 8,0 0,0!"], "F": ["7.2,14 0,14! 0,0", "0,7.3 6.4,7.3"], "G": ["7.8,10.8 7.8,14 0,14 0,0 7.8,0 7.8,6.6! 4.6,6.6"], "I": ["0,0 0,14"], "J": ["6,14 6,0 0,0 0,3"], "L": ["0,14 0,0! 7,0"],
	"N": ["0,0 0,14! 8,0! 8,14"], "Q": ["0,0 8,0 8,14 0,14 z", "5,3.4 8.6,-1"], "R": ["0,0 0,14! 7.6,14 7.6,6.8 0,6.8", "3.8,6.8 8,0"], "S": ["7.6,11.4 7.6,14 0,14 0,7.4 7.8,7.4 7.8,0 0,0 0,2.6"], "U": ["0,14 0,0 8,0 8,14"],
	"V": ["0,14 4.2,0! 8.4,14"], "W": ["0,14 3,0! 6,11! 9,0! 12,14"], "Y": ["0,14 4,7! 8,14", "4,7 4,0"], "Z": ["0,14 8,14! 0,0! 8,0"],
	"b": ["0,14 0,0! 6.8,0 6.8,10 0,10!"], "d": ["6.8,14 6.8,0! 0,0 0,10 6.8,10!"], "f": ["4.6,14 1.6,14 1.6,0", "0,10 4.4,10"], "g": ["6.8,0 0,0 0,10 6.8,10! 6.8,-4 0.6,-4"], "h": ["0,0 0,14", "0,10 6.6,10 6.6,0"], "i": ["0,0 0,10", "0,13.4"],
	"j": ["2,10 2,-4 -0.4,-4", "2,13.4"], "k": ["0,0 0,14", "6,10 0.1,4.6", "2.2,6.5 6.6,0"], "l": ["0,14 0,0"], "m": ["0,0 0,10! 5,10 5,0", "4.6,10 10,10 10,0"], "n": ["0,0 0,10! 6.6,10 6.6,0"], "q": ["6.8,-4 6.8,10! 0,10 0,0 6.8,0"],
	"r": ["0,0 0,10", "0,6.5 0,10 4.6,10"], "s": ["6,8 6,10 0,10 0,5.2 6.2,5.2 6.2,0 0,0 0,2"], "t": ["1.6,13.4 1.6,0 4.8,0", "0,10 4.6,10"], "u": ["0,10 0,0 6.6,0!", "6.6,10 6.6,0"], "v": ["0,10 3.3,0! 6.6,10"], "w": ["0,10 2.4,0! 4.8,8! 7.2,0! 9.6,10"], "z": ["0,10 6.4,10! 0,0! 6.4,0"],
	".": ["0,0"], ",": ["0.6,0.2 0,-2.4"], ":": ["0,1", "0,8"], ";": ["0.6,1 0,-1.8", "0.6,8"], "-": ["0,5.6 4.6,5.6"], "–": ["0,5.6 7,5.6"], "—": ["0,5.6 11,5.6"], "+": ["0,6.6 7.4,6.6", "3.7,2.9 3.7,10.3"], "=": ["0,4.6 7.4,4.6", "0,8.6 7.4,8.6"],
	"/": ["0,-1.6 5.6,15"], "(": ["2.8,16 0,12.4 0,1.4 2.8,-2.2"], ")": ["0,16 2.8,12.4 2.8,1.4 0,-2.2"], "%": ["0,0 9.4,14", "0,8.6 4,8.6 4,14 0,14 z", "5.4,0 9.4,0 9.4,5.4 5.4,5.4 z"], "°": ["0,10.2 3.6,10.2 3.6,14 0,14 z"], "·": ["0,6"],
	"«": ["3,9.4 0,5.4! 3,1.4", "7,9.4 4,5.4! 7,1.4"], "»": ["0,9.4 3,5.4! 0,1.4", "4,9.4 7,5.4! 4,1.4"], "\"": ["0,14 0,10.6", "3,14 3,10.6"], "'": ["0,14 0,10.6"], "!": ["0,14 0,4.4", "0,0"], "?": ["0,11 0,14 7,14 7,7.6 3.4,7.6 3.4,4", "3.4,0"],
	"→": ["0,6 11,6", "7.4,9.8 11.2,6! 7.4,2.2"], "←": ["11.2,6 0.2,6", "3.8,9.8 0,6! 3.8,2.2"], "↑": ["3.8,0 3.8,13", "0,9.4 3.8,13.2! 7.6,9.4"], "↓": ["3.8,13 3.8,0", "0,3.6 3.8,-0.2! 7.6,3.6"], "×": ["0,2.6 6.6,9.2", "0,9.2 6.6,2.6"], "№": ["0,0 0,14! 7,0! 7,14", "9.4,6 13,6 13,11 9.4,11 z", "9.6,2.6 12.8,2.6"],
}
const FIGURES := {
	"0": ["0,0 7.4,0 7.4,14 0,14 z"], "1": ["1.2,10.8 4.6,14! 4.6,0"], "2": ["0,11 0,14 7.4,14 7.4,7.4 0,0! 7.4,0"], "3": ["0,14 7.2,14! 3,8.4! 7.4,8.4 7.4,0 0,0 0,2.8"], "4": ["5.8,0 5.8,14! 0,4! 7.8,4"],
	"5": ["6.9,14 0.7,14! 0.3,8.4! 7.4,8.4 7.4,0 0,0 0,2.6"], "6": ["6.4,14 0,14 0,0 7.4,0 7.4,8.2 0,8.2"], "7": ["0,14 7.4,14! 2.6,0"], "8": ["0.5,7.5 6.9,7.5 6.9,14 0.5,14 z", "0,0 7.4,0 7.4,7.5 0,7.5 z"], "9": ["1,0 7.4,0 7.4,14 0,14 0,5.8 7.4,5.8"],
}
const SAME := {"A": "А", "B": "В", "C": "С", "E": "Е", "H": "Н", "K": "К", "M": "М", "O": "О", "P": "Р", "T": "Т", "X": "Х", "a": "а", "c": "с", "e": "е", "o": "о", "p": "р", "x": "х", "y": "у"}
const PAIRS := {"Га": -1.6, "Го": -1.4, "Гр": -1.2, "Та": -1.6, "То": -1.6, "Тр": -1.4, "Те": -1.4, "Ту": -1.4, "Ра": -0.5, "Уд": -1.6, "Ус": -1.2, "го": -0.7, "га": -0.7, "то": -0.5, "та": -0.5, "от": -0.4, "ат": -0.3, "Ат": -0.8, "Г,": -2.0}


func _init() -> void:
	_make("res://assets/ui/pantograph.ttf", "Pantograph", 0.80)
	_make("res://assets/ui/pantograph_bold.ttf", "Pantograph Bold", 1.12)
	quit()


## Corners become arcs of radius 3.6, less where there is no room.
func _path(text: String) -> Array:
	var pts := PackedVector2Array()
	var sharp := []
	var closed := false
	for part in text.split(" ", false):
		if part == "z":
			closed = true
			continue
		sharp.append(part.ends_with("!"))
		var q := part.trim_suffix("!").split_floats(",")
		pts.append(Vector2(q[0], q[1]))
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		if n == 1 or sharp[i] or (not closed and (i == 0 or i == n - 1)):
			out.append(pts[i])
			continue
		var a := pts[posmod(i - 1, n)]
		var b := pts[(i + 1) % n]
		var end_a: bool = not closed and i == 1 or sharp[posmod(i - 1, n)]
		var end_b: bool = not closed and i == n - 2 or sharp[(i + 1) % n]
		var r := minf(3.6, minf(pts[i].distance_to(a) * (0.98 if end_a else 0.5), pts[i].distance_to(b) * (0.98 if end_b else 0.5)))
		var from := pts[i].move_toward(a, r)
		var to := pts[i].move_toward(b, r)
		for s in 9:
			var t := s / 8.0
			# rounder than a parabola: close to a quarter circle
			var c1 := from.lerp(pts[i], 0.5523)
			var c2 := to.lerp(pts[i], 0.5523)
			out.append(from.bezier_interpolate(c1, c2, to, t))
	return [out, closed]


## The stroke with its round ends as one or more outlines, holes run the other way.
func _outline(strokes: Array, r: float) -> Array:
	var all: Array[PackedVector2Array] = []
	for s in strokes:
		var p := _path(s)
		var line: PackedVector2Array = p[0]
		for i in line.size():
			line[i] *= 100.0
		if line.size() == 1:
			var dot := PackedVector2Array()
			for i in 24:
				dot.append(line[0] + Vector2.from_angle(TAU * i / 24) * r * 128.0)
			all.append(dot)
			continue
		if p[1]:
			all.append_array(Geometry2D.offset_polyline(PackedVector2Array(Array(line) + [line[0]]), r * 100.0, Geometry2D.JOIN_ROUND, Geometry2D.END_JOINED))
		else:
			all.append_array(Geometry2D.offset_polyline(line, r * 100.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
	return all


func _glyph(strokes: Array, r: float, figure: bool) -> Dictionary:
	var shapes := _outline(strokes, r)
	var lo := INF
	var hi := -INF
	for s in shapes:
		for p in s:
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
	var shift := SIDE * 100.0 - lo
	var wide := hi - lo + 2.0 * SIDE * 100.0
	if figure:                 # all figures are as wide, so numbers do not dance
		wide = (7.8 + 2.0 * r + 2.0 * SIDE) * 100.0
		shift = (SIDE + r) * 100.0
	var out := []
	for s in shapes:
		var c := []
		for p in s:
			var q := Vector2i(roundi((p.x + shift) * UNIT / 100.0), roundi(p.y * UNIT / 100.0))
			if c.is_empty() or c[-1] != q:
				c.append(q)
		if c.size() > 1 and c[0] == c[-1]:
			c.pop_back()
		c.reverse()            # outlines run clockwise in TrueType
		if c.size() > 2:
			out.append(c)
	return {"shapes": out, "wide": roundi(wide * UNIT / 100.0)}


# --- the file ---------------------------------------------------------------------

class Bytes extends RefCounted:
	var b := StreamPeerBuffer.new()
	func _init() -> void:
		b.big_endian = true
	func u16(v: int) -> Bytes:
		b.put_u16(v & 0xffff)
		return self
	func u32(v: int) -> Bytes:
		b.put_u32(v)
		return self
	func all(list: Array) -> Bytes:
		for v in list:
			u16(v)
		return self
	func done() -> PackedByteArray:
		var d := b.data_array
		while d.size() % 4 != 0:
			d.append(0)
		return d


func _make(path: String, name_: String, r: float) -> void:
	var codes := []
	var shapes := {}
	for k in SHAPES:
		shapes[k.unicode_at(0)] = _glyph(SHAPES[k], r, false)
	for k in FIGURES:
		shapes[k.unicode_at(0)] = _glyph(FIGURES[k], r, true)
	for k in SAME:
		shapes[k.unicode_at(0)] = shapes[SAME[k].unicode_at(0)]
	shapes[32] = {"shapes": [], "wide": 260}
	shapes[160] = shapes[32]
	codes = shapes.keys()
	codes.sort()
	var glyphs := [{"shapes": [], "wide": 400}]
	for c in codes:
		glyphs.append(shapes[c])
	var glyf := StreamPeerBuffer.new()
	glyf.big_endian = true
	var loca := Bytes.new()
	var hmtx := Bytes.new()
	var most := [0, 0]
	var box := [0, 0, 0, 0]
	for g in glyphs:
		loca.u32(glyf.get_position())
		var x0 := 0
		if not g.shapes.is_empty():
			var ends := []
			var pts := []
			for s in g.shapes:
				pts.append_array(s)
				ends.append(pts.size() - 1)
			var xs := pts.map(func(p): return p.x)
			var ys := pts.map(func(p): return p.y)
			x0 = xs.min()
			box = [mini(box[0], x0), mini(box[1], ys.min()), maxi(box[2], xs.max()), maxi(box[3], ys.max())]
			most = [maxi(most[0], pts.size()), maxi(most[1], ends.size())]
			for v in [ends.size(), x0, ys.min(), xs.max(), ys.max()] + ends + [0]:
				glyf.put_u16(int(v) & 0xffff)
			for i in pts.size():
				glyf.put_u8(0x41 if i == 0 else 1)      # on the curve; the parts of a letter overlap
			var last := 0
			for p in pts:
				glyf.put_u16((p.x - last) & 0xffff)
				last = p.x
			last = 0
			for p in pts:
				glyf.put_u16((p.y - last) & 0xffff)
				last = p.y
			while glyf.get_position() % 4 != 0:
				glyf.put_u8(0)
		hmtx.u16(g.wide).u16(x0)
	loca.u32(glyf.get_position())
	var n := glyphs.size()
	# characters to glyphs: one segment each keeps it simple
	var seg := codes.size() + 1
	var cmap := Bytes.new()
	cmap.all([0, 1, 3, 1]).u32(12)
	var pow_ := 1
	var log_ := 0
	while pow_ * 2 <= seg:
		pow_ *= 2
		log_ += 1
	cmap.all([4, 16 + 8 * seg, 0, seg * 2, pow_ * 2, log_, seg * 2 - pow_ * 2])
	cmap.all(codes + [0xffff]).u16(0).all(codes + [0xffff])
	for i in codes.size():
		cmap.u16(i + 1 - codes[i])
	cmap.u16(1)
	for i in seg:
		cmap.u16(0)
	var pairs := []
	for k in PAIRS:
		pairs.append([codes.find(k.unicode_at(0)) + 1, codes.find(k.unicode_at(1)) + 1, roundi(PAIRS[k] * UNIT)])
	pairs.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var kern := Bytes.new()
	pow_ = 1
	log_ = 0
	while pow_ * 2 <= pairs.size():
		pow_ *= 2
		log_ += 1
	kern.all([0, 1, 0, 14 + 6 * pairs.size(), 1, pairs.size(), pow_ * 6, log_, (pairs.size() - pow_) * 6])
	for p in pairs:
		kern.all(p)
	var head := Bytes.new()
	head.u32(0x10000).u32(0x10000).u32(0).u32(0x5F0F3CF5).all([3, 1000]).u32(0).u32(0).u32(0).u32(0).all(box + [0, 8, 2, 1, 0])
	var hhea := Bytes.new()
	hhea.u32(0x10000).all([930, -270, 0, 800, 0, 0, box[2], 1, 0, 0, 0, 0, 0, 0, 0, n])
	var maxp := Bytes.new()
	maxp.u32(0x10000).all([n, most[0], most[1], 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0])
	var os2 := Bytes.new()
	os2.all([4, 500, 700 if r > 0.9 else 400, 5, 0, 650, 700, 0, 140, 650, 700, 0, 480, 60, 260, 0, 0, 0, 0, 0, 0]).u32(0x201).u32(0).u32(0).u32(0).u32(0x44554e45).all([0x40, 32, 0xfb01, 930, -270, 0, 930, 270]).u32(5).u32(0).all([500, 700, 0, 32, 1])
	var words := [[1, name_], [2, "Regular"], [3, name_ + " 1"], [4, name_], [5, "Version 1.0"], [6, name_.replace(" ", "")]]
	var text := PackedByteArray()
	var table := Bytes.new()
	table.all([0, words.size(), 6 + 12 * words.size()])
	for w in words:
		var raw := PackedByteArray()
		for ch in w[1]:
			raw.append_array([0, ch.unicode_at(0)])
		table.all([3, 1, 0x409, w[0], raw.size(), text.size()])
		text.append_array(raw)
	table.b.put_data(text)
	var post := Bytes.new()
	post.u32(0x30000).u32(0).all([-100, 50]).u32(0).u32(0).u32(0).u32(0).u32(0)
	var parts := {"OS/2": os2.done(), "cmap": cmap.done(), "glyf": glyf.data_array, "head": head.done(), "hhea": hhea.done(), "hmtx": hmtx.done(), "kern": kern.done(), "loca": loca.done(), "maxp": maxp.done(), "name": table.done(), "post": post.done()}
	var file := Bytes.new()
	file.u32(0x10000).all([parts.size(), 128, 3, parts.size() * 16 - 128])
	var at := 12 + 16 * parts.size()
	for k in parts:
		file.b.put_data(k.to_ascii_buffer())
		var sum := 0
		for i in range(0, parts[k].size(), 4):
			sum = (sum + (parts[k][i] << 24) + (parts[k][i + 1] << 16) + (parts[k][i + 2] << 8) + parts[k][i + 3]) & 0xffffffff
		file.u32(sum).u32(at).u32(parts[k].size())
		at += parts[k].size()
	for k in parts:
		file.b.put_data(parts[k])
	FileAccess.open(path, FileAccess.WRITE).store_buffer(file.b.data_array)
	print(path, "  ", n, " glyphs, ", file.b.data_array.size() / 1024, " kB")
