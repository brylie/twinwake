# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Harbor's aft port and the commissioned Kite relay travel in circular
## equatorial orbits. Injection and velocity matching are separate finite
## burns. Only the last few metres use the local station-keeping controller.
const Orbit := preload("res://game/model/orbit.gd")
const Planner := preload("res://game/model/planner.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const Attitude := preload("res://game/model/attitude.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Arm := preload("res://game/model/manipulator.gd")
const Lunar := preload("res://game/model/lunar_meet.gd")
const Cargo := Vehicle.Assembly.Cargo
const PORTS := ["harbor","waystation"]
const COLLARS := PORTS+["orbiter"]
const TARGETS := {"waystation":[29000.0,0.0,"Waystation"],"harbor":[116000.0,0.07,"Harbor"],"kite":[114800.0,-0.01,"Kite"]}
const START := 68.0
const STANDOFF := 9.0
const ACCEL := 0.32
const SHIFT := 0.08
const LATERAL_ACCEL := 0.16
const TOLERANCE := 0.17
const GUARD := 4.0
# The port is on a parallel axis, 96 cm to starboard of the reference
# orbit. This is a geometric offset, not a velocity change at intercept.
const PORT_SIDE := 0.96
const TRAVEL := 0.106
const SETTLE := 0.68
const HARD_LOCK := 1.85
const OPEN_LOCK := 1.04
const SOFT_SPEED := 0.12
const OUTER := [0.35,1.15,1.85,2.45]
const INNER := [0.10,0.25,0.50]
const SIDE := ["slide_in","slide_out","slide_left","slide_right","stop_slide"]
const PILOT := ["slower","faster","brake_close"]
const COMMANDS := ["close","final","dock","depart","breakaway"]+SIDE+PILOT


static func angular(rate_radius: float) -> float:
	return sqrt(Orbit.MU/(rate_radius*rate_radius*rate_radius))


static func lane(s: Dictionary, id: String) -> float:
	# Approach on a parallel line clear of Harbor's port. These are
	# radial offsets at rendezvous, included in the intercept solution.
	if id not in PORTS: return 0.0
	return {"supply":-1.6,"rescue":2.4}.get(s.training.id,1.2)


static func target(id: String, t: float, behind: float = 0.0, closing: float = 0.0,
		level: float = 0.0, slide: float = 0.0) -> Dictionary:
	var orbit: float = TARGETS[id][0]
	var radius := orbit+level
	var angle: float = TARGETS[id][1]+angular(orbit)*t-behind/orbit
	var speed := (angular(orbit)+closing/orbit)*radius
	return {"x":radius*cos(angle),"y":radius*sin(angle),"z":0.0,
		"vx":-speed*sin(angle)+slide*cos(angle),"vy":speed*cos(angle)+slide*sin(angle),
		"vz":0.0,"time":t,"body":Orbit.HOME}


static func at(s: Dictionary, id: String, t: float, behind: float=0.0, level: float=0.0) -> Dictionary:
	if id=="waystation": return Lunar.point(s,t,behind,0.0,level)
	return target(id,t,behind,0.0,level)


static func distance(a: Dictionary, b: Dictionary) -> float:
	return Orbit.norm(a.x-b.x,a.y-b.y,a.z-b.z)


static func harbor_port(t: float) -> Dictionary:
	var port := target("harbor",t)
	# The local camera's starboard axis is inertial -Z.
	port.z = -PORT_SIDE
	return port


static func relative_speed(a: Dictionary, b: Dictionary) -> float:
	return Orbit.norm(a.vx-b.vx,a.vy-b.vy,a.vz-b.vz)


static func plan(s: Dictionary, stages: Array, id: String) -> Dictionary:
	if id=="waystation": return Lunar.plan(s,stages,START,lane(s,id))
	var m := Orbit.metrics(s)
	var radius: float = TARGETS[id][0]
	if not Orbit.stable(s) or s.body!=Orbit.HOME or m.inclination>0.000002 or m.e>0.022 or m.ap>radius-Orbit.R-350.0:
		return {"error":"Start in the 12 km eastbound parking orbit below the target."}
	var lead := 50.0
	var relative: float = TAU/m.period-angular(radius)
	var trial := {}
	# At the far end of a half-ellipse the target must be START metres
	# ahead. Estimate the next such window, then solve for the actual
	# epoch using the vehicle's (slightly eccentric) parking orbit.
	var wait := lead
	for i in range(8):
		var mid := Orbit.after(s,wait)
		var half := PI/angular((Orbit.distance(mid)+radius)*0.5)
		var at := target(id,mid.time+half,START)
		var phase := angle_difference(atan2(mid.y,mid.x)+PI,atan2(at.y,at.x))
		if i==0:
			phase = fposmod(phase,TAU)
		wait += phase/relative
		if wait<lead-5.0:
			wait += TAU/relative
	if wait>60000.0:
		return {"error":"The orbits are too close. Start from the lower parking orbit."}
	# Correct the tangential impulse and departure epoch together. The
	# residuals below come from flying the real motor and propagating the
	# resulting orbit, never from placing the ship at the target.
	var trim := 0.0
	for iteration in range(7):
		trial = estimate(s,stages,id,wait,trim)
		if "error" in trial:
			return trial
		if maxf(absf(trial.radial),absf(trial.along))<0.015:
			return trial.plan
		var clock := estimate(s,stages,id,wait+0.20,trim)
		var thrust := estimate(s,stages,id,wait,trim+0.005)
		if "error" in clock or "error" in thrust:
			break
		var a: float = (clock.radial-trial.radial)/0.20
		var b: float = (thrust.radial-trial.radial)/0.005
		var c: float = (clock.along-trial.along)/0.20
		var d: float = (thrust.along-trial.along)/0.005
		var det := a*d-b*c
		if absf(det)<1e-6:
			break
		wait += clampf((b*trial.along-d*trial.radial)/det,-40.0,40.0)
		trim += clampf((c*trial.radial-a*trial.along)/det,-1.0,1.0)
	return {"error":"No safe intercept. Retry from a low circular orbit."}


static func estimate(s: Dictionary, stages: Array, id: String, wait: float, trim: float) -> Dictionary:
	var mid := Orbit.after(s,wait)
	var r := Orbit.distance(mid)
	var radius: float = TARGETS[id][0]
	var axis := (r+radius)*0.5
	var vt := sqrt(Orbit.MU*(2.0/r-1.0/axis))+trim
	var p := Planner.maneuver(s,stages,mid,"rendezvous",-mid.y*vt/r-mid.vx,mid.x*vt/r-mid.vy,-mid.vz)
	if "error" in p:
		return p
	p.arrival = mid.time+PI/angular(axis)
	p.target = id
	p.pe = Orbit.metrics(p.departure).pe
	var end := Orbit.after(p.departure,p.arrival-p.departure.time)
	var goal := target(id,p.arrival,START)
	return {"plan":p,"radial":Orbit.distance(end)-radius-lane(s,id),"along":radius*angle_difference(atan2(goal.y,goal.x),atan2(end.y,end.x))}


static func match_burn(s: Dictionary, stages: Array, id: String, arrival: float) -> Dictionary:
	var at := Orbit.after(s,arrival-s.time)
	var goal := at(s,id,arrival,START,lane(s,id))
	if distance(at,goal)>1.0:
		return {"error":"Approach outside the corridor. Replan from parking orbit."}
	var p := Planner.maneuver(s,stages,at,"match",goal.vx-at.vx,goal.vy-at.vy,goal.vz-at.vz)
	if not p.has("error"):
		p.target = id
		p.pe = Orbit.metrics(p.departure).pe
	return p


static func engage(s: Dictionary, events: Array, offset: float) -> bool:
	var o: Dictionary = s.ops
	var level := lane(s,o.target)
	var expected := at(s,o.target,s.time,START,level)
	if distance(s,expected)>1.0 or relative_speed(s,expected)>0.12:
		return false
	o.state = "hold"
	o.level = level
	o.cross = -s.z-PORT_SIDE if o.target in PORTS else 0.0
	o.recheck = ""
	o.coupled_at = -1.0
	if o.target=="waystation":
		var port := Lunar.point(s,s.time)
		var normal := Lunar.position(port).cross(Lunar.velocity(port)).normalized()
		var delta := Lunar.position(s)-Lunar.position(port)
		o.cross = -delta.dot(normal)-PORT_SIDE
		o.gap = -delta.dot(normal.cross(Lunar.position(port).normalized()))-offset
	else:
		var center := target(o.target,s.time)
		o.gap = TARGETS[o.target][0]*angle_difference(atan2(s.y,s.x),atan2(center.y,center.x))-offset
	o.closing = 0.0
	Attitude.target(s,0.0,0.0)
	Objectives.record(events,s,"matched","Matched "+TARGETS[o.target][2]+" at %.1f m" % o.gap)
	return true


static func controls(s: Dictionary) -> Dictionary:
	return s.get("lander",{}).get("approach",s.ops)


static func name_of(id: String) -> String:
	return "Orbiter" if id=="orbiter" else TARGETS[id][2]


static func aligned(o: Dictionary) -> bool:
	return o.level==0.0 and o.cross==0.0 and o.slide==0.0 and o.drift==0.0 and o.demand==0.0 and o.lateral==0.0 and not o.centering


static func offset_xy(o: Dictionary) -> Vector2:
	return Vector2(o.cross,o.level)


static func brake_at(distance_left: float, velocity: float) -> float:
	return distance_left+velocity*absf(velocity)/(2.0*LATERAL_ACCEL)


static func stopping_point(o: Dictionary) -> Vector2:
	return Vector2(brake_at(o.cross,o.drift),brake_at(o.level,o.slide))


static func in_corridor(o: Dictionary) -> bool:
	return stopping_point(o).length()<=0.78 and offset_xy(o).length()<=0.84 and Vector2(o.drift,o.slide).length()<=0.12


static func remaining(o: Dictionary) -> float:
	return maxf(0.0,o.gap-(TRAVEL if o.target in COLLARS else 0.0))


static func setting(o: Dictionary) -> float:
	if o.state=="approach": return OUTER[int(o.pace)]
	if o.state=="final": return INNER[int(o.pace)]
	return 0.0


static func pulse(current: float, direction: float) -> float:
	var next := clampf(current+direction*SHIFT,-3.0*SHIFT,3.0*SHIFT)
	return next if absf(next)>0.001 else 0.0


static func command(s: Dictionary, _events: Array, op: String) -> String:
	var o := controls(s)
	if op in SIDE:
		if o.target not in COLLARS or o.state not in ["hold","ready","approach","final"] or o.centering or aligned(o):
			return "Translation jets operate on the offset approach to a port."
		match op:
			"stop_slide":
				o.demand = 0.0
				o.lateral = 0.0
			"slide_in","slide_out":
				o.demand = pulse(o.demand,1 if op=="slide_out" else -1)
			"slide_right","slide_left":
				o.lateral = pulse(o.lateral,1 if op=="slide_right" else -1)
		return ""
	match op:
		"close":
			if o.state!="hold": return "Start at the outer hold point."
			o.state = "approach"
			o.pace = 3 if o.target=="kite" else 2
		"faster","slower":
			if o.state not in ["approach","final"]:
				return "Start closing before setting a speed."
			var idx: int = int(o.pace)+(1 if op=="faster" else -1)
			if idx<0 or idx>=(INNER.size() if o.state=="final" else OUTER.size()):
				return "At the speed limit for this leg."
			if op=="faster" and o.state=="final" and remaining(o)<1.4:
				return "Keep to contact speed this close to the port."
			o.pace = idx
		"brake_close":
			if o.state not in ["approach","final"]:
				return "Wait for closing motion."
			o.state = "hold" if o.state=="approach" else "ready"
		"final":
			if not in_corridor(o):
				return "Use the side jets to line up with the port first."
			if o.state!="ready" or o.closing>0.001 or o.gap>STANDOFF+0.05:
				return "Brake to a stop inside the 9 m hold point."
			o.state = "final"
			o.recheck = ""
			o.pace = 2 if o.gap>=2.2 else 0
		"dock":
			if o.target not in COLLARS or o.state!="capture" or not aligned(o) or s.time-o.coupled_at<SETTLE:
				return "Wait for the soft ring to catch and settle before locking."
			o.state = "locking"
			o.coupled_at = s.time
		"depart":
			if o.state!="docked": return "Dock and lock the collars first."
			if o.open: return "Secure the cargo doors before departure."
			if o.target=="waystation" and Vehicle.Payload.waiting(o):
				return "Complete the scheduled transfers before releasing the collar."
			o.state = "releasing"
			o.coupled_at = s.time
		"breakaway":
			if o.state not in ["hold","ready","approach","capture","final"] or o.open:
				return "Release any connection and secure the cargo doors before retreating."
			o.state = "backing"
			o.demand = 0.0
			o.lateral = 0.0
			o.centering = false
			o.recheck = ""
		_:
			return "Choose an approach action."
	return ""


static func trim_speed(distance_left: float) -> float:
	return -signf(distance_left)*minf(SHIFT,sqrt(1.6*LATERAL_ACCEL*absf(distance_left)))


static func translate_ship(s: Dictionary, events: Array, dt: float) -> void:
	var o := controls(s)
	o.translation = 0.0
	o.jet_side = 0.0
	if aligned(o): return
	# Pulse commands change velocity. Only a deliberate brake in the
	# two-dimensional capture circle hands fine motion to the position hold.
	var stop := stopping_point(o)
	if (absf(stop.x)>=GUARD and stop.x*o.lateral>0) or o.state=="backing": o.lateral = 0.0
	if (absf(stop.y)>=GUARD and stop.y*o.demand>0) or o.state=="backing": o.demand = 0.0
	if o.demand==0 and o.lateral==0 and stop.length()<=TOLERANCE and o.state!="backing":
		o.centering = true
	var before_x: float = o.drift
	var before_y: float = o.slide
	o.drift = move_toward(o.drift,trim_speed(o.cross) if o.centering else o.lateral,LATERAL_ACCEL*dt)
	o.slide = move_toward(o.slide,trim_speed(o.level) if o.centering else o.demand,LATERAL_ACCEL*dt)
	o.cross += (before_x+o.drift)*0.5*dt
	o.level += (before_y+o.slide)*0.5*dt
	o.jet_side = clampf((o.drift-before_x)/(LATERAL_ACCEL*dt),-1.0,1.0)
	o.translation = clampf((o.slide-before_y)/(LATERAL_ACCEL*dt),-1.0,1.0)
	if o.centering and offset_xy(o).length()<0.0003 and Vector2(o.drift,o.slide).length()<0.009:
		o.drift = 0.0
		o.cross = 0.0
		o.slide = 0.0
		o.level = 0.0
		o.centering = false
		Objectives.record(events,s,"aligned_port","Braked on both axes at "+name_of(o.target)+"’s docking collar")


static func lock_fraction(s: Dictionary) -> float:
	var o := controls(s)
	if o.state=="docked": return 1.0
	if o.state=="locking": return clampf((s.time-o.coupled_at)/HARD_LOCK,0.0,1.0)
	if o.state=="releasing": return 1.0-clampf((s.time-o.coupled_at)/OPEN_LOCK,0.0,1.0)
	return 0.0


static func capture_extension(o: Dictionary, t: float) -> float:
	# Soft spring compression, followed by powered retraction. The
	# spacecraft and the visible mechanism share this contact distance.
	var elapsed: float = maxf(0.0,t-o.coupled_at)
	if o.state=="capture":
		return TRAVEL-0.017*sin(11.0*elapsed)*exp(-6.0*elapsed)*(1.0-smoothstep(0.42,SETTLE,elapsed))
	if o.state=="docked": return 0.0
	if o.state=="locking": return TRAVEL*(1.0-smoothstep(0.23,0.86,elapsed/HARD_LOCK))
	if o.state=="releasing": return TRAVEL*smoothstep(0.14,0.77,elapsed/OPEN_LOCK)
	return TRAVEL


static func axial(s: Dictionary, events: Array, dt: float) -> void:
	var o := controls(s)
	var harbor: bool = o.target in COLLARS
	o.jet_ahead = 0.0
	if harbor and o.state in ["capture","locking","docked","releasing"]:
		var then: float = s.time+dt
		var separation := capture_extension(o,then)
		o.closing = (o.gap-separation)/dt
		o.gap = separation
		if o.state=="locking" and then-o.coupled_at>=HARD_LOCK:
			o.state = "docked"
			if o.target!="orbiter":
				Objectives.record(events,s,"dock",name_of(o.target)+" clamps locked and seals compressed")
			if o.target=="waystation" and "manifest" in o and Vehicle.Payload.waiting_cases(o):
				Objectives.record(events,s,"cache_dock","Samples connected to the ferry pier")
		elif o.state=="releasing" and then-o.coupled_at>=OPEN_LOCK:
			o.state = "backing"
			Objectives.record(events,s,"depart","Released "+name_of(o.target)+" docking collar")
		return
	var before: float = o.closing
	var speed := setting(o)
	if o.target=="orbiter" and o.assisted:
		# Fly the same hardware as the crew. Wait outside the inner
		# metre until lateral motion stops and slow to contact speed.
		var left := remaining(o)-(0.0 if aligned(o) else 1.4)
		speed = minf(1.45,sqrt(maxf(0.0,1.66*ACCEL*left)))
		if left<0.20: speed = minf(speed,0.10)
	elif o.state=="approach":
		speed = minf(speed,sqrt(maxf(0.0,1.74*ACCEL*(o.gap-STANDOFF))))
	elif o.state=="final":
		if harbor:
			# A fast or misaligned pass ends at a recoverable hold. Never
			# snap a moving ship to the station or finish the job for it.
			var clearance := remaining(o)-before*before/(2.0*ACCEL)
			if not aligned(o) and clearance<=1.28:
				o.recheck = "aim"
			elif clearance<=0.38 and (before>SOFT_SPEED or speed>SOFT_SPEED):
				o.recheck = "fast"
			if o.recheck!="":
				o.state = "ready"
				speed = 0.0
		else:
			speed = minf(speed,sqrt(maxf(0.0,1.74*ACCEL*o.gap)))
	elif o.state=="backing":
		speed = -minf(1.7,sqrt(maxf(0.0,1.74*ACCEL*(78.0-o.gap))))
	o.closing = move_toward(o.closing,speed,ACCEL*dt)
	o.jet_ahead = clampf((o.closing-before)/(ACCEL*dt),-1.0,1.0)
	o.gap = maxf(0.0,o.gap-(before+o.closing)*dt*0.5)
	if o.state in ["approach","hold"] and o.gap<=STANDOFF+0.001 and o.closing<0.08:
		o.gap = STANDOFF
		o.closing = 0.0
		o.state = "ready"
	if o.state=="final" and remaining(o)<=0.001 and o.closing<=SOFT_SPEED and aligned(o):
		o.gap = TRAVEL if harbor else 0.0
		o.state = "capture"
		o.coupled_at = s.time+dt
		if harbor:
			Objectives.record(events,s,"soft_capture","Contact at %.2f m/s. Soft ring caught." % o.closing)
		o.closing = 0.0


static func follow(s: Dictionary, stages: Array, events: Array, dt: float, offset: float, tank_radius: float=0.8) -> void:
	var o: Dictionary = s.ops
	var old_slide: float = o.slide
	var before: float = o.closing
	var old_drift: float = o.drift
	var coupled: bool = o.target in PORTS and o.state in ["capture","locking","docked","releasing"]
	translate_ship(s,events,dt)
	axial(s,events,dt)
	# In the co-rotating frame, pay for actual velocity changes plus
	# the Coriolis and gravity-gradient corrections on all three axes.
	var lunar: bool = o.target=="waystation"
	var n := sqrt(Orbit.LUNAR_MU/Orbit.distance(s)**3) if lunar else angular(TARGETS[o.target][0])
	var point := {} if lunar else target(o.target,s.time+dt,o.gap+offset,o.closing,o.level,o.slide)
	var cross_dv := 0.0
	if o.target=="kite":
		# Meet the relay beside the bay, away from the nose.
		var span := 24.0
		var f := clampf((36.0-o.gap)/span,0.0,1.0)
		var lane_z := -(tank_radius+Arm.pickup_offset().z)
		point.z = lane_z*smoothstep(0.0,1.0,f)
		point.vz = lane_z*(6.0*f*(1.0-f))*o.closing/span
	else:
		point.z = -(o.cross+PORT_SIDE)
		point.vz = -o.drift
		if o.state=="backing":
			# Return to the reference plane once clear of the port.
			var f := clampf((o.gap-12.0)/53.0,0.0,1.0)
			point.vz += point.z*6.0*f*(1.0-f)*o.closing/53.0
			point.z *= 1.0-smoothstep(0.0,1.0,f)
	if lunar:
		cross_dv = point.vz+old_drift+n*n*point.z*dt
		point = Lunar.point(s,s.time+dt,o.gap+offset,o.closing,o.level,o.slide,point.z,point.vz)
	else: cross_dv = point.vz-s.vz+n*n*point.z*dt
	if not coupled:
		var correction := Orbit.norm(o.closing-before+2.0*n*o.slide*dt,
			o.slide-old_slide-(2.0*n*o.closing+3.0*n*n*o.level)*dt,cross_dv)
		var used := Vehicle.mass(s,stages)*(1.0-exp(-correction/1150.0))
		s.fuel[s.stage] = maxf(s.fuel[s.stage]-used,0.0)
	s.merge(point,true)
	Attitude.advance(s,dt)
	if o.state=="backing" and o.gap>=77.999 and absf(o.closing)<0.08:
		o.state = ""
		if lunar: o.target = ""
		for field: String in ["closing","level","slide","demand","translation","cross","drift","lateral","jet_side","jet_ahead"]:
			o[field] = 0.0
		o.centering = false
		o.pace = 0
		o.recheck = ""
		o.coupled_at = -1.0
