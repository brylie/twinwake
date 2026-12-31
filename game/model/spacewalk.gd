# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Cartesian, metre-scale motion relative to the pod. No azimuth is imposed
## on a suit. A released thruster leaves velocity unchanged in free space.
const Assembly := preload("res://game/model/assembly.gd")
const Maintenance := preload("res://game/model/maintenance.gd")
const REACH := 1.45
const PANEL_OFFSET := 0.10
const Size := Assembly.Size
const HATCH := Size.HATCH
const ACCEL := 1.85
const BRAKING := 2.8
const MAX_SPEED := 3.2
const CLEARANCE := 0.46
const INPUT_WINDOW := 0.24
const SPIN_SPEED := 1.53
const SPIN_ACCEL := 4.8
const LINE_LENGTH := 26.0
const ANGLE_TOLERANCE := 0.30
const PACK_COMMANDS := ["move","thrust","spin","look","aim_suit","face_ship","board","brake"]

var suits := {}
var panel_at: float
var panel_radius: float
var height: float
var hull_radius: float
var inputs := {}
var torques := {}
var attitudes := {}
var service := false
var lark := false
var freight := false
var station_port := INF
var loft := false
var truss := false
var pier := false
var work_y := 0.0
var paths := {}
var tank_length := 0.0
var wings := false
var greeting := -1.0


func _init(design: Dictionary) -> void:
	var shape := Assembly.geometry(design)
	panel_at = shape.ports[2] + Assembly.length_m(design.parts[2]) * 0.5
	panel_radius = Assembly.width_m(design.parts[2]) * 0.5 + PANEL_OFFSET
	tank_length = Assembly.length_m(design.parts[2])
	hull_radius = shape.width * 0.5
	height = shape.carrier
	lark = "lander" in design
	freight = lark and ("manifest" in design.lander or design.lander.payload!="empty")


func hatch(who: String, aft: bool) -> Vector3:
	if aft:
		return Vector3(-0.88,0.12,-maxf(2.46,hull_radius+1.65))
	return Vector3(-0.86 if who=="1" else 0.86,0,maxf(1.72,hull_radius+0.62))


static func anchor(who: String, aft: bool) -> Vector3:
	# Two independent reels, each attached to a pod handrail.
	return Size.FAIRLEAD*Vector3(-1 if aft or who=="1" else 1,1,-1 if aft else 1)


func exit_pod(player: int, length: float, diameter: float, aft: bool=false) -> void:
	height = length
	hull_radius = diameter*0.5
	var who := str(player)
	var p := hatch(who,aft)
	suits[who] = {"x":p.x,"y":p.y,"z":p.z,"aft":aft,
		"vx":0.0,"vy":0.0,"vz":0.0,"ax":0.0,"ay":0.0,"az":0.0,
		"wx":0.0,"wy":0.0,"wz":0.0,"jet_x":0.0,"jet_y":0.0,"jet_z":0.0,
		"mode":"hold","auto":false,"meeting":false}
	set_attitude(suits[who],ship_attitude(p))


func board(player: int) -> void:
	var who := str(player)
	suits.erase(who)
	torques.erase(who)
	attitudes.erase(who)
	inputs.erase(who)
	paths.erase(who)
	greeting = -1.0


static func back_site(w: Dictionary, place: String) -> bool:
	return place=="site" and w.get("kind")=="kite"


func contact(w: Dictionary, place: String) -> Vector3:
	var y := HATCH-panel_at
	var r := panel_radius-PANEL_OFFSET
	if place=="desk":
		return Maintenance.DESK+Vector3.UP*HATCH
	if place=="site" and w.kind=="wing":
		return Vector3(r+2.033,y+minf(tank_length*0.272,0.39),0.074)
	if back_site(w,place):
		var rack := Maintenance.Arm.RACK-Maintenance.Arm.KITE_PIN
		return Vector3(0,y+rack.y-0.048,-r-rack.z-0.314)
	return Vector3(-0.063,y-0.01,panel_radius+0.104)


func spot(w: Dictionary, place: String, who: String) -> Vector3:
	if place=="meet":
		return Vector3(-0.63 if who=="1" else 0.63,HATCH-panel_at,maxf(panel_radius+0.535,hull_radius+0.50))
	var p := contact(w,place)
	if back_site(w,place):
		# This is a fixed foothold in free space. Moving the arm never
		# moves the technician. Work stays on the outboard side.
		return p+Vector3(-0.67,0,-0.49)
	var z := p.z+0.469
	var x := p.x+(-0.612 if place=="desk" else 0.612)
	if place=="desk" or w.kind=="panel":
		# The hand reaches diagonally at the pod. Use distance from the
		# axis, so a wide tank cannot move the hand off the gimbal.
		var radius := Size.radius_at(HATCH-p.y,panel_radius-PANEL_OFFSET)+CLEARANCE+0.015
		z = maxf(z,sqrt(maxf(0,radius*radius-x*x)))
	return Vector3(x,p.y,z)


static func work_attitude(w: Dictionary, place: String, who: String) -> Quaternion:
	if place=="meet": return Quaternion(Vector3.UP,0.55 if who=="1" else -0.55)
	var yaw := 1.12 if place=="desk" else -1.12
	if back_site(w,place): yaw = PI-0.72
	return Quaternion(Vector3.UP,yaw)


func on_site(w: Dictionary, place: String, who: String) -> bool:
	if who not in suits: return false
	var suit: Dictionary = suits[who]
	if position(suit).distance_to(spot(w,place,who))>0.24 or velocity(suit).length()>=0.32 or suit.auto:
		return false
	return angular(suit).length()<0.17 and attitude(suit).angle_to(work_attitude(w,place,who))<ANGLE_TOLERANCE


func telemetry(w: Dictionary, who: String, paired: bool) -> Dictionary:
	var suit: Dictionary = suits[who]
	var place := "meet" if suit.meeting else Maintenance.station(w,int(who),paired)
	var at := contact(w,place)
	var aim := spot(w,place,who)
	return {"station":place,"ready":on_site(w,place,who),"range":position(suit).distance_to(aim),
		"tx":at.x,"ty":at.y,"tz":at.z,"gx":aim.x,"gy":aim.y,"gz":aim.z}


func navigate(who: String, w: Dictionary, place: String) -> void:
	navigate_to(who,spot(w,place,who),work_attitude(w,place,who))
	suits[who].meeting = place=="meet"


func navigate_to(who: String, target: Vector3, facing: Quaternion) -> void:
	inputs.erase(who)
	torques.erase(who)
	attitudes[who] = facing
	suits[who].mode = "panel"
	suits[who].auto = true
	suits[who].meeting = false
	route(who,target)


func update_meeting(time: float) -> void:
	if suits.size()!=2 or not (suits["1"].meeting and suits["2"].meeting):
		greeting = -1.0
	elif greeting<0 and on_site({},"meet","1") and on_site({},"meet","2"):
		greeting = time


static func position(suit: Dictionary) -> Vector3:
	return Vector3(suit.x, suit.y, suit.z)


static func velocity(suit: Dictionary) -> Vector3:
	return Vector3(suit.vx, suit.vy, suit.vz)


func distance(who: String) -> float:
	return position(suits[who]).distance_to(Vector3(0, HATCH - panel_at, panel_radius))


func near_panel(player: int) -> bool:
	var who := str(player)
	return who in suits and distance(who) <= REACH and suits[who].z > panel_radius and velocity(suits[who]).length() < 0.46


static func attitude(suit: Dictionary) -> Quaternion:
	return Quaternion(suit.qx,suit.qy,suit.qz,suit.qw).normalized()


static func flight_frame(suit: Dictionary) -> Basis:
	return visor_frame(attitude(suit))


static func visor_frame(q: Quaternion) -> Basis:
	# The model's chest faces +Z. The wearer and a camera looking along
	# the visor see -X to their right, +Y overhead and +Z straight ahead.
	var body := Basis(q)
	return Basis(-body.x,body.y,-body.z)


static func turn_goal(q: Quaternion, goal: Quaternion, delta: Quaternion) -> Quaternion:
	# Don't let repeated swipes wind up a full revolution and reverse the
	# jets. This bound moves with the suit, including through either pole.
	if q.angle_to(goal)>2.66: goal = q
	var count := maxi(1,ceili(Quaternion.IDENTITY.angle_to(delta)/0.42))
	var turn := Quaternion.IDENTITY.slerp(delta,1.0/count)
	for i in count:
		goal = (goal*turn).normalized()
		var angle := q.angle_to(goal)
		if angle>2.65: goal = q.slerp(goal,2.65/angle).normalized()
	return goal


static func ship_attitude(p: Vector3) -> Quaternion:
	# Aim at the middle of the pod, in the same hatch frame as the suit.
	# Directly above or below the stack the nose can't define the roll.
	if p.is_zero_approx(): return Quaternion.IDENTITY
	var forward := -p.normalized()
	var up := Vector3.UP if absf(forward.y)<0.999 else Vector3.FORWARD
	return Basis.looking_at(forward,up,true).get_rotation_quaternion()


static func interrupts_work(cmd: Dictionary) -> bool:
	# Call after move() validates the axes. Key-up and braking must not
	# dislodge a tool, or a late release could undo a new attachment.
	if cmd.op in ["look","aim_suit","face_ship","board"]: return true
	return cmd.op!="brake" and not Vector3(cmd.x,cmd.y,cmd.z).is_zero_approx()


static func angular(suit: Dictionary) -> Vector3:
	return Vector3(suit.wx,suit.wy,suit.wz)


static func set_attitude(suit: Dictionary, q: Quaternion) -> void:
	suit.qx = q.x
	suit.qy = q.y
	suit.qz = q.z
	suit.qw = q.w


func spin(who: String, dt: float) -> void:
	var suit: Dictionary = suits[who]
	var q := attitude(suit)
	var target := Vector3.ZERO
	var w := angular(suit)
	if who in attitudes:
		var desired: Quaternion = attitudes[who]
		var error := (q.inverse()*desired).normalized()
		if error.w<0: error = -error
		# Normalize the vector explicitly. Near identity get_axis() can
		# be tiny, leaving the last half degree of a mouse turn unsettled.
		var axis := Vector3(error.x,error.y,error.z)
		var distance_left := 2.0*atan2(axis.length(),error.w)
		if distance_left<0.002 and w.length()<0.05:
			q = desired
			w = Vector3.ZERO
			attitudes.erase(who)
		elif distance_left>0.0005:
			target = axis.normalized()*minf(SPIN_SPEED,minf(5.2*distance_left,sqrt(7.7*distance_left)))
	elif who in torques:
		target = torques[who].axis*SPIN_SPEED
		torques[who].ttl -= dt
		if torques[who].ttl<=0.0: torques.erase(who)
	# Body-local rotational jets counterfire on release. No Euler angles,
	# pole clamp or automatic horizon when flying under manual control.
	var next := w.move_toward(target,SPIN_ACCEL*dt)
	var step := (w+next)*0.5*dt
	if step.length_squared()>1e-14:
		q = (q*Quaternion(step.normalized(),step.length())).normalized()
	var jets := (next-w)/maxf(0.0001,dt*SPIN_ACCEL)
	suit.jet_x = jets.x
	suit.jet_y = jets.y
	suit.jet_z = jets.z
	suit.wx = next.x
	suit.wy = next.y
	suit.wz = next.z
	set_attitude(suit,q)


func coast(who: String) -> void:
	# Stop steering without cancelling any accumulated momentum.
	paths.erase(who)
	attitudes.erase(who)
	suits[who].mode = "drift"
	suits[who].auto = false


func move(player: int, cmd: Dictionary) -> String:
	var who := str(player)
	if who not in suits:
		return "Leave the pod before using the thruster pack."
	var suit: Dictionary = suits[who]
	if cmd.op in ["move","thrust","spin"]:
		for field: String in ["x","y","z"]:
			if not Assembly.number(cmd.get(field),-1.001,1.001):
				return "Invalid suit thrust."
		var axis := Vector3(cmd.x,cmd.y,cmd.z).limit_length()
		var control := torques if cmd.op=="spin" else inputs
		if axis.is_zero_approx():
			control.erase(who)
			return ""
		suit.meeting = false
		if suit.auto: coast(who)
		if cmd.op=="spin":
			attitudes.erase(who)
		else:
			suit.mode = "drift"
		# Calibrated docking pulses use ship axes. A two-person beam uses
		# the common dock frame. Free packs resolve thrust on each step.
		control[who] = {"axis":axis,"ttl":INPUT_WINDOW,"local":cmd.op=="thrust"}
	elif cmd.op in ["look","aim_suit","face_ship"]:
		if suit.get("coupled",false): return "Release the beam before turning your suit."
		var goal: Quaternion
		if cmd.op=="aim_suit":
			# Mouse flight sends an absolute target in the ship frame.
			# The host still integrates every rotational jet and counterburn.
			for key: String in ["qx","qy","qz","qw"]:
				if not Assembly.number(cmd.get(key),-1.001,1.001): return "Invalid visor bearing."
			goal = Quaternion(cmd.qx,cmd.qy,cmd.qz,cmd.qw)
			if absf(goal.length_squared()-1.0)>0.001: return "Invalid visor bearing."
			goal = goal.normalized()
		elif cmd.op=="look":
			if not Assembly.number(cmd.get("yaw"),-PI,PI) or not Assembly.number(cmd.get("pitch"),-PI,PI):
				return "Invalid suit turn."
			if cmd.yaw==0 and cmd.pitch==0: return "Drag to turn your suit."
			var q := attitude(suit)
			goal = q if suit.auto else attitudes.get(who,q)
			var delta := Quaternion(Vector3.UP,cmd.yaw)*Quaternion(Vector3.RIGHT,cmd.pitch)
			goal = turn_goal(q,goal,delta)
		else:
			goal = ship_attitude(position(suit))
		if suit.auto: coast(who)
		suit.meeting = false
		torques.erase(who)
		attitudes[who] = goal
	elif cmd.op in ["approach","board"]:
		suit.meeting = false
		inputs.erase(who)
		torques.erase(who)
		attitudes.erase(who)
		suit.mode = "panel" if cmd.op=="approach" else "board"
		route(who)
	elif cmd.op=="brake":
		suit.meeting = false
		inputs.erase(who)
		paths.erase(who)
		torques.erase(who)
		attitudes.erase(who)
		suit.mode = "brake"
	else:
		return "Unknown suit command."
	suit.auto = suit.mode in ["panel","board"]
	return ""


func route(who: String, station: Variant=null) -> void:
	# Only the explicit autopilot uses waypoints. Fly around the outside of
	# the stack when a straight line to the hatch would go through the tank.
	var suit: Dictionary = suits[who]
	var p := position(suit)
	var side := -1.0 if who == "1" else 1.0
	var lane := side if absf(p.x) < 0.20 else signf(p.x)
	var margin := hull_radius + 1.1
	# Keep both crew within gloved reach of their half of the latch.
	var target := Vector3(side * 0.63, HATCH - panel_at, maxf(panel_radius + 0.535, hull_radius + 0.50))
	if station is Vector3:
		target = station
	if suit.mode == "board":
		target = hatch(who,suit.aft)
	var path: Array[Vector3] = []
	var front := maxf(margin,2.38)
	if is_finite(station_port):
		# A free flyer can be behind the arrays. Recover down the clear
		# side lane, then approach from in front of the service rails.
		front = maxf(front,3.54)
		if p.z<0.58:
			var clearance := lane*(6.96 if truss and p.y>=station_port else 4.68)
			path.append(Vector3(clearance,p.y,minf(-2.51,p.z)))
			path.append(Vector3(clearance,p.y,front))
		elif p.z<front-0.24 and Vector2(p.x-target.x,p.y-target.y).length()>1.4:
			path.append(Vector3(p.x,p.y,front))
		if not path.is_empty() or absf(target.y-p.y)>1.4:
			path.append(Vector3(target.x,target.y,maxf(target.z,front)))
		# A suit near the end of the line cannot first translate another
		# seven metres sideways. Reel in a little on that leg so the
		# waypoint stays reachable, even out beyond the solar wings.
		var reel := anchor(who,suit.aft)
		for i in range(path.size()):
			path[i] = reel+(path[i]-reel).limit_length(line_limit()-1.0)
		path.append(target)
		paths[who] = path
		return
	if service and (p.z<0.0 or target.z<0.0):
		# Use the open side above the solar roots for a solo trip from
		# one hatch to the other. Approach the relay face from behind.
		var back := -maxf(hull_radius+3.16,4.0)
		if p.z<0: path.append(Vector3(p.x,p.y,back))
		if (p.z<0)!=(target.z<0):
			var bend := Vector3(hull_radius+1.14,HATCH-0.53,0)
			path.append(bend+Vector3.BACK*(back if p.z<0 else front))
			path.append(bend+Vector3.BACK*(back if target.z<0 else front))
		path.append(Vector3(target.x,target.y,back if target.z<0 else front))
		path.append(target)
		paths[who] = path
		return
	if wings and p.z<0.405 and absf(p.x)>hull_radius:
		# Come around the end of the deployed wing, never through it.
		var tip := panel_radius+3.68
		path.append(Vector3(lane*tip,p.y,minf(-0.83,p.z)))
		path.append(Vector3(lane*tip,p.y,front))
	elif wings and p.z<front-0.18:
		path.append(Vector3(p.x,p.y,front))
	elif p.z < hull_radius + CLEARANCE:
		if p.z < 0.0 and absf(p.x) < margin:
			path.append(Vector3(lane * margin, p.y, -margin))
		if p.z < 0.0 or absf(p.x) > hull_radius:
			path.append(Vector3(lane * margin, target.y, margin + 0.6))
		if lane != side:
			path.append(Vector3(side * margin, target.y + 0.6, margin + 0.9))
	if wings:
		path.append(Vector3(target.x,target.y,maxf(target.z,front)))
	path.append(target)
	paths[who] = path


func advance(dt: float) -> void:
	for who: String in suits.keys():
		if suits[who].get("coupled",false): continue # BeamMotion advances both grips together.
		spin(who,dt)
		step_suit(who, dt)
	if suits.size() == 2:
		separate_suits()


func line_limit() -> float:
	return maxf(LINE_LENGTH,height+6.0)


func step_suit(who: String, dt: float) -> void:
	var suit: Dictionary = suits[who]
	var p := position(suit)
	var v := velocity(suit)
	var next := v
	# The pack develops the same thrust when both gloves are loaded.
	var inertia: float = 1.0+suit.get("load_kg",0.0)/(Size.SUIT_KG+Size.PACK_KG+Size.CREW_KG)
	var braking := BRAKING/inertia
	var away := p-anchor(who,suit.aft)
	var limit := line_limit()
	var radial := maxf(0.0,away.normalized().dot(v))
	if away.length()+radial*radial/(2*braking)>limit-0.35 and not suit.auto:
		# The reel pays out freely. Brake only as the last of the safety
		# line runs out, allowing stopping distance for a full-speed drift.
		inputs.erase(who)
		suit.mode = "rescue"
	if suit.auto:
		var path: Array = paths[who]
		var offset: Vector3 = path.front() - p
		var distance_left := offset.length()
		if path.size() > 1 and distance_left < 0.35:
			path.pop_front()
			offset = path.front() - p
			distance_left = offset.length()
		var speed := minf(2.8, minf(3.2 * distance_left, sqrt(3.6 * distance_left/inertia)))
		next = v.move_toward(offset.normalized() * speed, braking * dt)
		if distance_left < 0.035 and next.length() < 0.12 and path.size() == 1:
			if suit.mode == "board":
				board(int(who))
				return
			paths.erase(who)
			suit.auto = false
			suit.mode = "brake"
	elif suit.mode == "rescue":
		next = v.move_toward(-away.normalized()*1.4,braking*dt)
		if away.length()<limit-2.0:
			suit.mode = "brake"
	elif suit.mode == "brake":
		next = v.move_toward(Vector3.ZERO, braking * dt)
		if next.is_zero_approx():
			suit.mode = "hold"
	elif who in inputs:
		var input: Dictionary = inputs[who]
		var pulse: float = minf(input.ttl, dt)
		var axis: Vector3 = input.axis
		if input.local: axis = flight_frame(suit)*axis
		next = (v + axis * ACCEL * pulse/inertia).limit_length(MAX_SPEED)
		input.ttl -= dt
		if input.ttl <= 0.0:
			inputs.erase(who)
	var thrust := ((next - v) / maxf(dt, 0.000001)).limit_length(BRAKING)
	suit.ax = thrust.x
	suit.ay = thrust.y
	suit.az = thrust.z
	var at := p+(v+next)*(0.5*dt)
	var reel := anchor(who,suit.aft)
	if at.distance_to(reel)>limit:
		var outward := (at-reel).normalized()
		at = reel+outward*limit
		next -= outward*maxf(0.0,next.dot(outward))
	commit(suit,at,next)


func commit(suit: Dictionary, p: Vector3, v: Vector3) -> void:
	# Rounded hull collision, with open space beyond both ends of the ship.
	var axis := Vector3(0, clampf(p.y, HATCH - height + 0.45, HATCH - 0.8), 0)
	var offset := p - axis
	var radius := Size.radius_at(HATCH-p.y,panel_radius-PANEL_OFFSET) if p.y>HATCH-panel_at-tank_length*0.5 else hull_radius
	if offset.length() < radius + CLEARANCE:
		var n := offset.normalized() if not offset.is_zero_approx() else Vector3.BACK
		p = axis + n * (radius + CLEARANCE)
		v -= n * minf(0.0, v.dot(n)) * 1.04
	if lark:
		var clear := Size.clear_lark(p,HATCH,CLEARANCE,freight)
		if clear!=p:
			var n := p.direction_to(clear)
			v -= n*minf(0.0,v.dot(n))
			p = clear
	if is_finite(station_port):
		var clear := Size.clear_station(p,station_port,CLEARANCE,loft,truss,pier,work_y)
		if clear!=p:
			var n := p.direction_to(clear)
			v -= n*minf(0.0,v.dot(n))
			p = clear
	if wings:
		var side := -1.0 if p.x<0.0 else 1.0
		var mid := HATCH-panel_at+minf(tank_length*0.272,0.39)
		var closest := Vector3(side*clampf(absf(p.x),panel_radius+0.11,panel_radius+2.84),clampf(p.y,mid-0.46,mid+0.46),0)
		var away := p-closest
		if away.length()<0.405:
			var n := away.normalized() if not away.is_zero_approx() else Vector3.BACK
			p = closest+n*0.405
			v -= n*minf(0.0,v.dot(n))
	if service:
		var mid := HATCH-panel_at
		var closest := Vector3(clampf(p.x,-1.07,1.07),clampf(p.y,mid-1.18,mid+1.18),clampf(p.z,-panel_radius-1.24,-panel_radius))
		var away := p-closest
		if away.length()<0.39 and not away.is_zero_approx():
			var n := away.normalized()
			p = closest+n*0.39
			v -= n*minf(0.0,v.dot(n))
	suit.x = p.x
	suit.y = p.y
	suit.z = p.z
	suit.vx = v.x
	suit.vy = v.y
	suit.vz = v.z


func separate_suits() -> void:
	var left: Dictionary = suits["1"]
	var right: Dictionary = suits["2"]
	var d := position(right) - position(left)
	if d.length() >= 0.85:
		return
	var normal := d.normalized() if not d.is_zero_approx() else Vector3.RIGHT
	var overlap := (0.85 - d.length()) * 0.5
	var impulse := minf(0.0, (velocity(right) - velocity(left)).dot(normal)) * 0.55
	commit(left, position(left) - normal * overlap, velocity(left) + normal * impulse)
	commit(right, position(right) + normal * overlap, velocity(right) - normal * impulse)
