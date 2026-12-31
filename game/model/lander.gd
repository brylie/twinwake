# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## The vessel coordinates belong to the lander while it is away. An epoch
## state keeps the orbiter on its own Kepler trajectory in the same frame.
## All dynamics, including the plane basis, use GDScript scalar doubles.
const Orbit := preload("res://game/model/orbit.gd")
const Atlas := preload("res://game/model/lunar_atlas.gd")
const Course := preload("res://game/model/landing_course.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Cargo := Assembly.Cargo
const Logistics := preload("res://game/model/logistics.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Attitude := preload("res://game/model/attitude.gd")
const Rendezvous := preload("res://game/model/rendezvous.gd")
const Payload := preload("res://game/model/payload.gd")
const DRY := Assembly.LARK_DRY
const TANK := Assembly.LARK_FUEL
const THRUST := 19000.0
const EXHAUST := 2240.0
const PARK := 3100.0
const MEET := 23.0
const HIGH_LANE := 0.84
const PORT := Assembly.Size.PORT
const RELEASE_TIME := 9.0
const HANDOVER := 3.2
const SPRING_SPEED := 1.28
const PLUME_CLEARANCE := 18.0
const SPEED_LIMIT := 2.5
const JOIN_RESERVE := 75.0
const CLIMB_DV := 353.0
const MIN_ASCENT := 530.0
const SAMPLE_TIME := 2.75
const COAST := ["parking","window","transfer"]+Course.COAST
const PHASES := ["descent","surface","ascending","berth","docking","handover"]+COAST


static func orbital_normal(s: Dictionary) -> Dictionary:
	var x: float = s.y*s.vz-s.z*s.vy
	var y: float = s.z*s.vx-s.x*s.vz
	var z: float = s.x*s.vy-s.y*s.vx
	var h := Orbit.norm(x,y,z)
	return {"x":x/h,"y":y/h,"z":z/h}


static func tangent(n: Dictionary, p: Dictionary) -> Dictionary:
	var r := Orbit.distance(p)
	return {"x":(n.y*p.z-n.z*p.y)/r,"y":(n.z*p.x-n.x*p.z)/r,"z":(n.x*p.y-n.y*p.x)/r}


static func orbiter(s: Dictionary, when: float) -> Dictionary:
	var base: Dictionary = s.lander.parked
	return Orbit.after(base,when-base.time)


static func capacity(l: Dictionary) -> float:
	return TANK+(Cargo.XL_FUEL if l.get("xl",false) else 0.0)


static func dry(l: Dictionary) -> float:
	# Crew moves from the capsule to Lark. Two backpack systems travel
	# in Lark's equipment mass until the residents take them to the base.
	return DRY+(Cargo.XL_DRY if l.get("xl",false) else 0.0)+l.get("cargo_kg",0.0)+(-2.0*Assembly.Size.PACK_KG if l.get("remote",false) else Assembly.Size.CREW_PAIR)


static func budget(l: Dictionary) -> float:
	return EXHAUST*log((dry(l)+l.fuel)/dry(l))


static func payload_kg(ops: Dictionary) -> float:
	if "manifest" in ops: return Cargo.mass(Cargo.ground(ops.manifest))
	return Assembly.freight_kg(ops.get("freight","empty"),ops)


static func margin(s: Dictionary, pin: Dictionary) -> float:
	# A conservative preflight card, independent of undiscovered terrain.
	# The steepest powered approaches measured at 5, 15 and 26 km cost
	# 454, 592 and 694 m/s before the plane change. Allow for the high
	# point and the fastest node. Do not rely on fuel from a surface tank.
	var orbit := Orbit.metrics(s)
	var high := maxf(PARK,orbit.ap)
	var node_speed: float = orbit.r*orbit.vt/(Orbit.LUNAR_R+maxf(0,orbit.pe))
	var turn := 0.0 if pin.is_empty() else 2.0*sin(0.5*Course.inclination(orbital_normal(s),pin))
	var descent := 269.0+84.0*sqrt(high*0.001)+node_speed*turn
	var plan: Dictionary = s.ops.get("manifest",{})
	var l := {"xl":Cargo.wide(plan),"cargo_kg":payload_kg(s.ops)}
	l.fuel = capacity(l)
	consume(l,descent)
	return budget(return_vehicle(s,l))-return_requirement(high,turn)


static func return_vehicle(s: Dictionary, l: Dictionary) -> Dictionary:
	# Cargo carried as ballast on an unrelated mission remains aboard.
	# Predict the return only for a scheduled delivery. Once complete,
	# use actual cases, crew and any fuel pumped on the surface.
	var e: Dictionary = s.get("expedition",{})
	if e.get("phase")!="packed" or e.get("job")=="platform": return l
	var projected := l.duplicate()
	projected.cargo_kg = s.ops.get("manifest",{}).get("back",0)*Cargo.CASE_KG
	projected.remote = e.get("job")=="crew"
	return projected


static func return_requirement(high: float, turn: float) -> float:
	# Turn is the chord between unit plane normals. The velocity change
	# at the return node is the parking speed times this chord.
	var low := Orbit.LUNAR_R+PARK
	var top := Orbit.LUNAR_R+high
	var circular := sqrt(Orbit.LUNAR_MU/low)
	var depart := circular*(sqrt(2.0*top/(low+top))-1.0)
	return maxf(MIN_ASCENT,CLIMB_DV+circular*turn+depart+JOIN_RESERVE)


static func surface_margin(s: Dictionary) -> float:
	var l: Dictionary = s.lander
	var turn := 0.0
	if "original" in l: turn = sqrt(maxf(0.0,2.0-2.0*Course.dot(l.original,l.normal)))
	return budget(return_vehicle(s,l))-return_requirement(Orbit.metrics(l.parked).ap,turn)


static func hold_distance(l: Dictionary) -> float:
	return maxf(MEET,l.contact+9.0)


static func release_issue(s: Dictionary) -> String:
	if s.ops.lander_gone or "lander" not in s.ops.kits or "port" not in s.ops.kits:
		return "Fit the Lark stage and docking collar first."
	if s.ops.fairing_at<0 or s.body!=Orbit.MOON or not Orbit.stable(s):
		return "Keep Lark attached until you reach Oru orbit."
	if not s.ops.link:
		return "Power up the radio to track the parked orbiter."
	var m := Orbit.metrics(s)
	if m.pe<PARK+1500 or m.ap>26000.0 or m.e>0.04:
		return "Start in a circular orbit 5–26 km above Oru."
	return ""


static func command(s: Dictionary, events: Array, op: String, orbiter_port: float) -> String:
	var l: Dictionary = s.lander
	if l.is_empty():
		if op!="detach": return "Separate Lark first."
		var issue := release_issue(s)
		if issue!="": return issue
		s.lander = {"phase":"descent","parked":Orbit.after(s,0.0),"normal":orbital_normal(s),"fuel":TANK,
			"cargo_kg":payload_kg(s.ops),"remote":false,
			"gear":false,"gear_at":-1.0,"sample":false,"sample_at":-1.0,"touch":0.0,"date":-1.0,"arrival":-1.0,
			"dv":0.0,"gap":0.0,"closing":0.0,"burn_at":-1.0,"contact":orbiter_port+PORT}
		if "manifest" in s.ops:
			s.lander.xl = Cargo.wide(s.ops.manifest)
			s.lander.fuel = capacity(s.lander)
		s.ops.lander_gone = true
		s.rcs = Attitude.initial(s.pitch,s.heading)
		begin_release(s,orbiter_port)
		Objectives.record(events,s,"detach","Lark separated. The orbiter is holding its orbit.")
		return ""
	if l.phase=="docking":
		if l.approach.assisted: return "Docking assist is flying the approach."
		if op=="rejoin":
			assist(l.approach)
			return ""
		if op not in Rendezvous.COMMANDS or op in ["breakaway","depart"]:
			return "Use the approach controls or select Auto dock in Operations."
		if Attitude.turning(s): return "Wait for Lark to face the orbiter."
		return Rendezvous.command(s,events,op)
	match op:
		"gear":
			if l.phase not in ["descent"]+Course.OUTBOUND or l.gear:
				return "Extend the legs once during descent."
			l.gear = true
			l.gear_at = s.time
			Objectives.record(events,s,"gear","Landing legs extending")
		"sample_rock":
			if l.phase!="surface" or l.sample_at>=0.0:
				return "Collect one sample on Oru’s surface."
			l.sample_at = s.time
		"ascend":
			if l.phase!="surface" or not l.sample:
				return "Secure a lunar sample before ascent."
			if budget(l)<MIN_ASCENT:
				return "Insufficient ascent reserve. Restore the orbiter checkpoint."
			l.phase = "ascending"
			Objectives.record(events,s,"ascend","Lifted off from Oru")
		"plot_join":
			if l.phase!="parking" or not Orbit.stable(s):
				return "Settle into the lower parking orbit first."
			if not find_window(s):
				if budget(l)<=l.dv+JOIN_RESERVE:
					return "Short %.0f m/s for reunion. Reload the orbiter save and try a lower orbit or a closer track." % ceilf(l.dv+JOIN_RESERVE-budget(l))
				return "No safe rendezvous window. Try again after a short coast."
			l.phase = "window"
			Objectives.record(events,s,"join_window","Return window computed")
		"rejoin","fly_join":
			if l.phase!="berth" or l.gap>hold_distance(l)+0.5 or l.closing>0.1:
				return "Match the orbiter first."
			l.approach = Payload.proximity()
			l.approach.merge({"target":"orbiter","state":"hold","level":l.lane,
				"gap":l.gap-l.contact,"assisted":false},true)
			if op=="rejoin": assist(l.approach)
			l.phase = "docking"
		_:
			return "Follow the lander checklist to return to the orbiter."
	return ""


static func fail(s: Dictionary, events: Array, reason: String) -> void:
	s.throttle = 0.0
	s.impacted = true
	Objectives.record(events,s,"lander_fault",reason)


static func begin_release(s: Dictionary, orbiter_port: float) -> void:
	# Switch the tracked origin from the carrier to Lark's cabin. The two
	# collars are touching here. The orbiter keeps its own Kepler epoch.
	var l: Dictionary = s.lander
	var axis := Orbit.direction(s,s.pitch,s.heading)
	var distance := orbiter_port+Assembly.Size.LARK_AFT
	var cross_track: float = axis.x*l.normal.x+axis.y*l.normal.y+axis.z*l.normal.z
	var side := 1.0 if sin(s.pitch)>=0 else -1.0
	var radius := Orbit.distance(s)
	l.depart_pitch = s.pitch
	l.depart_heading = s.heading
	l.release = {"axis":axis,"offset":distance,"side":{},"jets":{}}
	# Translate to the clear side of the orbital plane's radial line.
	# Remove any out-of-plane offset before starting the coplanar descent.
	for k: String in ["x","y","z"]:
		l.release.side[k] = side*PLUME_CLEARANCE*s[k]/radius - cross_track*l.normal[k]*(distance+SPRING_SPEED*RELEASE_TIME*0.5)
		s[k] += axis[k]*distance
		s["v"+k] += axis[k]*SPRING_SPEED
	s.throttle = 0.0


static func separate(s: Dictionary, events: Array, dt: float) -> void:
	# Proximity guidance in metres relative to the moving return ship.
	# A spring pushes along the docking axis. Opposing jet pulses arrest
	# the push and translate radially, keeping both bells clear of the pod.
	var l: Dictionary = s.lander
	var move: Dictionary = l.release
	var ship := orbiter(s,s.time+dt)
	var age: float = minf(RELEASE_TIME,ship.time-l.parked.time)
	var t := age/RELEASE_TIME
	var along: float = move.offset + SPRING_SPEED*age*(1.0-0.5*t)
	var acceleration2 := 0.0
	for k: String in ["x","y","z"]:
		var forward: float = move.axis[k]
		var side: float = move.side[k]
		s[k] = ship[k]+forward*along+side*t*t*(3.0-2.0*t)
		s["v"+k] = ship["v"+k]+forward*SPRING_SPEED*(1.0-t)+side*6.0*t*(1.0-t)/RELEASE_TIME
		var a := -forward*SPRING_SPEED/RELEASE_TIME+side*6.0*(1.0-2.0*t)/(RELEASE_TIME*RELEASE_TIME)
		move.jets[k] = a
		acceleration2 += a*a
	if not consume(l,sqrt(acceleration2)*dt):
		fail(s,events,"Insufficient propellant for separation")
		return
	s.time = ship.time
	if age>=1.8:
		var track := tangent(l.normal,s)
		var aim := Orbit.attitude(s,-track.x,-track.y,-track.z)
		Attitude.target(s,aim.pitch,aim.heading)
	Attitude.advance(s,dt)
	if age>=RELEASE_TIME-1e-8:
		l.erase("release")
		if not s.get("oru",{}).get("target",{}).is_empty():
			l.erase("depart_pitch")
			l.erase("depart_heading")
			Course.schedule(s)
			Objectives.record(events,s,"clear_orbiter","Lark clear. Coasting to the landing burn.")
			return
		Objectives.record(events,s,"clear_orbiter","Lark clear. Starting the braking burn.")


static func step(s: Dictionary, events: Array, dt: float) -> void:
	var l: Dictionary = s.lander
	if l.phase=="descent" and "release" in l:
		separate(s,events,dt)
		return
	if l.phase=="surface":
		s.time += dt
		if not l.sample and l.sample_at>=0.0 and s.time-l.sample_at>=SAMPLE_TIME:
			l.sample = true
			Objectives.record(events,s,"sample_rock","Oru rock sealed in the return case")
		return
	if l.phase in ["berth","docking","handover"]:
		approach(s,events,dt)
		return
	var m := Orbit.metrics(s)
	var tangent_axis := tangent(l.normal,s)
	var vt: float = tangent_axis.x*s.vx+tangent_axis.y*s.vy+tangent_axis.z*s.vz
	var gravity: float = Orbit.LUNAR_MU/(m.r*m.r)
	var hold: float = gravity-vt*vt/m.r
	var lift := 0.0
	var along := 0.0
	if l.phase=="descent":
		# First cancel sideways motion. Fall freely until the braking
		# envelope intersects our speed, then ease onto the feet.
		along = -clampf(vt*1.05,-10.0,10.0) if absf(vt)>0.001 else 0.0
		var caution := 0.0
		if m.alt<115.0 and "seed" in s.get("oru",{}):
			var grade := Atlas.slope(Atlas.surface(s))
			caution = smoothstep(1.0,8.0,grade)*(1.0-smoothstep(12.0,115.0,m.alt))
		var goal := -minf(sqrt(maxf(0.0,8.0*m.alt)),maxf(lerpf(0.72,0.38,caution),m.alt*lerpf(0.215,0.123,caution)))
		if not s.get("oru",{}).get("target",{}).is_empty():
			# Track a falling sideways speed limit. Keep the legs clear of
			# the terrain while correcting any residual overshoot.
			var distance := Course.range_m(s)
			var speed := signf(distance)*minf(sqrt(8.8*absf(distance)),0.72*absf(distance))
			along = clampf((speed-vt)*1.28+m.vr*vt/m.r,-10.0,10.0)
			if absf(distance)>0.08:
				goal = maxf(goal,(minf(24.0,absf(distance)*0.45)-m.alt)*0.75)
		lift = maxf(0.0,hold+(goal-m.vr)*1.44)
	else:
		var error: float = PARK-m.alt
		var climb := clampf(error*0.37,-12.0,minf(64.0,sqrt(maxf(0.0,4.0*error))))
		if error<0.0:
			climb = maxf(-10.0,error*0.37)
		lift = clampf(hold+(climb-m.vr)*0.92,-3.5,12.5)
		var aim := sqrt(Orbit.LUNAR_MU/(Orbit.LUNAR_R+PARK))*smoothstep(80.0,2600.0,m.alt)
		along = clampf((aim-vt)*0.75+m.vr*vt/m.r,-6.0,12.0)
	var total := Orbit.norm(lift,along)
	var accel := minf(THRUST/(dry(l)+l.fuel),total)
	var scale := accel/total if total>1e-10 else 0.0
	lift *= scale
	along *= scale
	s.throttle = accel*(dry(l)+l.fuel)/THRUST
	if not consume(l,accel*dt):
		fail(s,events,"Lander ran out of fuel")
		return
	var aim := {}
	for k: String in ["x","y","z"]:
		aim[k] = (s[k]/m.r)*lift+tangent_axis[k]*along
	if accel>0.02:
		var orientation := Orbit.attitude(s,aim.x,aim.y,aim.z)
		Attitude.target(s,orientation.pitch,orientation.heading,"ascent")
	else:
		Attitude.target(s,PI/2.0,0.0)
	Attitude.advance(s,dt)
	# Symmetric gravity kicks with a constant commanded thrust vector over
	# this 1/60 s interval. There is no drag or parachute force on Oru.
	for k: String in ["x","y","z"]:
		s["v"+k] += (aim[k]-gravity*s[k]/m.r)*dt*0.5
		s[k] += s["v"+k]*dt
	var r := Orbit.distance(s)
	for k: String in ["x","y","z"]:
		s["v"+k] += (aim[k]-Orbit.LUNAR_MU*s[k]/(r*r*r))*dt*0.5
	s.time += dt
	if l.phase=="descent" and r<=Orbit.LUNAR_R:
		l.touch = Orbit.speed(s)
		if not l.gear or s.time-l.gear_at<2.0 or l.touch>SPEED_LIMIT:
			fail(s,events,"Landing gear was not locked" if not l.gear or s.time-l.gear_at<2.0 else "Hard landing on Oru")
			return
		for k: String in ["x","y","z"]:
			s[k] *= Orbit.LUNAR_R/r
			s["v"+k] = 0.0
		s.throttle = 0.0
		l.phase = "surface"
		l.erase("depart_pitch")
		l.erase("depart_heading")
		s.pitch = PI/2.0
		s.heading = 0.0
		s.rcs = Attitude.initial(s.pitch,s.heading)
		var location := "Oru"
		if "seed" in s.get("oru",{}):
			# A pin is a request. Contact is credited only where the physics
			# actually put the feet, and never after a hard landing.
			s.oru.landed = Course.at(s)
			if not s.oru.target.is_empty() and not Course.same(s.oru.landed,s.oru.target):
				var p := Course.direction(s.oru.target)
				if Course.dot(s,p)>0 and Orbit.distance(Course.cross(s,p))<0.125:
					s.oru.landed = s.oru.target.duplicate()
				else:
					s.oru.target = {}
			location = Atlas.name_for(Atlas.surface(s))
		Objectives.record(events,s,"landed",location+" · touchdown at %.2f m/s" % l.touch)
	elif l.phase=="ascending" and absf(m.alt-PARK)<0.6 and absf(m.vr)<0.15 and absf(m.vt-m.circular)<0.05:
		s.throttle = 0.0
		l.phase = "parking"
		l.gear = false
		l.gear_at = s.time
		Attitude.target(s,0.0,Orbit.attitude(s,s.vx,s.vy,s.vz).heading)
		if "original" in l:
			Course.schedule(s,true)
			Objectives.record(events,s,"climbed","Coasting to the crossing with the orbiter’s plane")
			return
		Objectives.record(events,s,"parking","Reached 3.1 km lunar parking orbit")


static func consume(l: Dictionary, dv: float) -> bool:
	l.fuel = (l.fuel+dry(l))*exp(-dv/EXHAUST)-dry(l)
	if l.fuel<0:
		l.fuel = 0.0
		return false
	return true


static func find_window(s: Dictionary) -> bool:
	# Solve the phase of a half-ellipse to the opposite point on the
	# orbiter's actual orbit. Iterate both radius and arrival epoch.
	var l: Dictionary = s.lander
	var omega: float = TAU/Orbit.metrics(s).period-TAU/Orbit.metrics(l.parked).period
	if omega<=0.0:
		return false
	var wait := 25.0
	var coast := 450.0
	for i in range(18):
		var mid := Orbit.after(s,wait)
		var destination := orbiter(s,mid.time+coast)
		# Aim just above the return ship's flight path. A late stop
		# leaves the crew at a safe offset instead of aimed at the port.
		var axis := 0.5*(Orbit.distance(mid)+Orbit.distance(destination)+HIGH_LANE)
		coast = PI*sqrt(axis**3/Orbit.LUNAR_MU)
		var t := tangent(l.normal,mid)
		var ahead: float = -(destination.x*t.x+destination.y*t.y+destination.z*t.z)
		var face: float = -(destination.x*mid.x+destination.y*mid.y+destination.z*mid.z)/Orbit.distance(mid)
		var phase := atan2(ahead,face)-hold_distance(l)/Orbit.distance(destination)
		wait += phase/omega
		if wait<20.0:
			wait += TAU/omega
	var launch := Orbit.after(s,wait)
	var r := Orbit.distance(launch)
	var end := orbiter(s,launch.time+coast)
	var vt := sqrt(Orbit.LUNAR_MU*(2.0/r-2.0/(r+Orbit.distance(end)+HIGH_LANE)))
	var t := tangent(l.normal,launch)
	var dv := Orbit.norm(t.x*vt-launch.vx,t.y*vt-launch.vy,t.z*vt-launch.vz)
	l.date = launch.time
	l.arrival = launch.time+coast
	l.dv = dv
	l.lane = HIGH_LANE
	return dv+JOIN_RESERVE<budget(l)


static func impulse(s: Dictionary, events: Array) -> void:
	# The two short phasing impulses happen at exact normal-time events.
	# Compute the velocity change at each event and charge the rocket
	# equation. Neither impulse moves the craft to another position.
	var l: Dictionary = s.lander
	if l.phase=="brake_point":
		l.phase = "descent"
		l.date = -1.0
		l.depart_pitch = s.pitch
		l.depart_heading = s.heading
		Objectives.record(events,s,"approach_site","Braking over the selected ground track")
		return
	if l.phase in ["plane_out","plane_home"]:
		var turn := Course.plane_change(s)
		var dv := Orbit.distance(turn.delta)
		if not consume(l,dv):
			fail(s,events,"Insufficient fuel to change orbital planes")
			return
		if l.phase=="plane_out": l.original = l.normal
		else: l.erase("original")
		l.normal = turn.normal
		for k: String in Course.AXES: s["v"+k] += turn.delta[k]
		l.burn_at = s.time
		if l.phase=="plane_out":
			Course.braking(s)
			Objectives.record(events,s,"plane_out","Lined up with the landing site · %.1f m/s" % dv)
		else:
			l.phase = "parking"
			l.date = -1.0
			Objectives.record(events,s,"parking","Matched orbital planes · %.1f m/s" % dv)
		return
	var start: bool = l.phase=="window"
	var parked := orbiter(s,l.arrival)
	var r := Orbit.distance(s)
	var t := tangent(l.normal,s)
	# Pre-stage saves may already be on an intercept with zero offset.
	var vt := sqrt(Orbit.LUNAR_MU*(2.0/r-2.0/(r+Orbit.distance(parked)+l.get("lane",0.0))))
	if not start:
		var gap := Orbit.norm(s.x-parked.x,s.y-parked.y,s.z-parked.z)
		if absf(gap-hold_distance(l))>0.5:
			fail(s,events,"Missed lunar rendezvous corridor")
			return
		# Resolve the actual arrival along and across the orbital track.
		# The range gauge reads collar separation during the approach.
		var axis := tangent(l.normal,parked)
		l.lane = 0.0
		l.gap = 0.0
		for k: String in ["x","y","z"]:
			l.gap += (parked[k]-s[k])*axis[k]
			l.lane += (s[k]-parked[k])*parked[k]/Orbit.distance(parked)
		l.closing = 0.0
	var dv2 := 0.0
	for k: String in ["x","y","z"]:
		var goal: float = t[k]*vt if start else parked["v"+k]
		dv2 += (goal-s["v"+k])**2
		s["v"+k] = goal
	if not consume(l,sqrt(dv2)):
		fail(s,events,"Out of fuel during lunar rendezvous")
		return
	l.burn_at = s.time
	l.phase = "transfer" if start else "berth"
	l.date = l.arrival if start else -1.0
	Attitude.track(s,"prograde")
	Objectives.record(events,s,"phase_burn" if start else "matched_lunar",
		"Raised orbit to meet return ship" if start else "Matched return ship at %.1f m" % l.gap)


static func assist(o: Dictionary) -> void:
	o.assisted = true
	if o.state in ["capture","locking"]: return
	o.state = "final"
	o.pace = 0
	o.recheck = ""
	o.lateral = 0.0
	o.demand = 0.0
	o.centering = not Rendezvous.aligned(o)


static func approach(s: Dictionary, events: Array, dt: float) -> void:
	var l: Dictionary = s.lander
	var parked := orbiter(s,s.time+dt)
	var level: float = l.lane
	var slide := 0.0
	var cross := 0.0
	var drift := 0.0
	if l.phase=="docking":
		var o: Dictionary = l.approach
		var free: bool = o.state not in ["capture","locking"]
		if o.assisted and o.state=="capture" and s.time-o.coupled_at>=Rendezvous.SETTLE:
			Rendezvous.command(s,events,"dock")
		var old_slide: float = o.slide
		var old_drift: float = o.drift
		Rendezvous.translate_ship(s,events,dt)
		Rendezvous.axial(s,events,dt)
		# The spring ring and clamps do the work after soft capture.
		var dv := Orbit.norm(o.closing-l.closing,o.slide-old_slide,o.drift-old_drift)
		if free and not consume(l,dv):
			fail(s,events,"Out of fuel at docking")
			return
		l.closing = o.closing
		l.gap = l.contact+o.gap
		level = o.level
		slide = o.slide
		cross = o.cross
		drift = o.drift
	elif l.phase=="handover":
		level = 0.0
	var t := tangent(l.normal,parked)
	var r := Orbit.distance(parked)
	var rate: float = (t.x*parked.vx+t.y*parked.vy+t.z*parked.vz)/r
	for k: String in ["x","y","z"]:
		var up: float = parked[k]/r
		s[k] = parked[k]-l.gap*t[k]+level*up-cross*l.normal[k]
		s["v"+k] = parked["v"+k]+(l.closing+level*rate)*t[k]+(slide+l.gap*rate)*up-drift*l.normal[k]
	s.time += dt
	var aim := Orbit.attitude(s,t.x,t.y,t.z)
	Attitude.target(s,aim.pitch,aim.heading)
	Attitude.advance(s,dt)
	if l.phase=="docking" and l.approach.state=="docked":
		l.phase = "handover"
		l.gap = l.contact
		l.closing = 0.0
		l.latched_at = s.time
		Objectives.record(events,s,"latch_lark","Lark docked. Transfer under way.")
	elif l.phase=="handover" and s.time-l.latched_at>=HANDOVER:
		s.merge(parked,true)
		if "manifest" in s.ops:
			s.ops.cases = int(s.ops.manifest.back)
		# Transfer is complete. A gentle spring separates the empty stage
		# from the front collar. It now coasts independently of the crew.
		s.ops.spent = parked.duplicate()
		for k: String in ["x","y","z"]:
			s.ops.spent[k] -= t[k]*l.contact
			s.ops.spent["v"+k] -= t[k]*SPRING_SPEED
		s.lander = {}
		# Take the controls in the return ship's existing attitude.
		s.pitch = PI
		s.heading = Orbit.attitude(s,t.x,t.y,t.z).heading
		s.rcs = Attitude.initial(s.pitch,s.heading)
		var title := "Remote docking and sample transfer" if s.ops.remote else "Docked and transferred crew and sample"
		if s.ops.get("cases",0)>0: title = "Docked and transferred %.0f kg of samples" % (Cargo.CASE_KG*s.ops.cases)
		Objectives.record(events,s,"rejoin",title)


static func valid(l: Variant, s: Dictionary) -> bool:
	if not Atlas.valid_nav(s): return false
	if not l is Dictionary:
		return false
	if l.is_empty():
		return true
	if l.get("phase") not in PHASES or not s.ops.lander_gone or s.body!=Orbit.MOON:
		return false
	if not l.get("remote") is bool or l.remote!=s.ops.remote: return false
	if not s.get("expedition") is Dictionary or s.ops.get("freight") not in Assembly.CARGO_KG: return false
	var packed: bool = s.expedition.get("phase","packed")=="packed"
	if "manifest" in s.ops:
		if not Logistics.valid_trip(s.expedition,s) or l.get("xl")!=Cargo.wide(s.ops.manifest): return false
		if l.get("cargo_kg")!=Logistics.expected_cargo(s.expedition) or s.ops.cases!=0: return false
	elif "xl" in l or l.get("cargo_kg")!=(payload_kg(s.ops) if packed else 0.0): return false
	for k: String in ["fuel","gear_at","touch","date","arrival","dv","gap","closing","burn_at","sample_at"]:
		if not Assembly.number(l.get(k),-1,1e12):
			return false
	if not Assembly.number(l.fuel,0,capacity(l)) or not l.get("gear") is bool or not l.get("sample") is bool:
		return false
	if not Assembly.number(l.get("contact"),2,36) or "port" not in s.ops.kits or not s.ops.link:
		return false
	if l.gear_at>s.time or (l.gear and l.gear_at<0.0) or l.burn_at>s.time:
		return false
	if l.phase not in ["descent","surface"]+Course.OUTBOUND and not l.sample:
		return false
	if l.phase in Course.COAST:
		if l.phase in Course.OUTBOUND and s.get("oru",{}).get("target",{}).is_empty(): return false
		if l.date<s.time-0.01 or l.date>s.time+2200: return false
		if (l.phase=="plane_home")!=l.sample or (l.phase=="plane_home" and "original" not in l): return false
	if "original" in l:
		if l.phase not in ["brake_point","descent","surface","ascending","plane_home"] or not l.original is Dictionary: return false
		if s.get("oru",{}).get("target",{}).is_empty():
			if l.phase in ["brake_point","descent"] or not Course.valid(s.get("oru",{}).get("landed")): return false
		for k: String in Course.AXES:
			if not Assembly.number(l.original.get(k),-1,1): return false
		if absf(Orbit.distance(l.original)-1.0)>1e-6: return false
	if l.phase in ["berth","docking","handover"] and not Assembly.number(l.gap,l.contact,hold_distance(l)+0.5):
		return false
	if "lane" in l and not Assembly.number(l.lane,-2,2): return false
	if l.phase in ["berth","docking","handover"] and not "lane" in l: return false
	if l.phase in ["docking","handover"]:
		if not l.get("approach") is Dictionary: return false
		var o: Dictionary = l.approach
		if o.get("target")!="orbiter" or not o.get("assisted") is bool: return false
		if o.get("state") not in ["hold","ready","approach","final","capture","locking","docked"]: return false
		if not Payload.valid_proximity(o,s.time,true): return false
		if (o.state=="docked")!=(l.phase=="handover") or absf(l.gap-l.contact-o.gap)>0.00001: return false
	elif "approach" in l: return false
	if l.phase=="handover" and (not Assembly.number(l.get("latched_at"),s.time-HANDOVER,s.time) or l.gap!=l.contact or l.closing!=0.0): return false
	if l.sample_at>s.time or (l.sample and (l.sample_at<0.0 or s.time-l.sample_at<SAMPLE_TIME-0.001)):
		return false
	if not l.get("parked") is Dictionary or not l.get("normal") is Dictionary or l.parked.get("body")!=Orbit.MOON or not Assembly.number(l.parked.get("time"),0,s.time):
		return false
	if l.phase=="descent":
		if not Assembly.number(l.get("depart_pitch"),-PI,PI) or not Assembly.number(l.get("depart_heading"),-PI,PI): return false
		if ("release" in l)!=(s.time-l.parked.time<RELEASE_TIME-1e-8): return false
	elif "release" in l or "depart_pitch" in l or "depart_heading" in l:
		return false
	if "release" in l:
		if not l.release is Dictionary or not Assembly.number(l.release.get("offset"),2.0,36.0): return false
		for field: String in ["axis","side","jets"]:
			if not l.release.get(field) is Dictionary: return false
			if field=="jets" and l.release.jets.is_empty(): continue
			for key: String in ["x","y","z"]:
				if not Assembly.number(l.release[field].get(key),-64,64): return false
	for k: String in ["x","y","z"]:
		if not Assembly.number(l.parked.get(k),-1e5,1e5) or not Assembly.number(l.parked.get("v"+k),-2000,2000) or not Assembly.number(l.normal.get(k),-1,1):
			return false
	if Orbit.distance(l.parked)<Orbit.LUNAR_R or not Orbit.stable(l.parked) or absf(Orbit.distance(l.normal)-1.0)>1e-6:
		return false
	if "original" in l:
		if Course.dot(l.original,orbital_normal(l.parked))<0.999999: return false
		if Orbit.distance(Course.cross(l.normal,l.original))<1e-12: return false
	if l.phase in ["window","transfer"] and (l.date<s.time-0.01 or l.date>l.arrival or l.arrival>s.time+9000):
		return false
	return true
