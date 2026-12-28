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
const LEG_SPAN := (0.884+0.93+0.199)*DECK*2.0


static func seat(index: int, count: int=2) -> Transform3D:
	var side := -1.0 if index%2==0 else 1.0
	var depth := -0.154 if count==2 else (0.29 if index<2 else -0.29)
	var turn := Basis.IDENTITY if index<2 else Basis(Vector3.UP,PI)
	return Transform3D(turn,Vector3(side*SEAT_PITCH*0.5,SEATED_WAIST,depth))


static func radius_at(depth: float, shaft: float) -> float:
	# Round the step at the heat shield so an EVA can slide onto a narrower tank.
	return lerpf(POD_RADIUS,shaft,smoothstep(JOINT-0.045,JOINT+0.45,depth))
