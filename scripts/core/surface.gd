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
var cover := 0.0      # sand blown over a road
var name := "песок"
