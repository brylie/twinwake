# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Vehicle and crew datums. One local Godot unit is one metre.
## Distance down the stack is positive from the tip. Seats are located
## at the suit waist relative to a level cabin floor, facing local +Z.

const CREW_KG := 82.0
const SUIT_KG := 24.0
const PACK_KG := 29.0
const SHOULDER := 0.232
const HIP := -0.173
const THIGH := 0.402
const SHIN := 0.394
const SOLE := 0.1605
const HELMET := 0.592
const CROWN := HELMET+0.011+0.211
const WAIST := -HIP+THIGH+SHIN+SOLE
const STANDING := CROWN+WAIST
const SEAT_PITCH := 0.86
const SEATED_WAIST := 0.835
const SEATED := SEATED_WAIST+CROWN
const WIDTH := 0.72

const NOSE := 1.70
const NOSE_RADIUS := 1.31
const POD := 2.30
const POD_RADIUS := 1.38
const POD_INSIDE := 1.27
const POD_CLEAR := 1.84
const POD_FLOOR := 2.10
const JOINT := NOSE+POD
const HATCH := NOSE+1.00
const BOARD := Vector3(-0.49,-NOSE-1.52,POD_RADIUS+0.106)
const FAIRLEAD := Vector3(1.10,HATCH-NOSE-1.34,0.995)
const SHIELD := POD_RADIUS+0.065
const JET := 1.565

const LARK_RADIUS := 1.21
const LARK_INSIDE := 1.115
const LARK_CLEAR := 1.79
const LARK_FLOOR := -0.066
const DECK := 1.52
const FEET := 1.53*DECK
const LARK_TOP := 1.94
const PORT := LARK_TOP+0.159
# The two docking faces coincide in the assembled vehicle. Distances
# along the carrier start at its nose, even after the stage has left.
const COLLAR := 0.12
const LARK_AFT := 1.92
const LARK_ORIGIN := COLLAR+LARK_AFT
const LARK_FORE := LARK_ORIGIN+PORT
const FAIRING_TIP := LARK_ORIGIN+5.22
const FAIRING_RADIUS := 1.99
const FREIGHT_RADIUS := 2.41
const RACK_X := 1.79
const RACK_Y := -0.592
const LEG_SPAN := (0.884+0.93+0.199)*DECK*2.0
const CREW_PAIR := 2.0*(CREW_KG+SUIT_KG)
const ROVER_KG := 226.0
const TRACK := 1.80
const WHEELBASE := 2.08
const TYRE := 0.365
const TYRE_WIDTH := 0.274
const ROVER_WIDTH := TRACK+TYRE_WIDTH
const ROVER_LENGTH := WHEELBASE+2.0*TYRE
const DECK_HEIGHT := 0.46
const PALLET := Vector3(1.46,0.70,0.78)
const HAB_RADIUS := 2.14
const HAB_INSIDE := 1.98
const HAB_CLEAR := 2.53
const HAB_VOLUME := PI*HAB_INSIDE*HAB_INSIDE*HAB_CLEAR
const HATCH_WIDTH := 1.07
const HATCH_HEIGHT := 2.10
const DOME_RADIUS := 2.09
const SOLAR_SPAN := 4.28


static func seat(index: int, count: int=2) -> Transform3D:
	var side := -1.0 if index%2==0 else 1.0
	var depth := -0.154 if count==2 else (0.29 if index<2 else -0.29)
	var turn := Basis.IDENTITY if index<2 else Basis(Vector3.UP,PI)
	return Transform3D(turn,Vector3(side*SEAT_PITCH*0.5,SEATED_WAIST,depth))


static func radius_at(depth: float, shaft: float) -> float:
	# Round the step at the heat shield so an EVA can slide onto a narrower tank.
	return lerpf(POD_RADIUS,shaft,smoothstep(JOINT-0.045,JOINT+0.45,depth))


static func clear_station(p: Vector3, port: float, margin: float, loft: bool, truss: bool, pier: bool=false, work_y: float=0.0) -> Vector3:
	# All dimensions are measured from the mating face. Suits, loose
	# equipment and safety lines share this keep-out volume.
	var y := p.y-port
	if y < -margin-0.56 or y>6.56+margin: return p
	var axis := Vector3(0,port+clampf(y,0.82,5.25 if loft else 1.24),0)
	var delta := p-axis
	var radius := margin+(1.33 if loft else 0.79)
	if delta.length_squared()<radius*radius:
		p = axis+(delta.normalized() if not delta.is_zero_approx() else Vector3.BACK)*radius
	var side := 1.0 if p.x>=0 else -1.0
	if loft:
		var rack := Vector3(side*1.91,port+2.68,-0.9)
		p = clear_box(p,rack,Vector3(0.55,1.93,0.62),margin)
	if truss:
		p = clear_box(p,Vector3(0,port+3.73,0),Vector3(6.21,1.83,0.11),margin)
	if pier:
		p = clear_box(p,Vector3(side*1.92,port+1.12,0.21),Vector3(0.83,0.46,0.54),margin)
		p = clear_box(p,Vector3(side*1.92,port+0.08,0.15),Vector3(0.60,0.61,0.16),margin)
	if work_y>0.0:
		p = clear_box(p,Vector3(-0.15,port+work_y,1.48),Vector3(0.91,0.56,0.18),margin)
	return p


static func clear_box(p: Vector3, at: Vector3, extent: Vector3, margin: float) -> Vector3:
	var depth := extent+Vector3.ONE*margin-(p-at).abs()
	if depth.x>0 and depth.y>0 and depth.z>0:
		var i := depth.min_axis_index()
		p[i] = at[i]+(extent[i]+margin)*(1 if p[i]>=at[i] else -1)
	return p


static func clear_lark(p: Vector3, top: float, margin: float, freight: bool) -> Vector3:
	# Suits and their tethers use the same rounded envelope around the
	# folded gear, descent deck, pressure barrel and optional side pallets.
	if p.y<top-1.96 or p.y>top+LARK_FORE+1.18: return p
	var axis := Vector3(0,clampf(p.y,top+0.36,top+LARK_FORE-1.02),0)
	var delta := p-axis
	var radius := margin+lerpf(1.78,1.58,smoothstep(1.15,2.24,p.y-top))
	if delta.length_squared()<radius*radius:
		p = axis+(delta.normalized() if not delta.is_zero_approx() else Vector3.BACK)*radius
	if freight:
		var rack := Vector3(signf(p.x)*RACK_X,top+LARK_ORIGIN+RACK_Y,0)
		var extents := Vector3(0.44,0.51,0.80)+Vector3.ONE*margin
		var depth := extents-(p-rack).abs()
		if depth.x>0 and depth.y>0 and depth.z>0:
			var i := depth.min_axis_index()
			p[i] = rack[i]+extents[i]*(1 if p[i]>=rack[i] else -1)
	return p
