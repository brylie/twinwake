# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Standard compression rack. The outer envelope is 1.46 × 0.70 × 0.78 m.
## Trail travels in two cassettes with wheels nested in opposing pairs.
const MARK := {"scout":"TRAIL","grid":"POWER / ICE","habitat":"HAB  01","garden":"GROW LAB",
	"mixed":"SUPPLY","food":"RATIONS","water":"WATER","cells":"BATTERY"}


func build(kind: String) -> void:
	var color: Color = {"grid":HONEY,"habitat":OXIDE,"garden":Color("348578"),
		"water":Color("39758c"),"cells":BRASS,"food":Color("b2643f")}.get(kind,STEEL)
	var frame := Size.PALLET
	plate(self,Vector3.ZERO,frame-Vector3(0.055,0.071,0.077),CERAMIC,0.052)
	for d: float in [-1,1]:
		var face := pivot(self,Vector3(0,0,d*(frame.z*0.5-0.037)),0.0 if d>0 else PI)
		plate(face,Vector3.ZERO,Vector3(1.34,0.51,0.036),ALLOY,0.058)
		plate(face,Vector3(0,0.035,0.021),Vector3(1.16,0.355,0.008),color,0.013)
		stencil(face,Vector3(0,0.041,0.026),MARK[kind],0.081,WHITE)
		for y: float in [-0.326,0.326]:
			block(face,Vector3(0,y,-0.05),Vector3(1.45,0.045,0.16),CARBON)
		for i in range(2):
			block(face,Vector3(-0.2+i*0.4,-0.195,0.021),Vector3(0.173,0.045,0.023),STEEL)
		for j in range(4):
			block(face,Vector3(0.292+j*0.031,0.17,0.028),Vector3(0.015,0.036,0.012),WHITE)
		var x := 0.489*d
		block(self,Vector3(x,0,0),Vector3(0.059,0.674,0.778),CARBON)
		plate(face,Vector3(x,-0.04,0.029),Vector3(0.095,0.14,0.014),BRASS)
		strut(self,Vector3(d*0.716,0,-0.177),Vector3(d*0.716,0,0.177),0.014,INCONEL)
	instance_fittings(self)


func cassette(side: float) -> void:
	# Two 0.73 m mesh tyres, axle ends and folded frame on each side.
	var deck := plate(self,Vector3(0,0,-0.14),Vector3(1.653,0.829,0.254),ALLOY,0.045)
	insulate(deck)
	for d: float in [-1,1]:
		var hub := pivot(self,Vector3(0.391*d,0,0.086))
		hub.rotation.x = PI/2.0
		turn(hub,[0.179,0.123,0.31,0.129,0.363,0.089,0.365,-0.094,0.329,-0.137,0.178,-0.137,0.179,0.123],CARBON,3,32)
		ring(hub,0.045,0.105,0.211,STEEL)
		belt(hub,0.128,0.041,0.18,HONEY)
		for j in range(24):
			radial(hub,j*TAU/24,0,0.364,Vector3(0.023,0.179,0.015),STEEL)
		for y: float in [-0.39,0.39]:
			strut(self,Vector3(d*0.79,y,-0.11),Vector3(d*0.79,y,0.21),0.037,STEEL)
			block(self,Vector3(0,y,0.21),Vector3(1.62,0.057,0.069),ALLOY)
		block(self,Vector3(d*0.474,0,0.242),Vector3(0.049,0.844,0.024),OXIDE)
	plate(self,Vector3(0,0,0.232),Vector3(0.506,0.199,0.045),CERAMIC)
	stencil(self,Vector3(0,0,0.257),"TRAIL  "+("L" if side<0 else "R"),0.064,CARBON)
	instance_fittings(self)
