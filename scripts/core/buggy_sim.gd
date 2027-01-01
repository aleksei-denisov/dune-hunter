class_name BuggySim
extends RefCounted
## Off-road vehicle in 3D: a rigid body on four independently sprung wheels.
##
## Grown out of pixel-racing's CarSim4 (four-wheel "REAL" model): the engine,
## auto clutch, gearbox, differentials, wheel spin and the combined-slip tyre
## work the same way. That model was flat and derived wheel loads from
## accelerations; here loads come out of the suspension by themselves:
##
##   * the body has 6 degrees of freedom, each wheel hub one more (its travel)
##   * tyre = vertical spring and damper against the ground plane under it
##   * suspension = spring, bump / rebound damper with position-sensitive
##     bypass, bump stop, droop limit, anti-roll bar
##   * drive and brake torque react on the body: gas in the air lifts the
##     nose, brakes drop it
##   * sand: rolling resistance and grip depend on softness; a spinning wheel
##     digs itself in, moving on gets it out
##   * the centre of gravity moves: driver, fuel and engine give under load,
##     wheels hang down in the air
##   * the frame collides with the ground at a set of points (rollovers)
##
## Units: metres, seconds, newtons, radians. Godot axes: x right, y up, -z
## forward. Steering, yaw_rate and vy are positive to the RIGHT, as in CarSim.
## No scene tree, so it runs in headless tests.
##
## World position = origin + pos. The origin is kept in double precision and is
## moved along with rebase(), so there is no loss of accuracy far from the start.

const G := 9.81
const AIR_DENSITY := 1.2
const SUBSTEPS := 4           # 480 Hz at 120 Hz ticks
const V_MIN := 1.0            # m/s, regularises slip near standstill
const DIG_MAX := 0.16         # m a spinning wheel can dig itself in
# Loose ground and rock hold only so much, however good the tyre: grip above these
# values counts by a small part. Sideways it ends earlier: lugs bite along the wheel,
# across it the ground shears off, so the buggy slides before it trips over its wheels.
const GRIP_FULL := 1.0
const SIDE_FULL := 0.85
const GRIP_REST := 0.25
const LOAD_FULL := 3.0        # times its load at rest: more weight on a wheel brings no more grip
const TYRE_MAX := 60000.0     # N, the hardest hit a wheel passes on, then the rim gives
const NEVER_BELOW := 0.12     # m of the centre of gravity above the ground
const FRAME_MAX := 230000.0   # N on one point of the frame
# A shock absorber lets a fast blow through: up to VALVE its force grows with the speed, then
# valves open and it grows by a part, above BLOWN it does not grow at all. Without them a stone
# hit at speed goes straight through the strut and throws the whole buggy.
const VALVE := 0.9            # m/s
const BLOWN := 4.0
const VALVE_BUMP := 0.45
const VALVE_REBOUND := 0.85
const REBOUND_DEEP := 1.5     # times harder with the suspension pressed in
const GROUND_KEEPS := 0.8     # of a blow that presses tyre and ground together hard
const AIR_CALM := 0.7         # 1/s a tumble dies down in flight: air on cage and wheels, a bit more than for real
const STOP_BACK := 0.25       # what the bump stops and a flattened tyre give back of what they took
const TYRE_FLAT := 0.15         # m a tyre can be pressed in, then the rim stands on the ground
const FRAME_DEEP := 0.06       # m the frame digs into sand, then the ground does not give any more
const SINK_SOFT := 0.05       # m a wheel sinks in the softest sand by its load
const RIM := 0.58             # of the radius, what is left without the tyre
const HUB := 0.15             # m, the brake disc a corner stands on without its wheel
const STUB := 0.30            # kg m^2 of the half of a broken shaft that still turns with the gearbox

var p: BuggyParams
var ground: Ground

# --- body state ---
var origin_x := 0.0           # double precision
var origin_z := 0.0
var pos := Vector3.ZERO       # centre of gravity
var rot := Quaternion.IDENTITY
var vel := Vector3.ZERO       # world
var ang := Vector3.ZERO       # angular velocity in the body frame
var basis := Basis.IDENTITY   # from rot
var loose := Vector3.ZERO     # m the loose masses have moved, body frame
var loose_vel := Vector3.ZERO
var cg_shift := Vector3.ZERO  # m, true centre of gravity from the one at rest, body frame

# --- wheels: 0 FL, 1 FR, 2 RL, 3 RR ---
var omega := PackedFloat64Array([0, 0, 0, 0])     # rad/s
var ext := PackedFloat64Array([0, 0, 0, 0])       # suspension extension, 0 = full bump
var hub_vel := PackedFloat64Array([0, 0, 0, 0])   # hub velocity along the body's up axis
var dig := PackedFloat64Array([0, 0, 0, 0])       # m dug in
var sink := PackedFloat64Array([0, 0, 0, 0])      # m below the surface, dig included
var fz := PackedFloat64Array([0, 0, 0, 0])        # N, tyre load
var kappa := PackedFloat64Array([0, 0, 0, 0])     # slip ratio
var alpha := PackedFloat64Array([0, 0, 0, 0])     # slip angle
var fx_w := PackedFloat64Array([0, 0, 0, 0])
var fy_w := PackedFloat64Array([0, 0, 0, 0])
var slip_speed := PackedFloat64Array([0, 0, 0, 0])  # m/s the tread moves over the sand
var soft := PackedFloat64Array([0, 0, 0, 0])
var _afloat := PackedFloat64Array([0, 0, 0, 0])   # share of grip lost to water under the tyre
var peak := PackedFloat64Array([1, 1, 1, 1])      # slip of best grip, times that on sand
var surfaces: Array[Surface] = [Surface.new(), Surface.new(), Surface.new(), Surface.new()]
var spin_angle := PackedFloat64Array([0, 0, 0, 0])  # rad, for drawing
var abs_mod := PackedFloat64Array([1, 1, 1, 1])
var harm: Damage              # what is broken, null = nothing ever breaks
# what every wheel and point of the frame had to take in this tick
var jolt := PackedFloat64Array([0, 0, 0, 0])      # N, the highest load on the tyre
var kick := PackedFloat64Array([0, 0, 0, 0])      # N of it along the ground: a stone, a kerb, a wall of sand
var crush := PackedFloat64Array([0, 0, 0, 0])     # m the tyre was pressed in
var slam := PackedFloat64Array([0, 0, 0, 0])      # m/s into the bump stop
var twist := PackedFloat64Array([0, 0, 0, 0])     # Nm through the half shaft
var knock := PackedFloat64Array()                 # m/s with which each point of the frame hit the ground
var rubbed := PackedFloat64Array([0, 0, 0, 0])    # J into each brake disc in this tick
var burnt := 0.0              # J into the slipping clutch in this tick
var carried := 0.0            # Nm, the most the gearbox had to take, at its input
var rack := 0.0               # rad the front wheels are turned: steer, less the play in worn rods
var turning := PackedFloat64Array([0, 0, 0, 0])   # rad/s of the shaft at the gearbox: that of the wheel, until it breaks
var gap := PackedFloat64Array([0, 0, 0, 0])       # m from the hub to what carries the tyre
var _plane_p := PackedVector3Array()
var _plane_n := PackedVector3Array()

# --- controls and drivetrain ---
var throttle := 0.0
var brake := 0.0
var handbrake := 0.0
var steer := 0.0
var gear := 1                 # -1 = R, 0 = N, 1.. forward
var rpm := 950.0
var manual_gears := false
var clutch_slipping := false
var tc := false               # traction control
var abs_on := true
var tc_factor := 1.0
var boost := 0.0              # bar
var diff_on := [true, true, true]   # front, centre, rear: false = works as an open one
var _shift_timer := 0.0
var _shift_request := 0

# --- telemetry ---
var vx := 0.0                 # m/s forward
var vy := 0.0                 # m/s to the right
var yaw_rate := 0.0
var accel := Vector3.ZERO     # felt acceleration (without gravity), body frame, m/s^2
var air_time := 0.0           # s since the last wheel left the ground
var landing := 0.0            # vertical speed of the landing in this tick, else 0
var frame_contact := 0.0      # N on the frame
var bottomed := 0.0           # m/s with which a wheel ran into its bump stop in this tick
var wheelspin := false
var abs_active := false

# --- derived constants ---
var radius := PackedFloat64Array()
var travel := PackedFloat64Array()
var _mount := PackedVector3Array()    # hub position in the body frame at ext = 0
var _spring := PackedFloat64Array()
var _preload := PackedFloat64Array()
var _bump := PackedFloat64Array()
var _rebound := PackedFloat64Array()
var _mu_hub := PackedFloat64Array()   # unsprung mass
var _mu0 := PackedFloat64Array()      # tyre grip
var _inertia := PackedFloat64Array()  # wheel spin
var _apeak := PackedFloat64Array()
var _static_load := PackedFloat64Array()
var _rest := PackedFloat64Array()    # extension at rest
var _sprung := 1.0
var _body_inertia := Vector3.ONE
var _xpeak := 1.0
var _frame_points := PackedVector3Array()
var _frame_plane := PackedFloat64Array()
var _frame_n := PackedVector3Array()
var _frame_near := false
var _fall_speed := 0.0


func _init(params: BuggyParams, on: Ground) -> void:
	p = params
	ground = on
	rpm = p.idle_rpm
	_mount.resize(4)
	_plane_p.resize(4)
	_plane_n.resize(4)
	_plane_n.fill(Vector3.UP)
	for a in [radius, travel, _spring, _preload, _bump, _rebound, _mu_hub, _mu0, _inertia, _apeak, _static_load, _rest]:
		a.resize(4)
	rebuild()
	for i in 4:
		ext[i] = _rest[i]


## Take over changed parameters, also while driving. Wheels stay where they are,
## so more clearance or stiffer springs push the body up as they would for real.
func rebuild() -> void:
	_xpeak = _peak_input()
	_sprung = p.mass - 2.0 * (p.unsprung_front + p.unsprung_rear)
	_body_inertia = Vector3(p.gyration_pitch * p.gyration_pitch, p.gyration_yaw * p.gyration_yaw, p.gyration_roll * p.gyration_roll) * p.mass
	var half := p.track_width * 0.5
	for i in 4:
		var front := i < 2
		var r := p.radius_front if front else p.radius_rear
		var k := p.spring_front if front else p.spring_rear
		var tr := p.travel_front if front else p.travel_rear
		var mu := p.unsprung_front if front else p.unsprung_rear
		var load_n := p.mass * G * (p.front_weight if front else 1.0 - p.front_weight) * 0.5
		# soft springs are wound up so that the buggy never sits on its bump stops
		var pre := maxf(150.0, load_n - mu * G - 0.75 * k * tr)
		var sag := maxf((load_n - mu * G - pre) / k, 0.0)
		var rest := tr - sag
		radius[i] = r if harm == null else [r, r * RIM, HUB][harm.foot[i]]
		travel[i] = tr
		_spring[i] = k
		_preload[i] = pre
		_bump[i] = p.damper_bump_front if front else p.damper_bump_rear
		_rebound[i] = p.damper_rebound_front if front else p.damper_rebound_rear
		_mu_hub[i] = mu
		_mu0[i] = p.tire_mu_front if front else p.tire_mu_rear
		_inertia[i] = p.wheel_inertia_front if front else p.wheel_inertia_rear
		_apeak[i] = p.tire_alpha_peak_front if front else p.tire_alpha_peak_rear
		_static_load[i] = load_n
		_rest[i] = rest
		var was := _mount[i].y
		_mount[i] = Vector3(half if i % 2 == 1 else -half, r - load_n / p.tyre_stiffness - p.cg_height + rest, -p.a() if front else p.b())
		ext[i] = clampf(ext[i] + _mount[i].y - was, 0.0, tr)
	gear = mini(gear, p.gears.size())
	_frame_points.clear()
	var floor_y := -p.cg_height + p.clearance
	for x in [-0.38, 0.38]:
		_frame_points.append(Vector3(x, floor_y + 0.12, -p.a() - 0.42))   # nose
		_frame_points.append(Vector3(x, floor_y, -0.75))                  # belly
		_frame_points.append(Vector3(x, floor_y, 0.75))
		_frame_points.append(Vector3(x, floor_y + 0.15, p.b() + 0.55))    # engine guard
		_frame_points.append(Vector3(x * 1.7, 0.1, 0.0))                  # side bars
		_frame_points.append(Vector3(x * 1.3, 0.98, 0.05))                # roof
		_frame_points.append(Vector3(x * 1.3, 0.92, 0.65))
	for i in 4:   # outer faces of the wheels, for when it lies on its side
		var side := 1.0 if i % 2 == 1 else -1.0
		_frame_points.append(Vector3(side * (half + 0.13), _mount[i].y - _rest[i] + 0.1, _mount[i].z))
	_frame_plane.resize(_frame_points.size())
	knock.resize(_frame_points.size())
	_frame_n.resize(_frame_points.size())
	_frame_n.fill(Vector3.UP)


# --- placing -----------------------------------------------------------------

## Stand still at a world position, following the slope, heading in radians
## (0 = -Z, positive to the right).
func place(x: float, z: float, heading: float, drop := 0.0) -> void:
	origin_x = x
	origin_z = z
	var n := ground.normal(x, z, 1.2)
	var f := Vector3(sin(heading), 0, -cos(heading))
	var r := f.cross(n).normalized()
	basis = Basis(r, n, r.cross(n)).orthonormalized()
	rot = basis.get_rotation_quaternion()
	var high := ground.height(x, z)
	for i in 4:
		ext[i] = _rest[i]
		var c := basis * _hub_local(i)
		# do not start with a wheel buried in a bump
		high = maxf(high, ground.height(x + c.x, z + c.z) - (basis * Vector3(c.x, 0, c.z)).y)
		omega[i] = 0.0
		turning[i] = 0.0
		hub_vel[i] = 0.0
		dig[i] = 0.0
	high = minf(high, ground.height(x, z) + 1.0)
	pos = Vector3(0, high, 0) + n * p.cg_height + Vector3(0, drop, 0)
	vel = Vector3.ZERO
	ang = Vector3.ZERO
	loose = Vector3.ZERO
	loose_vel = Vector3.ZERO
	cg_shift = Vector3.ZERO
	gear = 1
	rpm = p.idle_rpm
	tc_factor = 1.0
	boost = 0.0
	throttle = 0.0
	steer = 0.0
	rack = 0.0
	_shift_timer = 0.0
	air_time = 0.0
	_measure()


## Start rolling: body and wheels at `speed` m/s forward.
func roll_at(speed: float) -> void:
	vel = -basis.z * speed
	for i in 4:
		omega[i] = speed / radius[i]
		turning[i] = omega[i]
		hub_vel[i] = 0.0
	_measure()


## Move the local origin; world position stays. Returns nothing the physics feels.
func rebase(dx: float, dz: float) -> void:
	origin_x += dx
	origin_z += dz
	pos -= Vector3(dx, 0, dz)


func world_x() -> float:
	return origin_x + pos.x


func world_z() -> float:
	return origin_z + pos.z


func speed() -> float:
	return vel.length()


func heading() -> float:
	return atan2(-basis.z.x, basis.z.z)


func grounded(i: int) -> bool:
	return fz[i] > 1.0


## Hub centre in the body frame.
func _hub_local(i: int) -> Vector3:
	return _mount[i] - Vector3(0, ext[i], 0)


func hub_local(i: int) -> Vector3:
	return _hub_local(i)


## Suspension compression 0 (droop) .. 1 (bottomed out).
func compression(i: int) -> float:
	return clampf(1.0 - ext[i] / travel[i], 0.0, 1.0)


## Body slip angle, the drift angle.
func drift_angle() -> float:
	return 0.0 if absf(vx) + absf(vy) < 2.0 else atan2(vy, absf(vx))


# --- tyre (from CarSim4) -------------------------------------------------------

## Input of the normalised magic formula at its peak.
func _peak_input() -> float:
	var target := tan(PI / (2.0 * p.tire_c))
	var lo := 0.0
	var hi := 40.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		if mid - p.tire_e * (mid - atan(mid)) < target:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


func _curve(s: float) -> float:
	var x := s * _xpeak
	return sin(p.tire_c * atan(x - p.tire_e * (x - atan(x))))


func _mu(i: int) -> float:
	var over := fz[i] / _static_load[i] - 1.0
	return _held(_grip(i, over), GRIP_FULL)


static func _held(mu: float, full: float) -> float:
	return minf(mu, full + GRIP_REST * maxf(mu - full, 0.0))


func _grip(i: int, over: float) -> float:
	return _mu0[i] * (1.0 if harm == null else harm.grip(i)) * surfaces[i].grip * (1.0 - _afloat[i]) * (1.0 - p.soft_grip_loss * soft[i]) * clampf(1.0 - p.load_sensitivity * over, 0.6, 1.15)


## Combined slip: [Fx, Fy] for slip ratio k and slip angle al.
func _tyre(i: int, k: float, al: float) -> Vector2:
	var sx := k / (p.tire_kappa_peak * peak[i])
	var sy := tan(clampf(al, -1.45, 1.45)) / tan(_apeak[i] * peak[i] * (1.0 if harm == null else harm.squirm(i)))
	var s := sqrt(sx * sx + sy * sy)
	if s < 1e-6 or fz[i] <= 0.0:
		return Vector2.ZERO
	# the ground under a tyre pressed far beyond its load gives way instead of holding more
	var f := minf(fz[i], LOAD_FULL * _static_load[i]) * _curve(s)
	var mu := _grip(i, fz[i] / _static_load[i] - 1.0)
	return Vector2(f * _held(mu, GRIP_FULL) * sx / s, -f * _held(mu, SIDE_FULL) * sy / s)


func front_cornering_stiffness() -> float:
	var d := p.tire_c * _xpeak / tan(p.tire_alpha_peak_front * (peak[0] + peak[1]) * 0.5)
	return maxf((_mu(0) * fz[0] + _mu(1) * fz[1]) * d, 1.0)


# --- gearbox (from CarSim) ------------------------------------------------------

func gear_label() -> String:
	return "R" if gear < 0 else ("N" if gear == 0 else str(gear))


func shifting() -> bool:
	return _shift_timer > 0.0


## The gear jumps out and has to be put in again.
func drop_gear() -> void:
	_shift_timer = maxf(_shift_timer, 0.55)


func set_reverse(on: bool) -> bool:
	if on == (gear < 0):
		return true
	if absf(vx) > 1.0:
		return false
	gear = -1 if on else 1
	_shift_timer = p.shift_time
	return true


func shift_up() -> void:
	_shift_request = 1


func shift_down() -> void:
	_shift_request = -1


func _gear_ratio() -> float:
	if gear < 0:
		return -p.reverse_ratio * p.final_drive
	if gear == 0:
		return 0.0
	return float(p.gears[gear - 1]) * p.final_drive


func _update_gearbox(h: float, wheel_rpm: float) -> void:
	if _shift_timer > 0.0:
		_shift_timer -= h
		return
	if manual_gears:
		if _shift_request > 0 and gear < p.gears.size():
			if gear > 0 or absf(vx) < 1.0 or gear == 0:
				gear += 1
				_shift_timer = p.shift_time
		elif _shift_request < 0:
			if gear > 1:
				if wheel_rpm * float(p.gears[gear - 2]) * p.final_drive < p.redline + 200.0:
					gear -= 1
					_shift_timer = p.shift_time * 0.6
			elif gear == 1:
				gear = 0
			elif gear == 0 and absf(vx) < 1.0:
				gear = -1
				_shift_timer = p.shift_time
		_shift_request = 0
		return
	_shift_request = 0
	if gear < 1:
		return
	var engine_rpm := wheel_rpm * _gear_ratio()
	if engine_rpm > p.shift_up_rpm and gear < p.gears.size():
		# spinning wheels alone are no reason to shift up: the road speed must
		# be able to hold the next gear, or the engine bogs when they grip again
		var road_rpm := absf(vx) / p.radius_rear * 60.0 / TAU
		if road_rpm * float(p.gears[gear]) * p.final_drive > 1.05 * minf(p.shift_down_rpm, 0.75 * p.shift_up_rpm * float(p.gears[gear]) / float(p.gears[gear - 1])):
			gear += 1
			_shift_timer = p.shift_time
	elif gear > 1 and engine_rpm < minf(p.shift_down_rpm, 0.75 * p.shift_up_rpm * float(p.gears[gear - 1]) / float(p.gears[gear - 2])):
		gear -= 1
		_shift_timer = p.shift_time * 0.5


func _driven(i: int) -> bool:
	var df := p.drive_front_share()
	return (df > 0.0) if i < 2 else (df < 1.0)


## The share of its full force a shock absorber still has at speed v.
static func _valve(v: float, open: float) -> float:
	return 1.0 if v <= VALVE else (VALVE + (minf(v, BLOWN) - VALVE) * open) / v


## Loose masses on their springs: they stay behind when the body speeds up, sink under
## load and float up in free fall. Returns the acceleration this takes from the body.
func _move_loose(felt: Vector3, h: float) -> Vector3:
	var w := TAU * p.loose_freq
	var acc := Vector3(0, G, 0) - felt - loose_vel * (2.0 * p.loose_damping * w) - loose * (w * w)
	loose_vel += acc * h
	loose += loose_vel * h
	if loose.length() > p.loose_reach:       # belts and tank walls
		var n := loose.normalized()
		var out := maxf(loose_vel.dot(n), 0.0)
		loose = n * p.loose_reach
		loose_vel -= n * out
		acc -= n * (out / h)
	var share := p.loose_mass / p.mass
	cg_shift = loose * share
	for i in 4:
		cg_shift.y -= (ext[i] - _rest[i]) * _mu_hub[i] / p.mass
	return basis * acc.limit_length(60.0) * share


# --- step -----------------------------------------------------------------------

## Advance by dt. Pedals 0..1, steer_in = wanted front wheel angle in rad, right positive.
func step(dt: float, throttle_in: float, brake_in: float, steer_in: float) -> void:
	var thr := clampf(throttle_in, 0.0, 1.0)
	throttle = move_toward(throttle, thr, dt * (4.0 if thr > throttle else 9.0))
	brake = clampf(brake_in, 0.0, 1.0)
	steer = move_toward(steer, clampf(steer_in, -p.max_steer, p.max_steer), p.steer_rate * dt)
	var spool := p.boost_target(rpm, throttle)
	if harm:
		spool *= harm.turbine
		_swivel(dt)
	boost = lerpf(boost, spool, 1.0 - exp(-dt / maxf(p.boost_lag * (1.0 if spool > boost else 0.4), 0.02)))
	_probe_ground(dt)
	var h := dt / SUBSTEPS
	frame_contact = 0.0
	bottomed = 0.0
	burnt = 0.0
	carried = 0.0
	var play := harm.play if harm else 0.0
	rack = clampf(rack, steer - play, steer + play) if play > 0.0 else steer
	for a in [jolt, kick, crush, slam, twist, knock, rubbed]:
		a.fill(0.0)
	for k in SUBSTEPS:
		_substep(h)
	_telemetry(dt)
	if harm:
		if gear != 0 and not shifting():
			carried = (twist[0] + twist[1] + twist[2] + twist[3]) / maxf(absf(_gear_ratio()), 0.1)
		harm.live(self, dt)


## A front wheel whose tie rod is broken trails behind where the car goes, like that of a trolley,
## and shakes from side to side.
func _swivel(dt: float) -> void:
	for i in 2:
		if not harm.is_loose(i):
			continue
		var v := vel + basis * ang.cross(_hub_local(i))
		var fwd := v.dot(-basis.z)
		var want := 0.55 * signf(harm.wander[i] + 0.001)
		if fwd > 0.5:
			want = clampf(atan2(v.dot(basis.x), fwd) + 0.10 * sin(spin_angle[i] * 0.5) * smoothstep(1.0, 8.0, fwd), -0.6, 0.6)
		harm.wander[i] = lerpf(harm.wander[i], want, 1.0 - exp(-dt * minf(1.0 + absf(fwd) * 0.8, 9.0)))


## Ground plane under every wheel, once a tick; the substeps slide on it.
func _probe_ground(dt: float) -> void:
	for i in 4:
		var c := pos + basis * _hub_local(i)
		var x := origin_x + c.x
		var z := origin_z + c.z
		var gh := ground.height(x, z)
		_plane_p[i] = Vector3(c.x, gh, c.z)
		_plane_n[i] = ground.normal(x, z)
		var s := surfaces[i]
		ground.surface(x, z, gh, _plane_n[i].y, s)
		soft[i] = s.soft
		peak[i] = s.peak
		var loose := clampf((s.roll - 0.4) / 0.6, 0.0, 1.0)     # nobody digs into rock or asphalt
		# sand: the wheel sinks with load, digs in while it spins, leaves the hole as it rolls on
		var load_f := clampf(fz[i] / _static_load[i], 0.0, 2.0)
		var rolled := (vel - _plane_n[i] * vel.dot(_plane_n[i])).length()
		# a soft tyre at 0.9 bar rides up on standing water from about 60 km/h (6.35 * sqrt(kPa)),
		# on the thin film of a wet road only much faster and not completely
		_afloat[i] = maxf(0.75 * s.pool * smoothstep(9.0, 21.0, rolled), 0.35 * s.film * smoothstep(14.0, 38.0, rolled))
		dig[i] += dt * (0.022 * loose * (0.25 + soft[i]) * minf(absf(slip_speed[i]), 14.0) * minf(load_f, 1.2) - dig[i] * rolled / 1.6)
		dig[i] = clampf(dig[i], 0.0, DIG_MAX * loose * (0.3 + 0.7 * soft[i]))
		var want := SINK_SOFT * soft[i] * load_f + dig[i]
		sink[i] = lerpf(sink[i], want, 1.0 - exp(-dt * 12.0))
	var cx := origin_x + pos.x
	var cz := origin_z + pos.z
	_frame_near = pos.y - ground.height(cx, cz) < 2.6
	if _frame_near:
		# the last resort, whatever hit it: the middle of the buggy never goes underground
		var n := ground.normal(cx, cz, 0.8)
		var gap := (pos.y - ground.height(cx, cz)) * n.y - NEVER_BELOW
		if gap < 0.0:
			pos -= n * gap
		var too_fast := -vel.dot(n) - maxf(gap, 0.0) / dt
		if too_fast > 0.0:
			# the blow takes the turning with it, or that would throw the buggy up again
			ang *= 1.0 - clampf(too_fast / maxf(-vel.dot(n), 0.1), 0.0, 1.0)
			vel += n * too_fast
			for i in 4:
				hub_vel[i] += too_fast * n.dot(basis.y)
		# points far above the wheels cannot touch anything: on its wheels only the belly counts
		var top := maxf(ground.height(cx, cz), maxf(maxf(_plane_p[0].y, _plane_p[1].y), maxf(_plane_p[2].y, _plane_p[3].y))) + 0.55
		var upright := basis.y.y > 0.8
		for j in _frame_points.size():
			var c := basis * _frame_points[j]
			_frame_plane[j] = -INF
			if upright and pos.y + c.y > top:
				continue
			var high := ground.height(cx + c.x, cz + c.z)
			# every point has its own slope: a wall in front pushes back, not up
			if pos.y + c.y < high + 0.5:
				_frame_plane[j] = high
				_frame_n[j] = ground.normal(cx + c.x, cz + c.z, 0.15)


func _substep(h: float) -> void:
	var up := basis.y
	var right := basis.x
	var ang_w := basis * ang
	var up_rate := ang_w.cross(up)          # how the strut axis turns
	var df := p.drive_front_share()

	# --- suspension: spring, damper, stops, anti-roll bar ---
	var fs := PackedFloat64Array([0, 0, 0, 0])
	for i in 4:
		var comp := travel[i] - ext[i]
		var v_m := vel + ang_w.cross(basis * _hub_local(i))
		var closing := hub_vel[i] - v_m.dot(up)   # > 0 while the suspension compresses
		var c := 0.0
		var give := _valve(absf(closing), VALVE_BUMP if closing > 0.0 else VALVE_REBOUND)
		if closing > 0.0:
			# bypass shock: soft in the middle of the travel, hard near its end
			c = _bump[i] * lerpf(1.0, p.bypass_gain, smoothstep(0.55, 0.95, comp / travel[i]))
		else:
			# and it lets go slowly from deep down, so the springs do not throw the body back up
			c = _rebound[i] * lerpf(1.0, REBOUND_DEEP, smoothstep(0.35, 0.85, comp / travel[i]))
		if harm:                                   # without its oil it hardly holds
			c *= lerpf(0.12, 1.0, harm.shock[i]) if harm.mount[i] > 0.0 else 0.03
		c = minf(c * give, 0.7 * _mu_hub[i] / h)   # the most an explicit step can take
		var f := (_preload[i] + _spring[i] * comp) * (harm.springs(i) if harm else 1.0) + c * closing
		var into := p.bump_stop_length - ext[i]
		if into > 0.0:
			bottomed = maxf(bottomed, closing)
			slam[i] = maxf(slam[i], closing)
			# it eats the blow: hard on the way in, tired on the way out
			f += p.bump_stop_stiffness * into * (0.4 + into / p.bump_stop_length) * lerpf(STOP_BACK, 1.0, smoothstep(-0.25, 0.05, closing))
			f += minf(p.bump_stop_damping * smoothstep(0.0, 0.03, into), 0.5 * _mu_hub[i] / h) * maxf(closing, 0.0) * give
		if comp < 0.0:   # hanging on the droop limiter
			f = 60000.0 * comp + 700.0 * closing
		fs[i] = f
	var bar_f := p.anti_roll_front * (ext[1] - ext[0]) * (harm.bar[0] if harm else 1.0)
	var bar_r := p.anti_roll_rear * (ext[3] - ext[2]) * (harm.bar[1] if harm else 1.0)
	fs[0] += bar_f
	fs[1] -= bar_f
	fs[2] += bar_r
	fs[3] -= bar_r

	# --- tyre contact: loads and velocities in the contact plane ---
	var r_hub := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var fwd_w := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var side_w := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var axle_w := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var dist := PackedFloat64Array([0, 0, 0, 0])
	var vl := PackedFloat64Array([0, 0, 0, 0])
	var steered := right.rotated(up, -rack)
	for i in 4:
		var n := _plane_n[i]
		var r := basis * _hub_local(i)
		r_hub[i] = r
		var v := vel + ang_w.cross(r)
		v += up * (hub_vel[i] - v.dot(up))
		dist[i] = (pos + r - _plane_p[i]).dot(n) + sink[i]
		gap[i] = dist[i]
		var axle := steered if i < 2 and not (harm and harm.is_loose(i)) else right
		var stiff := p.tyre_stiffness
		if harm:
			var aim := harm.aim(i)
			if aim != 0.0:                         # a bent arm or rod: it points where it likes
				axle = axle.rotated(up, -aim)
			stiff *= lerpf(0.20, 1.0, harm.air[i]) if harm.foot[i] == Damage.WHOLE else 1.5
		# a wheel is a disc: lying over, its rim reaches down less, and flat on
		# its side it does not roll at all (the outer frame points take over)
		var lean := n.dot(axle)
		var pen := radius[i] * sqrt(maxf(1.0 - lean * lean, 0.0)) - dist[i]
		if harm and harm.rim[i] > 0.0:             # out of true: it hops once a turn
			pen += 0.009 * harm.rim[i] * cos(spin_angle[i])
		var load_n := 0.0
		if pen > 0.0 and absf(lean) < 0.9 and n.dot(up) > 0.0:
			var press := v.dot(n)
			load_n = stiff * pen - p.tyre_damping * press
			# ground pressed together does not spring back, sand least of all
			if press > 0.0:
				var deep := smoothstep(1.2, 3.5, load_n / _static_load[i])
				load_n *= 1.0 - GROUND_KEEPS * maxf(deep, 0.6 * soft[i]) * smoothstep(0.0, 0.5, press)
			if pen > 0.14:   # the tyre is flat, the rim takes over
				load_n += 3.0 * p.tyre_stiffness * (pen - 0.14) * lerpf(1.0, STOP_BACK, smoothstep(-0.2, 0.4, press))
			crush[i] = maxf(crush[i], pen)
		fz[i] = clampf(load_n, 0.0, TYRE_MAX)
		if fz[i] > jolt[i]:
			jolt[i] = fz[i]
			kick[i] = fz[i] * absf(n.dot(-basis.z)) if v.dot(n) < 0.0 else kick[i]
		axle_w[i] = axle
		fwd_w[i] = n.cross(axle).normalized()
		side_w[i] = fwd_w[i].cross(n)
		vl[i] = v.dot(fwd_w[i])
		alpha[i] = atan2(v.dot(side_w[i]), maxf(absf(vl[i]), V_MIN))

	# --- drivetrain: engine, clutch, gearbox (CarSim4) ---
	# smaller front wheels turn faster: the front final drive makes up for it
	var front_ratio := p.radius_front / p.radius_rear
	var n_driven := 2.0 if df <= 0.0 or df >= 1.0 else 4.0
	var w_sum := 0.0
	for i in 4:
		if _driven(i):
			w_sum += turning[i] * (front_ratio if i < 2 else 1.0)
	var wheel_rpm := absf(w_sum / n_driven) * 60.0 / TAU
	var clutch_open := handbrake > 0.3
	if not clutch_open:
		_update_gearbox(h, wheel_rpm)
	var ratio := _gear_ratio()
	var input_rpm := wheel_rpm * absf(ratio)
	var engine_torque := 0.0
	var extra_inertia := 0.0
	var thr := throttle * tc_factor
	var idle := p.idle_rpm * (harm.idles() if harm else 1.0)
	clutch_slipping = false
	if gear < 0 and -vel.dot(-basis.z) > p.reverse_max_speed:
		thr = 0.0
	if gear == 0 or clutch_open:
		rpm = lerpf(rpm, idle + thr * (p.redline - idle - 500.0), 0.02)
	elif shifting():
		rpm = lerpf(rpm, maxf(idle, input_rpm), 0.02)
	elif input_rpm < minf(p.clutch_rpm, p.redline * 0.45) and (thr > 0.05 or input_rpm < idle):
		# the auto clutch slips, the engine is held near the bite point
		clutch_slipping = true
		rpm = lerpf(rpm, maxf(lerpf(idle, minf(p.clutch_rpm, p.redline * 0.45), thr), input_rpm), 0.05)
		engine_torque = p.engine_torque(rpm) * p.boost_factor(boost) * thr * clampf(thr * 1.5, 0.0, 1.0)
	else:
		rpm = clampf(input_rpm, idle, p.redline + 300.0)
		if input_rpm >= p.redline:
			engine_torque = -p.engine_brake
		elif thr > 0.01:
			engine_torque = p.engine_torque(rpm) * p.boost_factor(boost) * thr
		else:
			engine_torque = -p.engine_brake * clampf(input_rpm / p.redline, 0.0, 1.0)
		extra_inertia = p.engine_inertia * ratio * ratio / n_driven
	if harm:
		engine_torque = harm.pull(engine_torque, rpm, h)
		if harm.is_dead():
			rpm = harm.turned()
			engine_torque = 0.0
			extra_inertia = 0.0
		if clutch_slipping:
			burnt += maxf(engine_torque, 0.0) * maxf(rpm - input_rpm, 0.0) * TAU / 60.0 * h
		var holds := harm.holds() * p.max_torque * p.boost_factor(boost)
		if engine_torque > holds and gear != 0:        # a worn clutch lets the engine run away
			var over := 1.0 - holds / engine_torque
			engine_torque = holds
			extra_inertia = 0.0
			var races := minf(4500.0 * over, maxf(p.redline - rpm, 0.0))
			rpm += races
			burnt += holds * races * TAU / 60.0 * h
	var axle_torque := engine_torque * ratio * p.drivetrain_eff

	# --- wheel spin: drive, brakes and tyre, implicit so it is stable at any speed ---
	var w_old := omega.duplicate()
	var hold := 0.35 if throttle < 0.03 and vel.length() < 0.7 else 0.0   # does not creep when parked
	for i in 4:
		var share := (df * front_ratio if i < 2 else 1.0 - df) * 0.5
		var pedal := maxf(brake, hold) * p.brake_force * radius[i] * 0.5 * (p.brake_bias_front if i < 2 else 1.0 - p.brake_bias_front)
		if abs_on and brake > 0.05 and absf(vl[i]) > 2.0:
			if kappa[i] < -p.tire_kappa_peak * peak[i] * 1.25:
				abs_mod[i] = maxf(abs_mod[i] - h * 14.0, 0.15)
			elif kappa[i] > -p.tire_kappa_peak * peak[i] * 0.8:
				abs_mod[i] = minf(abs_mod[i] + h * 7.0, 1.0)
		else:
			abs_mod[i] = 1.0
		var t_brake := pedal * abs_mod[i] * (harm.bite(i) if harm else 1.0)
		if i >= 2:
			t_brake += handbrake * p.brake_force * radius[i] * 0.5 * (harm.fade(i) if harm else 1.0)
		var cut := harm != null and harm.is_cut(i)            # nothing reaches this wheel any more
		var inertia := _inertia[i] + (extra_inertia if _driven(i) and not cut else 0.0)
		var vden := maxf(absf(vl[i]), V_MIN)
		var w0 := omega[i]
		var k0 := (w0 * radius[i] - vl[i]) / vden
		var f0 := _tyre(i, k0, alpha[i]).x
		var f1 := _tyre(i, k0 + 0.005, alpha[i]).x
		var slope := maxf((f1 - f0) / 0.005, 0.0) * radius[i] / vden
		var w_free := (inertia * w0 + h * ((0.0 if cut else axle_torque * share) - radius[i] * f0 + radius[i] * slope * w0)) / (inertia + h * radius[i] * slope)
		var dw := t_brake * h / inertia
		omega[i] = 0.0 if absf(w_free) <= dw else w_free - signf(w_free) * dw
		rubbed[i] += minf(t_brake * h, absf(w_free) * inertia) * absf(w_free + omega[i]) * 0.5
		if cut and _driven(i):
			turning[i] += h * (axle_torque * share - 1.5 * turning[i]) / (STUB + extra_inertia)
		else:
			turning[i] = omega[i]
	if n_driven == 4.0 and diff_on[1]:
		_center(axle_torque, front_ratio, h, extra_inertia)
	if diff_on[0]:
		_diff(0, 1, p.front_diff, axle_torque * df * front_ratio, h, extra_inertia)
	if diff_on[2]:
		_diff(2, 3, p.rear_diff, axle_torque * (1.0 - df), h, extra_inertia)
	for i in 4:
		if harm == null or not harm.is_cut(i):
			omega[i] = turning[i]

	# --- forces on the body and the hubs ---
	var f_up := 0.0                 # along the struts, carried by the sprung mass
	var f_ext := Vector3.ZERO       # everything else
	var torque := Vector3.ZERO      # world
	for i in 4:
		var n := _plane_n[i]
		var r := r_hub[i]
		kappa[i] = (omega[i] * radius[i] - vl[i]) / maxf(absf(vl[i]), V_MIN)
		slip_speed[i] = omega[i] * radius[i] - vl[i] if fz[i] > 0.0 else 0.0
		var t := _tyre(i, kappa[i], alpha[i])
		fx_w[i] = t.x
		fy_w[i] = t.y
		# sand pushes back: more when soft or dug in, less when the wheel planes over it
		var planing := lerpf(1.0, 0.6, smoothstep(4.0, 20.0, absf(vl[i])))
		var crr := p.roll_firm * surfaces[i].roll * (1.0 + pow(vl[i] / 40.0, 2.0)) + p.roll_soft * soft[i] * planing + 1.8 * dig[i]
		if harm:
			crr += harm.drag(i, soft[i]) + 0.09 * (1.0 - harm.bearing[i])
		var roll := fz[i] * crr * clampf(vl[i] / 0.5, -1.0, 1.0)
		if fz[i] > 0.0:      # pushing the water of a puddle aside, until the wheel planes over it
			roll += surfaces[i].pool * signf(vl[i]) * minf(3.0 * vl[i] * vl[i], 1300.0)
		var long_f := fwd_w[i] * (t.x - roll)
		var side_f := side_w[i] * t.y
		var total := n * fz[i] + long_f + side_f
		var along := total.dot(up)
		var v_m := vel + ang_w.cross(r)
		hub_vel[i] += h * ((along - fs[i]) / _mu_hub[i] - G * up.y + v_m.dot(up_rate))
		f_up += fs[i]
		torque += r.cross(up * fs[i])
		var across := total - up * along
		f_ext += across
		torque += r.cross(across)
		torque += (n * -dist[i]).cross(side_f)        # side force acts at the contact patch
		# shaft torque reacts on the body: gas lifts the nose, brakes drop it
		var shaft := _inertia[i] * (omega[i] - w_old[i]) / h + radius[i] * t.x
		if _driven(i) and brake < 0.05 and handbrake < 0.05:
			twist[i] = maxf(twist[i], absf(shaft))
		torque += axle_w[i] * shaft
		spin_angle[i] = fmod(spin_angle[i] + omega[i] * h, TAU)

	# --- frame against the ground ---
	if _frame_near:
		for j in _frame_points.size():
			var r := basis * _frame_points[j]
			var fn := _frame_n[j]
			var pen := (_frame_plane[j] - pos.y - r.y) * fn.y
			if pen <= 0.0:
				continue
			var v := vel + ang_w.cross(r)
			var vn := v.dot(fn)
			knock[j] = maxf(knock[j], -vn)
			# sand gives way and does not spring back: far less push on the way out,
			# but the deeper, the harder, so nothing gets through it
			var hard := 80000.0 * pen * (1.0 + 10.0 * pen) if vn < 0.0 else 14000.0 * pen
			var press := clampf(hard - 5000.0 * (1.0 + 3.0 * pen) * vn, 0.0, FRAME_MAX)
			var vt := v - fn * vn
			var f := fn * press - vt * (0.6 * press / maxf(vt.length(), 0.6))
			f_ext += f
			torque += r.cross(f)
			frame_contact += press / SUBSTEPS

	# --- air ---
	f_ext -= vel * (0.5 * AIR_DENSITY * p.drag_cda * vel.length())

	# --- integrate ---
	# along the struts only the sprung mass moves, across them the wheels come along
	var ext_up := f_ext.dot(up)
	var a := up * ((f_up + ext_up) / _sprung) + (f_ext - up * ext_up) / p.mass
	var felt := a * basis
	accel = accel.lerp(felt, clampf(h / 0.04, 0.0, 1.0))
	a -= _move_loose(felt, h)
	torque -= (basis * cg_shift).cross(f_ext + up * f_up)     # the same forces about the true centre
	vel += (a + Vector3(0, -G, 0)) * h
	pos += vel * h
	var t_b := torque * basis
	var iw := _body_inertia * ang
	ang += (t_b - ang.cross(iw)) / _body_inertia * h
	ang -= ang * (AIR_CALM if air_time > 0.0 else 0.06) * h
	var turn := ang.length() * h
	if turn > 1e-9:
		rot = (rot * Quaternion(ang.normalized(), turn)).normalized()
		basis = Basis(rot)
	for i in 4:
		var v_m := (vel + (basis * ang).cross(basis * _hub_local(i))).dot(basis.y)
		ext[i] += (v_m - hub_vel[i]) * h
	_stand(dist)

	# --- traction control ---
	if tc:
		var excess := 0.0
		for i in 4:
			if _driven(i) and fz[i] > 0.0 and (harm == null or not harm.is_cut(i)):
				var over := kappa[i] * signf(ratio if ratio != 0.0 else 1.0) - p.tire_kappa_peak * peak[i] * 1.15
				if absf(vl[i]) < 4.0 and absf(slip_speed[i]) < 1.2:
					over = 0.0
				excess = maxf(excess, over)
		if excess > 0.0 and throttle > 0.05:
			tc_factor = maxf(tc_factor - h * (2.0 + minf(excess, 2.0) * 20.0), 0.12)
		else:
			tc_factor = minf(tc_factor + h * 1.6, 1.0)
	else:
		tc_factor = 1.0


## Springs alone let a hard landing through the ground. What is pressed in as far as it goes stands
## on it: it is put back to the surface and loses its speed into it, without bouncing.
## near = how far the hubs were from the ground in this substep.
func _stand(near: PackedFloat64Array) -> void:
	var up := basis.y
	var lift := 0.0
	var points := PackedVector3Array()       # where the body stands, and the ground's normal there
	var out := PackedVector3Array()
	for i in 4:
		var flat := TYRE_FLAT if harm == null or harm.foot[i] == Damage.WHOLE else 0.03
		if near[i] > radius[i] - flat + 0.05:
			continue
		var n := _plane_n[i]
		var steep := n.dot(up)
		if steep < 0.35:
			continue
		var r := basis * _hub_local(i)
		var axle := basis.x.rotated(up, -rack) if i < 2 and not (harm and harm.is_loose(i)) else basis.x
		var lean := n.dot(axle)
		var deep := radius[i] * sqrt(maxf(1.0 - lean * lean, 0.0)) - flat - (pos + r - _plane_p[i]).dot(n) - sink[i]
		if deep <= 0.0:
			continue
		# the wheel goes up into the body as long as there is room
		var by := minf(deep / steep, maxf(ext[i], 0.0))
		ext[i] -= by
		var v := vel + (basis * ang).cross(r)
		var own := v + up * (hub_vel[i] - v.dot(up))
		if own.dot(n) < 0.0:
			hub_vel[i] -= own.dot(n) / steep
		if ext[i] <= 0.002:                  # metal on metal: now the body stands on it too
			lift = maxf(lift, deep - by * steep)
			points.append(r)
			out.append(n)
	if _frame_near:
		for j in _frame_points.size():
			var r := basis * _frame_points[j]
			var n := _frame_n[j]
			var deep := (_frame_plane[j] - pos.y - r.y) * n.y - FRAME_DEEP
			if deep <= 0.0 or _frame_plane[j] == -INF:
				continue
			lift = maxf(lift, deep)
			points.append(r)
			out.append(n)
	if points.is_empty():
		return
	pos.y += lift * 0.5
	_stop_at(points, out)


## No point goes on into the ground. All of them are worked out together: one after the other, the
## turn that the first blow gives would throw the buggy up at the next.
func _stop_at(points: PackedVector3Array, out: PackedVector3Array) -> void:
	var n := points.size()
	var arms := PackedVector3Array()
	var eased := PackedVector3Array()
	var gives := PackedFloat64Array()
	var pushed := PackedFloat64Array()
	pushed.resize(n)
	for i in n:
		var arm := points[i].cross(out[i]) * basis
		arms.append(arm)
		eased.append(arm / _body_inertia)
		gives.append(1.0 / p.mass + arm.dot(arm / _body_inertia))
	for turn in 12:
		var most := 0.0
		for i in n:
			var into := vel.dot(out[i]) + ang.dot(arms[i])
			var now := maxf(pushed[i] - into / gives[i], 0.0)
			var by := now - pushed[i]
			if by == 0.0:
				continue
			pushed[i] = now
			vel += out[i] * (by / p.mass)
			ang += eased[i] * by
			most = maxf(most, absf(by))
		if most < 0.02 * p.mass:
			break


## The torque a differential can move from its faster to its slower side.
##   lsd      friction clutches: preload + share of the torque going through
##   torsen   worm gears: the slower side gets up to `torsen_bias` times the
##            torque of the faster one, so little helps with a wheel in the air
##   viscous  fluid: grows with the difference in speed
##   locked   whatever it takes
func _lock_torque(kind: String, t_in: float, dw: float) -> float:
	match kind:
		"locked":
			return INF
		"lsd":
			return p.lsd_preload + (p.lsd_power if t_in * (1.0 if gear >= 0 else -1.0) >= 0.0 else p.lsd_coast) * absf(t_in)
		"torsen":
			return 12.0 + 0.5 * absf(t_in) * (p.torsen_bias - 1.0) / (p.torsen_bias + 1.0)
		"viscous":
			return p.viscous_rate * absf(dw)
	return 0.0


## Between the two wheels of an axle.
func _diff(l: int, r: int, kind: String, t_in: float, h: float, extra_inertia: float) -> void:
	if kind == "open" or not _driven(l):
		return
	var j_l := _at_shaft(l, extra_inertia)
	var j_r := _at_shaft(r, extra_inertia)
	var dw := turning[l] - turning[r]
	var lock := _lock_torque(kind, t_in, dw)
	var t := clampf(dw / (h * (1.0 / j_l + 1.0 / j_r)), -lock, lock)
	turning[l] -= t * h / j_l
	turning[r] += t * h / j_r


## What the gearbox has to turn at this end of the axle.
func _at_shaft(i: int, extra_inertia: float) -> float:
	return (_inertia[i] if harm == null or not harm.is_cut(i) else STUB) + extra_inertia


## Between the front and the rear axle, at the propeller shaft.
func _center(t_in: float, front_ratio: float, h: float, extra_inertia: float) -> void:
	if p.center_diff == "open":
		return
	var j := [0.0, 0.0, 0.0, 0.0]
	for i in 4:
		j[i] = _at_shaft(i, extra_inertia)
	var j_f: float = 4.0 / (1.0 / j[0] + 1.0 / j[1]) / (front_ratio * front_ratio)
	var j_r: float = 4.0 / (1.0 / j[2] + 1.0 / j[3])
	var dw := (turning[0] + turning[1]) * 0.5 * front_ratio - (turning[2] + turning[3]) * 0.5
	var lock := _lock_torque(p.center_diff, t_in, dw)
	var t := clampf(dw / (h * (1.0 / j_f + 1.0 / j_r)), -lock, lock)
	for i in 2:
		turning[i] -= t * h * front_ratio * 0.5 / j[i]
		turning[i + 2] += t * h * 0.5 / j[i + 2]


func _measure() -> void:
	vx = vel.dot(-basis.z)
	vy = vel.dot(basis.x)
	yaw_rate = -ang.y


func _telemetry(dt: float) -> void:
	_measure()
	landing = 0.0
	wheelspin = false
	abs_active = false
	var touching := frame_contact > 0.0
	for i in 4:
		touching = touching or fz[i] > 1.0
		if _driven(i) and (harm == null or not harm.is_cut(i)) and fz[i] > 0.0 and slip_speed[i] * signf(gear + 0.5) > 2.0 and absf(kappa[i]) > p.tire_kappa_peak * 1.5:
			wheelspin = true
		if abs_mod[i] < 0.97 and brake > 0.05:
			abs_active = true
	if touching:
		if air_time > 0.2:
			landing = _fall_speed
		air_time = 0.0
	else:
		air_time += dt
		_fall_speed = -vel.dot(ground.normal(world_x(), world_z(), 1.0))
