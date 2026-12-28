# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Payload coordinates are metres from the floor of the bay. +Y is the
## nose, +Z is out through the two doors. All work stays in one YZ plane.
## The two fixed links ride on opposite cheeks of a real elbow bearing.
const ROOT := Vector3(-0.765,0.50,0.34)
const INNER_X := -0.643
const LENGTH := 1.47
const GRIP_X := -0.474
const STOW := Vector3(GRIP_X,0.50,0.68)
const SUPPLY_PIN := Vector3(GRIP_X,0.50,0.21)
const KITE_PIN := Vector3(GRIP_X,0.00,0.144)
const PICKUP := Vector3(GRIP_X,2.64,2.042)
const HANDOFF := Vector3(GRIP_X,2.71,2.03)
const RACK := Vector3(GRIP_X,0.76,2.09)
const HALF_WIDTH := 0.957
const HALF_HEIGHT := 1.165
const DEPTH := 1.04
const REACH := 0.046
const TIME := 6.8


static func shoulder(pin: Vector3) -> Vector3:
	# Solve the aft-facing branch of the two-link triangle. The inner
	# elbow has the same Y/Z and is offset in X by the bearing width.
	var delta := Vector3(0,pin.y-ROOT.y,pin.z-ROOT.z)
	var bend := sqrt(maxf(0.0,LENGTH*LENGTH-0.25*delta.length_squared()))
	var aft := Vector3(0,-delta.z,delta.y).normalized()
	return ROOT+delta*0.5+aft*bend


static func wrist(pin: Vector3) -> Vector3:
	return Vector3(INNER_X,pin.y,pin.z)


static func pickup_offset() -> Vector3:
	return PICKUP-KITE_PIN


static func placement(t: float, activity: String, trim: Vector2 = Vector2.ZERO) -> Dictionary:
	# Work in continuous paths so that a reconnect or camera change
	# reconstructs the exact arm position, including mid-handoff.
	var pin := STOW
	var grip := 0.0
	var reach := 0.0
	var ship := STOW-SUPPLY_PIN
	var kite := pickup_offset()
	var rail := 0.0
	if activity=="unload":
		reach = smoothstep(0.0,0.05,t)*(1.0-smoothstep(0.57,0.63,t))
		grip = smoothstep(0.05,0.12,t)*(1.0-smoothstep(0.51,0.57,t))
		# Lift the entire pallet straight through the doorway. Only
		# start moving towards the nose once its underside is clear.
		var lift := smoothstep(0.12,0.30,t)*(1.0-smoothstep(0.83,1.0,t))
		var swing := smoothstep(0.30,0.50,t)*(1.0-smoothstep(0.63,0.83,t))
		pin.z = lerpf(STOW.z,HANDOFF.z,lift)
		pin.y = lerpf(STOW.y,HANDOFF.y,swing)
		ship = (HANDOFF if t>=0.5 else pin)-SUPPLY_PIN
		rail = smoothstep(0.60,1.0,t)
	elif activity in ["grapple","release_sat","grappled"]:
		# The relay keeps the same attitude when entering the jaws.
		# Returning to the pickup pose reverses each mechanical step.
		var f := 1.0 if activity=="grappled" else (1.0-t if activity=="release_sat" else t)
		var rack := RACK+Vector3(0,trim.x,trim.y)
		pin.z = lerpf(STOW.z,PICKUP.z,smoothstep(0.0,0.25,f))
		pin.y = lerpf(STOW.y,PICKUP.y,smoothstep(0.25,0.52,f))
		reach = smoothstep(0.52,0.57,f)
		grip = smoothstep(0.57,0.65,f)
		pin = pin.lerp(rack,smoothstep(0.65,1.0,f))
		if f>=0.65:
			kite = pin-KITE_PIN
	return {"elbow":shoulder(pin),"wrist":wrist(pin),"reach":reach,"grip":grip,
		"pin":pin,"cargo":ship,"kite":kite,"rail":rail}
