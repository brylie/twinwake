# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A short, local rehearsal for the launch vehicle. The only output that can
## reach a flight is a timing mark. No fitted propellant, awards or clocks
## are touched. The force model is shared with the host's 60 Hz simulation.
const Vehicle := preload("res://game/model/vehicle.gd")
const Assembly := Vehicle.Assembly
const Orbit := Vehicle.Orbit
const Program := Vehicle.Program
const Attitude := Vehicle.Attitude
const MAX_SECONDS := 180.0
const PROFILE_SECONDS := 900.0
const CEILING := 40000.0
const TURNS := [0,250,750,1500]
const STARTS := {"hop":13.0,"edge":26.0,"arc":23.5,"orbit":18.5}
const TARGETS := {"hop":2000.0,"edge":8000.0,"arc":8000.0,"orbit":12000.0}


static func valid_mark(seconds: Variant, turn: Variant) -> bool:
	return Assembly.number(seconds,0.5,MAX_SECONDS) and seconds*2.0==floorf(seconds*2.0) and Assembly.whole(turn,0,1500) and int(turn) in TURNS


static func valid_samples(samples: Variant) -> bool:
	if not samples is Array or samples.size()>1+2*MAX_SECONDS: return false
	for sample: Variant in samples:
		if not Assembly.whole(sample,0,CEILING): return false
	return true


static func sample_count(elapsed: float, limit: float) -> int:
	# Include clamp release and every completed half second, as in Flight.sample_climb.
	return 1+floori(2.0*minf(elapsed+1e-8,limit))


static func valid_profile(samples: Variant, vessel: Dictionary, active: bool=false) -> bool:
	if not samples is Array or samples.is_empty() or vessel.training.id not in Program.SUBORBITAL: return false
	if not Assembly.number(vessel.get("release_at"),0,vessel.time): return false
	var elapsed: float = vessel.time-vessel.release_at
	var expected := sample_count(elapsed,PROFILE_SECONDS)
	if samples.size()>expected: return false
	if active and (samples.size()!=expected or elapsed>=PROFILE_SECONDS or vessel.body!=Orbit.HOME): return false
	for sample: Variant in samples:
		if not Assembly.whole(sample,0,1e8): return false
	return true


static func profile(id: String) -> String:
	# Every mission beyond the first three starts with an orbital climb.
	return "orbit" if id!="" and id not in Program.SUBORBITAL else id


static func goal(id: String) -> float:
	match profile(id):
		"hop": return 1500.0
		"edge","arc": return Orbit.AIR
		"orbit": return Orbit.HOME_CLEAR
	return 0.0


static func turn_pitch(id: String) -> float:
	return deg_to_rad(30.0) if profile(id)=="orbit" else Vehicle.ARC_PITCH


static func coast_peak(vessel: Dictionary, stages: Array) -> float:
	# Continue coasting through drag. A vacuum apoapsis alone significantly
	# overstates how high a light stack travelling fast in thick air will go.
	var s := vessel.duplicate()
	s.throttle = 0.0
	for i in range(160):
		var altitude := Orbit.distance(s)-Orbit.R
		if Orbit.dot_rv(s)<=0.0: return altitude
		if altitude>=Orbit.AIR: break
		s = Vehicle.integrate(s,stages,0.5)
	var a := Orbit.metrics(s)
	return a.ap if a.bound else INF


static func rehearse(design: Dictionary, id: String, seconds: float=MAX_SECONDS, turn: int=0) -> Dictionary:
	var error := Assembly.check(design)
	if error!="": return {"error":error}
	var stages := Assembly.stages(design)
	var s := Vehicle.on_pad(stages,design,false)
	if not Vehicle.ignite(s,stages): return {"error":"Add propellant to get through ignition."}
	Vehicle.hold_down(s,stages,Vehicle.HOLD)
	s.mode = "manual"
	var samples := PackedVector2Array([Vector2(0,0.5)])
	var splits := PackedVector2Array()
	var turned := false
	var used: float = stages[0].fuel-s.fuel[0]
	var fixed: float = stages[0].fuel/stages[0].flow if Assembly.solid(stages[0]) else 0.0
	seconds = maxf(seconds,fixed)
	var t := 0.0
	var altitude := 0.5
	var stop := "Solid burnout" if seconds<=fixed else "Cutoff"
	while t<seconds-1e-8 and altitude<CEILING and altitude>=0:
		if not turned and turn>0 and altitude>=turn:
			turned = true
			Attitude.target(s,turn_pitch(id),0.0,"ascent")
		s.throttle = Vehicle.power_limit(s) if s.stage==0 else 1.0
		var drain: float = Vehicle.flow(s,stages)*s.throttle
		# Match the host's throttle samples during spool-up. Even a small
		# timing error here changes how much fuel is left at cutoff.
		var step := Vehicle.STEP if t<Vehicle.RAMP or turn>0 and (not turned or Attitude.turning(s)) else 0.05
		var dt := minf(step,minf(seconds-t,s.fuel[s.stage]/drain))
		Attitude.advance(s,dt)
		s = Vehicle.integrate(s,stages,dt)
		used += drain*dt
		t += dt
		altitude = Orbit.distance(s)-Orbit.R
		samples.append(Vector2(t,altitude))
		if s.fuel[s.stage]<1e-7:
			# Hand flight drops the commanded turn on burnout. Brake from
			# the achieved angle and rate even when we stage immediately.
			if s.rcs.mode=="ascent": Attitude.target(s,s.pitch,s.heading)
			if s.stage+1==stages.size():
				stop = "Fuel out"
				break
			if t<seconds-1e-8:
				splits.append(samples[-1])
				s.stage += 1
	# Use the live unpowered integrator as far as the apex or the limit
	# of the short-range plot. The display explicitly labels clipped arcs.
	var cutoff := samples[-1]
	var pivot := samples.size()-1
	s.throttle = 0.0
	while t<MAX_SECONDS and altitude<CEILING and altitude>=0 and Orbit.dot_rv(s)>0:
		var dt := minf(0.05 if altitude<Orbit.AIR else 0.5,MAX_SECONDS-t)
		s = Vehicle.integrate(s,stages,dt)
		t += dt
		altitude = Orbit.distance(s)-Orbit.R
		samples.append(Vector2(t,altitude))
	var limited := altitude>=CEILING or (t>=MAX_SECONDS and Orbit.dot_rv(s)>0)
	if altitude<0: stop = "Impact"
	elif limited and pivot==samples.size()-1: stop = "Plot limit"
	var peak := 0.0
	for point: Vector2 in samples: peak = maxf(peak,point.y)
	return {"samples":samples,"pivot":pivot,"cutoff":cutoff,"peak":peak,"limited":limited,
		"stop":stop,"splits":splits,"used":used,"turned":turned,
		"range":Orbit.R*acos(clampf(s.x/Orbit.distance(s),-1.0,1.0))}


static func advice(id: String, result: Dictionary, target: float) -> String:
	if "error" in result: return result.error
	if result.stop=="Solid burnout": return "A solid motor burns to the end. Shorten it or plan to light the core after separation."
	if result.stop=="Impact": return "Lost height under power. Turn later or lighten the next stage."
	if result.peak<target:
		if result.stop=="Fuel out": return "Short of the target. Load more fuel or try a more efficient engine."
		return "Below target. Hold thrust longer before cutting the engine."
	if result.limited: return "Beyond the short-range plot. Try an earlier cutoff."
	if id=="hop":
		if result.peak>Program.BULLSEYE+Program.TOLERANCE: return "Above the precision band. Cut sooner or unload some fuel."
		if result.peak<Program.BULLSEYE-Program.TOLERANCE: return "Enough height. A little more speed could earn a precision bonus."
		return "In the precision band. Cut by hand and recover for the precision bonus."
	if id=="arc" and not result.turned: return "Turn east under power to build up sideways speed."
	if profile(id)=="orbit": return "Height alone is only half the job. Queue the orbit burn on the way up."
	return "The flight depends on when you turn, stage and cut thrust."
