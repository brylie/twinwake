# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Only the host moves the hardware. A pointer or key supplies short
## motor pulses and small tool movements in workpiece coordinates.
const Assembly := preload("res://game/model/assembly.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Arm := preload("res://game/model/manipulator.gd")
const OPS := ["reserve_power","inspect","drive","brace","fit_tool","turn_tool",
	"route_lead","remove_tool","aim_dish","restore_power"]
const SITE := ["inspect","fit_tool","turn_tool","route_lead","remove_tool","aim_dish"]
const NAMES := {"panel":"Sensor latch","wing":"Solar hinge","kite":"Kite antenna"}
const CONTROLS := {"panel":"Latch actuator","wing":"Wing motor","kite":"Arm controls"}
const INTEGER_FIELDS := ["operator"]
const DESK := preload("res://game/model/dimensions.gd").BOARD
const CRANK_START := 1.17
const CRANK_ARC := 1.50
const RADIUS := 0.194
const DISH_LIMIT := 29.0
const ARM_TRIM := 0.145
const MAX_LOAD := 0.20
const TOLERANCE := 0.087
const PULSE := 0.24
const CREDIT := 0.17
const LOOSE := Vector2(0.135,-0.219)
const CLIP := Vector2(0.134,-0.043)
const JACK := Vector2(-0.047,0.063)
const GUIDE := 0.036


static func initial() -> Dictionary:
	return {"begun":false,"kind":"panel","operator":1,"target":0.65,"depth":0.0,
		"reserve":false,"surveyed":false,"position":0.0,"lift":0.0,"vx":0.0,"vy":0.0,
		"drive_x":0.0,"drive_y":0.0,"pulse":0.0,"braced":false,
		"fitted":false,"stroke":0.0,"credit":CREDIT,"fastened":false,"packed":false,
		"plug_x":LOOSE.x,"plug_y":LOOSE.y,"routed":false,"bearing":0.0,"aim":0.0,"tilt":0.0,
		"tested":false}


static func start(s: Dictionary, pilot: int) -> void:
	var w: Dictionary = s.work
	if w.begun or s.panel=="fixed": return
	w.begun = true
	w.operator = pilot
	w.kind = "kite" if s.ops.state=="grappled" else ("wing" if s.ops.power else "panel")
	# The exact spring preload and arm marks are fixed for the duration
	# of the job. Inspecting shares them with the operator automatically.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.revision)*673+int(s.time*60.0)
	if w.kind=="kite":
		w.target = rng.randf_range(0.47,0.81)*(-1 if rng.randi_range(0,1)==0 else 1)
		w.depth = rng.randf_range(0.42,0.82)*(-1 if rng.randi_range(0,1)==0 else 1)
		w.bearing = rng.randf_range(0.42,0.78)*(-1 if rng.randi_range(0,1)==0 else 1)
	elif w.kind=="panel":
		w.target = rng.randf_range(-0.83,-0.46)
	else:
		w.target = preload_angle(s.revision)
	w.surveyed = s.panel=="inspected"


static func preload_angle(revision: int) -> float:
	return (0.63+0.037*(revision%7))*(1.0 if revision%2==0 else -1.0)


static func station(w: Dictionary, seat: int, paired: bool) -> String:
	if paired: return "desk" if w.operator==seat else "site"
	if not w.surveyed: return "site"
	if not w.braced: return "desk"
	if not w.packed or not aimed(w): return "site"
	return "desk"


static func tool(w: Dictionary) -> String:
	return "insulated pliers" if w.kind=="kite" else "socket crank"


static func goal(w: Dictionary) -> Vector2:
	# The spring relaxes as the pin seats. The operator must ease the
	# motor toward neutral, following the technician's actual turns.
	var x: float = w.target if w.kind=="kite" else w.target*(1.0-w.stroke)
	return Vector2(x,w.depth)


static func error(w: Dictionary) -> Vector2:
	return goal(w)-Vector2(w.position,w.lift)


static func settled(w: Dictionary) -> bool:
	return Vector2(w.vx,w.vy).length()<0.045 and w.pulse<=0.0


static func aligned(w: Dictionary) -> bool:
	return error(w).length()<=TOLERANCE and settled(w)


static func aimed(w: Dictionary) -> bool:
	return w.kind!="kite" or (w.packed and absf(w.tilt-w.bearing)<=0.096 and absf(w.tilt-w.aim)<0.002)


static func strength(w: Dictionary) -> int:
	if not w.fastened: return 0
	var offset: float = w.tilt-w.bearing
	return roundi(100.0*exp(-offset*offset*5.0))


static func plug(w: Dictionary) -> Vector2:
	return Vector2(w.plug_x,w.plug_y)


static func connector(w: Dictionary) -> Vector3:
	return Vector3(w.plug_x,w.plug_y,0.287 if w.fastened else 0.378)


static func trim(w: Dictionary) -> Vector2:
	return Vector2(w.position,w.lift)*ARM_TRIM if w.kind=="kite" else Vector2.ZERO


static func crank(w: Dictionary) -> float:
	return CRANK_START-CRANK_ARC*w.stroke


static func deflection(w: Dictionary) -> float:
	# The motor supports the spring, but can only take up part of the
	# hinge travel. Turning the lead screw closes the remaining gap.
	if w.fastened or w.kind=="kite": return 0.0
	var angle := lerpf(goal(w).x,error(w).x,0.36)
	return deg_to_rad(clampf(angle,-1.23,1.23)*15.0)


static func interrupt(w: Dictionary, place: String="") -> void:
	# A tool lives with its owner. A ratchet or retaining clip can keep
	# the progress made so far without leaving the tool on the vehicle.
	if place!="desk":
		if w.fitted and w.fastened: w.packed = true
		w.fitted = false
	if place!="site":
		w.pulse = 0.0
		w.drive_x = 0.0
		w.drive_y = 0.0


static func moving(w: Dictionary) -> bool:
	return w.reserve and w.surveyed and not w.fastened and (not w.braced or w.kind!="kite")


static func adjust(w: Dictionary, dt: float) -> void:
	w.credit = minf(CREDIT,w.credit+dt*0.84)
	w.tilt = move_toward(w.tilt,w.aim,dt*0.82)
	var demand := Vector2(w.drive_x,w.drive_y).limit_length() if moving(w) else Vector2.ZERO
	w.pulse = maxf(0.0,w.pulse-dt)
	if w.pulse==0.0:
		w.drive_x = 0.0
		w.drive_y = 0.0
		demand = Vector2.ZERO
	var p := Vector2(w.position,w.lift)
	var v := Vector2(w.vx,w.vy)
	var next := v.move_toward(demand*0.82,dt*(3.25 if demand.is_zero_approx() else 2.45))
	p += (v+next)*dt*0.5
	if w.fastened or (w.braced and w.kind=="kite"):
		p = p.move_toward(goal(w),dt*0.51)
		next = Vector2.ZERO
	if absf(p.x)>=1.0: next.x = 0.0
	if absf(p.y)>=1.0: next.y = 0.0
	w.position = clampf(p.x,-1.0,1.0)
	w.lift = clampf(p.y,-1.0,1.0)
	w.vx = next.x
	w.vy = next.y


static func perform(s: Dictionary, events: Array, cmd: Dictionary, place: String, supported: bool, paired: bool) -> String:
	var w: Dictionary = s.work
	if not w.begun or s.panel=="fixed": return "No open repair at this station."
	if (cmd.op in SITE)!=(place=="site"):
		return "That control is at your crewmate’s station."
	match cmd.op:
		"reserve_power":
			if w.reserve: return "Backup power is already live."
			w.reserve = true
			Objectives.record(events,s,"reserve_power","Work circuit isolated on backup power")
		"inspect":
			if w.surveyed or s.panel!="loose": return "Inspection already shared."
			w.surveyed = true
			s.panel = "inspected"
			Objectives.record(events,s,"inspection","Loose antenna lead located" if w.kind=="kite" else NAMES[w.kind]+" load measured")
		"drive":
			if not moving(w): return "Inspect the fault and put the drive on backup power first."
			if not Assembly.number(cmd.get("x"),-1.0,1.0) or not Assembly.number(cmd.get("y"),-1.0,1.0):
				return "Invalid motor input."
			if w.kind!="kite" and cmd.y!=0: return "The hinge has one axis."
			w.drive_x = cmd.x
			w.drive_y = cmd.y
			w.pulse = PULSE if cmd.x!=0 or cmd.y!=0 else 0.0
		"brace":
			if w.braced or not w.surveyed or not w.reserve: return "Connect backup power and inspect first."
			if not aligned(w): return "Centre the mark, release the drive and wait for it to stop."
			w.braced = true
			Objectives.record(events,s,"brace","Arm locked at service mark" if w.kind=="kite" else "Motor took the load off the joint")
		"fit_tool":
			if not w.surveyed or not w.reserve: return "Inspect and switch to backup power first."
			if w.fitted or w.fastened: return "The tool is already in place or no longer needed."
			w.fitted = true
			Objectives.record(events,s,"fit_tool","Gripped the loose antenna lead" if w.kind=="kite" else "Fitted the portable crank")
		"turn_tool":
			if w.kind=="kite": return "Route the plug with insulated pliers."
			if not w.fitted or not w.braced or w.fastened: return "Seat the crank and take the load off the joint first."
			if not supported: return "Your partner must be at the motor controls."
			if not Assembly.number(cmd.get("value"),0,1) or cmd.value-w.stroke>CREDIT+0.001:
				return "Follow the crank around the arc in small movements."
			if paired and error(w).length()>MAX_LOAD:
				return "The joint is under load. Ease the motor toward the mark."
			var step := minf(w.credit,maxf(0.0,cmd.value-w.stroke))
			w.credit -= step
			w.stroke += step
			if not paired: w.position = goal(w).x
			if w.stroke>=0.999:
				w.stroke = 1.0
				w.fastened = true
				interrupt(w,"desk")
				Objectives.record(events,s,"fasten",NAMES[w.kind]+" seated")
		"route_lead":
			if w.kind!="kite" or not w.fitted or w.fastened: return "Pick up the loose lead with the pliers."
			if not Assembly.number(cmd.get("x"),-0.18,0.22) or not Assembly.number(cmd.get("y"),-0.26,0.15):
				return "Keep the connector over Kite’s service face."
			var point := Vector2(cmd.x,cmd.y)
			var delta := point-plug(w)
			if delta.length()>CREDIT*0.48+0.001: return "Guide the plug continuously."
			if not w.routed and (point.x<0.042 or point.y>0.022): return "Pass through the cable clip first."
			delta = delta.limit_length(w.credit*0.48)
			point = plug(w)+delta
			if not w.routed and point.distance_to(CLIP)<GUIDE:
				point = CLIP
				w.routed = true
				Objectives.record(events,s,"clip","Coax secured in the strain relief")
			elif w.routed and point.distance_to(JACK)<GUIDE:
				if not w.braced or not supported: return "Have the operator steady the arm before seating the plug."
				point = JACK
				w.fastened = true
				Objectives.record(events,s,"fasten","Antenna lead seated")
			w.credit = maxf(0,w.credit-delta.length()/0.48)
			w.plug_x = point.x
			w.plug_y = point.y
		"remove_tool":
			if not w.fitted or not w.fastened: return "Finish the mechanical work before stowing the tool."
			interrupt(w,"site")
			Objectives.record(events,s,"clear_tool","Technician stowed the "+tool(w))
		"aim_dish":
			if w.kind!="kite" or not w.packed: return "Reconnect the lead and stow the pliers first."
			if not Assembly.number(cmd.get("value"),-1,1): return "Move the dish between its stops."
			w.aim = cmd.value
		"restore_power":
			if not w.packed or not w.fastened: return "Wait for the technician to remove the tool."
			if not aimed(w): return "Aim the dish for a steady signal first."
			w.tested = true
			w.reserve = false
			w.position = goal(w).x
			w.lift = goal(w).y
			w.vx = 0.0
			w.vy = 0.0
			s.panel = "fixed"
			Objectives.record(events,s,"repair","Kite returned a test signal" if w.kind=="kite" else NAMES[w.kind]+" passed its power test")
		_:
			return "Unknown service control."
	return ""


static func valid(w: Variant) -> bool:
	if not w is Dictionary or w.get("kind") not in NAMES or not Assembly.whole(w.get("operator"),1,2):
		return false
	for key: String in ["begun","reserve","surveyed","braced","fitted","fastened","packed","routed","tested"]:
		if not w.get(key) is bool: return false
	for key: String in ["target","depth","position","lift","vx","vy","drive_x","drive_y","bearing","aim","tilt"]:
		if not Assembly.number(w.get(key),-1,1): return false
	if not Assembly.number(w.get("credit"),0,CREDIT) or not Assembly.number(w.get("pulse"),0,PULSE):
		return false
	if not Assembly.number(w.get("stroke"),0,1) or not Assembly.number(w.get("plug_x"),-0.18,0.22) or not Assembly.number(w.get("plug_y"),-0.26,0.15):
		return false
	if not w.begun:
		var defaults := initial()
		for key: String in defaults:
			if not is_same(w[key],defaults[key]) and (not (defaults[key] is float or defaults[key] is int) or not is_equal_approx(w[key],defaults[key])):
				return false
		return true
	if absf(w.target)<0.40 or absf(w.target)>0.88: return false
	if (w.braced or w.fitted or w.fastened or w.routed) and (not w.surveyed or not (w.reserve or w.tested)):
		return false
	if (w.fastened and (not w.braced or w.fitted==w.packed)) or (w.packed and not w.fastened):
		return false
	if w.tested and (not w.packed or not aimed(w) or w.reserve or not aligned(w)): return false
	if w.pulse>0.0 and not moving(w): return false
	if w.pulse==0.0 and (w.drive_x!=0 or w.drive_y!=0): return false
	if (not w.surveyed or not (w.reserve or w.tested)) and (w.position!=0 or w.lift!=0 or w.vx!=0 or w.vy!=0):
		return false
	if w.kind=="kite":
		if absf(w.depth)<0.39 or absf(w.bearing)<0.39 or w.stroke!=0: return false
		if w.fastened and (not w.routed or not plug(w).is_equal_approx(JACK)): return false
		if not w.packed and (w.tilt!=0 or w.aim!=0): return false
		if not w.routed and (w.plug_x<0.042 or w.plug_y>0.022): return false
		if w.braced and error(w).length()>TOLERANCE+0.001: return false
	else:
		if w.bearing!=0 or w.tilt!=0 or w.depth!=0 or w.aim!=0 or w.lift!=0 or w.vy!=0 or w.drive_y!=0:
			return false
		if w.routed or not plug(w).is_equal_approx(LOOSE) or w.fastened!=(w.stroke==1.0): return false
		if w.stroke>0 and not w.braced: return false
	return true


static func valid_job(s: Dictionary) -> bool:
	if not valid(s.get("work")) or s.get("panel") not in ["intact","loose","inspected","fixed"]:
		return false
	var w: Dictionary = s.work
	if not w.begun: return true # Earlier flights can already have a repaired latch.
	if s.panel!=("fixed" if w.tested else ("inspected" if w.surveyed else "loose")):
		return false
	if w.kind=="wing": return s.ops.power
	if w.kind=="kite": return "arm" in s.ops.kits and s.ops.link and (w.tested or s.ops.state=="grappled")
	return true
