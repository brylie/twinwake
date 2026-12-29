# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Power distribution bridge. The deck, two pairs of handholds, receiver
## shoes and socket heads all use the same metre frame as the host.
const Frame := preload("res://game/world/service_frame.gd")
const Beam := Frame.Yard.Beam
const Motion := Beam.Motion
const Walk := Beam.Walk
const ORIGIN := Vector3.UP*Motion.PORT
var member: Node3D
var rack: Node3D
var heads: Array[Node3D] = []
var tabs: Array[MeshInstance3D] = []
var handles: Array[Node3D] = []
var latches: Array[Node3D] = []
var line := Frame.Line.new()
var tug: Node3D


func build() -> void:
	member = pivot(self)
	rack = pivot(self,Motion.RACK-ORIGIN)
	rack.basis = Basis(Motion.banked())
	for z: float in [-0.064,0.049]:
		for y: float in [-0.126,0.126]:
			strut(member,Vector3(-1.861,y,z),Vector3(1.861,y,z),0.025,ALLOY)
		for j in 12:
			var y := 0.126 if j%2 else -0.126
			var x := -1.368+j*0.228
			strut(member,Vector3(x,y,z),Vector3(x+0.228,-y,z),0.019,STEEL)
			strut(member,Vector3(x,-y,z),Vector3(x,y,z),0.012,INCONEL)
			if z>0: hinge(member,Vector3(x,y,0.06),0.031)
	for j in 3:
		var y := -0.038+j*0.038
		strut(member,Vector3(-1.567,y,0),Vector3(1.567,y,0),0.016,[BRASS,OXIDE,CARBON][j],10)
	var block_at := Vector3(0,0,0.022)
	plate(member,block_at,Vector3(0.726,0.249,0.168),STEEL,0.042)
	plate(member,block_at+Vector3.BACK*0.083,Vector3(0.656,0.201,0.041),CERAMIC,0.018)
	stencil(member,Vector3(0,0.018,0.128),"PWR   /   84 KG",0.063,DARK)
	for i in 8:
		block(member,Vector3(-0.175+i*0.05,-0.062,0.128),Vector3(0.026,0.018,0.009),BRASS if i in [3,4] else CARBON)
	for i in 2:
		var d := -1.0 if i==0 else 1.0
		var tint := HONEY if i==0 else MINT
		var end := pivot(member,Motion.offset(i))
		plate(end,Vector3.ZERO,Vector3(0.382,0.288,0.22),SILVER,0.041)
		plate(end,Vector3(0,0,0.103),Vector3(0.318,0.245,0.029),CARBON,0.031)
		stencil(end,Vector3(0,0.013,0.121),"L" if i==0 else "R",0.142,tint)
		block(end,Vector3(0,-0.094,0.12),Vector3(0.218,0.013,0.005),tint,true)
		for sign_x in [-1,1]:
			var bar := pivot(end,Vector3(sign_x*Frame.HANDLE_X,0,Frame.HANDLE_Z))
			handles.append(bar)
			strut(bar,Vector3.DOWN*0.123,Vector3.UP*0.123,0.024,CARBON,16)
			for sign_y in [-1,1]:
				var pin: Vector3 = Vector3.UP*0.123*sign_y
				strut(bar,pin,pin+Vector3.FORWARD*0.12,0.027,ALLOY)
				strut(bar,pin,pin*0.72,0.029,tint)
				hinge(bar,pin,0.03)
		var pin := pivot(member,Beam.bolt(i)-Motion.GOAL)
		heads.append(pin)
		plate(member,Vector3(d*Beam.BOLT_X,0,0),Vector3(0.212,0.332,0.155),STEEL,0.023)
		strut(pin,Vector3.FORWARD*0.056,Vector3.ZERO,0.066,ALLOY,6)
		strut(pin,Vector3.FORWARD*0.014,Vector3.BACK*0.002,0.041,INCONEL,6)
		block(pin,Vector3(0.052,0,0),Vector3(0.024,0.009,0.007),WHITE)
		var pad := pivot(self,Motion.target(i)-ORIGIN)
		strut(pad,Vector3(-d*0.625,-0.599,-1.103),Vector3.FORWARD*0.209,0.078,ALLOY)
		strut(pad,Vector3(-d*0.546,-1.126,-1.143),Vector3(d*0.238,0,-0.212),0.048,STEEL)
		strut(pad,Vector3(-d*0.323,-0.647,-0.745),Vector3(d*0.244,0,-0.219),0.032,BRASS)
		plate(pad,Vector3(0,0,-0.199),Vector3(0.772,0.455,0.133),STEEL,0.05)
		for k in [-1,1]:
			var shoe := pivot(pad,Vector3(0,k*0.222,-0.167))
			latches.append(shoe)
			plate(shoe,Vector3(0,0,0.101),Vector3(0.349,0.075,0.231),ALLOY)
			plate(shoe,Vector3(0,0,0.216),Vector3(0.335,0.083,0.045),tint)
		tabs.append(block(pad,Vector3(0,0.279,-0.105),Vector3(0.212,0.04,0.031),HONEY,true))
		# A cradle forks from the collar, clear of the service unit.
		var back := Vector3(0.291*d,0.07,-2.36)
		strut(rack,back,Vector3(0.75*d,0,-0.14),0.049,STEEL)
		strut(rack,Vector3(0.173*d,0.289,-1.958),Vector3(0.645*d,-0.12,-0.133),0.031,ALLOY)
		plate(rack,Vector3(0.714*d,-0.123,-0.121),Vector3(0.19,0.174,0.132),BRASS)
		hinge(rack,Vector3(0.712*d,-0.127,-0.086),0.089)
	add_child(line)
	line.shade = Color("cda571")
	tug = pivot(member,Motion.offset(1)+Vector3.BACK*0.198)
	plate(tug,Vector3.ZERO,Vector3(0.339,0.372,0.167),CERAMIC,0.034)
	plate(tug,Vector3(0,0,0.078),Vector3(0.262,0.214,0.041),STEEL)
	stencil(tug,Vector3(0,0,0.109),"ASSIST",0.047,MINT)
	for k in [-1,1]:
		strut(tug,Vector3(0.122*k,0,0),Vector3(0.122*k,0,0.15),0.044,INCONEL)
		strut(tug,Vector3(0,0.128*k,0),Vector3(0,0.229*k,0),0.046,INCONEL)
	instance_fittings(self,heads+tabs+handles+latches+[member,rack,tug])


func present(f: Dictionary, installed: bool, time: float) -> void:
	var b: Dictionary = f.get("beam",{})
	visible = installed or not b.is_empty()
	if not visible: return
	var fixed: bool = b.is_empty() or b.phase=="fixed"
	rack.visible = not fixed
	line.visible = not fixed and b.phase in ["flight","reel"]
	tug.visible = not fixed and b.get("assist",false)
	member.position = (Motion.GOAL if fixed else Walk.position(b.body))-ORIGIN
	member.basis = Basis.IDENTITY if fixed else Basis(Walk.attitude(b.body))
	for i in 2:
		var caught: bool = fixed or b.phase in ["lock","bolts"] or b.pin==i
		var done: bool = fixed or b.ends[i].done
		var turns: float = 1.0 if done else Beam.torque(b.ends[i],time)/Beam.TORQUE[i]
		heads[i].rotation.z = -TAU*2.0*turns
		heads[i].position.z = 0.126-0.023*turns
		var indicator := MINT if done else (GLASS if caught else HONEY)
		tabs[i].material_override = material(indicator,true)
		for j in 2:
			var sign_y := -1.0 if j==0 else 1.0
			latches[2*i+j].rotation.x = sign_y*(0.144 if caught else -0.51)
	if line.visible:
		var a := rack.transform*Vector3(0,0,-0.496)
		var z := member.transform*Vector3(0,0,-0.102)
		var points := PackedVector3Array()
		for j in 19:
			var u := j/18.0
			var bow := Vector3(-0.265,-0.141,-0.124)*(0.18 if b.phase=="reel" else 1.0)
			points.append(a.lerp(z,u)+bow*sin(PI*u))
		line.sweep(points,0.006,false)
