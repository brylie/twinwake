# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/cargo_arm.gd"
## Waystation's boom works outside the docked stack. The axis of the
## shoulder swivel follows each pallet, while the elbow bends away from
## the pressure hull. Both links are rigid even during a reverse pickup.
const SHOULDER := Vector3(0,0.338,-1.69)
const LENGTH := 2.56
const REST := Vector3(0,-0.42,-2.61)
const GRIP := 0.75
const TAKE := 0.20
const PUT := 0.80
const AISLE := -2.72
var shoulder: Node3D


func build() -> void:
	# Two braced rails bolt to the stationary side of the docking ring.
	for d: float in [-1,1]:
		var root := Vector3(0.19*d,0.342,-0.442)
		strut(self,root,SHOULDER+Vector3.RIGHT*0.087*d,0.053,ALLOY)
		strut(self,root+Vector3.UP*0.114,SHOULDER,0.031,STEEL)
		strut(self,root,SHOULDER-Vector3.RIGHT*0.087*d,0.022,HONEY)
	plate(self,SHOULDER+Vector3.BACK*0.13,Vector3(0.37,0.236,0.24),CARBON,0.063)
	build_links(LENGTH)
	shoulder = pivot(self,SHOULDER)
	elbow = pivot(self)
	wrist = pivot(self)
	for joint: Node3D in [shoulder,elbow,wrist]:
		bearing(joint,Vector3.ZERO,0.124,true)
	strut(wrist,Vector3.ZERO,Vector3.FORWARD*0.22,0.083,ALLOY,20)
	plate(wrist,Vector3.FORWARD*0.222,Vector3(0.27,0.42,0.091),STEEL,0.042)
	for d: float in [-1,1]:
		var jaw := pivot(wrist)
		jaws.append(jaw)
		strut(jaw,Vector3(0,-d*0.177,-0.22),Vector3(0,0,-0.22),0.053,ALLOY,12)
		plate(jaw,Vector3(0,0,-0.297),Vector3(0.176,0.057,0.198),HONEY,0.018)
		block(jaw,Vector3(0,-d*0.023,-0.354),Vector3(0.135,0.028,0.092),CARBON)
	instance_fittings(self,links+[shoulder,elbow,wrist]+jaws)
	park()


static func pallet_pose(source: Transform3D, destination: Transform3D, phase: float, fetch: bool, habitat: bool) -> Transform3D:
	# Pull out along the rack normal first, clear the folded feet and
	# feed tanks, then rotate in the open corridor behind the two ships.
	var t := clampf((phase-TAKE)/(PUT-TAKE),0.0,1.0)
	if fetch: t = 1.0-t
	var start := source.origin
	var end := destination.origin
	var out := smoothstep(0.0,0.18,t)
	var p := start+Vector3(signf(start.x)*0.87,0.115,0)*out
	p.z = lerpf(start.z,AISLE,smoothstep(0.12,0.33,t))
	var central := habitat or absf(end.x)<0.20
	# Stay outboard until the wrist has passed the shoulder. Crossing
	# underneath a central socket first makes the elbow singular.
	var cross := smoothstep(0.59,0.8,t) if central else smoothstep(0.30,0.51,t)
	var along := smoothstep(0.29,0.62,t) if central else smoothstep(0.42,0.80,t)
	p.x = lerpf(p.x,end.x,cross)
	p.y = lerpf(p.y,end.y,along)
	p.z = lerpf(p.z,end.z,smoothstep(0.81,1.0,t))
	var b := source.basis.orthonormalized().slerp(destination.basis.orthonormalized(),smoothstep(0.29,0.64,t))
	return Transform3D(b,p)


func park() -> void:
	reach(REST,Basis(Vector3.UP,PI),0.0)


func handle(cargo: Transform3D, phase: float) -> void:
	var close := minf(phase,1.0-phase)
	var target := cargo.origin+cargo.basis.z*GRIP
	var rest := Basis(Vector3.UP,PI)
	# Reach the outboard face through empty space. The pallet stays
	# seated until the jaws close and stays still while they release.
	var t := smoothstep(0.0,TAKE-0.034,close)
	var aim := rest.slerp(cargo.basis,t)
	# Sweep around the shoulder on the way to the far rack. A straight
	# path through its swivel axis would flip the elbow near the collar.
	var xy := Vector2(target.x,target.y-SHOULDER.y)
	var arc := lerp_angle(-PI*0.5,xy.angle(),t)
	var r := lerpf(SHOULDER.y-REST.y,xy.length(),t)
	var q := Vector3(cos(arc)*r,SHOULDER.y+sin(arc)*r,lerpf(REST.z,target.z,smoothstep(0.65,1.0,t)))
	if cargo.origin.y<0:
		q.y = lerpf(REST.y,target.y,t)
		q.x = lerpf(REST.x,target.x,smoothstep(0,0.54,t))
		q.z = lerpf(REST.z,target.z,smoothstep(0.55,0.91,t))
		q.x += signf(target.x)*0.54*sin(PI*t)
	reach(q,aim,smoothstep(TAKE-0.038,TAKE,close))


func reach(goal: Vector3, orientation: Basis, grip: float) -> void:
	var span := goal-SHOULDER
	var axis := span.normalized()
	var normal := axis.cross(Vector3.FORWARD).normalized()
	var altitude := sqrt(maxf(0.0,LENGTH*LENGTH-0.25*span.length_squared()))
	var bend := SHOULDER+span*0.5+normal.cross(axis)*altitude
	var upper := (bend-SHOULDER).normalized()
	var lower := (goal-bend).normalized()
	shoulder.basis = Basis(normal,upper,normal.cross(upper))
	elbow.transform = Transform3D(Basis(normal,lower,normal.cross(lower)),bend)
	links[0].transform = shoulder.transform
	links[1].transform = elbow.transform
	wrist.transform = Transform3D(orientation,goal)
	for i in range(2):
		jaws[i].position.y = (2*i-1)*lerpf(0.506,0.379,grip)
