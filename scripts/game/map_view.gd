class_name MapView
extends Control
## Draws a piece of the map: relief, roads, the track driven, the goal and the buggy.
## The navigator in the cabin and the big paper map are made from it.

var relief: Relief
var trip: Trip
var sim: BuggySim
var middle := Vector2.ZERO    # world m shown in the centre
var metres := 12.0            # m per pixel on the screen
var turn := 0.0               # rad, how far the map is turned
var ink := 1.0                # thickness of everything drawn on it


## What the player leaves on the map: the way driven and the goal set.
class Trip extends RefCounted:
	var way := PackedVector2Array()
	var goal := Vector2.INF
	var marks: Array[PackedVector2Array] = []      # drawn with the pencil, world m
	var metres := 0.0

	func note(at: Vector2) -> void:
		var d := INF if way.is_empty() else way[-1].distance_to(at)
		if d > 400.0 and d < INF:
			way.append(Vector2.INF)     # carried away, not driven
			way.append(at)
		elif d > 15.0:
			if d < INF:
				metres += d
			way.append(at)
		if way.size() > 6000:
			way = way.slice(2000)

	## The rubber takes away what lies within r metres. True = there was something.
	func rub(at: Vector2, r: float) -> bool:
		var found := false
		var left: Array[PackedVector2Array] = []
		for line in marks:
			var piece := PackedVector2Array()
			for p in line:
				if p.distance_to(at) < r:
					found = true
					if piece.size() > 1:
						left.append(piece)
					piece = PackedVector2Array()
				else:
					piece.append(p)
			if piece.size() > 1:
				left.append(piece)
		marks = left
		return found

	func has_goal() -> bool:
		return goal != Vector2.INF


func at_screen(w: Vector2) -> Vector2:
	return size * 0.5 + ((w - middle) / metres).rotated(turn)


func at_world(s: Vector2) -> Vector2:
	return middle + (s - size * 0.5).rotated(-turn) * metres


func land() -> void:
	var level := 0
	while level < Relief.METRES.size() - 1 and Relief.METRES[level + 1] <= metres * 1.15:
		level += 1
	draw_set_transform(size * 0.5, turn, Vector2.ONE)
	var reach := size.length() * 0.5 * metres if turn != 0.0 else 0.0
	var half := Vector2(reach, reach) if turn != 0.0 else size * 0.5 * metres
	# from coarse to fine: what is not painted yet lets the coarser one show
	for l in range(mini(level + 2, Relief.METRES.size() - 1), level - 1, -1):
		var side := Relief.METRES[l] * Relief.PX
		var a := ((middle - half) / side).floor()
		var b := ((middle + half) / side).floor()
		if (b.x - a.x) * (b.y - a.y) > 700:
			continue
		for z in range(int(a.y), int(b.y) + 1):
			for x in range(int(a.x), int(b.x) + 1):
				var corner := Vector2(x, z) * side
				var tex := relief.tile(Vector3i(l, x, z), (corner + Vector2(side, side) * 0.5).distance_to(middle) / side - (l - level) * 40.0)
				if tex:
					draw_texture_rect(tex, Rect2((corner - middle) / metres, Vector2(side, side) / metres).grow(0.35), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func net() -> void:
	var seen := Rect2(Vector2.ZERO, size).grow(60)
	for pass_ in 2:
		for r in relief.roads:
			var paved: bool = r[0] == RoadNet.ASPHALT
			var line := PackedVector2Array()
			var every := maxi(1, int(metres / 14.0))
			var pts: PackedVector2Array = r[1]
			var near := false
			for i in range(0, pts.size(), every):
				var p := at_screen(pts[i])
				line.append(p)
				near = near or seen.has_point(p)
			line.append(at_screen(pts[-1]))
			if not near or line.size() < 2:
				continue
			var w := clampf(26.0 / metres, 1.6, 5.0) * ink * (1.0 if paved else 0.75)
			if pass_ == 0:
				draw_polyline(line, Color(0.20, 0.13, 0.08, 0.75), w + 2.0 * ink, true)
			else:
				draw_polyline(line, Color("f4ead2") if paved else Color("c89a5e"), w, true)


func track(color: Color, width: float) -> void:
	var line := PackedVector2Array()
	var every := maxi(1, int(metres / 20.0))
	for i in trip.way.size():
		var p := trip.way[i]
		if p == Vector2.INF:
			if line.size() > 1:
				draw_polyline(line, color, width, true)
			line = PackedVector2Array()
		elif i % every == 0:
			line.append(at_screen(p))
	line.append(at_screen(here()))
	if line.size() > 1:
		draw_polyline(line, color, width, true)


func marks(color: Color, width: float) -> void:
	for m in trip.marks:
		var line := PackedVector2Array()
		for p in m:
			line.append(at_screen(p))
		if line.size() > 1:
			draw_polyline(line, color, width, true)


func here() -> Vector2:
	return Vector2(sim.world_x(), sim.world_z())


func arrow(r: float, color: Color) -> void:
	var c := at_screen(here())
	var f := Vector2(sin(sim.heading()), -cos(sim.heading())).rotated(turn) * r
	var s := Vector2(-f.y, f.x) * 0.62
	var shape := PackedVector2Array([c + f * 1.2, c - f * 0.9 + s, c - f * 0.45, c - f * 0.9 - s])
	draw_colored_polygon(shape, color)
	shape.append(shape[0])
	draw_polyline(shape, Color(0, 0, 0, 0.7), 1.6 * ink, true)
