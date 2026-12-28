# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A rotary shoulder, elbow and counter-rotating wrist. The internal
## elbow angle is zero when folded back and PI when straight. The bearing
## stops keep the wrist out of both singular configurations.
static func solve(root: Vector3, requested: Vector3, normal: Vector3, length: float,
		fold: float, open: float) -> Dictionary:
	var delta := requested-root
	var span := delta.length()
	var axis := delta.normalized() if span>0.00001 else Vector3.UP
	var shaft := normal.slide(axis)
	if shaft.length_squared()<1e-8:
		shaft = (Vector3.RIGHT if absf(axis.x)<0.9 else Vector3.UP).slide(axis)
	shaft = shaft.normalized()
	var distance := clampf(span,2.0*length*sin(fold*0.5),2.0*length*sin(open*0.5))
	var angle := 2.0*asin(clampf(distance/(2.0*length),0.0,1.0))
	var mid := root+axis*distance*0.5
	var joint := mid+shaft.cross(axis)*(length*cos(angle*0.5))
	var wrist := root+axis*distance
	return {"elbow":joint,"wrist":wrist,"angle":angle,"clipped":absf(distance-span)>0.0001,"shaft":shaft}


static func travel(start: float, stop: float, phase: float) -> float:
	# Trapezoidal velocity, with a run-up and equal braking distance.
	# Avoid compounding the middle-of-stroke speed of nested smoothsteps.
	const RAMP := 0.22
	var t := clampf((phase-start)/(stop-start),0.0,1.0)
	if t<RAMP: return t*t/(2*RAMP*(1-RAMP))
	if t>1-RAMP: return 1.0-(1-t)*(1-t)/(2*RAMP*(1-RAMP))
	return (t-0.5*RAMP)/(1-RAMP)
