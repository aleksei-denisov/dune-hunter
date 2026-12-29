class_name Ground
extends RefCounted
## What the wheels stand on. The base class is an even plane, tilted by
## `slope` (rise per metre towards -Z), for the physics tests.
## x and z are world metres in double precision.

var slope := 0.0
var soft := 0.0


func height(_x: float, z: float) -> float:
	return -z * slope


## 0 = firm packed sand, 1 = loose sand that swallows wheels.
func softness(_x: float, _z: float) -> float:
	return soft


func normal(x: float, z: float, e := 0.3) -> Vector3:
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()
