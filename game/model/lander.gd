# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## The vessel coordinates belong to the lander while it is away. An epoch
## state keeps the orbiter on its own Kepler trajectory in the same frame.
## All dynamics, including the plane basis, use GDScript scalar doubles.
const Orbit := preload("res://game/model/orbit.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Cargo := Assembly.Cargo
const Logistics := preload("res://game/model/logistics.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Attitude := preload("res://game/model/attitude.gd")
const DRY := 445.0
const TANK := Assembly.KIT_MASS.lander-DRY
const THRUST := 19000.0
const EXHAUST := 2240.0
const PARK := 3100.0
const MEET := 23.0
const PORT := Assembly.Size.PORT
const SPEED_LIMIT := 2.5
const SAMPLE_TIME := 2.75
const COAST := ["parking","window","transfer"]
const PHASES := ["descent","surface","ascending","berth","docking"]+COAST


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


static func hold_distance(l: Dictionary) -> float:
	return maxf(MEET,l.contact+9.0)


static func command(s: Dictionary, events: Array, op: String, orbiter_port: float) -> String:
	var l: Dictionary = s.lander
	if l.is_empty():
		if op!="detach" or s.ops.lander_gone or "lander" not in s.ops.kits or "port" not in s.ops.kits:
			return "Fit the lander and docking collar first."
		if not s.ops.link:
			return "Power up the radio to track the parked orbiter."
		var m := Orbit.metrics(s)
		if s.body!=Orbit.MOON or not Orbit.stable(s) or m.pe<PARK+1500 or m.ap>26000.0 or m.e>0.04:
			return "Start in a circular orbit 5–26 km above Oru."
		s.lander = {"phase":"descent","parked":Orbit.after(s,0.0),"normal":orbital_normal(s),"fuel":TANK,
			"cargo_kg":Assembly.CARGO_KG[s.ops.get("freight","empty")],"remote":false,
			"gear":false,"gear_at":-1.0,"sample":false,"sample_at":-1.0,"touch":0.0,"date":-1.0,"arrival":-1.0,
			"dv":0.0,"gap":0.0,"closing":0.0,"burn_at":-1.0,"contact":orbiter_port+PORT}
		if "manifest" in s.ops:
			s.lander.xl = Cargo.wide(s.ops.manifest)
			s.lander.fuel = capacity(s.lander)
			s.lander.cargo_kg = Cargo.mass(Cargo.ground(s.ops.manifest))
		s.ops.lander_gone = true
		s.rcs = Attitude.initial(s.pitch,s.heading)
		Objectives.record(events,s,"detach","Lander detached from the return ship")
		return ""
	match op:
		"gear":
			if l.phase!="descent" or l.gear:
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
			if budget(l)<530.0:
				return "Insufficient ascent reserve. Restore the orbiter checkpoint."
			l.phase = "ascending"
			Objectives.record(events,s,"ascend","Lifted off from Oru")
		"plot_join":
			if l.phase!="parking" or not Orbit.stable(s):
				return "Settle into the lower parking orbit first."
			if not find_window(s):
				return "No safe rendezvous window. Try again after a short coast."
			l.phase = "window"
			Objectives.record(events,s,"join_window","Return window computed")
		"rejoin":
			if l.phase!="berth" or l.gap>hold_distance(l)+0.5 or l.closing>0.1:
				return "Match the orbiter first."
			l.phase = "docking"
		_:
			return "Follow the lander checklist to return to the orbiter."
	return ""


static func fail(s: Dictionary, events: Array, reason: String) -> void:
	s.throttle = 0.0
	s.impacted = true
	Objectives.record(events,s,"lander_fault",reason)


static func step(s: Dictionary, events: Array, dt: float) -> void:
	var l: Dictionary = s.lander
	if l.phase=="surface":
		s.time += dt
		if not l.sample and l.sample_at>=0.0 and s.time-l.sample_at>=SAMPLE_TIME:
			l.sample = true
			Objectives.record(events,s,"sample_rock","Oru rock sealed in the return case")
		return
	if l.phase in ["berth","docking"]:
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
		var goal := -minf(sqrt(maxf(0.0,8.0*m.alt)),maxf(0.72,m.alt*0.215))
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
		s.pitch = PI/2.0
		s.heading = 0.0
		s.rcs = Attitude.initial(s.pitch,s.heading)
		Objectives.record(events,s,"landed","Oru touchdown at %.2f m/s" % l.touch)
	elif l.phase=="ascending" and absf(m.alt-PARK)<0.6 and absf(m.vr)<0.15 and absf(m.vt-m.circular)<0.05:
		s.throttle = 0.0
		l.phase = "parking"
		l.gear = false
		l.gear_at = s.time
		Attitude.target(s,0.0,Orbit.attitude(s,s.vx,s.vy,s.vz).heading)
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
		var axis := 0.5*(Orbit.distance(mid)+Orbit.distance(destination))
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
	var vt := sqrt(Orbit.LUNAR_MU*(2.0/r-2.0/(r+Orbit.distance(end))))
	var t := tangent(l.normal,launch)
	var dv := Orbit.norm(t.x*vt-launch.vx,t.y*vt-launch.vy,t.z*vt-launch.vz)
	l.date = launch.time
	l.arrival = launch.time+coast
	l.dv = dv
	return dv+75.0<budget(l)


static func impulse(s: Dictionary, events: Array) -> void:
	# The two short phasing impulses happen at exact normal-time events.
	# Compute the velocity change at each event and charge the rocket
	# equation. Neither impulse moves the craft to another position.
	var l: Dictionary = s.lander
	var start: bool = l.phase=="window"
	var parked := orbiter(s,l.arrival)
	var r := Orbit.distance(s)
	var t := tangent(l.normal,s)
	var vt := sqrt(Orbit.LUNAR_MU*(2.0/r-2.0/(r+Orbit.distance(parked))))
	if not start:
		var gap := Orbit.norm(s.x-parked.x,s.y-parked.y,s.z-parked.z)
		if absf(gap-hold_distance(l))>0.5:
			fail(s,events,"Missed lunar rendezvous corridor")
			return
		l.gap = gap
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


static func approach(s: Dictionary, events: Array, dt: float) -> void:
	var l: Dictionary = s.lander
	var parked := orbiter(s,s.time+dt)
	if l.phase=="docking":
		var goal := minf(1.45,sqrt(maxf(0.0,0.48*(l.gap-l.contact))))
		var next := move_toward(l.closing,goal,0.28*dt)
		if not consume(l,absf(next-l.closing)):
			fail(s,events,"Out of fuel at docking")
			return
		l.closing = next
		l.gap = maxf(l.contact,l.gap-l.closing*dt)
	var t := tangent(l.normal,parked)
	for k: String in ["x","y","z"]:
		s[k] = parked[k]-l.gap*t[k]
		s["v"+k] = parked["v"+k]+l.closing*t[k]
	s.time += dt
	Attitude.advance(s,dt)
	if l.phase=="docking" and l.gap<=l.contact+0.001 and l.closing<0.08:
		s.merge(parked,true)
		if "manifest" in s.ops:
			s.ops.cases = int(s.ops.manifest.back)
		s.lander = {}
		# Take the controls in the return ship's existing attitude.
		s.pitch = PI
		s.heading = Orbit.attitude(s,t.x,t.y,t.z).heading
		s.rcs = Attitude.initial(s.pitch,s.heading)
		var title := "Remote docking and sample transfer" if s.ops.remote else "Docked and transferred crew and sample"
		if s.ops.get("cases",0)>0: title = "Docked and transferred %.0f kg of samples" % (Cargo.CASE_KG*s.ops.cases)
		Objectives.record(events,s,"rejoin",title)


static func valid(l: Variant, s: Dictionary) -> bool:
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
	elif "xl" in l or l.get("cargo_kg")!=(Assembly.CARGO_KG[s.ops.freight] if packed else 0.0): return false
	for k: String in ["fuel","gear_at","touch","date","arrival","dv","gap","closing","burn_at","sample_at"]:
		if not Assembly.number(l.get(k),-1,1e12):
			return false
	if not Assembly.number(l.fuel,0,capacity(l)) or not l.get("gear") is bool or not l.get("sample") is bool:
		return false
	if not Assembly.number(l.get("contact"),2,36) or "port" not in s.ops.kits or not s.ops.link:
		return false
	if l.gear_at>s.time or (l.gear and l.gear_at<0.0) or l.burn_at>s.time:
		return false
	if l.phase not in ["descent","surface"] and not l.sample:
		return false
	if l.phase in ["berth","docking"] and not Assembly.number(l.gap,l.contact,hold_distance(l)+0.5):
		return false
	if l.sample_at>s.time or (l.sample and (l.sample_at<0.0 or s.time-l.sample_at<SAMPLE_TIME-0.001)):
		return false
	if not l.get("parked") is Dictionary or not l.get("normal") is Dictionary or l.parked.get("body")!=Orbit.MOON or not Assembly.number(l.parked.get("time"),0,s.time):
		return false
	for k: String in ["x","y","z"]:
		if not Assembly.number(l.parked.get(k),-1e5,1e5) or not Assembly.number(l.parked.get("v"+k),-2000,2000) or not Assembly.number(l.normal.get(k),-1,1):
			return false
	if Orbit.distance(l.parked)<Orbit.LUNAR_R or not Orbit.stable(l.parked) or absf(Orbit.distance(l.normal)-1.0)>1e-6:
		return false
	if l.phase in ["window","transfer"] and (l.date<s.time-0.01 or l.date>l.arrival or l.arrival>s.time+9000):
		return false
	return true
