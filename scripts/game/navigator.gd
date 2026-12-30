class_name Navigator
extends SubViewport
## The screen of the navigator: heading up, zooming out with speed. The picture is used on
## the device in the cabin and, round, in the corner of the outside cameras.

const SIZE := Vector2i(480, 360)

var face: Face
var _wait := 0.0


class Face extends MapView:
	var country := ""
	var amber := Color("ffb347")

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("2a2620"))
		land()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.09, 0.16))
		net()
		track(Color(1.0, 0.45, 0.15, 0.75), 3.0)
		var font := ThemeDB.fallback_font
		if trip.has_goal():
			var g := at_screen(trip.goal)
			draw_dashed_line(at_screen(here()), g, Color(0.55, 0.9, 1.0, 0.9), 3.0, 10.0)
			var edge := g.clamp(Vector2(18, 18), size - Vector2(18, 60))
			draw_circle(edge, 9, Color("8fe3ff"))
			draw_circle(edge, 4, Color("103040"))
		arrow(24.0, Color("ff3a1f"))
		# where north is, along the edge
		var n := Vector2(0, -1).rotated(turn)
		var at := size * 0.5 + Vector2(n.x * (size.x * 0.5 - 20), n.y * (size.y * 0.5 - 20))
		at.y = minf(at.y, size.y - 78)
		draw_circle(at, 15, Color(0, 0, 0, 0.6))
		draw_string(font, at + Vector2(-15, 8), "С", HORIZONTAL_ALIGNMENT_CENTER, 30, 22, Color.WHITE)
		# the line below: where, how far
		draw_rect(Rect2(0, size.y - 56, size.x, 56), Color(0.03, 0.035, 0.04, 0.88))
		draw_string(font, Vector2(14, size.y - 17), country, HORIZONTAL_ALIGNMENT_LEFT, size.x - 210, 29, Color("f2ead8"))
		var far := "%.1f км" % (trip.metres / 1000.0)
		if trip.has_goal():
			far = "до цели %.1f" % (here().distance_to(trip.goal) / 1000.0)
		draw_string(font, Vector2(size.x - 224, size.y - 17), far, HORIZONTAL_ALIGNMENT_RIGHT, 210, 29, Color("8fe3ff") if trip.has_goal() else amber)


func _init(relief: Relief, trip: MapView.Trip, car: BuggySim) -> void:
	size = SIZE
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	face = Face.new()
	face.size = Vector2(SIZE)
	face.relief = relief
	face.trip = trip
	face.sim = car
	face.metres = 5.0
	face.ink = 1.5
	add_child(face)


## 15 pictures a second are plenty.
func live(dt: float) -> void:
	var car := face.sim
	face.metres = lerpf(face.metres, lerpf(4.0, 9.0, smoothstep(6.0, 34.0, car.speed())), 1.0 - exp(-dt * 0.8))
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 1.0 / 15.0
	face.turn = -car.heading()
	var ahead := Vector2(sin(car.heading()), -cos(car.heading()))
	face.middle = face.here() + ahead * face.metres * 60.0
	face.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
