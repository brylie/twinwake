# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## A planar shoulder and elbow, counter-rotated wrist, short linear
## spindle and a pair of opposed jaws. Nothing changes the link lengths.
const Arm := preload("res://game/model/manipulator.gd")
var links: Array[Node3D] = []
var elbow: Node3D
var wrist: Node3D
var slide: Node3D
var jaws: Array[Node3D] = []


func build() -> void:
	var p := Arm.ROOT
	plate(self,p-Vector3(0,0,0.115),Vector3(0.255,0.376,0.185),STEEL,0.06)
	for side: int in [-1,1]:
		strut(self,p+Vector3(0,side*0.19,-0.168),p,0.052,SILVER)
	bearing(self,p,0.111)
	build_links(Arm.LENGTH)
	elbow = pivot(self)
	bearing(elbow,Vector3.RIGHT*(Arm.INNER_X-Arm.ROOT.x)*0.5,0.106,true)
	wrist = pivot(self)
	bearing(wrist,Vector3.ZERO,0.082)
	strut(wrist,Vector3.ZERO,Vector3(0.071,0,0),0.058,STEEL)
	slide = pivot(wrist)
	strut(slide,Vector3(0.028,0,0),Vector3(0.104,0,0),0.039,ALLOY)
	plate(slide,Vector3(0.108,0,0),Vector3(0.04,0.215,0.083),CARBON,0.022)
	for d: int in [-1,1]:
		var jaw := pivot(slide)
		jaws.append(jaw)
		plate(jaw,Vector3(0.131,0,0),Vector3(0.063,0.041,0.095),ALLOY)
		plate(jaw,Vector3(0.169,0,0),Vector3(0.082,0.026,0.079),BRASS,0.009)
		block(jaw,Vector3(0.169,-0.014*d,0),Vector3(0.057,0.01,0.067),SHADOW)
		block(jaw,Vector3(0.199,-0.015*d,0),Vector3(0.012,0.023,0.079),STEEL)
	instance_fittings(self,links+[elbow,wrist,slide]+jaws)
	pose(Arm.placement(0,""))


func build_links(length: float) -> void:
	for i in range(2):
		var n := pivot(self)
		links.append(n)
		ring(n,length*0.5,length-0.09,0.053,STEEL)
		turn(n,[0.052,length-0.156,0.065,length-0.19,0.065,0.19,0.052,0.156],CERAMIC,1,24)
		for y: float in [0.19,0.255,length-0.255,length-0.19]:
			ring(n,y,0.037,0.067,OXIDE if y>0.24 and y<length-0.24 else CARBON)
		for side: int in [-1,1]:
			var x := 0.044*side
			for y: float in [0.092,length-0.092]:
				ring(n,y,0.084,0.061,ALLOY)
			strut(n,Vector3(x,0.097,0.05),Vector3(x,length-0.097,0.05),0.008,INCONEL,8)
		var mark := stencil(n,Vector3(0,length*0.4,0.068),"TW   /   R%d" % (i+1),0.041,STEEL)
		mark.rotation.z = PI*0.5


func bearing(n: Node3D, at: Vector3, r: float, across: bool=false) -> void:
	var width := 0.127 if across else 0.064
	var axis := Vector3.RIGHT
	strut(n,at-axis*width,at+axis*width,r,STEEL,32)
	for side: int in [-1,1]:
		var end := at+axis*width*side
		strut(n,end,end+axis*0.014*side,r*0.84,ALLOY,32)
		strut(n,end,end+axis*0.021*side,r*0.54,CARBON,24)
		strut(n,end,end+axis*0.024*side,r*0.36,BRASS,10)
		for k in range(8):
			var a := k*TAU/8
			var dot_at := end+Vector3(0,cos(a),sin(a))*r*0.67
			strut(n,dot_at,dot_at+axis*0.017*side,0.008,INCONEL,6)


func pose(p: Dictionary) -> void:
	elbow.position = p.elbow
	wrist.position = p.wrist
	for i in range(2):
		var a := Arm.ROOT if i==0 else Vector3(Arm.INNER_X,elbow.position.y,elbow.position.z)
		var delta := (elbow.position if i==0 else wrist.position)-a
		links[i].transform = Transform3D(Basis(Vector3.RIGHT,atan2(delta.z,delta.y)),a)
	slide.position.x = -Arm.REACH*(1-p.reach)
	for i in range(2):
		jaws[i].position.y = (-1 if i==0 else 1)*lerpf(0.084,0.041,p.grip)
