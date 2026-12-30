class_name BuggyParams
extends RefCounted
## Technical description of a vehicle, loaded from data/vehicles/*.json.
## Engine, gearbox, differentials and tyre fields come from pixel-racing's
## CarParams; suspension, unsprung mass and sand fields are new here.

var id := "buggy"
var name := "Buggy"
var drivetrain := "RWD"              # RWD, FWD, AWD
var awd_front_split := 0.4

# Chassis
var mass := 1200.0                    # kg, everything including wheels and driver
var unsprung_front := 34.0           # kg per front wheel
var unsprung_rear := 46.0
var wheelbase := 2.75                # m
var front_weight := 0.42
var cg_above_floor := 0.16           # m, centre of gravity above the belly
var cg_height: float:                # m above the ground at rest: a higher ride lifts it
	get:
		return clearance + cg_above_floor
var track_width := 1.75
var clearance := 0.40                # m under the belly at rest
# Radii of gyration, m: how far from the centre the mass sits. Inertia = mass x radius^2,
# so a heavier buggy is also harder to turn, in the air as well
var gyration_pitch := 1.22
var gyration_yaw := 1.34
var gyration_roll := 0.66
# Driver, passenger seat, fuel, engine on its rubber mounts: they give under load and
# take the centre of gravity with them
var loose_mass := 200.0              # kg, part of `mass`
var loose_freq := 1.9                # Hz
var loose_damping := 0.35
var loose_reach := 0.14              # m

# Wheels: the tyre is a spring too
var radius_front := 0.36
var radius_rear := 0.40
var tyre_stiffness := 130000.0       # N/m
var tyre_damping := 1100.0            # Ns/m

# Suspension, all at the wheel
var travel_front := 0.42             # m
var travel_rear := 0.46
var spring_front := 12600.0           # N/m
var spring_rear := 17000.0
var damper_bump_front := 1800.0       # Ns/m, wheel moving up
var damper_bump_rear := 2400.0
var damper_rebound_front := 3300.0
var damper_rebound_rear := 4400.0
var bypass_gain := 2.4               # damping multiplier at the end of the bump travel
var bump_stop_length := 0.09         # m of travel with the bump stop in contact
var bump_stop_stiffness := 90000.0   # N/m
var bump_stop_damping := 4000.0      # Ns/m, hydraulic: takes the last of a hard landing
var anti_roll_front := 5000.0        # N per m of left/right difference
var anti_roll_rear := 1800.0

# Engine and transmission
# The curve is built from these numbers, without the turbo
var max_torque := 320.0              # Nm
var torque_rpm := 4000.0
var max_power_hp := 235.0            # metric hp near the redline
var idle_rpm := 950.0
var redline := 6800.0
var gears: Array = [3.0, 2.05, 1.5, 1.15]
var final_drive := 4.6
var reverse_ratio := 3.2
var reverse_max_speed := 8.3
var drivetrain_eff := 0.85
var shift_up_rpm: float:             # automatic gearbox
	get:
		return redline * 0.93
var shift_down_rpm: float:
	get:
		return redline * 0.43
# Turbo (0 = none): boost multiplies the torque of the engine above
var boost_bar := 0.0
var boost_spool := 3000.0            # rpm where it starts to spool, full 1500 rpm later
var boost_lag := 0.35                # s
var shift_time := 0.15
var wheel_inertia_front := 1.70       # kg m^2
var wheel_inertia_rear := 2.80
var engine_inertia := 0.12
var engine_brake := 45.0             # Nm at redline with the throttle shut
var clutch_rpm := 2600.0

# Differentials: open, lsd, torsen, viscous, locked. Each can be switched off
# (= open) while driving.
var front_diff := "open"
var center_diff := "viscous"         # between the axles, all-wheel drive only
var rear_diff := "lsd"
var lsd_preload := 80.0              # Nm, always there
var lsd_power := 0.45                # locking share of the torque on the gas
var lsd_coast := 0.2                 # and off the gas
var torsen_bias := 3.0               # how many times more torque the slower side can get
var viscous_rate := 35.0             # Nm per rad/s of difference

# Brakes
var brake_force := 11500.0            # N, total at full pedal
var brake_bias_front := 0.55

# Tyres on sand: the peak comes at a much larger slip than on asphalt and
# the curve hardly falls behind it (the wheel digs and throws sand)
var tire_mu_front := 0.82
var tire_mu_rear := 0.92
var tire_kappa_peak := 0.30
var tire_alpha_peak_front := 0.22    # rad
var tire_alpha_peak_rear := 0.20
var tire_c := 1.25
var tire_e := 0.3
var load_sensitivity := 0.08

# Resistance
var drag_cda := 1.05
var roll_firm := 0.045               # rolling resistance on firm sand
var roll_soft := 0.14                # added on the softest sand
var soft_grip_loss := 0.25           # share of grip lost on the softest sand

# Steering
var max_steer := 0.60
var steer_rate := 7.0                # rad/s, the fastest the wheels can swing
var hand_speed := 1.6                # rad/s at the front wheels, how fast the driver winds the wheel
var caster_trail := 0.035            # m, more = the wheel comes back harder
var real_steering := true            # false: the driving helper picks the angle


static func from_dict(d: Dictionary) -> BuggyParams:
	var p := BuggyParams.new()
	for key in d.keys():
		if key in p:
			p.set(key, d[key])
		else:
			push_warning("BuggyParams: unknown key '%s'" % key)
	return p


static func load_json(path: String) -> BuggyParams:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("BuggyParams: cannot parse %s" % path)
		return BuggyParams.new()
	return from_dict(data)


## Centre of gravity to the front axle.
func a() -> float:
	return wheelbase * (1.0 - front_weight)


## Centre of gravity to the rear axle.
func b() -> float:
	return wheelbase * front_weight


func drive_front_share() -> float:
	match drivetrain:
		"FWD":
			return 1.0
		"AWD":
			return awd_front_split
		_:
			return 0.0


## Points of the torque curve without boost: rises to max_torque, then falls so
## that max_power_hp is reached near the redline. Power the torque cannot
## deliver at those revs is not available.
func torque_points() -> Array:
	var peak := minf(torque_rpm, redline * 0.8)
	var top := redline * 0.82
	var at_top := minf(max_power_hp * 0.7355 * 9549.0 / top, max_torque)
	return [[1000.0, max_torque * 0.62], [lerpf(1000.0, peak, 0.5), max_torque * 0.87], [peak, max_torque],
			[maxf(top, peak + 1.0), at_top], [redline, at_top * 0.82]]


var _curve: Array = []
var _curve_key := Vector4.ZERO


## Torque without boost, Nm.
func engine_torque(rpm: float) -> float:
	var key := Vector4(max_torque, torque_rpm, max_power_hp, redline)
	if key != _curve_key:
		_curve_key = key
		_curve = torque_points()
	if rpm <= _curve[0][0]:
		return _curve[0][1]
	for i in range(1, _curve.size()):
		if rpm <= _curve[i][0]:
			var t: float = (rpm - _curve[i - 1][0]) / (_curve[i][0] - _curve[i - 1][0])
			return lerpf(_curve[i - 1][1], _curve[i][1], t)
	return _curve[-1][1]


## Boost in bar the turbo is heading for.
func boost_target(rpm: float, throttle: float) -> float:
	if boost_bar <= 0.0:
		return 0.0
	return boost_bar * smoothstep(boost_spool - 300.0, boost_spool + 1500.0, rpm) * clampf(throttle * 1.3, 0.0, 1.0)


## Torque factor at a boost pressure (0.85: the charge is hotter than plain air).
func boost_factor(boost: float) -> float:
	return 1.0 + 0.85 * maxf(boost, 0.0) / 1.013


## [Nm, rpm, hp, rpm] the engine really makes, turbo included.
func peaks() -> Array:
	var out := [0.0, 0.0, 0.0, 0.0]
	var rpm := 1000.0
	while rpm <= redline:
		var t := engine_torque(rpm) * boost_factor(boost_target(rpm, 1.0))
		var hp := t * rpm / 9549.0 / 0.7355
		if t > out[0]:
			out[0] = t
			out[1] = rpm
		if hp > out[2]:
			out[2] = hp
			out[3] = rpm
		rpm += 50.0
	return out


## km/h at the redline in a gear (0 = first).
func gear_speed(i: int) -> float:
	return redline / (float(gears[i]) * final_drive) * TAU / 60.0 * radius_rear * 3.6
