class_name Prints
extends Node
## The tracks as a relief of the ground: two pictures seen from above, one fine with every lug of
## the tread around the buggy, one coarse for the tracks further back. sand.gdshader bends its
## normals and colours by them, so tracks lie in the ground and cross each other as real ones do.
## World and picture repeat, as in Trample: what comes into range is wiped.
##   red = height (0.5 = untouched), green = how firmly pressed, blue = rubber

const DEEP := 0.06            # m, red 0 and 1
const NEAR := 32.0            # m the fine picture covers
const FAR := 128.0
const NONE := Color(0.5, 0.0, 0.0)
const EDGE := 1.6             # of half the tyre's width: so far the soil is pushed up
const WIDTH := [0.115, 0.185]     # m, half a tyre in front and behind


class Sheet extends SubViewport:
	var span := 32.0
	var paper := Node2D.new()
	var strips := []          # [four points in m, four colours, uvs]
	var wipes: Array[Rect2] = []
	var cx := INF
	var cz := INF

	func _init(metres: float, pixels: int, grain: Texture2D) -> void:
		span = metres
		size = Vector2i(pixels, pixels)
		disable_3d = true
		render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(paper)
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/game/print.gdshader")
		m.set_shader_parameter("grain", grain)
		m.set_shader_parameter("lugs", float(metres < 64.0))
		paper.material = m
		paper.draw.connect(_paint)

	## Lines of metres that come into range. True if everything had to go.
	func move(x: float, z: float) -> bool:
		x = floorf(x)
		z = floorf(z)
		if x == cx and z == cz:
			return false
		var half := span * 0.5
		var px := size.x / span
		var all := cx == INF or absf(x - cx) >= half or absf(z - cz) >= half
		if all:
			wipes = [Rect2(0, 0, size.x, size.y)]
			strips.clear()
		else:
			for k in int(absf(x - cx)):
				wipes.append(Rect2(fposmod(cx + half + k if x > cx else cx - half - 1.0 - k, span) * px, 0, px, size.y))
			for k in int(absf(z - cz)):
				wipes.append(Rect2(0, fposmod(cz + half + k if z > cz else cz - half - 1.0 - k, span) * px, size.x, px))
		cx = x
		cz = z
		return all

	func show_it() -> void:
		if strips.is_empty() and wipes.is_empty():
			return
		paper.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_ONCE

	func _paint() -> void:
		var plain := PackedVector2Array([Vector2(9, 0), Vector2(9, 0), Vector2(9, 0), Vector2(9, 0)])      # uv.x 9: only wipe
		for r in wipes:
			var c := PackedColorArray([NONE, NONE, NONE, NONE])
			paper.draw_polygon(PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]), c, plain)
		wipes.clear()
		var px := size.x / span
		for s in strips:
			var p: PackedVector2Array = s[0]
			var base := Vector2(floorf(p[0].x / span), floorf(p[0].y / span)) * span
			for ox in [-span, 0.0, span]:
				for oz in [-span, 0.0, span]:
					var q := PackedVector2Array()
					var box := Rect2((p[0] - base + Vector2(ox, oz)) * px, Vector2.ZERO)
					for v in p:
						q.append((v - base + Vector2(ox, oz)) * px)
						box = box.expand(q[-1])
					if box.intersects(Rect2(0, 0, size.x, size.y)):
						# two triangles: a sharp turn may fold the strip
						paper.draw_primitive(PackedVector2Array([q[0], q[1], q[2]]), PackedColorArray([s[1][0], s[1][1], s[1][2]]), PackedVector2Array([s[2][0], s[2][1], s[2][2]]))
						paper.draw_primitive(PackedVector2Array([q[0], q[2], q[3]]), PackedColorArray([s[1][0], s[1][2], s[1][3]]), PackedVector2Array([s[2][0], s[2][2], s[2][3]]))
		strips.clear()


var sim: BuggySim
var near: Sheet
var far: Sheet
var _last := [null, null, null, null]      # per wheel: {at, left, right, mark, run}
var _wait := 0.0
var _still := PackedFloat64Array([0, 0, 0, 0])


func _init(car: BuggySim, grain: Texture2D) -> void:
	sim = car
	near = Sheet.new(NEAR, 2048, grain)
	far = Sheet.new(FAR, 2048, grain)
	add_child(near)
	add_child(far)


## Every frame, with what the ground needs to know.
func update(dt: float, ground: ShaderMaterial) -> void:
	var x := sim.world_x()
	var z := sim.world_z()
	near.move(x, z)
	if far.move(x, z):
		_last = [null, null, null, null]
	for i in 4:
		_wheel(i, dt)
	near.show_it()
	_wait += dt
	if _wait > 0.12:
		_wait = 0.0
		far.show_it()
	ground.set_shader_parameter("prints_origin", Vector2(fposmod(sim.origin_x, FAR), fposmod(sim.origin_z, FAR)))
	ground.set_shader_parameter("prints_middle", Vector2(near.cx - sim.origin_x + 0.5, near.cz - sim.origin_z + 0.5))


## r = depth, g = how sharp the tread stays (0 = the track fades out), b = rubber, a = how much the tyre slides.
func _mark(i: int) -> Color:
	var s := sim.surfaces[i]
	var loose := clampf((s.roll - 0.4) / 0.5, 0.0, 1.0)
	var beta := absf(sin(sim.alpha[i]))
	var slide := clampf(absf(sim.slip_speed[i]) / 6.0 + beta * sim.speed() / 8.0 - 0.12, 0.0, 1.0)
	var load_ := clampf(sim.fz[i] / 3500.0, 0.5, 1.8)
	var deep := (0.010 + 0.85 * sim.sink[i]) * loose * sqrt(load_) * (1.0 + 0.9 * slide)
	deep += 0.012 * s.sticky(sim.ground.wet)
	deep = maxf(deep, 0.0045 * minf(s.dust, 1.0) * (1.0 - sim.ground.wet))       # on hard clay only the dust is marked
	var crisp := lerpf(1.0, 0.72, sim.soft[i]) * (1.0 if s.snow < 0.5 else 0.9)
	return Color(clampf(deep / DEEP, 0.0, 1.0), crisp, (1.0 - loose) * smoothstep(0.15, 0.8, slide), slide)


func _wheel(i: int, dt: float) -> void:
	var was = _last[i]
	if not sim.grounded(i):
		if was != null and was.run > 0.0:       # it lifts off: the track runs out
			var none: Color = was.mark
			none.g = 0.0
			_strip(was, _step(i, was.at + was.way * 0.16, was.way, none, was.run + 0.16))
		_last[i] = null
		return
	var hub := sim.pos + sim.basis * sim.hub_local(i)
	var here := Vector2(sim.origin_x + hub.x, sim.origin_z + hub.z)
	var ahead := sim.basis * Vector3(0, 0, -1).rotated(Vector3.UP, -sim.rack if i < 2 else 0.0)
	var head := Vector2(ahead.x, ahead.z).normalized()
	var mark := _mark(i)
	if was == null or here.distance_to(was.at) > 4.0:
		var none := Color(mark.r, 0.0, mark.b, mark.a)
		_last[i] = _step(i, here, head, none, 0.0)
		return
	var way: Vector2 = here - was.at
	var long := way.length()
	if long < 0.09:
		# spinning on the spot it digs itself a hole
		_still[i] += dt
		if _still[i] > 0.15 and absf(sim.slip_speed[i]) > 1.5 and mark.r > 0.05:
			_still[i] = 0.0
			var none := mark
			none.g = 0.0
			_strip(_step(i, here - head * 0.30, head, none, was.run), _step(i, here, head, mark, was.run + 0.30))
			_strip(_step(i, here, head, mark, was.run + 0.30), _step(i, here + head * 0.30, head, none, was.run + 0.60))
		return
	_still[i] = 0.0
	way /= long
	if was.run > 0.0 and way.dot(was.way) < 0.0:       # it turns back: a new track begins in the old one
		var none: Color = was.mark
		none.g = 0.0
		was = _step(i, was.at, way, none, 0.0, head)
	# the edge between two pieces lies half way between their directions
	var bend: Vector2 = way if was.run <= 0.0 else (was.way + way)
	var now := _step(i, here, way if bend.length() < 0.6 else bend.normalized(), mark, was.run + long, head)
	now.way = way
	_strip(was, now)
	_last[i] = now


func _step(i: int, at: Vector2, way: Vector2, mark: Color, run: float, head := Vector2.ZERO) -> Dictionary:
	var half: float = WIDTH[0 if i < 2 else 1]
	if head != Vector2.ZERO:         # sliding sideways it sweeps with the length of its patch
		half = half * absf(way.dot(head)) + 0.13 * absf(way.cross(head))
	var side := Vector2(-way.y, way.x) * half * EDGE
	return {"at": at, "left": at - side, "right": at + side, "mark": mark, "run": run, "way": way}


func _strip(a: Dictionary, b: Dictionary) -> void:
	# along the track in metres; the pattern of the lugs repeats, so it may start again
	var v := fposmod(a.run, 8.4)
	var w: float = v + b.run - a.run
	var s := [PackedVector2Array([a.left, a.right, b.right, b.left]), PackedColorArray([a.mark, a.mark, b.mark, b.mark]),
			PackedVector2Array([Vector2(-EDGE, v), Vector2(EDGE, v), Vector2(EDGE, w), Vector2(-EDGE, w)])]
	near.strips.append(s)
	far.strips.append(s)
