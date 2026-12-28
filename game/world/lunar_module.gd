# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Four folding outriggers, insulated descent deck and a two-seat cabin.
## The foot contact plane is FEET metres below the vehicle origin.
const Exhaust := preload("res://game/world/exhaust.gd")
const FEET := 1.53
var legs: Array[Node3D] = []
var plume: Exhaust
var sample_drill: Node3D
var sample_lamp: MeshInstance3D


func build() -> void:
	var deck := turn(self,[0.312,-0.082, 0.828,-0.088, 0.904,-0.173,
		0.902,-0.651, 0.791,-0.77, 0.282,-0.791,0.28,-0.095],BRASS,0,8)
	insulate(deck)
	belt(self,-0.116,0.071,0.856,CARBON)
	ring(self,-0.749,0.047,0.786,STEEL)
	turn(self,[0.19,-0.662,0.173,-0.807,0.214,-0.878,0.356,-1.147,0.36,-1.181,
		0.325,-1.182,0.121,-0.851,0,-0.843],INCONEL,3)
	belt(self,-1.163,0.028,0.367,STEEL)
	ring(self,-0.815,0.069,0.18,SHADOW)
	turn(self,[0,1.053, 0.356,1.053, 0.49,0.947, 0.622,0.772, 0.686,0.388,
		0.681,0.029, 0.631,-0.082, 0,-0.101],CERAMIC,1,16)
	belt(self,0.02,0.103,0.694,STEEL)
	belt(self,0.112,0.058,0.699,OXIDE)
	belt(self,0.928,0.038,0.527,ALLOY)
	port(self,Vector3(0,1.192,0))
	for d: float in [-1,1]:
		var cabin := pivot(self,Vector3.ZERO,d*0.382)
		var frame := pivot(cabin,Vector3(0,0.547,0.643))
		frame.rotation.x = -0.134
		plate(frame,Vector3.ZERO,Vector3(0.472,0.457,0.112),STEEL,0.072,0.79)
		plate(frame,Vector3(0,0,0.064),Vector3(0.409,0.396,0.031),ALLOY,0.054,0.79)
		plate(frame,Vector3(0,0,0.087),Vector3(0.367,0.348,0.036),SHADOW,0.048,0.79)
		port_glass.shader = PortGlass
		var glass := plate(frame,Vector3(0,0,0.11),Vector3(0.313,0.307,0.014),GLASS,0.039,0.79)
		glass.material_override = port_glass
		for i in range(3):
			strut(frame,Vector3(0.201*d,0.12-i*0.117,0.038),Vector3(0.201*d,0.12-i*0.117,0.075),0.012,INCONEL,6)
		var cylinder_mount := pivot(self,Vector3(0.693*d,0.207,-0.111))
		turn(cylinder_mount,[0,0.429,0.104,0.402,0.173,0.334,0.189,0.238,0.19,-0.201,
			0.172,-0.264,0.074,-0.323,0,-0.334],ALLOY,0,24)
		for cap: float in [-0.152,0.19]:
			belt(cylinder_mount,cap,0.048,0.2,STEEL)
		plate(self,Vector3(d*0.522,0.23,0.433),Vector3(0.221,0.18,0.163),CARBON,0.047)
		light_capsule(self,Vector3(d*0.534,0.224,0.523),0.043,WHITE)
		var bank := pivot(self,Vector3(d*0.67,0.659,-0.078),d*PI/2)
		plate(bank,Vector3.ZERO,Vector3(0.278,0.134,0.242),STEEL)
		for j in [-1,1]:
			var nozzle := pivot(bank,Vector3(j*0.077,0,0.102))
			nozzle.rotation.x = -PI/2.0
			turn(nozzle,[0.026,0,0.059,-0.117,0.047,-0.12,0,-0.03],DARK,3,16)
	var hatch := pivot(self,Vector3(0,0.432,-0.63),PI)
	plate(hatch,Vector3.ZERO,Vector3(0.676,0.675,0.129),STEEL,0.176)
	plate(hatch,Vector3(0,0,0.082),Vector3(0.568,0.578,0.065),CERAMIC,0.163)
	strut(hatch,Vector3(-0.15,0,0.131),Vector3(0.15,0,0.131),0.029,OXIDE)
	stencil(self,Vector3(0,0.217,0.685),"LARK   /   LM",0.062,CARBON)
	receive_dish(self,Vector3(-0.488,0.884,-0.357),0.473,0.755)
	strut(self,Vector3(0.534,0.643,-0.215),Vector3(0.613,1.284,-0.244),0.016,SILVER)
	light_capsule(self,Vector3(0.613,1.284,-0.244),0.033,MINT)
	for i in range(4):
		var socket := pivot(self,Vector3.ZERO,TAU*(i+0.5)/4.0)
		plate(socket,Vector3(0,-0.343,0.873),Vector3(0.318,0.411,0.194),STEEL,0.053)
		var knee := pivot(socket,Vector3(0,-0.323,0.884))
		legs.append(knee)
		strut(knee,Vector3(-0.18,0,0),Vector3(0.18,0,0),0.082,ALLOY)
		strut(knee,Vector3.ZERO,Vector3(0,-0.823,0.669),0.058,BRASS)
		strut(knee,Vector3(0,-0.64,0.520),Vector3(0,-1.131,0.92),0.043,ALLOY)
		for d: float in [-1,1]:
			strut(knee,Vector3(0.129*d,-0.282,-0.01),Vector3(0,-0.749,0.61),0.023,STEEL)
			strut(knee,Vector3(0.129*d,0,0),Vector3(0.129*d,-0.29,0),0.019,SILVER)
		var foot := pivot(knee,Vector3(0,-1.15,0.93))
		turn(foot,[0,0.072,0.057,0.072,0.113,0.026,0.196,-0.011,0.196,-0.038,0.168,-0.057,
			0,-0.057],ALLOY,0,24)
		belt(foot,-0.028,0.021,0.199,BRASS)
		if i==1:
			for j in range(6):
				strut(knee,Vector3(-0.125,-0.17*j,0.12+j*0.137),Vector3(0.125,-0.17*j,0.12+j*0.137),0.019,SILVER)
	plate(self,Vector3(0,-0.572,0.812),Vector3(0.276,0.226,0.17),STEEL,0.03)
	var guide := pivot(self,Vector3(0,-0.615,0.80))
	ring(guide,-0.051,0.209,0.124,ALLOY)
	ring(guide,-0.144,0.051,0.135,INCONEL)
	sample_drill = pivot(self,Vector3(0,-0.679,0.80))
	ring(sample_drill,0.252,0.54,0.052,SILVER)
	ring(sample_drill,-0.115,0.302,0.093,STEEL)
	ring(sample_drill,-0.265,0.165,0.067,BRASS)
	for j in range(5):
		ring(sample_drill,-0.284+j*0.026,0.009,0.077,INCONEL)
	sample_lamp = block(self,Vector3(0,-0.418,0.867),Vector3(0.062,0.087,0.038),MINT,true)
	instance_fittings(self,legs+[sample_drill,sample_lamp])
	gear(0.0)


func gear(t: float) -> void:
	for joint: Node3D in legs:
		joint.rotation.x = 0.592*(1.0-t)


func motion(s: Dictionary, seconds: float) -> void:
	var l: Dictionary = s.lander
	var slide := smoothstep(0.0,2.0,s.time-l.gear_at)
	gear(slide if l.gear else (1.0-slide if l.gear_at>=0.0 else 0.0))
	if not plume:
		plume = Exhaust.new()
		add_child(plume)
		plume.position.y = -1.16
		plume.scale = Vector3(0.55,0.51,0.55)
	var flash := 1.0-smoothstep(0.0,0.82,s.time-l.burn_at) if l.burn_at>=0.0 else 0.0
	plume.burn(maxf(s.throttle,flash),seconds,1.0)
	sample_lamp.visible = l.sample
	var time: float = s.time-l.sample_at
	var dip := smoothstep(0,0.95,time)*(1.0-smoothstep(1.7,2.71,time))
	sample_drill.position.y = -0.679-(0.514*dip if l.sample_at>=0.0 and l.phase=="surface" else 0.0)
	sample_drill.rotation.y = dip*seconds*2.0 if l.sample_at>=0.0 else 0.0
