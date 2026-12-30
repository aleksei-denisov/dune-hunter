class_name Surface
extends RefCounted
## What the ground is made of at one point: for the tyres and for the eye.

var grip := 1.0       # times the tyre's grip on firm sand
var soft := 0.0       # 0 firm .. 1 loose: wheels sink and dig in
var peak := 1.0       # times the slip at which the tyre grips best: hard ground is less than 1
var roll := 1.0       # times the rolling resistance on firm sand
var dust := 1.0       # how much the wheels throw up
var color := Color(0.8, 0.6, 0.4)
var ripple := 0.0     # wind ripples (sand)
var crack := 0.0      # dried mud
var rock := 0.0       # bare rock
var snow := 0.0
# what rain does to it: times the grip, times the looseness, added looseness (mud), times the rolling resistance
var rained := Vector4(1, 1, 0, 1)
var film := 0.0       # how well water stays on top as a film: 1 = asphalt, 0 = it soaks away
var pool := 0.0       # standing water under the wheel, 0 .. 1
var cover := 0.0      # sand blown over a road
var name := "песок"


## How much mud a wheel throws here in the rain: clay most, sand and gravel less, asphalt none.
func mud(wet: float) -> float:
	return wet * clampf(dust * (0.45 + 6.0 * rained.z), 0.0, 1.0)


## What packs onto the buggy: mud in the rain, and snow in any weather.
func sticky(wet: float) -> float:
	return maxf(mud(wet), 0.85 * snow)


## Turns the dry ground into wet ground. wet: 0 dry .. 1 after long rain.
func soak(wet: float) -> void:
	grip *= lerpf(1.0, rained.x, wet)
	soft = clampf(soft * lerpf(1.0, rained.y, wet) + rained.z * wet, 0.0, 1.0)
	roll *= lerpf(1.0, rained.w, wet)
	film *= wet
