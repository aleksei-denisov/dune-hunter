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
var mass := 780.0                    # kg, everything including wheels and driver
var unsprung_front := 28.0           # kg per front wheel
var unsprung_rear := 38.0
var wheelbase := 2.75                # m
var front_weight := 0.42
var cg_height := 0.56                # m above the ground at rest
var track_width := 1.75
var clearance := 0.40                # m under the belly at rest
var inertia_pitch := 620.0           # kg m^2
var inertia_yaw := 950.0
var inertia_roll := 260.0

# Wheels: the tyre is a spring too
var radius_front := 0.36
var radius_rear := 0.40
var tyre_stiffness := 110000.0       # N/m
var tyre_damping := 700.0            # Ns/m

# Suspension, all at the wheel
var travel_front := 0.42             # m
var travel_rear := 0.46
var spring_front := 8800.0           # N/m
var spring_rear := 11200.0
var damper_bump_front := 850.0       # Ns/m, wheel moving up
var damper_bump_rear := 1050.0
var damper_rebound_front := 1500.0
var damper_rebound_rear := 1900.0
var bypass_gain := 2.4               # damping multiplier at the end of the bump travel
var bump_stop_length := 0.09         # m of travel with the bump stop in contact
var bump_stop_stiffness := 90000.0   # N/m
var anti_roll_front := 3500.0        # N per m of left/right difference
var anti_roll_rear := 1200.0

# Engine and transmission
var torque_curve: Array = [[1000, 140], [4000, 225], [6800, 175]]
var idle_rpm := 950.0
var redline := 6800.0
var gears: Array = [3.0, 2.05, 1.5, 1.15]
var final_drive := 4.6
var reverse_ratio := 3.2
var reverse_max_speed := 8.3
var drivetrain_eff := 0.85
var shift_up_rpm := 6300.0
var shift_down_rpm := 2900.0
var shift_time := 0.15
var wheel_inertia_front := 1.3       # kg m^2
var wheel_inertia_rear := 2.2
var engine_inertia := 0.12
var engine_brake := 45.0             # Nm at redline with the throttle shut
var clutch_rpm := 2600.0
var front_diff := "open"             # open, lsd, locked
var rear_diff := "lsd"
var lsd_preload := 80.0
var lsd_power := 0.45
var lsd_coast := 0.2

# Brakes
var brake_force := 7500.0            # N, total at full pedal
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
var steer_rate := 3.5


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


func engine_torque(rpm: float) -> float:
	var pts := torque_curve
	if rpm <= pts[0][0]:
		return float(pts[0][1])
	for i in range(1, pts.size()):
		if rpm <= pts[i][0]:
			var t := (rpm - float(pts[i - 1][0])) / (float(pts[i][0]) - float(pts[i - 1][0]))
			return lerpf(float(pts[i - 1][1]), float(pts[i][1]), t)
	return float(pts[pts.size() - 1][1])
