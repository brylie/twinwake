# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Two separate half shells about the carrier nose datum. Each has an
## outside skin, a lined inside, edge stiffeners and separation latches.
const SHOULDER := 3.13
const BASE := -1.67
const SKIN := 0.041
const LIFE := 9.0
var halves: Array[Node3D] = []
var radius := 0.0


func build(stage: Dictionary, paint: Color) -> void:
	radius = Assembly.width_m(stage)*0.5
	var skin := [0.0,Size.FAIRING_TIP]
	for i in range(1,33):
		# Rounded ogive with a tangent join at the cylindrical shoulder.
		var t := i/32.0
		var r := radius*sqrt(1.0-pow(1.0-t,1.93))*(0.62+0.38*smoothstep(0.0,1.0,t))
		skin.append_array([r,lerpf(Size.FAIRING_TIP,SHOULDER,t)])
	skin.append_array([radius,-0.39,radius-0.017,-0.484,1.397,BASE+0.078,1.382,BASE])
	var lining := []
	for i in range(skin.size()-2,-1,-2):
		lining.append_array([maxf(0,skin[i]-SKIN),skin[i+1]-SKIN*smoothstep(SHOULDER,Size.FAIRING_TIP,skin[i+1])])
	for side: int in [1,-1]:
		var half := pivot(self,Vector3.ZERO,0 if side>0 else PI)
		half.name = "Starboard" if side>0 else "Port"
		halves.append(half)
		turn(half,skin,paint,1,48,PI)
		turn(half,lining,INCONEL,2,48,PI)
		turn(half,[1.382,BASE+0.024,1.382,BASE,1.338,BASE,1.338,BASE+0.024],STEEL,0,48,PI)
		stripe(half,3.126,0.041,radius+0.009,ALLOY)
		stripe(half,2.944,0.125,radius+0.006,CARBON)
		stripe(half,2.822,0.034,radius+0.006,OXIDE)
		stripe(half,0.131,0.043,radius+0.006,STEEL)
		stripe(half,-0.25,0.167,radius+0.008,OXIDE)
		stripe(half,-0.371,0.049,radius+0.011,ALLOY)
		for y: float in [0.04,1.37,2.88]:
			stripe(half,y,0.088,radius-SKIN+0.004,STEEL,0.043)
		# Reinforced seams, visible all the way up the opened ogive.
		for sign_z: float in [-1,1]:
			var prev := Vector3.ZERO
			for i in range(0,skin.size(),2):
				var point := Vector3(0.017,skin[i+1],sign_z*(skin[i]-0.006))
				if i>0: strut(half,prev,point,0.018,ALLOY,8)
				prev = point
			for j in range(6):
				var lock := Vector3(0.051,0.021+0.559*j,sign_z*(radius+0.008))
				plate(half,lock,Vector3(0.09,0.127,0.049),STEEL,0.009)
				block(half,lock+Vector3(0,0,sign_z*0.024),Vector3(0.059,0.04,0.012),HONEY)
		for j in range(12):
			var rib := pivot(half,Vector3.ZERO,PI*(j+0.5)/12.0)
			strut(rib,Vector3(0,BASE+0.039,1.386),Vector3(0,-0.444,radius),0.015,ALLOY,8)
			strut(rib,Vector3(0,-0.358,radius-0.054),Vector3(0,3.135,radius-0.054),0.021,STEEL,8)
			block(rib,Vector3(0,-0.074,radius+0.005),Vector3(0.062,0.07,0.031),CARBON)
		for j in range(2):
			var badge := pivot(half,Vector3.ZERO,PI*(0.25+0.5*j))
			var ink := WHITE if paint in [CARBON,OXIDE] else CARBON
			plate(badge,Vector3(0,1.53,radius-0.004),Vector3(0.618,0.217,0.059),paint,0.035)
			stencil(badge,Vector3(0,1.54,radius+0.028),"L A R K",0.102,ink)
			for k in range(3):
				block(badge,Vector3(0,1.825+0.076*k,radius+0.002),Vector3(0.312-k*0.087,0.046,0.013),OXIDE if k==2 else ink)
		instance_fittings(half)


func stripe(half: Node3D, y: float, h: float, r: float, tint: Color, lip: float=0.018) -> void:
	turn(half,[r-lip,y+h*0.5,r,y+h*0.5,r,y-h*0.5,r-lip,y-h*0.5,r-lip,y+h*0.5],tint,0,48,PI)


func separate(age: float) -> void:
	visible = age<LIFE
	if not visible: return
	var t := maxf(0.0,age)
	for i in range(halves.size()):
		# Springs translate both halves clear before the tips rotate out.
		# The carrier then accelerates away along its thrust axis.
		var sign_x := 1.0 if i==0 else -1.0
		var spin := maxf(0.0,t-0.48)
		halves[i].position = Vector3(sign_x*t*2.52,-0.37*t-0.52*t*t,sign_x*0.061*t)
		halves[i].basis = Basis(Vector3.BACK,-sign_x*spin*0.29)*Basis(Vector3.UP,(0.0 if i==0 else PI)+spin*0.073)
