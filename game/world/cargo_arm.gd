# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## A planar shoulder and elbow, counter-rotated wrist, short linear
## spindle and a pair of opposed jaws. Nothing changes the link lengths.
const Arm := preload("res://game/model/manipulator.gd")
var links: Array[Node3D] = []
var carriage: Node3D
var elbow: Node3D
var wrist: Node3D
var slide: Node3D
var jaws: Array[Node3D] = []


func build() -> void:
	var p := Arm.ROOT
	carriage = pivot(self,p)
	for d in [-1,1]:
		var start := p+Vector3(d*0.066,-0.196,-0.127)
		strut(self,start,start+Vector3.UP*(Arm.RAIL+0.372),0.027,ALLOY)
		plate(self,start,Vector3(0.048,0.043,0.045),BRASS)
		strut(carriage,Vector3(0,d*0.11,-0.116),Vector3.ZERO,0.046,SILVER)
	plate(carriage,Vector3(0,0,-0.11),Vector3(0.211,0.293,0.068),STEEL,0.024)
	bearing(carriage,Vector3.ZERO,0.111)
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
	instance_fittings(self,links+[carriage,elbow,wrist,slide]+jaws)
	pose(Arm.placement(0,""))


func build_links(length: float) -> void:
	for i in range(2):
		var n := pivot(self)
		links.append(n)
		var heavy := length>1.8
		var size := 1.0 if heavy else 0.64
		var width := 0.161*size
		var face := 0.192*size
		# Box-section forgings with cutaway webs, power looms and
		# contrasting end yokes make each rigid member easy to follow.
		plate(n,Vector3.UP*length*0.5,Vector3(width,length-0.108,face),STEEL,0.037)
		for d: float in [-1,1]:
			var panel := pivot(n,Vector3(0,0,face*0.47*d),PI if d<0 else 0.0)
			plate(panel,Vector3(0,length*0.5,0),Vector3(width*1.12,length-0.34*size,0.035*size),CERAMIC,0.016*size)
			for k in 5:
				plate(panel,Vector3(0,length*(0.43+0.078*k),0.018*size),Vector3(width*0.63,0.049*size,0.012),CARBON,0.008)
			for edge: float in [-1,1]:
				var pin := Vector3(width*0.573*edge,0,0)
				strut(panel,pin+Vector3.UP*0.138,pin+Vector3.UP*(length-0.138),0.014*size,BRASS if edge<0 else ALLOY)
			var mark := stencil(panel,Vector3(0,length*0.282,0.023*size),"TW   /   B%d" % (i+1),0.049*size,STEEL)
			mark.rotation.z = PI*0.5
		for end in 2:
			var joint := pivot(n,Vector3.UP*length*end)
			if end: joint.rotation.x = PI
			plate(joint,Vector3.UP*0.144*size,Vector3(0.203,0.133,0.236)*size,OXIDE if i==0 else BRASS,0.025*size)
			plate(joint,Vector3.UP*0.216*size,Vector3(0.213,0.028,0.245)*size,SHADOW,0.01)
			for side in [-1,1]:
				var cheek := Vector3(0.083*size*side,0,0)
				strut(joint,cheek,cheek+Vector3.UP*0.158*size,0.052*size,ALLOY)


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
	carriage.position = p.root
	elbow.position = p.elbow
	wrist.position = p.wrist
	for i in range(2):
		var a: Vector3 = p.root if i==0 else Vector3(Arm.INNER_X,elbow.position.y,elbow.position.z)
		var delta := (elbow.position if i==0 else wrist.position)-a
		links[i].transform = Transform3D(Basis(Vector3.RIGHT,atan2(delta.z,delta.y)),a)
	slide.position.x = -Arm.REACH*(1-p.reach)
	for i in range(2):
		jaws[i].position.y = (-1 if i==0 else 1)*lerpf(0.084,0.041,p.grip)
