# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/cargo_arm.gd"
## Waystation's boom works outside the docked stack. The axis of the
## shoulder swivel follows each pallet, while the elbow bends away from
## the pressure hull. Both links are rigid even during a reverse pickup.
const SHOULDER := Vector3(0,0.338,-1.69)
const LENGTH := 2.21
const FOLD := 0.273
const OPEN := 2.581
const LOWER := 1.71
const UPPER := 1.90
const REST := Vector3(0,0.12,-2.52)
const GRIP := 0.75
const TAKE := 0.20
const PUT := 0.80
const AISLE := -2.72
var shoulder: Node3D
var rail_top: Node3D
var current := {}


func build() -> void:
	# Two braced rails bolt to the stationary side of the docking ring.
	for d: float in [-1,1]:
		var root := Vector3(0.19*d,0.342,-0.442)
		strut(self,root,SHOULDER+Vector3.RIGHT*0.087*d,0.053,ALLOY)
		strut(self,root+Vector3.UP*0.114,SHOULDER,0.031,STEEL)
		strut(self,root,SHOULDER-Vector3.RIGHT*0.087*d,0.022,HONEY)
	# Rails follow the axis of the locked spacecraft. The upper length
	# belongs to the loft. The lower cantilever clears the transfer ship.
	rail_top = pivot(self)
	for d in [-1,1]:
		var origin := SHOULDER+Vector3(0.135*d,0,0.158)
		strut(self,origin-Vector3.UP*(LOWER+0.22),origin,0.044,ALLOY)
		strut(rail_top,origin,origin+Vector3.UP*(UPPER+0.22),0.044,ALLOY)
		for j in 2:
			var frame := self if j==0 else rail_top
			var stop := origin+Vector3.UP*(-LOWER-0.18 if j==0 else UPPER+0.18)
			plate(frame,stop,Vector3(0.121,0.09,0.134),HONEY,0.023)
			var at := origin.lerp(stop,0.78)
			strut(frame,at,at+Vector3.BACK*(0.283 if j else 0.065),0.046,STEEL)
			for k in range(1,9):
				var bar := origin.lerp(stop,k*0.105)
				block(frame,bar+Vector3.FORWARD*0.045,Vector3(0.067,0.024,0.013),OXIDE if k%4 else ALLOY)
		strut(self,origin-Vector3.UP*1.52,origin+Vector3.BACK*0.28,0.024,BRASS)
	carriage = pivot(self,SHOULDER)
	plate(carriage,Vector3.BACK*0.104,Vector3(0.411,0.306,0.164),CARBON,0.042)
	for d: float in [-1,1]:
		plate(carriage,Vector3(0.148*d,0,0.112),Vector3(0.116,0.389,0.163),BRASS,0.016)
		strut(carriage,Vector3(0.174*d,-0.134,0.1),Vector3.ZERO,0.055,ALLOY)
	for i in 3:
		block(carriage,Vector3(-0.046+i*0.046,-0.128,0.011),Vector3(0.027,0.026,0.022),MINT,true)
	build_links(LENGTH)
	shoulder = pivot(self,SHOULDER)
	elbow = pivot(self)
	wrist = pivot(self)
	bearing(shoulder,Vector3.ZERO,0.162,true)
	bearing(elbow,Vector3.ZERO,0.177,true)
	bearing(wrist,Vector3.ZERO,0.132,true)
	for d in [-1,1]:
		var pin := Vector3(d*0.159,0,0)
		strut(elbow,pin,pin+Vector3.RIGHT*d*0.009,0.076,OXIDE,24)
		block(elbow,pin+Vector3.RIGHT*d*0.011,Vector3(0.01,0.103,0.017),CERAMIC)
	strut(wrist,Vector3.ZERO,Vector3.FORWARD*0.22,0.083,ALLOY,20)
	plate(wrist,Vector3.FORWARD*0.222,Vector3(0.27,0.42,0.091),STEEL,0.042)
	for d: float in [-1,1]:
		var jaw := pivot(wrist)
		jaws.append(jaw)
		strut(jaw,Vector3(0,-d*0.177,-0.22),Vector3(0,0,-0.22),0.053,ALLOY,12)
		plate(jaw,Vector3(0,0,-0.297),Vector3(0.176,0.057,0.198),HONEY,0.018)
		block(jaw,Vector3(0,-d*0.023,-0.354),Vector3(0.135,0.028,0.092),CARBON)
	instance_fittings(self,links+[carriage,rail_top,shoulder,elbow,wrist]+jaws)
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
	var along := Arm.Joint.travel(0.29,0.62,t) if central else Arm.Joint.travel(0.42,0.80,t)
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
	var q := Vector3(cos(arc)*r,SHOULDER.y+sin(arc)*r,lerpf(REST.z,target.z,Arm.Joint.travel(0.65,1.0,t)))
	if cargo.origin.y<0:
		q.y = lerpf(REST.y,target.y,t)
		q.x = lerpf(REST.x,target.x,smoothstep(0.0,0.54,t))
		q.z = lerpf(REST.z,target.z,Arm.Joint.travel(0.55,0.91,t))
		q.x += signf(target.x)*0.54*sin(PI*t)
	reach(q,aim,smoothstep(TAKE-0.038,TAKE,close))


static func solve(goal: Vector3) -> Dictionary:
	# Two finite stops, with eased travel away from the berthing ring.
	var rail := UPPER*Arm.Joint.travel(1.05,3.98,goal.y)-LOWER*Arm.Joint.travel(0.42,2.69,-goal.y)
	var root := SHOULDER+Vector3.UP*rail
	var pose := Arm.Joint.solve(root,goal,(goal-root).cross(Vector3.FORWARD),LENGTH,FOLD,OPEN)
	pose.root = root
	return pose


func reach(goal: Vector3, orientation: Basis, grip: float) -> void:
	current = solve(goal)
	carriage.position = current.root
	var normal: Vector3 = current.shaft
	var upper: Vector3 = (current.elbow-current.root).normalized()
	var lower: Vector3 = (current.wrist-current.elbow).normalized()
	shoulder.transform = Transform3D(Basis(normal,upper,normal.cross(upper)),current.root)
	elbow.transform = Transform3D(Basis(normal,lower,normal.cross(lower)),current.elbow)
	links[0].transform = shoulder.transform
	links[1].transform = elbow.transform
	wrist.transform = Transform3D(orientation,current.wrist)
	for i in range(2):
		jaws[i].position.y = (2*i-1)*lerpf(0.506,0.379,grip)
