# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Standard compression rack. The outer envelope is 1.46 × 0.70 × 0.78 m.
## Trail travels in two cassettes with wheels nested in opposing pairs.
const MARK := {"scout":"TRAIL","grid":"POWER / ICE","habitat":"HAB  01","garden":"GROW LAB",
	"mixed":"SUPPLY","food":"RATIONS","water":"WATER","cells":"BATTERY",
	"shell":"LAB   /   01","bench":"SCI   /   02","loft":"WAY  /  HAB","fuel":"PROP  120",
	"truss":"SUN  /  BUS","pier":"FERRY  /  COLD"}
var load_kind := ""


func build(kind: String) -> void:
	load_kind = kind
	if kind in ["case","cases"]:
		samples(kind=="cases")
		return
	if kind=="fuel":
		canister()
		return
	var color: Color = {"grid":HONEY,"habitat":OXIDE,"garden":Color("348578"),
		"shell":Color("376681"),"bench":Color("286b67"),"loft":Color("92573f"),
		"water":Color("39758c"),"cells":BRASS,"food":Color("b2643f"),"truss":Color("346283"),"pier":Color("357779")}.get(kind,STEEL)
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
	if kind in ["truss","pier"]:
		for i in range(3):
			var top := 0.319+0.011*i
			if kind=="truss":
				var leaf := pivot(self,Vector3(0,top,0))
				leaf.rotation.x = PI/2
				array_leaf(leaf,Vector3.ZERO,0.824,0.512,0.01)
			else: block(self,Vector3(0,top,0),Vector3(0.818,0.009,0.451),SILVER)
		for d in [-1,1]:
			strut(self,Vector3(d*0.367,0.344,-0.312),Vector3(d*0.367,0.344,0.312),0.01,BRASS)
	elif kind in ["shell","loft","bench"]:
		var cover := plate(self,Vector3(0,0.323,0),Vector3(0.885,0.029,0.617),BRASS,0.017)
		if kind!="bench":
			insulate(cover)
			for j in range(5): block(self,Vector3((j-2)*0.178,0.341,0),Vector3(0.021,0.017,0.684),STEEL)
		else:
			for i in range(10): block(self,Vector3((i-4.5)*0.074,0.344,0),Vector3(0.026,0.009,0.473),CARBON)
		for i in range(2):
			var end := pivot(self,Vector3((1-2*i)*0.713,0,0),(1-2*i)*PI/2)
			plate(end,Vector3.ZERO,Vector3(0.398,0.37,0.011),color,0.026)
			stencil(end,Vector3(0,0.061,0.007),"0"+str(2 if kind=="bench" else 1),0.097,WHITE)
	instance_fittings(self)


func canister() -> void:
	# Two separately valved cylinders in one lifting cage, within the
	# same docking and wheel-clearance envelope as an ordinary pallet.
	for d: float in [-1,1]:
		var tank := pivot(self,Vector3(0,-0.032,d*0.17))
		tank.rotation.z = PI*0.5
		turn(tank,[0,0.632,0.081,0.62,0.145,0.557,0.162,0.469,0.162,-0.469,0.145,-0.557,0.081,-0.62,0,-0.632],ALLOY,1,24)
		for sign_x: float in [-1,1]:
			belt(tank,sign_x*0.39,0.061,0.172,CARBON)
			belt(tank,sign_x*0.299,0.04,0.166,HONEY)
			ring(tank,sign_x*0.636,0.081,0.043,BRASS)
			strut(self,Vector3(0.678*sign_x,-0.037,d*0.17),Vector3(0.678*sign_x,0.17,d*0.17),0.021,STEEL)
			block(self,Vector3(0.678*sign_x,0.158,d*0.17),Vector3(0.083,0.044,0.106),OXIDE)
			block(self,Vector3(sign_x*0.69,0.0,d*0.359),Vector3(0.056,0.663,0.059),ALLOY)
		for y: float in [-0.307,0.307]:
			block(self,Vector3(0,y,d*0.339),Vector3(1.452,0.076,0.082),STEEL)
			block(self,Vector3(d*0.686,y,0),Vector3(0.086,0.074,0.633),CARBON)
		var tag := pivot(self,Vector3(0,0.224,d*0.33),PI if d<0 else 0)
		plate(tag,Vector3.ZERO,Vector3(0.832,0.175,0.05),HONEY,0.016)
		stencil(tag,Vector3(0,0,0.027),"PROP   /   120 KG",0.069,CARBON)
	instance_fittings(self)


func samples(pair: bool) -> void:
	plate(self,Vector3(0,-0.285,0),Vector3(1.405,0.112,0.745),STEEL,0.045)
	for i in range(2 if pair else 1):
		var box := pivot(self,Vector3((i-0.5)*0.68 if pair else 0,-0.006,0))
		plate(box,Vector3.ZERO,Vector3(0.591,0.455,0.634),CERAMIC,0.05)
		plate(box,Vector3(0,0.111,0),Vector3(0.62,0.061,0.656),CARBON,0.019)
		for d: float in [-1,1]:
			var tag := pivot(box,Vector3(0,0,d*0.318),PI if d<0 else 0)
			plate(tag,Vector3(0,-0.06,0),Vector3(0.437,0.183,0.02),Color("326461"),0.014)
			stencil(tag,Vector3(0,-0.064,0.012),"ORU  /  0"+str(i+1),0.061,WHITE)
			for k: float in [-1,1]: block(tag,Vector3(k*0.235,0.116,0.009),Vector3(0.056,0.135,0.034),BRASS)
			strut(box,Vector3(d*0.125,0.212,0),Vector3(d*0.125,0.292,0),0.019,STEEL)
		strut(box,Vector3(-0.143,0.292,0),Vector3(0.143,0.292,0),0.02,CARBON)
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
